## Headless smoke test: godot --headless --path . -s tests/test_runtime.gd
## Builds a solo match, counts content, raycasts every stair flight and walks a
## player bot up stairwell A from floor 0 to floor 2.
extends SceneTree

var game: Node
var frames := 0
var phase := 0
var bot: CharacterBody3D
var fails := 0

func _initialize() -> void:
	call_deferred("_go")

func _go() -> void:
	var net = root.get_node("/root/Net")
	net.solo()
	net.match_config = {"seed": 12345, "seeker": 0, "tasks": ["power", "server", "radio"], "exit": "exit_main"}
	change_scene_to_file("res://scenes/main/game.tscn")

func check(cond: bool, msg: String) -> void:
	print(("PASS " if cond else "FAIL ") + msg)
	if not cond:
		fails += 1

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	return root.get_world_3d().direct_space_state.intersect_ray(q)

func _process(_d: float) -> bool:
	frames += 1
	if frames == 10:
		game = current_scene
		var b = game.builder
		print("rooms=%d doors=%d lockers=%d lights=%d tasks=%d" % [b.rooms.size(), b.doors.size(), b.lockers.size(), b.lights.size(), game.tasks.size()])
		check(b.rooms.size() >= 40, "school has 40+ rooms")
		check(b.doors.size() >= 40, "doors spawned")
		check(game.tasks.size() == 3, "3 tasks")
		# floors exist on every storey in the corridor
		for f in 3:
			var h := _ray(Vector3(30, f * 3.6 + 1.5, 10.2), Vector3(30, f * 3.6 - 1.0, 10.2))
			check(not h.is_empty() and absf(h.position.y - f * 3.6) < 0.06, "corridor floor F%d at y=%.2f" % [f, f * 3.6])
		# every stair flight has walkable collision at mid-run
		for o in [Vector2(0, 6), Vector2(0, 44)]:
			for f in 2:
				var y0 := f * 3.6
				var hit := _ray(Vector3(o.x + 4.7, y0 + 2.5, o.y + 1.4), Vector3(o.x + 4.7, y0 - 0.5, o.y + 1.4))
				check(not hit.is_empty() and absf(hit.position.y - (y0 + 0.9)) < 0.25, "flight1 stairwell %s F%d mid y=%.2f" % [o, f, hit.position.y if hit else -1.0])
		bot = game.local_player
		bot.global_position = Vector3(7.5, 0.1, 7.4)
		bot.yaw = -PI * 0.5  # face -x (towards flight 1)
	if frames > 10 and frames < 1800 and bot:
		_drive_bot()
	if frames == 1800:
		print("bot final pos ", bot.global_position)
		check(bot.global_position.y > 7.0, "bot climbed to floor 3 (y=%.2f)" % bot.global_position.y)
		var fps_ok := Engine.get_frames_per_second() >= 0
		check(fps_ok, "no crash after 1800 frames")
		print("RESULT fails=%d" % fails)
		quit(1 if fails else 0)
	return false

# simple waypoint driver: up flight1, across landing, up flight2, repeat
var wp := 0
func _drive_bot() -> void:
	var pts := [Vector3(2.4, 0, 1.4), Vector3(1.5, 0, 4.6), Vector3(7.6, 0, 4.6), Vector3(7.6, 0, 1.4)]
	var level := int(round(bot.global_position.y / 3.6 * 2.0))
	var target: Vector3 = Vector3(0, 0, 6) + pts[wp % 4]
	var to := target - bot.global_position
	to.y = 0
	if to.length() < 0.5:
		wp += 1
		return
	bot.yaw = atan2(-to.x, -to.z)
	var dir := to.normalized() * 2.6
	bot.velocity.x = dir.x
	bot.velocity.z = dir.z
	if not bot.is_on_floor():
		bot.velocity.y -= 18.0 / 60.0
	bot.move_and_slide()
