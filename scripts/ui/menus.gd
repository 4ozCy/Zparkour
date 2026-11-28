class_name Menus
extends Control
## Every menu screen, built in code: loading, main, challenges, settings (with key rebinding), credits,
## pause, how to play, results and a confirm dialog. Screens open with a short scale-and-fade and close
## faster than they open. Main listens to `request`.

signal request(action: String, arg: Variant)

const TIPS := [
	"Run straight at a low wall to vault it. Faster runs give a kong vault.",
	"Tap SLIDE just before a big landing to roll and keep your speed.",
	"Jump beside a wall at speed to run along it. Jump again to kick off.",
	"Sprint at a tall wall and jump close to it to run up and grab the ledge.",
	"While hanging, push the stick sideways to shimmy, JUMP to climb.",
	"Chained moves build your flow multiplier. Stopping banks the chain.",
	"Orange stripes mark walls made for running and edges made for grabbing.",
	"A slide into a jump carries extra speed over a gap.",
]

var screens := {}
var current := ""
var stack: Array = []
var _tip_i := 0
var _tip_t := 0.0
var _progress_fill: ColorRect
var _progress_lbl: Label
var _tip_lbl: Label
var _settings_tab := "graphics"
var _settings_body: VBoxContainer
var _binding_action := ""
var _results_data := {}
var _confirm_cb: Callable
var context := "menu"  # "menu" or "pause": where Settings returns to


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UIKit.make_theme()
	_build_loading()
	_build_main()
	_build_challenges()
	_build_settings()
	_build_credits()
	_build_pause()
	_build_howto()
	_build_results()
	_build_confirm()
	for k in screens:
		screens[k].visible = false


func _process(dt: float) -> void:
	if current == "loading":
		_tip_t += dt
		if _tip_t > 3.6:
			_tip_t = 0.0
			_tip_i = (_tip_i + 1) % TIPS.size()
			_tip_lbl.text = TIPS[_tip_i]


# --- Navigation -------------------------------------------------------------------

func show_screen(name: String, push := false) -> void:
	if push and current != "":
		stack.append(current)
	elif not push:
		stack.clear()
	if current != "" and screens.has(current) and current != name:
		_close(screens[current])
	current = name
	if name == "" or not screens.has(name):
		return
	var s: Control = screens[name]
	s.visible = true
	s.pivot_offset = s.size * 0.5
	s.scale = Vector2.ONE * 0.97
	s.modulate.a = 0.0
	var tw := s.create_tween().set_parallel(true)
	tw.tween_property(s, "modulate:a", 1.0, 0.2).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var col: Node = s.find_child("Buttons", true, false)
	if col is Control:
		UIKit.stagger_in(col)
	var first: Node = s.find_child("Focus", true, false)
	if first is Control and (first as Control).visible:
		(first as Control).call_deferred("grab_focus")
	if name == "main":
		_refresh_main()
	elif name == "challenges":
		_refresh_challenges()
	elif name == "settings":
		_fill_settings()


func _close(s: Control) -> void:
	var tw := s.create_tween()
	tw.tween_property(s, "modulate:a", 0.0, 0.12)
	tw.tween_callback(func(): s.visible = false)


func back() -> void:
	Sfx.play("ui_back")
	if _binding_action != "":
		_binding_action = ""
		_fill_settings()
		return
	if stack.size() > 0:
		var prev: String = stack.pop_back()
		var keep := stack.duplicate()
		show_screen(prev)
		stack = keep
	elif current in ["challenges", "credits", "settings"]:
		show_screen("main")
	elif current == "pause":
		request.emit("resume", null)
	elif current == "howto":
		show_screen("pause")
	elif current == "confirm":
		hide_all()


func hide_all() -> void:
	if current != "" and screens.has(current):
		_close(screens[current])
	current = ""
	stack.clear()


func _unhandled_input(event: InputEvent) -> void:
	if current == "" or current == "loading":
		return
	if _binding_action != "" and event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			_binding_action = ""
		else:
			PInput.bind_key(_binding_action, event.physical_keycode)
			Sfx.play("ui_confirm")
			_binding_action = ""
		_fill_settings()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
		if current != "main" and current != "results":
			back()
			get_viewport().set_input_as_handled()


func _screen(name: String) -> Control:
	var c := Control.new()
	c.name = name
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP if name != "main" else Control.MOUSE_FILTER_IGNORE
	add_child(c)
	screens[name] = c
	return c


