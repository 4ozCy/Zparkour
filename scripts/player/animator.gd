class_name RunnerAnimator
extends Node
## Turns the runner's state into a body pose every frame. Each state has a pose generator; a change of
## state cross-fades from a snapshot of the last pose, so moves chain without snapping. Locomotion feet
## are planted: the stance foot moves back at exactly the ground speed, so nothing slides. Feet are fitted
## to the ground and hands to ledges with IK in the rig. Footsteps fire on the frame a foot touches down.

signal footstep(surface: int, strength: float, on_wall: bool)

const A := 0.08  # ankle height above the sole

var runner: Runner
var rig: RunnerRig
var out := Pose.new()
var live := Pose.new()
var snap := Pose.new()
var key := ""
var fade := 1.0
var fade_len := 0.15
var phase := 0.0
var dip := 0.0
var dip_v := 0.0
var lean_pitch := 0.0
var lean_roll := 0.0
var turn_s := 0.0
var accel_s := 0.0
var _prev_hs := 0.0
var yaw_s := 0.0
var look_yaw := 0.0
var look_target := 0.0
var look_timer := 3.0
var idle_var := 0
var idle_var_t := 6.0
var lead_leg := 1
var walljump_t := 9.0
var time := 0.0
var _contact := [false, false]
var _wall_phase := 0.0
var _ray_q := PhysicsRayQueryParameters3D.new()
var reduced := false  # reduce-motion: smaller leans


func setup(r: Runner, g: RunnerRig) -> void:
	runner = r
	rig = g
	runner.moved.connect(_on_moved)
	yaw_s = runner.facing_yaw
	_ray_q.collision_mask = 1
	_ray_q.exclude = [runner.get_rid()]


func _on_moved(ev: StringName, info: Dictionary) -> void:
	match ev:
		&"land":
			var imp: float = info.get("impact", 0.0)
			dip_v = -minf(imp * 0.1, 1.5) * (1.4 if info.get("precision", false) else 1.0)
			phase = 0.0 if lead_leg > 0 else 0.5
		&"jump":
			lead_leg = 1 if fposmod(phase, 1.0) < 0.5 else -1
		&"walljump":
			walljump_t = 0.0
		&"respawn":
			yaw_s = runner.facing_yaw
			key = ""
		&"move_end":
			phase = 0.0


func _process(dt: float) -> void:
	if runner == null or not is_instance_valid(runner):
		return
	time += dt
	walljump_t += dt
	reduced = Settings.get_v("access/reduce_motion")
	var xf := runner.get_global_transform_interpolated()
	yaw_s = lerp_angle(yaw_s, runner.facing_yaw, 1.0 - exp(-(30.0 if runner.state in [Runner.S.VAULT, Runner.S.HANG, Runner.S.WALLRUN] else 16.0) * dt))
	rig.global_transform = Transform3D(Basis(Vector3.UP, yaw_s), xf.origin + runner.visual_offset)
	var hs := runner.hspeed()
	accel_s = lerpf(accel_s, clampf((hs - _prev_hs) / maxf(dt, 0.001), -20.0, 20.0), 1.0 - exp(-6.0 * dt))
	_prev_hs = hs
	turn_s = lerpf(turn_s, runner.turn_rate, 1.0 - exp(-10.0 * dt))
	# Landing dip: a critically damped spring on hip height.
	dip_v += (-140.0 * dip - 22.0 * dip_v) * dt
	dip += dip_v * dt
	dip = clampf(dip, -0.45, 0.1)
	var k := _key()
	if k != key:
		snap.copy_from(out)
		fade_len = _fade_time(key, k)
		fade = 0.0
		key = k
	live.reset()
	_eval(k, dt, live)
	fade = minf(1.0, fade + dt / fade_len)
	if fade < 1.0:
		var w := fade * fade * (3.0 - 2.0 * fade)
		out.blend(snap, live, w)
	else:
		out.copy_from(live)
	if k in ["ground", "crouch", "land_hard"]:
		_ground_ik(out)
	rig.apply(out)
	_blob(xf.origin)


func _key() -> String:
	match runner.state:
		Runner.S.GROUND:
			return "skid" if runner.skidding else "ground"
		Runner.S.VAULT:
			return "vault_" + String(runner.mv.get("kind", "speed"))
		_:
			return runner.state_name()


func _fade_time(from: String, to: String) -> float:
	if to.begins_with("vault") or to == "mantle" or to == "climb_up":
		return 0.09
	if to == "air":
		return 0.08 if from in ["ground", "skid"] else 0.14
	if to == "ground":
		if from == "air":
			return 0.07
		if from in ["roll", "slide", "land_hard"]:
			return 0.16
		if from.begins_with("vault") or from == "mantle":
			return 0.12
		return 0.15
	if to == "roll" or to == "slide":
		return 0.08
	if to == "hang":
		return 0.1
	if to == "wallrun" or to == "wallclimb":
		return 0.1
	if to == "bail" or to == "land_hard":
		return 0.06
	return 0.15


