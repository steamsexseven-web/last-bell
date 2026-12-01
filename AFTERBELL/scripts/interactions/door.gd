## Hinged door. The host owns the state: clients ask with an RPC, the host validates
## (locks, exits) and broadcasts. The panel is an AnimatableBody3D, so its collision
## moves with the animation and pushes players instead of clipping through them.
extends Node3D

const OPEN_ANGLE := deg_to_rad(100.0)
var door_id := 0
var kind := "room"          # room | exit_main | exit_courtyard | exit_gym
var locked := false
var is_open := false
var pivot: Node3D
var panel: AnimatableBody3D
var _tween: Tween
var _axis_sign := 1.0
static var _mat_wood: StandardMaterial3D
static var _mat_exit: StandardMaterial3D

func setup(y0: float, horiz: bool, line: float, from: float, to: float, k: String) -> void:
	kind = k
	locked = k.begins_with("exit")
	add_to_group("doors")
	var w := to - from
	pivot = Node3D.new()
	add_child(pivot)
	if horiz:
		pivot.position = Vector3(from, y0, line)
	else:
		pivot.position = Vector3(line, y0, from)
		pivot.rotation.y = -PI * 0.5
	panel = AnimatableBody3D.new()
	panel.sync_to_physics = false
	pivot.add_child(panel)
	var h := 2.12 if not k.begins_with("exit") else 2.5
	var size := Vector3(w - 0.02, h, 0.05)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = Vector3(w * 0.5, h * 0.5, 0)
	panel.add_child(cs)
	panel.set_meta("interactable", self)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = cs.position
	mi.material_override = _exit_mat() if k.begins_with("exit") else _wood_mat()
	panel.add_child(mi)
	# handle + small window slit, like the reference doors
	var handle := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.14, 0.025, 0.12)
	handle.mesh = hm
	handle.position = Vector3(w - 0.12, 1.0, 0)
	handle.material_override = Mats.steel()
	panel.add_child(handle)
	if not k.begins_with("exit") and w < 1.2:
		var win := MeshInstance3D.new()
		var wm := BoxMesh.new()
		wm.size = Vector3(0.14, 0.6, 0.06)
		win.mesh = wm
		win.position = Vector3(w * 0.5, 1.45, 0)
		win.material_override = Mats.glass()
		panel.add_child(win)

static func _wood_mat() -> StandardMaterial3D:
	if _mat_wood == null:
		_mat_wood = StandardMaterial3D.new()
		_mat_wood.albedo_texture = load("res://assets/textures/wood_furniture_a.png")
		_mat_wood.normal_enabled = true
		_mat_wood.normal_texture = load("res://assets/textures/wood_furniture_n.png")
		_mat_wood.uv1_scale = Vector3(1.5, 3.0, 1.0)
		_mat_wood.albedo_color = Color(0.85, 0.7, 0.55)
		_mat_wood.roughness = 0.6
	return _mat_wood

static func _exit_mat() -> StandardMaterial3D:
	if _mat_exit == null:
		_mat_exit = StandardMaterial3D.new()
		_mat_exit.albedo_texture = load("res://assets/textures/metal_grey_a.png")
		_mat_exit.albedo_color = Color(0.75, 0.78, 0.8)
		_mat_exit.metallic = 0.6
		_mat_exit.roughness = 0.4
	return _mat_exit

func get_prompt(_player) -> String:
	if locked:
		return "Заперто"
	return "Закрыть дверь" if is_open else "Открыть дверь"

func interact(_player) -> void:
	_request_toggle.rpc_id(1)

@rpc("any_peer", "call_local", "reliable")
func _request_toggle() -> void:
	if not multiplayer.is_server():
		return
	if locked:
		_play_locked.rpc()
		return
	_apply_state.rpc(not is_open, locked)

@rpc("authority", "call_local", "reliable")
func _play_locked() -> void:
	Sfx.play_at("door_locked", global_position_center(), 0.0)

## Host-side API used by the match logic (exits).
func host_set(open: bool, lock: bool) -> void:
	if multiplayer.is_server():
		_apply_state.rpc(open, lock)

@rpc("authority", "call_local", "reliable")
func _apply_state(open: bool, lock: bool) -> void:
	locked = lock
	if open == is_open:
		return
	is_open = open
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_property(panel, "rotation:y", -OPEN_ANGLE if open else 0.0, 0.85 if open else 0.6)
	Sfx.play_at("door_open" if open else "door_close", global_position_center(), -2.0)

func global_position_center() -> Vector3:
	return panel.global_position + Vector3(0, 1.1, 0)