## A dark gradient strip behind left-aligned menus so text reads over the live city.
func _shade(parent: Control, width := 620.0) -> void:
	var tr := TextureRect.new()
	var gt := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.03, 0.04, 0.06, 0.9))
	g.set_color(1, Color(0.03, 0.04, 0.06, 0.0))
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0)
	tr.texture = gt
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	tr.offset_right = width
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)


func _dim(parent: Control, a := 0.6) -> void:
	var r := ColorRect.new()
	r.color = Color(0.02, 0.03, 0.05, a)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)


func _title(text: String, size := 64) -> Label:
	return UIKit.label(text, size, UIKit.TEXT, UIKit.font_xbold)


## A centred framed panel; content goes inside its margin (the content rect), never on the frame.
func _panel(parent: Control, min_size: Vector2) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(center)
	var pc := PanelContainer.new()
	pc.custom_minimum_size = min_size
	center.add_child(pc)
	var accent := ColorRect.new()
	accent.color = UIKit.ORANGE
	accent.custom_minimum_size = Vector2(0, 4)
	accent.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	pc.add_child(v)
	return v


# --- Loading ----------------------------------------------------------------------

func _build_loading() -> void:
	var s := _screen("loading")
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.08)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	s.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	s.add_child(center)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(620, 0)
	v.add_theme_constant_override("separation", 14)
	center.add_child(v)
	var logo := HBoxContainer.new()
	logo.alignment = BoxContainer.ALIGNMENT_CENTER
	logo.add_child(UIKit.label("Z", 110, UIKit.ORANGE, UIKit.font_xbold))
	logo.add_child(UIKit.label("PARKOUR", 110, UIKit.TEXT, UIKit.font_xbold))
	v.add_child(logo)
	var frame := Panel.new()
	frame.custom_minimum_size = Vector2(620, 22)
	v.add_child(frame)
	_progress_fill = ColorRect.new()
	_progress_fill.color = UIKit.ORANGE
	_progress_fill.position = Vector2(4, 4)
	_progress_fill.size = Vector2(0, 14)
	frame.add_child(_progress_fill)
	_progress_lbl = UIKit.label("Loading", 20, UIKit.MUTED, null, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_progress_lbl)
	v.add_child(UIKit.spacer(24))
	v.add_child(UIKit.label("TIP", 18, UIKit.CYAN, UIKit.font_bold, HORIZONTAL_ALIGNMENT_CENTER))
	_tip_lbl = UIKit.label(TIPS[0], 24, UIKit.TEXT, null, HORIZONTAL_ALIGNMENT_CENTER)
	_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_lbl.custom_minimum_size = Vector2(620, 70)
	v.add_child(_tip_lbl)


func set_progress(f: float, text: String) -> void:
	if _progress_fill:
		_progress_fill.size.x = clampf(f, 0.0, 1.0) * (620.0 - 8.0)
		_progress_lbl.text = text


# --- Main menu ---------------------------------------------------------------------

var _main_info: Label
var _play_btn: Button


func _build_main() -> void:
	var s := _screen("main")
	_shade(s, 720.0)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 72)
	margin.add_theme_constant_override("margin_top", 54)
	margin.add_theme_constant_override("margin_bottom", 40)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(v)
	var logo := HBoxContainer.new()
	logo.add_child(UIKit.label("Z", 104, UIKit.ORANGE, UIKit.font_xbold))
	logo.add_child(UIKit.label("PARKOUR", 104, UIKit.TEXT, UIKit.font_xbold))
	v.add_child(logo)
	v.add_child(UIKit.label("URBAN FREERUNNING", 22, UIKit.MUTED, UIKit.font_bold))
	v.add_child(UIKit.spacer(14))
	var col := VBoxContainer.new()
	col.name = "Buttons"
	col.custom_minimum_size = Vector2(380, 0)
	col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_theme_constant_override("separation", 10)
	v.add_child(col)
	_play_btn = UIKit.button("PLAY", true, 70)
	_play_btn.name = "Focus"
	_play_btn.pressed.connect(func(): _go("play"))
	col.add_child(_play_btn)
	for item in [["FREE ROAM", "free"], ["CHALLENGES", "challenges"], ["SETTINGS", "settings"], ["CREDITS", "credits"]]:
		var b := UIKit.button(item[0], false, 58)
		var act: String = item[1]
		b.pressed.connect(func(): _go(act))
		col.add_child(b)
	if not OS.has_feature("mobile") and not OS.has_feature("web"):
		var q := UIKit.button("QUIT", false, 52)
		q.pressed.connect(func(): request.emit("quit", null))
		col.add_child(q)
	v.add_child(UIKit.spacer(10))
	_main_info = UIKit.label("", 20, UIKit.MUTED)
	v.add_child(_main_info)


