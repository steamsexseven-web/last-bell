## LAN loopback test (host side). Run together with test_net_client.gd:
##   godot --headless --path . -s tests/test_net_host.gd &
##   godot --headless --path . -s tests/test_net_client.gd
extends SceneTree
var net
var t := 0.0
var stage := 0
var fails := 0
var game

func _initialize() -> void:
	call_deferred("_go")

func _go() -> void:
	net = root.get_node("/root/Net")
	print("HOST listen: ", net.host())

func check(c: bool, m: String) -> void:
	print("HOST ", "PASS " if c else "FAIL ", m)
	if not c:
		fails += 1

func _process(d: float) -> bool:
	t += d
	match stage:
		0:
			if net.roster.size() == 2 and net.all_ready():
				check(true, "client joined and is ready (roster=%d)" % net.roster.size())
				net.host_start_match({"seeker": 1, "tasks": ["security", "power", "radio"], "prep": 3.0, "exit": "exit_main"})
				stage = 1
			elif t > 20:
				check(false, "client never joined"); _done()
		1:
			game = current_scene
			if game and game.name == "Game" and game.players.size() == 2:
				check(true, "match started with 2 players")
				stage = 2
		2:
			if game.phase == "hunt":
				var s = game.players[1]
				check(s.is_seeker and s.global_position.distance_to(game.builder.seeker_spawn) < 1.0, "seeker released at main entrance after prep")
				stage = 3
		3:
			if game.tasks["security"].done:
				check(true, "client completed task 'security' (host-validated)")
				stage = 4
			elif t > 50:
				check(false, "task not completed"); _done()
		4:
			var hider = null
			for p in game.players.values():
				if not p.is_seeker:
					hider = p
			var s = game.players[1]
			var to: Vector3 = hider.global_position - s.global_position
			s.global_position = hider.global_position + Vector3(1.2, 0, 0)
			s.yaw = atan2(1.0, 0.0)  # face -x towards the hider
			s.rotation.y = s.yaw
			game.capture_input(true)
			stage = 5
			t = 0.0
		5:
			if t > 4.0:
				var hider = null
				for p in game.players.values():
					if not p.is_seeker:
						hider = p
				check(not hider.alive, "HOLD capture eliminated the hider after 3 s")
				check(game.phase == "end", "match ended (seeker wins)")
				_done()
	return false

func _done() -> void:
	print("HOST RESULT fails=%d" % fails)
	quit(1 if fails else 0)
