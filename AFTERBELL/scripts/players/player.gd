## First-person player for both roles. The owning peer simulates movement (responsive on
## phones); everything that decides the match (captures, tasks, lockers, doors) is
## validated by the host. Remote players are interpolated and drawn with a humanoid model.
extends CharacterBody3D

const WALK := 2.6
const RUN := 4.6
const CROUCH := 1.35
const GRAVITY := 18.0
const STAND_H := 1.75
const CROUCH_H := 1.1

var peer_id := 1
var is_seeker := false
var is_local := false
var alive := true
var escaped := false
var hidden_in: Node = null
var display_name := ""

var head: Node3D
var cam: Camera3D
var flash: SpotLight3D
var ray: RayCast3D
var shape: CollisionShape3D
var model: Node3D
var hud: Node
var game: Node

var yaw := 0.0
var pitch := 0.0
var crouching := false
var run_toggle := false
var running := false
var stamina := 1.0
var flash_on := false
var _step := 0.0
var _sync_t := 0.0
var _net := {"p": Vector3.ZERO, "y": 0.0, "c": false, "f": false, "h": false}
var _anim_t := 0.0
var _focus: Object = null
var _interact_held := false

func setup(id: int, seeker: bool, local: bool, pname: String) -> void:
	peer_id = id
	is_seeker = seeker
	is_local = local
	display_name = pname
	name = str(id)
	set_multiplayer_authority(id)
	collision_layer = 2
	collision_mask = 1
	floor_max_angle = deg_to_rad(46)
	floor_snap_length = 0.45
	shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = STAND_H
	shape.shape = cap
	shape.position.y = STAND_H * 0.5
	add_child(shape)
	head = Node3D.new()
	head.position.y = 1.6
	add_child(head)
	cam = Camera3D.new()
	cam.fov = 75.0
	cam.near = 0.05
	cam.far = 120.0
	head.add_child(cam)
	flash = SpotLight3D.new()
	flash.position = Vector3(0.15, -0.12, 0)
	if seeker:
		flash.spot_range = float(Settings.get_v("flashlight_range"))
		flash.spot_angle = 26.0
		flash.spot_angle_attenuation = 0.8
		flash.light_energy = 3.2
		flash.shadow_enabled = int(Settings.get_v("graphics")) >= 2
		flash.light_color = Color(1.0, 0.95, 0.85)
	else:
		flash.spot_range = 7.0
		flash.spot_angle = 38.0
		flash.light_energy = 0.7
		flash.light_color = Color(0.85, 0.9, 1.0)
	flash.visible = false
	head.add_child(flash)
	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -2.2)
	ray.collision_mask = 1 | 4
	ray.collide_with_areas = false
	cam.add_child(ray)
	model = _build_model()
	add_child(model)
	model.visible = not local
	cam.current = local
	if local:
		ray.add_exception(self)

func _build_model() -> Node3D:
	var root := Node3D.new()
	var body_c: Color = Color(0.12, 0.13, 0.16) if is_seeker else [Color(0.25, 0.3, 0.42), Color(0.45, 0.42, 0.4), Color(0.3, 0.36, 0.3)][peer_id % 3]
	var cloth := Mats.solid("cloth_%s" % body_c.to_html(false), body_c, 0.85)
	var skin := Mats.solid("skin", Color(0.72, 0.56, 0.46), 0.6)
	var legs := Mats.solid("jeans", Color(0.16, 0.18, 0.24), 0.9)
	var parts := [
		["torso", CapsuleMesh.new(), Vector3(0, 1.2, 0), Vector3(0.95, 1.0, 0.7), cloth, 0.2, 0.62],
		["head", SphereMesh.new(), Vector3(0, 1.63, 0), Vector3(1, 1.1, 1), skin, 0.12, 0.24],
		["leg_l", CapsuleMesh.new(), Vector3(-0.11, 0.45, 0), Vector3.ONE, legs, 0.08, 0.86],
		["leg_r", CapsuleMesh.new(), Vector3(0.11, 0.45, 0), Vector3.ONE, legs, 0.08, 0.86],
		["arm_l", CapsuleMesh.new(), Vector3(-0.3, 1.18, 0), Vector3.ONE, cloth, 0.06, 0.62],
		["arm_r", CapsuleMesh.new(), Vector3(0.3, 1.18, 0), Vector3.ONE, cloth, 0.06, 0.62],
	]
	for p in parts:
		var mi := MeshInstance3D.new()
		var m: PrimitiveMesh = p[1]
		if m is CapsuleMesh:
			m.radius = p[5]
			m.height = p[6]
		else:
			m.radius = p[5]
			m.height = p[5] * 2.0
		mi.mesh = m
		mi.name = p[0]
		mi.position = p[2]
		mi.scale = p[3]
		mi.material_override = p[4]
		root.add_child(mi)
	if is_seeker:
		var cap := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.12
		cm.bottom_radius = 0.13
		cm.height = 0.08
		cap.mesh = cm
		cap.position = Vector3(0, 1.76, 0)
		cap.material_override = Mats.solid("seeker_cap", Color(0.08, 0.1, 0.18), 0.6)
		root.add_child(cap)
	return root