func _refresh_main() -> void:
	var d: Dictionary = Save.data
	_play_btn.text = "PLAY" if d.tutorial_done else "PLAY - TUTORIAL"
	var medals := 0
	for k in d.medals:
		medals += int(d.medals[k])
	_main_info.text = "Best flow chain %s    Medal points %d / 9" % [_num(int(d.best_flow)), medals]


func _go(act: String) -> void:
	Sfx.play("ui_confirm")
	match act:
		"challenges", "credits":
			show_screen(act)
		"settings":
			context = "menu"
			show_screen("settings", true)
		_:
			request.emit(act, null)


static func _num(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


# --- Challenges -------------------------------------------------------------------

var _cards: HBoxContainer


func _build_challenges() -> void:
	var s := _screen("challenges")
	_dim(s, 0.55)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 56)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 30)
	s.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	margin.add_child(v)
	var head := HBoxContainer.new()
	head.add_child(_title("CHALLENGES", 56))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var back_b := UIKit.button("BACK", false, 54)
	back_b.pressed.connect(back)
	head.add_child(back_b)
	v.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_cards = HBoxContainer.new()
	_cards.name = "Buttons"
	_cards.add_theme_constant_override("separation", 18)
	_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(_cards)


func _refresh_challenges() -> void:
	for c in _cards.get_children():
		c.queue_free()
	var vw := get_viewport_rect().size.x - 112.0
	var card_w := clampf((vw - 36.0) / 3.0, 300.0, 460.0)
	var first := true
	for c in Courses.LIST:
		var unlocked: bool = c.id in Save.data.unlocked
		var best: float = Save.data.best_times.get(c.id, 0.0)
		var medal: int = Save.data.medals.get(c.id, 0)
		var pc := PanelContainer.new()
		pc.custom_minimum_size = Vector2(card_w, 0)
		pc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_cards.add_child(pc)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		pc.add_child(v)
		var top := HBoxContainer.new()
		top.add_child(UIKit.medal_icon(medal, 40))
		var name_l := UIKit.label(String(c.name).to_upper(), 34, UIKit.TEXT, UIKit.font_xbold)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.clip_text = true
		top.add_child(name_l)
		v.add_child(top)
		var blurb := UIKit.label(c.blurb, 20, UIKit.MUTED)
		blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		blurb.custom_minimum_size = Vector2(card_w - 52, 0)
		v.add_child(blurb)
		var teach := UIKit.label(c.teaches, 18, UIKit.CYAN)
		teach.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		teach.custom_minimum_size = Vector2(card_w - 52, 0)
		v.add_child(teach)
		var sp := Control.new()
		sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(sp)
		v.add_child(UIKit.label("BEST  " + Courses.fmt_time(best), 26, UIKit.TEXT, UIKit.font_bold))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		for i in 3:
			var lvl := 3 - i
			row.add_child(UIKit.medal_icon(lvl if medal >= lvl else 0, 26))
			row.add_child(UIKit.label(Courses.fmt_time(c.medals[i]) + "  ", 18, UIKit.MUTED))
		v.add_child(row)
		var b := UIKit.button("PLAY" if unlocked else "LOCKED", unlocked, 58)
		b.disabled = not unlocked
		var cid: String = c.id
		b.pressed.connect(func():
			Sfx.play("ui_confirm")
			request.emit("challenge", cid))
		if not unlocked:
			var idx := Courses.LIST.find(c)
			var prev_name: String = Courses.LIST[idx - 1].name if idx > 0 else ""
			var why := UIKit.label("Earn bronze on %s to unlock." % prev_name, 18, UIKit.MUTED)
			why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			why.custom_minimum_size = Vector2(card_w - 52, 0)
			v.add_child(why)
		v.add_child(b)
		if first and unlocked:
			b.name = "Focus"
			b.call_deferred("grab_focus")
			first = false
	UIKit.stagger_in(_cards, 0.05)


# --- Settings -----------------------------------------------------------------------

var _tab_row: HBoxContainer


