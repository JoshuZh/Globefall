extends Node3D
## Destructible landmarks (M6B, docs/cities.md): three per city, listed in
## data/maps/<city>.json "landmarks". Each has a marked support (orange
## glow): shoot it out and the landmark topples the way it leans, hitting
## every enemy and the ruler where it lands for heavy damage, once. Each
## fallen landmark lowers the city's photocard one grade. No live physics:
## the host flips a flag and every peer plays the same fall.

const Toon := preload("res://core/toon.gd")
const FALL_TIME: float = 0.9
const GRADES: String = "SABC"

var list: Array = []  # layout entries
var hp: Array = []  # support HP left
var broken: Array = []  # bool per landmark
var broken_by: Array = []  # peer per landmark (0 = nobody yet)
var _pivots: Array[Node3D] = []
var _fall_t: Array = []


func build(layout: Dictionary) -> void:
	for c: Node in get_children():
		remove_child(c)
		c.free()
	_pivots.clear()
	list = layout.get("landmarks", [])
	hp.clear()
	broken.clear()
	broken_by.clear()
	_fall_t.clear()
	for i: int in list.size():
		var l: Dictionary = list[i]
		hp.append(float(l.get("support_hp", 120.0)))
		broken.append(false)
		broken_by.append(0)
		_fall_t.append(-1.0)
		var pivot := Node3D.new()
		pivot.name = str(l.get("name", "Landmark")).replace(" ", "")
		pivot.position = _v(l["pos"])
		add_child(pivot)
		var body := StaticBody3D.new()
		body.rotation.y = deg_to_rad(float(l.get("rot", 0.0)))
		pivot.add_child(body)
		var model: Node3D = (load("res://assets/models/%s.glb" % l["model"]) as PackedScene).instantiate()
		model.scale = Vector3.ONE * float(l.get("scale", 1.0))
		body.add_child(model)
		Toon.apply(model)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = _v(l.get("box", [2, 6, 2]))
		shape.shape = box
		shape.position.y = box.size.y * 0.5
		body.add_child(shape)
		_pivots.append(pivot)
		_support(i, l)


func _support(i: int, l: Dictionary) -> void:
	var s := StaticBody3D.new()
	s.name = "Support%d" % i
	s.set_meta("landmark", i)
	s.collision_layer = 4
	s.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 1.0, 1.0)
	shape.shape = box
	s.add_child(shape)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = box.size * 1.02
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.55, 0.1)
	mesh.material = mat
	mi.mesh = mesh
	s.add_child(mi)
	var label := Label3D.new()
	label.text = "%s\nshoot the support" % str(l.get("name", "Landmark")).to_upper()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 20
	label.outline_size = 8
	label.modulate = Color(1.0, 0.75, 0.4)
	label.position.y = 1.4
	s.add_child(label)
	s.position = _v(l["support"])
	add_child(s)


func broken_count() -> int:
	return broken.count(true)


## The photocard grade after fallen landmarks (one step down each).
static func lower(grade: String, steps: int) -> String:
	var i: int = GRADES.find(grade)
	return grade if i < 0 else GRADES[mini(i + steps, GRADES.length() - 1)]


## Host: a shot hit support `i`.
func hit(i: int, dmg: float, peer: int, m: Node) -> void:
	if i < 0 or i >= list.size() or broken[i]:
		return
	hp[i] -= dmg
	if hp[i] > 0.0:
		return
	broken[i] = true
	broken_by[i] = peer
	_start_fall(i)
	var l: Dictionary = list[i]
	var at: Vector3 = impact(i)
	var r: float = float(l.get("radius", 6.0))
	var dmg_land: float = float(l.get("damage", 400.0))
	for e: Node3D in m.enemies.live_enemies():
		if _flat(e.global_position, at) <= r:
			m.enemies.hit(e, dmg_land, peer)
	var boss: Node3D = m.city.boss
	if boss != null and boss.active and _flat(boss.global_position, at) <= r + 2.5:
		preload("res://combat/hit_rules.gd").hit_boss(m, dmg_land, "landmark")
	m.run.story.on_landmark(peer, str(l.get("name", "")))


## Where the top lands.
func impact(i: int) -> Vector3:
	var l: Dictionary = list[i]
	var d: Array = l.get("fall_dir", [1, 0])
	var dir := Vector3(d[0], 0, d[1]).normalized()
	return _v(l["pos"]) + dir * float(l.get("box", [2, 6, 2])[1]) * 0.6


func encode() -> int:
	var bits: int = 0
	for i: int in broken.size():
		if broken[i]:
			bits |= 1 << i
	return bits


func apply_snapshot(bits: int) -> void:
	if bits == 0 and broken_count() > 0:
		build({"landmarks": list})  # new run: everything stands again
		return
	for i: int in broken.size():
		var b: bool = bits & (1 << i) != 0
		if b and not broken[i]:
			broken[i] = true
			_start_fall(i)


func _start_fall(i: int) -> void:
	_fall_t[i] = 0.0
	get_node("Support%d" % i).queue_free()


func _process(delta: float) -> void:
	for i: int in _pivots.size():
		if _fall_t[i] < 0.0 or _fall_t[i] > FALL_TIME:
			continue
		_fall_t[i] += delta
		var t: float = clampf(_fall_t[i] / FALL_TIME, 0.0, 1.0)
		var d: Array = list[i].get("fall_dir", [1, 0])
		var dir := Vector3(d[0], 0, d[1]).normalized()
		_pivots[i].basis = Basis(Vector3.UP.cross(dir).normalized(), PI * 0.5 * t * t)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
