class_name RunCtrl
extends Node3D
## Runs a mode: free roam, a timed challenge or the tutorial. Owns checkpoint beacons, the timer,
## respawns after a wipeout, and the tutorial's steps. The UI listens to its signals.

signal hud_timer(t: float)
signal checkpoint_hit(index: int, total: int, split: float, best_split: float)
signal finished(result: Dictionary)
signal countdown(n: int)
signal tutorial_step(index: int, total: int, title: String, hint: String)
signal tutorial_done
signal respawning
signal notice(text: String)

enum Mode { NONE, FREE, CHALLENGE, TUTORIAL }

var mode := Mode.NONE
var runner: Runner
var flow: Flow
var course: Dictionary = {}
var cp_index := 0
var t := 0.0
var running := false
var splits: Array = []
var _beacons: Array = []
var _countdown_t := 0.0
var _respawn_lock := false
var tut_index := 0
var tut_steps: Array = []
var _tut_flags := {}
var _stuck_t := 0.0
var beacon_mat: StandardMaterial3D
var beacon_mat_dim: StandardMaterial3D
var beacon_mat_finish: StandardMaterial3D
var ring_mat: StandardMaterial3D


func setup(r: Runner, f: Flow) -> void:
	runner = r
	flow = f
	runner.moved.connect(_on_moved)
	beacon_mat = _beam_mat(Color(0.2, 0.95, 1.0, 0.32))
	beacon_mat_dim = _beam_mat(Color(0.2, 0.95, 1.0, 0.1))
	beacon_mat_finish = _beam_mat(Color(1.0, 0.75, 0.15, 0.4))
	ring_mat = StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(0.3, 1.0, 1.0)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.3, 1.0, 1.0)


func _beam_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = c
	m.disable_receive_shadows = true
	return m


# --- Starting modes ------------------------------------------------------------

func start_free(spawn: Vector3, yaw: float) -> void:
	_clear()
	mode = Mode.FREE
	flow.active = true
	flow.reset_session()
	runner.respawn(spawn, yaw)
	running = true
	Game.scene_name = "free_roam"


func start_challenge(id: String) -> void:
	_clear()
	course = Courses.get_course(id)
	if course.is_empty():
		return
	mode = Mode.CHALLENGE
	flow.active = true
	flow.reset_session()
	cp_index = 0
	t = 0.0
	splits = []
	runner.respawn(course.start, course.yaw)
	runner.input_enabled = false
	running = false
	_countdown_t = 3.0
	countdown.emit(3)
	_make_beacons()
	Game.scene_name = "challenge:" + id


func start_tutorial(spawn: Vector3) -> void:
	_clear()
	mode = Mode.TUTORIAL
	flow.active = false
	tut_steps = _tutorial_steps()
	tut_index = 0
	_tut_flags.clear()
	runner.respawn(spawn, PI * 0.5)
	running = true
	_show_step()
	Game.scene_name = "tutorial"


func stop() -> void:
	_clear()
	mode = Mode.NONE
	running = false


func _clear() -> void:
	for b in _beacons:
		if is_instance_valid(b):
			b.queue_free()
	_beacons.clear()
	runner.input_enabled = true
	_respawn_lock = false


# --- Beacons ---------------------------------------------------------------------

func _make_beacons() -> void:
	var cps: Array = course.get("cps", [])
	for i in cps.size():
		var root := Node3D.new()
		root.position = cps[i]
		add_child(root)
		var beam := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.9
		cyl.bottom_radius = 1.4
		cyl.height = 26.0
		cyl.radial_segments = 16
		cyl.cap_top = false
		cyl.cap_bottom = false
		beam.mesh = cyl
		beam.position.y = 13.0
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(beam)
		var ring := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 2.3
		tor.outer_radius = 2.5
		tor.rings = 24
		tor.ring_segments = 6
		ring.mesh = tor
		ring.position.y = 0.06
		ring.material_override = ring_mat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ring)
		var lbl := Label3D.new()
		lbl.text = "GO" if mode == Mode.TUTORIAL else ("FINISH" if i == cps.size() - 1 else str(i + 1))
		lbl.font = load("res://assets/fonts/BarlowCondensed-ExtraBold.ttf")
		lbl.font_size = 96
		lbl.pixel_size = 0.01
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.outline_size = 18
		lbl.position.y = 3.2
		root.add_child(lbl)
		root.set_meta("beam", beam)
		root.set_meta("ring", ring)
		root.set_meta("label", lbl)
		_beacons.append(root)
	_refresh_beacons()


func _refresh_beacons() -> void:
	for i in _beacons.size():
		var b: Node3D = _beacons[i]
		var last := i == _beacons.size() - 1
		b.visible = i >= cp_index and i <= cp_index + 1
		var beam: MeshInstance3D = b.get_meta("beam")
		beam.material_override = (beacon_mat_finish if last else beacon_mat) if i == cp_index else beacon_mat_dim
		(b.get_meta("ring") as Node3D).visible = i == cp_index
		(b.get_meta("label") as Label3D).modulate = Color(1, 1, 1, 1.0 if i == cp_index else 0.45)


