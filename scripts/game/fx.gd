class_name Fx
extends Node3D
## Pooled dust puffs: landings, rolls, slides, vault hand plants, wall-run scuffs. Dust drifts, slows
## and fades; counts scale with the impact and drop on the Low preset.

const POOL := 10

var _pool: Array[CPUParticles3D] = []
var _next := 0
var scale_count := 1.0
var _mat: StandardMaterial3D
var runner: Runner
var _slide_t := 0.0


func _ready() -> void:
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_mat.vertex_color_use_as_albedo = true
	_mat.albedo_texture = _soft_tex()
	_mat.disable_receive_shadows = true
	for i in POOL:
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 0.9
		p.lifetime = 0.7
		p.local_coords = false
		var q := QuadMesh.new()
		q.size = Vector2(0.35, 0.35)
		q.material = _mat
		p.mesh = q
		p.direction = Vector3(0, 0.3, 0)
		p.spread = 80.0
		p.gravity = Vector3(0, -0.6, 0)
		p.initial_velocity_min = 0.6
		p.initial_velocity_max = 1.8
		p.damping_min = 2.0
		p.damping_max = 3.5
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.4
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.5))
		curve.add_point(Vector2(0.3, 1.0))
		curve.add_point(Vector2(1, 1.3))
		p.scale_amount_curve = curve
		var grad := Gradient.new()
		grad.set_color(0, Color(0.75, 0.72, 0.68, 0.55))
		grad.set_color(1, Color(0.75, 0.72, 0.68, 0.0))
		p.color_ramp = grad
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_pool.append(p)


func _soft_tex() -> Texture2D:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var d := Vector2(x - 15.5, y - 15.5).length() / 15.5
			img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - d, 0.0, 1.0) ** 1.5))
	return ImageTexture.create_from_image(img)


func attach(r: Runner) -> void:
	runner = r
	runner.moved.connect(_on_moved)


func puff(pos: Vector3, count: int, spread_v := 1.0) -> void:
	var n := int(count * scale_count)
	if n < 2:
		return
	var p := _pool[_next]
	_next = (_next + 1) % POOL
	p.global_position = pos
	p.amount = n
	p.initial_velocity_max = 1.8 * spread_v
	p.restart()
	p.emitting = true


func _on_moved(ev: StringName, info: Dictionary) -> void:
	var feet := runner.global_position + Vector3(0, 0.08, 0)
	match ev:
		&"land":
			var imp: float = info.get("impact", 0.0)
			if imp > 5.0:
				puff(feet, int(clampf(imp, 6.0, 16.0)), clampf(imp / 9.0, 0.7, 1.6))
		&"land_hard", &"bail":
			puff(feet, 18, 1.8)
		&"roll":
			puff(feet, 14, 1.4)
		&"slide_start":
			puff(feet, 8, 1.0)
		&"vault":
			if runner.mv.has("hand"):
				puff(runner.mv.hand, 5, 0.6)
		&"wallrun_start":
			puff(runner.global_position + Vector3(0, 0.6, 0) - runner.wall_n * 0.35, 6, 0.7)


func _process(dt: float) -> void:
	if runner and runner.state == Runner.S.SLIDE:
		_slide_t += dt
		if _slide_t > 0.12:
			_slide_t = 0.0
			puff(runner.global_position + Vector3(0, 0.05, 0), 4, 0.6)
