extends Node3D
## Deterministic checks for the rules that are not movement: settings validation, save versioning,
## migration and recovery, flow scoring, medals, input maths, and the world data (every checkpoint,
## start and spawn stands on a real floor). Run: godot --headless --path . res://tests/verify.tscn

var passes := 0
var fails := 0


func ok(name: String, cond: bool, detail := "") -> void:
	if cond:
		passes += 1
	else:
		fails += 1
		print("  FAIL %s %s" % [name, detail])


func _ready() -> void:
	_settings()
	_save()
	await _save_files()
	_flow()
	_courses()
	_input_checks()
	await _world()
	print("VERIFY: %d passed, %d failed" % [passes, fails])
	get_tree().quit(1 if fails > 0 else 0)


func _settings() -> void:
	ok("settings bool from string -> default", Settings.validate("camera/invert_y", "yes") == false)
	ok("settings bool from int", Settings.validate("camera/invert_y", 1) == true)
	ok("settings float clamps high", Settings.validate("camera/sensitivity", 99.0) == 3.0)
	ok("settings float clamps low", Settings.validate("camera/sensitivity", -5) == 0.2)
	ok("settings float NaN -> default", Settings.validate("camera/sensitivity", NAN) == 1.0)
	ok("settings int clamps", Settings.validate("graphics/fps_cap", 240) == 60)
	ok("settings enum rejects unknown", Settings.validate("graphics/preset", "ultra") == "medium")
	ok("settings enum keeps known", Settings.validate("graphics/preset", "low") == "low")
	ok("settings wrong type -> default", Settings.validate("audio/music", [1, 2]) == 0.55)
	ok("text scale steps", Settings.text_scale() > 0.8 and Settings.text_scale() < 1.3)


func _save() -> void:
	var d := Save.defaults()
	ok("defaults version", d.version == Save.VERSION)
	ok("defaults tutorial not done", d.tutorial_done == false)
	ok("defaults first course unlocked", "rooftop_run" in d.unlocked)
	# Migration from version 1 (best_score and times renamed).
	var v1 := {"version": 1, "best_score": 1234, "times": {"rooftop_run": 30.5}, "tutorial_done": true}
	var m := Save.sanitize(Save.migrate(v1.duplicate(true)))
	ok("migrate v1 best_score -> best_flow", m.best_flow == 1234, str(m))
	ok("migrate v1 times -> best_times", is_equal_approx(m.best_times.get("rooftop_run", 0.0), 30.5))
	ok("migrate keeps tutorial", m.tutorial_done == true)
	ok("migrated version is current", m.version == Save.VERSION)
	# Sanitising edited or broken data.
	var bad := {"version": 2, "best_times": {"rooftop_run": -4, "alley_cat": 1e9, "gone_course": 20.0, "skyline_dash": "x"},
		"medals": {"rooftop_run": 9, "bogus": 2}, "unlocked": ["rooftop_run", "nope", 5], "best_flow": -50,
		"stats": {"vaults": -1, "rolls": 3}, "outfit": "gold"}
	var s := Save.sanitize(bad)
	ok("sanitize drops negative time", not s.best_times.has("rooftop_run"))
	ok("sanitize drops absurd time", not s.best_times.has("alley_cat"))
	ok("sanitize drops removed course", not s.best_times.has("gone_course"))
	ok("sanitize drops non-number", not s.best_times.has("skyline_dash"))
	ok("sanitize clamps medal", s.medals.get("rooftop_run") == 3)
	ok("sanitize drops unknown medal", not s.medals.has("bogus"))
	ok("sanitize unlocked list", s.unlocked == ["rooftop_run"])
	ok("sanitize negative flow", s.best_flow == 0)
	ok("sanitize negative stat", s.stats.vaults == 0 and s.stats.rolls == 3)
	ok("sanitize unknown outfit", s.outfit == "ember")
	ok("parse rejects garbage", Save.parse("{not json") == null)
	ok("parse rejects array", Save.parse("[1,2,3]") == null)
	ok("parse accepts empty object", Save.parse("{}") != null)
	# A sample save from every released version loads (v1 and v2 shapes).
	var samples := ['{"version":1,"best_score":10,"times":{"alley_cat":44.0}}',
		'{"version":2,"tutorial_done":true,"best_times":{"rooftop_run":28.1},"medals":{"rooftop_run":2},"unlocked":["rooftop_run","alley_cat"],"best_flow":900}']
	for i in samples.size():
		var p: Variant = Save.parse(samples[i])
		ok("sample save v%d loads" % (i + 1), p != null and p.version == Save.VERSION)


