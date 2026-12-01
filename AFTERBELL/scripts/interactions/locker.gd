## Hideable locker. One occupant at a time (host-validated). The seeker can open an
## occupied locker, which throws the hider out - hiding is never 100% safe.
extends StaticBody3D

var locker_id := 0
var occupant := 0           # peer id hiding inside, 0 = empty
var door_pivot: Node3D

func setup(pos: Vector3, rot_y: float) -> void:
	position = pos
	rotation.y = rot_y
	add_to_group("lockers")
	set_meta("interactable", self)
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.5, 1.9, 0.5)
	body.mesh = bm
	body.position = Vector3(0, 0.95, 0)
	body.material_override = Mats.locker()
	add_child(body)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.5, 1.9, 0.5)
	cs.shape = bs
	cs.position = body.position
	add_child(cs)
	door_pivot = Node3D.new()
	door_pivot.position = Vector3(-0.24, 0, 0.255)
	add_child(door_pivot)
	var door := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(0.47, 1.84, 0.02)
	door.mesh = dm
	door.position = Vector3(0.235, 0.95, 0)
	door.material_override = Mats.locker()
	door_pivot.add_child(door)
	for i in 5:
		var slit := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.25, 0.012, 0.022)
		slit.mesh = sm
		slit.position = Vector3(0.235, 1.6 + i * 0.035, 0.002)
		slit.material_override = Mats.plastic_dark()
		door_pivot.add_child(slit)

## Where the hider's camera sits (looking out through the slits)
func hide_transform() -> Transform3D:
	return global_transform * Transform3D(Basis(), Vector3(0, 0.05, 0))

func exit_position() -> Vector3:
	return global_transform * Vector3(0, 0.05, 0.75)

func get_prompt(player) -> String:
	if player.is_seeker:
		return "Открыть шкафчик"
	if occupant == player.peer_id:
		return "Выйти из шкафчика"
	return "Шкафчик занят" if occupant != 0 else "Спрятаться в шкафчик"

func interact(player) -> void:
	if player.is_seeker:
		_request_search.rpc_id(1)
	elif occupant == player.peer_id:
		_request_leave.rpc_id(1)
	elif occupant == 0:
		_request_enter.rpc_id(1)

@rpc("any_peer", "call_local", "reliable")
func _request_enter() -> void:
	if not multiplayer.is_server():
		return
	var who := multiplayer.get_remote_sender_id()
	if who == 0:
		who = 1
	if occupant != 0:
		return
	var game = get_tree().get_first_node_in_group("game")
	if game and not game.can_hide(who, self):
		return
	_set_occupant.rpc(who, false)

@rpc("any_peer", "call_local", "reliable")
func _request_leave() -> void:
	if not multiplayer.is_server():
		return
	var who := multiplayer.get_remote_sender_id()
	if who == 0:
		who = 1
	if occupant == who:
		_set_occupant.rpc(0, false)

@rpc("any_peer", "call_local", "reliable")
func _request_search() -> void:
	if not multiplayer.is_server():
		return
	_set_occupant.rpc(0, occupant != 0)

## Host-side: free the locker if its occupant was caught or disconnected
func host_clear() -> void:
	if multiplayer.is_server() and occupant != 0:
		_set_occupant.rpc(0, false)

@rpc("authority", "call_local", "reliable")
func _set_occupant(who: int, revealed: bool) -> void:
	var previous := occupant
	occupant = who
	var t := create_tween()
	t.tween_property(door_pivot, "rotation:y", -1.6, 0.25)
	t.tween_interval(0.35)
	t.tween_property(door_pivot, "rotation:y", 0.0, 0.3)
	Sfx.play_at("locker_open", global_position + Vector3(0, 1, 0), 0.0 if revealed else -6.0)
	var game = get_tree().get_first_node_in_group("game")
	if game:
		game.on_locker_changed(self, previous, who, revealed)
