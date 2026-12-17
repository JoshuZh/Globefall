extends RefCounted
## One player's luggage: up to N item types, copies stack in one slot.
## totals() sums every effect across copies (additive stacking, except
## max_hp_mult which multiplies). stack_mult (Light Packer stamp) scales
## every copy after the first.

enum Add { NEW, STACKED, FULL }

var slots: int = 8
var counts: Dictionary = {}  # item id -> copies, in pick-up order


func _init(p_slots: int = 8) -> void:
	slots = p_slots


func add(id: String) -> Add:
	if counts.has(id):
		counts[id] += 1
		return Add.STACKED
	if counts.size() >= slots:
		return Add.FULL
	counts[id] = 1
	return Add.NEW


func has(id: String) -> bool:
	return counts.has(id)


func to_array() -> Array:
	var out: Array = []
	for id: String in counts:
		out.append([id, counts[id]])
	return out


func from_array(a: Array) -> void:
	counts.clear()
	for e: Variant in a:
		if e is Array and e.size() == 2:
			counts[str(e[0])] = int(e[1])


func totals(items: Dictionary, stack_mult: float = 1.0) -> Dictionary:
	var t: Dictionary = {"max_hp_mult": 1.0}
	for id: String in counts:
		var effects: Dictionary = items.get(id, {}).get("effects", {})
		for k: String in effects:
			var v: float = float(effects[k])
			if k == "max_hp_mult":
				t[k] *= pow(v, counts[id])
			else:
				t[k] = float(t.get(k, 0.0)) + v * (1.0 + (counts[id] - 1) * stack_mult)
	return t
