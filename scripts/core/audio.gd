extends Node
## Sound bank and mixer: variants with pitch jitter, a voice limit, a per-sound rate limit,
## looping ambience, wind by speed, music ducking, and silence when the app goes to the background.

const DIR := "res://assets/audio/"
# name: [files...], volume dB, min interval s, bus
const BANK := {
	"step_concrete": [["step_concrete_1", "step_concrete_2", "step_concrete_3", "step_concrete_4"], -7.0, 0.06, "SFX"],
	"step_metal": [["step_metal_1", "step_metal_2", "step_metal_3"], -8.0, 0.06, "SFX"],
	"step_wood": [["step_wood_1", "step_wood_2", "step_wood_3"], -7.0, 0.06, "SFX"],
	"step_gravel": [["step_gravel_1", "step_gravel_2", "step_gravel_3"], -7.0, 0.06, "SFX"],
	"jump": [["jump_1", "jump_2", "jump_3"], -6.0, 0.08, "SFX"],
	"land_soft": [["land_soft_1", "land_soft_2"], -4.0, 0.08, "SFX"],
	"land_hard": [["land_hard_1"], -1.0, 0.1, "SFX"],
	"roll": [["roll_1", "roll_2"], -3.0, 0.2, "SFX"],
	"vault": [["vault_1", "vault_2", "vault_3"], -4.0, 0.12, "SFX"],
	"grab": [["grab_1", "grab_2"], -4.0, 0.1, "SFX"],
	"climb": [["climb_1", "climb_2"], -5.0, 0.15, "SFX"],
	"wall_step": [["wall_step_1", "wall_step_2", "wall_step_3"], -8.0, 0.05, "SFX"],
	"slide": [["slide_1"], -5.0, 0.2, "SFX"],
	"cloth": [["cloth_1", "cloth_2", "cloth_3"], -11.0, 0.12, "SFX"],
	"whoosh": [["whoosh_1", "whoosh_2"], -9.0, 0.1, "SFX"],
	"ui_move": [["ui_move"], -12.0, 0.03, "SFX"],
	"ui_confirm": [["ui_confirm"], -6.0, 0.05, "SFX"],
	"ui_back": [["ui_back"], -6.0, 0.05, "SFX"],
	"ui_denied": [["ui_denied"], -7.0, 0.1, "SFX"],
	"ui_toggle": [["ui_toggle"], -8.0, 0.05, "SFX"],
	"checkpoint": [["checkpoint"], -4.0, 0.1, "SFX"],
	"countdown": [["countdown"], -5.0, 0.2, "SFX"],
	"go": [["go"], -3.0, 0.2, "SFX"],
	"finish": [["finish"], -2.0, 0.5, "SFX"],
	"medal": [["medal"], -3.0, 0.3, "SFX"],
	"combo": [["combo"], -10.0, 0.08, "SFX"],
	"record": [["record"], -3.0, 0.5, "SFX"],
	"step_done": [["step_done"], -5.0, 0.2, "SFX"],
}
const MAX_VOICES := 14

var _streams := {}
var _last := {}
var _pool: Array[AudioStreamPlayer] = []
var _amb: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _music: AudioStreamPlayer
var _missing := {}
var _duck := 0.0
var _wind_level := 0.0
var played_log: Array = []  # [time, name] for tests


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus in ["Music", "SFX", "Ambience"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master")
	for n in BANK:
		var arr: Array = []
		for f in BANK[n][0]:
			var s := _load(f)
			if s:
				arr.append(s)
		_streams[n] = arr
	for i in MAX_VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	_amb = _loop_player("amb_city", "Ambience")
	_wind = _loop_player("wind_loop", "SFX")
	_music = _loop_player("music_loop", "Music")
	apply_volumes()


func _load(f: String) -> AudioStream:
	for ext in [".ogg", ".mp3", ".wav"]:
		var p: String = DIR + f + ext
		if ResourceLoader.exists(p):
			return load(p)
	if not _missing.has(f):
		_missing[f] = true
		push_warning("Missing sound: %s" % f)
	return null


func _loop_player(f: String, bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	var s := _load(f)
	if s:
		if s is AudioStreamOggVorbis:
			s.loop = true
		elif s is AudioStreamMP3:
			s.loop = true
		elif s is AudioStreamWAV:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		p.stream = s
	add_child(p)
	return p


func apply_volumes() -> void:
	_set_bus("Master", Settings.get_v("audio/master"))
	_set_bus("Music", Settings.get_v("audio/music"))
	_set_bus("SFX", Settings.get_v("audio/sfx"))
	_set_bus("Ambience", Settings.get_v("audio/ambience"))


func _set_bus(n: String, v: float) -> void:
	var i := AudioServer.get_bus_index(n)
	if i < 0:
		return
	AudioServer.set_bus_mute(i, v <= 0.001)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)))


## Plays a bank sound. vol is an extra dB offset; pitch a base pitch; returns false when rate-limited.
func play(n: String, vol := 0.0, pitch := 1.0, jitter := 0.06) -> bool:
	if not BANK.has(n):
		return false
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(n, -10.0)) < BANK[n][2]:
		return false
	_last[n] = now
	played_log.append([now, n])
	if played_log.size() > 200:
		played_log.remove_at(0)
	var arr: Array = _streams.get(n, [])
	if arr.is_empty():
		return false
	var p := _free_player()
	p.stream = arr[Game.fx_rng.randi() % arr.size()]
	p.volume_db = BANK[n][1] + vol
	p.pitch_scale = pitch * (1.0 + Game.fx_rng.randf_range(-jitter, jitter))
	p.bus = BANK[n][3]
	p.play()
	return true


func _free_player() -> AudioStreamPlayer:
	var oldest: AudioStreamPlayer = _pool[0]
	var oldest_pos := -1.0
	for p in _pool:
		if not p.playing:
			return p
		var pos := p.get_playback_position()
		if pos > oldest_pos:
			oldest_pos = pos
			oldest = p
	oldest.stop()
	return oldest


func start_world_loops() -> void:
	if _amb.stream and not _amb.playing:
		_amb.play()
	if _wind.stream and not _wind.playing:
		_wind.volume_db = -60.0
		_wind.play()
	if _music.stream and not _music.playing:
		_music.play()


## Wind rises with speed; called every frame by the player.
func set_wind(speed: float) -> void:
	_wind_level = clampf((speed - 4.0) / 6.0, 0.0, 1.0)


func set_duck(on: bool) -> void:
	_duck = 1.0 if on else 0.0


func _process(delta: float) -> void:
	if _wind.playing:
		var target := lerpf(-40.0, -9.0, _wind_level) if _wind_level > 0.01 else -60.0
		_wind.volume_db = lerpf(_wind.volume_db, target, 1.0 - exp(-4.0 * delta))
	if _music.playing:
		_music.volume_db = lerpf(_music.volume_db, -8.0 if _duck > 0.5 else 0.0, 1.0 - exp(-5.0 * delta))
	if _amb.playing:
		_amb.volume_db = lerpf(_amb.volume_db, -6.0 if _duck > 0.5 else 0.0, 1.0 - exp(-5.0 * delta))


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		AudioServer.set_bus_mute(0, true)
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		apply_volumes()
