extends RefCounted
## Fire-rate gate and damage for a class primary. Values come from data.
## kind "hitscan" (pistol, rifle, darts) or "melee" (fists, baton: a short
## cone in front, run/host_actions.gd).

var damage: float = 12.0
var interval: float = 0.25
var weapon_range: float = 80.0
var kind: String = "hitscan"
var weak_bonus: float = 1.0  # Ranger: weak points take this much more
var _next_time: float = 0.0


func _init(stats: Dictionary = {}) -> void:
	damage = float(stats.get("damage", damage))
	var rate: float = float(stats.get("shots_per_second", 1.0 / interval))
	interval = 1.0 / maxf(rate, 0.01)
	weapon_range = float(stats.get("range", weapon_range))
	kind = str(stats.get("kind", kind))
	weak_bonus = float(stats.get("weak_bonus", 1.0))


## True if a shot happens at time `now` (seconds); starts the cooldown.
## rate_mult > 1 shoots faster (items).
func try_fire(now: float, rate_mult: float = 1.0) -> bool:
	if now + 0.0001 < _next_time:
		return false
	_next_time = now + interval / maxf(rate_mult, 0.1)
	return true
