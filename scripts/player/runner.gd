class_name Runner
extends CharacterBody3D
## The freerunner: movement with momentum and every traversal move, on the fixed physics step.
## Origin is at the feet, the body faces +Z when facing_yaw = 0. Moves that follow a path (vault, mantle,
## climb-up) check their path for room before they start and then move the body along it.
## Animation, sound, scoring and the camera listen to `moved` and read the public state below.

signal moved(ev: StringName, info: Dictionary)

enum S { GROUND, AIR, SLIDE, CROUCH, ROLL, VAULT, MANTLE, HANG, CLIMB_UP, WALLRUN, WALLCLIMB, LAND_HARD, BAIL }
const STATE_NAMES := ["ground", "air", "slide", "crouch", "roll", "vault", "mantle", "hang", "climb_up",
	"wallrun", "wallclimb", "land_hard", "bail"]

const GRAV := 24.0
const FALL_MULT := 1.1
const JUMP_V := 7.6
const WALK := 2.2
const JOG := 5.2
const SPRINT := 8.2
const BALANCE_SPEED := 2.4
const CROUCH_SPEED := 1.8
const COYOTE := 0.12
const BUFFER := 0.15
const STAND_H := 1.75
const LOW_H := 0.9
const RADIUS := 0.3
const ROLL_IMPACT := 11.0      # landing speed (m/s) that needs a roll: a drop of about 2.5 m
const BAIL_IMPACT := 17.0      # unrolled landings this hard knock the runner down
const WIPEOUT_IMPACT := 25.5   # nothing saves a landing this hard: respawn
const ROLL_WINDOW := 0.5       # press slide this long before touchdown to roll
const HANG_DROP := 2.0
const STEP_MAX := 0.42
const VAULT_MAX := 1.35
const MANTLE_MAX := 2.45
const GRAB_MIN := 1.2
const GRAB_MAX := 2.4

# --- Public state (read by the animator, camera, HUD and tests) ---
var state := S.GROUND
var state_t := 0.0
var facing_yaw := 0.0
var turn_rate := 0.0           # rad/s of facing change, for lean
var speed := 0.0               # ground speed along the facing direction
var charge := 0.0              # sprint momentum, 0..1
var sprinting := false
var skidding := false
var on_narrow := false
var surface := 0
var air_time := 0.0
var last_impact := 0.0
var visual_offset := Vector3.ZERO  # smooths step-ups and catches; decays to zero
var mv := {}                   # current path move: p0, p1, p2, dur, kind, hand (world), side
var wall_n := Vector3.ZERO
var wall_d := Vector3.ZERO
var wall_side := 1             # +1 wall on the left, -1 on the right
var ledge_p := Vector3.ZERO
var ledge_n := Vector3.ZERO
var shimmy := 0.0              # -1..1 shimmy direction while hanging
var shimmy_phase := 0.0
var ctx := ""                  # traversal the action button would do now
var cam_forward := Vector3(0, 0, -1)
var input_enabled := true
var frozen := false
var last_safe := Vector3.ZERO
var last_safe_yaw := 0.0
var counters := {}             # move counts for tests

# --- Private ---
var wish := Vector3.ZERO
var wish_len := 0.0
var _full_stick_t := 0.0
var _idle_t := 0.0
var coyote_t := 0.0
var jump_buf := 0.0
var action_buf := 0.0
var slide_buf := 0.0
var roll_req := 0.0
var takeoff_hspeed := 0.0
var _jumped := false
var _air_climb_used := false
var wall_cd := 0.0
var _last_wall_n := Vector3.ZERO
var grab_cd := 0.0
var _hang_from := Vector3.ZERO
var _hang_hold := 0.0
var _safe_t := 0.0
var _ctx_tick := 0
var _prev_yaw := 0.0
var _low := false
var _auto_stand := false
var _late_roll_t := 0.0
var _hard_kind := ""
var _ray_q: PhysicsRayQueryParameters3D
var _shape_q: PhysicsShapeQueryParameters3D
var _cap_stand: CapsuleShape3D
var _cap_low: CapsuleShape3D
var _col: CollisionShape3D
var _capsule: CapsuleShape3D


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50.0)
	floor_constant_speed = true
	floor_stop_on_slope = true
	max_slides = 4
	_capsule = CapsuleShape3D.new()
	_capsule.radius = RADIUS
	_capsule.height = STAND_H
	_col = CollisionShape3D.new()
	_col.shape = _capsule
	_col.position.y = STAND_H * 0.5
	add_child(_col)
	_ray_q = PhysicsRayQueryParameters3D.new()
	_ray_q.collision_mask = 1
	_ray_q.hit_from_inside = true
	_ray_q.exclude = [get_rid()]
	_shape_q = PhysicsShapeQueryParameters3D.new()
	_shape_q.collision_mask = 1
	_shape_q.exclude = [get_rid()]
	_cap_stand = CapsuleShape3D.new()
	_cap_stand.radius = RADIUS - 0.04
	_cap_stand.height = STAND_H - 0.1
	_cap_low = CapsuleShape3D.new()
	_cap_low.radius = RADIUS - 0.04
	_cap_low.height = LOW_H - 0.05
	last_safe = global_position


# =============================================================================
# Helpers
# =============================================================================

func fwd() -> Vector3:
	return Vector3(sin(facing_yaw), 0.0, cos(facing_yaw))


func left() -> Vector3:
	return Vector3(cos(facing_yaw), 0.0, -sin(facing_yaw))


static func yaw_of(v: Vector3) -> float:
	return atan2(v.x, v.z)


func hvel() -> Vector3:
	return Vector3(velocity.x, 0.0, velocity.z)


func hspeed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func state_name() -> String:
	return STATE_NAMES[state]


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	_ray_q.from = from
	_ray_q.to = to
	return get_world_3d().direct_space_state.intersect_ray(_ray_q)


## True when a standing (or low) capsule with its feet at p touches nothing.
func fits(p: Vector3, low := false) -> bool:
	var cap := _cap_low if low else _cap_stand
	_shape_q.shape = cap
	_shape_q.transform = Transform3D(Basis(), p + Vector3(0, cap.height * 0.5 + 0.06, 0))
	return get_world_3d().direct_space_state.intersect_shape(_shape_q, 1).is_empty()


