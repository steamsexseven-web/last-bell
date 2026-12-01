## In-match HUD: timer, role, tasks, prompts, capture/task progress, end screen,
## and full touch controls (floating joystick, camera drag area, action buttons).
extends CanvasLayer

var game: Node
var _root: Control
var _timer: Label
var _role: Label
var _tasks: Label
var _prompt: Label
var _toast: Label
var _bar: ProgressBar
var _bar_label: Label
var _fps: Label
var _end: PanelContainer
var _pause: PanelContainer
var _locker: ColorRect
var _btn_capture: Button
var _btn := {}
var _exit_target = null
var _toast_t := 0.0
# touch state
var _joy_id := -1
var _joy_origin := Vector2.ZERO
var _joy_vec := Vector2.ZERO
var _look_id := -1
var _look_last := Vector2.ZERO
var _look_acc := Vector2.ZERO
var _interact_down := false
var _joy_base: Panel
var _joy_knob: Panel
var _touch := false

func _ready() -> void:
	layer = 10
	_touch = DisplayServer.is_touchscreen_available()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UIStyle.theme()
	add_child(_root)
	_locker = ColorRect.new()
	_locker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_locker.color = Color(0, 0, 0, 0.82)
	_locker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_locker.visible = false
	_root.add_child(_locker)
	var cross := ColorRect.new()
	cross.size = Vector2(4, 4)
	cross.color = Color(1, 1, 1, 0.5)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.position = -Vector2(2, 2)
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(cross)
	_timer = UIStyle.label("", 30)
	_timer.position = Vector2(24, 16)
	_root.add_child(_timer)
	_role = UIStyle.label("", 16, UIStyle.DIM)
	_role.position = Vector2(24, 56)
	_root.add_child(_role)
	_tasks = UIStyle.label("", 17)
	_tasks.position = Vector2(24, 84)
	_root.add_child(_tasks)
	_fps = UIStyle.label("", 14, Color(0.5, 1, 0.5))
	_fps.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_fps.position = Vector2(-120, 16)
	_root.add_child(_fps)
	_prompt = UIStyle.label("", 22)
	_prompt.set_anchors_preset(Control.PRESET_CENTER)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.size = Vector2(800, 30)
	_prompt.position = Vector2(-400, 40)
	_root.add_child(_prompt)
	_toast = UIStyle.label("", 22)
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD
	_toast.size = Vector2(900, 80)
	_toast.position = Vector2(-450, 120)
	_root.add_child(_toast)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.size = Vector2(320, 8)
	_bar.set_anchors_preset(Control.PRESET_CENTER)
	_bar.position = Vector2(-160, 80)
	_bar.max_value = 1.0
	_bar.visible = false
	_root.add_child(_bar)
	_build_touch()
	_build_end()
	_build_pause()

# ------------------------------------------------------------------ touch controls
func _build_touch() -> void:
	_joy_base = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.05)
	sb.border_color = Color(1, 1, 1, 0.25)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(80)
	_joy_base.add_theme_stylebox_override("panel", sb)
	_joy_base.size = Vector2(160, 160)
	_joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_base.visible = _touch
	_root.add_child(_joy_base)
	_joy_knob = Panel.new()
	var kb := sb.duplicate()
	kb.bg_color = Color(0.86, 0.83, 0.76, 0.35)
	kb.set_corner_radius_all(35)
	_joy_knob.add_theme_stylebox_override("panel", kb)
	_joy_knob.size = Vector2(70, 70)
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_base.add_child(_joy_knob)
	_reset_joy()
	var grid := [
		["interact", "ДЕЙСТВИЕ", Vector2(-150, -170), Vector2(126, 126)],
		["run", "БЕГ", Vector2(-290, -120), Vector2(110, 70)],
		["crouch", "ПРИСЕСТЬ", Vector2(-290, -205), Vector2(110, 70)],
		["flash", "ФОНАРЬ", Vector2(-150, -265), Vector2(126, 70)],
		["capture", "ЗАХВАТ", Vector2(-420, -165), Vector2(120, 120)],
		["pause", "II", Vector2(-80, 16), Vector2(60, 50)],
	]
	for g in grid:
		var b := Button.new()
		b.text = g[1]
		b.size = g[3]
		b.add_theme_font_size_override("font_size", 16)
		if g[0] == "pause":
			b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		else:
			b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		b.position = g[2]
		b.focus_mode = Control.FOCUS_NONE
		b.visible = _touch or g[0] == "pause"
		var id: String = g[0]
		b.button_down.connect(func(): _button(id, true))
		b.button_up.connect(func(): _button(id, false))
		_root.add_child(b)
		_btn[id] = b
	_btn_capture = _btn["capture"]

