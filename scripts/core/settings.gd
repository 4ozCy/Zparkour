extends Node
## Player settings, stored apart from progress in user://settings.cfg.
## Every value has a default and a validator, so a missing or edited file never breaks the game.

signal changed(key: String)

const PATH := "user://settings.cfg"

# key: [default, type, min, max] (min/max ignored for bool/string; strings list their allowed values)
const SPEC := {
	"graphics/preset": ["medium", TYPE_STRING, ["low", "medium", "high"]],
	"graphics/render_scale": [0.85, TYPE_FLOAT, 0.5, 1.0],
	"graphics/fps_cap": [60, TYPE_INT, 30, 60],
	"graphics/speed_lines": [true, TYPE_BOOL],
	"camera/sensitivity": [1.0, TYPE_FLOAT, 0.2, 3.0],
	"camera/invert_y": [false, TYPE_BOOL],
	"camera/distance": [4.4, TYPE_FLOAT, 3.0, 6.5],
	"camera/fov": [72.0, TYPE_FLOAT, 60.0, 90.0],
	"camera/auto_align": [true, TYPE_BOOL],
	"audio/master": [0.9, TYPE_FLOAT, 0.0, 1.0],
	"audio/music": [0.55, TYPE_FLOAT, 0.0, 1.0],
	"audio/sfx": [0.9, TYPE_FLOAT, 0.0, 1.0],
	"audio/ambience": [0.6, TYPE_FLOAT, 0.0, 1.0],
	"controls/hud_scale": [1.0, TYPE_FLOAT, 0.75, 1.4],
	"controls/hud_opacity": [0.85, TYPE_FLOAT, 0.3, 1.0],
	"controls/auto_sprint": [true, TYPE_BOOL],
	"controls/sprint_toggle": [true, TYPE_BOOL],
	"controls/auto_vault": [true, TYPE_BOOL],
	"controls/stick_deadzone": [0.15, TYPE_FLOAT, 0.05, 0.4],
	"access/shake": [1.0, TYPE_FLOAT, 0.0, 1.0],
	"access/reduce_motion": [false, TYPE_BOOL],
	"access/assist_roll": [false, TYPE_BOOL],
	"access/show_speed": [false, TYPE_BOOL],
	"access/text_size": [1, TYPE_INT, 0, 2],
	"progress/first_cards": ["", TYPE_STRING, null],
}

var _values := {}
var _bindings := {}  # action -> Array of physical keycodes (int); empty means defaults
var storage_ok := true


func _ready() -> void:
	for k in SPEC:
		_values[k] = SPEC[k][0]
	load_file()
	apply_all()


func get_v(key: String) -> Variant:
	return _values.get(key, SPEC[key][0] if SPEC.has(key) else null)


func set_v(key: String, value: Variant, save_now := true) -> void:
	if not SPEC.has(key):
		push_warning("Unknown setting %s" % key)
		return
	_values[key] = validate(key, value)
	if save_now:
		save_file()
	_apply(key)
	changed.emit(key)


## Returns a value of the right type inside its range, or the default when the input is unusable.
func validate(key: String, value: Variant) -> Variant:
	var spec: Array = SPEC[key]
	var def: Variant = spec[0]
	match spec[1]:
		TYPE_BOOL:
			if typeof(value) == TYPE_BOOL:
				return value
			if typeof(value) in [TYPE_INT, TYPE_FLOAT]:
				return value != 0
			return def
		TYPE_INT:
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
				return def
			return clampi(int(value), spec[2], spec[3])
		TYPE_FLOAT:
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or is_nan(float(value)):
				return def
			return clampf(float(value), spec[2], spec[3])
		TYPE_STRING:
			if typeof(value) != TYPE_STRING:
				return def
			if spec[2] is Array and not (value in spec[2]):
				return def
			return value
	return def


func get_bindings() -> Dictionary:
	return _bindings


func set_binding(action: String, keys: Array) -> void:
	_bindings[action] = keys
	save_file()


func reset_bindings() -> void:
	_bindings.clear()
	save_file()


func load_file() -> void:
	var cf := ConfigFile.new()
	var err := cf.load(PATH)
	if err != OK:
		return  # first launch or unreadable: defaults stay
	for k in SPEC:
		var parts: PackedStringArray = k.split("/")
		if cf.has_section_key(parts[0], parts[1]):
			_values[k] = validate(k, cf.get_value(parts[0], parts[1]))
	if cf.has_section("bindings"):
		for a in cf.get_section_keys("bindings"):
			var v: Variant = cf.get_value("bindings", a)
			if v is Array:
				var clean: Array = []
				for code in v:
					if typeof(code) == TYPE_INT and code > 0:
						clean.append(code)
				_bindings[a] = clean


func save_file() -> void:
	var cf := ConfigFile.new()
	for k in SPEC:
		var parts: PackedStringArray = k.split("/")
		cf.set_value(parts[0], parts[1], _values[k])
	for a in _bindings:
		cf.set_value("bindings", a, _bindings[a])
	storage_ok = cf.save(PATH) == OK


func reset_all() -> void:
	for k in SPEC:
		if k.begins_with("progress/"):
			continue
		_values[k] = SPEC[k][0]
	save_file()
	apply_all()
	for k in SPEC:
		changed.emit(k)


func apply_all() -> void:
	for k in SPEC:
		_apply(k)


func _apply(key: String) -> void:
	match key:
		"graphics/fps_cap":
			Engine.max_fps = int(get_v(key))
		"audio/master", "audio/music", "audio/sfx", "audio/ambience":
			if has_node("/root/Sfx"):
				get_node("/root/Sfx").apply_volumes()


## Text size steps used by every UI label.
func text_scale() -> float:
	return [0.9, 1.0, 1.18][int(get_v("access/text_size"))]


## First-time cards are remembered with the settings so they show once per player.
func card_seen(id: String) -> bool:
	return id in String(get_v("progress/first_cards")).split(",", false)


func mark_card(id: String) -> void:
	if card_seen(id):
		return
	var s := String(get_v("progress/first_cards"))
	set_v("progress/first_cards", (s + "," + id) if s != "" else id)
