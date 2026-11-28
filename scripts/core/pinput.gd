extends Node
## One input layer for keyboard, mouse, gamepad and the touch controls.
## Gameplay only asks this node about named actions; it never reads raw keys.

signal device_changed(kind: String)

const BUTTONS := ["jump", "action", "slide", "sprint", "pause"]

# Default physical keys per action. Rebinds are stored by action name in Settings.
const DEFAULT_KEYS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"jump": [KEY_SPACE],
	"action": [KEY_E, KEY_F],
	"slide": [KEY_C, KEY_CTRL],
	"sprint": [KEY_SHIFT],
	"pause": [KEY_ESCAPE, KEY_P],
	"look_left": [KEY_J],
	"look_right": [KEY_L],
	"look_up": [KEY_I],
	"look_down": [KEY_K],
}
const PAD_BUTTONS := {
	"jump": [JOY_BUTTON_A], "action": [JOY_BUTTON_X, JOY_BUTTON_RIGHT_SHOULDER], "slide": [JOY_BUTTON_B],
	"sprint": [JOY_BUTTON_LEFT_STICK, JOY_BUTTON_LEFT_SHOULDER], "pause": [JOY_BUTTON_START],
}
const LABELS := {
	"move_forward": "Forward", "move_back": "Back", "move_left": "Left", "move_right": "Right",
	"jump": "Jump", "action": "Parkour", "slide": "Slide / Roll", "sprint": "Sprint", "pause": "Pause",
	"look_left": "Look left", "look_right": "Look right", "look_up": "Look up", "look_down": "Look down",
}

var device := "kb"  # "kb", "pad" or "touch"
var touch_move := Vector2.ZERO  # written by the touch joystick, already deadzoned
var look_delta := Vector2.ZERO  # pixels of look this frame (touch drag or mouse), read by the camera
var enabled := true

var _held := {}
var _presses := {}
var _touch_held := {}
var _sprint_latched := false
var bot_move := Vector2.ZERO  # tests and bots drive the game through these
var bot_active := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b in BUTTONS:
		_held[b] = false
		_presses[b] = 0
		_touch_held[b] = false
	rebuild_input_map()


func rebuild_input_map() -> void:
	var custom: Dictionary = Settings.get_bindings()
	for a in DEFAULT_KEYS:
		if InputMap.has_action(a):
			InputMap.erase_action(a)
		InputMap.add_action(a, 0.2)
		var keys: Array = custom.get(a, []) if custom.get(a, []).size() > 0 else DEFAULT_KEYS[a]
		for code in keys:
			var ev := InputEventKey.new()
			ev.physical_keycode = code
			InputMap.action_add_event(a, ev)
		for jb in PAD_BUTTONS.get(a, []):
			var pev := InputEventJoypadButton.new()
			pev.button_index = jb
			InputMap.action_add_event(a, pev)


## Keys bound to an action (custom or default), for prompts and the rebinding screen.
func keys_for(action: String) -> Array:
	var custom: Array = Settings.get_bindings().get(action, [])
	return custom if custom.size() > 0 else DEFAULT_KEYS.get(action, [])


func key_label(action: String) -> String:
	var keys := keys_for(action)
	if keys.is_empty():
		return "?"
	var code: int = keys[0]
	var mapped := DisplayServer.keyboard_get_label_from_physical(code)
	return OS.get_keycode_string(mapped if mapped != KEY_NONE else code)


## Prompt text for an action: a key on keyboard, a pad button name, nothing on touch (the button shows it).
func prompt(action: String) -> String:
	match device:
		"touch":
			return ""
		"pad":
			return {"jump": "A", "action": "X", "slide": "B", "sprint": "L3", "pause": "Start"}.get(action, "")
	return key_label(action)


## Binds a key to an action. If another action used that key, the two swap.
func bind_key(action: String, code: int) -> void:
	var old: Array = keys_for(action).duplicate()
	for other in DEFAULT_KEYS:
		if other == action:
			continue
		var ok: Array = keys_for(other).duplicate()
		if code in ok:
			ok.erase(code)
			if old.size() > 0:
				ok.insert(0, old[0])
			Settings.set_binding(other, ok)
	var mine: Array = [code]
	for k in old:
		if k != code and mine.size() < 2:
			mine.append(k)
	Settings.set_binding(action, mine)
	rebuild_input_map()


func _set_device(kind: String) -> void:
	if kind != device:
		device = kind
		device_changed.emit(kind)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_set_device("touch")
	elif event is InputEventKey and event.pressed:
		_set_device("kb")
	elif event is InputEventJoypadButton and event.pressed:
		_set_device("pad")
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.5:
		_set_device("pad")
	elif event is InputEventMouseMotion and device != "touch":
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			look_delta += event.relative
	if not enabled:
		return
	for b in BUTTONS:
		if event.is_action_pressed(b, false):
			press(b)
		elif event.is_action_released(b):
			_held[b] = false


## A press is counted once, on the frame the button goes down, and handed to the next physics step.
func press(b: String) -> void:
	_presses[b] += 1
	_held[b] = true
	if b == "sprint":
		_sprint_latched = not _sprint_latched


func touch_button(b: String, down: bool) -> void:
	_touch_held[b] = down
	if down:
		press(b)
	else:
		_held[b] = false


func consume(b: String) -> bool:
	if _presses[b] > 0:
		_presses[b] = 0
		return true
	return false


func peek(b: String) -> bool:
	return _presses[b] > 0


func held(b: String) -> bool:
	return _held[b] or _touch_held[b]


## Sprint as a toggle or as a hold, per the setting. Auto-sprint at full stick is decided by the player.
func sprint_on() -> bool:
	if Settings.get_v("controls/sprint_toggle"):
		return _sprint_latched
	return held("sprint")


func set_sprint_latch(on: bool) -> void:
	_sprint_latched = on


## Analog movement: x = right, y = forward. Circular deadzone with the rest of the range rescaled.
func move_vector() -> Vector2:
	if bot_active:
		return bot_move.limit_length(1.0)
	var kb := Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_forward") - Input.get_action_strength("move_back"))
	if kb.length() > 1.0:
		kb = kb.normalized()
	var pad := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), -Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	pad = deadzone(pad, float(Settings.get_v("controls/stick_deadzone")))
	var best := kb
	if pad.length() > best.length():
		best = pad
	if touch_move.length() > best.length():
		best = touch_move
	return best


static func deadzone(v: Vector2, dz: float) -> Vector2:
	var l := v.length()
	if l < dz:
		return Vector2.ZERO
	return v / l * minf((l - dz) / (1.0 - dz), 1.0)


## Camera look from keys and right stick, in radians per second (touch and mouse arrive as look_delta).
func look_axis() -> Vector2:
	var k := Vector2(
		Input.get_action_strength("look_right") - Input.get_action_strength("look_left"),
		Input.get_action_strength("look_down") - Input.get_action_strength("look_up"))
	var pad := deadzone(Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)), 0.18)
	return k + pad


func take_look_delta() -> Vector2:
	var d := look_delta
	look_delta = Vector2.ZERO
	return d


## Releases everything; called when the app loses focus so no key stays stuck.
func release_all() -> void:
	for b in BUTTONS:
		_held[b] = false
		_touch_held[b] = false
		_presses[b] = 0
	touch_move = Vector2.ZERO
	look_delta = Vector2.ZERO
	bot_move = Vector2.ZERO


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		release_all()
