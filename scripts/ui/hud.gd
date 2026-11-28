class_name HUD
extends Control
## In-play HUD. Reserved regions: flow chain top-left, timer and tutorial top-centre, pause top-right,
## speed bottom-centre, touch buttons in the bottom corners. One reward headline at a time; the HUD never
## shakes with the camera. Every element moves in and out.

var runner: Runner
var cam: Camera3D
var run: RunCtrl
var flow: Flow

var _flow_box: Control
var _chain_lbl: Label
var _mult_lbl: Label
var _trick_lbl: Label
var _banked_lbl: Label
var _timer_box: Control
var _timer_lbl: Label
var _cp_lbl: Label
var _split_lbl: Label
var _tut_box: PanelContainer
var _tut_title: Label
var _tut_hint: Label
var _count_lbl: Label
var _toast: Label
var _speed_lbl: Label
var _prompt: Label
var _pause_hint: Label
var _arrow: Control
var _lines: ColorRect
var _lines_mat: ShaderMaterial
var _trick_queue: Array = []
var _trick_t := 0.0
var _shown_chain := 0.0
var _chain_target := 0
var _toast_t := 0.0
var _lines_amount := 0.0
var mode := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UIKit.make_theme()
	_build()


func _build() -> void:
	# Speed lines: a cheap full-screen streak shader, faint and kept to the screen edges.
	_lines = ColorRect.new()
	_lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float amount = 0.0;
