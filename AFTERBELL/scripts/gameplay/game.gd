## Match controller (scene root "Game"). Builds the school, spawns players, runs the
## host-authoritative match: 60 s preparation (seeker locked in a waiting room), hunt
## with HOLD captures, three random tasks, exit opening, escape, win/lose and rematch.
extends Node3D

const PlayerScript := preload("res://scripts/players/player.gd")
const HudScript := preload("res://scripts/UI/hud.gd")
const TaskScript := preload("res://scripts/objectives/task_station.gd")

const PREP_TIME := 60.0
const HUNT_TIME := 600.0
const CAPTURE_TIME := 3.0
const CAPTURE_RANGE := 2.1
const CAPTURE_BREAK := 2.6

var builder: SchoolBuilder
var players := {}            # peer_id -> player node
var local_player: Node
var hud: Node
var env: Environment
var moon: DirectionalLight3D
var phase := "prep"          # prep | hunt | end
var time_left := PREP_TIME
var cfg := {}
var tasks := {}              # task_id -> station node
var exit_open := false
var exit_zone: Area3D
var solo := false
# host-only state
var _captures := {}          # seeker id -> {target, t}
var _holds := {}             # task_id -> peer id
var _hold_far := {}          # task_id -> seconds the holder was out of range
var _sync_t := 0.0
var _event_t := 20.0
var _flicker: Array = []

func _ready() -> void:
	name = "Game"
	add_to_group("game")
	cfg = Net.match_config.duplicate()
	if cfg.is_empty():
		cfg = {"seed": randi(), "seeker": 0, "tasks": ["power", "server", "radio"], "exit": "exit_main"}
	solo = int(cfg["seeker"]) == 0
	time_left = float(cfg.get("prep", PREP_TIME))
	_environment()
	builder = SchoolBuilder.new()
	builder.build(self, int(cfg["seed"]))
	for l in builder.lights:
		if (l[0] as OmniLight3D).has_meta("flicker"):
			_flicker.append(l[0])
	hud = CanvasLayer.new()
	hud.set_script(HudScript)
	add_child(hud)
	hud.game = self
	_spawn_players()
	_spawn_tasks()
	Sfx.loop("school_night", self, -8.0)
	Sfx.loop("wind", self, -20.0)
	if randf() < 0.5:
		Sfx.loop("rain", self, -18.0)
	hud.set_role(local_player.is_seeker, solo)
	hud.update_tasks(tasks)
	if not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if solo:
		phase = "hunt"
		time_left = HUNT_TIME
		hud.toast("Режим исследования: выполни 3 задания и выберись из школы.")
	else:
		hud.toast("Искатель заперт на 60 секунд. Прячьтесь!" if not local_player.is_seeker else "Ты ИСКАТЕЛЬ. Через 60 секунд двери откроются.")

func _environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.015, 0.02, 0.04)
	sm.sky_horizon_color = Color(0.06, 0.07, 0.1)
	sm.ground_horizon_color = Color(0.04, 0.04, 0.05)
	sm.ground_bottom_color = Color(0.01, 0.01, 0.01)
	sm.sun_angle_max = 2.0
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.36, 0.48)
	env.ambient_light_energy = 0.22
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.06, 0.08)
	env.fog_density = 0.012
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.05
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.85
	env.adjustment_contrast = 1.08
	we.environment = env
	add_child(we)
	moon = DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-38, 35, 0)
	moon.light_color = Color(0.62, 0.7, 0.95)
	moon.light_energy = 0.32
	add_child(moon)
	Settings.apply_graphics(get_viewport(), env, moon)
	Settings.changed.connect(func(): Settings.apply_graphics(get_viewport(), env, moon))

