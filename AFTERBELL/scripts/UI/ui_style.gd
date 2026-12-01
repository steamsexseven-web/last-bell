## Shared dark minimal UI theme built in code (no default grey Godot buttons).
class_name UIStyle
extends RefCounted

const BG := Color(0.03, 0.035, 0.045, 0.88)
const FG := Color(0.86, 0.83, 0.76)
const DIM := Color(0.55, 0.53, 0.5)
const ACCENT := Color(0.78, 0.22, 0.17)

static func theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 22
	var flat := func(c: Color, border: Color, bw := 1) -> StyleBoxFlat:
		var s := StyleBoxFlat.new()
		s.bg_color = c
		s.border_color = border
		s.set_border_width_all(bw)
		s.set_corner_radius_all(6)
		s.content_margin_left = 18
		s.content_margin_right = 18
		s.content_margin_top = 10
		s.content_margin_bottom = 10
		return s
	t.set_stylebox("normal", "Button", flat.call(Color(0.06, 0.065, 0.08, 0.75), Color(1, 1, 1, 0.1)))
	t.set_stylebox("hover", "Button", flat.call(Color(0.12, 0.12, 0.14, 0.9), Color(0.86, 0.83, 0.76, 0.5)))
	t.set_stylebox("pressed", "Button", flat.call(Color(0.3, 0.08, 0.06, 0.9), ACCENT))
	t.set_stylebox("focus", "Button", flat.call(Color(0, 0, 0, 0), Color(0.86, 0.83, 0.76, 0.35)))
	t.set_stylebox("disabled", "Button", flat.call(Color(0.05, 0.05, 0.05, 0.5), Color(1, 1, 1, 0.04)))
	t.set_color("font_color", "Button", FG)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", DIM)
	t.set_color("font_color", "Label", FG)
	t.set_stylebox("panel", "PanelContainer", flat.call(BG, Color(1, 1, 1, 0.07)))
	t.set_stylebox("normal", "LineEdit", flat.call(Color(0.02, 0.02, 0.025, 0.9), Color(1, 1, 1, 0.15)))
	t.set_color("font_color", "LineEdit", Color.WHITE)
	t.set_stylebox("background", "ProgressBar", flat.call(Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), 0))
	t.set_stylebox("fill", "ProgressBar", flat.call(FG, Color(0, 0, 0, 0), 0))
	return t

static func label(text: String, size := 22, color := FG) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

static func button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, 56)
	b.pressed.connect(func(): Sfx.play("click", -6.0, "SFX"); cb.call())
	b.mouse_entered.connect(func(): Sfx.play("hover", -14.0, "SFX"))
	return b