func _reset_joy() -> void:
	var vs := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1280, 720)
	_joy_base.position = Vector2(150, vs.y - 230)
	_joy_knob.position = Vector2(45, 45)
	_joy_base.modulate.a = 0.5

func _button(id: String, down: bool) -> void:
	var p = game.local_player if game else null
	if p == null:
		return
	match id:
		"interact": _interact_down = down
		"run":
			if down:
				p.run_toggle = not p.run_toggle
		"crouch":
			if down:
				p.toggle_crouch()
		"flash":
			if down:
				p.toggle_flashlight()
		"capture": game.capture_input(down)
		"pause":
			if down:
				toggle_pause()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var half := get_viewport().get_visible_rect().size.x * 0.45
		if event.pressed:
			if event.position.x < half and _joy_id == -1:
				_joy_id = event.index
				_joy_origin = event.position
				_joy_base.position = event.position - Vector2(80, 80)
				_joy_base.modulate.a = 1.0
			elif event.position.x >= half and _look_id == -1 and not _over_button(event.position):
				_look_id = event.index
				_look_last = event.position
		else:
			if event.index == _joy_id:
				_joy_id = -1
				_joy_vec = Vector2.ZERO
				_reset_joy()
			if event.index == _look_id:
				_look_id = -1
	elif event is InputEventScreenDrag:
		if event.index == _joy_id:
			var d: Vector2 = (event.position - _joy_origin).limit_length(70.0)
			_joy_knob.position = Vector2(45, 45) + d
			_joy_vec = d / 70.0
			if _joy_vec.length() < 0.12:
				_joy_vec = Vector2.ZERO
		elif event.index == _look_id:
			_look_acc += (event.position - _look_last) * 0.0045 / 2.0
			_look_last = event.position
	if event.is_action_pressed("pause"):
		toggle_pause()
	if game and game.local_player and not is_menu_open():
		var p = game.local_player
		if event.is_action_pressed("flashlight"):
			p.toggle_flashlight()
		if event.is_action_pressed("crouch"):
			p.toggle_crouch()
		if event.is_action_pressed("capture"):
			game.capture_input(true)
		if event.is_action_released("capture"):
			game.capture_input(false)

func _over_button(pos: Vector2) -> bool:
	for b in _btn.values():
		if b.visible and b.get_global_rect().has_point(pos):
			return true
	return false

func move_vector() -> Vector2:
	return _joy_vec

func take_look() -> Vector2:
	var l := _look_acc
	_look_acc = Vector2.ZERO
	return l

func interact_held() -> bool:
	return _interact_down

func is_menu_open() -> bool:
	return _pause.visible or _end.visible

# ------------------------------------------------------------------ info
func _process(delta: float) -> void:
	if _toast_t > 0.0:
		_toast_t -= delta
		_toast.modulate.a = clampf(_toast_t, 0.0, 1.0)
	_fps.text = ("%d FPS" % Engine.get_frames_per_second()) if Settings.get_v("show_fps") else ""
	if _exit_target != null and game and game.local_player:
		var d: float = game.local_player.global_position.distance_to(_exit_target)
		_role.text = _role_text + "   ·   выход: %d м" % int(d)

