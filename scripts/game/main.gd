extends Node
## Boots the game: shows the loading screen at once, builds the city behind it, then the main menu over a
## slow flyover. Switches between menu, play, pause and results; applies graphics presets; ties runner
## events to sound; pauses and saves when the app goes to the background.

const FREE_SPAWN := Vector3(-20.5, 11.45, -13.0)
const FREE_YAW := -PI * 0.5
const TUT_SPAWN := Vector3(-158.0, 0.05, 0.0)

var world: Node3D
var env: WorldEnvironment
var sun: DirectionalLight3D
var city: City
var runner: Runner
var rig: RunnerRig
var anim: RunnerAnimator
var camrig: CamRig
var flow: Flow
var run: RunCtrl
var fx: Fx
var ui: CanvasLayer
var play_layer: Control
var hud: HUD
var touch: TouchControls
var menus: Menus
var fade: ColorRect
var qa_lbl: Label
var state := "boot"
var _last_mode := ""
var _bg_paused := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("mobile"):
		PInput.device = "touch"
	_build_ui()
	menus.show_screen("loading")
	menus.set_progress(0.02, "Starting")
	await get_tree().process_frame
	await get_tree().process_frame
	await _build_world()
	Settings.changed.connect(_on_setting)
	Save.notice.connect(func(t): hud._flash_toast(t, UIKit.TEXT, 3.0))
	_apply_graphics()
	menus.set_progress(1.0, "Ready")
	# Draw a few frames with everything in view so shaders compile behind the loading screen.
	for i in 4:
		await get_tree().process_frame
	Sfx.start_world_loops()
	_to_menu()
	if "--tour" in OS.get_cmdline_user_args():
		var tour: Node = load("res://tests/tour.gd").new()
		tour.set("main", self)
		add_child(tour)


# --- Build -------------------------------------------------------------------------

func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 10
	ui.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ui)
	play_layer = Control.new()
	play_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	play_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play_layer.visible = false
	ui.add_child(play_layer)
	hud = HUD.new()
	play_layer.add_child(hud)
	touch = TouchControls.new()
	play_layer.add_child(touch)
	touch.pause_pressed.connect(_pause)
	menus = Menus.new()
	ui.add_child(menus)
	menus.request.connect(_on_request)
	fade = ColorRect.new()
	fade.color = Color(0.02, 0.02, 0.03, 1.0)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.modulate.a = 0.0
	ui.add_child(fade)
	qa_lbl = Label.new()
	qa_lbl.position = Vector2(10, 140)
	qa_lbl.add_theme_font_size_override("font_size", 18)
	qa_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	qa_lbl.add_theme_constant_override("outline_size", 4)
	qa_lbl.visible = Game.qa
	ui.add_child(qa_lbl)


func _build_world() -> void:
	world = Node3D.new()
	world.name = "World"
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	env = WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.3, 0.5, 0.78)
	sm.sky_horizon_color = Color(0.78, 0.76, 0.74)
	sm.ground_bottom_color = Color(0.25, 0.25, 0.27)
	sm.ground_horizon_color = Color(0.7, 0.68, 0.66)
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.75
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.05
	e.fog_enabled = true
	e.fog_light_color = Color(0.68, 0.74, 0.82)
	e.fog_density = 0.0045
	e.fog_sky_affect = 0.25
	e.fog_aerial_perspective = 0.35
	env.environment = e
	world.add_child(env)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, -32.0, 0.0)
	sun.light_color = Color(1.0, 0.91, 0.8)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 45.0
	sun.shadow_bias = 0.1
	sun.shadow_normal_bias = 2.5
	world.add_child(sun)
	city = City.new()
	city.name = "City"
	world.add_child(city)
	city.progress.connect(func(f, t): menus.set_progress(f * 0.9, t))
	await city.build(String(Settings.get_v("graphics/preset")))
	runner = Runner.new()
	runner.name = "Runner"
	world.add_child(runner)
	runner.global_position = FREE_SPAWN
	runner.facing_yaw = FREE_YAW
	runner.frozen = true
	rig = RunnerRig.new()
	rig.name = "Rig"
	world.add_child(rig)
	anim = RunnerAnimator.new()
	world.add_child(anim)
	anim.setup(runner, rig)
	camrig = CamRig.new()
	world.add_child(camrig)
	camrig.attach(runner)
	flow = Flow.new()
	world.add_child(flow)
	flow.attach(runner)
	run = RunCtrl.new()
	world.add_child(run)
	run.setup(runner, flow)
	run.finished.connect(_on_finished)
	run.tutorial_done.connect(_on_tutorial_done)
	run.respawning.connect(func(): _flash_fade(0.5))
	fx = Fx.new()
	world.add_child(fx)
	fx.attach(runner)
	hud.bind(runner, camrig.cam, run, flow)
	touch.bind(runner)
	runner.moved.connect(_on_runner_event)
	anim.footstep.connect(_on_footstep)


