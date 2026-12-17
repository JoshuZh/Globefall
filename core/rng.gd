class_name SeededRng
extends RefCounted
## Seeded random source. Every random roll in the game goes through one of
## these so a run can be replayed from its seed. Use fork() to give a system
## (loot, waves, map) its own stream that does not shift when others roll.

var seed_value: int
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(p_seed: int = 0) -> void:
	seed_value = p_seed
	_rng.seed = p_seed


func randi_range(from: int, to: int) -> int:
	return _rng.randi_range(from, to)


func randf() -> float:
	return _rng.randf()


func randf_range(from: float, to: float) -> float:
	return _rng.randf_range(from, to)


func chance(probability: float) -> bool:
	return _rng.randf() < probability


func pick(items: Array) -> Variant:
	if items.is_empty():
		return null
	return items[_rng.randi_range(0, items.size() - 1)]


## Returns an index into weights, chosen in proportion to each weight.
## Returns -1 if there are no positive weights.
func pick_weighted(weights: Array[float]) -> int:
	var total: float = 0.0
	for w: float in weights:
		total += maxf(w, 0.0)
	if total <= 0.0:
		return -1
	var roll: float = _rng.randf() * total
	for i: int in weights.size():
		roll -= maxf(weights[i], 0.0)
		if roll < 0.0:
			return i
	return weights.size() - 1


## A child stream derived from this seed and a label. Does not consume rolls
## from this stream, so adding a new system never changes existing results.
func fork(label: String) -> SeededRng:
	return SeededRng.new(hash(str(seed_value) + ":" + label))


func get_state() -> int:
	return _rng.state


func set_state(state: int) -> void:
	_rng.state = state
