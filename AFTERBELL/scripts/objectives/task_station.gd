## A task console. Hiders hold "interact" here; the host times the hold and validates
## distance, so a lagging or cheating client cannot finish a task by itself.
extends StaticBody3D

var task_id := ""
var title := ""
var duration := 10.0
var progress := 0.0
var done := false
var _screen: MeshInstance3D
var _lamp: OmniLight3D
var _hum: Node

func setup(id: String, t: String, dur: float, pos: Vector3, rot: float) -> void:
	task_id = id
	title = t
	duration = dur
	position = pos
	rotation.y = rot
	set_meta("interactable", self)
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.9, 1.5, 0.45)
	body.mesh = bm
	body.position = Vector3(0, 0.75, 0)
	body.material_override = Mats.metal()
	add_child(body)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = bm.size
	cs.shape = bs
	cs.position = body.position
	add_child(cs)
	_screen = MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.6, 0.35, 0.02)
	_screen.mesh = sm
	_screen.position = Vector3(0, 1.2, 0.235)
	_screen.material_override = Mats.glow("task_idle", Color(0.9, 0.55, 0.15), 1.2)
	add_child(_screen)
	_lamp = OmniLight3D.new()
	_lamp.position = Vector3(0, 1.3, 0.6)
	_lamp.light_color = Color(1.0, 0.6, 0.2)
	_lamp.light_energy = 0.5
	_lamp.omni_range = 3.0
	add_child(_lamp)
	_hum = Sfx.loop("panel_hum", self, -16.0, true, "SFX")

func get_prompt(player) -> String:
	if done:
		return title + " — выполнено"
	if player.is_seeker:
		return title
	return "Удерживай: " + title + " (%d%%)" % int(progress * 100)

func interact(_player) -> void:
	pass

func hold_begin(player) -> void:
	if not done and not player.is_seeker:
		get_tree().get_first_node_in_group("game").local_hold_begin(task_id)

func set_active(active: bool) -> void:
	if active and randf() < 0.15:
		Sfx.play_at("key", global_position + Vector3(0, 1, 0), -10.0, 10.0)

func complete() -> void:
	done = true
	progress = 1.0
	_screen.material_override = Mats.glow("task_done", Color(0.2, 0.95, 0.45), 1.4)
	_lamp.light_color = Color(0.3, 1.0, 0.5)
	Sfx.play_at("task_done", global_position + Vector3(0, 1, 0), 0.0, 20.0)
	if task_id == "power":
		Sfx.play_at("power_on", global_position, 2.0, 40.0)
