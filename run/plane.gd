extends Node3D
## The plane hub (M6A): the team walks around it between cities. It holds
## the hull (0-100), the map table and two repair stations: hold E at one
## to repair with cash (1 per point) or for free (Doom +2% per 25 points).
## At 0 hull the plane makes an emergency landing: Doom +5%, hull back to 30.
## Host-authoritative; hull and repair state go out in snapshots.

const GameData := preload("res://core/game_data.gd")
const MapBuilder := preload("res://run/map_builder.gd")
const Modifiers := preload("res://run/modifiers.gd")
const REACH: float = 2.6

var layout: Dictionary = {}
var rules: Dictionary = {}
var hull: float = 100.0
var landings: int = 0
var notify: Callable  # (peer, text)
var session: Node
var tv: Label3D  # the news TV on the nose wall (M6B)
var _owed: Dictionary = {}  # peer -> part of a cash point not yet paid


func build() -> void:
	rules = GameData.load_json("run.json").get("plane", {})
	var o: Array = GameData.load_json("maps/plane.json").get("origin", [0, 220, 0])
	position = Vector3(o[0], o[1], o[2])
	layout = MapBuilder.build("plane", self)
	tv = Label3D.new()
	tv.position = Vector3(-19.6, 2.8, 0)
	tv.rotation.y = -PI * 0.5
	tv.font_size = 18
	tv.outline_size = 6
	tv.width = 900.0
	tv.autowrap_mode = TextServer.AUTOWRAP_WORD
	tv.modulate = Color(0.75, 0.95, 1.0)
	add_child(tv)
	for l: Dictionary in layout.get("labels", []):
		var label := Label3D.new()
		label.text = l["text"]
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 24
		label.outline_size = 8
		label.position = Vector3(l["pos"][0], l["pos"][1], l["pos"][2])
		add_child(label)


func max_hull() -> float:
	return 100.0 + Modifiers.get_fx("hull_add")


func spot(name: String) -> Vector3:
	var a: Array = layout.get("spots", {}).get(name, [0, 0, 0])
	return to_global(Vector3(a[0], a[1], a[2]))


func spots(name: String) -> Array:
	return (layout.get("spots", {}).get(name, []) as Array).map(func(a: Array) -> Vector3: return to_global(Vector3(a[0], a[1], a[2])))


func spawn_point(index: int) -> Vector3:
	return spot("spawn") + Vector3((index % 2) * 2.0 - 1.0, 0.1, (index / 2) * 2.0 - 1.0)


func contains(p: Vector3) -> bool:
	return p.y > position.y - 30.0


## Host: damage from events and storms.
func damage(amount: float) -> void:
	hull = maxf(0.0, hull - amount)
	if hull <= 0.0:
		landings += 1
		hull = float(rules.get("landing_hull", 30.0))
		if session != null:
			session.doom.add(float(rules.get("landing_doom", 5.0)))
		if notify.is_valid():
			notify.call(0, "EMERGENCY LANDING! Doom +%d%%, hull patched to %d" % [int(rules.get("landing_doom", 5.0)), int(hull)])


## Host, during the globe phase: players holding E at a repair station.
func repair_step(delta: float, players: Node3D, inputs: Dictionary) -> void:
	var rate: float = float(rules.get("repair_per_second", 12.0))
	for p: Node3D in players.get_children():
		var input: PlayerInput = inputs.get(p.peer_id)
		if input == null or not input.interact or hull >= max_hull():
			continue
		var pts: float = minf(rate * delta, max_hull() - hull)
		if p.global_position.distance_to(spot("repair_cash")) <= REACH:
			if p.cash <= 0:
				continue
			hull += pts
			_owed[p.peer_id] = float(_owed.get(p.peer_id, 0.0)) + pts
			while _owed[p.peer_id] >= 1.0 and p.cash > 0:
				p.cash -= 1
				_owed[p.peer_id] -= 1.0
		elif p.global_position.distance_to(spot("repair_free")) <= REACH:
			hull += pts
			session.doom.add(pts * float(rules.get("free_repair_doom_per_point", 0.08)))


func encode() -> Array:
	return [hull, landings]


func apply_snapshot(s: Variant) -> void:
	if s is Array and (s as Array).size() == 2:
		hull = float(s[0])
		landings = int(s[1])
