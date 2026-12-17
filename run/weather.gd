extends Node3D
## Weather that acts on the field (M6). Sydney's heatwave lives in
## combat/heat.gd (it acts on guns); here are:
## - Typhoon (Tokyo): gusts every gust_every s push everyone one way for
##   gust_seconds at gust_push m/s. The HUD shows the direction first.
## - Thunderstorm (Washington): every strike_every s lightning picks a
##   standing player, marks the ground for strike_warn s, then hits
##   everyone (players and enemies) within strike_radius.
## Host-authoritative; clients draw from snapshots.

const SeededRng := preload("res://core/rng.gd")

var cfg: Dictionary = {}
var gust_dir: Vector3 = Vector3.ZERO  # non-zero while a gust blows or is about to
var gust_t: float = 0.0  # < 0: warning (seconds until it blows); > 0: blowing
var strike_pos: Vector3 = Vector3.ZERO
var strike_t: float = -1.0  # counts down the warning; -1 when idle
var damage_player: Callable  # (peer, amount)
var _clock: float = 0.0
var _rng: SeededRng
var _ring: MeshInstance3D
var _bolt: MeshInstance3D
var _bolt_t: float = 0.0


func setup(p_cfg: Dictionary, seed: int) -> void:
	cfg = p_cfg
	_rng = SeededRng.new(seed).fork("weather")
	_clock = 0.0
	gust_t = 0.0
	gust_dir = Vector3.ZERO
	strike_t = -1.0
	if _ring == null:
		_ring = _mesh(TorusMesh.new(), Color(1.0, 0.95, 0.4, 0.6))
		_bolt = _mesh(CylinderMesh.new(), Color(0.9, 0.95, 1.0, 0.9))
		(_bolt.mesh as CylinderMesh).top_radius = 0.25
		(_bolt.mesh as CylinderMesh).bottom_radius = 0.4
		(_bolt.mesh as CylinderMesh).height = 40.0


func kind() -> String:
	if cfg.has("gust_every"):
		return "typhoon"
	if cfg.has("strike_every"):
		return "thunderstorm"
	return ""


## Host: only during waves.
func host_step(delta: float, standing: Array, enemies: Node) -> void:
	match kind():
		"typhoon":
			_typhoon(delta, standing)
		"thunderstorm":
			_storm(delta, standing, enemies)


func _typhoon(delta: float, standing: Array) -> void:
	if gust_t > 0.0:
		gust_t -= delta
		for p: CharacterBody3D in standing:
			p.move_and_collide(gust_dir * float(cfg.get("gust_push", 5.0)) * delta)
		if gust_t <= 0.0:
			gust_t = 0.0
			gust_dir = Vector3.ZERO
		return
	if gust_t < 0.0:
		gust_t = minf(gust_t + delta, 0.0)
		if gust_t == 0.0:
			gust_t = float(cfg.get("gust_seconds", 3.0))
		return
	_clock += delta
	if _clock >= float(cfg.get("gust_every", 12.0)):
		_clock = 0.0
		var a: float = _rng.randf() * TAU
		gust_dir = Vector3(cos(a), 0, sin(a))
		gust_t = -float(cfg.get("gust_warn", 1.5))


func _storm(delta: float, standing: Array, enemies: Node) -> void:
	if strike_t >= 0.0:
		strike_t -= delta
		if strike_t < 0.0:
			strike_t = -1.0
			_bolt_t = 0.3
			var r: float = float(cfg.get("strike_radius", 3.5))
			var dmg: float = float(cfg.get("strike_damage", 25))
			for p: Node3D in standing:
				if _flat(p.global_position, strike_pos) <= r and damage_player.is_valid():
					damage_player.call(p.peer_id, dmg)
			if enemies != null:
				for e: Node3D in enemies.get_children():
					if e.get("active") == true and _flat(e.global_position, strike_pos) <= r:
						enemies.hit(e, dmg * 2.0, 0)
		return
	_clock += delta
	if _clock >= float(cfg.get("strike_every", 9.0)) and not standing.is_empty():
		_clock = 0.0
		var p: Node3D = standing[_rng.randi_range(0, standing.size() - 1)]
		strike_pos = p.global_position
		strike_t = float(cfg.get("strike_warn", 1.6))


func clear() -> void:
	gust_t = 0.0
	gust_dir = Vector3.ZERO
	strike_t = -1.0
	_clock = 0.0


func encode() -> Array:
	return [gust_dir, gust_t, strike_pos, strike_t]


func apply_snapshot(s: Array) -> void:
	if s.size() != 4 or not s[0] is Vector3 or not s[2] is Vector3:
		return
	gust_dir = s[0]
	gust_t = float(s[1])
	strike_pos = s[2]
	if strike_t >= 0.0 and float(s[3]) < 0.0:
		_bolt_t = 0.3
	strike_t = float(s[3])


## For the HUD: a line about the weather right now, or "".
func status() -> String:
	if gust_t < 0.0:
		return "GUST INCOMING %s" % _arrow()
	if gust_t > 0.0:
		return "TYPHOON GUST %s" % _arrow()
	if strike_t >= 0.0:
		return "LIGHTNING! Get off the yellow ring"
	return ""


func _arrow() -> String:
	return ["→", "↘", "↓", "↙", "←", "↖", "↑", "↗"][int(round(atan2(gust_dir.z, gust_dir.x) / (PI / 4.0))) % 8]


func _process(delta: float) -> void:
	if _ring == null:
		return
	_ring.visible = strike_t >= 0.0
	if _ring.visible:
		var r: float = float(cfg.get("strike_radius", 3.5))
		var tm: TorusMesh = _ring.mesh
		tm.outer_radius = r
		tm.inner_radius = r - 0.25
		_ring.global_position = strike_pos + Vector3(0, 0.1, 0)
	_bolt_t = maxf(0.0, _bolt_t - delta)
	_bolt.visible = _bolt_t > 0.0
	_bolt.global_position = strike_pos + Vector3(0, 20, 0)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _mesh(mesh: PrimitiveMesh, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = c
	mesh.material = mat
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi
