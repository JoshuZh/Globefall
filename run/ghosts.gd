extends Node3D
## Ghost markers (M6, docs/design.md 9): a player who bleeds out leaves a
## ghost holding 25% of their cash and current-level XP. Walking into your
## own ghost in the same city gives half of it back. Host-authoritative;
## clients draw the ghosts from snapshots.

const GameData := preload("res://core/game_data.gd")
const COLOR: Color = Color(0.55, 0.8, 1.0, 0.45)

var rules: Dictionary = {}
var notify: Callable  # (peer, text): a toast for the owner
var _ghosts: Array = []  # {owner, pos, cash, xp}
var _nodes: Array[Node3D] = []


func _ready() -> void:
	rules = GameData.load_json("rules.json").get("death", {})


func drop(p: Node3D) -> void:
	var share: float = float(rules.get("ghost_share", 0.25))
	var cash: int = int(floor(p.cash * share))
	var xp: float = p.progression.xp * share if p.progression != null else 0.0
	p.cash -= cash
	if p.progression != null:
		p.progression.xp -= xp
		p.xp = p.progression.xp
	_ghosts.append({"owner": p.peer_id, "pos": p.global_position, "cash": cash, "xp": xp})


## Host: owners standing in their ghost take half of it back.
func step(players: Node3D) -> void:
	var r: float = float(rules.get("ghost_radius", 1.8))
	for g: Dictionary in _ghosts.duplicate():
		var p: Node3D = players.get_node_or_null(str(g["owner"]))
		if p == null or not p.is_standing() or p.global_position.distance_to(g["pos"]) > r:
			continue
		var back: float = float(rules.get("ghost_recover", 0.5))
		p.cash += int(round(g["cash"] * back))
		p.add_xp(g["xp"] * back)
		_ghosts.erase(g)
		if notify.is_valid():
			notify.call(p.peer_id, "Ghost recovered: +$%d" % int(round(g["cash"] * back)))


func count() -> int:
	return _ghosts.size()


func clear() -> void:
	_ghosts.clear()
	_draw()


func encode() -> Array:
	var out: Array = []
	for g: Dictionary in _ghosts:
		out.append([g["owner"], g["pos"], g["cash"]])
	return out


func apply_snapshot(data: Array) -> void:
	_ghosts.clear()
	for e: Variant in data:
		if e is Array and e.size() == 3 and e[1] is Vector3:
			_ghosts.append({"owner": int(e[0]), "pos": e[1], "cash": int(e[2]), "xp": 0.0})


func _process(_delta: float) -> void:
	_draw()


func _draw() -> void:
	while _nodes.size() < _ghosts.size():
		_nodes.append(_make())
	for i: int in _nodes.size():
		var on: bool = i < _ghosts.size()
		_nodes[i].visible = on
		if on:
			var g: Dictionary = _ghosts[i]
			_nodes[i].global_position = g["pos"] + Vector3(0, 0.2 + sin(Time.get_ticks_msec() / 400.0 + i) * 0.15, 0)
			(_nodes[i].get_node("Label") as Label3D).text = "GHOST\n$%d inside" % g["cash"]


func _make() -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.4
	cap.height = 1.6
	body.mesh = cap
	body.position.y = 0.9
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLOR
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	body.material_override = mat
	root.add_child(body)
	var label := Label3D.new()
	label.name = "Label"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 2.3
	label.modulate = Color(0.7, 0.9, 1.0)
	label.outline_size = 8
	root.add_child(label)
	add_child(root)
	return root
