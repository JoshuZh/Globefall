extends Node3D
## Flight events (M6A, docs/travel.md): 50% chance per leg, seeded, each
## 60-90 s on the plane hub. Host-authoritative; clients draw from snapshots.
## - pirates: sky pirates board on the wings; each one alive costs hull.
## - fire: an engine fire on 2-3 spots; hold E on each to put it out.
##   Every burning spot costs hull.
## - turbulence: secure the loose cargo (hold E on each crate) before the
##   time runs out, or everyone loses some cash.
## - distress: a distress call. Press G to vote for the detour: if most
##   say yes, Doom +3% and a free Supply Crate each.

const HOLD: float = 1.5
const REACH: float = 2.2

var kind: String = ""
var t: float = 0.0
var points: Array = []  # fire or cargo spots in use (global)
var progress: Array = []  # 0..HOLD per spot; >= HOLD means done
var yes: Dictionary = {}  # distress: peer -> true
var cfg: Dictionary = {}
var _nodes: Array[MeshInstance3D] = []
var _labels: Array[Label3D] = []


func start(p_kind: String, p_cfg: Dictionary, plane: Node3D, seconds: float, rng: RefCounted) -> void:
	kind = p_kind
	cfg = p_cfg
	t = seconds
	yes.clear()
	points.clear()
	match kind:
		"fire":
			var all: Array = plane.spots("fires")
			var n: int = rng.randi_range(2, all.size())
			points = all.slice(0, n)
		"turbulence":
			points = plane.spots("cargo")
	progress.clear()
	progress.resize(points.size())
	progress.fill(0.0)


func active() -> bool:
	return kind != ""


## Host. Returns true when the event is over.
func host_step(delta: float, m: Node, inputs: Dictionary) -> bool:
	t -= delta
	match kind:
		"pirates":
			m.run.plane.damage(float(cfg.get("pirate_hull_per_second", 0.6)) * m.enemies.live_count() * delta)
			if m.enemies.live_count() == 0 and t < float(cfg.get("seconds", 60.0)) - 2.0:
				return _end(m, "Pirates repelled!")
		"fire", "turbulence":
			_hold_step(delta, m, inputs)
			if kind == "fire":
				m.run.plane.damage(float(cfg.get("fire_hull_per_second", 1.5)) * _left() * delta)
			if _left() == 0:
				return _end(m, "Fire out!" if kind == "fire" else "Cargo secured!")
		"distress":
			for p: Node in m.players.get_children():
				var input: PlayerInput = inputs.get(p.peer_id)
				if input != null and input.ready:
					yes[p.peer_id] = true
			if yes.size() >= m.players.get_child_count():
				t = minf(t, 0.0)
	if t <= 0.0:
		return _timeout(m)
	return false


func _hold_step(delta: float, m: Node, inputs: Dictionary) -> void:
	for i: int in points.size():
		if progress[i] >= HOLD:
			continue
		for p: Node3D in m.players.get_children():
			var input: PlayerInput = inputs.get(p.peer_id)
			if input != null and input.interact and p.global_position.distance_to(points[i]) <= REACH:
				progress[i] = minf(HOLD, progress[i] + delta)
				break


func _left() -> int:
	return progress.filter(func(v: float) -> bool: return v < HOLD).size()


func _timeout(m: Node) -> bool:
	match kind:
		"pirates":
			m.enemies.clear()
			return _end(m, "The pirates flew off with some scrap")
		"fire":
			m.run.plane.damage(float(cfg.get("fire_timeout_hull", 15.0)))
			return _end(m, "The fire burnt itself out. Hull damaged")
		"turbulence":
			var lost: int = _left()
			for p: Node in m.players.get_children():
				p.cash -= int(p.cash * float(cfg.get("cargo_cash_loss", 0.08)) * lost)
			return _end(m, "%d crates fell out. Everyone lost some cash" % lost if lost > 0 else "Cargo secured!")
		"distress":
			if yes.size() * 2 > m.players.get_child_count():
				m.session.doom.add(float(cfg.get("distress_doom", 3.0)))
				for p: Node in m.players.get_children():
					m.economy.give_crate(p.peer_id)
				return _end(m, "Detour taken: Doom +3%, a Supply Crate each")
			return _end(m, "You flew on past the distress call")
	return _end(m, "")


func _end(m: Node, text: String) -> bool:
	kind = ""
	points.clear()
	progress.clear()
	if text != "":
		for p: Node in m.players.get_children():
			m.economy._notify(p.peer_id, text)
	return true


## For the HUD.
func status(players: int) -> String:
	var s: int = ceili(maxf(t, 0.0))
	match kind:
		"pirates":
			return "SKY PIRATES on the wings! Each one aboard damages the hull (%d s)" % s
		"fire":
			return "ENGINE FIRE! Hold E on each fire (%d left, %d s)" % [_left(), s]
		"turbulence":
			return "TURBULENCE! Hold E on the loose cargo (%d left, %d s)" % [_left(), s]
		"distress":
			return "DISTRESS CALL: press G to detour (+3%% Doom, a crate each). Yes %d/%d (%d s)" % [yes.size(), players, s]
	return ""


func encode() -> Array:
	return [kind, t, points, progress, yes.size()]


func apply_snapshot(s: Variant) -> void:
	if not s is Array or (s as Array).size() != 5:
		return
	kind = str(s[0])
	t = float(s[1])
	points = s[2]
	progress = s[3]
	yes.clear()
	for i: int in int(s[4]):
		yes[-1 - i] = true


func _process(_delta: float) -> void:
	while _nodes.size() < points.size():
		var mi := MeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = mat
		add_child(mi)
		_nodes.append(mi)
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.font_size = 22
		l.outline_size = 8
		add_child(l)
		_labels.append(l)
	for i: int in _nodes.size():
		var on: bool = i < points.size() and progress[i] < HOLD
		_nodes[i].visible = on
		_labels[i].visible = on
		if not on:
			continue
		var fire: bool = kind == "fire"
		if _nodes[i].mesh == null or (_nodes[i].mesh is SphereMesh) != fire:
			_nodes[i].mesh = SphereMesh.new() if fire else BoxMesh.new()
		(_nodes[i].material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.45, 0.1) if fire else Color(0.6, 0.45, 0.3)
		_nodes[i].global_position = points[i] + Vector3(0, 0.6, 0)
		_nodes[i].scale = Vector3.ONE * ((1.2 + sin(Time.get_ticks_msec() / 90.0 + i) * 0.2) if fire else 0.9)
		_labels[i].global_position = points[i] + Vector3(0, 2.0, 0)
		_labels[i].text = "%s\nhold E %d%%" % ["FIRE" if fire else "LOOSE CARGO", int(progress[i] / HOLD * 100.0)]
