extends Node
## Progress save: one versioned plain-data object in user://save.json, written through a temp file,
## with the previous good save kept as user://save.bak. A broken save loads the backup instead.

signal notice(text: String)

const VERSION := 2
const PATH := "user://save.json"
const BAK := "user://save.bak"
const TMP := "user://save.tmp"
const COURSE_IDS := ["rooftop_run", "alley_cat", "skyline_dash"]

var data: Dictionary = {}
var storage_ok := true
var loaded_from := "defaults"  # "file", "backup" or "defaults" (read by tests and the notice)
var disabled := false  # tests run without touching the player's save


func _ready() -> void:
	load_game()


static func defaults() -> Dictionary:
	return {
		"version": VERSION,
		"tutorial_done": false,
		"best_times": {},        # course id -> seconds (float)
		"best_times_assist": {}, # same, for runs with assisted rolls (kept apart)
		"medals": {},            # course id -> 0 none, 1 bronze, 2 silver, 3 gold
		"unlocked": ["rooftop_run"],
		"best_flow": 0,          # best single chain, any mode
		"best_free_flow": 0,     # best banked total in one free-roam session
		"stats": {"vaults": 0, "wallruns": 0, "rolls": 0, "distance": 0.0, "play_time": 0.0},
		"outfit": "ember",
	}


## Step-by-step migrations. Each takes the data of version N and returns version N+1.
static func migrate(d: Dictionary) -> Dictionary:
	var v := int(d.get("version", 1))
	if v < 1:
		v = 1
	while v < VERSION:
		match v:
			1:
				# v1 stored a single "best_score" and course times under "times".
				d["best_flow"] = int(d.get("best_score", 0))
				d.erase("best_score")
				if d.has("times"):
					d["best_times"] = d["times"]
					d.erase("times")
				d["best_free_flow"] = 0
		v += 1
	d["version"] = VERSION
	return d


## Clamps types and ranges and drops content that no longer exists. Players edit saves.
static func sanitize(src: Dictionary) -> Dictionary:
	var d := defaults()
	d["tutorial_done"] = bool(src.get("tutorial_done", false)) if typeof(src.get("tutorial_done")) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT] else false
	var bt: Variant = src.get("best_times", {})
	if bt is Dictionary:
		for id in bt:
			if id in COURSE_IDS and typeof(bt[id]) in [TYPE_INT, TYPE_FLOAT] and float(bt[id]) > 3.0 and float(bt[id]) < 3600.0:
				d["best_times"][id] = float(bt[id])
	var bta: Variant = src.get("best_times_assist", {})
	if bta is Dictionary:
		for id in bta:
			if id in COURSE_IDS and typeof(bta[id]) in [TYPE_INT, TYPE_FLOAT] and float(bta[id]) > 3.0 and float(bta[id]) < 3600.0:
				d["best_times_assist"][id] = float(bta[id])
	var md: Variant = src.get("medals", {})
	if md is Dictionary:
		for id in md:
			if id in COURSE_IDS and typeof(md[id]) in [TYPE_INT, TYPE_FLOAT]:
				d["medals"][id] = clampi(int(md[id]), 0, 3)
	var ul: Variant = src.get("unlocked", [])
	if ul is Array:
		for id in ul:
			if id in COURSE_IDS and not (id in d["unlocked"]):
				d["unlocked"].append(id)
	for k in ["best_flow", "best_free_flow"]:
		if typeof(src.get(k)) in [TYPE_INT, TYPE_FLOAT]:
			d[k] = clampi(int(src[k]), 0, 99999999)
	var st: Variant = src.get("stats", {})
	if st is Dictionary:
		for k in d["stats"]:
			if typeof(st.get(k)) in [TYPE_INT, TYPE_FLOAT] and float(st[k]) >= 0.0:
				d["stats"][k] = st[k]
	if typeof(src.get("outfit")) == TYPE_STRING and src["outfit"] in ["ember", "teal", "violet"]:
		d["outfit"] = src["outfit"]
	return d


static func parse(text: String) -> Variant:
	var j := JSON.new()
	if j.parse(text) != OK:
		return null
	if not (j.data is Dictionary):
		return null
	return sanitize(migrate(j.data))


func load_game() -> void:
	var d: Variant = _read(PATH)
	if d != null:
		data = d
		loaded_from = "file"
		return
	var had_file := FileAccess.file_exists(PATH)
	d = _read(BAK)
	if d != null:
		data = d
		loaded_from = "backup"
		if had_file:
			call_deferred("_notify", "Save file was damaged. Loaded the backup.")
		return
	data = defaults()
	loaded_from = "defaults"
	if had_file:
		call_deferred("_notify", "Save file was damaged and no backup exists. Starting fresh.")


func _notify(t: String) -> void:
	notice.emit(t)


func _read(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	return parse(f.get_as_text())


func save_game() -> void:
	if disabled:
		return
	data["version"] = VERSION
	var text := JSON.stringify(data, "\t")
	var f := FileAccess.open(TMP, FileAccess.WRITE)
	if f == null:
		_fail()
		return
	f.store_string(text)
	f.close()
	var dir := DirAccess.open("user://")
	if dir == null:
		_fail()
		return
	if dir.file_exists("save.json"):
		dir.remove("save.bak")
		dir.rename("save.json", "save.bak")
	if dir.rename("save.tmp", "save.json") != OK:
		_fail()
		return
	storage_ok = true


func _fail() -> void:
	if storage_ok:
		notice.emit("Progress can't be saved on this device right now.")
	storage_ok = false


func erase_progress() -> void:
	data = defaults()
	save_game()


# --- Records -----------------------------------------------------------------

## Records a finished course. Returns {"best": bool, "medal": int, "prev": float}.
func record_time(course_id: String, t: float, medal: int, assisted := false) -> Dictionary:
	var table := "best_times_assist" if assisted else "best_times"
	var prev: float = float(data[table].get(course_id, 0.0))
	var best := prev <= 0.0 or t < prev
	if best:
		data[table][course_id] = t
	data["medals"][course_id] = maxi(int(data["medals"].get(course_id, 0)), medal)
	var idx := COURSE_IDS.find(course_id)
	if idx >= 0 and idx + 1 < COURSE_IDS.size() and medal >= 1:
		var nxt: String = COURSE_IDS[idx + 1]
		if not (nxt in data["unlocked"]):
			data["unlocked"].append(nxt)
	save_game()
	return {"best": best, "medal": medal, "prev": prev}


func record_flow(chain_points: int) -> bool:
	if chain_points > int(data["best_flow"]):
		data["best_flow"] = chain_points
		return true
	return false


func add_stat(key: String, amount: float) -> void:
	data["stats"][key] = data["stats"].get(key, 0) + amount