void fragment() {
	vec2 p = UV - 0.5;
	p.x *= 1.8;
	float r = length(p);
	float a = atan(p.y, p.x);
	float seg = floor(a * 38.0);
	float rnd = fract(sin(seg * 91.7) * 4375.85);
	float flick = step(0.62, fract(rnd + TIME * (0.8 + rnd)));
	float mask = smoothstep(0.42, 0.95, r);
	COLOR = vec4(1.0, 1.0, 1.0, flick * mask * amount * 0.22);
}"""
	_lines_mat = ShaderMaterial.new()
	_lines_mat.shader = sh
	_lines.material = _lines_mat
	add_child(_lines)
	# Flow chain, top-left.
	_flow_box = VBoxContainer.new()
	_flow_box.position = Vector2(34, 22)
	_flow_box.add_theme_constant_override("separation", -6)
	add_child(_flow_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_chain_lbl = _outlined("", 54, UIKit.TEXT, UIKit.font_xbold)
	_mult_lbl = _outlined("", 34, UIKit.ORANGE, UIKit.font_xbold)
	row.add_child(_chain_lbl)
	row.add_child(_mult_lbl)
	_flow_box.add_child(row)
	_trick_lbl = _outlined("", 30, UIKit.CYAN, UIKit.font_bold)
	_flow_box.add_child(_trick_lbl)
	_banked_lbl = _outlined("", 22, UIKit.MUTED, UIKit.font_semi)
	_flow_box.add_child(_banked_lbl)
	# Timer, top-centre.
	_timer_box = VBoxContainer.new()
	_timer_box.add_theme_constant_override("separation", -4)
	add_child(_timer_box)
	_timer_lbl = _outlined("0:00.00", 52, UIKit.TEXT, UIKit.font_xbold, HORIZONTAL_ALIGNMENT_CENTER)
	_cp_lbl = _outlined("", 24, UIKit.CYAN, UIKit.font_bold, HORIZONTAL_ALIGNMENT_CENTER)
	_split_lbl = _outlined("", 26, UIKit.TEXT, UIKit.font_bold, HORIZONTAL_ALIGNMENT_CENTER)
	_timer_box.add_child(_timer_lbl)
	_timer_box.add_child(_cp_lbl)
	_timer_box.add_child(_split_lbl)
	# Tutorial prompt, top-centre (only in the tutorial, where there is no timer).
	_tut_box = PanelContainer.new()
	add_child(_tut_box)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 2)
	_tut_box.add_child(tv)
	_tut_title = UIKit.label("", 30, UIKit.ORANGE, UIKit.font_xbold, HORIZONTAL_ALIGNMENT_CENTER)
	_tut_hint = UIKit.label("", 22, UIKit.TEXT, null, HORIZONTAL_ALIGNMENT_CENTER)
	_tut_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tv.add_child(_tut_title)
	tv.add_child(_tut_hint)
	_count_lbl = _outlined("", 150, UIKit.TEXT, UIKit.font_xbold, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_count_lbl)
	_toast = _outlined("", 26, UIKit.TEXT, UIKit.font_bold, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_toast)
	_speed_lbl = _outlined("", 26, UIKit.TEXT, UIKit.font_bold, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_speed_lbl)
	_prompt = _outlined("", 28, UIKit.CYAN, UIKit.font_bold, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_prompt)
	_pause_hint = _outlined("", 20, UIKit.MUTED, UIKit.font_semi, HORIZONTAL_ALIGNMENT_RIGHT)
	add_child(_pause_hint)
	_arrow = ArrowMark.new()
	_arrow.custom_minimum_size = Vector2(46, 46)
	_arrow.size = Vector2(46, 46)
	_arrow.pivot_offset = Vector2(23, 23)
	add_child(_arrow)
	set_mode("")


func _outlined(t: String, size: int, col: Color, f: Font, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := UIKit.label(t, size, col, f, align)
	l.add_theme_constant_override("outline_size", maxi(4, int(size * 0.12)))
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.05, 0.85))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func bind(r: Runner, c: Camera3D, rc: RunCtrl, f: Flow) -> void:
	runner = r
	cam = c
	run = rc
	flow = f
	flow.chain_changed.connect(_on_chain)
	flow.trick.connect(_on_trick)
	flow.chain_banked.connect(_on_banked)
	flow.chain_lost.connect(func(p):
		if p > 0:
			_flash_toast("Chain lost", Color(1.0, 0.45, 0.4)))
	run.hud_timer.connect(func(t): _timer_lbl.text = Courses.fmt_time(t))
	run.checkpoint_hit.connect(_on_cp)
	run.countdown.connect(_on_countdown)
	run.tutorial_step.connect(_on_tut)
	run.tutorial_done.connect(func(): _flash_toast("Tutorial complete", UIKit.GOLD, 3.0))
	run.notice.connect(func(t): _flash_toast(t, UIKit.TEXT))


## "free", "challenge", "tutorial" or "" (hidden). The HUD slides in at the start of play.
func set_mode(m: String) -> void:
	mode = m
	_flow_box.visible = m in ["free", "challenge"]
	_timer_box.visible = m == "challenge"
	_tut_box.visible = m == "tutorial"
	_count_lbl.text = ""
	_split_lbl.text = ""
	_cp_lbl.text = ""
	_timer_lbl.text = "0:00.00"
	_chain_lbl.text = ""
	_mult_lbl.text = ""
	_trick_lbl.text = ""
	_trick_queue.clear()
	_banked_lbl.text = "" if m != "free" else "Flow 0"
	visible = m != ""
	if visible:
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.3)


func _layout() -> void:
	var vs := get_viewport_rect().size
	var safe := _safe_margin()
	_flow_box.position = Vector2(34 + safe.x, 20 + safe.y)
	_timer_box.position = Vector2(vs.x * 0.5 - 160, 14 + safe.y)
	_timer_box.size = Vector2(320, 0)
	var tw := minf(640.0, vs.x - 560.0)
	_tut_box.position = Vector2(vs.x * 0.5 - tw * 0.5, 14 + safe.y)
	_tut_box.size = Vector2(tw, 0)
	_tut_hint.custom_minimum_size = Vector2(tw - 52, 0)
	_count_lbl.position = Vector2(vs.x * 0.5 - 200, vs.y * 0.5 - 120)
	_count_lbl.size = Vector2(400, 200)
	_toast.position = Vector2(vs.x * 0.5 - 300, 150 + safe.y)
	_toast.size = Vector2(600, 40)
	_speed_lbl.position = Vector2(vs.x * 0.5 - 100, vs.y - 54 - safe.w)
	_speed_lbl.size = Vector2(200, 40)
	_prompt.position = Vector2(vs.x * 0.5 - 200, vs.y * 0.68)
	_prompt.size = Vector2(400, 40)
	_pause_hint.position = Vector2(vs.x - 260 - safe.z, 18 + safe.y)
	_pause_hint.size = Vector2(230, 30)


func _safe_margin() -> Vector4:
	# left, top, right, bottom insets in UI units (notches, rounded corners).
	var win := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	if win.x <= 0 or safe.size.x <= 0 or not OS.has_feature("mobile"):
		return Vector4.ZERO
	var k := get_viewport_rect().size.x / float(win.x)
	return Vector4(safe.position.x * k, safe.position.y * k, (win.x - safe.end.x) * k, (win.y - safe.end.y) * k)


func _process(dt: float) -> void:
	if not visible or runner == null:
		return
	_layout()
	# Chain counter rolls up toward its value.
	_shown_chain = lerpf(_shown_chain, float(_chain_target), 1.0 - exp(-14.0 * dt))
	if _chain_target > 0:
		_chain_lbl.text = Menus._num(int(roundf(_shown_chain)))
	# One headline at a time.
	if _trick_t > 0.0:
		_trick_t -= dt
		if _trick_t <= 0.0:
			_trick_lbl.text = ""
	if _trick_t <= 0.0 and _trick_queue.size() > 0:
		var tq: Array = _trick_queue.pop_front()
		_trick_lbl.text = "%s  +%d" % [tq[0], tq[1]]
		_trick_t = 0.9 if _trick_queue.is_empty() else 0.45
		_pop(_trick_lbl)
	if _toast_t > 0.0:
		_toast_t -= dt
		if _toast_t <= 0.0:
			var tw := _toast.create_tween()
			tw.tween_property(_toast, "modulate:a", 0.0, 0.25)
	var hs := runner.hspeed()
	_speed_lbl.visible = Settings.get_v("access/show_speed")
	_speed_lbl.text = "%d km/h" % int(hs * 3.6)
	var amount := 0.0
	if Settings.get_v("graphics/speed_lines") and Settings.get_v("graphics/preset") != "low" and not Settings.get_v("access/reduce_motion"):
		amount = clampf((hs - 6.8) / 2.0, 0.0, 1.0)
	_lines_amount = lerpf(_lines_amount, amount, 1.0 - exp(-5.0 * dt))
	_lines_mat.set_shader_parameter("amount", _lines_amount)
	# Keyboard and pad get a written prompt; touch shows it on the parkour button instead.
	var ctx := runner.ctx
	if PInput.device != "touch" and ctx != "":
		var act := "jump" if ctx in ["climb", "wallclimb", "walljump", "climb_up"] else ("slide" if ctx == "slide" else "action")
		_prompt.text = "[%s]  %s" % [PInput.prompt(act), TouchControls.CTX_LABEL.get(ctx, ctx.to_upper())]
	else:
		_prompt.text = ""
	_pause_hint.visible = PInput.device != "touch"
	_pause_hint.text = "%s  Pause" % PInput.prompt("pause")
	_update_arrow()


func _update_arrow() -> void:
	var tgt: Variant = run.next_target() if run else null
	if tgt == null or cam == null:
		_arrow.visible = false
		return
	var p: Vector3 = tgt + Vector3(0, 1.5, 0)
	var vs := get_viewport_rect().size
	var behind := cam.is_position_behind(p)
	var sp := cam.unproject_position(p)
	var margin := 70.0
	var on_screen := not behind and sp.x > margin and sp.x < vs.x - margin and sp.y > margin and sp.y < vs.y - margin
	if on_screen:
		_arrow.visible = false
		return
	_arrow.visible = true
	var center := vs * 0.5
	var dir := (sp - center)
	if behind:
		dir = -dir
	if dir.length() < 1.0:
		dir = Vector2(0, 1)
	dir = dir.normalized()
	var half := vs * 0.5 - Vector2(margin, margin)
	var t := minf(absf(half.x / dir.x) if absf(dir.x) > 0.001 else 1e9, absf(half.y / dir.y) if absf(dir.y) > 0.001 else 1e9)
	_arrow.position = center + dir * t - _arrow.size * 0.5
	_arrow.rotation = dir.angle()


func _pop(c: Control) -> void:
	c.pivot_offset = c.size * 0.5
	c.scale = Vector2.ONE * 1.25
	c.modulate.a = 1.0
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_chain(points: int, m: float, moves: int) -> void:
	_chain_target = points
	if points <= 0:
		_chain_lbl.text = ""
		_mult_lbl.text = ""
		_shown_chain = 0.0
		return
	var ms := "x%.1f" % m
	if _mult_lbl.text != ms:
		_mult_lbl.text = ms
		_pop(_mult_lbl)
		if m > 1.0:
			Sfx.play("combo", 0.0, 0.9 + m * 0.06)


func _on_trick(name: String, pts: int) -> void:
	if _trick_queue.size() > 3:
		_trick_queue.pop_front()
	_trick_queue.append([name, pts])


func _on_banked(pts: int, best: bool) -> void:
	_banked_lbl.text = "Flow %s" % Menus._num(flow.banked)
	_pop(_banked_lbl)
	if best:
		_flash_toast("Best chain  %s" % Menus._num(pts), UIKit.GOLD, 2.0)
		Sfx.play("record")


func _on_cp(i: int, total: int, split: float, _best: float) -> void:
	_cp_lbl.text = "%d / %d" % [i + 1, total]
	_pop(_cp_lbl)
	_split_lbl.text = Courses.fmt_time(split)
	_split_lbl.modulate.a = 1.0
	var tw := _split_lbl.create_tween()
	tw.tween_interval(1.4)
	tw.tween_property(_split_lbl, "modulate:a", 0.0, 0.3)
	if i + 1 < total:
		Sfx.play("checkpoint")


func _on_countdown(n: int) -> void:
	_count_lbl.text = str(n) if n > 0 else "GO"
	_count_lbl.modulate.a = 1.0
	_pop(_count_lbl)
	Sfx.play("countdown" if n > 0 else "go")
	if n <= 0:
		var tw := _count_lbl.create_tween()
		tw.tween_interval(0.5)
		tw.tween_property(_count_lbl, "modulate:a", 0.0, 0.3)
	_cp_lbl.text = "0 / %d" % run.course.get("cps", []).size()


func _on_tut(i: int, total: int, title: String, hint: String) -> void:
	_tut_title.text = "%d / %d   %s" % [i + 1, total, title.to_upper()]
	_tut_hint.text = hint
	_tut_box.modulate.a = 0.0
	var tw := _tut_box.create_tween()
	tw.tween_property(_tut_box, "modulate:a", 1.0, 0.25)


func _flash_toast(t: String, col: Color, dur := 1.6) -> void:
	_toast.text = t
	_toast.add_theme_color_override("font_color", col)
	_toast.modulate.a = 1.0
	_toast_t = dur
	_pop(_toast)


class ArrowMark extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var pts := PackedVector2Array([c + Vector2(20, 0), c + Vector2(-12, -14), c + Vector2(-6, 0), c + Vector2(-12, 14)])
		draw_colored_polygon(pts, Color(0.03, 0.03, 0.05, 0.75))
		var inner := PackedVector2Array([c + Vector2(15, 0), c + Vector2(-8, -10), c + Vector2(-3, 0), c + Vector2(-8, 10)])
		draw_colored_polygon(inner, UIKit.CYAN)
