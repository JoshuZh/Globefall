extends RefCounted
## What a player's shot does to whatever it hit (host only): enemies take
## damage plus item effects, the boss takes armour or vent damage, and an
## aimed hit on a civilian costs the shooter (docs/cities.md).

const OnHit := preload("res://combat/on_hit.gd")
const BOSS_XP: float = 60.0
const BOSS_CASH: int = 40


## Returns extra tracer segments.
static func resolve(m: Node, p: Node3D, collider: Object, dmg: float, rng: RefCounted) -> Array:
	if collider == null:
		return []
	if collider.get_parent() == m.enemies:
		m.enemies.hit(collider, dmg, p.peer_id)
		return OnHit.apply(m.enemies, p, collider, dmg, rng)
	var boss: Node = m.city.boss
	if collider == boss or (collider.get_parent() == boss and collider.has_meta("boss_part")):
		hit_boss(m, dmg, str(collider.get_meta("boss_part", "body")))
		return []
	if collider.has_meta("landmark"):
		m.city.landmarks.hit(int(collider.get_meta("landmark")), dmg, p.peer_id, m)
		return []
	if collider.has_meta("civilian") and collider.get_meta("hp") > 0.0:
		_harm_civilian(m, p)
	return []


## Host: damage to the ruler; on 0 HP the wave set hears of it.
static func hit_boss(m: Node, dmg: float, part: String) -> void:
	var boss: Node = m.city.boss
	if part == "vent" and m.city.allies.leak:
		dmg *= float(m.city.allies.stats.get("weak_mult", 1.0))  # Washington's leaked ledger
	if boss.active and boss.hit(dmg, part):
		boss.deactivate()
		m.session.on_boss_dead()
		for q: Node in m.players.get_children():
			q.add_xp(BOSS_XP)
			q.cash += BOSS_CASH


static func _harm_civilian(m: Node, p: Node3D) -> void:
	m.run.story.add(p.peer_id, "harms")
	var rules: Dictionary = m.city.data.get("civilian", {})
	p.hp = maxf(1.0, p.hp - float(rules.get("self_damage", 5)))
	if p.outrage <= 0.0:
		m.session.doom.add(float(rules.get("doom_per_harm", 3.0)))
		m.economy._notify(p.peer_id, "PUBLIC OUTRAGE: you shot a civilian. -15% damage, Doom +3%")
	p.outrage = float(rules.get("outrage_seconds", 20))
