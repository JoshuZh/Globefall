extends RefCounted
## Attack wind-up shapes on the ground (red), drawn from the synced state
## so host and clients show the same warning.

static var _discs: Dictionary = {}


static func update(t: MeshInstance3D, stats: Dictionary, progress: float) -> void:
	t.visible = progress > 0.0
	if progress <= 0.0:
		return
	var reach: float = float(stats.get("reach", stats.get("range", 2.0)))
	match str(stats.get("attack")):
		"slam":
			t.mesh = _disc(reach * (0.35 + 0.65 * progress))
			t.position = Vector3(0, 0.05, 0)
		"melee":
			t.mesh = _disc(reach * 0.55)
			t.position = Vector3(0, 0.05, -reach * 0.5)
		"ranged":
			var box := BoxMesh.new()
			var length: float = float(stats.get("range", 12.0))
			box.size = Vector3(0.06 + 0.08 * progress, 0.06, length)
			t.mesh = box
			t.position = Vector3(0, 1.3, -length * 0.5)


## The brute's shockwave ring (actors/enemy_moves.gd), radius 0 = hidden.
static func make_ring() -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.45, 0.15)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.45, 0.15)
	mat.emission_energy_multiplier = 3.0
	torus.material = mat
	m.mesh = torus
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.top_level = true
	m.visible = false
	return m


static func ring(m: MeshInstance3D, radius: float) -> void:
	m.visible = radius > 0.0
	if radius > 0.0:
		m.global_transform = Transform3D(Basis().scaled(Vector3(radius, 1.2, radius)), (m.get_parent() as Node3D).global_position + Vector3(0, 0.15, 0))


static func _disc(radius: float) -> Mesh:
	var key: int = int(radius * 20.0)
	if not _discs.has(key):
		var c := CylinderMesh.new()
		c.top_radius = key / 20.0
		c.bottom_radius = key / 20.0
		c.height = 0.04
		c.radial_segments = 16
		_discs[key] = c
	return _discs[key]
