extends RefCounted
## Builds a city stage from data/maps/<id>.json (M5A): terrain blocks,
## ramps, buildings and props with colliders, the safe-zone marker, and a
## navigation mesh baked from all of it so enemies and bots can path
## across the layers. The bake is cached per map, so it runs once.

const Toon := preload("res://core/toon.gd")
const GameData := preload("res://core/game_data.gd")
const SLAB: float = 0.6  # ramp thickness
const NAV_GROUP: StringName = &"nav_source"

static var _nav_cache: Dictionary = {}  # map id -> NavigationMesh


static func load_layout(id: String) -> Dictionary:
	return GameData.load_json("maps/%s.json" % id)


## Adds the stage under `root` (the city's set scene). Returns the layout.
static func build(id: String, root: Node3D) -> Dictionary:
	var layout: Dictionary = load_layout(id)
	var colors: Dictionary = layout.get("colors", {})
	var geo := Node3D.new()
	geo.name = "Stage"
	root.add_child(geo)
	root.add_to_group(_group(root))  # one group per stage, so two stages in one tree (tests) never mix
	for b: Dictionary in layout.get("blocks", []):
		var size := _v3(b["size"])
		var pos := _v3(b["pos"]) + Vector3(0, size.y * 0.5, 0)
		_box(geo, str(b.get("name", "Block")), Transform3D(Basis(), pos), size, _color(colors, b))
	for r: Dictionary in layout.get("ramps", []):
		_ramp(geo, r, _color(colors, r))
	for m: Dictionary in layout.get("models", []):
		_model(geo, m)
	_safe_zone(geo, layout.get("safe_zone", {}), _color(colors, {"color": "safe"}))
	_navigation(id, root, layout)
	return layout


static func _box(parent: Node3D, name: String, xf: Transform3D, size: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name
	body.transform = xf
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = Toon.tint_material(color)
	body.add_child(mi)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
	return body


## A slab whose top surface runs from `from` to `to`.
static func _ramp(parent: Node3D, r: Dictionary, color: Color) -> void:
	var a := _v3(r["from"])
	var b := _v3(r["to"])
	var along: Vector3 = b - a
	var length: float = along.length()
	var fwd: Vector3 = along / length
	var side: Vector3 = fwd.cross(Vector3.UP).normalized()
	var up: Vector3 = side.cross(fwd).normalized()
	var basis := Basis(side, up, -fwd)
	var centre: Vector3 = (a + b) * 0.5 - up * (SLAB * 0.5)
	# A little longer so it tucks into the ground and the ledge.
	_box(parent, str(r.get("name", "Ramp")), Transform3D(basis, centre), Vector3(float(r.get("width", 4.0)), SLAB, length + 0.8), color)


static func _model(parent: Node3D, m: Dictionary) -> void:
	var body := StaticBody3D.new()
	body.name = str(m["model"]).capitalize().replace(" ", "")
	body.position = _v3(m["pos"])
	body.rotation.y = deg_to_rad(float(m.get("rot", 0.0)))
	var model: Node3D = (load("res://assets/models/%s.glb" % m["model"]) as PackedScene).instantiate()
	body.add_child(model)
	Toon.apply(model)
	var shape := CollisionShape3D.new()
	if m.has("box"):
		var box := BoxShape3D.new()
		box.size = _v3(m["box"])
		shape.shape = box
		shape.position.y = box.size.y * 0.5
	else:
		var cyl := CylinderShape3D.new()
		cyl.radius = float(m["cylinder"][0])
		cyl.height = float(m["cylinder"][1])
		shape.shape = cyl
		shape.position.y = cyl.height * 0.5
	body.add_child(shape)
	parent.add_child(body)


static func _safe_zone(parent: Node3D, zone: Dictionary, color: Color) -> void:
	if zone.is_empty():
		return
	var ring := MeshInstance3D.new()
	ring.name = "SafeZone"
	var mesh := TorusMesh.new()
	var r: float = float(zone.get("radius", 10.0))
	mesh.inner_radius = r - 0.35
	mesh.outer_radius = r
	mesh.rings = 48
	ring.mesh = mesh
	ring.scale = Vector3(1, 0.15, 1)
	ring.material_override = Toon.tint_material(color)
	ring.position = _v3(zone["pos"]) + Vector3(0, 0.03, 0)
	parent.add_child(ring)
	var label := Label3D.new()
	label.text = "SAFE ZONE\nno enemies spawn here"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 28
	label.outline_size = 10
	label.modulate = color.lightened(0.3)
	label.position = _v3(zone["pos"]) + Vector3(0, 4.5, -r)
	parent.add_child(label)


static func _navigation(id: String, root: Node3D, layout: Dictionary) -> void:
	var region := NavigationRegion3D.new()
	region.name = "Nav"
	root.add_child(region)
	if _nav_cache.has(id):
		region.navigation_mesh = _nav_cache[id]
		return
	var nav := NavigationMesh.new()
	nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav.geometry_collision_mask = 1
	nav.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nav.geometry_source_group_name = _group(root)
	nav.agent_radius = 0.5
	nav.agent_height = 2.0
	nav.agent_max_climb = 0.5
	nav.agent_max_slope = 35.0
	var half: Vector2 = Vector2(layout.get("size", [100, 100])[0], layout.get("size", [100, 100])[1]) * 0.5
	nav.filter_baking_aabb = AABB(Vector3(-half.x, -2, -half.y), Vector3(half.x * 2, 30, half.y * 2))
	region.navigation_mesh = nav
	region.bake_navigation_mesh(false)
	_nav_cache[id] = region.navigation_mesh


static func _color(colors: Dictionary, entry: Dictionary) -> Color:
	var c: Array = colors.get(str(entry.get("color", "concrete")), [0.5, 0.5, 0.5])
	return Color(c[0], c[1], c[2])


static func _v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


static func _group(root: Node3D) -> StringName:
	return StringName("%s_%d" % [NAV_GROUP, root.get_instance_id()])