# ------------------------------------------------------------------ input
func _unhandled_input(event: InputEvent) -> void:
	if not is_local:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.relative * 0.0022)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not DisplayServer.is_touchscreen_available():
		if hud and not hud.is_menu_open():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func look(delta: Vector2) -> void:
	var s: float = Settings.get_v("sensitivity")
	var inv := -1.0 if Settings.get_v("invert_y") else 1.0
	yaw -= delta.x * s
	pitch = clampf(pitch - delta.y * s * inv, -1.45, 1.45)

func toggle_flashlight() -> void:
	flash_on = not flash_on
	Sfx.play("switch", -6.0)

func toggle_crouch() -> void:
	if hidden_in == null:
		crouching = not crouching

# ------------------------------------------------------------------ simulation
func _physics_process(delta: float) -> void:
	if not is_local:
		_remote_update(delta)
		return
	if hud:
		look(hud.take_look())
	head.rotation = Vector3(pitch, 0, 0)
	rotation.y = yaw
	flash.visible = flash_on
	if not alive:
		return
	if hidden_in:
		var xf: Transform3D = hidden_in.hide_transform()
		global_position = xf.origin
		velocity = Vector3.ZERO
		_update_focus()
		_sync(delta)
		return
	# crouch with head-room check
	var want_h := CROUCH_H if crouching else STAND_H
	if not crouching and (shape.shape as CapsuleShape3D).height < STAND_H:
		var q := PhysicsShapeQueryParameters3D.new()
		var probe := SphereShape3D.new()
		probe.radius = 0.28
		q.shape = probe
		q.transform = Transform3D(Basis(), global_position + Vector3(0, STAND_H - 0.3, 0))
		q.collision_mask = 1
		if not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			want_h = CROUCH_H
	var cap := shape.shape as CapsuleShape3D
	cap.height = move_toward(cap.height, want_h, delta * 3.0)
	shape.position.y = cap.height * 0.5
	head.position.y = cap.height - 0.15
	var input_v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if hud:
		var tv: Vector2 = hud.move_vector()
		if tv.length() > input_v.length():
			input_v = tv
	var wants_run := (Input.is_action_pressed("run") or run_toggle) and input_v.length() > 0.2 and not crouching
	if input_v.length() < 0.1:
		run_toggle = false
	running = wants_run and stamina > 0.03
	var max_stamina_drain := 7.0 if is_seeker else 6.0
	stamina = clampf(stamina + (-delta / max_stamina_drain if running else delta / 6.0), 0.0, 1.0)
	if stamina <= 0.03:
		run_toggle = false
	var speed := CROUCH if crouching else (RUN if running else WALK)
	if is_seeker and running:
		speed = 4.4
	var dir := (global_transform.basis * Vector3(input_v.x, 0, input_v.y))
	dir.y = 0
	var target := dir * speed
	var accel := 11.0 if is_on_floor() else 3.0
	velocity.x = move_toward(velocity.x, target.x, accel * speed * delta)
	velocity.z = move_toward(velocity.z, target.z, accel * speed * delta)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = -0.5
	move_and_slide()
	if global_position.y < -5.0:
		global_position = game.respawn_point(self) if game else Vector3(32, 1, 6)
		velocity = Vector3.ZERO
	# head bob + footsteps
	var hs := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and hs > 0.4:
		_step += hs * delta
		var stride := 1.0 if crouching else (1.9 if running else 1.45)
		cam.position.y = sin(_step / stride * TAU) * 0.03 * hs / RUN
		if _step >= stride:
			_step = 0.0
			_footstep()
	else:
		cam.position.y = move_toward(cam.position.y, 0.0, delta * 0.2)
	_update_focus()
	_sync(delta)