func next_target() -> Variant:
	if mode == Mode.CHALLENGE and cp_index < course.get("cps", []).size():
		return course.cps[cp_index]
	if mode == Mode.TUTORIAL and tut_index < tut_steps.size():
		return tut_steps[tut_index].get("goal")
	return null


# --- Per-frame -------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	match mode:
		Mode.CHALLENGE:
			_challenge(dt)
		Mode.TUTORIAL:
			_tutorial(dt)


func _process(_dt: float) -> void:
	for b in _beacons:
		if b.visible:
			var ring: Node3D = b.get_meta("ring")
			ring.scale = Vector3.ONE * (1.0 + 0.06 * sin(Time.get_ticks_msec() * 0.006))


func _challenge(dt: float) -> void:
	if _countdown_t > 0.0:
		var before := ceili(_countdown_t)
		_countdown_t -= dt
		var after := ceili(_countdown_t)
		if after != before:
			countdown.emit(after)
		if _countdown_t <= 0.0:
			running = true
			runner.input_enabled = true
		return
	if not running:
		return
	t += dt
	hud_timer.emit(t)
	var cps: Array = course.cps
	if cp_index >= cps.size():
		return
	var cp: Vector3 = cps[cp_index]
	var p := runner.global_position
	if Vector2(p.x - cp.x, p.z - cp.z).length() < 2.6 and absf(p.y - cp.y) < 2.6:
		splits.append(t)
		var best_splits: Array = []
		var bs := 0.0
		checkpoint_hit.emit(cp_index, cps.size(), t, bs)
		cp_index += 1
		if cp_index >= cps.size():
			_finish()
		else:
			_refresh_beacons()


func _finish() -> void:
	running = false
	runner.input_enabled = false
	flow.bank()
	var medal := Courses.medal_for(course, t)
	var assisted: bool = Settings.get_v("access/assist_roll")
	var rec := Save.record_time(course.id, t, medal, assisted)
	finished.emit({"course": course, "time": t, "medal": medal, "best": rec.best, "prev": rec.prev,
		"flow": flow.banked, "splits": splits, "assisted": assisted})
	_refresh_beacons()


func restart() -> void:
	match mode:
		Mode.CHALLENGE:
			start_challenge(course.id)
		Mode.TUTORIAL:
			start_tutorial(tut_steps[0].get("spawn", Vector3(-158, 0, 0)) if tut_steps.size() > 0 else Vector3(-158, 0, 0))
		Mode.FREE:
			start_free(runner.last_safe, runner.last_safe_yaw)


# --- Respawn ---------------------------------------------------------------------

func _on_moved(ev: StringName, _info: Dictionary) -> void:
	if ev == &"wipeout" and not _respawn_lock and mode != Mode.NONE:
		_respawn_lock = true
		respawning.emit()
		get_tree().create_timer(0.55, false).timeout.connect(_do_respawn)
	if mode == Mode.TUTORIAL:
		_tut_event(ev, _info)


func _do_respawn() -> void:
	_respawn_lock = false
	var p := runner.last_safe
	var yaw := runner.last_safe_yaw
	if mode == Mode.CHALLENGE:
		if cp_index == 0:
			p = course.start
			yaw = course.yaw
		else:
			p = course.cps[cp_index - 1]
			var nxt: Vector3 = course.cps[mini(cp_index, course.cps.size() - 1)]
			yaw = atan2(nxt.x - p.x, nxt.z - p.z)
	elif mode == Mode.TUTORIAL and tut_index < tut_steps.size():
		p = tut_steps[tut_index].get("retry", p)
		yaw = PI * 0.5
	runner.respawn(p + Vector3(0, 0.05, 0), yaw)
	notice.emit("Back on your feet")


# --- Tutorial --------------------------------------------------------------------