func _set_low(on: bool) -> void:
	if on == _low:
		return
	_low = on
	_capsule.height = LOW_H if on else STAND_H
	_col.position.y = _capsule.height * 0.5


func _set_state(s: int) -> void:
	state = s
	state_t = 0.0


func _count(k: String) -> void:
	var key := String(k)
	counters[key] = counters.get(key, 0) + 1


func _emit(ev: StringName, info := {}) -> void:
	_count(ev)
	moved.emit(ev, info)
	Game.log_action(ev)


# =============================================================================
# Main step
# =============================================================================

func _physics_process(dt: float) -> void:
	if frozen:
		return
	_read_input(dt)
	state_t += dt
	jump_buf = maxf(0.0, jump_buf - dt)
	slide_buf = maxf(0.0, slide_buf - dt)
	roll_req = maxf(0.0, roll_req - dt)
	wall_cd = maxf(0.0, wall_cd - dt)
	grab_cd = maxf(0.0, grab_cd - dt)
	if action_buf > 0.0:
		action_buf -= dt
		if action_buf <= 0.0:
			_emit(&"deny")  # pressed the parkour button with nothing to do
	_prev_yaw = facing_yaw
	match state:
		S.GROUND: _ground(dt)
		S.AIR: _air(dt)
		S.SLIDE: _slide(dt)
		S.CROUCH: _crouch(dt)
		S.ROLL: _roll(dt)
		S.VAULT, S.MANTLE, S.CLIMB_UP: _path_move(dt)
		S.HANG: _hang(dt)
		S.WALLRUN: _wallrun(dt)
		S.WALLCLIMB: _wallclimb(dt)
		S.LAND_HARD, S.BAIL: _recover(dt)
	turn_rate = wrapf(facing_yaw - _prev_yaw, -PI, PI) / dt
	visual_offset = visual_offset.lerp(Vector3.ZERO, 1.0 - exp(-12.0 * dt))
	_ctx_tick += 1
	if _ctx_tick % 3 == 0:
		_update_context()
	_track_safe(dt)
	if global_position.y < -8.0:
		_emit(&"wipeout", {"reason": "fell"})


func _read_input(dt: float) -> void:
	var m := PInput.move_vector() if input_enabled else Vector2.ZERO
	var f := Vector3(cam_forward.x, 0.0, cam_forward.z)
	f = f.normalized() if f.length() > 0.01 else Vector3(0, 0, -1)
	var r := f.cross(Vector3.UP)
	wish = r * m.x + f * m.y
	wish_len = minf(wish.length(), 1.0)
	if input_enabled:
		if PInput.consume("jump"):
			jump_buf = BUFFER
		if PInput.consume("action"):
			action_buf = BUFFER
		if PInput.consume("slide"):
			slide_buf = BUFFER
			roll_req = ROLL_WINDOW
			_late_roll_t = 0.0
	else:
		for b in ["jump", "action", "slide"]:
			PInput.consume(b)
	var auto: bool = Settings.get_v("controls/auto_sprint") and m.length() > 0.92
	_full_stick_t = _full_stick_t + dt if auto else 0.0
	sprinting = (PInput.sprint_on() or _full_stick_t > 0.25) and wish_len > 0.3
	# A latched sprint switches itself off after standing still for a moment.
	if wish_len < 0.1 and speed < 0.3:
		_idle_t += dt
		if _idle_t > 1.0 and PInput.sprint_on() and Settings.get_v("controls/sprint_toggle"):
			PInput.set_sprint_latch(false)
	else:
		_idle_t = 0.0


func _floor_info() -> void:
	var p := global_position
	var hit := _ray(p + Vector3(0, 0.3, 0), p + Vector3(0, -0.45, 0))
	if hit.is_empty() or hit.normal == Vector3.ZERO:
		on_narrow = false
		return
	var s := Geo.surface_of(hit.collider, hit.shape)
	surface = s & 15
	on_narrow = (s & Geo.NARROW) != 0
	if on_narrow and wish_len < 0.9:
		# Balance: ease toward the beam's centre line while the stick is not steering hard sideways.
		var owner_id: int = hit.collider.shape_find_owner(hit.shape)
		var node: Node3D = hit.collider.shape_owner_get_owner(owner_id)
		if node:
			var bxf := node.global_transform
			var side := bxf.basis.x.normalized()
			var off := (p - bxf.origin).dot(side)
			if absf(off) < 0.32 and absf(wish.dot(side)) < 0.5:
				var rate := 1.2 * get_physics_process_delta_time()
				global_position -= side * clampf(off, -rate, rate)


# =============================================================================
# Ground
# =============================================================================

func _ground(dt: float) -> void:
	if not is_on_floor():
		coyote_t += dt
		velocity.y -= GRAV * dt
		if coyote_t > COYOTE:
			_enter_air(false)
			_air(dt)
			return
	else:
		coyote_t = 0.0
		velocity.y = 0.0
		_jumped = false
		_air_climb_used = false
	_floor_info()
	var target := 0.0
	if wish_len > 0.08:
		target = wish_len * JOG
		if sprinting:
			target = lerpf(JOG + 0.6, SPRINT, charge) * minf(1.0, wish_len * 1.1)
	if on_narrow:
		target = minf(target, BALANCE_SPEED)
		if speed > BALANCE_SPEED:
			speed = move_toward(speed, BALANCE_SPEED, 16.0 * dt)  # stepping onto a beam reins the run in
	if sprinting and speed > JOG - 0.4:
		charge = minf(1.0, charge + dt / 1.3)
	elif speed < JOG * 0.7:
		charge = maxf(0.0, charge - dt * 1.5)
	if wish_len > 0.08:
		var want := yaw_of(wish)
		var diff := wrapf(want - facing_yaw, -PI, PI)
		if not skidding and absf(diff) > 2.4 and speed > 5.0:
			skidding = true
			_emit(&"skid")
		if skidding:
			speed = move_toward(speed, 0.0, 26.0 * dt)
			if speed < 1.8:
				facing_yaw = want
				skidding = false
		else:
			var rate := lerpf(14.0, 4.4, clampf(speed / SPRINT, 0.0, 1.0))
			facing_yaw = wrapf(facing_yaw + clampf(diff, -rate * dt, rate * dt), -PI, PI)
			if absf(diff) > 1.2:
				target *= 0.85
	else:
		skidding = false
	if not skidding:
		var a := 0.0
		if target > speed:
			a = 16.0 if speed < JOG else 6.5
		else:
			a = 20.0 if wish_len < 0.08 else 9.0
		speed = move_toward(speed, target, a * dt)
	var f := fwd()
	velocity.x = f.x * speed
	velocity.z = f.z * speed
	# Actions.
	if slide_buf > 0.0:
		slide_buf = 0.0
		if speed >= 3.4 and not on_narrow:
			_enter_slide()
		else:
			_enter_crouch(false)
		return
	if jump_buf > 0.0 or action_buf > 0.0:
		var by_jump := jump_buf > 0.0
		if _ground_traversal(by_jump, true):
			jump_buf = 0.0
			action_buf = 0.0
			return
		if by_jump:
			jump_buf = 0.0
			action_buf = 0.0
			_do_jump()
			return
	elif Settings.get_v("controls/auto_vault") and speed >= 2.8 and wish_len > 0.5 and wish.normalized().dot(f) > 0.7:
		if _ground_traversal(false, false):
			return
	move_and_slide()
	if is_on_wall() and wish_len > 0.2:
		_step_up()


