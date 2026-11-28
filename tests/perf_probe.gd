extends Node
## Draw calls, triangles and object counts in the busiest views, per graphics preset.
## Run windowed (xvfb) so frames render: godot --path . --resolution 1280x720 res://tests/perf_probe.tscn
var main: Node
func _ready() -> void:
	Save.disabled = true
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_run.call_deferred()
func _info() -> String:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var pr := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var ob := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	var vm := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	return "draws=%d tris=%dk objects=%d vram=%.0fMB" % [dc, pr / 1000, ob, vm / 1048576.0]
func _run() -> void:
	while main.state != "menu":
		await get_tree().process_frame
	for preset in ["low", "medium", "high"]:
		Settings.set_v("graphics/preset", preset, false)
		main.camrig.mode = "menu"
		await get_tree().create_timer(0.5).timeout
		print("PERF %s menu flyover (whole district): %s" % [preset, await _info()])
		main._start("free")
		await get_tree().create_timer(1.5).timeout
		main.camrig.yaw = main.runner.facing_yaw + PI
		await get_tree().create_timer(0.5).timeout
		print("PERF %s free roam A4 roof: %s" % [preset, await _info()])
		main.runner.respawn(Vector3(-46.0, 0.12, -8.5), PI * 0.5)
		main.camrig.snap_behind()
		await get_tree().create_timer(0.8).timeout
		print("PERF %s street level: %s" % [preset, await _info()])
		main._to_menu()
	get_tree().quit()
