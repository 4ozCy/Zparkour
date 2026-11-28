extends Node3D
## Renders frame strips of every move from a side camera, for checking poses by eye.
## Run: xvfb-run godot --path . --resolution 480x360 --fixed-fps 30 res://tests/anim_strip.tscn -- --out=DIR
## Each scenario saves frames every 0.1 s (3 frames at 30 fps) as DIR/<scenario>_NN.png.

var runner: Runner
var rig: RunnerRig
var anim: RunnerAnimator
var cam: Camera3D
var stage: Node3D
var out := "user://strips"
var side_offset := Vector3(3.6, 1.0, 0)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.62, 0.7, 0.8)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.62, 0.66)
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 40, 0)
	sun.shadow_enabled = true
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = 50
	add_child(cam)
	cam.current = true
	PInput.bot_active = true
	Settings.set_v("controls/auto_vault", true, false)
	_run.call_deferred()


func _stage(builder: Callable) -> void:
	if stage:
		stage.queue_free()
	if runner:
		runner.queue_free()
		rig.queue_free()
		anim.queue_free()
	await get_tree().physics_frame
	stage = Node3D.new()
	add_child(stage)
	var g := Geo.new(stage)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.7, 0.7, 0.68)
	m.vertex_color_use_as_albedo = true
	g.materials["x"] = m
	g.box(Vector3(0, -0.5, 0), Vector3(200, 1, 200), "x", "x", Color(0.55, 0.56, 0.58))
	builder.call(g)
	g.commit(0.0)
	runner = Runner.new()
	add_child(runner)
	rig = RunnerRig.new()
	add_child(rig)
	anim = RunnerAnimator.new()
	add_child(anim)
	anim.setup(runner, rig)
	runner.cam_forward = Vector3(0, 0, 1)
	PInput.release_all()


func _follow() -> void:
	var p := runner.get_global_transform_interpolated().origin
	cam.global_position = p + side_offset
	cam.look_at(p + Vector3(0, 0.9, 0), Vector3.UP)


func _capture(name: String, frames: int, stick: Vector2, presses := {}, every := 3) -> void:
	PInput.bot_move = stick
	var n := 0
	for i in frames:
		for k in presses:
			if typeof(presses[k]) == TYPE_INT and presses[k] == i:
				PInput.press(k)
		_follow()
		await RenderingServer.frame_post_draw
		if i % every == 0:
			get_viewport().get_texture().get_image().save_png("%s/%s_%02d.png" % [out, name, n])
			n += 1
	PInput.bot_move = Vector2.ZERO


func _run_to_z(z: float, stick: Vector2) -> void:
	PInput.bot_move = stick
	for i in 600:
		_follow()
		await get_tree().process_frame
		if runner.global_position.z > z:
			return