func _do_jump() -> void:
	var f := fwd()
	var hs := speed + (0.25 if sprinting else 0.0)
	velocity = Vector3(f.x * hs, JUMP_V, f.z * hs)
	_jumped = true
	_enter_air(true)
	_emit(&"jump", {"speed": hs, "on_narrow": on_narrow})
	move_and_slide()


func _enter_air(jumped: bool) -> void:
	_set_state(S.AIR)
	air_time = 0.0
	takeoff_hspeed = hspeed()
	_jumped = jumped
	if _low and fits(global_position):
		_set_low(false)


func _step_up() -> void:
	if speed < 0.4 or not is_on_floor():
		return
	var f := fwd()
	var p := global_position
	var lo := _ray(p + Vector3(0, 0.08, 0), p + Vector3(0, 0.08, 0) + f * (RADIUS + 0.3))
	if lo.is_empty() or lo.normal == Vector3.ZERO:
		return
	var hi := _ray(p + Vector3(0, STEP_MAX + 0.06, 0), p + Vector3(0, STEP_MAX + 0.06, 0) + f * (RADIUS + 0.4))
	if not hi.is_empty():
		return
	var probe := p + f * (RADIUS + 0.22)
	var dn := _ray(probe + Vector3(0, STEP_MAX + 0.05, 0), probe + Vector3(0, 0.02, 0))
	if dn.is_empty() or dn.normal.y < 0.7:
		return
	var h: float = dn.position.y - p.y
	if h < 0.03 or h > STEP_MAX:
		return
	var np := p + Vector3(0, h + 0.02, 0) + f * 0.14
	if not fits(np, _low):
		return
	global_position = np
	visual_offset.y -= h
	_emit(&"step_up", {"h": h})


# =============================================================================
# Sensing obstacles
# =============================================================================

## Looks ahead along dir for an obstacle and measures it. Returns {} when nothing is in reach.
## Keys: point (on the face), n (outward normal), height (top above the feet), top_y, tall (taller than
## mantle reach), thickness, land (Vector3 or null: ground beyond), low_bar (slide-under obstacle).
func probe_front(dir: Vector3, reach: float) -> Dictionary:
	var p := global_position
	var hit := {}
	for hgt in [0.35, 0.75, 1.15]:
		var from := p + Vector3(0, hgt, 0)
		var r := _ray(from, from + dir * (RADIUS + reach))
		if not r.is_empty() and r.normal != Vector3.ZERO and absf(r.normal.y) < 0.35:
			hit = r
			break
	if hit.is_empty():
		# Something at head height only: a bar to slide under.
		var hb := _ray(p + Vector3(0, 1.5, 0), p + Vector3(0, 1.5, 0) + dir * (RADIUS + reach))
		if not hb.is_empty() and hb.normal != Vector3.ZERO:
			return {"low_bar": true, "point": hb.position}
		return {}
	var n: Vector3 = hit.normal
	n.y = 0.0
	n = n.normalized()
	var face: Vector3 = hit.position
	var inward := -n
	var top_from := Vector3(face.x, p.y + MANTLE_MAX + 0.15, face.z) + inward * 0.22
	var top := _ray(top_from, Vector3(top_from.x, p.y + 0.15, top_from.z))
	var out := {"point": face, "n": n, "low_bar": false}
	if top.is_empty():
		return {}
	if top.normal == Vector3.ZERO:
		out["tall"] = true
		out["height"] = 99.0
		# Measure how tall: needed for wall runs up and ledge grabs.
		var wall_hi := _ray(p + Vector3(0, 2.3, 0), p + Vector3(0, 2.3, 0) + dir * (RADIUS + reach + 0.3))
		out["wall_ok"] = not wall_hi.is_empty() and wall_hi.normal != Vector3.ZERO and absf(wall_hi.normal.y) < 0.35
		return out
	if top.normal.y < 0.75:
		return {}
	var top_y: float = top.position.y
	if top_y - p.y > MANTLE_MAX:
		out["tall"] = true
		out["height"] = top_y - p.y
		out["wall_ok"] = true
		return out
	out["tall"] = false
	out["top_y"] = top_y
	out["height"] = top_y - p.y
	# Room above the edge for hands and body.
	var above := _ray(Vector3(top.position.x, top_y + 0.05, top.position.z), Vector3(top.position.x, top_y + 1.0, top.position.z))
	out["head_room"] = above.is_empty()
	# Thickness: walk inward until the top surface ends.
	var th := 0.0
	var ended := false
	for i in range(1, 9):
		var d := 0.3 * i
		var sp := Vector3(face.x, top_y + 0.3, face.z) + inward * d
		var s := _ray(sp, sp + Vector3(0, -0.5, 0))
		if s.is_empty() or s.normal == Vector3.ZERO or absf(s.position.y - top_y) > 0.2:
			th = d - 0.15
			ended = true
			break
	out["thickness"] = th if ended else 9.0
	out["land"] = null
	if ended:
		var lp := Vector3(face.x, top_y + 0.2, face.z) + inward * (th + 0.9)
		var ld := _ray(lp, lp + Vector3(0, -4.0 - (top_y - p.y), 0))
		if not ld.is_empty() and ld.normal != Vector3.ZERO and ld.normal.y > 0.7:
			out["land"] = ld.position
		out["far_edge"] = Vector3(face.x, top_y, face.z) + inward * th
	return out


