extends Node
## Small shared state: QA flag, random generators, the recent-action log for bug reports.

const VERSION := "0.1.0"

var qa := false
var rng := RandomNumberGenerator.new()       # gameplay choices (seeded, reproducible)
var fx_rng := RandomNumberGenerator.new()    # cosmetic only: particles, idle fidgets, pitch jitter
var seed_value := 1
var recent: PackedStringArray = []
var scene_name := "boot"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	qa = OS.is_debug_build() and ("--qa" in args)
	set_seed(20261128)
	fx_rng.randomize()


func set_seed(s: int) -> void:
	seed_value = s
	rng.seed = s


func log_action(t: String) -> void:
	recent.append("%.1f %s" % [Time.get_ticks_msec() / 1000.0, t])
	if recent.size() > 40:
		recent.remove_at(0)


func report() -> String:
	return "Zparkour %s | %s | %s | seed %d\n%s" % [VERSION, OS.get_name(), scene_name, seed_value, "\n".join(recent)]


func is_mobile() -> bool:
	return OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() and OS.has_feature("web_android")
