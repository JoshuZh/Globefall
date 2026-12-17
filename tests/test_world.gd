extends "res://tests/test_case.gd"
## M5A: the big layered map, the spawn director, enemy awareness
## (patrol / alert / shout / give up), crouch and slide, muzzle shots.

const SyncTest := preload("res://tests/test_sync.gd")
const Director := preload("res://run/director.gd")
const Brain := preload("res://actors/enemy_brain.gd")
const HostActions := preload("res://run/host_actions.gd")
const Aim := preload("res://combat/aim.gd")
const OLD_ARENA_AREA: float = 40.0 * 40.0  # the M3-M5 arena's playable square

var _s: RefCounted


func _env() -> RefCounted:
	_s = SyncTest.new()
	_s.tree = tree
	return _s


func _finish() -> void:
	failures.append_array(_s.failures)
	await _s._teardown()


## Host match with the waves paused (no spawns of its own).
func _quiet_host() -> Node:
	var host: Node = _s._host_match()
	host.session._set_phase("intermission", 9999.0)
	await _s._frames(3)
	return host


func test_map_is_big_layered_and_reachable() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = await _quiet_host()
		var nav_mesh: NavigationMesh = host.city.set_scene.get_node("Nav").navigation_mesh
		var verts: PackedVector3Array = nav_mesh.get_vertices()
		var area: float = 0.0
		var by_height: Dictionary = {}
		for i: int in nav_mesh.get_polygon_count():
			var poly: PackedInt32Array = nav_mesh.get_polygon(i)
			var a: float = 0.0
			for k: int in range(1, poly.size() - 1):
				a += (verts[poly[k]] - verts[poly[0]]).cross(verts[poly[k + 1]] - verts[poly[0]]).length() * 0.5
			area += a
			var h: int = roundi(verts[poly[0]].y)
			by_height[h] = float(by_height.get(h, 0.0)) + a
		check(area >= OLD_ARENA_AREA * 4.0, "walkable area %.0f m2 is under 4x the old arena" % area)
		var layers: Array = by_height.keys().filter(func(h: int) -> bool: return by_height[h] >= 40.0)
		check(layers.size() >= 3, "height layers %s" % str(layers))
		var nav: RID = host.get_world_3d().navigation_map
		var home: Vector3 = host.city.player_spawn(0)
		var spots: Array = host.city.layout["spawn_points"].map(func(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2]))
		spots.append(host.city.set_scene.get_node("BossSpawn").global_position)
		spots.append(host.economy.shop_pos)
		spots.append(host.city.allies.keeper_pos)
		for p: Vector3 in spots + host.city.civilians.spots:
			check(Director.reachable(nav, Director.snap(nav, p), home), "cannot walk from the spawn to %s" % str(p))
	await _finish()


func test_director_never_spawns_in_safe_zone_or_close() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = await _quiet_host()
		var nav: RID = host.get_world_3d().navigation_map
		var cfg: Dictionary = host.session.waves["director"]
		var rng := SeededRng.new(7)
		var in_band: int = 0
		var rolls: int = 300
		for i: int in rolls:
			var players: Array = []
			for k: int in 1 + i % 3:
				var a: Array = host.city.layout["spawn_points"][rng.randi_range(0, 15)]
				players.append(Vector3(a[0], a[1], a[2]))
			if i % 4 == 0:
				players[0] = host.city.player_spawn(0)  # someone at the safe zone
			var p: Vector3 = Director.pick(rng, players, host.city, nav, cfg)
			check(not host.city.in_safe_zone(p), "spawned in the safe zone at %s" % str(p))
			var gap: float = Director._gap(p, players)
			check(gap >= float(cfg["min_gap"]) - 0.01, "spawned %.1f m from a player" % gap)
			if gap <= float(cfg["far"]) + 1.0:
				in_band += 1
		check(in_band >= rolls * 0.9, "only %d of %d groups spawned near a player" % [in_band, rolls])
	await _finish()


