extends RefCounted
## Turns a wave definition into a spawn list. Each wave has a fixed budget
## (scaled per extra player); enemy types are drawn by weight and paid for
## with their cost until the budget runs out. Seeded, so runs replay.

const SeededRng := preload("res://core/rng.gd")


## Returns an Array of {"type": String, "elite": String} in spawn order.
static func build(wave: Dictionary, enemies: Dictionary, players: int, extra_budget: float, rng: SeededRng) -> Array:
	var budget: float = float(wave.get("budget", 0)) * (1.0 + extra_budget * maxi(players - 1, 0))
	var mix: Dictionary = wave.get("mix", {})
	var types: Array[String] = []
	var weights: Array[float] = []
	for t: String in mix:
		if enemies.has(t):
			types.append(t)
			weights.append(float(mix[t]))
	var out: Array = []
	var elite: Dictionary = wave.get("elite", {})
	if not elite.is_empty() and enemies.has(elite.get("type", "")):
		out.append({"type": elite["type"], "elite": str(elite.get("modifier", ""))})
		budget -= float(enemies[elite["type"]].get("cost", 1))
	var cheapest: float = INF
	for t: String in types:
		cheapest = minf(cheapest, float(enemies[t].get("cost", 1)))
	var guard: int = 0
	while budget >= cheapest and guard < 1000:
		guard += 1
		var t: String = types[rng.pick_weighted(weights)]
		var cost: float = float(enemies[t].get("cost", 1))
		if cost > budget:
			continue
		budget -= cost
		out.append({"type": t, "elite": ""})
	# Put the elite in the middle of the wave rather than first.
	if not elite.is_empty() and out.size() > 2:
		var e: Dictionary = out.pop_front()
		out.insert(out.size() / 2, e)
	return out


static func enemy_hp(base_hp: float, players: int, extra_hp: float, doom_mult: float, elite_mult: float) -> float:
	return base_hp * (1.0 + extra_hp * maxi(players - 1, 0)) * doom_mult * elite_mult


## Turns the first `n` plain enemies of a wave into armoured elites (M6C).
static func promote_elites(queue: Array, n: int, modifier: String = "armoured") -> void:
	for k: Dictionary in queue:
		if n <= 0:
			return
		if k.get("elite", "") == "":
			k["elite"] = modifier
			n -= 1
