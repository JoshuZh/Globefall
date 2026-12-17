extends RefCounted
## Player level and XP (docs/classes.md): XP to next level is
## base * growth^(level-1); each level adds +10% HP and +8% damage.

var level: int = 1
var xp: float = 0.0
var base: float = 50.0
var growth: float = 1.35
var hp_per_level: float = 0.10
var damage_per_level: float = 0.08


func _init(rules: Dictionary = {}) -> void:
	base = float(rules.get("xp_base", base))
	growth = float(rules.get("xp_growth", growth))
	hp_per_level = float(rules.get("hp", hp_per_level))
	damage_per_level = float(rules.get("damage", damage_per_level))


func xp_to_next() -> float:
	return base * pow(growth, level - 1)


## Adds XP and returns how many levels were gained.
func add_xp(amount: float) -> int:
	var gained: int = 0
	xp += maxf(amount, 0.0)
	while xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		gained += 1
	return gained


func hp_mult() -> float:
	return 1.0 + hp_per_level * (level - 1)


func damage_mult() -> float:
	return 1.0 + damage_per_level * (level - 1)
