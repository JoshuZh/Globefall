extends Node
## Class abilities (M8): secondary (RMB), special (F) and dodge (V), with
## cooldowns, from the player's class data (data/classes.json). Host
## simulates; clients draw parcels and read cooldowns from encode().
## Kinds so far: parcel_bomb, ground_slam, heal_canister (secondary);
## sprint_burst, rage, revive_pulse (special); missile_volley, meteor,
## toxin_cloud (ultimate on R). Medic heal_aura passive.

const Effects := preload("res://run/kit_effects.gd")
const Modifiers := preload("res://run/modifiers.gd")

var m: Node  # the Match
var state: Dictionary = {}  # peer -> {sec, spec, dodge, dodge_t, dir, buff, held}
var bombs: Array = []  # [pos, fuse left, owner peer, damage, radius]
var blasts: Array = []  # [pos, radius, seconds left]: drawn on every peer
var _draw: Node3D


func setup(p_match: Node) -> void:
	m = p_match
	_draw = Effects.new()
	_draw.name = "KitDraw"
	add_child(_draw)


func reset() -> void:
	state.clear()
	bombs.clear()
	blasts.clear()


func st(peer: int) -> Dictionary:
	if not state.has(peer):
		state[peer] = {"sec": 0.0, "spec": 0.0, "dodge": 0.0, "ult": 0.0, "dodge_t": 0.0, "dir": Vector3.FORWARD, "buff": 0.0, "held": 0}
	return state[peer]


func dodging(p: Node3D) -> bool:
	return float(st(p.peer_id)["dodge_t"]) > 0.0


## Host, before the player's own movement. Returns true if the dodge moved them.
func step(p: Node3D, input: PlayerInput, delta: float) -> bool:
	var s: Dictionary = st(p.peer_id)
	var stats: Dictionary = p._stats
	for k: String in ["sec", "spec", "dodge", "ult"]:
		s[k] = maxf(0.0, float(s[k]) - delta)
	var held: int = int(input.secondary) | (int(input.special) << 1) | (int(input.dodge) << 2) | (int(input.ult) << 3)
	var pressed: int = held & ~int(s["held"])
	s["held"] = held
	if float(s["buff"]) > 0.0:
		s["buff"] = float(s["buff"]) - delta
		if s["buff"] <= 0.0:
			p.speed_mult = 1.0
			p.damage_buff = 1.0
			p.apply_items(p.items)
	if not p.is_standing() or p.riding:
		s["dodge_t"] = 0.0
		return false
	if pressed & 1 and s["sec"] <= 0.0 and stats.has("secondary"):
		s["sec"] = float(stats["secondary"].get("cooldown", 6.0))
		_secondary(p, stats["secondary"])
	if pressed & 2 and s["spec"] <= 0.0 and stats.has("special"):
		s["spec"] = float(stats["special"].get("cooldown", 18.0))
		_special(p, stats["special"])
	if pressed & 8 and s["ult"] <= 0.0 and stats.has("ult"):
		s["ult"] = float(stats["ult"].get("cooldown", 45.0))
		_ult(p, stats["ult"])
	var dg: Dictionary = stats.get("dodge", {})
	if pressed & 4 and s["dodge"] <= 0.0 and not dg.is_empty():
		s["dodge"] = float(dg.get("cooldown", 4.0))
		s["dodge_t"] = float(dg.get("seconds", 0.22))
		var mv: Vector3 = Basis(Vector3.UP, input.yaw) * Vector3(input.move.x, 0, -input.move.y)
		s["dir"] = mv.normalized() if mv.length() > 0.1 else Basis(Vector3.UP, input.yaw) * Vector3.BACK  # no direction: hop back
		p.iframes = float(dg.get("iframes", 0.3))
	if float(s["dodge_t"]) <= 0.0:
		return false
	s["dodge_t"] = float(s["dodge_t"]) - delta
	var spd: float = float(dg.get("distance", 6.0)) / float(dg.get("seconds", 0.22))
	p.velocity = Vector3(s["dir"].x * spd, p.velocity.y - 20.0 * delta, s["dir"].z * spd)
	p.yaw = input.yaw
	p.move_and_slide()
	if float(s["dodge_t"]) <= 0.0:
		var keep: float = p.speed * p.sprint_multiplier * 1.15  # leave the dodge with some momentum, not all of it
		var flat := Vector3(p.velocity.x, 0.0, p.velocity.z)
		if flat.length() > keep:
			flat = flat.normalized() * keep
			p.velocity = Vector3(flat.x, p.velocity.y, flat.z)
	if float(s["dodge_t"]) <= 0.0 and float(p.items.get("slide_shock", 0.0)) > 0.0:
		blast(p.global_position, 3.5, float(p.items["slide_shock"]), p.peer_id)  # Gavel souvenir
	return true


func _secondary(p: Node3D, d: Dictionary) -> void:
	match str(d.get("kind", "")):
		"parcel_bomb":
			bombs.append([Effects.throw_point(p, float(d.get("throw", 16.0))), float(d.get("fuse", 1.0)), p.peer_id, float(d.get("damage", 40)), float(d.get("radius", 4.0))])
		"heal_canister":
			bombs.append([Effects.throw_point(p, float(d.get("throw", 14.0))), float(d.get("fuse", 0.6)), p.peer_id, -float(d.get("heal", 35)), float(d.get("radius", 5.0))])  # negative: heals
		"ground_slam":
			blast(p.global_position, float(d.get("radius", 5.0)), float(d.get("damage", 45)) * p.damage_mult(), p.peer_id)