func _spawn_players() -> void:
	var holder := Node3D.new()
	holder.name = "Players"
	add_child(holder)
	var ids: Array = Net.roster.keys()
	if ids.is_empty():
		ids = [1]
	ids.sort()
	var spawns := _hider_spawns()
	var i := 0
	for id in ids:
		var p := CharacterBody3D.new()
		p.set_script(PlayerScript)
		var seeker := int(id) == int(cfg["seeker"])
		var local := int(id) == multiplayer.get_unique_id()
		var pname: String = Net.roster.get(id, {"name": "Игрок"})["name"]
		p.setup(int(id), seeker, local, pname)
		holder.add_child(p)
		p.game = self
		if seeker:
			p.global_position = builder.waiting_room
		else:
			p.global_position = spawns[i % spawns.size()]
			i += 1
		p.yaw = PI
		players[int(id)] = p
		if local:
			local_player = p
			p.hud = hud
	if local_player == null:
		local_player = players.values()[0]

func _hider_spawns() -> Array:
	# deep in the school, away from the entrance hall where the seeker appears
	return [Vector3(42.0, 0.05, 4.5), Vector3(50.0, 0.05, 4.5), Vector3(4.2, 0.05, 40.0), Vector3(12.5, 0.05, 4.2)]

func respawn_point(p) -> Vector3:
	return builder.waiting_room if p.is_seeker and phase == "prep" else Vector3(32, 0.1, 10.2)

func _spawn_tasks() -> void:
	var defs := {
		"power": [Vector3(63.6, 0.0, 3.0), -PI * 0.5, "Восстановить электричество", 9.0],
		"server": [Vector3(41.0, 3.6, 7.6), PI, "Запустить сервер", 11.0],
		"radio": [Vector3(30.0, 3.6, 0.6), 0.0, "Восстановить связь", 10.0],
		"security": [Vector3(9.0, 0.0, 4.0), PI * 0.5, "Сигнализация охраны", 8.0],
		"generator": [Vector3(4.2, 7.2, 40.5), PI * 0.5, "Запустить генератор", 12.0],
	}
	for t in cfg["tasks"]:
		var d: Array = defs[t]
		var st := StaticBody3D.new()
		st.set_script(TaskScript)
		add_child(st)
		st.setup(t, d[2], d[3], d[0], d[1])
		tasks[t] = st

# ------------------------------------------------------------------ main loop
func _process(delta: float) -> void:
	if phase != "end":
		time_left = max(0.0, time_left - delta)
	hud.set_timer(phase, time_left)
	_atmosphere(delta)
	if multiplayer.is_server():
		_host_tick(delta)

func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		_host_captures(delta)
		_host_tasks(delta)

func _host_tick(delta: float) -> void:
	_sync_t -= delta
	if _sync_t <= 0.0:
		_sync_t = 1.0
		if Net.is_online():
			_sync_phase.rpc(phase, time_left)
	if phase == "prep" and time_left <= 0.0:
		_begin_hunt.rpc()
		var s = players.get(int(cfg["seeker"]))
		if s:
			s.teleport.rpc(builder.seeker_spawn, PI)
	elif phase == "hunt":
		if time_left <= 0.0:
			_end_match.rpc("seeker", "Время вышло. Школа не отпустила никого.")
		else:
			_check_victory()

@rpc("authority", "call_remote", "unreliable")
func _sync_phase(p: String, t: float) -> void:
	phase = p
	time_left = t

@rpc("authority", "call_local", "reliable")
func _begin_hunt() -> void:
	phase = "hunt"
	time_left = HUNT_TIME
	Sfx.play("announce_chime", -4.0)
	hud.toast("Искатель вышел на охоту." if not local_player.is_seeker else "Двери открыты. Найди их.")

func _check_victory() -> void:
	var alive_hiders := 0
	var escaped := 0
	for p in players.values():
		if p.is_seeker:
			continue
		if p.escaped:
			escaped += 1
		elif p.alive:
			alive_hiders += 1
	if alive_hiders == 0:
		if escaped > 0:
			_end_match.rpc("hiders", "Прячущиеся сбежали: %d." % escaped)
		elif not solo:
			_end_match.rpc("seeker", "Искатель поймал всех.")