func _build_settings() -> void:
	var s := _screen("settings")
	_dim(s, 0.7)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 56)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 24)
	s.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	margin.add_child(v)
	var head := HBoxContainer.new()
	head.add_child(_title("SETTINGS", 52))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var back_b := UIKit.button("BACK", false, 54)
	back_b.pressed.connect(back)
	head.add_child(back_b)
	v.add_child(head)
	_tab_row = HBoxContainer.new()
	_tab_row.add_theme_constant_override("separation", 8)
	v.add_child(_tab_row)
	for tab in [["GRAPHICS", "graphics"], ["CAMERA", "camera"], ["AUDIO", "audio"], ["CONTROLS", "controls"], ["ACCESS", "access"]]:
		var b := UIKit.button(tab[0], false, 52)
		b.toggle_mode = true
		var id: String = tab[1]
		if id == "graphics":
			b.name = "Focus"
		b.pressed.connect(func():
			Sfx.play("ui_toggle")
			_settings_tab = id
			_fill_settings())
		_tab_row.add_child(b)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(pc)
	_settings_body = VBoxContainer.new()
	_settings_body.add_theme_constant_override("separation", 10)
	_settings_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_child(_settings_body)


func _fill_settings() -> void:
	for i in _tab_row.get_child_count():
		var b: Button = _tab_row.get_child(i)
		b.button_pressed = ["graphics", "camera", "audio", "controls", "access"][i] == _settings_tab
	for c in _settings_body.get_children():
		c.queue_free()
	match _settings_tab:
		"graphics":
			_choice("Quality preset", "graphics/preset", [["Low", "low"], ["Medium", "medium"], ["High", "high"]],
				"Low: no real-time shadows, shorter draw distance. High: sharper shadows and glow.")
			_slider("Render scale", "graphics/render_scale", 0.5, 1.0, 0.05, "%d%%", 100.0)
			_choice("Frame rate", "graphics/fps_cap", [["30", 30], ["60", 60]], "30 saves battery on slower phones.")
			_toggle("Speed lines", "graphics/speed_lines")
		"camera":
			_slider("Sensitivity", "camera/sensitivity", 0.2, 3.0, 0.05, "%.2f")
			_toggle("Invert vertical look", "camera/invert_y")
			_slider("Distance", "camera/distance", 3.0, 6.5, 0.1, "%.1f m")
			_slider("Field of view", "camera/fov", 60.0, 90.0, 1.0, "%d")
			_toggle("Auto-align behind you", "camera/auto_align", "Gently turns the camera behind your run after you stop steering it.")
		"audio":
			_slider("Master", "audio/master", 0.0, 1.0, 0.05, "%d%%", 100.0)
			_slider("Music", "audio/music", 0.0, 1.0, 0.05, "%d%%", 100.0)
			_slider("Effects", "audio/sfx", 0.0, 1.0, 0.05, "%d%%", 100.0)
			_slider("City ambience", "audio/ambience", 0.0, 1.0, 0.05, "%d%%", 100.0)
		"controls":
			_toggle("Auto-sprint at full stick", "controls/auto_sprint")
			_toggle("Sprint button toggles", "controls/sprint_toggle", "Off: hold to sprint.")
			_toggle("Auto parkour", "controls/auto_vault", "Vault low walls and grab ledges just by running at them.")
			_slider("Stick dead zone", "controls/stick_deadzone", 0.05, 0.4, 0.01, "%.2f")
			_slider("Touch HUD size", "controls/hud_scale", 0.75, 1.4, 0.05, "%d%%", 100.0)
			_slider("Touch HUD opacity", "controls/hud_opacity", 0.3, 1.0, 0.05, "%d%%", 100.0)
			_bindings()
		"access":
			_slider("Screen shake", "access/shake", 0.0, 1.0, 0.05, "%d%%", 100.0)
			_toggle("Reduce motion", "access/reduce_motion", "Smaller camera lean, FOV change and body lean.")
			_toggle("Assisted rolls", "access/assist_roll", "Every big landing rolls on its own. Records set with it are kept apart.")
			_toggle("Show speed", "access/show_speed")
			_choice("Text size", "access/text_size", [["Small", 0], ["Normal", 1], ["Large", 2]], "Applies when you reopen a menu.")
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	var reset := UIKit.button("RESET THIS PAGE", false, 50)
	reset.pressed.connect(_reset_tab)
	bottom.add_child(reset)
	if _settings_tab == "access":
		var erase := UIKit.button("ERASE PROGRESS", false, 50)
		erase.pressed.connect(func():
			confirm("Erase all progress? Settings stay.", func():
				Save.erase_progress()
				show_screen("settings")))
		bottom.add_child(erase)
	_settings_body.add_child(bottom)