## Finds a ledge to grab in front of the body while airborne. Returns {} or {point, n, rel}.
func probe_ledge(dir: Vector3) -> Dictionary:
	var p := global_position
	for hgt in [1.3, 1.8, 0.8]:
		var from := p + Vector3(0, hgt, 0)
		var r := _ray(from, from + dir * (RADIUS + 0.6))
		if r.is_empty() or r.normal == Vector3.ZERO or absf(r.normal.y) > 0.3:
			continue
		var n: Vector3 = r.normal
		n.y = 0.0
		n = n.normalized()
		if dir.dot(-n) < 0.45:
			return {}
		var face: Vector3 = r.position
		var t_from := Vector3(face.x, p.y + GRAB_MAX + 0.1, face.z) - n * 0.22
		var t := _ray(t_from, Vector3(t_from.x, p.y + 0.35, t_from.z))
		if t.is_empty() or t.normal == Vector3.ZERO or t.normal.y < 0.75:
			continue
		var rel: float = t.position.y - p.y
		var above := _ray(t.position + Vector3(0, 0.05, 0), t.position + Vector3(0, 0.9, 0))
		if not above.is_empty():
			continue
		return {"point": Vector3(face.x, t.position.y, face.z), "n": n, "rel": rel}
	return {}


## Wall on one side (side +1 = left) at chest height, for wall runs. Returns {} or {point, n}.
func probe_side(side: int, reach := 1.25) -> Dictionary:
	var p := global_position + Vector3(0, 1.15, 0)
	var dir := left() * side
	var r := _ray(p, p + dir * reach)
	if r.is_empty() or r.normal == Vector3.ZERO or absf(r.normal.y) > 0.25:
		return {}
	var n: Vector3 = r.normal
	n.y = 0.0
	return {"point": r.position, "n": n.normalized()}


func _reach() -> float:
	return clampf(0.45 + speed * 0.11, 0.6, 1.5)


# =============================================================================
# Ground traversal: vault, mantle, wall climb
# =============================================================================

## Tries the move the obstacle ahead offers. pressed: the player asked (jump or action). Returns true if started.
func _ground_traversal(by_jump: bool, pressed: bool) -> bool:
	var f := fwd()
	if wish_len > 0.3:
		var wd := wish.normalized()
		if pressed and wd.dot(f) > 0.3:
			f = wd
	var reach := _reach() if pressed else clampf(0.35 + speed * 0.08, 0.5, 1.1)
	var o := probe_front(f, reach)
	if o.is_empty() or o.get("low_bar", false):
		return false
	if o.get("tall", false):
		if pressed and o.get("wall_ok", false) and f.dot(-o.n) > 0.6:
			_start_wallclimb(o.n)
			return true
		return false
	var h: float = o.height
	if h <= STEP_MAX or not o.head_room:
		return false
	var thin: bool = o.thickness <= (2.4 if speed >= 5.5 else 1.7)
	var vault_ok: bool = h <= VAULT_MAX and thin and o.land != null and (speed >= 1.5 or o.thickness < 0.45)
	# Never vault off a big drop (a roof edge) unless the player asked for it.
	if vault_ok and not pressed and o.top_y - (o.land as Vector3).y > 1.4:
		return false
	if vault_ok:
		if _start_vault(o, f):
			return true
	if not pressed and (h > VAULT_MAX or o.thickness < 0.6):
		return false
	if h <= MANTLE_MAX:
		return _start_mantle(o, f, false)
	return false


func _start_vault(o: Dictionary, f: Vector3) -> bool:
	var p := global_position
	var n: Vector3 = o.n
	var dirv := -n
	var top_y: float = o.top_y
	var h: float = o.height
	var th: float = o.thickness
	var d_face := maxf(0.0, (o.point - p).dot(dirv))
	var sp := maxf(speed, 2.5)
	var kind := "lazy"
	if th > 1.0 or (sp >= 6.0 and th > 0.4 and h >= 0.7):
		kind = "kong"
	elif h <= 0.7:
		kind = "step"
	elif sp >= 5.6:
		kind = "speed"
	var land: Vector3 = o.land
	var drop := top_y - land.y
	var land_dist := clampf(sp * 0.16, 0.6, 1.5)
	var p2 := Vector3(p.x, 0, p.z) + dirv * (d_face + th + land_dist)
	var into_air := drop > 1.4
	if into_air:
		p2.y = top_y - 0.35
	else:
		p2.y = land.y
	var apex_y := top_y + (0.32 if kind == "kong" else 0.12)
	var p1 := Vector3(p.x, 0, p.z) + dirv * (d_face + th * 0.5)
	p1.y = apex_y + 0.25  # control point above the apex so the curve peaks over the obstacle
	var apex := Vector3(p1.x, apex_y, p1.z)
	if not fits(apex, true):
		return false
	if not into_air and not fits(p2):
		return false
	var total := d_face + th + land_dist
	var dur := clampf(total / sp, 0.32, 0.62)
	if kind == "kong":
		dur = clampf(dur * 1.05, 0.38, 0.66)
	var side := 1 if (Game.rng.randi() % 2 == 0) else -1
	mv = {"p0": p, "p1": p1, "p2": p2, "dur": dur, "kind": kind, "into_air": into_air,
		"hand": Vector3(o.point.x, top_y, o.point.z) + dirv * minf(0.25, th * 0.5),
		"exit": clampf(sp * (1.04 if kind == "kong" else 0.96), 3.0, SPRINT + 0.6), "side": side, "height": h, "top_y": top_y}
	facing_yaw = yaw_of(dirv)
	_set_state(S.VAULT)
	_emit(&"vault", {"kind": kind, "height": h})
	return true


