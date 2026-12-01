## LAN loopback test (client side), see test_net_host.gd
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
	net.joined.connect(func(): net.set_ready.rpc_id(1, true))
	print("CLIENT join: ", net.join("127.0.0.1"))

func check(c: bool, m: String) -> void:
	print("CLIENT ", "PASS " if c else "FAIL ", m)
	if not c:
		fails += 1

func _process(d: float) -> bool:
	t += d
	match stage:
		0:
			game = current_scene
			if game and game.name == "Game" and game.local_player:
				check(not game.local_player.is_seeker, "client got the hider role")
				stage = 1
			elif t > 30:
				check(false, "match never started"); _done()
		1:
			if game.phase == "hunt":
				var st = game.tasks["security"]
				var p = game.local_player
				p.global_position = st.global_position + st.global_transform.basis.z * 1.0
				game.local_hold_begin("security")
				stage = 2
				t = 0.0
		2:
			if game.tasks["security"].done:
				check(true, "task done visible on client")
				game.local_hold_release()
				stage = 3
				t = 0.0
			elif t > 15:
				check(false, "task progress never finished on client"); _done()
		3:
			if not game.local_player.alive:
				check(true, "client saw itself captured")
				stage = 4
				t = 0.0
			elif t > 15:
				check(false, "never captured"); _done()
		4:
			if t > 1.0:
				check(game.phase == "end", "client sees match end")
				_done()
	return false

func _done() -> void:
	print("CLIENT RESULT fails=%d" % fails)
	quit(1 if fails else 0)
