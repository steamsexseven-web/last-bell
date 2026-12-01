## Main menu, LAN room browser, lobby and settings (scene root of main.tscn).
extends Control

var _pages := {}
var _lobby_list: VBoxContainer
var _rooms_box: VBoxContainer
var _ip: LineEdit
var _status: Label
var _start_btn: Button
var _ready_btn: Button
var _music: Node

func _ready() -> void:
	theme = UIStyle.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var bg := ColorRect.new()
	bg.color = Color(0.015, 0.016, 0.02)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var grad := TextureRect.new()
	var gt := GradientTexture2D.new()
	gt.gradient = Gradient.new()
	gt.gradient.set_color(0, Color(0.25, 0.08, 0.06, 0.35))
	gt.gradient.set_color(1, Color(0, 0, 0, 0))
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.75, 0.4)
	gt.fill_to = Vector2(1.3, 1.0)
	grad.texture = gt
	grad.set_anchors_preset(Control.PRESET_FULL_RECT)
	grad.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(grad)
	_music = Sfx.loop("menu_theme", self, -8.0, false, "Music")
	_status = UIStyle.label("", 18, UIStyle.ACCENT)
	_status.position = Vector2(80, 650)
	add_child(_status)
	_build_main()
	_build_join()
	_build_lobby()
	_build_settings()
	_show("main")
	Net.roster_changed.connect(_refresh_lobby)
	Net.joined.connect(func(): _show("lobby"))
	Net.connection_failed.connect(func(r): _status.text = r; _show("main"))
	Net.rooms_found.connect(_show_rooms)

func _page(name: String, title: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.position = Vector2(80, 80)
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	var t := UIStyle.label(title, 64 if name == "main" else 40)
	t.add_theme_constant_override("outline_size", 0)
	v.add_child(t)
	if name == "main":
		v.add_child(UIStyle.label("Последний звонок прозвенел. Школа не отпускает.", 18, UIStyle.DIM))
		var sp := Control.new()
		sp.custom_minimum_size = Vector2(0, 24)
		v.add_child(sp)
	_pages[name] = v
	return v

func _show(name: String) -> void:
	for k in _pages.keys():
		_pages[k].visible = k == name
	if name == "join":
		Net.start_discovery()
	else:
		Net.stop_discovery()

func _build_main() -> void:
	var v := _page("main", "AFTERBELL")
	v.add_child(UIStyle.button("Играть (исследование)", func(): Net.solo(); Net.match_config = {}; get_tree().change_scene_to_file("res://scenes/main/game.tscn")))
	v.add_child(UIStyle.button("Создать комнату", _host))
	v.add_child(UIStyle.button("Подключиться", func(): _show("join")))
	v.add_child(UIStyle.button("Настройки", func(): _show("settings")))
	v.add_child(UIStyle.button("Выход", func(): get_tree().quit()))

func _host() -> void:
	var err := Net.host()
	if err != OK:
		_status.text = "Не удалось создать комнату (порт %d занят?)" % Net.PORT
		return
	_status.text = ""
	_show("lobby")

func _build_join() -> void:
	var v := _page("join", "ПОДКЛЮЧИТЬСЯ")
	v.add_child(UIStyle.label("Комнаты в этой Wi-Fi сети:", 18, UIStyle.DIM))
	_rooms_box = VBoxContainer.new()
	v.add_child(_rooms_box)
	v.add_child(UIStyle.label("Или введите IP хоста:", 18, UIStyle.DIM))
	_ip = LineEdit.new()
	_ip.placeholder_text = "192.168.0.10"
	_ip.custom_minimum_size = Vector2(320, 50)
	v.add_child(_ip)
	v.add_child(UIStyle.button("Подключиться по IP", func(): _join(_ip.text)))
	v.add_child(UIStyle.button("Назад", func(): _show("main")))

func _show_rooms(rooms: Array) -> void:
	for c in _rooms_box.get_children():
		c.queue_free()
	for r in rooms:
		var ip: String = r["ip"]
		_rooms_box.add_child(UIStyle.button("%s  (%d/4)  %s" % [r["name"], r["count"], ip], func(): _join(ip)))

func _join(ip: String) -> void:
	if ip.strip_edges() == "":
		_status.text = "Введите IP"
		return
	_status.text = "Подключение к %s..." % ip
	if Net.join(ip) != OK:
		_status.text = "Ошибка подключения"

func _build_lobby() -> void:
	var v := _page("lobby", "ЛОББИ")
	_lobby_list = VBoxContainer.new()
	v.add_child(_lobby_list)
	_ready_btn = UIStyle.button("Готов", func(): Net.set_ready.rpc_id(1, not Net.roster.get(multiplayer.get_unique_id(), {"ready": false})["ready"]))
	v.add_child(_ready_btn)
	_start_btn = UIStyle.button("Начать матч", func(): Net.host_start_match())
	v.add_child(_start_btn)
	v.add_child(UIStyle.button("Покинуть", func(): Net.leave(); _show("main")))

func _refresh_lobby() -> void:
	if _lobby_list == null:
		return
	for c in _lobby_list.get_children():
		c.queue_free()
	var ip_text := ""
	if multiplayer.is_server() and Net.is_online():
		for a in IP.get_local_addresses():
			if a.begins_with("192.") or a.begins_with("10.") or a.begins_with("172."):
				ip_text = a
				break
		_lobby_list.add_child(UIStyle.label("Ваш IP: " + ip_text, 18, UIStyle.DIM))
	_lobby_list.add_child(UIStyle.label("Игроки: %d/4" % Net.roster.size(), 20))
	for id in Net.roster.keys():
		var r: Dictionary = Net.roster[id]
		_lobby_list.add_child(UIStyle.label(("●  " if r["ready"] else "○  ") + r["name"] + ("  (хост)" if int(id) == 1 else ""), 22))
	_start_btn.visible = multiplayer.is_server()
	_start_btn.disabled = Net.roster.size() < 2 or not Net.all_ready()
	_ready_btn.visible = not multiplayer.is_server()

func _build_settings() -> void:
	var v := _page("settings", "НАСТРОЙКИ")
	var name_edit := LineEdit.new()
	name_edit.placeholder_text = "Имя игрока"
	name_edit.text = Settings.get_v("player_name")
	name_edit.custom_minimum_size = Vector2(320, 50)
	name_edit.text_changed.connect(func(t): Settings.set_v("player_name", t.left(16)))
	v.add_child(name_edit)
	var gfx := UIStyle.button("Графика: " + Settings.profile(), func(): pass)
	gfx.pressed.connect(func(): Settings.set_v("graphics", (int(Settings.get_v("graphics")) + 1) % 4); gfx.text = "Графика: " + Settings.profile())
	v.add_child(gfx)
	for pair in [["sensitivity", "Чувствительность", 0.3, 3.0], ["master", "Громкость", 0.0, 1.0], ["music", "Музыка и атмосфера", 0.0, 1.0], ["sfx", "Эффекты", 0.0, 1.0]]:
		var h := HBoxContainer.new()
		var l := UIStyle.label(pair[1], 18)
		l.custom_minimum_size = Vector2(260, 0)
		h.add_child(l)
		var s := HSlider.new()
		s.min_value = pair[2]
		s.max_value = pair[3]
		s.step = 0.05
		s.value = float(Settings.get_v(pair[0]))
		s.custom_minimum_size = Vector2(260, 40)
		var key: String = pair[0]
		s.value_changed.connect(func(val): Settings.set_v(key, val))
		h.add_child(s)
		v.add_child(h)
	v.add_child(UIStyle.button("Назад", func(): _show("main")))
