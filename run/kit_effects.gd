extends Node3D
## Class ability helpers (M8): where a throw lands, area damage, and the
## drawing of parcels and blasts on every peer (run/class_kit.gd).

const HitRules := preload("res://combat/hit_rules.gd")
const PARCEL := preload("res://assets/models/parcel.glb")
const Toon := preload("res://core/toon.gd")

var _parcels: Array[Node3D] = []
var _rings: Array[MeshInstance3D] = []


## Along the aim, up to `dist` m: the first wall or the ground below.
static func throw_point(p: Node3D, dist: float) -> Vector3:
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var eye: Vector3 = p.global_position + Vector3(0, 1.6, 0)
	var dir: Vector3 = Basis.from_euler(Vector3(p.pitch, p.yaw, 0)) * Vector3.FORWARD
	var q := PhysicsRayQueryParameters3D.create(eye, eye + dir * dist, 1)
	var hit: Dictionary = space.intersect_ray(q)
	var at: Vector3 = (hit["position"] - dir * 0.3) if not hit.is_empty() else eye + dir * dist
	var down: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 30.0, 1))
	return down["position"] if not down.is_empty() else at


## Host: damage enemies (and the boss body) within `radius`.
static func shockwave(m: Node, at: Vector3, radius: float, damage: float, owner: int) -> void:
	for e: Node3D in m.enemies.live_enemies():
		if e.global_position.distance_to(at) <= radius + 0.4:
			m.enemies.hit(e, damage, owner)
	var boss: Node3D = m.city.boss
	if boss != null and boss.active and boss.global_position.distance_to(at) <= radius + 2.5:
		HitRules.hit_boss(m, damage, "body")


func draw_kit(bombs: Array, blasts: Array) -> void:
	while _parcels.size() < bombs.size():
		var n: Node3D = PARCEL.instantiate()
		Toon.apply(n)
		add_child(n)
		_parcels.append(n)
	for i: int in _parcels.size():
		_parcels[i].visible = i < bombs.size()
		if i < bombs.size():
			_parcels[i].global_position = bombs[i][0]
			_parcels[i].scale = Vector3.ONE * (1.0 + 0.15 * sin(float(bombs[i][1]) * 30.0))  # ticking
	while _rings.size() < blasts.size():
		var r := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.height = 0.15
		r.mesh = c
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.75, 0.3, 0.55)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		r.material_override = mat
		add_child(r)
		_rings.append(r)
	for i: int in _rings.size():
		_rings[i].visible = i < blasts.size()
		if i < blasts.size():
			var k: float = 1.0 - float(blasts[i][2]) / 0.4
			(_rings[i].mesh as CylinderMesh).top_radius = float(blasts[i][1]) * (0.4 + 0.6 * k)
			(_rings[i].mesh as CylinderMesh).bottom_radius = (_rings[i].mesh as CylinderMesh).top_radius
			_rings[i].global_position = blasts[i][0] + Vector3(0, 0.2, 0)


## Host: heal standing players in the radius (not `skip`); revive the
## downed ones at `revive_fraction` of their HP if it is above 0.
static func heal_area(m: Node, at: Vector3, radius: float, amount: float, revive_fraction: float, skip: Node3D = null) -> void:
	for p: Node3D in m.players.get_children():
		if p == skip or p.dead or p.global_position.distance_to(at) > radius:
			continue
		if p.downed:
			if revive_fraction > 0.0:
				p.revive_up(revive_fraction)
		else:
			p.hp = minf(p.max_hp, p.hp + amount)
