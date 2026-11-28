extends Node3D
## Traversal checks: each scenario builds a small set of boxes, drives the runner through the real input
## layer (PInput bot inputs) on the fixed physics step, and asserts what happened.
## Run: godot --headless --fixed-fps 60 --path . res://tests/traversal_test.tscn
## Exit code 0 when every check passes. Prints one line per check.

var runner: Runner
var stage: Node3D
var fails := 0
var passes := 0
var log_lines: PackedStringArray = []
var cam_fwd := Vector3(0, 0, 1)
var only := ""


func _ready() -> void:
	Save.disabled = true
	Save.data = Save.defaults()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	PInput.bot_active = true
	Settings.set_v("controls/auto_vault", true, false)
	Settings.set_v("controls/auto_sprint", true, false)
	Settings.set_v("access/assist_roll", false, false)
	await get_tree().process_frame
	var tests := ["flat_sprint", "jump_height", "long_jump", "vault_low", "kong", "mantle", "wallclimb_hang",
		"shimmy", "wallrun", "slide_under", "roll_drop", "hard_land", "step_up", "balance_beam", "wall_jump_shaft",
		"no_auto_vault_off_roof", "coyote", "jump_buffer", "vault_chain_flow"]
	for t in tests:
		if only != "" and t != only:
			continue
		await call(t)
	print("TRAVERSAL: %d passed, %d failed" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)


func check(name: String, ok: bool, detail := "") -> void:
	if ok:
		passes += 1
		print("  PASS %s %s" % [name, detail])
	else:
		fails += 1
		print("  FAIL %s %s" % [name, detail])


# --- Stage helpers -------------------------------------------------------------

func setup(spawn: Vector3, yaw := 0.0) -> Geo:
	if stage:
		stage.queue_free()
		await get_tree().physics_frame
	if runner:
		runner.queue_free()
		await get_tree().physics_frame
	stage = Node3D.new()
	add_child(stage)
	var g := Geo.new(stage)
	g.box(Vector3(0, -0.5, 0), Vector3(200, 1, 200), "x", "x")  # floor at y = 0
	runner = Runner.new()
	add_child(runner)
	runner.global_position = spawn
	runner.facing_yaw = yaw
	runner.cam_forward = Vector3(sin(yaw), 0, cos(yaw))
	PInput.release_all()
	PInput.set_sprint_latch(false)
	return g


func finish(g: Geo) -> void:
	g.commit(0.0)


## Steps n physics frames with the given stick (x right, y forward relative to cam_forward).
func run(frames: int, stick := Vector2(0, 1), presses := {}, watch := Callable()) -> void:
	PInput.bot_move = stick
	for i in frames:
		for k in presses:
			if presses[k] == i:
				PInput.press(k)
		await get_tree().physics_frame
		if watch.is_valid():
			watch.call(i)
	PInput.bot_move = Vector2.ZERO


func run_until(max_frames: int, cond: Callable, stick := Vector2(0, 1), presses := {}) -> int:
	PInput.bot_move = stick
	for i in max_frames:
		for k in presses:
			if presses[k] == i:
				PInput.press(k)
		await get_tree().physics_frame
		if cond.call():
			PInput.bot_move = Vector2.ZERO
			return i
	PInput.bot_move = Vector2.ZERO
	return -1


func c(k: String) -> int:
	return int(runner.counters.get(k, 0))


# --- Scenarios -------------------------------------------------------------------

func flat_sprint() -> void:
	var g := await setup(Vector3(0, 0.05, 0))
	finish(g)
	await run(5, Vector2.ZERO)
	await run(200, Vector2(0, 1))
	check("flat_sprint top speed", runner.speed > 7.8 and runner.speed < 8.3, "speed=%.2f charge=%.2f" % [runner.speed, runner.charge])
	check("flat_sprint grounded", runner.state == Runner.S.GROUND)
	await run(40, Vector2.ZERO)
	check("flat_sprint stops", runner.speed < 0.3, "speed=%.2f" % runner.speed)


func jump_height() -> void:
	var g := await setup(Vector3(0, 0.05, 0))
	finish(g)
	await run(10, Vector2.ZERO)
	var y0 := runner.global_position.y
	var top := [y0]
	await run(70, Vector2.ZERO, {"jump": 0}, func(_i): top[0] = maxf(top[0], runner.global_position.y))
	var h: float = top[0] - y0
	check("jump_height apex", h > 1.1 and h < 1.3, "h=%.3f" % h)
	check("jump_height lands", runner.state == Runner.S.GROUND)


