extends Node3D
## Spawn warnings (M5A): a red ring grows on the ground where an enemy is
## about to appear, from the synced session markers (host and clients).

const Toon := preload("res://core/toon.gd")
const COLOR: Color = Color(1.0, 0.25, 0.3)

var session: Node
var _rings: Array[MeshInstance3D] = []
var _mesh: TorusMesh


func _ready() -> void:
	_mesh = TorusMesh.new()
	_mesh.inner_radius = 0.8
	_mesh.outer_radius = 1.0
	_mesh.rings = 16
	_mesh.ring_segments = 6


func _process(_delta: float) -> void:
	var marks: Array = session.markers
	var warn: float = float(session.waves.get("spawn_warning", 1.0))
	while _rings.size() < marks.size():
		var r := MeshInstance3D.new()
		r.mesh = _mesh
		r.material_override = Toon.tint_material(COLOR)
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(r)
		_rings.append(r)
	for i: int in _rings.size():
		var on: bool = i < marks.size()
		_rings[i].visible = on
		if on:
			var t: float = float(marks[i]["t"])
			var p: float = clampf(t / warn if multiplayer.is_server() else t, 0.0, 1.0)
			_rings[i].global_position = marks[i]["pos"] + Vector3(0, 0.05, 0)
			_rings[i].scale = Vector3(0.3 + 0.9 * p, 0.2, 0.3 + 0.9 * p)
