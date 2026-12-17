extends RefCounted
## Run-wide effects (M6C) from Passport Stamps, Emergency Orders and ruler
## alliances, combined into one dictionary the host reads (`fx`).
## Stacking rule: keys ending in _mult multiply; every other number adds;
## true/false keys are true if any source says so. Missing keys mean "no
## change": get() returns 1.0 for _mult keys and 0 otherwise.

static var fx: Dictionary = {}  # the host's current effects


static func combine(sources: Array) -> Dictionary:
	var out: Dictionary = {}
	for src: Dictionary in sources:
		for k: String in src.get("effects", src):
			var v: Variant = src.get("effects", src)[k]
			if k.begins_with("_"):
				continue
			if v is bool:
				out[k] = bool(out.get(k, false)) or v
			elif k.ends_with("_mult"):
				out[k] = float(out.get(k, 1.0)) * float(v)
			else:
				out[k] = float(out.get(k, 0.0)) + float(v)
	return out


static func get_fx(key: String) -> float:
	return float(fx.get(key, 1.0 if key.ends_with("_mult") else 0.0))


static func flag(key: String) -> bool:
	return bool(fx.get(key, false))
