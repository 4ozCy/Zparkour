extends Node3D
## Route bot: runs each challenge on the full city with the real runner, input layer and checkpoint logic,
## following hand-placed waypoints with timed presses, the way a skilled player would.
## Proves every course can be finished with the base move set and measures the time (medal targets).
## Run: godot --headless --fixed-fps 60 --path . res://tests/route_bot.tscn [-- --only=<course_id>]

var city: City
var runner: Runner
var flow: Flow
var run: RunCtrl
var fails := 0
var results := {}
var trace := false

# Waypoint: [target, press, press_at_distance, arrive_radius, stick_scale]
const ROUTES := {
	"rooftop_run": [
		[Vector3(-55.6, 9.6, -14.0), "jump", 0.35, 0.6, 1.0],
		[Vector3(-48.6, 10.2, -14.0), "slide", 0.5, 0.8, 1.0],
		[Vector3(-40.5, 10.2, -14.5), "jump", 0.35, 0.6, 1.0],
		[Vector3(-26.4, 9.0, -14.5), "jump", 0.3, 0.6, 1.0],
		[Vector3(-18.0, 11.4, -15.0), "", 0.0, 1.2, 1.0],
		[Vector3(-12.0, 11.4, -18.0), "", 0.0, 1.0, 1.0],
		[Vector3(9.0, 11.4, -18.0), "", 0.0, 1.0, 1.0],
		[Vector3(14.0, 11.4, -23.55), "", 0.0, 1.0, 1.0],
		[Vector3(23.6, 11.4, -23.6), "jump", 0.3, 0.5, 1.0],
		[Vector3(34.0, 11.0, -22.5), "", 0.0, 1.5, 1.0],
		[Vector3(39.5, 11.0, -16.0), "", 0.0, 0.8, 1.0],
		[Vector3(45.7, 11.0, -16.0), "jump", 0.35, 0.6, 1.0],
		[Vector3(57.2, 6.0, -16.0), "slide", 0.4, 0.8, 1.0],
		[Vector3(63.7, 6.0, -16.0), "jump", 0.35, 0.6, 1.0],
		[Vector3(78.0, 7.6, -14.0), "", 0.0, 1.0, 1.0],
	],
	"alley_cat": [
		[Vector3(-52.2, 0.12, -8.5), "slide", 0.45, 0.6, 1.0],
		[Vector3(-46.0, 0.12, -8.5), "", 0.0, 1.0, 1.0],
		[Vector3(-44.0, 0.0, -5.6), "", 0.0, 1.0, 1.0],
		[Vector3(-27.5, 0.0, -5.8), "", 0.0, 1.0, 1.0],
		[Vector3(-29.6, 0.12, -8.6), "", 0.0, 0.8, 1.0],
		[Vector3(-42.7, 6.6, -8.6), "", 0.0, 0.8, 1.0],
		[Vector3(-44.5, 6.6, -6.0), "", 0.0, 0.8, 1.0],
		[Vector3(-44.5, 6.6, 9.3), "jump", 0.7, 0.6, 1.0],
		[Vector3(-44.0, 8.0, 15.0), "", 0.0, 1.2, 1.0],
		[Vector3(-38.4, 8.0, 15.0), "jump", 0.35, 0.6, 1.0],
		[Vector3(-27.0, 6.8, 14.0), "", 0.0, 1.2, 1.0],
		[Vector3(-22.4, 6.8, 13.5), "jump", 0.3, 0.6, 1.0],
		[Vector3(-12.5, 9.6, 13.0), "", 0.0, 1.2, 1.0],
		[Vector3(-12.5, 9.6, 10.6), "action", 0.9, 0.5, 0.8],
		[Vector3(-1.0, 0.0, 2.0), "", 0.0, 1.0, 1.0],
	],
	"skyline_dash": [
		[Vector3(25.6, 12.8, 14.0), "jump", 0.35, 0.6, 1.0],
		[Vector3(37.5, 9.0, 13.0), "", 0.0, 1.5, 1.0],
		[Vector3(31.2, 9.0, 22.4), "", 0.0, 1.0, 1.0],
		[Vector3(33.0, 9.0, 23.55), "", 0.0, 0.8, 1.0],
		[Vector3(43.7, 9.0, 23.55), "jump", 0.3, 0.5, 1.0],
		[Vector3(57.0, 9.6, 22.0), "", 0.0, 1.5, 1.0],
		[Vector3(61.5, 9.6, 25.5), "", 0.0, 1.0, 1.0],
		[Vector3(61.5, 9.6, 31.5), "", 0.0, 1.0, 1.0],
		[Vector3(63.8, 9.6, 36.0), "", 0.0, 0.8, 1.0],
		[Vector3(75.5, 12.8, 36.0), "", 0.0, 0.8, 1.0],
		[Vector3(76.5, 12.8, 30.0), "", 0.0, 1.2, 1.0],
		[Vector3(74.0, 12.8, 26.0), "", 0.0, 0.8, 0.8],
		[Vector3(56.0, 12.8, 26.0), "", 0.0, 0.8, 1.0],
		[Vector3(52.5, 12.8, 26.0), "", 0.0, 0.6, 0.4],
		[Vector3(48.0, 12.8, 26.0), "", 0.0, 1.0, 0.85],
		[Vector3(19.0, 12.8, 22.0), "", 0.0, 1.0, 0.85],
	],
}