func _special(p: Node3D, d: Dictionary) -> void:
	match str(d.get("kind", "")):
		"sprint_burst":
			st(p.peer_id)["buff"] = float(d.get("seconds", 4.0))
			p.speed_mult = float(d.get("speed_mult", 1.6))
			p.apply_items(p.items)
		"revive_pulse":
			Effects.heal_area(m, p.global_position, float(d.get("radius", 8.0)), float(d.get("heal", 20)), float(d.get("revive_fraction", 0.4)))
			blasts.append([p.global_position, float(d.get("radius", 8.0)), 0.4])
		"rage":
			st(p.peer_id)["buff"] = float(d.get("seconds", 6.0))
			p.damage_buff = float(d.get("damage_mult", 1.5))


func _ult(p: Node3D, d: Dictionary) -> void:
	var dmg: float = float(d.get("damage", 50)) * p.damage_mult()
	var r: float = float(d.get("radius", 4.0))
	match str(d.get("kind", "")):
		"missile_volley":  # a strike on each of the nearest enemies, one after another
			var near: Array = m.enemies.live_enemies().filter(func(e: Node3D) -> bool: return e.global_position.distance_to(p.global_position) < float(d.get("range", 30.0)))
			near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(p.global_position) < b.global_position.distance_squared_to(p.global_position))
			for i: int in mini(near.size(), int(d.get("count", 8))):
				bombs.append([near[i].global_position, 0.3 + i * 0.09, p.peer_id, dmg, r])
		"meteor":  # leap forward and come down hard
			var at: Vector3 = Effects.throw_point(p, float(d.get("throw", 18.0)))
			var flat := Vector3(at.x - p.global_position.x, 0.0, at.z - p.global_position.z)
			p.velocity = flat / 0.55 + Vector3.UP * 7.0
			bombs.append([at, 0.55, p.peer_id, dmg, r])
		"toxin_cloud":  # a lingering cloud that bites over and over
			var at: Vector3 = Effects.throw_point(p, float(d.get("throw", 14.0)))
			for i: int in int(d.get("ticks", 8)):
				bombs.append([at, 0.5 + i * 0.6, p.peer_id, dmg, r])


## Host tick for things in the world (parcel fuses).
func world_step(delta: float) -> void:
	for p: Node3D in m.players.get_children():
		if float(p._stats.get("heal_aura", 0.0)) > 0.0 and p.is_standing():
			Effects.heal_area(m, p.global_position, float(p._stats.get("heal_radius", 6.0)), float(p._stats["heal_aura"]) * delta, 0.0, p)  # Medic passive
	for bl: Array in blasts.duplicate():
		bl[2] -= delta
		if bl[2] <= 0.0:
			blasts.erase(bl)
	for b: Array in bombs.duplicate():
		b[1] -= delta
		if b[1] <= 0.0:
			bombs.erase(b)
			if b[3] < 0.0:
				Effects.heal_area(m, b[0], b[4], -b[3], 0.0)
				blasts.append([b[0], b[4], 0.4])
			else:
				blast(b[0], b[4], b[3], b[2])


## Host: damage everything in the radius and show the blast.
func blast(at: Vector3, radius: float, damage: float, owner: int) -> void:
	Effects.shockwave(m, at, radius, damage, owner)
	blasts.append([at, radius, 0.4])


## [cooldowns flat: peer, sec, spec, dodge, buff, ult], [bombs flat: x, y, z, fuse], [blasts flat: x, y, z, radius, t]
func encode() -> Array:
	var cd: Array = []
	for peer: int in state:
		var s: Dictionary = state[peer]
		cd.append_array([peer, snappedf(s["sec"], 0.1), snappedf(s["spec"], 0.1), snappedf(s["dodge"], 0.1), snappedf(s["buff"], 0.1), snappedf(s["ult"], 0.1)])
	var bs: Array = []
	for b: Array in bombs:
		bs.append_array([b[0].x, b[0].y, b[0].z, b[1]])
	var bl: Array = []
	for b: Array in blasts:
		bl.append_array([b[0].x, b[0].y, b[0].z, b[1], b[2]])
	return [cd, bs, bl]


func apply_snapshot(s: Variant) -> void:
	if not s is Array or (s as Array).size() != 3:
		return
	for i: int in range(0, (s[0] as Array).size() - 5, 6):
		var d: Dictionary = st(int(s[0][i]))
		d["sec"] = float(s[0][i + 1])
		d["spec"] = float(s[0][i + 2])
		d["dodge"] = float(s[0][i + 3])
		d["buff"] = float(s[0][i + 4])
		d["ult"] = float(s[0][i + 5])
	bombs.clear()
	for i: int in range(0, (s[1] as Array).size() - 3, 4):
		bombs.append([Vector3(s[1][i], s[1][i + 1], s[1][i + 2]), float(s[1][i + 3]), 0, 0.0, 0.0])
	blasts.clear()
	for i: int in range(0, (s[2] as Array).size() - 4, 5):
		blasts.append([Vector3(s[2][i], s[2][i + 1], s[2][i + 2]), float(s[2][i + 3]), float(s[2][i + 4])])


func _process(_delta: float) -> void:
	_draw.draw_kit(bombs, blasts)


## Host, after the player moved: slide side effects from orders and souvenirs.
func after_move(p: Node3D, was_sliding: bool, delta: float) -> void:
	p.iframes = maxf(0.0, p.iframes - delta)
	if p.sliding and not was_sliding and Modifiers.get_fx("slide_hurt") > 0.0:
		p.hp = maxf(1.0, p.hp - Modifiers.get_fx("slide_hurt"))  # Overclock
	if was_sliding and not p.sliding and float(p.items.get("slide_shock", 0.0)) > 0.0:
		blast(p.global_position, 3.5, float(p.items["slide_shock"]), p.peer_id)  # Gavel souvenir
