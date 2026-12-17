extends RefCounted
## Debug autopilot (--bot): circles, shoots the nearest enemy, revives
## teammates, and prints SYNC lines so two windows can be compared.

const Aim := preload("res://combat/aim.gd")


static func input(m: Node, time: float) -> PlayerInput:
	var input := PlayerInput.new()
	var me: Node3D = m.players.get_node_or_null(str(m.multiplayer.get_unique_id()))
	input.move = Vector2(sin(time * 1.3), cos(time * 0.9)) * 0.8
	input.interact = true
	if me != null:
		var target: Node3D = _nearest(me, m.enemies.live_enemies())
		for p: Node3D in m.players.get_children():
			if p != me and p.downed and p.position.distance_to(me.position) < 12.0:
				input.move = Vector2(0, 1)  # walk to the downed teammate
				target = p
		if target != null:
			input.yaw = Aim.yaw_to(me.global_position, target.global_position)
			input.fire = target.get("peer_id") == null  # shoot enemies, not the teammate
	if me != null and Vector2(me.position.x, me.position.z).length() > 9.0 and input.move != Vector2(0, 1):
		# Drift back towards the middle so the fight stays in view.
		var local: Vector3 = Basis(Vector3.UP, -input.yaw) * (-me.position * Vector3(1, 0, 1)).normalized()
		input.move = Vector2(local.x, -local.z)
	if me != null and m.session.phase == "intermission":
		_shop(m, me, input, time)
	m.camera.yaw = input.yaw
	input.pitch = -0.05
	m.camera.pitch = input.pitch
	return input


## Between waves: walk to the Quartermaster, buy what we can afford, ready up.
static func _shop(m: Node, me: Node3D, input: PlayerInput, time: float) -> void:
	var to: Vector3 = m.economy.shop_pos - me.position
	to.y = 0.0
	input.fire = false
	input.interact = false
	if to.length() > 2.0:
		input.yaw = atan2(-to.x, -to.z)
		input.move = Vector2(0, 1)
		return
	input.move = Vector2.ZERO
	input.ready = true
	if fmod(time, 1.0) > 0.05:
		return
	var price: int = int(m.economy.items_data.get("crate_price", 60))
	if me.cash >= price:
		m.economy.request_crate.rpc_id(1)
		return
	for i: int in m.economy.offers.size():
		var id: String = m.economy.offers[i]
		if id != "" and m.economy.loot.price(id) <= me.cash:
			m.economy.request_buy.rpc_id(1, i)
			return


static func log_sync(m: Node, time: float) -> void:
	var parts: PackedStringArray = []
	for p: Node3D in m.players.get_children():
		parts.append("%d=(%.1f,%.1f) hp%d L%d $%d items%d%s" % [p.peer_id, p.position.x, p.position.z, ceili(p.hp), p.level, p.cash, m.economy.inventory(p.peer_id).counts.size(), " DOWN" if p.downed else (" DEAD" if p.dead else "")])
	var s: Node = m.session
	print("SYNC t=%.0f %s %s w%d left=%d doom=%.1f winds=%d enemies=%d %s" % [time, "host" if m.multiplayer.is_server() else "client",
		s.phase, s.wave_index + 1, s.enemies_left, s.doom.value, s.second_winds, m.enemies.live_count(), " ".join(parts)])


static func _nearest(me: Node3D, list: Array) -> Node3D:
	var best: Node3D = null
	var best_d: float = INF
	for e: Node3D in list:
		var d: float = me.global_position.distance_squared_to(e.global_position)
		if d < best_d:
			best_d = d
			best = e
	return best