func _start_mantle(o: Dictionary, f: Vector3, from_air: bool) -> bool:
	var p := global_position
	var n: Vector3 = o.n
	var top_y: float = o.top_y if o.has("top_y") else o.point.y
	var face: Vector3 = o.point
	var inset := clampf(float(o.get("thickness", 0.84)) * 0.5, 0.15, 0.42)
	var target := Vector3(face.x, top_y, face.z) - n * inset
	# The body must end standing on the obstacle, not in the air past a thin edge.
	var sup := _ray(target + Vector3(0, 0.3, 0), target + Vector3(0, -0.25, 0))
	if sup.is_empty() or sup.normal == Vector3.ZERO:
		return false
	var low_end := false
	if not fits(target):
		if fits(target, true):
			low_end = true
		else:
			return false
	var h := top_y - p.y
	var dur := clampf(0.3 + 0.12 * h, 0.32, 0.72) * (0.85 if from_air else 1.0)
	var side_pos := Vector3(face.x, p.y, face.z) + n * 0.34
	mv = {"p0": p, "p1": side_pos, "p2": target, "dur": dur, "kind": "mantle", "top_y": top_y, "low_end": low_end,
		"hand": Vector3(face.x, top_y, face.z), "n": n, "exit": minf(maxf(speed, hspeed()) * 0.55, 4.5), "height": h}
	facing_yaw = yaw_of(-n)
	_set_state(S.MANTLE)
	_emit(&"mantle", {"height": h, "from_air": from_air})
	return true


func _start_wallclimb(n: Vector3) -> void:
	wall_n = n
	facing_yaw = yaw_of(-n)
	velocity = Vector3(0, 7.0, 0) - n * 0.6
	_set_state(S.WALLCLIMB)
	_emit(&"wallclimb")


# =============================================================================
# Air
# =============================================================================

func _air(dt: float) -> void:
	air_time += dt
	var g := GRAV * (FALL_MULT if velocity.y < 0.0 else 1.0)
	velocity.y = maxf(velocity.y - g * dt, -42.0)
	var h := hvel()
	var cap := maxf(takeoff_hspeed, 3.5)
	if wish_len > 0.05:
		h += wish * 7.5 * dt
		if h.length() > cap:
			h = h.normalized() * cap
	velocity.x = h.x
	velocity.z = h.z
	if h.length() > 1.0:
		facing_yaw = lerp_angle(facing_yaw, yaw_of(h), 1.0 - exp(-8.0 * dt))
	elif wish_len > 0.1:
		facing_yaw = lerp_angle(facing_yaw, yaw_of(wish), 1.0 - exp(-6.0 * dt))
	# Coyote jump: walked off an edge a moment ago.
	if jump_buf > 0.0 and not _jumped and air_time < COYOTE:
		jump_buf = 0.0
		speed = h.length()
		_do_jump()
		return
	if jump_buf > 0.0 and _try_air_wall_jump():
		return
	if _try_wallrun():
		return
	if _try_ledge():
		return
	var vy := velocity.y
	move_and_slide()
	if is_on_floor():
		_land(-vy)


func _land(impact: float) -> void:
	last_impact = impact
	var rolled: bool = roll_req > 0.0 or Settings.get_v("access/assist_roll")
	var hs := hspeed()
	if hs > 0.8:
		facing_yaw = yaw_of(hvel())
	_floor_info()
	var precision := _precision_landing()
	if impact >= WIPEOUT_IMPACT:
		_set_state(S.BAIL)
		speed = 0.0
		velocity = Vector3.ZERO
		_emit(&"wipeout", {"reason": "impact", "impact": impact})
		return
	if impact >= ROLL_IMPACT and rolled and not precision:
		_enter_roll()
		return
	if impact >= BAIL_IMPACT:
		_set_state(S.BAIL)
		speed = 0.0
		charge = 0.0
		velocity = Vector3.ZERO
		_late_roll_t = 0.0
		_emit(&"bail", {"impact": impact})
		return
	if impact >= ROLL_IMPACT:
		_set_state(S.LAND_HARD)
		speed = hs * 0.25
		charge = 0.0
		_late_roll_t = 0.0
		_emit(&"land_hard", {"impact": impact, "surface": surface})
		return
	_set_state(S.GROUND)
	speed = hs
	coyote_t = 0.0
	velocity.y = 0.0
	_emit(&"land", {"impact": impact, "surface": surface, "precision": precision})
	if precision:
		_emit(&"precision")
	if jump_buf > 0.0:
		jump_buf = 0.0
		_do_jump()


## A landing on a small top (a post, a rail, a beam end) counts as a precision landing.
func _precision_landing() -> bool:
	if on_narrow:
		return true
	var p := global_position + Vector3(0, 0.2, 0)
	var miss := 0
	for d in [Vector3(0.38, 0, 0), Vector3(-0.38, 0, 0), Vector3(0, 0, 0.38), Vector3(0, 0, -0.38)]:
		var r := _ray(p + d, p + d + Vector3(0, -0.45, 0))
		if r.is_empty():
			miss += 1
	return miss >= 3


func _try_air_wall_jump() -> bool:
	var f := fwd()
	var r := _ray(global_position + Vector3(0, 1.1, 0), global_position + Vector3(0, 1.1, 0) + f * (RADIUS + 0.55))
	if r.is_empty() or r.normal == Vector3.ZERO or absf(r.normal.y) > 0.3:
		return false
	var n: Vector3 = r.normal
	n.y = 0.0
	n = n.normalized()
	if f.dot(-n) < 0.55:
		return false
	jump_buf = 0.0
	# Moving into the wall early in a jump: run up it once. Otherwise kick off it.
	if not _air_climb_used and velocity.y > -2.5 and wish_len > 0.3 and wish.normalized().dot(-n) > 0.4:
		var o := probe_front(f, 0.7)
		if o.get("tall", false) and o.get("wall_ok", false):
			_air_climb_used = true
			_start_wallclimb(n)
			velocity.y = maxf(velocity.y, 5.6)
			return true
	_rebound(n, 0.0)
	return true


func _rebound(n: Vector3, keep_tangent: float) -> void:
	var tangent := hvel() - n * hvel().dot(n)
	velocity = n * 5.4 + tangent * keep_tangent
	velocity.y = 7.2
	facing_yaw = yaw_of(Vector3(velocity.x, 0, velocity.z))
	takeoff_hspeed = hspeed()
	_last_wall_n = n
	wall_cd = 0.3
	_enter_air(true)
	_emit(&"walljump", {"rebound": true})


