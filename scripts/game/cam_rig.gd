class_name CamRig
extends Node3D
## Third-person orbit camera: follows the runner's interpolated position with exponential smoothing,
## pulls in instead of passing through walls, widens the view at speed, leans a little in fast turns and
## shakes only on heavy landings. Touch drag, mouse, keys and the right stick turn it.

var runner: Runner
var cam: Camera3D
var yaw := PI
var pitch := -0.22
var dist_cur := 4.4
var pivot := Vector3.ZERO
var fov_cur := 72.0
var roll := 0.0
var trauma := 0.0
var kick_y := 0.0
var kick_v := 0.0
var no_input_t := 9.0
var mode := "menu"   # "menu" (slow flyover) or "follow"
var menu_t := 0.0
var _q := PhysicsShapeQueryParameters3D.new()
var _sphere := SphereShape3D.new()
var _noise_t := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam = Camera3D.new()
	cam.near = 0.08
	cam.far = 420.0
	cam.fov = 72.0
	add_child(cam)
	cam.current = true
	_sphere.radius = 0.22
	_q.shape = _sphere
	_q.collision_mask = 1


func attach(r: Runner) -> void:
	runner = r
	runner.moved.connect(_on_moved)
	snap_behind()


func snap_behind() -> void:
	if runner == null:
		return
	yaw = runner.facing_yaw + PI
	pitch = -0.22
	pivot = runner.global_position + Vector3(0, 1.45, 0)
	dist_cur = float(Settings.get_v("camera/distance"))
	no_input_t = 0.0


func _on_moved(ev: StringName, info: Dictionary) -> void:
	var s: float = Settings.get_v("access/shake")
	match ev:
		&"land":
			var imp: float = info.get("impact", 0.0)
			kick_v -= minf(imp * 0.035, 0.5)
			if imp > 9.0:
				add_trauma((imp - 9.0) * 0.025 * s)
		&"land_hard":
			add_trauma(0.32 * s)
			kick_v -= 0.6
		&"bail":
			add_trauma(0.5 * s)
			kick_v -= 0.8
		&"roll":
			add_trauma(0.1 * s)
			kick_v -= 0.35


func add_trauma(a: float) -> void:
	trauma = maxf(trauma, clampf(a, 0.0, 1.0))


func _process(dt: float) -> void:
	if mode == "menu" or runner == null:
		_menu(dt)
		return
	_follow(dt)


func _menu(dt: float) -> void:
	menu_t += dt
	var a := menu_t * 0.05 + 0.6
	var center := Vector3(-8, 8, -14)
	var p := center + Vector3(sin(a) * 52.0, 20.0 + sin(menu_t * 0.13) * 3.0, cos(a) * 52.0)
	cam.global_transform = Transform3D(Basis(), p).looking_at(center + Vector3(0, 2, 0), Vector3.UP)
	cam.fov = 62.0


