extends RefCounted
## Which next stops are flyable this leg (M6A, docs/travel.md). Pure
## functions so tests can roll many seeds:
## - A storm may close one city for one leg (closure_chance), with a cause.
##   The first city and the finale never close.
## - Below low_hull, long routes (over long_km) are locked.
## - There is always at least one open route: if every choice is closed or
##   locked, the shortest one is opened again ("emergency corridor").

const EARTH_KM: float = 6371.0
const CAUSES: Array[String] = ["Storm front", "Typhoon wall", "Volcanic ash", "Blizzard", "Lightning storm"]


## Returns [{id, km, open, why}] in pool order.
static func legs(cfg: Dictionary, here: String, visited: Array, hull: float, rng: RefCounted) -> Array:
	var pins: Dictionary = cfg.get("pins", {})
	var out: Array = []
	for id: String in cfg.get("pool", []):
		if visited.has(id):
			continue
		out.append({"id": id, "km": km(pins.get(here, [0, 0]), pins.get(id, [0, 0])), "open": true, "why": ""})
	if out.is_empty():
		return out
	var never: Array = [cfg.get("start", ""), cfg.get("finale", "")]
	var closable: Array = out.filter(func(l: Dictionary) -> bool: return not never.has(l["id"]))
	if out.size() > 1 and not closable.is_empty() and rng.randf() < float(cfg.get("closure_chance", 0.35)):
		var c: Dictionary = closable[rng.randi_range(0, closable.size() - 1)]
		c["open"] = false
		c["why"] = "%s over %s" % [CAUSES[rng.randi_range(0, CAUSES.size() - 1)], str(c["id"]).capitalize()]
	if hull < float(cfg.get("low_hull", 30.0)):
		for l: Dictionary in out:
			if l["open"] and l["km"] > float(cfg.get("long_km", 10000.0)):
				l["open"] = false
				l["why"] = "Too far for a damaged plane (%d km)" % int(l["km"])
	if out.all(func(l: Dictionary) -> bool: return not l["open"]):
		var best: Dictionary = out[0]
		for l: Dictionary in out:
			if l["km"] < best["km"]:
				best = l
		best["open"] = true
		best["why"] = "Emergency corridor"
	return out


static func open_ids(l: Array) -> Array:
	return l.filter(func(x: Dictionary) -> bool: return x["open"]).map(func(x: Dictionary) -> String: return x["id"])


## Great-circle distance between two [lat, lon] pins.
static func km(a: Array, b: Array) -> float:
	var la1: float = deg_to_rad(float(a[0]))
	var la2: float = deg_to_rad(float(b[0]))
	var dlo: float = deg_to_rad(float(b[1]) - float(a[1]))
	var c: float = sin(la1) * sin(la2) + cos(la1) * cos(la2) * cos(dlo)
	return EARTH_KM * acos(clampf(c, -1.0, 1.0))
