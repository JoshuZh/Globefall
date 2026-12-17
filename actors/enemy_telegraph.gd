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
