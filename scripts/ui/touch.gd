class_name TouchControls
extends Control
## Touch layer: a floating stick on the left, JUMP / PARKOUR / SLIDE / SPRINT on the right, camera drag
## anywhere else on the right, and a pause button. Every finger is tracked on its own, so moving,
## looking and pressing work at the same time. The PARKOUR button names and lights up the move the
## runner can do right now.

signal pause_pressed

const CTX_LABEL := {"vault": "VAULT", "climb": "CLIMB", "wallclimb": "RUN UP", "grab": "GRAB", "climb_up": "CLIMB UP",
	"walljump": "WALL JUMP", "slide": "SLIDE", "wallrun": "WALL RUN"}

var runner: Runner
var _stick_id := -1
var _stick_origin := Vector2.ZERO
var _stick_pos := Vector2.ZERO
var _look_ids := {}
var _btn_ids := {}            # touch index -> button name
var _pressed_t := {}          # button -> time since press (for the sink animation)
var _buttons := {}            # name -> [center, radius]
var _deny_t := 0.0
var _pulse := 0.0
var _scale := 1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for b in ["jump", "action", "slide", "sprint", "pause"]:
		_pressed_t[b] = 9.0


func bind(r: Runner) -> void:
	runner = r
	runner.moved.connect(func(ev, _i):
		if ev == &"deny":
			_deny_t = 0.35)


func _layout() -> void:
	var vs := get_viewport_rect().size
	_scale = float(Settings.get_v("controls/hud_scale")) * vs.y / 720.0
	var s := _scale
	var sm := Vector2(0, 0)
	if OS.has_feature("mobile"):
		var win := DisplayServer.window_get_size()
		var safe := DisplayServer.get_display_safe_area()
		if win.x > 0 and safe.size.x > 0:
			var k := vs.x / float(win.x)
			sm = Vector2((win.x - safe.end.x) * k, 0)
	var br := Vector2(vs.x - sm.x, vs.y)
	_buttons["jump"] = [br + Vector2(-128, -138) * s, 72.0 * s]
	_buttons["action"] = [br + Vector2(-290, -98) * s, 58.0 * s]
	_buttons["slide"] = [br + Vector2(-262, -250) * s, 50.0 * s]
	_buttons["sprint"] = [br + Vector2(-112, -305) * s, 42.0 * s]
	_buttons["pause"] = [Vector2(vs.x - sm.x - 52 * s, 50 * s), 30.0 * s]


func _hit_button(p: Vector2) -> String:
	for b in _buttons:
		var c: Vector2 = _buttons[b][0]
		var r: float = _buttons[b][1]
		if p.distance_to(c) <= r * 1.18:  # a little slop around small targets
			return b
	return ""


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		_layout()
		var p: Vector2 = event.position
		if event.pressed:
			var b := _hit_button(p)
			if b != "":
				_btn_ids[event.index] = b
				_pressed_t[b] = 0.0
				if b == "pause":
					pause_pressed.emit()
				else:
					PInput.touch_button(b, true)
				get_viewport().set_input_as_handled()
			elif p.x < get_viewport_rect().size.x * 0.45 and _stick_id < 0 and p.y > 90 * _scale:
				_stick_id = event.index
				_stick_origin = p
				_stick_pos = p
				get_viewport().set_input_as_handled()
			else:
				_look_ids[event.index] = true
		else:
			if _btn_ids.has(event.index):
				var b2: String = _btn_ids[event.index]
				if b2 != "pause":
					PInput.touch_button(b2, false)
				_btn_ids.erase(event.index)
			if event.index == _stick_id:
				_stick_id = -1
				PInput.touch_move = Vector2.ZERO
			_look_ids.erase(event.index)
	elif event is InputEventScreenDrag:
		if event.index == _stick_id:
			_stick_pos = event.position
			var r := 78.0 * _scale
			var d: Vector2 = _stick_pos - _stick_origin
			if d.length() > r * 1.6:
				# A floating stick follows a thumb that drifts far, so it never runs out of travel.
				_stick_origin = _stick_pos - d.normalized() * r * 1.6
				d = _stick_pos - _stick_origin
			var v := d / r
			v.y = -v.y
			PInput.touch_move = PInput.deadzone(v.limit_length(1.0) if v.length() <= 1.0 else v.normalized(), float(Settings.get_v("controls/stick_deadzone")))
			get_viewport().set_input_as_handled()
		elif _look_ids.has(event.index):
			PInput.look_delta += event.relative