func _save_files() -> void:
	# Write through the real file path, then damage the main file and check the backup is used.
	# The player's own files are moved aside first and put back afterwards.
	var dir := DirAccess.open("user://")
	var had := {}
	for f in ["save.json", "save.bak"]:
		if dir.file_exists(f):
			dir.rename(f, f + ".verify_keep")
			had[f] = true
	var keep_data: Dictionary = Save.data.duplicate(true)
	Save.disabled = false
	Save.data = Save.defaults()
	Save.data.best_flow = 777
	Save.save_game()
	Save.data.best_flow = 888
	Save.save_game()  # first save becomes the backup
	ok("save file written", FileAccess.file_exists("user://save.json"))
	ok("backup kept", FileAccess.file_exists("user://save.bak"))
	var f := FileAccess.open("user://save.json", FileAccess.WRITE)
	f.store_string("{\"version\": 2, \"best_flow\": ")  # truncated write
	f.close()
	Save.load_game()
	ok("damaged save loads backup", Save.loaded_from == "backup" and Save.data.best_flow == 777, "%s %s" % [Save.loaded_from, Save.data.best_flow])
	dir.remove("save.json")
	dir.remove("save.bak")
	Save.load_game()
	ok("no files -> defaults", Save.loaded_from == "defaults" and Save.data.best_flow == 0)
	# Records: exactly-once unlock, best only improves.
	Save.data = Save.defaults()
	var r1 := Save.record_time("rooftop_run", 40.0, 1)
	var r2 := Save.record_time("rooftop_run", 45.0, 0)
	ok("first time is best", r1.best == true)
	ok("slower time not best", r2.best == false and is_equal_approx(Save.data.best_times.rooftop_run, 40.0))
	ok("medal never lowered", Save.data.medals.rooftop_run == 1)
	ok("bronze unlocks next course once", Save.data.unlocked.count("alley_cat") == 1)
	Save.record_time("rooftop_run", 39.0, 1)
	ok("no duplicate unlock", Save.data.unlocked.count("alley_cat") == 1)
	var ra := Save.record_time("rooftop_run", 20.0, 3, true)
	ok("assisted time kept apart", ra.best and is_equal_approx(Save.data.best_times.rooftop_run, 39.0) and is_equal_approx(Save.data.best_times_assist.rooftop_run, 20.0))
	for fn in ["save.json", "save.bak"]:
		if dir.file_exists(fn):
			dir.remove(fn)
	for fn in had:
		dir.rename(fn + ".verify_keep", fn)
	Save.data = keep_data
	Save.disabled = true
	await get_tree().process_frame


func _flow() -> void:
	var fl := Flow.new()
	add_child(fl)
	fl.reset_session()
	fl._add("vault_kong")
	ok("first kong 150", is_equal_approx(fl.chain, 150.0))
	fl._add("vault_kong")
	ok("repeat worth less", fl.chain < 300.0 and fl.chain > 230.0, str(fl.chain))
	fl._add("roll")
	ok("multiplier after 3 moves", is_equal_approx(fl.mult(), 1.5))
	for i in 30:
		fl._add("precision")
	ok("multiplier capped at 5", fl.mult() <= 5.0)
	var before := fl.banked
	fl._lose()
	ok("losing a chain keeps banked points", fl.banked == before and fl.chain == 0.0)
	fl._add("wallrun")
	fl.bank()
	ok("bank adds chain", fl.banked > before)
	fl.queue_free()


func _courses() -> void:
	var c: Dictionary = Courses.LIST[0]
	ok("gold under gold time", Courses.medal_for(c, c.medals[0] - 0.01) == 3)
	ok("silver", Courses.medal_for(c, c.medals[1]) == 2)
	ok("bronze", Courses.medal_for(c, c.medals[2]) == 1)
	ok("none", Courses.medal_for(c, c.medals[2] + 1.0) == 0)
	ok("fmt time", Courses.fmt_time(83.456) == "1:23.46", Courses.fmt_time(83.456))
	ok("fmt empty", Courses.fmt_time(0.0) == "--:--.--")
	var ids := {}
	for cc in Courses.LIST:
		ok("course id unique " + cc.id, not ids.has(cc.id))
		ids[cc.id] = true
		ok("medals ordered " + cc.id, cc.medals[0] < cc.medals[1] and cc.medals[1] < cc.medals[2])
		ok("course in save ids " + cc.id, cc.id in Save.COURSE_IDS)


func _input_checks() -> void:
	ok("deadzone inside", PInput.deadzone(Vector2(0.1, 0.0), 0.15) == Vector2.ZERO)
	var v := PInput.deadzone(Vector2(1.0, 0.0), 0.15)
	ok("deadzone full", is_equal_approx(v.x, 1.0))
	var h := PInput.deadzone(Vector2(0.575, 0.0), 0.15)
	ok("deadzone rescales from zero", absf(h.x - 0.5) < 0.01, str(h))
	# Rebinding swaps a conflicting key.
	Settings.reset_bindings()
	PInput.bind_key("jump", KEY_E)
	ok("rebind sets key", PInput.keys_for("jump")[0] == KEY_E)
	ok("conflict swapped away", not (KEY_E in PInput.keys_for("action")))
	ok("swapped action got old key", KEY_SPACE in PInput.keys_for("action"))
	Settings.reset_bindings()
	PInput.rebuild_input_map()
	ok("reset restores defaults", PInput.keys_for("jump")[0] == KEY_SPACE)
	# Presses fire once.
	PInput.release_all()
	PInput.press("jump")
	ok("press consumed once", PInput.consume("jump") and not PInput.consume("jump"))


func _world() -> void:
	var city := City.new()
	add_child(city)
	await city.build("low")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var check := func(name: String, p: Vector3):
		var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.6, 0), p + Vector3(0, -0.6, 0))
		var r := space.intersect_ray(q)
		ok("floor under " + name, not r.is_empty() and absf((r.position as Vector3).y - p.y) < 0.25, "%s hit=%s" % [p, r.get("position", "none")])
	for c in Courses.LIST:
		check.call(c.id + " start", c.start)
		for i in c.cps.size():
			check.call("%s cp%d" % [c.id, i + 1], c.cps[i])
	var main_script: GDScript = load("res://scripts/game/main.gd")
	check.call("free spawn", main_script.FREE_SPAWN - Vector3(0, 0.05, 0))
	check.call("tutorial spawn", main_script.TUT_SPAWN - Vector3(0, 0.05, 0))
	ok("city has landmarks", city.landmarks.size() >= 4)
	ok("draw batches merged", city.get_child_count() < 400, "children=%d" % city.get_child_count())
	city.queue_free()