func _try_wallrun() -> bool:
	if air_time < 0.05:
		return false
	var hs := hspeed()
	if hs < 4.4 or velocity.y < -7.0:
		return false
	var hv := hvel() / hs
	for side in [1, -1]:
		var w := probe_side(side)
		if w.is_empty():
			continue
		var n: Vector3 = w.n
		if absf(hv.dot(n)) > 0.55:
			continue
		if wall_cd > 0.0 and n.dot(_last_wall_n) > 0.5:
			continue
		# The wall must continue ahead and reach down to the hips.
		var p := global_position
		var ahead := _ray(p + Vector3(0, 1.15, 0) + hv * 0.7, p + Vector3(0, 1.15, 0) + hv * 0.7 - n * 1.2)
		var low := _ray(p + Vector3(0, 0.5, 0), p + Vector3(0, 0.5, 0) - n * 1.2)
		if ahead.is_empty() or low.is_empty():
			continue
		wall_n = n
		wall_d = (hv - n * hv.dot(n)).normalized()
		wall_side = side
		speed = maxf(hs, 5.0)
		velocity.y = clampf(velocity.y + 1.0, 2.0, 4.0)
		facing_yaw = yaw_of(wall_d)
		_set_state(S.WALLRUN)
		_emit(&"wallrun_start", {"side": side})
		return true
	return false


func _try_ledge() -> bool:
	if grab_cd > 0.0 or velocity.y > 3.2:
		return false
	var dir := fwd()
	var hv := hvel()
	if hv.length() > 1.0:
		dir = hv.normalized()
	var want := action_buf > 0.0
	if not want and Settings.get_v("controls/auto_vault"):
		want = (wish_len > 0.2 and wish.normalized().dot(dir) > 0.2) or hv.dot(dir) > 1.5
	if not want:
		return false
	var l := probe_ledge(dir)
	if l.is_empty():
		return false
	var rel: float = l.rel
	if rel < 0.35 or rel > GRAB_MAX:
		return false
	action_buf = 0.0
	if rel <= GRAB_MIN:
		var o := {"point": l.point, "n": l.n, "top_y": l.point.y}
		return _start_mantle(o, dir, true)
	_start_hang(l.point, l.n)
	return true


# =============================================================================
# Slide, crouch, roll, recovery
# =============================================================================

func _enter_slide() -> void:
	_set_state(S.SLIDE)
	speed = minf(speed + 0.8, 9.6)
	_set_low(true)
	_emit(&"slide_start")


func _slide(dt: float) -> void:
	var slope := 0.0
	if is_on_floor():
		var fnorm := get_floor_normal()
		slope = GRAV * fwd().dot(Vector3(fnorm.x, 0, fnorm.z))
		velocity.y = 0.0
		coyote_t = 0.0
	else:
		velocity.y -= GRAV * dt
		coyote_t += dt
	speed = maxf(0.0, speed + (slope - 3.2) * dt)
	if wish_len > 0.2:
		facing_yaw = wrapf(facing_yaw + clampf(wrapf(yaw_of(wish) - facing_yaw, -PI, PI), -1.6 * dt, 1.6 * dt), -PI, PI)
	var f := fwd()
	velocity.x = f.x * speed
	velocity.z = f.z * speed
	move_and_slide()
	if coyote_t > COYOTE:
		_enter_air(false)
		return
	if jump_buf > 0.0 and fits(global_position):
		jump_buf = 0.0
		_set_low(false)
		speed += 0.6
		_do_jump()
		velocity.y = JUMP_V * 0.95
		_emit(&"slide_jump")
		return
	if state_t > 0.35 and (speed < 2.8 or state_t > 1.15):
		if fits(global_position):
			_set_low(false)
			_set_state(S.GROUND)
			_emit(&"slide_end")
		else:
			_enter_crouch(true)


func _enter_crouch(auto_stand: bool) -> void:
	_set_state(S.CROUCH)
	_set_low(true)
	_auto_stand = auto_stand
	speed = minf(speed, CROUCH_SPEED + 1.0)