func long_jump() -> void:
	# Two platforms 1 m high: run off the first with a jump and measure where the feet land.
	var g := await setup(Vector3(0, 1.05, 0))
	g.box(Vector3(0, 0.5, 15), Vector3(4, 1, 34), "x", "x")
	finish(g)
	var jumped := [false]
	var x0 := [0.0]
	await run_until(500, func():
		if not jumped[0] and runner.global_position.z > 31.4:
			jumped[0] = true
			x0[0] = runner.global_position.z
			PInput.press("jump")
		return jumped[0] and runner.state != Runner.S.AIR and runner.air_time > 0.2)
	var dist := runner.global_position.z - float(x0[0])
	check("long_jump distance", dist > 4.3 and dist < 6.5, "d=%.2f landed_y=%.2f" % [dist, runner.global_position.y])


func vault_low() -> void:
	var g := await setup(Vector3(0, 0.05, 0))
	g.box(Vector3(0, 0.5, 10), Vector3(4, 1.0, 0.3), "x", "x")
	finish(g)
	var kind := [""]
	runner.moved.connect(func(ev, info): if ev == &"vault": kind[0] = info.kind)
	await run(150, Vector2(0, 1))
	check("vault_low vaulted", c("vault") == 1, "count=%d kind=%s" % [c("vault"), kind[0]])
	check("vault_low beyond", runner.global_position.z > 11.0, "z=%.2f" % runner.global_position.z)
	check("vault_low keeps speed", runner.speed > 5.5, "speed=%.2f" % runner.speed)


func kong() -> void:
	var g := await setup(Vector3(0, 0.05, 0))
	g.box(Vector3(0, 0.55, 14), Vector3(3, 1.1, 1.5), "x", "x")
	finish(g)
	var kind := [""]
	runner.moved.connect(func(ev, info): if ev == &"vault": kind[0] = info.kind)
	await run(150, Vector2(0, 1))
	check("kong kind", kind[0] == "kong", "kind=%s" % kind[0])
	check("kong cleared", runner.global_position.z > 15.0 and runner.global_position.y < 0.2, "z=%.2f y=%.2f" % [runner.global_position.z, runner.global_position.y])


func mantle() -> void:
	var g := await setup(Vector3(0, 0.05, 0))
	g.box(Vector3(0, 1.0, 8), Vector3(4, 2.0, 4), "x", "x")
	finish(g)
	var pressed := [false]
	await run_until(200, func():
		if not pressed[0] and runner.global_position.z > 4.9:
			pressed[0] = true
			PInput.press("jump")
		return runner.state == Runner.S.GROUND and runner.global_position.y > 1.9, Vector2(0, 0.7))
	check("mantle onto 2 m", c("mantle") == 1 and runner.global_position.y > 1.9, "y=%.2f mantles=%d" % [runner.global_position.y, c("mantle")])


func wallclimb_hang() -> void:
	var g := await setup(Vector3(0, 0.05, 0))
	g.box(Vector3(0, 1.7, 10), Vector3(6, 3.4, 4), "x", "x")
	finish(g)
	var pressed := [false]
	var i := await run_until(260, func():
		if not pressed[0] and runner.global_position.z > 7.1:
			pressed[0] = true
			PInput.press("jump")
		return runner.state == Runner.S.HANG)
	check("wallclimb reaches hang", runner.state == Runner.S.HANG and c("wallclimb") == 1, "state=%s frame=%d" % [runner.state_name(), i])
	await run(20, Vector2.ZERO)
	await run(5, Vector2.ZERO, {"jump": 0})
	await run_until(80, func(): return runner.state == Runner.S.GROUND, Vector2.ZERO)
	check("climb up onto 3.4 m", runner.global_position.y > 3.3 and c("climb_up") == 1, "y=%.2f" % runner.global_position.y)


func shimmy() -> void:
	var g := await setup(Vector3(0, 0.05, 0))
	g.box(Vector3(0, 1.7, 10), Vector3(10, 3.4, 4), "x", "x")
	finish(g)
	var pressed := [false]
	await run_until(260, func():
		if not pressed[0] and runner.global_position.z > 7.1:
			pressed[0] = true
			PInput.press("jump")
		return runner.state == Runner.S.HANG)
	await run(15, Vector2.ZERO)
	var x0 := runner.ledge_p.x
	await run(60, Vector2(1, 0))  # stick right
	var moved := absf(runner.ledge_p.x - x0)
	check("shimmy moves along the ledge", runner.state == Runner.S.HANG and moved > 0.8, "moved=%.2f" % moved)
	await run(5, Vector2.ZERO, {"slide": 0})
	await run_until(60, func(): return runner.state == Runner.S.GROUND, Vector2.ZERO)
	check("drop from hang", runner.state == Runner.S.GROUND and runner.global_position.y < 0.2)