# --- Graphics ----------------------------------------------------------------------

func _apply_graphics() -> void:
	var preset: String = Settings.get_v("graphics/preset")
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = float(Settings.get_v("graphics/render_scale"))
	var e := env.environment
	match preset:
		"low":
			sun.shadow_enabled = false
			vp.msaa_3d = Viewport.MSAA_DISABLED
			e.glow_enabled = false
			e.fog_density = 0.007
			city.set_props_range(70.0)
			fx.scale_count = 0.5
			camrig.cam.far = 260.0
		"medium":
			sun.shadow_enabled = true
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			sun.directional_shadow_max_distance = 40.0
			vp.msaa_3d = Viewport.MSAA_DISABLED
			e.glow_enabled = false
			e.fog_density = 0.0045
			city.set_props_range(110.0)
			fx.scale_count = 1.0
			camrig.cam.far = 380.0
		"high":
			sun.shadow_enabled = true
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_max_distance = 70.0
			vp.msaa_3d = Viewport.MSAA_2X
			e.glow_enabled = true
			e.glow_intensity = 0.5
			e.glow_bloom = 0.05
			e.glow_hdr_threshold = 1.2
			e.fog_density = 0.0038
			city.set_props_range(160.0)
			fx.scale_count = 1.2
			camrig.cam.far = 420.0
	# Normal maps off on Low.
	for m in city.g.materials.values():
		if m is StandardMaterial3D and m.normal_texture != null:
			m.normal_enabled = preset != "low"


func _on_setting(key: String) -> void:
	if key.begins_with("graphics/"):
		_apply_graphics()


# --- Flow between screens ----------------------------------------------------------

func _to_menu() -> void:
	state = "menu"
	get_tree().paused = false
	run.stop()
	runner.frozen = true
	runner.respawn(FREE_SPAWN, FREE_YAW)
	camrig.mode = "menu"
	play_layer.visible = false
	hud.set_mode("")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.set_duck(true)
	menus.show_screen("main")
	Game.scene_name = "menu"


