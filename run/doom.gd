extends RefCounted
## The Impending Doom meter (docs/design.md section 4). 0-100. Rises only
## during combat; the caller decides when time counts.

var value: float = 0.0
var per_minute: float = 1.5
var hp_per_doom: float = 0.8
var damage_per_doom: float = 0.4
var stages: Array = [["Uneasy", 0.0], ["Grim", 25.0], ["Dire", 50.0], ["Apocalypse", 75.0]]


func _init(rules: Dictionary = {}) -> void:
	per_minute = float(rules.get("per_combat_minute", per_minute))
	hp_per_doom = float(rules.get("enemy_hp_per_doom", hp_per_doom))
	damage_per_doom = float(rules.get("enemy_damage_per_doom", damage_per_doom))
	stages = rules.get("stages", stages)


func tick_combat(seconds: float) -> void:
	add(per_minute * seconds / 60.0)


func add(amount: float) -> void:
	value = clampf(value + amount, 0.0, 100.0)


## 0..1, the "D" in the design doc.
func d() -> float:
	return value / 100.0


func stage_index() -> int:
	var idx: int = 0
	for i: int in stages.size():
		if value >= float(stages[i][1]):
			idx = i
	return idx


func stage_name() -> String:
	return str(stages[stage_index()][0])


func enemy_hp_mult() -> float:
	return 1.0 + hp_per_doom * d()


func enemy_damage_mult() -> float:
	return 1.0 + damage_per_doom * d()