func _eval(k: String, dt: float, p: Pose) -> void:
	match k:
		"ground": _loco(p, dt, false)
		"crouch": _loco(p, dt, true)
		"skid": _skid(p)
		"air": _air(p)
		"slide": _slide(p)
		"roll": _roll(p)
		"land_hard": _land_hard(p)
		"bail": _bail(p)
		"vault_kong": _vault_kong(p)
		"vault_step": _vault_step(p)
		"vault_speed", "vault_lazy": _vault_side(p, k == "vault_lazy")
		"mantle", "climb_up": _mantle(p)
		"hang": _hang(p, dt)
		"wallrun": _wallrun(p, dt)
		"wallclimb": _wallclimb(p, dt)
		_: _loco(p, dt, false)


func to_rig(world: Vector3) -> Vector3:
	return rig.global_transform.affine_inverse() * world


static func _ss(a: float, b: float, x: float) -> float:
	return smoothstep(a, b, x)


# --- Locomotion ------------------------------------------------------------------

func _loco(p: Pose, dt: float, crouch: bool) -> void:
	var v := runner.hspeed()
	var narrow := runner.on_narrow
	var run_w := _ss(2.6, 5.5, v)
	var spr_w := _ss(5.6, 8.0, v)
	var f_hz := 0.0
	if v < 2.2:
		f_hz = lerpf(0.8, 1.05, v / 2.2)
	elif v < 5.2:
		f_hz = lerpf(1.05, 1.32, (v - 2.2) / 3.0)
	else:
		f_hz = lerpf(1.32, 1.52, clampf((v - 5.2) / 3.0, 0.0, 1.0))
	var D := lerpf(0.62, 0.95, run_w) + 0.2 * spr_w
	if crouch:
		D *= 0.7
		f_hz *= 0.9
	if narrow:
		D *= 0.75
	var s := clampf(D * f_hz / maxf(v, 0.05), 0.22, 0.7)
	phase = fposmod(phase + f_hz * dt, 1.0)
	var move_w := _ss(0.08, 0.9, v)
	var feet := [Vector3.ZERO, Vector3.ZERO]
	var toes := [0.0, 0.0]
	for i in 2:
		var pp := fposmod(phase + (0.0 if i == 0 else 0.5), 1.0)
		var sgn := 1.0 if i == 0 else -1.0
		var z := 0.0
		var y := 0.0
		var toe := 0.0
		var contact := pp < s
		if contact:
			var u := pp / s
			z = D * 0.5 - u * D
			toe = 0.3 * pow(1.0 - u, 3.0) - 0.55 * pow(u, 4.0)
		else:
			var u2 := (pp - s) / (1.0 - s)
			var lift := lerpf(0.09, 0.34, run_w) + 0.08 * spr_w
			if crouch:
				lift *= 0.6
			var zu := lerpf(_ss(0.0, 1.0, u2), _ss(0.12, 1.0, u2), run_w)
			z = -D * 0.5 + D * zu
			y = lift * sin(PI * pow(u2, lerpf(1.0, 0.7, run_w)))
			toe = lerpf(-0.7 * run_w - 0.2, 0.25, _ss(0.5, 1.0, u2))
		var x := (0.1 - 0.03 * run_w) * sgn
		if narrow:
			x = 0.035 * sgn
		feet[i] = Vector3(x, A + y, z)
		toes[i] = toe
		if contact and not _contact[i] and v > 0.6 and move_w > 0.5:
			footstep.emit(runner.surface, clampf(v / 8.0, 0.2, 1.0), false)
		_contact[i] = contact
	# Idle stance with breathing, weight shifts and a look around now and then.
	idle_var_t -= dt
	if idle_var_t <= 0.0:
		idle_var_t = Game.fx_rng.randf_range(5.0, 9.0)
		idle_var = Game.fx_rng.randi() % 3
	look_timer -= dt
	if look_timer <= 0.0:
		look_timer = Game.fx_rng.randf_range(2.5, 5.5)
		look_target = Game.fx_rng.randf_range(-0.7, 0.7) if Game.fx_rng.randf() < 0.6 else 0.0
	look_yaw = lerpf(look_yaw, look_target * (1.0 - move_w), 1.0 - exp(-2.5 * dt))
	var breath := sin(time * TAU * 0.27)
	var sway := sin(time * TAU * 0.18) * 0.015
	var shift := 1.0 if idle_var == 1 else 0.0
	var idle_l := Vector3(0.12, A, 0.02 + 0.06 * shift)
	var idle_r := Vector3(-0.13, A, -0.03)
	p.foot_l = idle_l.lerp(feet[0], move_w)
	p.foot_r = idle_r.lerp(feet[1], move_w)
	p.toe_l = toes[0] * move_w
	p.toe_r = toes[1] * move_w
	var bob_walk := 0.022 * cos(TAU * 2.0 * (phase - s * 0.5))
	var bob_run := -0.045 * cos(TAU * 2.0 * (phase - s * 0.5))
	var bob := lerpf(bob_walk, bob_run, run_w) * move_w
	var py := lerpf(0.93 - 0.02 * shift + 0.004 * breath, lerpf(0.925, 0.89, run_w) - 0.02 * spr_w, move_w)
	if crouch:
		py = 0.6
	p.pelvis = Vector3(sway * (1.0 - move_w) - 0.015 * shift, py + bob + dip, lerpf(0.0, 0.04, run_w))
	# Lean into speed and acceleration, bank into turns.
	var lp_t := (0.04 + 0.16 * run_w + 0.08 * spr_w + clampf(accel_s * 0.012, -0.12, 0.15)) * move_w
	var lr_t := clampf(-turn_s * v * 0.02, -0.32, 0.32)
	if reduced:
		lp_t *= 0.6
		lr_t *= 0.5
	lean_pitch = lerpf(lean_pitch, lp_t, 1.0 - exp(-8.0 * dt))
	lean_roll = lerpf(lean_roll, lr_t, 1.0 - exp(-7.0 * dt))
	if crouch:
		lean_pitch = 0.35
	var tw := lerpf(0.1, 0.16, run_w) * move_w
	var c := cos(TAU * phase)
	p.pelvis_rot = Vector3(lean_pitch * 0.35 - dip * 0.4, -tw * c, 0.04 * shift * (1.0 - move_w))
	p.spine_rot = Vector3(lean_pitch * 0.7 + 0.02 * breath * (1.0 - move_w) + 0.03 * run_w, tw * 1.5 * c, 0.0)
	p.head_rot = Vector3(-lean_pitch * 0.85 + dip * 0.3, -tw * 0.6 * c + look_yaw, 0.0)
	var sw := lerpf(0.16, 0.34, run_w) + 0.06 * spr_w
	var hlz := -sw * c
	var hrz := sw * c
	var hy := lerpf(0.86, 1.02, run_w)
	var arm_l := Vector3(lerpf(0.23, 0.2, run_w), hy + maxf(hlz, 0.0) * 0.7 * run_w, 0.05 + hlz)
	var arm_r := Vector3(-lerpf(0.23, 0.2, run_w), hy + maxf(hrz, 0.0) * 0.7 * run_w, 0.05 + hrz)
	var idle_hl := Vector3(0.24, 0.86 + 0.006 * breath, 0.03)
	var idle_hr := Vector3(-0.24, 0.86 + 0.006 * breath, 0.03)
	if idle_var == 2:
		idle_hr = Vector3(-0.14, 0.98, 0.12)  # hand on the hip strap
	p.hand_l = idle_hl.lerp(arm_l, move_w)
	p.hand_r = idle_hr.lerp(arm_r, move_w)
	if crouch:
		p.hand_l = Vector3(0.24, 0.62, 0.2 + hlz * 0.4)
		p.hand_r = Vector3(-0.24, 0.62, 0.2 + hrz * 0.4)
	if narrow:
		var bal := sin(time * TAU * 0.6) * 0.06
		p.hand_l = p.hand_l.lerp(Vector3(0.62, 1.3 + bal, 0.05), 0.85)
		p.hand_r = p.hand_r.lerp(Vector3(-0.62, 1.3 - bal, 0.05), 0.85)
		p.pelvis_rot.z += bal * 0.5
		p.spine_rot.z -= bal * 0.8
	p.elbow_out = 0.35
	p.body_rot = Vector3(0, 0, lean_roll)
	p.body_pivot = Vector3.ZERO


