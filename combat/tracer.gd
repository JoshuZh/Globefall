extends RefCounted
## A shot you can see (feel pass): a bright streak that flies from the
## muzzle to the hit, a muzzle flash with a light, and sparks where it
## lands. Emissive colours go past 1.0 so the arena's glow makes them bloom.

const SPEED: float = 220.0  # m/s the streak travels
const STREAK: float = 2.4  # m long
const FLASH_LIFETIME: float = 0.06
const HOT := Color(1.0, 0.72, 0.3) * 3.0  # past 1.0: blooms

static var _mat: StandardMaterial3D = null
static var _spark_mat: StandardMaterial3D = null


static func spawn(parent: Node3D, from: Vector3, to: Vector3) -> void:
	var length: float = from.distance_to(to)
	if length < 0.05:
		return
	_make_mats()
	var dir: Vector3 = (to - from) / length
	var streak := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.05, 0.05, minf(STREAK, length))
	box.material = _mat
	streak.mesh = box
	streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(streak)
	var up: Vector3 = Vector3.FORWARD if absf(dir.y) > 0.99 else Vector3.UP
	var half: float = box.size.z * 0.5
	streak.look_at_from_position(from + dir * half, to, up)
	var t: float = maxf(0.02, (length - box.size.z) / SPEED)
	var tw: Tween = streak.create_tween()
	tw.tween_property(streak, "global_position", to - dir * half, t)
	tw.tween_callback(streak.queue_free)
	_flash(parent, from, 0.14)
	parent.get_tree().create_timer(t).timeout.connect(func() -> void:
		if is_instance_valid(parent):
			sparks(parent, to, -dir, 10, Color(1.0, 0.8, 0.35)))


## A one-shot burst of glowing bits flying out around `normal`.
static func sparks(parent: Node3D, at: Vector3, normal: Vector3, count: int, tint: Color, speed: float = 7.0) -> void:
	_make_mats()
	var p := CPUParticles3D.new()
	var q := BoxMesh.new()
	q.size = Vector3.ONE * 0.07
	q.material = _spark_mat
	p.mesh = q
	p.one_shot = true
	p.emitting = false
	p.amount = count
	p.lifetime = 0.35
	p.explosiveness = 1.0
	p.direction = normal if normal.length() > 0.1 else Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -14, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	p.color = Color(tint.r * 3.0, tint.g * 3.0, tint.b * 3.0)
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	parent.get_tree().create_timer(0.6).timeout.connect(p.queue_free)


static func _flash(parent: Node3D, at: Vector3, radius: float) -> void:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 8
	s.rings = 4
	s.material = _mat
	m.mesh = s
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	m.global_position = at
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.45)
	light.light_energy = 2.5
	light.omni_range = 4.0
	m.add_child(light)
	parent.get_tree().create_timer(FLASH_LIFETIME).timeout.connect(m.queue_free)


static func _make_mats() -> void:
	if _mat != null:
		return
	_mat = glow_mat(HOT)
	_spark_mat = StandardMaterial3D.new()
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_mat.vertex_color_use_as_albedo = true


## A material that glows: emission past 1.0 so the arena's glow blooms it.
static func glow_mat(c: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0))
	mat.emission_enabled = true
	mat.emission = Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0))
	mat.emission_energy_multiplier = maxf(c.r, maxf(c.g, c.b)) * 1.5
	return mat