func _follow(dt: float) -> void:
	var sens: float = Settings.get_v("camera/sensitivity")
	var inv := -1.0 if Settings.get_v("camera/invert_y") else 1.0
	var d := PInput.take_look_delta()
	var vh := float(get_viewport().get_visible_rect().size.y)
	var px_k := 0.0055 * sens * (720.0 / maxf(vh, 1.0)) if PInput.device == "touch" else 0.0028 * sens
	var axis := PInput.look_axis()
	var had := d.length() > 0.5 or axis.length() > 0.05
	yaw -= d.x * px_k + axis.x * 2.6 * sens * dt
	pitch -= (d.y * px_k + axis.y * 1.8 * sens * dt) * inv
	pitch = clampf(pitch, -1.2, 0.75)
	no_input_t = 0.0 if had else no_input_t + dt
	var hs := runner.hspeed()
	var st := runner.state
	# Optional gentle re-alignment behind the movement after the player stops steering the camera.
	if Settings.get_v("camera/auto_align") and no_input_t > 1.2 and hs > 4.0 and st in [Runner.S.GROUND, Runner.S.AIR, Runner.S.SLIDE, Runner.S.WALLRUN, Runner.S.ROLL, Runner.S.VAULT]:
		var hv := runner.hvel()
		var want := atan2(-hv.x, -hv.z)
		var k := 1.0 - exp(-(2.2 if st == Runner.S.WALLRUN else 1.1) * dt)
		yaw = lerp_angle(yaw, want, k)
		pitch = lerpf(pitch, -0.2, 1.0 - exp(-0.6 * dt))
	var xf := runner.get_global_transform_interpolated()
	var h := 1.45
	var extra := 0.0
	if st == Runner.S.HANG or st == Runner.S.CLIMB_UP:
		h = 1.75
		extra = 0.7
	elif st in [Runner.S.SLIDE, Runner.S.ROLL, Runner.S.CROUCH]:
		h = 1.2
	var target := xf.origin + runner.visual_offset + Vector3(0, h, 0)
	var kh := 1.0 - exp(-16.0 * dt)
	var kv_rate := 10.0
	if st == Runner.S.AIR:
		kv_rate = lerpf(4.5, 16.0, clampf(-runner.velocity.y / 12.0, 0.0, 1.0))
	var kv := 1.0 - exp(-kv_rate * dt)
	pivot.x = lerpf(pivot.x, target.x, kh)
	pivot.z = lerpf(pivot.z, target.z, kh)
	pivot.y = lerpf(pivot.y, target.y, kv)
	if pivot.distance_to(target) > 6.0:
		pivot = target  # teleports (respawn) never sweep the camera through the city
	# Landing kick: a small spring on height.
	kick_v += (-160.0 * kick_y - 18.0 * kick_v) * dt
	kick_y += kick_v * dt
	var base_dist: float = Settings.get_v("camera/distance")
	var want_dist := base_dist + extra + clampf((hs - 5.0) * 0.08, 0.0, 0.3)
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var dir := b * Vector3(0, 0, 1)
	var allowed := _clear_dist(pivot, dir, want_dist)
	var k_in := 1.0 - exp(-28.0 * dt)
	var k_out := 1.0 - exp(-4.0 * dt)
	dist_cur = lerpf(dist_cur, allowed, k_in if allowed < dist_cur else k_out)
	# Field of view widens with speed; a small lean in fast turns and along walls.
	var reduced: bool = Settings.get_v("access/reduce_motion")
	var fov_t: float = float(Settings.get_v("camera/fov")) + clampf((hs - 5.0) / 3.2, 0.0, 1.0) * (3.5 if reduced else 7.0)
	if st == Runner.S.WALLRUN:
		fov_t += 3.0
	fov_cur = lerpf(fov_cur, fov_t, 1.0 - exp(-4.0 * dt))
	var roll_t := clampf(-runner.turn_rate * hs * 0.0035, -0.045, 0.045)
	if st == Runner.S.WALLRUN:
		roll_t += 0.05 * runner.wall_side
	if reduced:
		roll_t = 0.0
	roll = lerpf(roll, roll_t, 1.0 - exp(-5.0 * dt))
	trauma = maxf(0.0, trauma - 1.8 * dt)
	_noise_t += dt
	var sh := trauma * trauma
	var shake := Vector3(sin(_noise_t * 37.0) + sin(_noise_t * 21.0) * 0.5, cos(_noise_t * 29.0) + sin(_noise_t * 47.0) * 0.4, 0) * 0.09 * sh
	var cb := b * Basis(Vector3(0, 0, 1), roll + sin(_noise_t * 33.0) * 0.025 * sh)
	cam.global_transform = Transform3D(cb, pivot + dir * dist_cur + Vector3(0, kick_y, 0) + cb * shake)
	cam.fov = fov_cur
	runner.cam_forward = -cb.z


func _clear_dist(from: Vector3, dir: Vector3, want: float) -> float:
	var space := get_world_3d().direct_space_state
	_q.transform = Transform3D(Basis(), from)
	_q.motion = dir * want
	_q.exclude = [runner.get_rid()]
	var r := space.cast_motion(_q)
	if r.is_empty():
		return want
	return maxf(0.6, want * float(r[0]) - 0.05)