func test_enemy_patrols_then_alerts_shouts_and_gives_up() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = await _quiet_host()
		var me: Node3D = s._player(host, 1)
		var cp: Node3D = s._player(host, s._client_net.my_id())
		cp.position = host.city.player_spawn(1)
		var saved: Dictionary = Brain.cfg.duplicate()
		Brain.cfg["relentless"] = false  # the old patrol / give-up rules (waves use relentless)
		Brain.cfg["hunt_after"] = 45.0
		var home := Vector3(-40, 0.1, 32)
		var e: Node = host.enemies.spawn("grunt", "", home, 9999.0)
		var friend: Node = host.enemies.spawn("grunt", "", home + Vector3(8, 0, 0), 9999.0)
		await s._wait(func() -> bool: return false, 150)  # 2.5 s, player 25+ m away at the spawn
		check(e.state == e.State.PATROL or e.state == e.State.IDLE, "not patrolling (state %d)" % e.state)
		check(e.global_position.distance_to(home) < float(Brain.cfg["patrol_radius"]) + 2.0, "wandered off its patrol")
		# Step into view, in front of it.
		e.yaw = 0.0
		me.position = e.global_position + Vector3(0, 0, -10)
		check(await s._wait(func() -> bool: return e.state == e.State.ALERT or e.state == e.State.CHASE, 60), "did not notice a player 10 m in front")
		check(friend.state != friend.State.PATROL and friend.state != friend.State.IDLE, "friend 8 m away was not called in")
		# Run far away: it searches, then gives up and goes home.
		me.position = host.city.player_spawn(0)
		var gave_up: bool = await s._wait(func() -> bool: return e.state == e.State.PATROL or e.state == e.State.IDLE, 60 * 14)
		check(gave_up, "never gave up the chase (state %d)" % e.state)
		Brain.cfg.merge(saved, true)
	await _finish()


func test_relentless_enemies_hunt_you_down() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = await _quiet_host()
		var me: Node3D = s._player(host, 1)
		var cp: Node3D = s._player(host, s._client_net.my_id())
		cp.position = me.position
		check(bool(Brain.cfg["relentless"]), "waves are not relentless")
		var e: Node = host.enemies.spawn("grunt", "", Vector3(-40, 0.1, 32), 9999.0)
		var start: float = e.global_position.distance_to(me.global_position)
		var came: bool = await s._wait(func() -> bool: return e.state == e.State.CHASE or e.state == e.State.SEARCH, 60 * 6)
		check(came, "an unaware enemy never came looking (state %d)" % e.state)
		await s._wait(func() -> bool: return false, 60 * 4)
		check(e.global_position.distance_to(me.global_position) < start - 5.0, "it did not travel towards the player")
	await _finish()


func test_gunshots_alert_and_crouching_hides() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = await _quiet_host()
		var me: Node3D = s._player(host, 1)
		me.position = Vector3(-40, 0.1, 22)
		await s._frames(2)
		var e: Node = host.enemies.spawn("grunt", "", Vector3(-40, 0.1, 44), 9999.0)
		e.yaw = 0.0  # facing -Z, towards the player 22 m away
		var space: PhysicsDirectSpaceState3D = host.get_world_3d().direct_space_state
		check(Brain.look(e, [me], space) == me, "standing player 22 m ahead not seen")
		me.crouching = true
		check(Brain.look(e, [me], space) == null, "crouching player 22 m ahead was seen")
		me.crouching = false
		e.yaw = PI  # facing away
		check(Brain.look(e, [me], space) == null, "saw a player behind it")
		e._set_state(e.State.IDLE)
		host.enemies.noise(me.global_position, me)
		check(e.state == e.State.ALERT, "a gunshot 22 m away did not alert it")
	await _finish()


func test_slide_and_crouch_sync() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = await _quiet_host()
		var client: Node = s._client_match()
		var cid: int = s._client_net.my_id()
		var hp: Node3D = s._player(host, cid)
		var run := PlayerInput.new()
		run.move = Vector2(0, 1)
		run.sprint = true
		client.input_override = run
		await s._frames(30)
		var slide := PlayerInput.new()
		slide.move = Vector2(0, 1)
		slide.sprint = true
		slide.crouch = true
		client.input_override = slide
		check(await s._wait(func() -> bool: return hp.sliding, 30), "no slide on the host")
		var flat := Vector2(hp.velocity.x, hp.velocity.z).length()
		check(flat > hp.speed * hp.sprint_multiplier * 1.1, "slide %.1f m/s is not faster than a sprint" % flat)
		var cp: Node3D = s._player(client, cid)
		check(await s._wait(func() -> bool: return cp.sliding), "client never saw the slide")
		check(await s._wait(func() -> bool: return not hp.sliding and hp.crouching, 90), "slide did not end in a crouch")
		check_near(hp._shape.shape.height, 1.1, 0.01, "crouch hitbox")
		check(await s._wait(func() -> bool: return cp.crouching), "client never saw the crouch")
		client.input_override = PlayerInput.new()
		check(await s._wait(func() -> bool: return not hp.crouching), "did not stand up")
		check_near(hp._shape.shape.height, 1.8, 0.01, "standing hitbox")
	await _finish()


