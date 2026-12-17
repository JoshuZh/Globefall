extends Node3D
## People to protect during civilian waves (docs/cities.md). Enemies hunt
## them; if nobody is lost, every player earns a free crate. They take no
## damage from players, but an aimed hit costs the shooter (see match.gd).

signal civilian_lost

const Toon := preload("res://core/toon.gd")
const MODELS: Array[String] = ["civilian_worker", "civilian_shopper"]
const SMOOTH: float = 10.0

var max_hp: float = 60.0
var spots: Array[Vector3] = []
var lost: int = 0
var _people: Dictionary = {}  # id -> StaticBody3D
var _next_id: int = 1


func live() -> Array:
	return _people.values().filter(func(c: Node) -> bool: return c.get_meta("hp") > 0.0)


## Host: place `count` people at the city's shelter spots.
func spawn(count: int, hp: float) -> void:
	clear()
	lost = 0
	max_hp = hp
	for i: int in mini(count, spots.size()):
		_make(_next_id, spots[i], hp, false)
		_next_id += 1


func clear() -> void:
	for c: Node in _people.values():
		c.queue_free()
	_people.clear()


## Host: an enemy attack landed on a civilian.
func damage(c: Node, amount: float) -> void:
	if c.get_meta("hp") <= 0.0:
		return
	c.set_meta("hp", maxf(0.0, c.get_meta("hp") - amount))
	if c.get_meta("hp") <= 0.0:
		lost += 1
		c.collision_layer = 0
		civilian_lost.emit()


func encode() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for id: int in _people:
		var c: Node3D = _people[id]
		out.append_array([id, c.position.x, c.position.z, c.get_meta("hp"), max_hp])
	return out


func apply_snapshot(data: PackedFloat32Array) -> void:
	var seen: Dictionary = {}
	for i: int in range(0, data.size() - 4, 5):
		var id: int = int(data[i])
		seen[id] = true
		if not _people.has(id):
			_make(id, Vector3(data[i + 1], 0, data[i + 2]), data[i + 4], true)
		_people[id].set_meta("hp", data[i + 3])
		max_hp = data[i + 4]
	for id: int in _people.keys():
		if not seen.has(id):
			_people[id].queue_free()
			_people.erase(id)


func _make(id: int, pos: Vector3, hp: float, replica: bool) -> void:
	var c := StaticBody3D.new()
	c.name = "C%d" % id
	c.set_meta("civilian", true)
	c.set_meta("hp", hp)
	c.collision_layer = 0 if replica else 4
	c.collision_mask = 0
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.85
	c.add_child(shape)
	var model: Node3D = (load("res://assets/models/%s.glb" % MODELS[id % MODELS.size()]) as PackedScene).instantiate()
	model.name = "Model"
	c.add_child(model)
	Toon.apply(model)
	var label := Label3D.new()
	label.name = "Label"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 2.3
	label.font_size = 28
	label.outline_size = 8
	label.modulate = Color(0.6, 1.0, 0.7)
	c.add_child(label)
	c.position = pos
	c.rotation.y = PI
	add_child(c)
	_people[id] = c


func _process(_delta: float) -> void:
	for c: Node3D in _people.values():
		var hp: float = c.get_meta("hp")
		var model: Node3D = c.get_node("Model")
		model.rotation.x = -1.4 if hp <= 0.0 else 0.0
		model.position.y = 0.3 if hp <= 0.0 else -0.25 + 0.03 * sin(Time.get_ticks_msec() / 120.0 + c.position.x)
		var label: Label3D = c.get_node("Label")
		label.text = "LOST" if hp <= 0.0 else "PROTECT  %d%%" % int(hp / max_hp * 100.0)
		label.modulate = Color(1, 0.4, 0.35) if hp <= 0.0 or hp < max_hp * 0.35 else Color(0.6, 1.0, 0.7)