func wallrun() -> void:
	# Raised start and end platforms 8 m apart with a wall along the left side of the gap.
	var g := await setup(Vector3(0, 2.05, 0))
	g.box(Vector3(0, 1.0, 5), Vector3(4, 2.0, 22), "x", "x")      # start: z -6..16
	g.box(Vector3(0, 1.0, 30), Vector3(4, 2.0, 12), "x", "x")     # end: z 24..36
	g.box(Vector3(2.6, 3.0, 20), Vector3(0.6, 6.0, 14), "x", "x")  # wall at x 2.3..2.9, z 13..27
	finish(g)
	runner.global_position = Vector3(1.35, 2.05, -5)
	var jumped := [false]
	var ran := [false]
	await run_until(320, func():
		if not jumped[0] and runner.global_position.z > 15.4:
			jumped[0] = true
			PInput.press("jump")
		if runner.state == Runner.S.WALLRUN:
			ran[0] = true
		return jumped[0] and runner.state == Runner.S.GROUND and runner.air_time > 0.1)
	check("wallrun started", ran[0], "count=%d" % c("wallrun_start"))
	check("wallrun crosses 8 m gap", runner.global_position.z > 24.0 and runner.global_position.y > 1.9, "z=%.2f y=%.2f" % [runner.global_position.z, runner.global_position.y])


func slide_under() -> void:
	var g := await setup(Vector3(0, 0.05, 0))
	g.box(Vector3(0, 1.15, 10), Vector3(4, 0.3, 0.4), "x", "x")  # bar from 1.0 to 1.3
	finish(g)
	var pressed := [false]
	await run_until(200, func():
		if not pressed[0] and runner.global_position.z > 8.0:
			pressed[0] = true
			PInput.press("slide")
		return runner.global_position.z > 12.0)
	check("slide under bar", c("slide_start") == 1 and runner.global_position.z > 12.0, "z=%.2f" % runner.global_position.z)


func roll_drop() -> void:
	var g := await setup(Vector3(0, 4.05, 0))
	g.box(Vector3(0, 2.0, 0), Vector3(4, 4.0, 6), "x", "x")  # platform z -3..3, 4 m high
	finish(g)
	var pressed := [false]
	await run_until(200, func():
		if not pressed[0] and runner.state == Runner.S.AIR and runner.global_position.y < 1.6:
			pressed[0] = true
			PInput.press("slide")
		return runner.state == Runner.S.ROLL or runner.state == Runner.S.LAND_HARD or runner.state == Runner.S.BAIL, Vector2(0, 0.8))
	check("roll on 4 m drop", runner.state == Runner.S.ROLL, "state=%s impact=%.1f" % [runner.state_name(), runner.last_impact])
	await run(60, Vector2(0, 1))
	check("roll keeps running", runner.state == Runner.S.GROUND and runner.speed > 3.5, "speed=%.2f" % runner.speed)


func hard_land() -> void:
	var g := await setup(Vector3(0, 4.05, 0))
	g.box(Vector3(0, 2.0, 0), Vector3(4, 4.0, 6), "x", "x")
	finish(g)
	await run_until(200, func(): return runner.state in [Runner.S.LAND_HARD, Runner.S.ROLL, Runner.S.BAIL], Vector2(0, 0.8))
	check("no roll: hard landing", runner.state == Runner.S.LAND_HARD, "state=%s" % runner.state_name())


func step_up() -> void:
	var g := await setup(Vector3(0, 0.05, 0))
	g.box(Vector3(0, 0.06, 6), Vector3(4, 0.12, 4), "x", "x")   # curb
	g.box(Vector3(0, 0.15, 12), Vector3(4, 0.3, 4), "x", "x")   # step
	finish(g)
	await run(300, Vector2(0, 0.6))
	check("step over curb and step", runner.global_position.z > 12.5, "z=%.2f steps=%d" % [runner.global_position.z, c("step_up")])