func _process(dt: float) -> void:
	visible = PInput.device == "touch" and get_parent().visible
	if not visible:
		return
	_pulse += dt
	_deny_t = maxf(0.0, _deny_t - dt)
	for b in _pressed_t:
		_pressed_t[b] += dt
	_layout()
	queue_redraw()


func _draw() -> void:
	if runner == null:
		return
	var op: float = Settings.get_v("controls/hud_opacity")
	var s := _scale
	var font: Font = UIKit.font_xbold
	# Stick: the active stick where the thumb is, or a faint resting stick showing where to touch.
	var base := _stick_origin if _stick_id >= 0 else Vector2(170, get_viewport_rect().size.y - 165) * Vector2(1, 1) + Vector2(0, 0)
	if _stick_id < 0:
		base = Vector2(170 * s, get_viewport_rect().size.y - 165 * s)
	var knob := _stick_pos if _stick_id >= 0 else base
	var r := 78.0 * s
	draw_circle(base, r, Color(0.05, 0.06, 0.08, 0.35 * op))
	draw_arc(base, r, 0, TAU, 48, Color(1, 1, 1, 0.35 * op), 2.5 * s, true)
	var kd := knob - base
	if kd.length() > r:
		kd = kd.normalized() * r
	draw_circle(base + kd, 34.0 * s, Color(1, 1, 1, (0.55 if _stick_id >= 0 else 0.25) * op))
	if PInput.sprint_on() or (runner.sprinting and _stick_id >= 0):
		draw_arc(base, r + 6 * s, 0, TAU, 48, Color(UIKit.ORANGE, 0.8 * op), 3.0 * s, true)
	# Buttons.
	var ctx := runner.ctx
	_btn("jump", "JUMP", UIKit.TEXT, op, font, false)
	var ctx_on := ctx != "" and ctx != "slide"
	var lab: String = CTX_LABEL.get(ctx, "PARKOUR") if ctx_on else "PARKOUR"
	_btn("action", lab, UIKit.CYAN if ctx_on else UIKit.MUTED, op * (1.0 if ctx_on else 0.6), font, ctx_on)
	_btn("slide", "ROLL" if runner.state == Runner.S.AIR and runner.velocity.y < -6.0 else "SLIDE", UIKit.TEXT, op, font, ctx == "slide")
	_btn("sprint", "RUN", UIKit.ORANGE if PInput.sprint_on() else UIKit.TEXT, op, font, PInput.sprint_on())
	_pause_icon(op)


func _btn(name: String, text: String, col: Color, op: float, font: Font, glow: bool) -> void:
	var c: Vector2 = _buttons[name][0]
	var r: float = _buttons[name][1]
	var t: float = _pressed_t[name]
	var sink := 1.0 - 0.08 * (1.0 - clampf(t / 0.12, 0.0, 1.0))
	if name == "action" and _deny_t > 0.0:
		c.x += sin(_deny_t * 60.0) * 5.0 * _scale  # nothing to do here: a small shake
	r *= sink
	draw_circle(c, r, Color(0.04, 0.05, 0.07, 0.45 * op))
	var ring_a := 0.55 + (0.35 * (0.5 + 0.5 * sin(_pulse * 8.0)) if glow else 0.0)
	draw_arc(c, r, 0, TAU, 48, Color(col, ring_a * op), (3.5 if glow else 2.5) * _scale, true)
	if t < 0.15:
		draw_circle(c, r, Color(1, 1, 1, 0.18 * (1.0 - t / 0.15) * op))
	var fs := int(clampf(r * 0.42, 14.0, 34.0))
	if text.length() > 7:
		fs = int(fs * 0.78)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string_outline(font, c + Vector2(-w * 0.5, fs * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.6 * op))
	draw_string(font, c + Vector2(-w * 0.5, fs * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, op))


func _pause_icon(op: float) -> void:
	var c: Vector2 = _buttons["pause"][0]
	var r: float = _buttons["pause"][1]
	draw_circle(c, r, Color(0.04, 0.05, 0.07, 0.5 * op))
	draw_arc(c, r, 0, TAU, 32, Color(1, 1, 1, 0.5 * op), 2.0, true)
	var w := r * 0.18
	draw_rect(Rect2(c + Vector2(-r * 0.36, -r * 0.4), Vector2(w * 1.6, r * 0.8)), Color(1, 1, 1, 0.9 * op))
	draw_rect(Rect2(c + Vector2(r * 0.08, -r * 0.4), Vector2(w * 1.6, r * 0.8)), Color(1, 1, 1, 0.9 * op))