# ------------------------------------------------------------------ capture (host validated)
func capture_input(pressed: bool) -> void:
	_capture_req.rpc_id(1, pressed)

@rpc("any_peer", "call_local", "reliable")
func _capture_req(pressed: bool) -> void:
	if not multiplayer.is_server():
		return
	var sid := multiplayer.get_remote_sender_id()
	if sid == 0:
		sid = 1
	var s = players.get(sid)
	if s == null or not s.is_seeker or phase != "hunt":
		return
	if not pressed:
		if _captures.has(sid):
			_captures.erase(sid)
			_capture_progress.rpc(sid, 0, 0.0)
		return
	var target = _capture_target(s, CAPTURE_RANGE)
	if target:
		_captures[sid] = {"target": target.peer_id, "t": 0.0}
		_capture_started.rpc(target.peer_id)

func _capture_target(s, rng: float):
	var best = null
	var best_d := rng
	var fwd: Vector3 = -s.global_transform.basis.z
	for p in players.values():
		if p.is_seeker or not p.alive or p.escaped or p.hidden_in != null:
			continue
		var to: Vector3 = p.global_position - s.global_position
		var d := to.length()
		if d > best_d or fwd.dot(to.normalized()) < 0.35:
			continue
		var q := PhysicsRayQueryParameters3D.create(s.global_position + Vector3(0, 1.5, 0), p.global_position + Vector3(0, 1.2, 0), 1)
		if get_world_3d().direct_space_state.intersect_ray(q):
			continue
		best = p
		best_d = d
	return best

func _host_captures(delta: float) -> void:
	for sid in _captures.keys():
		var c: Dictionary = _captures[sid]
		var s = players.get(sid)
		var t = players.get(int(c["target"]))
		if s == null or t == null or not t.alive or t.hidden_in != null or s.global_position.distance_to(t.global_position) > CAPTURE_BREAK:
			_captures.erase(sid)
			_capture_progress.rpc(sid, 0, 0.0)
			continue
		c["t"] += delta
		_capture_progress.rpc(sid, t.peer_id, c["t"] / CAPTURE_TIME)
		if c["t"] >= CAPTURE_TIME:
			_captures.erase(sid)
			_eliminate.rpc(t.peer_id)

@rpc("authority", "call_local", "reliable")
func _capture_started(target: int) -> void:
	if target == multiplayer.get_unique_id():
		Sfx.play("stinger", -2.0, "Music")
		hud.toast("Тебя схватили! Вырывайся — беги!")

@rpc("authority", "call_local", "unreliable")
func _capture_progress(seeker: int, target: int, k: float) -> void:
	if seeker == multiplayer.get_unique_id() or target == multiplayer.get_unique_id():
		hud.set_capture(k)

@rpc("authority", "call_local", "reliable")
func _eliminate(id: int) -> void:
	var p = players.get(id)
	if p == null:
		return
	if p.hidden_in:
		p.hidden_in.occupant = 0
	p.set_spectator()
	Sfx.play_at("caught", p.global_position + Vector3(0, 1, 0), 0.0)
	hud.set_capture(0.0)
	hud.toast(("%s пойман." % p.display_name) if p != local_player else "Тебя поймали. Ты наблюдаешь за матчем.")
	if p == local_player:
		hud.set_spectating(true)

# ------------------------------------------------------------------ hiding hooks
func can_hide(id: int, _locker) -> bool:
	var p = players.get(id)
	return p != null and not p.is_seeker and p.alive

