extends Node
## Doom made visible: each stage shifts the sky, fog and sun towards red,
## and a dark orb grows above the city (docs/design.md section 4).
## Reads the session's Doom value on every machine; no networking here.

const STAGE_TINTS: Array = [
	# top, mid, horizon, sun energy
	[Color(0.18, 0.165, 0.333), Color(0.541, 0.361, 0.525), Color(0.914, 0.635, 0.486), 1.0],
	[Color(0.2, 0.13, 0.27), Color(0.55, 0.28, 0.4), Color(0.9, 0.5, 0.38), 0.95],
	[Color(0.2, 0.08, 0.16), Color(0.55, 0.18, 0.24), Color(0.95, 0.38, 0.25), 0.85],
	[Color(0.14, 0.03, 0.07), Color(0.5, 0.08, 0.1), Color(1.0, 0.25, 0.14), 0.75],
]
const BLEND_SPEED: float = 0.6

var _sky_mat: ShaderMaterial
var _env: Environment
var _sun: DirectionalLight3D
var _orb: MeshInstance3D
var _blend: float = 0.0  # smoothed stage position, 0..3
var _base_fog: Color
var photo_grade: String = ""  # set by the photocard: lighting by grade


func _ready() -> void:
	var m: Node = get_parent()
	_env = (m.get_node("Environment") as WorldEnvironment).environment
	_sky_mat = _env.sky.sky_material as ShaderMaterial
	_sun = m.get_node("Sun")
	_base_fog = _env.fog_light_color
	_orb = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 16
	sphere.rings = 8
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.09, 0.03, 0.08)
	mat.disable_fog = true
	sphere.material = mat
	_orb.mesh = sphere
	_orb.position = Vector3(-30, 55, -110)
	_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.add_child.call_deferred(_orb)
	_apply(0.0)


func _process(delta: float) -> void:
	var session: Node = get_parent().get_node_or_null("Session")
	if session == null or session.doom == null:
		return
	var goal: float = float(session.doom.stage_index()) + clampf(fmod(session.doom.value, 25.0) / 25.0, 0.0, 1.0) * 0.3
	if photo_grade != "":
		_blend = {"S": 0.0, "A": 0.5, "B": 1.7, "C": 3.0}.get(photo_grade, goal)
		_apply(_blend)
		_sun.light_energy = 1.35 if photo_grade == "S" else _sun.light_energy
		_orb.visible = photo_grade == "C"
		return
	_blend = move_toward(_blend, goal, delta * BLEND_SPEED)
	_apply(_blend)


func _apply(b: float) -> void:
	var i: int = clampi(int(b), 0, STAGE_TINTS.size() - 1)
	var j: int = mini(i + 1, STAGE_TINTS.size() - 1)
	var t: float = clampf(b - i, 0.0, 1.0)
	var a: Array = STAGE_TINTS[i]
	var c: Array = STAGE_TINTS[j]
	_sky_mat.set_shader_parameter("top_color", (a[0] as Color).lerp(c[0], t))
	_sky_mat.set_shader_parameter("mid_color", (a[1] as Color).lerp(c[1], t))
	_sky_mat.set_shader_parameter("horizon_color", (a[2] as Color).lerp(c[2], t))
	_env.fog_light_color = _base_fog.lerp(Color(0.42, 0.07, 0.09), b / 3.0)
	_sun.light_energy = lerpf(a[3], c[3], t)
	_orb.scale = Vector3.ONE * (3.0 + b * 6.0)
	_orb.visible = b > 0.05