func _skid(p: Pose) -> void:
	p.pelvis = Vector3(0, 0.8, -0.05)
	p.pelvis_rot = Vector3(-0.25, 0.3, 0)
	p.spine_rot = Vector3(0.1, -0.2, 0)
	p.foot_l = Vector3(0.14, A, 0.42)
	p.foot_r = Vector3(-0.14, A, -0.12)
	p.toe_l = 0.4
	p.hand_l = Vector3(0.45, 1.15, 0.2)
	p.hand_r = Vector3(-0.5, 1.05, -0.1)
	p.body_pivot = Vector3.ZERO


# --- Air -------------------------------------------------------------------------

func _ground_dist() -> float:
	var o := runner.global_position
	_ray_q.from = o + Vector3(0, 0.1, 0)
	_ray_q.to = o + Vector3(0, -3.0, 0)
	var r := rig.get_world_3d().direct_space_state.intersect_ray(_ray_q)
	return 3.0 if r.is_empty() else o.y - (r.position as Vector3).y


func _air(p: Pose) -> void:
	var vy := runner.velocity.y
	var t := runner.air_time
	var hs := runner.hspeed()
	var run_w := _ss(2.5, 6.0, hs)
	var ext := _ss(0.0, 0.12, t)
	var gd := _ground_dist()
	var fall_w := _ss(0.5, -4.0, vy)
	var prep := clampf(1.0 - (gd - 0.2) / 1.1, 0.0, 1.0) * _ss(0.0, -2.0, vy)
	var L := lead_leg
	# Rising: a running leap (lead knee up, trail leg back) or a tuck for a standing jump.
	var lead := Vector3(0.11, 0.48, 0.3).lerp(Vector3(0.12, 0.46, 0.12), 1.0 - run_w)
	var trail := Vector3(0.1, 0.34, -0.36).lerp(Vector3(0.12, 0.44, 0.06), 1.0 - run_w)
	# Falling: legs come together and reach for the ground.
	var reach_a := Vector3(0.12, 0.2, 0.12)
	var reach_b := Vector3(0.12, 0.26, -0.06)
	var land_a := Vector3(0.12, A + 0.02, 0.16)
	var land_b := Vector3(0.12, A + 0.05, -0.02)
	var fa := lead.lerp(reach_a, fall_w).lerp(land_a, prep)
	var fb := trail.lerp(reach_b, fall_w).lerp(land_b, prep)
	# Push-off: legs extend from a crouch in the first frames (the body is already rising).
	var push := Vector3(0.12, A, 0.0)
	fa = push.lerp(fa, ext)
	fb = push.lerp(fb, ext)
	if L > 0:
		p.foot_l = fa
		p.foot_r = Vector3(-fb.x, fb.y, fb.z)
	else:
		p.foot_r = Vector3(-fa.x, fa.y, fa.z)
		p.foot_l = fb
	p.pelvis = Vector3(0, lerpf(0.8, 0.95, ext) - 0.06 * prep, 0.02)
	var fall_t := maxf(0.0, t - 0.45) * fall_w
	var flail := clampf(fall_t * 1.5, 0.0, 1.0)
	var arm_up := Vector3(0.24, 1.22, 0.32)
	var arm_back := Vector3(0.26, 0.92, -0.25)
	var arm_out := Vector3(0.55, 1.3 + 0.12 * sin(time * 7.0), 0.05 + 0.15 * cos(time * 7.0))
	var al := (arm_back if L > 0 else arm_up).lerp(arm_out, maxf(fall_w * 0.6, flail))
	var ar := (arm_up if L > 0 else arm_back).lerp(arm_out, maxf(fall_w * 0.6, flail))
	p.hand_l = al
	p.hand_r = Vector3(-ar.x, ar.y, ar.z)
	p.pelvis_rot = Vector3(0.1 * run_w - 0.1 * prep, 0.12 * L * run_w, 0)
	p.spine_rot = Vector3(0.12 * (1.0 - fall_w) + 0.05, -0.15 * L * run_w, 0)
	p.head_rot = Vector3(0.1 * prep - 0.1, 0, 0)
	if walljump_t < 0.35:
		# Kick off a wall: one leg pushes back, arms reach ahead.
		var kw := 1.0 - _ss(0.15, 0.35, walljump_t)
		p.foot_r = p.foot_r.lerp(Vector3(-0.12, 0.3, -0.45), kw)
		p.hand_l = p.hand_l.lerp(Vector3(0.25, 1.4, 0.35), kw)
		p.hand_r = p.hand_r.lerp(Vector3(-0.25, 1.4, 0.35), kw)
	p.body_pivot = Vector3(0, 0.9, 0)


