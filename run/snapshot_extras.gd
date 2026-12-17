extends RefCounted
## Parts of the host snapshot beyond players, enemies, shots, session and
## city, kept under the 1392-byte MTU. "k" class kit: parcels and blasts
## live, cooldowns on free city packets. "t" story (when it changes), "r" run and
## "l" luggage take turns, one per packet: every 3rd packet each on the
## plane, every 15th in a city (luggage also during a full-bag choice).


static func add(m: Node, snap: Dictionary, tick: int) -> void:
	var phase: String = m.session.phase
	# At most one of story, run and luggage per packet: they take turns.
	var plane: bool = phase in ["globe", "flight", "victory"]
	var slot: int = (tick / 2) % 3 if plane else (tick / 2) % 15
	if not m.kit.bombs.is_empty() or not m.kit.blasts.is_empty() or (not plane and slot >= 3 and slot % 2 == 1):
		snap["k"] = m.kit.encode()  # cooldowns on packets the others leave free
	if m.run.story.version != m._story_sent or slot == 2:
		snap["t"] = m.run.story.encode()
		m._story_sent = m.run.story.version
	elif slot == 0:
		snap["r"] = m.run.encode()
	elif slot == 1 or not m.economy.luggage.pending.is_empty():
		snap["l"] = m.economy.luggage.encode()


static func apply(m: Node, data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	if d.has("r"):
		m.run.apply_snapshot(d["r"])
	if d.has("t"):
		m.run.story.apply_snapshot(d["t"])
	if d.has("k"):
		m.kit.apply_snapshot(d["k"])
	if d.has("l"):
		m.economy.luggage.apply_snapshot(d["l"])