func _footstep() -> void:
	var surf := "tile"
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.3, 0), global_position + Vector3(0, -0.6, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit and hit.collider is CollisionObject3D:
		var co: CollisionObject3D = hit.collider
		var owner_id := co.shape_find_owner(hit.shape)
		var node = co.shape_owner_get_owner(owner_id)
		if node and node.has_meta("surface"):
			surf = node.get_meta("surface")
	var db := -4.0 if running else (-22.0 if crouching else -12.0)
	_footstep_net(surf, db)
	if Net.is_online():
		_footstep_remote.rpc(surf, db)

func _footstep_net(surf: String, db: float) -> void:
	Sfx.play_at(surf, global_position, db, 26.0 if db > -10 else 14.0)

@rpc("authority", "unreliable")
func _footstep_remote(surf: String, db: float) -> void:
	_footstep_net(surf, db)

func _update_focus() -> void:
	_focus = null
	if ray.is_colliding():
		var c = ray.get_collider()
		if c and c.has_meta("interactable"):
			_focus = c.get_meta("interactable")
	if hidden_in:
		_focus = hidden_in
	if hud:
		hud.set_prompt(_focus.get_prompt(self) if _focus else "")
	var held: bool = Input.is_action_pressed("interact") or (hud != null and bool(hud.interact_held()))
	if held and not _interact_held and _focus:
		_focus.interact(self)
		if _focus.has_method("hold_begin"):
			_focus.hold_begin(self)
	if not held and _interact_held and game:
		game.local_hold_release()
	_interact_held = held

func focus_node() -> Object:
	return _focus

# ------------------------------------------------------------------ hiding / state
func enter_hide(locker: Node) -> void:
	hidden_in = locker
	crouching = false
	shape.disabled = true
	if hud:
		hud.set_locker_view(true)

func leave_hide() -> void:
	if hidden_in == null:
		return
	var out: Vector3 = hidden_in.exit_position()
	hidden_in = null
	shape.disabled = false
	global_position = out
	if hud:
		hud.set_locker_view(false)

func set_spectator() -> void:
	alive = false
	hidden_in = null
	shape.disabled = true
	model.visible = false
	flash_on = false
	flash.visible = false

# ------------------------------------------------------------------ networking
func _sync(delta: float) -> void:
	if not Net.is_online():
		return
	_sync_t -= delta
	if _sync_t > 0.0:
		return
	_sync_t = 1.0 / 15.0
	_state.rpc(global_position, yaw, pitch, crouching, flash_on, hidden_in != null)

@rpc("authority", "unreliable_ordered")
func _state(p: Vector3, y: float, pt: float, c: bool, f: bool, h: bool) -> void:
	_net = {"p": p, "y": y, "c": c, "f": f, "h": h, "pt": pt}

func _remote_update(delta: float) -> void:
	var target: Vector3 = _net["p"]
	if global_position.distance_to(target) > 4.0:
		global_position = target
	var prev := global_position
	global_position = global_position.lerp(target, min(1.0, delta * 12.0))
	rotation.y = lerp_angle(rotation.y, _net["y"], min(1.0, delta * 12.0))
	head.rotation.x = _net.get("pt", 0.0)
	crouching = _net["c"]
	flash.visible = _net["f"] and alive
	model.visible = alive and not _net["h"] and not escaped
	var spd: float = (global_position - prev).length() / maxf(delta, 0.0001)
	_anim_t += delta * spd * 3.0
	var sw := sin(_anim_t) * clampf(spd / 3.0, 0.0, 1.0) * 0.6
	model.get_node("leg_l").rotation.x = sw
	model.get_node("leg_r").rotation.x = -sw
	model.get_node("arm_l").rotation.x = -sw * 0.8
	model.get_node("arm_r").rotation.x = sw * 0.8
	model.scale.y = lerpf(model.scale.y, 0.65 if crouching else 1.0, delta * 8.0)

## Host -> owner: move this player (seeker release, respawns).
@rpc("any_peer", "call_local", "reliable")
func teleport(p: Vector3, y: float) -> void:
	if multiplayer.get_remote_sender_id() not in [0, 1]:
		return
	if is_local:
		global_position = p
		yaw = y
		velocity = Vector3.ZERO
	else:
		global_position = p
		_net["p"] = p