func balance_beam() -> void:
	var g := await setup(Vector3(0, 2.05, 0))
	g.box(Vector3(0, 1.0, 0), Vector3(3, 2.0, 3), "x", "x")
	g.box(Vector3(0, 1.85, 6.5), Vector3(0.36, 0.3, 10), "x", "x", Color.WHITE, {"surf": Geo.Surf.METAL | Geo.NARROW})
	g.box(Vector3(0, 1.0, 13.5), Vector3(3, 2.0, 4), "x", "x")
	finish(g)
	var narrow_seen := [false]
	var min_y := [9.0]
	await run(300, Vector2(0, 0.8), {}, func(_i):
		if runner.on_narrow:
			narrow_seen[0] = true
		min_y[0] = minf(min_y[0], runner.global_position.y))
	check("balance beam crossed", runner.global_position.z > 12.0 and min_y[0] > 1.9, "z=%.2f min_y=%.2f narrow=%s" % [runner.global_position.z, min_y[0], narrow_seen[0]])


func wall_jump_shaft() -> void:
	var g := await setup(Vector3(0, 0.05, 0))
	g.box(Vector3(0, 4, 2.0), Vector3(4, 8, 0.6), "x", "x")    # wall A at z 1.7..2.3
	g.box(Vector3(0, 4, -1.0), Vector3(4, 8, 0.6), "x", "x")   # wall B at z -1.3..-0.7 (2.4 m apart)
	finish(g)
	runner.global_position = Vector3(0, 0.05, 0.6)
	var top := [0.0]
	PInput.bot_move = Vector2(0, 1)
	await get_tree().physics_frame
	PInput.press("jump")
	for i in 260:
		await get_tree().physics_frame
		top[0] = maxf(top[0], runner.global_position.y)
		if runner.state == Runner.S.AIR and runner.velocity.y < 3.0:
			# Facing a wall: kick off it toward the other one.
			PInput.bot_move = Vector2.ZERO
			PInput.press("jump")
	check("wall jumps climb a shaft", c("walljump") >= 3 and top[0] > 3.0, "walljumps=%d top=%.2f" % [c("walljump"), top[0]])


func no_auto_vault_off_roof() -> void:
	# A parapet on a 10 m roof edge: running into it must not throw the runner off the roof.
	var g := await setup(Vector3(0, 10.05, 0))
	g.box(Vector3(0, 5, 0), Vector3(6, 10, 16), "x", "x")  # roof z -8..8
	g.box(Vector3(0, 10.45, 7.85), Vector3(6, 0.9, 0.3), "x", "x")
	finish(g)
	await run(150, Vector2(0, 1))
	check("no auto vault off a roof", runner.global_position.y > 9.9 and c("vault") == 0, "y=%.2f vaults=%d" % [runner.global_position.y, c("vault")])


func coyote() -> void:
	var g := await setup(Vector3(0, 2.05, 0))
	g.box(Vector3(0, 1.0, 0), Vector3(4, 2.0, 10), "x", "x")  # edge at z 5
	finish(g)
	var pressed := [false]
	var left_t := [-1]
	await run(150, Vector2(0, 0.9), {}, func(i):
		if left_t[0] < 0 and runner.global_position.z > 5.3 and not runner.is_on_floor():
			left_t[0] = i
		if left_t[0] >= 0 and not pressed[0] and i == left_t[0] + 3:
			pressed[0] = true
			PInput.press("jump"))
	check("coyote jump after leaving edge", c("jump") == 1, "jumps=%d" % c("jump"))


func jump_buffer() -> void:
	var g := await setup(Vector3(0, 0.05, 0))
	finish(g)
	await run(10, Vector2.ZERO)
	await run(10, Vector2.ZERO, {"jump": 0})
	var pressed := [false]
	await run(80, Vector2.ZERO, {}, func(_i):
		if not pressed[0] and runner.velocity.y < 0.0 and runner.global_position.y < 0.15:
			pressed[0] = true
			PInput.press("jump"))
	check("jump buffered before landing", c("jump") == 2, "jumps=%d" % c("jump"))


func vault_chain_flow() -> void:
	# Three low walls in a row: the runner vaults each without stopping.
	var g := await setup(Vector3(0, 0.05, 0))
	for z in [10.0, 16.0, 22.0]:
		g.box(Vector3(0, 0.45, z), Vector3(4, 0.9, 0.3), "x", "x")
	finish(g)
	var min_speed := [99.0]
	var started := [false]
	await run(220, Vector2(0, 1), {}, func(_i):
		if runner.global_position.z > 9.0:
			started[0] = true
		if started[0] and runner.global_position.z < 23.5:
			min_speed[0] = minf(min_speed[0], runner.hspeed()))
	check("vault chain", c("vault") == 3 and min_speed[0] > 4.5, "vaults=%d min_speed=%.2f" % [c("vault"), min_speed[0]])
