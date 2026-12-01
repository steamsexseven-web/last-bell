## Persistent settings + graphics profiles + input map (autoload "Settings").
extends Node

signal changed

const PATH := "user://settings.cfg"
const PROFILES := ["LOW", "MEDIUM", "HIGH", "ULTRA"]

var data := {
	"graphics": 1, "sensitivity": 1.0, "invert_y": false, "master": 0.9, "music": 0.6, "sfx": 0.9,
	"player_name": "", "show_fps": false, "ui_scale": 1.0, "flashlight_range": 22.0,
}

func _ready() -> void:
	_load()
	_setup_input()
	if OS.has_feature("mobile") and not FileAccess.file_exists(PATH):
		data["graphics"] = 1

func get_v(key: String):
	return data.get(key)

func set_v(key: String, value) -> void:
	data[key] = value
	_save()
	changed.emit()

func profile() -> String:
	return PROFILES[clampi(int(data["graphics"]), 0, 3)]

func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for k in data.keys():
		data[k] = cfg.get_value("settings", k, data[k])

func _save() -> void:
	var cfg := ConfigFile.new()
	for k in data.keys():
		cfg.set_value("settings", k, data[k])
	cfg.save(PATH)

## Apply the graphics profile to a viewport + environment + moon light.
func apply_graphics(vp: Viewport, env: Environment, moon: DirectionalLight3D) -> void:
	var p := int(data["graphics"])
	vp.scaling_3d_scale = [0.6, 0.8, 1.0, 1.0][p]
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][p]
	vp.positional_shadow_atlas_size = [1024, 2048, 2048, 4096][p]
	if env:
		env.ssao_enabled = p >= 2
		env.glow_enabled = p >= 1
		env.fog_enabled = true
		env.volumetric_fog_enabled = false
		env.ssil_enabled = false
	if moon:
		moon.shadow_enabled = p >= 2
		moon.directional_shadow_max_distance = [0.0, 0.0, 40.0, 70.0][p]

func _setup_input() -> void:
	var map := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN], "move_left": [KEY_A], "move_right": [KEY_D],
		"run": [KEY_SHIFT], "crouch": [KEY_C, KEY_CTRL], "interact": [KEY_E], "flashlight": [KEY_F],
		"capture": [KEY_Q], "pause": [KEY_ESCAPE], "tasks": [KEY_TAB],
	}
	for action in map.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in map[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
	if not InputMap.has_action("capture_mouse"):
		InputMap.add_action("capture_mouse")
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_RIGHT
		InputMap.action_add_event("capture", mb)
