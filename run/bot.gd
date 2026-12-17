extends RefCounted
## Debug autopilot (--bot): paths across the map to the nearest enemy or the
## boss, shoots when it has a clear line, slides now and then, revives
## teammates, shops, and prints SYNC lines so two windows can be compared.

const Aim := preload("res://combat/aim.gd")


static func input(m: Node, time: float) -> PlayerInput:
	var input := PlayerInput.new()
	var me: Node3D = m.players.get_node_or_null(str(m.multiplayer.get_unique_id()))
	input.interact = true
	if me == null:
		return input
	var boss: Node3D = m.city.boss
	var target: Node3D = _nearest(me, m.enemies.live_enemies())
	var goal: Vector3 = me.global_position
	var stand_off: float = 11.0
	if boss.active and (target == null or boss.vents_open() or me.global_position.distance_to(boss.global_position) < 25.0):
		var vent: Node3D = boss.get_node_or_null("Vent%d" % (m.multiplayer.get_unique_id() % 2))
		target = (vent if vent != null else boss.get_node("Vent0")) if boss.vents_open() else boss
		# Weak point open: stand off on its side (back or front). Otherwise keep out of the slam strip.
		goal = boss.global_position + Basis(Vector3.UP, boss.yaw) * (Vector3(0, 0, signf(boss.get_node("Vent0").position.z) * 8.0) if boss.vents_open() else Vector3(9.0 * (1 if me.peer_id % 2 == 0 else -1), 0, -2.0))
		stand_off = 1.0
	elif target != null:
		goal = target.global_position
	for p: Node3D in m.players.get_children():
		if p != me and p.downed:
			goal = p.global_position  # go and revive
			stand_off = 0.8
			target = null
	if m.session.phase == "intermission":
		target = null
	var job: Variant = _plane_job(m, me)
	if job != null:
		goal = job
		stand_off = 1.0
		target = null
	input.ready = input.ready or m.run.events.kind == "distress"
	var melee: bool = str(me._stats.get("primary", {}).get("kind", "")) == "melee"
	if melee and target != null:
		stand_off = 1.4  # fists and batons: get close
	var space: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	var aim: Vector3 = Vector3.ZERO
	var can_see: bool = false
	if target != null:
		aim = target.global_position + (Vector3.ZERO if target is StaticBody3D else Vector3(0, 1.2 if target != boss else 1.5, 0))
		can_see = me.global_position.distance_to(aim) < 32.0 and space.intersect_ray(PhysicsRayQueryParameters3D.create(me.global_position + Vector3(0, 1.6, 0), aim, 1)).is_empty()
	var dir: Vector3 = _travel(m, me, goal) if me.global_position.distance_to(goal) > stand_off and not (can_see and target != boss and me.global_position.distance_to(goal) < (2.0 if melee else 12.0)) else Vector3.ZERO
	if can_see:
		input.yaw = Aim.yaw_to(me.global_position, aim)
		var flat: float = Vector2(aim.x - me.global_position.x, aim.z - me.global_position.z).length()
		m.camera.pitch = clampf(atan2(aim.y - me.global_position.y - 1.9, flat), -1.0, 1.0)
		input.fire = (me.heat < 85.0 or fmod(time, 1.0) < 0.3) and (not melee or me.global_position.distance_to(aim) < 3.5)  # ease off before the gun jams
	elif dir != Vector3.ZERO:
		input.yaw = atan2(-dir.x, -dir.z)
		m.camera.pitch = -0.05
	var local: Vector3 = Basis(Vector3.UP, -input.yaw) * dir
	input.move = Vector2(local.x, -local.z)
	input.sprint = dir != Vector3.ZERO and not can_see
	input.crouch = input.sprint and fmod(time + me.peer_id % 7, 6.0) < 0.5  # a slide now and then
	input.secondary = can_see and me.global_position.distance_to(aim) < (4.0 if melee else 15.0) and fmod(time, 0.6) < 0.3  # parcel bombs, slams
	input.special = input.sprint and fmod(time, 10.0) < 0.3
	input.dodge = can_see and fmod(time + me.peer_id % 5, 7.0) < 0.1
	_finish_boss(m)
	if m.session.phase == "globe" and m.session.timer < 17.0 and not m.run.votes.has(m.multiplayer.get_unique_id()) and not m.run.options.is_empty() and fmod(time, 1.0) < 0.05:
		m.run.request_vote.rpc_id(1, m.run.options[m.multiplayer.get_unique_id() % m.run.options.size()])
		if not m.run.rules.offers.is_empty():
			m.run.request_order.rpc_id(1, m.run.rules.offers[m.multiplayer.get_unique_id() % m.run.rules.offers.size()])
	if m.session.phase == "intermission":
		_shop(m, me, input, time)
	_ride(m, me, input, time)  # after the shop, so it wins in the break after wave 1
	m.camera.yaw = input.yaw
	input.pitch = m.camera.pitch
	return input