func _ready() -> void:
	Save.disabled = true
	Save.data = Save.defaults()
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
		if a == "--trace":
			trace = true
	Settings.set_v("controls/auto_vault", true, false)
	Settings.set_v("controls/auto_sprint", true, false)
	Settings.set_v("access/assist_roll", false, false)
	city = City.new()
	add_child(city)
	await city.build("low")
	runner = Runner.new()
	add_child(runner)
	flow = Flow.new()
	add_child(flow)
	flow.attach(runner)
	run = RunCtrl.new()
	add_child(run)
	run.setup(runner, flow)
	run.finished.connect(func(r): results[r.course.id] = r)
	run.checkpoint_hit.connect(func(i, total, t, _b):
		if trace:
			print("    CP %d/%d at %.2f pos %s" % [i + 1, total, t, runner.global_position]))
	PInput.bot_active = true
	for c in Courses.LIST:
		if only != "" and c.id != only:
			continue
		await _run_course(c)
	print("ROUTES: %d failed" % fails)
	get_tree().quit(1 if fails > 0 else 0)


func _height_above_ground() -> float:
	var q := PhysicsRayQueryParameters3D.create(runner.global_position + Vector3(0, 0.1, 0), runner.global_position + Vector3(0, -30, 0), 1, [runner.get_rid()])
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	return 99.0 if r.is_empty() else runner.global_position.y - (r.position as Vector3).y


func _run_course(c: Dictionary) -> void:
	var route: Array = ROUTES[c.id]
	results.erase(c.id)
	run.start_challenge(c.id)
	runner.counters.clear()
	var wi := 0
	var pressed := false
	var rolled := false
	var wipeouts := 0
	runner.moved.connect(func(ev, _i): if ev == &"wipeout": wipeouts += 1, CONNECT_ONE_SHOT)
	var frames := 0
	var max_frames := 60 * 120
	while frames < max_frames and not results.has(c.id):
		frames += 1
		var p := runner.global_position
		if wi < route.size():
			var w: Array = route[wi]
			var tgt: Vector3 = w[0]
			var d := Vector2(tgt.x - p.x, tgt.z - p.z)
			var dist := d.length()
			var dir := Vector3(d.x, 0, d.y).normalized() if dist > 0.01 else Vector3.ZERO
			runner.cam_forward = Vector3(0, 0, 1)
			# With the camera looking along +Z, stick x maps to -X and stick y to +Z.
			var s: float = w[4]
			PInput.bot_move = Vector2(-dir.x, dir.z) * s
			if w[1] != "" and not pressed and dist < float(w[2]):
				PInput.press(w[1])
				pressed = true
			var arrived: bool = dist < float(w[3]) and (w[1] == "" or pressed)
			if arrived:
				if trace:
					print("    wp %d reached at %.2f s pos %s state %s" % [wi, frames / 60.0, p, runner.state_name()])
				wi += 1
				pressed = false
		else:
			PInput.bot_move = Vector2.ZERO
		# A skilled player rolls every big landing.
		if runner.state == Runner.S.AIR and runner.velocity.y < -10.0 and not rolled and _height_above_ground() < 1.6:
			PInput.press("slide")
			rolled = true
		if runner.state != Runner.S.AIR:
			rolled = false
		if trace and frames % 30 == 0 and wi >= 10 and wi <= 12:
			print("      t=%.2f pos=%s state=%s" % [frames / 60.0, runner.global_position, runner.state_name()])
		await get_tree().physics_frame
	PInput.bot_move = Vector2.ZERO
	if results.has(c.id):
		var r: Dictionary = results[c.id]
		print("  %s finished in %s (medal %d) wipeouts=%d moves=%s" % [c.id, Courses.fmt_time(r.time), r.medal, wipeouts, _moves()])
	else:
		fails += 1
		print("  %s FAILED: stopped at waypoint %d/%d, checkpoint %d/%d, pos %s, state %s, wipeouts=%d moves=%s" % [c.id, wi, route.size(), run.cp_index, c.cps.size(), runner.global_position, runner.state_name(), wipeouts, _moves()])
	run.stop()
	await get_tree().physics_frame


func _moves() -> String:
	var keys := ["vault", "mantle", "grab", "climb_up", "wallrun_start", "walljump", "wallclimb", "slide_start", "roll", "land_hard", "bail", "precision"]
	var out: PackedStringArray = []
	for k in keys:
		if runner.counters.get(k, 0) > 0:
			out.append("%s:%d" % [k, runner.counters[k]])
	return ",".join(out)
