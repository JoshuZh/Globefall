extends RefCounted
## The host's world state for clients, and back again.
## {"p": players, "e": enemies (floats), "x": projectiles (floats), "s": session}
## Player entry: [id, pos, yaw, pitch, hp, max_hp, flags, revive, bleed, level, xp, xp_next, cash, outrage, heat, jam, class id]

const PLAYER_FIELDS: int = 17


static func encode_player(p: Node) -> Array:
	var flags: int = (1 if p.get("downed") else 0) | (2 if p.get("dead") else 0) | (4 if p.get("posing") else 0) | (8 if p.get("crouching") else 0) | (16 if p.get("sliding") else 0) | (32 if p.get("aiming") else 0) | (64 if p.get("riding") else 0)
	return [p.get("peer_id"), p.get("position"), p.get("yaw"), p.get("pitch"), p.get("hp"), p.get("max_hp"),
		flags, p.get("revive"), p.get("bleed"), p.get("level"), p.get("xp"), p.get("xp_next"), p.get("cash"), p.get("outrage"), p.get("heat"), p.get("jam"), str(p.get("_stats").get("id", "courier")) if p.get("_stats") is Dictionary else "courier"]


static func encode(players: Array[Node], enemies: PackedFloat32Array, shots: PackedFloat32Array, session: Array, city: Array = []) -> Dictionary:
	var ps: Array = []
	for p: Node in players:
		ps.append(encode_player(p))
	return {"p": ps, "e": enemies, "x": shots, "s": session, "c": city}


## Returns {} if the data is malformed.
static func decode(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {}
	var d: Dictionary = data
	if not (d.get("p") is Array and d.get("e") is PackedFloat32Array and d.get("x") is PackedFloat32Array and d.get("s") is Array):
		return {}
	var players: Array = []
	for e: Variant in d["p"]:
		if not e is Array or (e as Array).size() != PLAYER_FIELDS or not e[1] is Vector3:
			return {}
		players.append({"id": int(e[0]), "pos": e[1], "yaw": float(e[2]), "pitch": float(e[3]),
			"hp": float(e[4]), "max_hp": float(e[5]), "downed": int(e[6]) & 1 != 0, "dead": int(e[6]) & 2 != 0,
			"revive": float(e[7]), "bleed": float(e[8]), "level": int(e[9]), "xp": float(e[10]), "xp_next": float(e[11]), "cash": int(e[12]), "outrage": float(e[13]), "heat": float(e[14]), "jam": float(e[15]),
			"posing": int(e[6]) & 4 != 0, "crouching": int(e[6]) & 8 != 0, "sliding": int(e[6]) & 16 != 0, "aiming": int(e[6]) & 32 != 0, "riding": int(e[6]) & 64 != 0, "cls": str(e[16])})
	return {"players": players, "enemies": d["e"], "shots": d["x"], "session": d["s"], "city": d.get("c", []) if d.get("c") is Array else []}
