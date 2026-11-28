extends Node
## Automated walk through every screen and mode, saving a screenshot of each.
## Run (windowed, so frames render): xvfb-run godot --path . --resolution 1280x720 -- --tour --shots=DIR
## Also drives the runner with bot inputs to capture traversal moments, and reports script errors as 0/1.

var main: Node
var dir := "user://shots"
var tag := ""
var shots: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			dir = a.substr(8)
		if a.begins_with("--tag="):
			tag = a.substr(6)
	DirAccess.make_dir_recursive_absolute(dir)
	if "--touch" in OS.get_cmdline_user_args():
		PInput.device = "touch"
	_run.call_deferred()


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var p := "%s/%s%s.png" % [dir, tag, name]
	img.save_png(p)
	shots.append(p)
	print("SHOT ", p)


func _run() -> void:
	var menus: Menus = main.menus
	await wait(1.2)
	await shot("01_main_menu")
	menus.show_screen("challenges")
	await wait(0.6)
	await shot("02_challenges")
	for tab in ["graphics", "camera", "controls", "access"]:
		menus._settings_tab = tab
		menus.show_screen("settings")
		await wait(0.5)
		await shot("03_settings_" + tab)
	menus.show_screen("credits")
	await wait(0.5)
	await shot("04_credits")
	menus.show_screen("main")
	await wait(0.4)
	# Free roam: stand, then sprint along the A4 roof toward the skybridge.
	main._start("free")
	await wait(1.4)
	await shot("05_free_idle")
	var runner: Runner = main.runner
	if "--touch" in OS.get_cmdline_user_args():
		PInput.device = "touch"
	PInput.bot_active = true
	main.camrig.yaw = runner.facing_yaw + PI
	PInput.bot_move = Vector2(0, 1)
	await wait(1.1)
	await shot("06_free_run")
	# Turn around toward the gap to A3 and jump it.
	PInput.bot_move = Vector2.ZERO
	await wait(0.6)
	await shot("07_free_stop")
	main._pause()
	await wait(0.5)
	await shot("08_pause")
	menus.show_screen("howto", true)
	await wait(0.4)
	await shot("09_howto")
	main._resume()
	await wait(0.2)
	# Challenge countdown and a few seconds of running.
	PInput.bot_active = false
	main._start("challenge", "rooftop_run")
	await wait(0.9)
	await shot("10_challenge_countdown")
	PInput.bot_active = true
	await wait(2.6)
	PInput.bot_move = Vector2(0, 1)
	await wait(1.6)
	await shot("11_challenge_running")
	PInput.bot_move = Vector2.ZERO
	# Results screen with a made-up time (not saved: uses the screen only).
	main.state = "results"
	main.play_layer.visible = false
	menus.show_results({"course": Courses.LIST[0], "time": 31.42, "medal": 2, "best": true, "prev": 34.0, "flow": 4210, "splits": []})
	await wait(2.4)
	await shot("12_results")
	# Tutorial first step.
	PInput.bot_active = false
	main._start("tutorial")
	await wait(1.2)
	await shot("13_tutorial")
	PInput.bot_active = false
	print("TOUR DONE %d shots" % shots.size())
	get_tree().quit(0)