func _run() -> void:
	# Idle and a run building to a sprint.
	await _stage(func(g): pass)
	runner.global_position = Vector3(0, 0.05, -20)
	await _capture("idle", 36, Vector2.ZERO, {}, 6)
	await _capture("accelerate", 60, Vector2(0, 1), {}, 3)
	await _capture("sprint", 18, Vector2(0, 1), {}, 2)
	await _capture("stop", 24, Vector2.ZERO, {}, 3)
	# Speed vault and kong.
	await _stage(func(g): g.box(Vector3(0, 0.5, 10), Vector3(4, 1.0, 0.3), "x", "x", Color(0.8, 0.5, 0.3)))
	runner.global_position = Vector3(0, 0.05, -4)
	await _run_to_z(7.2, Vector2(0, 1))
	await _capture("vault", 24, Vector2(0, 1), {}, 1)
	await _stage(func(g): g.box(Vector3(0, 0.55, 14), Vector3(3, 1.1, 1.5), "x", "x", Color(0.8, 0.5, 0.3)))
	runner.global_position = Vector3(0, 0.05, -4)
	await _run_to_z(11.0, Vector2(0, 1))
	await _capture("kong", 24, Vector2(0, 1), {}, 1)
	# Jump: running leap.
	await _stage(func(g): pass)
	runner.global_position = Vector3(0, 0.05, -4)
	await _capture("pre_jump", 50, Vector2(0, 1), {}, 99)
	await _capture("jump", 26, Vector2(0, 1), {"jump": 0}, 2)
	# Mantle a 2 m wall.
	await _stage(func(g): g.box(Vector3(0, 1.0, 6), Vector3(4, 2.0, 4), "x", "x", Color(0.8, 0.5, 0.3)))
	runner.global_position = Vector3(0, 0.05, 0)
	await _capture("pre_mantle", 24, Vector2(0, 0.7), {}, 99)
	await _capture("mantle", 30, Vector2(0, 0.5), {"jump": 0}, 2)
	# Run up a 3.4 m wall, hang, shimmy, climb up.
	await _stage(func(g): g.box(Vector3(0, 1.7, 8), Vector3(8, 3.4, 4), "x", "x", Color(0.8, 0.5, 0.3)))
	runner.global_position = Vector3(0, 0.05, -2)
	await _capture("pre_climb", 40, Vector2(0, 1), {}, 99)
	await _capture("wallclimb", 24, Vector2(0, 1), {"jump": 0}, 2)
	PInput.bot_move = Vector2.ZERO
	await _capture("hang", 24, Vector2.ZERO, {}, 4)
	await _capture("shimmy", 24, Vector2(1, 0), {}, 3)
	await _capture("climb_up", 30, Vector2.ZERO, {"jump": 0}, 2)
	# Wall run along a wall on the left, seen from the open side.
	side_offset = Vector3(-6.0, 1.6, 0)
	await _stage(func(g):
		g.box(Vector3(0, 1.0, 0), Vector3(4, 2.0, 30), "x", "x", Color(0.6, 0.6, 0.6))
		g.box(Vector3(0, 1.0, 26), Vector3(4, 2.0, 10), "x", "x", Color(0.6, 0.6, 0.6))
		g.box(Vector3(2.6, 3.0, 19), Vector3(0.6, 6.0, 12), "x", "x", Color(0.8, 0.5, 0.3)))
	runner.global_position = Vector3(1.35, 2.05, -12)
	await _run_to_z(12.4, Vector2(0, 1))
	await _capture("wallrun", 40, Vector2(0, 1), {"jump": 0}, 2)
	side_offset = Vector3(3.6, 1.0, 0)
	# Slide under a bar, then a roll from 4 m.
	await _stage(func(g): g.box(Vector3(0, 1.15, 10), Vector3(4, 0.3, 0.4), "x", "x", Color(0.9, 0.75, 0.2)))
	runner.global_position = Vector3(0, 0.05, -2)
	await _capture("pre_slide", 46, Vector2(0, 1), {}, 99)
	await _capture("slide", 30, Vector2(0, 1), {"slide": 0}, 2)
	await _stage(func(g): g.box(Vector3(0, 2.0, 0), Vector3(4, 4.0, 6), "x", "x", Color(0.6, 0.6, 0.6)))
	runner.global_position = Vector3(0, 4.05, -2)
	await _run_to_z(3.2, Vector2(0, 0.8))
	await _capture("roll", 44, Vector2(0, 0.8), {"slide": 10}, 2)
	await _stage(func(g): g.box(Vector3(0, 2.0, 0), Vector3(4, 4.0, 6), "x", "x", Color(0.6, 0.6, 0.6)))
	runner.global_position = Vector3(0, 4.05, -2)
	await _run_to_z(3.2, Vector2(0, 0.8))
	await _capture("hard_land", 44, Vector2(0, 0.3), {}, 2)
	# Balance beam.
	await _stage(func(g):
		g.box(Vector3(0, 1.0, 0), Vector3(3, 2.0, 3), "x", "x", Color(0.6, 0.6, 0.6))
		g.box(Vector3(0, 1.85, 8), Vector3(0.36, 0.3, 13), "x", "x", Color(0.7, 0.35, 0.2), {"surf": Geo.Surf.METAL | Geo.NARROW}))
	runner.global_position = Vector3(0, 2.05, 0)
	await _capture("balance", 60, Vector2(0, 0.8), {}, 4)
	print("STRIPS DONE")
	get_tree().quit(0)