# --- Slide, roll, landings -----------------------------------------------------------

func _slide(p: Pose) -> void:
	var vib := sin(time * 40.0) * 0.012 * clampf(runner.speed / 8.0, 0.0, 1.0)
	p.pelvis = Vector3(0, 0.36 + vib, 0)
	p.pelvis_rot = Vector3(-0.6, 0.18, 0.05)
	p.spine_rot = Vector3(0.3, -0.12, 0)
	p.head_rot = Vector3(0.38, -0.05, 0)
	p.foot_l = Vector3(0.1, 0.1, 0.72)
	p.toe_l = 0.5
	p.foot_r = Vector3(-0.2, 0.09, 0.1)
	p.toe_r = -0.2
	p.knee_out = 0.7
	p.hand_r = Vector3(-0.34, 0.07, -0.14)
	p.hand_l = Vector3(0.3, 0.72, 0.36)
	p.body_pivot = Vector3.ZERO


func _roll(p: Pose) -> void:
	var t := clampf(runner.state_t / 0.62, 0.0, 1.0)
	var e := _ss(0.04, 0.86, t)
	p.body_pivot = Vector3(0, 0.48, 0.05)
	p.body_rot = Vector3(wrapf(TAU * e, -PI, PI), 0, 0)
	var tuck := sin(PI * clampf(t * 1.15, 0.0, 1.0))
	p.pelvis = Vector3(0, lerpf(0.9, 0.62, tuck), 0)
	p.pelvis_rot = Vector3(0.5 * tuck, 0, 0)
	p.spine_rot = Vector3(0.75 * tuck, 0, 0)
	p.head_rot = Vector3(0.55 * tuck, 0, 0)
	p.foot_l = Vector3(0.11, lerpf(A, 0.34, tuck), lerpf(0.05, 0.12, tuck))
	p.foot_r = Vector3(-0.11, lerpf(A, 0.3, tuck), lerpf(-0.05, 0.05, tuck))
	p.hand_l = Vector3(0.2, lerpf(0.5, 0.58, tuck), lerpf(0.4, 0.34, tuck))
	p.hand_r = Vector3(-0.2, lerpf(0.5, 0.58, tuck), lerpf(0.4, 0.34, tuck))
	p.knee_out = 0.15