func _reset_tab() -> void:
	Sfx.play("ui_confirm")
	for k in Settings.SPEC:
		if k.begins_with(_settings_tab + "/") or (_settings_tab == "access" and k.begins_with("access/")):
			Settings.set_v(k, Settings.SPEC[k][0])
	if _settings_tab == "controls":
		Settings.reset_bindings()
		PInput.rebuild_input_map()
	_fill_settings()


func _row(text: String, note := "") -> HBoxContainer:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 2)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var l := UIKit.label(text, 24)
	l.custom_minimum_size = Vector2(300, 0)
	row.add_child(l)
	wrap.add_child(row)
	if note != "":
		var n := UIKit.label(note, 18, UIKit.MUTED)
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		wrap.add_child(n)
	_settings_body.add_child(wrap)
	return row


func _slider(text: String, key: String, mn: float, mx: float, step: float, fmt: String, mul := 1.0) -> void:
	var row := _row(text)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = step
	s.value = float(Settings.get_v(key))
	s.custom_minimum_size = Vector2(320, 44)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.focus_mode = Control.FOCUS_ALL
	var val := UIKit.label(fmt % (s.value * mul), 22, UIKit.CYAN)
	val.custom_minimum_size = Vector2(90, 0)
	s.value_changed.connect(func(x):
		Settings.set_v(key, x)
		val.text = fmt % (x * mul)
		Sfx.play("ui_move"))
	row.add_child(s)
	row.add_child(val)


func _toggle(text: String, key: String, note := "") -> void:
	var row := _row(text, note)
	var on: bool = Settings.get_v(key)
	var b := UIKit.button("ON" if on else "OFF", false, 48)
	b.custom_minimum_size = Vector2(120, 48)
	if on:
		b.add_theme_color_override("font_color", UIKit.CYAN)
	b.pressed.connect(func():
		var nv: bool = not Settings.get_v(key)
		Settings.set_v(key, nv)
		Sfx.play("ui_toggle")
		b.text = "ON" if nv else "OFF"
		b.add_theme_color_override("font_color", UIKit.CYAN if nv else UIKit.TEXT))
	row.add_child(b)


func _choice(text: String, key: String, options: Array, note := "") -> void:
	var row := _row(text, note)
	var cur: Variant = Settings.get_v(key)
	for o in options:
		var b := UIKit.button(o[0], false, 48)
		b.custom_minimum_size = Vector2(110, 48)
		b.toggle_mode = true
		b.button_pressed = cur == o[1]
		var val: Variant = o[1]
		b.pressed.connect(func():
			Settings.set_v(key, val)
			Sfx.play("ui_toggle")
			_fill_settings())
		row.add_child(b)


func _bindings() -> void:
	_settings_body.add_child(UIKit.spacer(6))
	_settings_body.add_child(UIKit.label("KEYBOARD", 22, UIKit.CYAN, UIKit.font_bold))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 8)
	_settings_body.add_child(grid)
	for a in PInput.DEFAULT_KEYS:
		var l := UIKit.label(PInput.LABELS[a], 22)
		l.custom_minimum_size = Vector2(280, 0)
		grid.add_child(l)
		var keys: Array = PInput.keys_for(a)
		var names: Array = []
		for k in keys:
			names.append(OS.get_keycode_string(k))
		var b := UIKit.button("Press a key... (Esc cancels)" if _binding_action == a else " / ".join(names), false, 46)
		b.custom_minimum_size = Vector2(260, 46)
		var act: String = a
		b.pressed.connect(func():
			_binding_action = act
			Sfx.play("ui_confirm")
			_fill_settings())
		grid.add_child(b)


# --- Credits ------------------------------------------------------------------------

