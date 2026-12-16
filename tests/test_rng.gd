extends "res://tests/test_case.gd"

const SeededRng := preload("res://core/rng.gd")


func _sequence(rng: SeededRng, count: int) -> Array[int]:
	var out: Array[int] = []
	for i: int in count:
		out.append(rng.randi_range(0, 1_000_000))
	return out


func test_same_seed_same_sequence() -> void:
	check_eq(_sequence(SeededRng.new(42), 20), _sequence(SeededRng.new(42), 20), "same seed")


func test_different_seed_differs() -> void:
	check(_sequence(SeededRng.new(1), 20) != _sequence(SeededRng.new(2), 20), "seeds 1 and 2 matched")


func test_fork_is_stable_and_independent() -> void:
	var a := SeededRng.new(7)
	var b := SeededRng.new(7)
	b.randf()  # Rolling the parent must not change the fork.
	check_eq(_sequence(a.fork("loot"), 10), _sequence(b.fork("loot"), 10), "fork after parent roll")
	check(_sequence(a.fork("loot"), 10) != _sequence(a.fork("waves"), 10), "loot and waves forks matched")


func test_state_round_trip() -> void:
	var rng := SeededRng.new(99)
	rng.randf()
	var state: int = rng.get_state()
	var first: Array[int] = _sequence(rng, 5)
	rng.set_state(state)
	check_eq(_sequence(rng, 5), first, "restored state")


func test_pick_weighted_odds() -> void:
	var rng := SeededRng.new(1234)
	var weights: Array[float] = [1.0, 3.0, 0.0]
	var counts: Array[int] = [0, 0, 0]
	var n: int = 20000
	for i: int in n:
		counts[rng.pick_weighted(weights)] += 1
	check_eq(counts[2], 0, "zero-weight index picked")
	check_near(float(counts[1]) / n, 0.75, 0.02, "weight 3 of 4")


func test_pick_weighted_empty() -> void:
	var rng := SeededRng.new(1)
	var none: Array[float] = [0.0, -1.0]
	check_eq(rng.pick_weighted(none), -1, "no positive weights")
	check_eq(rng.pick([]), null, "pick from empty")


func test_randi_range_bounds() -> void:
	var rng := SeededRng.new(5)
	for i: int in 1000:
		var v: int = rng.randi_range(3, 6)
		if v < 3 or v > 6:
			check(false, "out of range: %d" % v)
			return