func _land_hard(p: Pose) -> void:
	var t := clampf(runner.state_t / 0.42, 0.0, 1.0)
	var up := _ss(0.45, 1.0, t)
	p.pelvis = Vector3(0, lerpf(0.5, 0.86, up), -0.02)
	p.pelvis_rot = Vector3(lerpf(0.6, 0.15, up), 0.1, 0)
	p.spine_rot = Vector3(lerpf(0.35, 0.05, up), 0, 0)
	p.head_rot = Vector3(lerpf(-0.4, 0.0, up), 0, 0)
	p.foot_l = Vector3(0.15, A, 0.16)
	p.foot_r = Vector3(-0.15, A, -0.12)
	p.toe_r = -0.3 * (1.0 - up)
	p.hand_l = Vector3(0.26, lerpf(0.06, 0.8, up), lerpf(0.42, 0.1, up))
	p.hand_r = Vector3(-0.42, lerpf(0.55, 0.85, up), 0.1)
	p.knee_out = 0.35
	p.body_pivot = Vector3.ZERO


func _bail(p: Pose) -> void:
	var t := clampf(runner.state_t / 1.15, 0.0, 1.0)
	var stumble := _ss(0.0, 0.22, t)
	var down := _ss(0.15, 0.32, t) * (1.0 - _ss(0.62, 0.95, t))
	var getup := _ss(0.6, 1.0, t)
	p.body_pivot = Vector3.ZERO
	p.body_rot = Vector3(0.5 * stumble * (1.0 - down) * (1.0 - getup), 0, 0)
	p.pelvis = Vector3(0, lerpf(0.9, 0.52, down), lerpf(0.0, -0.1, down))
	p.pelvis_rot = Vector3(lerpf(0.2, 1.05, down), 0, 0)
	p.spine_rot = Vector3(lerpf(0.1, 0.3, down), 0, 0)
	p.head_rot = Vector3(lerpf(0.0, -0.7, down), 0, 0)
	p.foot_l = Vector3(0.14, lerpf(A, 0.1, down), lerpf(0.2 * stumble, -0.42, down))
	p.foot_r = Vector3(-0.14, lerpf(A, 0.1, down), lerpf(-0.15, -0.46, down))
	p.hand_l = Vector3(0.24, lerpf(1.1, 0.08, down), lerpf(0.4, 0.52, down))
	p.hand_r = Vector3(-0.24, lerpf(1.1, 0.08, down), lerpf(0.4, 0.5, down))
	p.knee_out = 0.2


# --- Vaults ------------------------------------------------------------------------

func _hand_rig() -> Vector3:
	return to_rig(runner.mv.get("hand", runner.global_position + Vector3(0, 1, 0.5)))