func _build_credits() -> void:
	var s := _screen("credits")
	_dim(s, 0.72)
	var v := _panel(s, Vector2(760, 520))
	var head := HBoxContainer.new()
	head.add_child(_title("CREDITS", 48))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var back_b := UIKit.button("BACK", false, 50)
	back_b.name = "Focus"
	back_b.pressed.connect(back)
	head.add_child(back_b)
	v.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(700, 400)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var txt := RichTextLabel.new()
	txt.bbcode_enabled = true
	txt.fit_content = true
	txt.custom_minimum_size = Vector2(680, 0)
	txt.add_theme_font_size_override("normal_font_size", int(21 * UIKit.ts()))
	txt.add_theme_font_override("bold_font", UIKit.font_bold)
	txt.text = """[b]ZPARKOUR[/b]  version %s
Design, code, procedural animation and city: built for this project in Godot 4.4.

[b]Textures[/b]  ambientCG.com (CC0): Concrete034, Concrete047A, Bricks105, Asphalt031, Tiles141, Metal046B, CorrugatedSteel009, Facade006, Planks037A, PaintedPlaster006.

[b]Sound[/b]  OpenGameArt.org (CC0): Kenney Interface Sounds and RPG Audio, "100 CC0 SFX" by rubberduck, "202 More Sound Effects", footsteps by Taira Komori, jump/landing sounds, swishes pack, air whoosh, wind whoosh loop, metal footsteps on concrete. Full list with IDs in AUDIO.md.

[b]Font[/b]  Barlow Condensed by Jeremy Tribby (SIL Open Font License 1.1).

[b]Engine[/b]  Godot Engine (MIT), Jolt Physics (MIT).

Thanks for running.""" % Game.VERSION
	scroll.add_child(txt)


# --- Pause, how to play -------------------------------------------------------------

func _build_pause() -> void:
	var s := _screen("pause")
	_dim(s, 0.62)
	var v := _panel(s, Vector2(440, 0))
	v.add_child(_title("PAUSED", 52))
	var col := VBoxContainer.new()
	col.name = "Buttons"
	col.add_theme_constant_override("separation", 10)
	v.add_child(col)
	var resume := UIKit.button("RESUME", true, 66)
	resume.name = "Focus"
	resume.pressed.connect(func():
		Sfx.play("ui_back")
		request.emit("resume", null))
	col.add_child(resume)
	var restart := UIKit.button("RESTART", false, 58)
	restart.pressed.connect(func():
		Sfx.play("ui_confirm")
		request.emit("restart", null))
	col.add_child(restart)
	var st := UIKit.button("SETTINGS", false, 58)
	st.pressed.connect(func():
		Sfx.play("ui_confirm")
		context = "pause"
		show_screen("settings", true))
	col.add_child(st)
	var how := UIKit.button("HOW TO PLAY", false, 58)
	how.pressed.connect(func():
		Sfx.play("ui_confirm")
		show_screen("howto", true))
	col.add_child(how)
	var menu := UIKit.button("MAIN MENU", false, 58)
	menu.pressed.connect(func():
		confirm("Leave this run and go to the main menu?", func(): request.emit("menu", null)))
	col.add_child(menu)


func _build_howto() -> void:
	var s := _screen("howto")
	_dim(s, 0.75)
	var v := _panel(s, Vector2(820, 0))
	var head := HBoxContainer.new()
	head.add_child(_title("HOW TO PLAY", 46))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var back_b := UIKit.button("BACK", false, 50)
	back_b.name = "Focus"
	back_b.pressed.connect(back)
	head.add_child(back_b)
	v.add_child(head)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	for row in [["Vault", "Run at a low wall (auto), or tap PARKOUR."], ["Kong vault", "Vault at full sprint over a deep box."],
			["Climb", "Run at a wall up to 2.4 m and tap JUMP."], ["Run up + grab", "Sprint at a tall wall, tap JUMP close to it."],
			["Hang", "Stick sideways shimmies. JUMP climbs. SLIDE drops. Stick away + JUMP kicks off."],
			["Wall run", "Jump beside a wall at speed. JUMP again to kick off it."],
			["Slide", "Tap SLIDE while running. JUMP from a slide for extra speed."],
			["Roll", "Tap SLIDE just before a landing from 2.5 m or more."],
			["Balance", "Beams and rails slow you down. Keep the stick straight."],
			["Flow", "Chain moves without stopping. Variety and speed raise the multiplier."]]:
		grid.add_child(UIKit.label(row[0], 24, UIKit.CYAN, UIKit.font_bold))
		var d := UIKit.label(row[1], 21)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(560, 0)
		grid.add_child(d)


# --- Results ------------------------------------------------------------------------

var _res_title: Label
var _res_time: Label
var _res_best: Label
var _res_flow: Label
var _res_medals: HBoxContainer
var _res_next: Button