func on_locker_changed(locker, previous: int, who: int, revealed: bool) -> void:
	if previous != 0 and players.has(previous):
		if players[previous].is_local:
			players[previous].leave_hide()
		players[previous].hidden_in = null
		if revealed and players[previous] == local_player:
			Sfx.play("stinger", -2.0, "Music")
			hud.toast("Тебя нашли в шкафчике!")
	if who != 0 and players.has(who):
		var p = players[who]
		if p.is_local:
			p.enter_hide(locker)
		else:
			p.hidden_in = locker
		if multiplayer.is_server():
			for sid in _captures.keys():
				if int(_captures[sid]["target"]) == who:
					_captures.erase(sid)

# ------------------------------------------------------------------ tasks (host validated)
func task_hold(task_id: String, pressed: bool) -> void:
	_task_req.rpc_id(1, task_id, pressed)

func local_hold_release() -> void:
	for t in tasks.keys():
		if _local_holding == t:
			task_hold(t, false)
	_local_holding = ""
var _local_holding := ""
func local_hold_begin(task_id: String) -> void:
	_local_holding = task_id
	task_hold(task_id, true)

@rpc("any_peer", "call_local", "reliable")
func _task_req(task_id: String, pressed: bool) -> void:
	if not multiplayer.is_server() or not tasks.has(task_id):
		return
	var sid := multiplayer.get_remote_sender_id()
	if sid == 0:
		sid = 1
	var p = players.get(sid)
	if p == null or p.is_seeker or not p.alive or tasks[task_id].done:
		return
	if pressed:
		_holds[task_id] = sid
		_hold_far[task_id] = 0.0
	elif _holds.get(task_id, 0) == sid:
		_holds.erase(task_id)
		_task_progress.rpc(task_id, tasks[task_id].progress, false)

func _host_tasks(delta: float) -> void:
	for task_id in _holds.keys():
		var st = tasks[task_id]
		var p = players.get(_holds[task_id])
		if p == null or not p.alive or phase == "end":
			_holds.erase(task_id)
			_task_progress.rpc(task_id, st.progress, false)
			continue
		# Positions arrive 15x/s, so tolerate short desync before cancelling a hold.
		if p.global_position.distance_to(st.global_position) > 2.6:
			_hold_far[task_id] = _hold_far.get(task_id, 0.0) + delta
			if _hold_far[task_id] > 0.6:
				_holds.erase(task_id)
				_task_progress.rpc(task_id, st.progress, false)
			continue
		_hold_far[task_id] = 0.0
		st.progress = min(1.0, st.progress + delta / st.duration)
		_task_progress.rpc(task_id, st.progress, true)
		if st.progress >= 1.0:
			_holds.erase(task_id)
			_task_done.rpc(task_id)

@rpc("authority", "call_local", "unreliable")
func _task_progress(task_id: String, k: float, active: bool) -> void:
	var st = tasks.get(task_id)
	if st:
		st.progress = k
		st.set_active(active)
		if local_player.focus_node() == st:
			hud.set_task_progress(k if active else -1.0)

@rpc("authority", "call_local", "reliable")
func _task_done(task_id: String) -> void:
	var st = tasks[task_id]
	st.complete()
	hud.update_tasks(tasks)
	hud.set_task_progress(-1.0)
	hud.toast("Задание выполнено: " + st.title)
	if task_id == "power":
		for l in builder.lights:
			if l[1] == "corridor":
				(l[0] as OmniLight3D).light_energy = 0.9
	if multiplayer.is_server():
		var all_done := true
		for t in tasks.values():
			all_done = all_done and t.done
		if all_done:
			_open_exit.rpc(cfg["exit"])