func test_shots_leave_the_gun_barrel() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = await _quiet_host()
		var me: Node3D = s._player(host, 1)
		var segs: Array = HostActions.fire(host, me, host._pistols[1], SeededRng.new(1))
		var from: Vector3 = segs[0][0]
		check(from.distance_to(me.global_position + Aim.EYE) > 0.4, "shot still starts at the head")
		var arm: Node3D = me.get_node("Model").find_child("arm_R", true, false)
		check_near(from.distance_to(arm.global_position), 1.0, 0.35, "muzzle distance from the shoulder")
	await _finish()


func test_boss_stays_in_its_area() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = await _quiet_host()
		var boss: Node = host.city.boss
		boss.activate(host.city.zone_centre("boss_area") + Vector3(0, 0.3, 0), 100.0)
		boss.global_position = host.city.zone_centre("boss_area") + Vector3(0, 0.3, 60)
		boss.step(0.016, host.session.standing_players())
		var off: Vector3 = boss.global_position - host.city.zone_centre("boss_area")
		check(Vector2(off.x, off.z).length() <= boss.arena_radius + 0.1, "boss left its area")
		check(boss.get_node("CamBlock").collision_layer == 8, "camera blocker off while the boss is out")
		boss.deactivate()
	await _finish()


func test_shooter_takes_cover_when_hit() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = await _quiet_host()
		var me: Node3D = s._player(host, 1)
		me.position = Vector3(-20, 0.1, -20)  # the shooter is just past the corner of The Rocks
		await s._frames(3)
		var e: Node = host.enemies.spawn("shooter", "", Vector3(-29, 0.1, 19), 9999.0)
		e.yaw = 0.0
		e.target = me
		e._set_state(e.State.CHASE)
		var space: PhysicsDirectSpaceState3D = host.get_world_3d().direct_space_state
		host.enemies.hit(e, 5.0, 1)
		check(e.cover_t > 0.0, "a hit shooter did not want cover")
		check(await s._wait(func() -> bool: return e.cover_at != Vector3.INF and e._flat_distance(e.cover_at) < 1.2, 60 * 4), "never reached cover (at %s)" % str(e.cover_at))
		check(not Brain.line_of_sight(space, e.global_position + Vector3(0, 1.2, 0), me.global_position + Vector3(0, 1.5, 0)), "the player can still see it in cover")
		check(await s._wait(func() -> bool: return e.cover_t <= 0.0, 60 * 4), "stayed in cover forever")
		var g: Node = host.enemies.spawn("grunt", "", Vector3(-25, 0.1, 22), 9999.0)
		g.target = me
		host.enemies.hit(g, 5.0, 1)
		check(g.cover_t <= 0.0, "grunts do not take cover")
	await _finish()


func test_grunts_lunge_and_brutes_send_a_ring() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = await _quiet_host()
		var me: Node3D = s._player(host, 1)
		var cp: Node3D = s._player(host, s._client_net.my_id())
		cp.position = me.position + Vector3(0, 0, 40)
		var e: Node = host.enemies.spawn("grunt", "", me.global_position + Vector3(0, 0, -6), 9999.0)
		e.lunge_cd = 0.0
		e.alert(me)
		check(await s._wait(func() -> bool: return e.attack_kind == "lunge" and e.state == e.State.WINDUP, 90), "a grunt 6 m away did not wind up a lunge")
		var hp0: float = me.hp
		check(await s._wait(func() -> bool: return me.hp < hp0, 90), "the lunge never hit")
		host.enemies.clear()
		var b: Node = host.enemies.spawn("brute", "", me.global_position + Vector3(0, 0, -2.5), 9999.0)
		b.alert(me)
		check(await s._wait(func() -> bool: return b.state == b.State.RECOVER and b.wave_hit != null, 180), "the brute never slammed")
		check(b.wave_hit != null, "no ring after the slam")
	await _finish()