func _vault_side(p: Pose, lazy: bool) -> void:
	var u := clampf(runner.state_t / float(runner.mv.dur), 0.0, 1.0)
	var s := float(runner.mv.get("side", 1))
	var h := _hand_rig()
	var over := sin(PI * _ss(0.1, 0.85, u))
	var tilt := (0.45 if lazy else 0.7) * over
	p.body_pivot = Vector3(0, 1.0, 0.1)
	p.body_rot = Vector3(0.1 * over, 0, s * tilt)
	p.pelvis = Vector3(0, 0.95, 0)
	p.pelvis_rot = Vector3(0.15, -s * 0.35 * over, 0)
	p.spine_rot = Vector3(0.2 * over, s * 0.2 * over, 0)
	p.head_rot = Vector3(-0.15 * over, -s * 0.2 * over, 0)
	var swing := _ss(0.15, 0.8, u)
	var lag := 0.12 if lazy else 0.04
	var swing2 := _ss(0.15 + lag, 0.8 + lag * 0.5, u)
	var land := _ss(0.75, 1.0, u)
	var fa := Vector3(s * 0.32 + 0.1, 0.42, lerpf(-0.35, 0.35, swing))
	var fb := Vector3(s * 0.32 - 0.1, 0.36, lerpf(-0.4, 0.3, swing2))
	fa = fa.lerp(Vector3(0.12, A, 0.15), land)
	fb = fb.lerp(Vector3(-0.12, A, -0.1), land)
	p.foot_l = fa
	p.foot_r = fb
	# The support hand (opposite the swing side) plants on the obstacle.
	var plant := _ss(0.05, 0.22, u) * (1.0 - _ss(0.55, 0.75, u))
	var support := h + Vector3(-s * 0.12, 0.0, 0.0)
	var free_hand := Vector3(s * 0.55, 1.3, 0.15)
	if s > 0:
		p.hand_r = Vector3(-0.25, 1.0, 0.25).lerp(support, plant)
		p.hand_l = Vector3(0.25, 1.0, 0.1).lerp(free_hand, over)
	else:
		p.hand_l = Vector3(0.25, 1.0, 0.25).lerp(support, plant)
		p.hand_r = Vector3(-0.25, 1.0, 0.1).lerp(free_hand, over)
	p.knee_out = 0.25


func _vault_kong(p: Pose) -> void:
	var u := clampf(runner.state_t / float(runner.mv.dur), 0.0, 1.0)
	var h := _hand_rig()
	var dive := _ss(0.0, 0.32, u) * (1.0 - _ss(0.55, 0.9, u))
	p.body_pivot = Vector3(0, 0.95, 0.2)
	p.body_rot = Vector3(0.95 * dive, 0, 0)
	p.pelvis = Vector3(0, 0.95, 0)
	p.pelvis_rot = Vector3(0.1, 0, 0)
	p.spine_rot = Vector3(0.15 * dive, 0, 0)
	p.head_rot = Vector3(-0.6 * dive, 0, 0)
	var plant := _ss(0.12, 0.3, u) * (1.0 - _ss(0.5, 0.66, u))
	var reach_l := Vector3(0.22, 1.15, 0.45)
	var reach_r := Vector3(-0.22, 1.15, 0.45)
	var after_l := Vector3(0.3, 1.3, 0.25)
	var after_r := Vector3(-0.3, 1.3, 0.25)
	var post := _ss(0.55, 0.9, u)
	p.hand_l = reach_l.lerp(h + Vector3(0.17, 0, 0), plant).lerp(after_l, post * (1.0 - plant))
	p.hand_r = reach_r.lerp(h + Vector3(-0.17, 0, 0), plant).lerp(after_r, post * (1.0 - plant))
	var tuck := _ss(0.15, 0.4, u) * (1.0 - _ss(0.65, 0.92, u))
	var land := _ss(0.8, 1.0, u)
	p.foot_l = Vector3(0.12, A, -0.2).lerp(Vector3(0.12, 0.62, 0.12), tuck).lerp(Vector3(0.12, A, 0.15), land)
	p.foot_r = Vector3(-0.12, 0.2, -0.3).lerp(Vector3(-0.12, 0.58, 0.08), tuck).lerp(Vector3(-0.12, A, -0.05), land)
	p.knee_out = 0.3


func _vault_step(p: Pose) -> void:
	var u := clampf(runner.state_t / float(runner.mv.dur), 0.0, 1.0)
	var h := _hand_rig()
	var step := _ss(0.0, 0.3, u) * (1.0 - _ss(0.45, 0.65, u))
	var over := _ss(0.25, 0.75, u)
	var land := _ss(0.7, 1.0, u)
	p.pelvis = Vector3(0, 0.93, 0)
	p.pelvis_rot = Vector3(0.2, 0, 0)
	p.spine_rot = Vector3(0.15, 0, 0)
	var top := Vector3(-0.1, maxf(h.y, 0.0) + A, h.z)
	p.foot_r = Vector3(-0.12, A + 0.25, -0.15).lerp(top, step).lerp(Vector3(-0.12, A, -0.05), land)
	p.foot_l = Vector3(0.12, 0.3, -0.35).lerp(Vector3(0.12, 0.45, 0.35), over).lerp(Vector3(0.12, A, 0.18), land)
	var plant := _ss(0.05, 0.2, u) * (1.0 - _ss(0.45, 0.6, u))
	p.hand_l = Vector3(0.25, 1.0, 0.2).lerp(h + Vector3(0.15, 0, 0), plant)
	p.hand_r = Vector3(-0.4, 1.15, 0.1)
	p.body_pivot = Vector3.ZERO