## On the plane: put out fires, strap cargo, else patch the hull.
## The break after wave 1, in a city with a vehicle: get in, the driver
## circles, and everyone gets out when the wave starts (exercises 6D sync).
static func _ride(m: Node, me: Node3D, input: PlayerInput, time: float) -> void:
	var v: Node3D = m.city.vehicle
	if v == null or v.broken or m.session.wave_index != 1:
		return
	var want_in: bool = m.session.phase == "intermission" and m.session.timer > 8.0
	if want_in:
		input.ready = false  # take the ute for a spin before wave 2
	if want_in != me.riding:
		input.interact = fmod(time, 0.5) < 0.25  # E as presses, not held
		if not me.riding:
			var d: Vector3 = v.global_position - me.global_position
			d.y = 0.0
			input.yaw = atan2(-d.x, -d.z)
			input.move = Vector2(0, 1) if d.length() > 2.5 else Vector2.ZERO
	elif me.riding:
		input.interact = false
		input.move = Vector2(0.6, 1.0) if v.seat_of(me.peer_id) == 0 else Vector2.ZERO
		input.fire = false


static func _plane_job(m: Node, me: Node3D) -> Variant:
	var ev: Node = m.run.events
	if ev.kind == "fire" or ev.kind == "turbulence":
		var best: Variant = null
		for i: int in ev.points.size():
			if ev.progress[i] < ev.HOLD and (best == null or me.global_position.distance_to(ev.points[i]) < me.global_position.distance_to(best)):
				best = ev.points[i]
		return best
	if m.session.phase == "globe" and m.run.plane.hull < 100.0:
		return m.run.plane.spot("repair_free")
	return null


## Flat direction along the navigation mesh (re-pathed twice a second).
static func _travel(m: Node, me: Node3D, goal: Vector3) -> Vector3:
	var nav: RID = m.get_world_3d().navigation_map
	var path: PackedVector3Array = m.get_meta("bot_path", PackedVector3Array())
	if float(m.get_meta("bot_repath", 0.0)) <= Time.get_ticks_msec() / 1000.0 or (path.size() > 0 and path[path.size() - 1].distance_to(goal) > 2.0):
		m.set_meta("bot_repath", Time.get_ticks_msec() / 1000.0 + 0.5)
		path = NavigationServer3D.map_get_path(nav, me.global_position, goal, true) if NavigationServer3D.map_get_iteration_id(nav) > 0 else PackedVector3Array([goal])
		m.set_meta("bot_path", path)
	for c: Vector3 in path:
		var to := Vector3(c.x - me.global_position.x, 0, c.z - me.global_position.z)
		if to.length() > 0.8:
			return to.normalized()
	var last := Vector3(goal.x - me.global_position.x, 0, goal.z - me.global_position.z)
	return last.normalized() if last.length() > 0.5 else Vector3.ZERO


## The bots cannot always beat the boss: after 60 s the host finishes it
## (F9) so a recorded run still reaches liberation and the photocard.
static func _finish_boss(m: Node) -> void:
	if not m.city.boss.active:
		m.set_meta("boss_t", 0.0)
		return
	if not m.multiplayer.is_server():
		return
	m.set_meta("boss_t", float(m.get_meta("boss_t", 0.0)) + 1.0 / Engine.physics_ticks_per_second)
	if m.get_meta("boss_t") > 60.0:
		print("BOT: F9 finishes the boss at %d HP" % int(m.city.boss.hp))
		preload("res://run/host_actions.gd").debug_clear(m)


## Between waves: walk to the Quartermaster, buy what we can afford, ready up.
static func _shop(m: Node, me: Node3D, input: PlayerInput, time: float) -> void:
	var roo_price: int = int(m.city.allies.stats.get("price", 90))
	var want_roo: bool = not m.city.allies.has_roo(me.peer_id) and me.cash >= roo_price
	var spot: Vector3 = m.city.allies.keeper_pos if want_roo else m.economy.shop_pos
	input.fire = false
	input.interact = false
	if Vector2(spot.x - me.position.x, spot.z - me.position.z).length() > 2.0:
		var dir: Vector3 = _travel(m, me, spot)
		input.yaw = atan2(-dir.x, -dir.z) if dir != Vector3.ZERO else input.yaw
		input.move = Vector2(0, 1)
		input.sprint = true
		input.crouch = false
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
	var ai: Array = [0, 0, 0]
	for e: Node in m.enemies.live_enemies():
		ai[0 if e.state >= 3 and e.state != 5 and e.state != 6 else (1 if e.state == 5 or e.state == 6 else 2)] += 1
	parts.append("ai=calm%d/alert%d/fight%d fps%d" % [ai[0], ai[1], ai[2], Engine.get_frames_per_second()])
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
