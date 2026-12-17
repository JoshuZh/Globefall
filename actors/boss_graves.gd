extends "res://actors/boss_pit_king.gd"
## Silas Graves, "The War Auctioneer" (Washington, M6). A walking podium:
## same slam and weak-point rules as the Pit King (the weak point is the
## lectern lamp), and every buy_every seconds he rings his bell and buys a
## squad of reinforcements, up to buy_max times. Players can stop a
## purchase by hitting the lamp while the bell rings (it cancels the buy).

var bought: int = 0
var ringing: float = 0.0  # > 0 while the bell rings (the purchase is coming)
var _buy_t: float = 0.0
var _bell: Node3D


func setup(p_stats: Dictionary) -> void:
	super.setup(p_stats)
	_bell = _model.find_child("bell", true, false)


func activate(pos: Vector3, p_hp: float) -> void:
	super.activate(pos, p_hp)
	bought = 0
	ringing = 0.0
	_buy_t = 0.0


func vents_open() -> bool:
	return super.vents_open() or ringing > 0.0


func step(delta: float, standing: Array) -> void:
	super.step(delta, standing)
	if ringing > 0.0:
		ringing -= delta
		if ringing <= 0.0:
			ringing = 0.0
			bought += 1
			call_crew.call(stats.get("buy", {}))
		return
	_buy_t += delta
	if bought < int(stats.get("buy_max", 4)) and _buy_t >= float(stats.get("buy_every", 18.0)):
		_buy_t = 0.0
		ringing = float(stats.get("ring_seconds", 3.0))


## A lamp hit while the bell rings cancels the purchase.
func hit(amount: float, part: String) -> bool:
	var dead: bool = super.hit(amount, part)
	if part == "vent" and ringing > 0.0:
		ringing = 0.0
	return dead


func encode() -> Array:
	var s: Array = super.encode()
	s.append(ringing)
	return s


func apply_snapshot(s: Array) -> void:
	if s.size() != 9:
		return
	ringing = float(s[8])
	super.apply_snapshot(s.slice(0, 8))


func _process(delta: float) -> void:
	super._process(delta)
	if _bell != null:
		_bell.rotation.z = sin(Time.get_ticks_msec() / 60.0) * 0.5 if ringing > 0.0 else 0.0
