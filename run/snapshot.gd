extends RefCounted
## Encodes the host's world state for clients, and decodes it again.
## Layout: [dummy_hp, knockdowns, [id, pos, yaw, pitch, hp], ...]


static func encode(players: Array[Node], dummy_hp: float, knockdowns: int) -> Array:
	var out: Array = [dummy_hp, knockdowns]
	for p: Node in players:
		out.append([p.get("peer_id"), p.get("position"), p.get("yaw"), p.get("pitch"), p.get("hp")])
	return out


## Returns {} if the data is malformed.
static func decode(data: Variant) -> Dictionary:
	if not data is Array or (data as Array).size() < 2:
		return {}
	var a: Array = data
	var result: Dictionary = {"dummy_hp": float(a[0]), "knockdowns": int(a[1]), "players": []}
	for i: int in range(2, a.size()):
		var e: Variant = a[i]
		if not e is Array or (e as Array).size() != 5 or not e[1] is Vector3:
			return {}
		result["players"].append({"id": int(e[0]), "pos": e[1], "yaw": float(e[2]), "pitch": float(e[3]), "hp": float(e[4])})
	return result