func _start(kind: String, arg: Variant = null) -> void:
	await _fade_to(1.0, 0.22)
	menus.hide_all()
	get_tree().paused = false
	runner.frozen = false
	camrig.mode = "follow"
	play_layer.visible = true
	_last_mode = kind
	match kind:
		"free":
			run.start_free(FREE_SPAWN, FREE_YAW)
			hud.set_mode("free")
		"tutorial":
			run.start_tutorial(TUT_SPAWN)
			hud.set_mode("tutorial")
		"challenge":
			run.start_challenge(String(arg))
			hud.set_mode("challenge")
	camrig.snap_behind()
	state = "play"
	Sfx.set_duck(false)
	if PInput.device != "touch" and not OS.has_feature("mobile"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _fade_to(0.0, 0.3)


func _on_request(action: String, arg: Variant) -> void:
	match action:
		"play":
			if not Save.data.tutorial_done:
				_start("tutorial")
			else:
				var next := ""
				for c in Courses.LIST:
					if c.id in Save.data.unlocked and int(Save.data.medals.get(c.id, 0)) == 0:
						next = c.id
						break
				if next != "":
					_start("challenge", next)
				else:
					_start("free")
		"free":
			_start("free")
		"challenge":
			_start("challenge", arg)
		"next":
			var idx := -1
			for i in Courses.LIST.size():
				if Courses.LIST[i].id == arg:
					idx = i
			if idx >= 0 and idx + 1 < Courses.LIST.size():
				_start("challenge", Courses.LIST[idx + 1].id)
		"restart":
			await _fade_to(1.0, 0.18)
			menus.hide_all()
			get_tree().paused = false
			state = "play"
			play_layer.visible = true
			run.restart()
			hud.set_mode({RunCtrl.Mode.FREE: "free", RunCtrl.Mode.CHALLENGE: "challenge", RunCtrl.Mode.TUTORIAL: "tutorial"}.get(run.mode, "free"))
			camrig.snap_behind()
			Sfx.set_duck(false)
			if PInput.device != "touch" and not OS.has_feature("mobile"):
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			await _fade_to(0.0, 0.25)
		"resume":
			_resume()
		"menu":
			await _fade_to(1.0, 0.2)
			if run.mode == RunCtrl.Mode.FREE:
				flow.bank()
			_to_menu()
			await _fade_to(0.0, 0.3)
		"quit":
			Save.save_game()
			get_tree().quit()


func _pause() -> void:
	if state != "play":
		return
	state = "pause"
	get_tree().paused = true
	PInput.release_all()
	play_layer.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.set_duck(true)
	Sfx.play("ui_confirm")
	menus.show_screen("pause")
	Save.save_game()


func _resume() -> void:
	if state != "pause":
		return
	menus.hide_all()
	state = "play"
	get_tree().paused = false
	play_layer.visible = true
	PInput.release_all()
	Sfx.set_duck(false)
	if PInput.device != "touch" and not OS.has_feature("mobile"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_finished(r: Dictionary) -> void:
	state = "results"
	Sfx.play("finish")
	await get_tree().create_timer(0.9).timeout
	play_layer.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.set_duck(true)
	menus.show_results(r)


func _on_tutorial_done() -> void:
	await get_tree().create_timer(1.6, false).timeout
	if state != "play":
		return
	state = "results"
	play_layer.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# "Keep playing" closes the dialog and returns to free running in the yard (see _process).
	menus.confirm("Tutorial complete. Start the first challenge, Rooftop Run?", func(): _start("challenge", "rooftop_run"))


func _process(_dt: float) -> void:
	if state == "play" and PInput.consume("pause"):
		_pause()
	elif state != "play":
		PInput.consume("pause")
	if state == "results" and menus.current == "" and run.mode != RunCtrl.Mode.NONE:
		# Came back from a dialog with "keep playing".
		state = "play"
		play_layer.visible = true
	if Game.qa:
		_qa_overlay()
	if runner:
		Sfx.set_wind(runner.hspeed() if state == "play" else 0.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if state == "play":
			_pause()
		if Save:
			Save.save_game()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		Save.save_game()


func _unhandled_input(event: InputEvent) -> void:
	# Clicking back into the game recaptures the mouse on desktop.
	if state == "play" and event is InputEventMouseButton and event.pressed and PInput.device != "touch":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if Game.qa and event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_F2:
				var tgt: Variant = run.next_target()
				if tgt != null:
					runner.respawn(tgt + Vector3(0, 0.1, 0), runner.facing_yaw)


# --- Fades -------------------------------------------------------------------------

func _fade_to(a: float, dur: float) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", a, dur)
	await tw.finished


func _flash_fade(dur: float) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", 1.0, dur * 0.45)
	tw.tween_interval(dur * 0.2)
	tw.tween_property(fade, "modulate:a", 0.0, dur * 0.6)


# --- Sound hooks -------------------------------------------------------------------

const STEP_BANK := ["step_concrete", "step_metal", "step_wood", "step_gravel"]


func _on_footstep(surface: int, strength: float, on_wall: bool) -> void:
	if on_wall:
		Sfx.play("wall_step", lerpf(-6.0, 0.0, strength))
		return
	Sfx.play(STEP_BANK[clampi(surface, 0, 3)], lerpf(-9.0, 0.0, strength), lerpf(0.95, 1.08, strength))


func _on_runner_event(ev: StringName, info: Dictionary) -> void:
	match ev:
		&"jump":
			Sfx.play("jump", lerpf(-4.0, 0.0, clampf(float(info.get("speed", 0.0)) / 8.0, 0.0, 1.0)))
			Sfx.play("cloth")
		&"land":
			var imp: float = info.get("impact", 0.0)
			if imp > 2.5:
				Sfx.play("land_soft", lerpf(-10.0, 0.0, clampf(imp / 11.0, 0.0, 1.0)), lerpf(1.1, 0.9, clampf(imp / 11.0, 0.0, 1.0)))
				Sfx.play(STEP_BANK[clampi(int(info.get("surface", 0)), 0, 3)], -3.0)
		&"land_hard", &"bail", &"wipeout":
			Sfx.play("land_hard")
			Sfx.play("cloth", 2.0)
		&"roll":
			Sfx.play("roll")
			Sfx.play("land_soft", -6.0, 0.85)
		&"vault":
			Sfx.play("vault", 0.0 if info.get("kind", "") == "kong" else -2.0)
			Sfx.play("whoosh", -3.0 if info.get("kind", "") == "kong" else -7.0)
		&"mantle", &"climb_up":
			Sfx.play("climb")
			Sfx.play("cloth", -2.0)
		&"grab":
			Sfx.play("grab")
		&"wallrun_start":
			Sfx.play("wall_step")
			Sfx.play("whoosh", -6.0)
		&"wallclimb":
			Sfx.play("wall_step")
		&"walljump":
			Sfx.play("jump")
			Sfx.play("whoosh", -4.0)
		&"slide_start":
			Sfx.play("slide")
		&"precision":
			Sfx.play("land_soft", -2.0, 1.15)
		&"deny":
			Sfx.play("ui_denied", -6.0)
		&"step_up":
			Sfx.play(STEP_BANK[runner.surface], -8.0)


# --- QA ------------------------------------------------------------------------------

func _qa_overlay() -> void:
	var fps := Engine.get_frames_per_second()
	var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	qa_lbl.text = "QA  %d fps  %.1f ms  draws %d  tris %dk\nstate %s  speed %.1f  ctx %s  seed %d" % [fps, 1000.0 / maxf(fps, 1), dc, prims / 1000,
		runner.state_name() if runner else "-", runner.hspeed() if runner else 0.0, runner.ctx if runner else "", Game.seed_value]