func _tutorial_steps() -> Array:
	# Each step: title, touch hint, keyboard hint (with {action} placeholders), goal marker, retry point.
	return [
		{"id": "move", "title": "Move", "touch": "Drag on the left side of the screen to run.", "kb": "Move with {move}.",
			"goal": Vector3(-150, 0, 0), "retry": Vector3(-158, 0, 0)},
		{"id": "sprint", "title": "Sprint", "touch": "Push the stick all the way, or tap SPRINT.", "kb": "Hold the stick forward and press {sprint}.",
			"goal": Vector3(-139, 0, 0), "retry": Vector3(-150, 0, 0)},
		{"id": "jump", "title": "Jump the gap", "touch": "Run up the ramp and tap JUMP at the edge.", "kb": "Press {jump} at the edge.",
			"goal": Vector3(-127.4, 1.0, 0), "retry": Vector3(-139, 0, 0)},
		{"id": "vault", "title": "Vault", "touch": "Run at the low wall. You vault on your own - or tap the parkour button.", "kb": "Run at the low wall, or press {action}.",
			"goal": Vector3(-117.5, 0, 0), "retry": Vector3(-123, 0, 0)},
		{"id": "slide", "title": "Slide", "touch": "Run at the bar and tap SLIDE.", "kb": "Run at the bar and press {slide}.",
			"goal": Vector3(-111.5, 0, 0), "retry": Vector3(-117.5, 0, 0)},
		{"id": "climb", "title": "Climb", "touch": "Run at the 2 m wall and tap JUMP to climb it.", "kb": "Run at the wall and press {jump}.",
			"goal": Vector3(-106.5, 2.0, 0), "retry": Vector3(-111.5, 0, 0)},
		{"id": "wallrun", "title": "Wall run", "touch": "Sprint along the wall, jump near it at the edge. Hold the stick forward.", "kb": "Sprint beside the wall and press {jump} at the edge.",
			"goal": Vector3(-95.0, 2.0, -1.5), "retry": Vector3(-106.5, 2.0, -3.2)},
		{"id": "ledge", "title": "Run up and grab", "touch": "Sprint at the tall wall and tap JUMP close to it. Tap JUMP again to climb.", "kb": "Sprint at the wall, press {jump} near it, then {jump} to climb.",
			"goal": Vector3(-83.5, 3.4, 0), "retry": Vector3(-89, 0, 0)},
		{"id": "roll", "title": "Drop and roll", "touch": "Run off the edge. Tap SLIDE just before you land.", "kb": "Run off the edge and press {slide} just before landing.",
			"goal": Vector3(-78.0, 0, 0), "retry": Vector3(-83.5, 3.4, 0)},
	]


func _show_step() -> void:
	if tut_index >= tut_steps.size():
		return
	var s: Dictionary = tut_steps[tut_index]
	var hint: String = s.touch if PInput.device == "touch" else _kb_hint(s.kb)
	tutorial_step.emit(tut_index, tut_steps.size(), s.title, hint)
	_stuck_t = 0.0
	for b in _beacons:
		b.queue_free()
	_beacons.clear()
	course = {"cps": [s.goal]}
	cp_index = 0
	_make_beacons()


func _kb_hint(t: String) -> String:
	var mv := "%s %s %s %s" % [PInput.prompt("move_forward"), PInput.prompt("move_left"), PInput.prompt("move_back"), PInput.prompt("move_right")]
	return t.replace("{move}", mv).replace("{jump}", PInput.prompt("jump")).replace("{action}", PInput.prompt("action")).replace("{slide}", PInput.prompt("slide")).replace("{sprint}", PInput.prompt("sprint"))


func _tut_event(ev: StringName, _info: Dictionary) -> void:
	if tut_index >= tut_steps.size():
		return
	var id: String = tut_steps[tut_index].id
	match id:
		"vault":
			if ev == &"vault":
				_tut_flags["vault"] = true
		"slide":
			if ev == &"slide_start":
				_tut_flags["slide"] = true
		"climb":
			if ev == &"mantle":
				_tut_flags["climb"] = true
		"wallrun":
			if ev == &"wallrun_start":
				_tut_flags["wallrun"] = true
		"ledge":
			if ev == &"climb_up" or ev == &"mantle":
				_tut_flags["ledge"] = true
		"roll":
			if ev == &"roll":
				_tut_flags["roll"] = true


func _tutorial(dt: float) -> void:
	if tut_index >= tut_steps.size():
		return
	var s: Dictionary = tut_steps[tut_index]
	var p := runner.global_position
	var g: Vector3 = s.goal
	var near := Vector2(p.x - g.x, p.z - g.z).length() < 2.6 and absf(p.y - g.y) < 1.2
	var ok := false
	match s.id:
		"move": ok = near
		"sprint": ok = p.x > g.x - 1.5 and runner.hspeed() > 6.0
		"jump": ok = near and runner.state == Runner.S.GROUND
		"vault": ok = _tut_flags.get("vault", false) and p.x > -119.0
		"slide": ok = _tut_flags.get("slide", false) and p.x > -113.0
		"climb": ok = _tut_flags.get("climb", false) and p.y > 1.9
		"wallrun": ok = _tut_flags.get("wallrun", false) and p.x > -97.0 and p.y > 1.9 and runner.state == Runner.S.GROUND
		"ledge": ok = _tut_flags.get("ledge", false) and p.y > 3.3
		"roll": ok = _tut_flags.get("roll", false)
	if ok:
		tut_index += 1
		Sfx.play("step_done")
		if tut_index >= tut_steps.size():
			Save.data["tutorial_done"] = true
			Save.save_game()
			for b in _beacons:
				b.queue_free()
			_beacons.clear()
			tutorial_done.emit()
		else:
			_show_step()
		return
	_stuck_t += dt
	if _stuck_t > 14.0:
		_stuck_t = 0.0
		_show_step()  # the prompt comes back when the player seems stuck
