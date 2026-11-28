class_name Flow
extends Node
## Flow score: moves chained without stopping build a chain whose points are multiplied by its length.
## Variety pays (a move repeated in the same chain is worth less each time), speed pays, standing still
## or a bad landing ends the chain. Banked points are never taken away.

signal chain_changed(points: int, mult: float, moves: int)
signal trick(name: String, points: int)
signal chain_banked(points: int, best: bool)
signal chain_lost(points: int)

const WINDOW := 2.6
const VALUES := {
	"vault_kong": [150, "Kong Vault"], "vault_speed": [120, "Speed Vault"], "vault_lazy": [100, "Lazy Vault"],
	"vault_step": [60, "Step Vault"], "mantle": [60, "Climb"], "climb_up": [70, "Climb Up"], "grab": [50, "Ledge Grab"],
	"wallrun": [90, "Wall Run"], "walljump": [120, "Wall Jump"], "rebound": [110, "Wall Kick"], "wallclimb": [70, "Wall Climb"],
	"slide": [40, "Slide"], "slide_jump": [80, "Slide Jump"], "roll": [100, "Roll"], "precision": [80, "Precision"],
	"long_jump": [100, "Long Jump"], "balance": [60, "Balance"],
}

var runner: Runner
var active := true
var chain := 0.0
var moves := 0
var timer := 0.0
var counts := {}
var banked := 0
var best_chain_session := 0
var _air_start := Vector3.ZERO
var _wallrun_t := 0.0
var _balance_t := 0.0


func attach(r: Runner) -> void:
	runner = r
	runner.moved.connect(_on_moved)


func reset_session() -> void:
	chain = 0.0
	moves = 0
	timer = 0.0
	counts.clear()
	banked = 0
	best_chain_session = 0
	chain_changed.emit(0, 1.0, 0)


func mult() -> float:
	return minf(1.0 + floorf(moves / 3.0) * 0.5, 5.0)


func _add(key: String) -> void:
	if not active or not VALUES.has(key):
		return
	var n: int = counts.get(key, 0)
	counts[key] = n + 1
	var pts := int(VALUES[key][0] / (1.0 + n * 0.6))
	moves += 1
	chain += pts
	timer = WINDOW
	trick.emit(VALUES[key][1], int(pts * mult()))
	chain_changed.emit(int(chain * mult()), mult(), moves)


func _on_moved(ev: StringName, info: Dictionary) -> void:
	match ev:
		&"vault": _add("vault_" + String(info.get("kind", "speed")))
		&"mantle": _add("mantle")
		&"climb_up": _add("climb_up")
		&"grab": _add("grab")
		&"wallrun_start":
			_wallrun_t = 0.0
			_add("wallrun")
		&"walljump": _add("rebound" if info.get("rebound", false) else "walljump")
		&"wallclimb": _add("wallclimb")
		&"slide_start": _add("slide")
		&"slide_jump": _add("slide_jump")
		&"roll": _add("roll")
		&"precision": _add("precision")
		&"jump": _air_start = runner.global_position
		&"land":
			var d := Vector2(runner.global_position.x - _air_start.x, runner.global_position.z - _air_start.z).length()
			if runner.air_time > 0.55 and d > 4.6:
				_add("long_jump")
		&"land_hard", &"bail", &"wipeout":
			_lose()


func _lose() -> void:
	if chain > 0.0:
		chain_lost.emit(int(chain * mult()))
	chain = 0.0
	moves = 0
	counts.clear()
	timer = 0.0
	chain_changed.emit(0, 1.0, 0)


func bank() -> void:
	if chain <= 0.0:
		return
	var pts := int(chain * mult())
	banked += pts
	best_chain_session = maxi(best_chain_session, pts)
	var best := Save.record_flow(pts)
	chain_banked.emit(pts, best)
	chain = 0.0
	moves = 0
	counts.clear()
	chain_changed.emit(0, 1.0, 0)


func _physics_process(dt: float) -> void:
	if runner == null or not active:
		return
	if chain <= 0.0:
		return
	var hs := runner.hspeed()
	# Speed keeps a chain alive and adds a trickle of points; standing around runs the timer out.
	if hs > 6.0:
		chain += (hs - 6.0) * 6.0 * dt
		timer = maxf(timer, 0.8)
	if runner.state == Runner.S.WALLRUN:
		_wallrun_t += dt
		chain += 45.0 * dt
	if runner.on_narrow and runner.state == Runner.S.GROUND and hs > 0.8:
		_balance_t += dt
		if _balance_t > 2.0:
			_balance_t = 0.0
			_add("balance")
	var busy := runner.state in [Runner.S.AIR, Runner.S.VAULT, Runner.S.MANTLE, Runner.S.CLIMB_UP, Runner.S.WALLRUN, Runner.S.WALLCLIMB, Runner.S.ROLL, Runner.S.SLIDE]
	if not busy:
		timer -= dt
	if timer <= 0.0:
		bank()