# --- Climbing ------------------------------------------------------------------------

func _mantle(p: Pose) -> void:
	var u := clampf(runner.state_t / float(runner.mv.dur), 0.0, 1.0)
	var h := _hand_rig()
	var grip := _ss(0.0, 0.14, u) * (1.0 - _ss(0.78, 0.95, u))
	var pull := _ss(0.35, 0.65, u)
	var stand := _ss(0.72, 1.0, u)
	var climb_up := runner.state == Runner.S.CLIMB_UP
	p.pelvis = Vector3(0, lerpf(0.95, 0.75, pull) + 0.15 * stand, lerpf(-0.05, 0.08, pull))
	p.body_pivot = Vector3(0, 1.0, 0.1)
	p.body_rot = Vector3(0.5 * pull * (1.0 - stand), 0, 0)
	p.pelvis_rot = Vector3(0.15 + 0.2 * pull * (1.0 - stand), 0, 0)
	p.spine_rot = Vector3(0.3 * (1.0 - stand), 0, 0)
	p.head_rot = Vector3(lerpf(-0.35, 0.1, pull), 0, 0)
	p.hand_l = Vector3(0.24, 1.6, 0.3).lerp(h + Vector3(0.2, 0, 0), grip).lerp(Vector3(0.24, 0.88, 0.05), stand)
	p.hand_r = Vector3(-0.24, 1.6, 0.3).lerp(h + Vector3(-0.2, 0, 0), grip).lerp(Vector3(-0.24, 0.88, 0.05), stand)
	# Legs scramble up the face, then one knee comes up onto the edge.
	var scr := sin(u * TAU * 1.5) * (1.0 - pull)
	var face_z := 0.28 if not climb_up else 0.3
	var knee_target := Vector3(-0.12, maxf(h.y, 0.3) + A - 0.05, h.z - 0.1)
	p.foot_r = Vector3(-0.12, 0.35 + 0.18 * scr, face_z).lerp(knee_target, pull * (1.0 - stand)).lerp(Vector3(-0.12, A, 0.0), stand)
	p.foot_l = Vector3(0.12, 0.3 - 0.18 * scr, face_z - 0.05).lerp(Vector3(0.12, 0.2, -0.1), pull).lerp(Vector3(0.12, A, 0.1), stand)
	p.knee_out = 0.25
	p.elbow_out = 0.7


func _hang(p: Pose, dt: float) -> void:
	var l := to_rig(runner.ledge_p)
	var sh := runner.shimmy
	var ph := runner.shimmy_phase * TAU
	var lead := sin(ph) * 0.1 * absf(sh)
	p.hand_l = l + Vector3(0.22 + lead * sh, 0, -0.02)
	p.hand_r = l + Vector3(-0.22 + lead * sh, 0, -0.02)
	var swing := sin(time * 2.1) * 0.025
	p.pelvis = Vector3(swing + sh * 0.04, 0.98, 0.04)
	p.pelvis_rot = Vector3(-0.08, 0, swing * 2.0)
	p.spine_rot = Vector3(0.08, 0, -sh * 0.08)
	p.head_rot = Vector3(-0.3, 0, 0)
	var shuffle := sin(ph) * 0.1 * absf(sh)
	p.foot_l = Vector3(0.13, 0.36 + shuffle, 0.3)
	p.foot_r = Vector3(-0.13, 0.26 - shuffle, 0.28)
	p.toe_l = 0.4
	p.toe_r = 0.4
	p.knee_out = 0.2
	p.elbow_out = 0.8
	p.body_pivot = Vector3(0, 1.8, 0.2)


