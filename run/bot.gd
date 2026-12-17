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
		var boss: Node3D = m.city.boss
		if boss.active and (target == null or boss.vents_open()):
			target = boss.get_node("Vent%d" % (m.multiplayer.get_unique_id() % 2)) if boss.vents_open() else boss
		for p: Node3D in m.players.get_children():
			if p != me and p.downed and p.position.distance_to(me.position) < 12.0:
				input.move = Vector2(0, 1)  # walk to the downed teammate
				target = p
		if target != null:
			input.yaw = Aim.yaw_to(me.global_position, target.global_position)
			input.fire = target.get("peer_id") == null and (me.heat < 85.0 or fmod(time, 1.0) < 0.3)  # ease off before the gun jams
			if target is StaticBody3D or target == boss:
				var aim: Vector3 = target.global_position + (Vector3(0, 0, 0) if target is StaticBody3D else Vector3(0, 1.5, 0))
				input.yaw = Aim.yaw_to(me.global_position, aim)
				var flat: float = Vector2(aim.x - me.global_position.x, aim.z - me.global_position.z).length()
				m.camera.pitch = clampf(atan2(aim.y - me.global_position.y - 1.9, flat), -1.0, 1.0)
	if me != null and Vector2(me.position.x, me.position.z).length() > 9.0 and input.move != Vector2(0, 1):
		# Drift back towards the middle so the fight stays in view.
		var local: Vector3 = Basis(Vector3.UP, -input.yaw) * (-me.position * Vector3(1, 0, 1)).normalized()
		input.move = Vector2(local.x, -local.z)
	if me != null and m.city.boss.active and m.city.boss.vents_open():
		# Run round to the back where the vents are.
		var b: Node3D = m.city.boss
		var behind: Vector3 = b.global_position + Basis(Vector3.UP, b.yaw) * Vector3(0, 0, 7.0) - me.global_position
		behind.y = 0.0
		if behind.length() > 1.5:
			var local: Vector3 = Basis(Vector3.UP, -input.yaw) * behind.normalized()
			input.move = Vector2(local.x, -local.z)
	if not m.city.boss.active:
		m.set_meta("boss_t", 0.0)
	if m.multiplayer.is_server() and m.city.boss.active:
		# The bots cannot beat the boss alone: after 75 s the host finishes it
		# (F9) so a recorded run still reaches liberation and the photocard.
		m.set_meta("boss_t", float(m.get_meta("boss_t", 0.0)) + 1.0 / Engine.physics_ticks_per_second)
		if m.get_meta("boss_t") > 75.0:
			print("BOT: F9 finishes the boss at %d HP" % int(m.city.boss.hp))
			preload("res://run/host_actions.gd").debug_clear(m)
	if me != null and m.session.phase == "intermission":
		_shop(m, me, input, time)
	m.camera.yaw = input.yaw
	if m.city.boss.active:
		input.pitch = m.camera.pitch
	else:
		input.pitch = -0.05
		m.camera.pitch = input.pitch
	return input


## Between waves: walk to the Quartermaster, buy what we can afford, ready up.
static func _shop(m: Node, me: Node3D, input: PlayerInput, time: float) -> void:
	var roo_price: int = int(m.city.allies.stats.get("price", 90))
	var want_roo: bool = not m.city.allies.has_roo(me.peer_id) and me.cash >= roo_price
	var to: Vector3 = (m.city.allies.keeper_pos if want_roo else m.economy.shop_pos) - me.position
	to.y = 0.0
	input.fire = false
	input.interact = false
	if to.length() > 2.0:
		input.yaw = atan2(-to.x, -to.z)
		input.move = Vector2(0, 1)
		return
	input.move = Vector2.ZERO
	if want_roo:
		m.city.allies.request_roo.rpc_id(1)
		return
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
	if m.city.boss.active:
		parts.append("boss=%d" % int(m.city.boss.hp))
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
