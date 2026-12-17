extends "res://tests/test_case.gd"
## Wave set in co-op: host + client over ENet loopback (see test_sync.gd).
## Enemy damage, downed / revive, bleed-out, wipes and XP all stay in sync.

const SyncTest := preload("res://tests/test_sync.gd")

var _s: RefCounted


func _env() -> RefCounted:
	_s = SyncTest.new()
	_s.tree = tree
	return _s


func _finish() -> void:
	failures.append_array(_s.failures)
	await _s._teardown()


func test_enemy_hits_downed_and_revive() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var cid: int = s._client_net.my_id()
		var victim: Node3D = s._player(host, cid)
		var helper: Node3D = s._player(host, 1)
		host.session.timer = 999.0  # hold the intermission: only our enemy
		var grunt: Node3D = host.enemies.spawn("grunt", "", victim.position + Vector3(0, 0.1, -1.2), 9999.0)
		check(await s._wait(func() -> bool: return victim.hp < victim.max_hp), "grunt never hit the client")
		check_eq(int(victim.max_hp - victim.hp) % 10, 0, "grunt damage not 10s:")
		victim.take_damage(9999.0)
		host.enemies.clear()
		check(victim.downed, "client not downed at 0 HP")
		var cv: Node3D = s._player(s._client_match(), cid)
		check(await s._wait(func() -> bool: return cv.downed), "client does not see itself downed")
		# Host walks over and holds E for 4 s.
		helper.position = victim.position + Vector3(1.0, 0, 0)
		var hold := PlayerInput.new()
		hold.interact = true
		host.input_override = hold
		host.session.phase = "active"
		host.session.markers.append({"type": "grunt", "elite": "", "pos": Vector3(30, 0.1, 30), "t": -999.0})
		await s._frames(int(60 * 2.0))
		check(victim.downed and victim.revive > 1.5, "revive not progressing (%.2f)" % victim.revive)
		check(await s._wait(func() -> bool: return not victim.downed), "not revived after 4 s")
		check_near(victim.hp, victim.max_hp * 0.5, 0.01, "revived HP")
		check(await s._wait(func() -> bool: return not cv.downed and absf(cv.hp - victim.hp) < 0.01), "client did not see the revive")
	await _finish()


func test_bleed_out_then_back_next_wave() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var victim: Node3D = s._player(host, s._client_net.my_id())
		var session: Node = host.session
		session.phase = "active"
		session.markers.append({"type": "grunt", "elite": "", "pos": Vector3(30, 0.1, 30), "t": -999.0})
		victim.take_damage(9999.0)
		victim.bleed = 19.9
		check(await s._wait(func() -> bool: return victim.dead), "did not bleed out")
		check(session.phase == "active", "one player bled out but wave ended")
		session.markers.clear()
		host.enemies.clear()
		check(await s._wait(func() -> bool: return session.phase == "intermission"), "wave did not clear")
		check(not victim.dead and victim.hp == victim.max_hp, "bled-out player not back for next wave")
		check_eq(session.wave_index, 1, "wave index after clear")
	await _finish()


func test_team_wipe_uses_second_wind_then_ends_run() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var session: Node = host.session
		for wipe: int in 3:
			session.phase = "active"
			session.markers.append({"type": "grunt", "elite": "", "pos": Vector3(30, 0.1, 30), "t": -999.0})
			for p: Node in host.players.get_children():
				p.take_damage(9999.0)
			await s._frames(3)
		check_eq(session.second_winds, 0, "second winds left")
		check_eq(session.phase, "run_over", "third wipe did not end the run")
		var cs: Node = s._client_match().session
		check(await s._wait(func() -> bool: return cs.phase == "run_over" and cs.second_winds == 0), "client did not see run over")
		session.timer = 0.0
		check(await s._wait(func() -> bool: return session.phase == "intermission" and session.second_winds == 2), "run did not reset")
	await _finish()


func test_kill_gives_shared_xp_synced() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		host.session.timer = 999.0
		var e: Node = host.enemies.spawn("brute", "armoured", Vector3(0, 0.1, -12), 10.0)
		host.enemies.hit(e, 50.0)
		var cid: int = s._client_net.my_id()
		for id: int in [1, cid]:
			check_near(s._player(host, id).xp, 40.0, 0.01, "brute elite XP (20 x2) for %d" % id)
		var cv: Node3D = s._player(s._client_match(), cid)
		check(await s._wait(func() -> bool: return absf(cv.xp - 40.0) < 0.01), "client XP not synced")
		check_eq(host.enemies.live_count(), 0, "dead enemy still live")
		check(await s._wait(func() -> bool: return s._client_match().enemies.live_count() == 0), "client still shows dead enemy")
	await _finish()


func test_shooter_projectile_is_dodgeable_and_hits() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		host.session.timer = 999.0
		var target: Node3D = s._player(host, 1)
		var hp0: float = target.hp
		host.projectiles.fire(target.position + Vector3(0, 1.0, -10), target.position + Vector3(0, 0.9, 0), 14.0, 8.0)
		check(await s._wait(func() -> bool: return s._client_match().projectiles.count() == 1), "client never saw the projectile")
		check(await s._wait(func() -> bool: return target.hp < hp0), "projectile never hit")
		check_near(hp0 - target.hp, 8.0, 0.01, "projectile damage")
		check(await s._wait(func() -> bool: return s._client_match().projectiles.count() == 0), "client projectile not removed")
	await _finish()