@rpc("authority", "call_local", "reliable")
func _open_exit(kind: String) -> void:
	exit_open = true
	var names := {"exit_main": "главный вход", "exit_courtyard": "выход во двор", "exit_gym": "запасной выход спортзала"}
	hud.toast("ВСЕ ЗАДАНИЯ ВЫПОЛНЕНЫ. Открыт: " + names.get(kind, kind) + ". Бегите!")
	Sfx.play("alarm", -10.0)
	var zone_pos := {"exit_main": Vector3(32, 1, -3.5), "exit_courtyard": Vector3(32, 1, 14.5), "exit_gym": Vector3(66.5, 1, 20.8)}
	for d in get_tree().get_nodes_in_group("doors"):
		if d.kind == kind and multiplayer.is_server():
			d.host_set(true, false)
	exit_zone = Area3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(4, 3, 3)
	cs.shape = bs
	exit_zone.add_child(cs)
	exit_zone.collision_mask = 2
	add_child(exit_zone)
	exit_zone.global_position = zone_pos[kind]
	var beacon := OmniLight3D.new()
	beacon.light_color = Color(0.3, 1.0, 0.45)
	beacon.light_energy = 2.0
	beacon.omni_range = 6.0
	exit_zone.add_child(beacon)
	hud.set_exit_target(zone_pos[kind])
	if multiplayer.is_server():
		exit_zone.body_entered.connect(_on_exit_entered)

func _on_exit_entered(body: Node) -> void:
	if body in players.values() and not body.is_seeker and body.alive and not body.escaped:
		_escaped.rpc(body.peer_id)

@rpc("authority", "call_local", "reliable")
func _escaped(id: int) -> void:
	var p = players[id]
	p.escaped = true
	p.set_spectator()
	p.escaped = true
	hud.toast("%s сбежал!" % p.display_name if p != local_player else "Ты выбрался!")
	if p == local_player:
		hud.set_spectating(true)

# ------------------------------------------------------------------ end / disconnect
@rpc("authority", "call_local", "reliable")
func _end_match(winner: String, text: String) -> void:
	if phase == "end":
		return
	phase = "end"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var won: bool = (winner == "seeker") == bool(local_player.is_seeker)
	Sfx.play("task_done" if won else "caught", 0.0, "Music")
	hud.show_end("ПОБЕДА" if won else "ПОРАЖЕНИЕ", text, multiplayer.is_server() and not solo)

func host_player_left(id: int) -> void:
	_player_left.rpc(id)
	if id == int(cfg["seeker"]) and phase != "end":
		_end_match.rpc("hiders", "Искатель отключился.")

@rpc("authority", "call_local", "reliable")
func _player_left(id: int) -> void:
	var p = players.get(id)
	if p:
		for l in get_tree().get_nodes_in_group("lockers"):
			if l.occupant == id:
				l.occupant = 0
		hud.toast("%s отключился." % p.display_name)
		players.erase(id)
		p.queue_free()

func rematch() -> void:
	if multiplayer.is_server():
		Net.host_start_match()

func quit_to_menu() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Net.leave()
	get_tree().change_scene_to_file("res://scenes/main/main.tscn")

# ------------------------------------------------------------------ atmosphere (local only, never reveals players)
func _atmosphere(delta: float) -> void:
	for l in _flicker:
		if randf() < delta * 3.0:
			l.light_energy = 0.0 if randf() < 0.3 else 0.55
	_event_t -= delta
	if _event_t > 0.0:
		return
	_event_t = randf_range(25.0, 60.0)
	var p: Vector3 = local_player.global_position
	var ang := randf() * TAU
	var where := p + Vector3(cos(ang), 0, sin(ang)) * randf_range(12.0, 22.0)
	match randi() % 4:
		0: Sfx.play_at("creak", where + Vector3(0, 2, 0), -4.0, 30.0)
		1: Sfx.play_at("distant_bang", where, -6.0, 40.0)
		2: Sfx.play_at("distant_steps", where, -10.0, 25.0)
		3:
			Sfx.play("flicker", -12.0)
			for l in builder.lights:
				var ol: OmniLight3D = l[0]
				if ol.global_position.distance_to(p) < 15.0 and ol.light_energy > 0.0:
					var e := ol.light_energy
					ol.light_energy = 0.0
					get_tree().create_timer(randf_range(0.4, 1.5)).timeout.connect(func(): ol.light_energy = e)