func _build_results() -> void:
	var s := _screen("results")
	_dim(s, 0.58)
	var v := _panel(s, Vector2(560, 0))
	_res_title = _title("FINISH", 44)
	v.add_child(_res_title)
	_res_time = UIKit.label("0:00.00", 92, UIKit.TEXT, UIKit.font_xbold, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_res_time)
	_res_medals = HBoxContainer.new()
	_res_medals.alignment = BoxContainer.ALIGNMENT_CENTER
	_res_medals.add_theme_constant_override("separation", 14)
	v.add_child(_res_medals)
	_res_best = UIKit.label("", 26, UIKit.GOLD, UIKit.font_bold, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_res_best)
	_res_flow = UIKit.label("", 22, UIKit.MUTED, null, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_res_flow)
	var col := HBoxContainer.new()
	col.name = "Buttons"
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 10)
	v.add_child(col)
	var retry := UIKit.button("RETRY", true, 62)
	retry.name = "Focus"
	retry.pressed.connect(func():
		Sfx.play("ui_confirm")
		request.emit("restart", null))
	col.add_child(retry)
	_res_next = UIKit.button("NEXT", false, 62)
	_res_next.pressed.connect(func():
		Sfx.play("ui_confirm")
		request.emit("next", _results_data.get("course", {}).get("id", "")))
	col.add_child(_res_next)
	var menu := UIKit.button("MENU", false, 62)
	menu.pressed.connect(func():
		Sfx.play("ui_back")
		request.emit("menu", null))
	col.add_child(menu)


func show_results(r: Dictionary) -> void:
	_results_data = r
	var c: Dictionary = r.course
	_res_title.text = String(c.name).to_upper()
	_res_best.text = ""
	_res_flow.text = "Flow banked %s" % _num(int(r.flow)) + ("    Assisted rolls: separate records" if r.get("assisted", false) else "")
	for ch in _res_medals.get_children():
		ch.queue_free()
	var idx := Courses.LIST.find(c)
	var has_next: bool = idx >= 0 and idx + 1 < Courses.LIST.size() and Courses.LIST[idx + 1].id in Save.data.unlocked
	_res_next.visible = has_next
	show_screen("results")
	# Time counts up, then medals pop in one by one, then the record tag.
	var tw := create_tween()
	tw.tween_method(func(x): _res_time.text = Courses.fmt_time(x), 0.0, float(r.time), 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	for i in 3:
		var lvl := i + 1
		tw.tween_callback(func():
			var got: bool = int(r.medal) >= lvl
			var m := UIKit.medal_icon(lvl if got else 0, 58)
			m.pivot_offset = Vector2(29, 29)
			m.scale = Vector2.ZERO
			_res_medals.add_child(m)
			var mt := m.create_tween()
			mt.tween_property(m, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			if got:
				Sfx.play("medal", 0.0, 0.9 + lvl * 0.1))
		tw.tween_interval(0.22)
	tw.tween_callback(func():
		if r.best:
			_res_best.text = "NEW BEST" + ("" if float(r.prev) <= 0.0 else "  (-%.2f s)" % (float(r.prev) - float(r.time)))
			Sfx.play("record")
		else:
			_res_best.text = "Best  " + Courses.fmt_time(float(r.prev)))


# --- Confirm ------------------------------------------------------------------------

var _confirm_lbl: Label


func _build_confirm() -> void:
	var s := _screen("confirm")
	_dim(s, 0.7)
	var v := _panel(s, Vector2(520, 0))
	_confirm_lbl = UIKit.label("", 26)
	_confirm_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_lbl.custom_minimum_size = Vector2(460, 0)
	v.add_child(_confirm_lbl)
	var row := HBoxContainer.new()
	row.name = "Buttons"
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	var keep := UIKit.button("KEEP PLAYING", true, 58)
	keep.name = "Focus"
	keep.pressed.connect(back)
	row.add_child(keep)
	var yes := UIKit.button("YES", false, 58)
	yes.pressed.connect(func():
		Sfx.play("ui_confirm")
		stack.clear()
		if _confirm_cb.is_valid():
			_confirm_cb.call())
	row.add_child(yes)


func confirm(text: String, cb: Callable) -> void:
	Sfx.play("ui_confirm")
	_confirm_lbl.text = text
	_confirm_cb = cb
	show_screen("confirm", true)