var _role_text := ""
func set_role(seeker: bool, solo: bool) -> void:
	_role_text = "Исследование" if solo else ("ИСКАТЕЛЬ" if seeker else "ПРЯЧУЩИЙСЯ")
	_role.text = _role_text
	_btn["capture"].visible = _touch and seeker
	_btn["flash"].visible = _touch

func set_timer(phase: String, t: float) -> void:
	var m := int(t) / 60
	var s := int(t) % 60
	match phase:
		"prep": _timer.text = "Подготовка  %d:%02d" % [m, s]
		"hunt": _timer.text = "%d:%02d" % [m, s]
		_: _timer.text = ""

func update_tasks(tasks: Dictionary) -> void:
	var lines := PackedStringArray()
	var done := 0
	for t in tasks.values():
		lines.append(("✓ " if t.done else "○ ") + t.title)
		done += int(t.done)
	_tasks.text = "Задания %d/%d\n" % [done, tasks.size()] + "\n".join(lines)

func set_prompt(text: String) -> void:
	_prompt.text = text

func toast(text: String) -> void:
	_toast.text = text
	_toast_t = 4.0 + text.length() * 0.03
	_toast.modulate.a = 1.0

func set_capture(k: float) -> void:
	_bar.visible = k > 0.0
	_bar.value = k
	_bar.modulate = Color(1, 0.35, 0.3)

func set_task_progress(k: float) -> void:
	_bar.visible = k >= 0.0
	_bar.value = max(k, 0.0)
	_bar.modulate = Color(0.5, 1, 0.6)

func set_locker_view(on: bool) -> void:
	_locker.visible = on

func set_exit_target(p: Vector3) -> void:
	_exit_target = p

func set_spectating(on: bool) -> void:
	if on:
		toast("Ты выбыл из раунда. Дождись конца матча.")

# ------------------------------------------------------------------ menus
func _panel(title: String) -> Array:
	var pc := PanelContainer.new()
	pc.set_anchors_preset(Control.PRESET_CENTER)
	pc.custom_minimum_size = Vector2(460, 0)
	pc.position = Vector2(-230, -180)
	pc.visible = false
	_root.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	pc.add_child(v)
	v.add_child(UIStyle.label(title, 34))
	return [pc, v]

func _build_pause() -> void:
	var r := _panel("ПАУЗА")
	_pause = r[0]
	var v: VBoxContainer = r[1]
	v.add_child(UIStyle.button("Продолжить", toggle_pause))
	v.add_child(UIStyle.button("Показывать FPS", func(): Settings.set_v("show_fps", not Settings.get_v("show_fps"))))
	v.add_child(UIStyle.button("Графика: сменить профиль", func(): Settings.set_v("graphics", (int(Settings.get_v("graphics")) + 1) % 4); toast("Графика: " + Settings.profile())))
	v.add_child(UIStyle.button("Выйти в меню", func(): game.quit_to_menu()))

func toggle_pause() -> void:
	if _end.visible:
		return
	_pause.visible = not _pause.visible
	if not _touch:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _pause.visible else Input.MOUSE_MODE_CAPTURED

var _end_title: Label
var _end_text: Label
var _end_rematch: Button
func _build_end() -> void:
	var r := _panel("")
	_end = r[0]
	var v: VBoxContainer = r[1]
	_end_title = v.get_child(0)
	_end_text = UIStyle.label("", 20)
	_end_text.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(_end_text)
	_end_rematch = UIStyle.button("Реванш", func(): game.rematch())
	v.add_child(_end_rematch)
	v.add_child(UIStyle.button("В главное меню", func(): game.quit_to_menu()))

func show_end(title: String, text: String, can_rematch: bool) -> void:
	_pause.visible = false
	_end_title.text = title
	_end_text.text = text
	_end_rematch.visible = can_rematch
	_end.visible = true