func _crouch(dt: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAV * dt
	else:
		velocity.y = 0.0
	var target := wish_len * CROUCH_SPEED
	speed = move_toward(speed, target, 12.0 * dt)
	if wish_len > 0.08:
		facing_yaw = wrapf(facing_yaw + clampf(wrapf(yaw_of(wish) - facing_yaw, -PI, PI), -8.0 * dt, 8.0 * dt), -PI, PI)
	var f := fwd()
	velocity.x = f.x * speed
	velocity.z = f.z * speed
	move_and_slide()
	var stand_wanted := slide_buf > 0.0 or jump_buf > 0.0 or (sprinting and wish_len > 0.5) or (_auto_stand and state_t > 0.1)
	if stand_wanted and fits(global_position):
		slide_buf = 0.0
		jump_buf = 0.0
		_set_low(false)
		_set_state(S.GROUND)


func _enter_roll() -> void:
	_set_state(S.ROLL)
	var hs := hspeed()
	if wish_len > 0.3 and hs < 2.0:
		facing_yaw = yaw_of(wish)
	speed = maxf(hs * 0.92, 4.0)
	_set_low(true)
	_emit(&"roll", {"impact": last_impact})


func _roll(dt: float) -> void:
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= GRAV * dt
	speed = maxf(speed - 1.4 * dt, 3.5)
	if wish_len > 0.2:
		facing_yaw = wrapf(facing_yaw + clampf(wrapf(yaw_of(wish) - facing_yaw, -PI, PI), -2.2 * dt, 2.2 * dt), -PI, PI)
	var f := fwd()
	velocity.x = f.x * speed
	velocity.z = f.z * speed
	move_and_slide()
	if jump_buf > 0.0 and state_t > 0.32 and fits(global_position):
		jump_buf = 0.0
		_set_low(false)
		_do_jump()
		return
	if state_t > 0.62:
		if fits(global_position):
			_set_low(false)
			_set_state(S.GROUND)
		else:
			_enter_crouch(true)


func _recover(dt: float) -> void:
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= GRAV * dt
	speed = speed * exp(-7.0 * dt)
	var f := fwd()
	velocity.x = f.x * speed
	velocity.z = f.z * speed
	move_and_slide()
	# A slide pressed in the first moments after a hard landing still turns it into a roll.
	if state == S.LAND_HARD and slide_buf > 0.0 and state_t < 0.12:
		slide_buf = 0.0
		speed = maxf(hspeed(), last_impact * 0.2)
		_enter_roll()
		return
	var dur := 0.42 if state == S.LAND_HARD else 1.15
	if state == S.LAND_HARD and state_t > 0.25 and jump_buf > 0.0:
		jump_buf = 0.0
		_set_state(S.GROUND)
		_do_jump()
		return
	if state_t > dur:
		_set_state(S.GROUND)


# =============================================================================
# Path moves: vault, mantle, climb up
# =============================================================================

static func _bez(a: Vector3, b: Vector3, c: Vector3, t: float) -> Vector3:
	var u := 1.0 - t
	return a * u * u + b * 2.0 * u * t + c * t * t


func _path_move(dt: float) -> void:
	var u := clampf(state_t / float(mv.dur), 0.0, 1.0)
	var prev := global_position
	var p0: Vector3 = mv.p0
	var p1: Vector3 = mv.p1
	var p2: Vector3 = mv.p2
	var pos: Vector3
	match state:
		S.VAULT:
			# Horizontal progress stays linear to keep momentum; height follows the arc.
			var hp := p0.lerp(p2, u)
			var arc := _bez(p0, p1, p2, u)
			pos = Vector3(hp.x, arc.y, hp.z)
		S.MANTLE, S.CLIMB_UP:
			var top_y: float = mv.top_y
			var split := 0.55 if state == S.MANTLE else 0.5
			if u < split:
				var k := u / split
				var e := 1.0 - (1.0 - k) * (1.0 - k)
				var hpos := p0.lerp(p1, minf(1.0, k * 1.6))
				pos = Vector3(hpos.x, lerpf(p0.y, top_y - 0.12, e), hpos.z)
			else:
				var k2 := (u - split) / (1.0 - split)
				var e2 := k2 * k2 * (3.0 - 2.0 * k2)
				var start := Vector3(p1.x, top_y - 0.12, p1.z)
				pos = start.lerp(p2, e2)
	global_position = pos
	velocity = (pos - prev) / dt
	if u >= 1.0:
		_finish_path()


func _finish_path() -> void:
	var f := fwd()
	match state:
		S.VAULT:
			speed = mv.exit
			velocity = Vector3(f.x * speed, 0.0, f.z * speed)
			if mv.into_air:
				velocity.y = 1.0
				_enter_air(true)
				takeoff_hspeed = speed
			else:
				_set_state(S.GROUND)
				coyote_t = 0.0
		S.MANTLE:
			speed = mv.exit
			velocity = Vector3(f.x * speed, 0.0, f.z * speed)
			if mv.get("low_end", false):
				_enter_crouch(true)
			else:
				_set_state(S.GROUND)
		S.CLIMB_UP:
			speed = 0.0
			velocity = Vector3.ZERO
			if mv.get("low_end", false):
				_enter_crouch(true)
			else:
				_set_state(S.GROUND)
	_emit(&"move_end")


# =============================================================================
# Hang, shimmy, climb up
# =============================================================================

func _start_hang(point: Vector3, n: Vector3) -> void:
	ledge_p = point
	ledge_n = n
	_hang_from = global_position
	var fall := -velocity.y
	facing_yaw = yaw_of(-n)
	velocity = Vector3.ZERO
	speed = 0.0
	shimmy = 0.0
	_hang_hold = 0.0
	_set_state(S.HANG)
	_emit(&"grab", {"fall": fall})


func hang_target() -> Vector3:
	return ledge_p + ledge_n * 0.36 + Vector3(0, -HANG_DROP, 0)


func _hang(dt: float) -> void:
	var target := hang_target()
	var catch_t := clampf(state_t / 0.14, 0.0, 1.0)
	var prev := global_position
	global_position = _hang_from.lerp(target, catch_t) if catch_t < 1.0 else target
	velocity = (global_position - prev) / dt
	var tangent := ledge_n.cross(Vector3.UP).normalized()
	var lat := wish.dot(tangent)
	shimmy = 0.0
	if catch_t >= 1.0 and absf(lat) > 0.3 and wish.dot(ledge_n) < 0.5:
		var dir := signf(lat)
		var step := tangent * dir * 1.3 * dt
		if _ledge_continues(ledge_p + step + tangent * dir * 0.35):
			ledge_p += step
			shimmy = dir
			shimmy_phase += dt * 2.6
			global_position = hang_target()
			_hang_from = global_position
	var toward := wish.dot(-ledge_n)
	if toward > 0.6 and Settings.get_v("controls/auto_vault"):
		_hang_hold += dt
	else:
		_hang_hold = 0.0
	if state_t < 0.15:
		return
	if jump_buf > 0.0:
		jump_buf = 0.0
		if wish_len > 0.4 and wish.dot(ledge_n) > 0.5:
			# Kick off the wall, turning away from it.
			velocity = ledge_n * 4.6
			velocity.y = 6.4
			facing_yaw = yaw_of(ledge_n)
			takeoff_hspeed = 4.6
			grab_cd = 0.35
			_enter_air(true)
			_emit(&"walljump", {"rebound": true, "from_hang": true})
			return
		_try_climb_up()
		return
	if action_buf > 0.0 or _hang_hold > 0.3:
		action_buf = 0.0
		_hang_hold = 0.0
		_try_climb_up()
		return
	if slide_buf > 0.0 or (wish_len > 0.6 and wish.dot(ledge_n) > 0.75 and state_t > 0.4):
		slide_buf = 0.0
		velocity = ledge_n * 1.0
		grab_cd = 0.4
		_enter_air(false)
		_emit(&"drop")


func _ledge_continues(p: Vector3) -> bool:
	var top := _ray(Vector3(p.x, p.y + 0.4, p.z) - ledge_n * 0.18, Vector3(p.x, p.y - 0.25, p.z) - ledge_n * 0.18)
	if top.is_empty() or top.normal == Vector3.ZERO or absf(top.position.y - p.y) > 0.2:
		return false
	var wall := _ray(p + ledge_n * 0.5 + Vector3(0, -0.4, 0), p - ledge_n * 0.3 + Vector3(0, -0.4, 0))
	return not wall.is_empty()


func _try_climb_up() -> void:
	var target := ledge_p - ledge_n * 0.42
	var low_end := false
	if not fits(target):
		if fits(target, true):
			low_end = true
		else:
			_emit(&"deny")
			return
	var p := global_position
	mv = {"p0": p, "p1": Vector3(ledge_p.x, p.y, ledge_p.z) + ledge_n * 0.3, "p2": target, "dur": 0.62,
		"kind": "climb_up", "top_y": ledge_p.y, "low_end": low_end, "hand": ledge_p, "n": ledge_n, "height": HANG_DROP}
	_set_state(S.CLIMB_UP)
	_emit(&"climb_up")


# =============================================================================
# Wall run and wall climb
# =============================================================================

func _wallrun(dt: float) -> void:
	var gs := 0.0 if state_t < 0.12 else (0.34 if state_t < 0.9 else 0.85)
	velocity.y -= GRAV * gs * dt
	speed = maxf(speed - 0.5 * dt, 4.0)
	var hv := wall_d * speed - wall_n * 1.5
	velocity.x = hv.x
	velocity.z = hv.z
	facing_yaw = yaw_of(wall_d)
	var p := global_position + Vector3(0, 1.15, 0)
	var w := _ray(p, p - wall_n * 1.15)
	if w.is_empty() or w.normal == Vector3.ZERO or absf(w.normal.y) > 0.25:
		_end_wallrun(0.4)
		return
	var nn: Vector3 = w.normal
	nn.y = 0.0
	wall_n = nn.normalized()
	wall_d = (wall_d - wall_n * wall_d.dot(wall_n)).normalized()
	if jump_buf > 0.0:
		jump_buf = 0.0
		velocity = wall_d * speed * 0.85 + wall_n * 5.4
		velocity.y = 7.6
		facing_yaw = yaw_of(Vector3(velocity.x, 0, velocity.z))
		_last_wall_n = wall_n
		wall_cd = 0.35
		_enter_air(true)
		takeoff_hspeed = hspeed()
		_emit(&"walljump", {"rebound": false, "side": wall_side})
		return
	if state_t > 0.15 and (slide_buf > 0.0 or (wish_len > 0.5 and wish.normalized().dot(wall_n) > 0.75)):
		slide_buf = 0.0
		_end_wallrun(1.5)
		return
	if state_t > 1.35 or velocity.y < -5.0:
		_end_wallrun(0.8)
		return
	move_and_slide()
	if is_on_floor():
		_set_state(S.GROUND)
		_emit(&"wallrun_end", {"landed": true})
		_emit(&"land", {"impact": maxf(0.0, -velocity.y), "surface": surface, "precision": false})


func _end_wallrun(push: float) -> void:
	velocity += wall_n * push
	_last_wall_n = wall_n
	wall_cd = 0.3
	_enter_air(true)
	takeoff_hspeed = maxf(hspeed(), 4.0)
	_emit(&"wallrun_end", {"landed": false})


func _wallclimb(dt: float) -> void:
	velocity.y -= GRAV * 0.55 * dt
	velocity.x = -wall_n.x * 0.6
	velocity.z = -wall_n.z * 0.6
	var p := global_position
	var w := _ray(p + Vector3(0, 1.0, 0), p + Vector3(0, 1.0, 0) - wall_n * 0.9)
	var l := probe_ledge(-wall_n)
	if not l.is_empty():
		var rel: float = l.rel
		if rel >= 0.35 and rel <= GRAB_MAX:
			if rel <= GRAB_MIN:
				_start_mantle({"point": l.point, "n": l.n, "top_y": l.point.y}, -wall_n, true)
			else:
				_start_hang(l.point, l.n)
			return
	if w.is_empty():
		_enter_air(true)
		return
	if velocity.y < 2.5 and jump_buf > 0.0:
		jump_buf = 0.0
		_rebound(wall_n, 0.0)
		return
	if velocity.y < -2.0 or state_t > 1.0:
		velocity += wall_n * 0.8
		_air_climb_used = true
		_enter_air(true)
		return
	move_and_slide()


# =============================================================================
# Context prompt, safe points, respawn
# =============================================================================

func _update_context() -> void:
	ctx = ""
	match state:
		S.GROUND, S.CROUCH:
			var o := probe_front(fwd(), _reach())
			if o.is_empty():
				return
			if o.get("low_bar", false):
				ctx = "slide" if speed > 2.5 else ""
			elif o.get("tall", false):
				ctx = "wallclimb" if o.get("wall_ok", false) else ""
			elif o.height > STEP_MAX and o.get("head_room", false):
				if o.height <= VAULT_MAX and o.get("land") != null and o.thickness <= 2.4 and speed >= 1.5:
					ctx = "vault"
				elif o.height <= MANTLE_MAX:
					ctx = "climb"
		S.SLIDE:
			ctx = ""
		S.AIR:
			var dir := hvel().normalized() if hspeed() > 1.0 else fwd()
			var l := probe_ledge(dir)
			if not l.is_empty() and l.rel >= 0.35 and l.rel <= GRAB_MAX:
				ctx = "grab"
			elif air_time > 0.05 and global_position.y > 0.0:
				ctx = ""
		S.HANG:
			ctx = "climb_up"
		S.WALLRUN:
			ctx = "walljump"
		S.WALLCLIMB:
			ctx = "walljump" if velocity.y < 2.5 else ""


func _track_safe(dt: float) -> void:
	if state == S.GROUND and is_on_floor() and not on_narrow and state_t > 0.5:
		_safe_t += dt
		if _safe_t > 0.5:
			_safe_t = 0.0
			last_safe = global_position
			last_safe_yaw = facing_yaw
	else:
		_safe_t = 0.0


func respawn(p: Vector3, yaw: float) -> void:
	global_position = p
	facing_yaw = yaw
	velocity = Vector3.ZERO
	speed = 0.0
	charge = 0.0
	_set_low(false)
	_set_state(S.GROUND)
	jump_buf = 0.0
	action_buf = 0.0
	slide_buf = 0.0
	roll_req = 0.0
	last_safe = p
	last_safe_yaw = yaw
	visual_offset = Vector3.ZERO
	reset_physics_interpolation()
	_emit(&"respawn")