func _wallrun(p: Pose, dt: float) -> void:
	var side := float(runner.wall_side)
	var f_hz := 1.65
	_wall_phase = fposmod(_wall_phase + f_hz * dt, 1.0)
	var D := 1.0
	for i in 2:
		var pp := fposmod(_wall_phase + (0.0 if i == 0 else 0.5), 1.0)
		var contact := pp < 0.4
		var z := 0.0
		var y := 0.0
		if contact:
			z = D * 0.5 - (pp / 0.4) * D
		else:
			var u := (pp - 0.4) / 0.6
			z = -D * 0.5 + D * _ss(0.1, 1.0, u)
			y = 0.32 * sin(PI * pow(u, 0.7))
		var x := side * 0.2 + (0.08 if i == 0 else -0.08)
		var fpos := Vector3(x, A + y, z)
		if i == 0:
			p.foot_l = fpos
		else:
			p.foot_r = fpos
		if contact and not _contact[i]:
			footstep.emit(runner.surface, 0.8, true)
		_contact[i] = contact
	var c := cos(TAU * _wall_phase)
	p.pelvis = Vector3(side * 0.05, 0.9, 0.04)
	p.body_pivot = Vector3(0, 1.0, 0)
	p.body_rot = Vector3(0.08, 0, side * 0.32)
	p.pelvis_rot = Vector3(0.12, -0.14 * c, 0)
	p.spine_rot = Vector3(0.16, 0.2 * c, 0)
	p.head_rot = Vector3(-0.2, side * 0.1, -side * 0.15)
	var wall_hand := Vector3(side * 0.32, 1.45, 0.28)
	var pump := Vector3(-side * 0.22, 1.0 + maxf(0.3 * c, 0.0), 0.05 + 0.3 * c)
	if side > 0:
		p.hand_l = wall_hand
		p.hand_r = pump
	else:
		p.hand_r = wall_hand
		p.hand_l = pump


func _wallclimb(p: Pose, dt: float) -> void:
	_wall_phase = fposmod(_wall_phase + 2.2 * dt, 1.0)
	var vy := runner.velocity.y
	for i in 2:
		var pp := fposmod(_wall_phase + (0.0 if i == 0 else 0.5), 1.0)
		var contact := pp < 0.5
		var y := 0.0
		if contact:
			y = lerpf(0.6, 0.1, pp / 0.5)
		else:
			y = lerpf(0.1, 0.6, _ss(0.0, 1.0, (pp - 0.5) / 0.5)) + 0.08
		var fp := Vector3(0.12 if i == 0 else -0.12, y, 0.3)
		if i == 0:
			p.foot_l = fp
		else:
			p.foot_r = fp
		if contact and not _contact[i] and vy > 1.0:
			footstep.emit(runner.surface, 0.7, true)
		_contact[i] = contact
	var top := _ss(2.0, 0.0, vy)
	var s := sin(TAU * _wall_phase)
	p.hand_l = Vector3(0.22, 1.55 + 0.2 * s, 0.28).lerp(Vector3(0.22, 2.05, 0.3), top)
	p.hand_r = Vector3(-0.22, 1.55 - 0.2 * s, 0.28).lerp(Vector3(-0.22, 2.05, 0.3), top)
	p.pelvis = Vector3(0, 0.92, -0.04)
	p.pelvis_rot = Vector3(-0.08, 0, 0)
	p.spine_rot = Vector3(-0.05, 0, 0)
	p.head_rot = Vector3(-0.45, 0, 0)
	p.toe_l = 0.5
	p.toe_r = 0.5
	p.body_pivot = Vector3.ZERO


# --- Ground fitting ---------------------------------------------------------------------

func _ground_ik(p: Pose) -> void:
	var g := rig.global_transform
	var space := rig.get_world_3d().direct_space_state
	var offs := [0.0, 0.0]
	var feet := [p.foot_l, p.foot_r]
	for i in 2:
		var f: Vector3 = feet[i]
		var w := g * Vector3(f.x, 0.0, f.z)
		_ray_q.from = w + Vector3(0, 0.55, 0)
		_ray_q.to = w + Vector3(0, -0.6, 0)
		var r := space.intersect_ray(_ray_q)
		if r.is_empty():
			continue
		var gh: float = (r.position as Vector3).y - g.origin.y
		offs[i] = clampf(gh, -0.45, 0.5)
	var lift_l := clampf((p.foot_l.y - A) / 0.25, 0.0, 1.0)
	var lift_r := clampf((p.foot_r.y - A) / 0.25, 0.0, 1.0)
	p.foot_l.y += offs[0] * (1.0 - lift_l * 0.5)
	p.foot_r.y += offs[1] * (1.0 - lift_r * 0.5)
	p.pelvis.y += minf(0.0, minf(offs[0], offs[1]))


func _blob(origin: Vector3) -> void:
	_ray_q.from = origin + Vector3(0, 0.2, 0)
	_ray_q.to = origin + Vector3(0, -7.0, 0)
	var r := rig.get_world_3d().direct_space_state.intersect_ray(_ray_q)
	if r.is_empty():
		rig.place_blob(0.0, origin.y, false)
	else:
		rig.place_blob((r.position as Vector3).y, origin.y + runner.visual_offset.y, true)
