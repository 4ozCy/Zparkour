class_name UIKit
extends RefCounted
## Theme and small widget builders shared by every screen. One accent per screen (orange); cyan marks
## live traversal state. Buttons lift on hover, sink on press and play their own sounds.

const ORANGE := Color(0.95, 0.45, 0.14)
const CYAN := Color(0.15, 0.86, 0.86)
const INK := Color(0.06, 0.07, 0.09, 0.92)
const PANEL := Color(0.08, 0.09, 0.12, 0.9)
const LINE := Color(0.32, 0.34, 0.4)
const TEXT := Color(0.96, 0.96, 0.95)
const MUTED := Color(0.68, 0.7, 0.74)
const GOLD := Color(1.0, 0.78, 0.2)
const SILVER := Color(0.8, 0.84, 0.9)
const BRONZE := Color(0.82, 0.5, 0.28)

static var font_semi: Font = preload("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
static var font_bold: Font = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")
static var font_xbold: Font = preload("res://assets/fonts/BarlowCondensed-ExtraBold.ttf")


static func ts() -> float:
	return Settings.text_scale()


static func sb(bg: Color, border := Color(0, 0, 0, 0), bw := 0, radius := 6, skew := 0.0, margin := Vector2(16, 10)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.skew = Vector2(skew, 0)
	s.content_margin_left = margin.x
	s.content_margin_right = margin.x
	s.content_margin_top = margin.y
	s.content_margin_bottom = margin.y
	s.anti_aliasing = true
	return s


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font_semi
	t.default_font_size = int(22 * ts())
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(0.5, 0.5, 0.55))
	t.set_font("font", "Button", font_bold)
	t.set_font_size("font_size", "Button", int(24 * ts()))
	var normal := sb(Color(0.1, 0.11, 0.14, 0.92), LINE, 1, 4, 0.14, Vector2(22, 10))
	var hover := sb(Color(0.15, 0.16, 0.2, 0.95), ORANGE, 2, 4, 0.14, Vector2(22, 10))
	var pressed := sb(ORANGE.darkened(0.25), ORANGE, 2, 4, 0.14, Vector2(22, 10))
	var disabled := sb(Color(0.08, 0.08, 0.1, 0.7), Color(0.2, 0.2, 0.24), 1, 4, 0.14, Vector2(22, 10))
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("focus", "Button", sb(Color(0, 0, 0, 0), CYAN, 2, 4, 0.14, Vector2(22, 10)))
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_stylebox("panel", "PanelContainer", sb(PANEL, LINE, 1, 8, 0.0, Vector2(26, 20)))
	t.set_stylebox("panel", "Panel", sb(PANEL, LINE, 1, 8))
	# Sliders.
	t.set_stylebox("slider", "HSlider", sb(Color(0.2, 0.21, 0.25), Color(0, 0, 0, 0), 0, 4, 0.0, Vector2(0, 4)))
	t.set_stylebox("grabber_area", "HSlider", sb(ORANGE, Color(0, 0, 0, 0), 0, 4, 0.0, Vector2(0, 4)))
	t.set_stylebox("grabber_area_highlight", "HSlider", sb(ORANGE.lightened(0.15), Color(0, 0, 0, 0), 0, 4, 0.0, Vector2(0, 4)))
	var grab := _circle_tex(26, Color.WHITE)
	t.set_icon("grabber", "HSlider", grab)
	t.set_icon("grabber_highlight", "HSlider", _circle_tex(26, Color(1, 0.85, 0.7)))
	t.set_stylebox("scroll", "VScrollBar", sb(Color(0.15, 0.16, 0.2, 0.6), Color(0, 0, 0, 0), 0, 4, 0.0, Vector2(6, 0)))
	t.set_stylebox("grabber", "VScrollBar", sb(Color(0.5, 0.52, 0.58), Color(0, 0, 0, 0), 0, 4, 0.0, Vector2(6, 0)))
	t.set_stylebox("grabber_highlight", "VScrollBar", sb(ORANGE, Color(0, 0, 0, 0), 0, 4, 0.0, Vector2(6, 0)))
	t.set_stylebox("grabber_pressed", "VScrollBar", sb(ORANGE, Color(0, 0, 0, 0), 0, 4, 0.0, Vector2(6, 0)))
	return t


static func _circle_tex(size: int, c: Color) -> Texture2D:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var r := size * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			img.set_pixel(x, y, Color(c.r, c.g, c.b, clampf(r - d, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


static func label(text: String, size := 22, color := TEXT, font: Font = null, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", int(size * ts()))
	l.add_theme_color_override("font_color", color)
	if font:
		l.add_theme_font_override("font", font)
	l.horizontal_alignment = align
	l.add_theme_constant_override("outline_size", 0)
	return l


## A button that animates and sounds on hover, focus and press.
static func button(text: String, hero := false, min_h := 60) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	b.focus_mode = Control.FOCUS_ALL
	if hero:
		b.add_theme_stylebox_override("normal", sb(ORANGE.darkened(0.08), ORANGE.lightened(0.2), 2, 4, 0.14, Vector2(26, 12)))
		b.add_theme_stylebox_override("hover", sb(ORANGE, Color.WHITE, 2, 4, 0.14, Vector2(26, 12)))
		b.add_theme_stylebox_override("pressed", sb(ORANGE.darkened(0.3), Color.WHITE, 2, 4, 0.14, Vector2(26, 12)))
		b.add_theme_font_size_override("font_size", int(28 * ts()))
		b.add_theme_font_override("font", font_xbold)
	b.mouse_entered.connect(func(): _hover(b, true))
	b.mouse_exited.connect(func(): _hover(b, false))
	b.focus_entered.connect(func():
		Sfx.play("ui_move")
		_hover(b, true))
	b.focus_exited.connect(func(): _hover(b, false))
	b.button_down.connect(func(): _press(b))
	b.resized.connect(func(): b.pivot_offset = b.size * 0.5)
	return b


static func _hover(b: Control, on: bool) -> void:
	if not is_instance_valid(b) or not b.is_inside_tree():
		return
	var tw := b.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(b, "scale", Vector2.ONE * (1.035 if on else 1.0), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


static func _press(b: Control) -> void:
	if not b.is_inside_tree():
		return
	var tw := b.create_tween()
	tw.tween_property(b, "scale", Vector2.ONE * 0.95, 0.05)
	tw.tween_property(b, "scale", Vector2.ONE * 1.035, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Stagger children in (30-50 ms apart) with a short rise and fade.
static func stagger_in(container: Control, delay := 0.04) -> void:
	var i := 0
	for c in container.get_children():
		if c is Control and c.visible:
			var ctl: Control = c
			ctl.modulate.a = 0.0
			var tw := ctl.create_tween()
			tw.tween_interval(i * delay)
			tw.tween_property(ctl, "modulate:a", 1.0, 0.18).set_ease(Tween.EASE_OUT)
			i += 1


static func spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


## Medal mark: a coloured disc with a letter and a ring pattern, so it never relies on colour alone.
static func medal_icon(level: int, size := 34) -> Control:
	var c := MedalIcon.new()
	c.level = level
	c.custom_minimum_size = Vector2(size, size)
	return c


class MedalIcon extends Control:
	var level := 0
	func _draw() -> void:
		var r := size.x * 0.5
		var col: Color = [Color(0.3, 0.3, 0.33), UIKit.BRONZE, UIKit.SILVER, UIKit.GOLD][level]
		draw_circle(Vector2(r, r), r, col.darkened(0.45))
		draw_circle(Vector2(r, r), r - 3.0, col)
		for i in level:
			draw_arc(Vector2(r, r), r - 6.0 - i * 3.5, 0, TAU, 24, col.darkened(0.35), 1.5, true)
		var letter: String = ["-", "B", "S", "G"][level]
		var f: Font = UIKit.font_xbold
		var fs := int(r * 1.1)
		var w := f.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(r - w * 0.5, r + fs * 0.36), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.1, 0.08, 0.06))
