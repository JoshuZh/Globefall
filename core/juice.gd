extends Node3D
## Game feel (feel pass), local to each peer: watches what it can already
## see (shots, enemy HP, blasts, your HP, cooldowns) and adds screen shake,
## crosshair hit markers, damage numbers, hit flashes, death bursts,
## explosion flashes, a red edge when you are hurt, and sound.

const Tracer := preload("res://combat/tracer.gd")
const SHOT_MEMORY: float = 0.3  # a hit this soon after your shot counts as yours

var m: Node  # the Match
var sfx: Node
var _hp: Dictionary = {}  # enemy instance id -> last hp
var _pos: Dictionary = {}  # enemy instance id -> last position
var _ring: Dictionary = {}  # enemy instance id -> slam ring showing
var _flashing: Dictionary = {}  # enemy instance id -> [meshes, time left]
var _blasts: Dictionary = {}  # rounded spot -> seconds since seen
var _my_hp: float = -1.0
var _my_ult: float = 0.0
var _since_shot: float = 99.0
var _white: StandardMaterial3D
var _edge: ColorRect
var _hurt: float = 0.0
var _my_y: float = 0.0
var _my_vy: float = 0.0


func setup(p_match: Node) -> void:
	m = p_match
	sfx = preload("res://core/sfx.gd").new()
	sfx.name = "Sfx"
	add_child(sfx)
	m.shot_fired.connect(_on_shot)
	_white = StandardMaterial3D.new()
	_white.albedo_color = Color(1, 1, 1, 0.75)
	_white.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	_edge = ColorRect.new()
	_edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := ShaderMaterial.new()
	sh.shader = preload("res://assets/shaders/hurt_edge.gdshader")
	_edge.material = sh
	_edge.visible = false
	layer.add_child(_edge)


func _process(delta: float) -> void:
	if m == null:
		return
	_since_shot += delta
	_enemies(delta)
	_explosions(delta)
	_me(delta)


func _on_shot(from: Vector3, to: Vector3) -> void:
	var me: Node3D = _me_node()
	if me != null and me.global_position.distance_to(from) < 2.5:
		_since_shot = 0.0
		m.camera.add_trauma(0.07)
		_crosshair().kick(4.0)
		sfx.play("shot")
	else:
		sfx.play("shot", from)


func _enemies(delta: float) -> void:
	var seen: Dictionary = {}
	for e: Node3D in m.enemies.live_enemies():
		var id: int = e.get_instance_id()
		seen[id] = true
		var last: float = float(_hp.get(id, e.hp))
		if e.hp < last - 0.01:
			_number(e, last - e.hp)
			_flash(e)
			sfx.play("hit", e.global_position, 0.15)
			if _since_shot < SHOT_MEMORY:
				_crosshair().hit_marker(false)
		_hp[id] = e.hp
		_pos[id] = e.global_position + Vector3(0, e.body_height() * 0.5, 0)
		var ring: bool = e._ring != null and e._ring.visible
		if ring and not _ring.get(id, false):
			sfx.play("boom", e.global_position, 0.2)
			_shake_near(e.global_position, 0.35, 12.0)
		_ring[id] = ring
	for id: int in _hp.keys():
		if not seen.has(id):  # gone: it died (or the wave was cleared)
			Tracer.sparks(self, _pos[id], Vector3.UP, 26, Color(1.0, 0.35, 0.2), 9.0)
			sfx.play("kill", _pos[id])
			if _since_shot < SHOT_MEMORY:
				_crosshair().hit_marker(true)
			_hp.erase(id)
			_pos.erase(id)
			_ring.erase(id)
	for id: int in _flashing.keys():
		_flashing[id][1] -= delta
		if _flashing[id][1] <= 0.0:
			for mesh: Variant in _flashing[id][0]:
				if is_instance_valid(mesh):
					mesh.material_overlay = null
			_flashing.erase(id)


func _explosions(delta: float) -> void:
	for k: Vector3i in _blasts.keys():
		_blasts[k] += delta
		if _blasts[k] > 1.0:
			_blasts.erase(k)
	for b: Array in m.kit.blasts:
		var k := Vector3i((b[0] as Vector3).round())
		if _blasts.has(k):
			continue
		_blasts[k] = 0.0
		var r: float = float(b[1])
		Tracer.sparks(self, b[0], Vector3.UP, 18 + int(r * 4.0), Color(1.0, 0.6, 0.25), 6.0 + r * 1.5)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.6, 0.3)
		light.light_energy = 6.0
		light.omni_range = r * 2.5
		add_child(light)
		light.global_position = b[0] + Vector3(0, 1, 0)
		light.create_tween().tween_property(light, "light_energy", 0.0, 0.35).finished.connect(light.queue_free)
		sfx.play("boom", b[0], 0.15)
		_shake_near(b[0], 0.45, r * 4.0)


func _me(delta: float) -> void:
	var me: Node3D = _me_node()
	_hurt = maxf(0.0, _hurt - delta * 1.6)
	_edge.visible = _hurt > 0.0
	if _edge.visible:
		(_edge.material as ShaderMaterial).set_shader_parameter("strength", _hurt)
	if me == null:
		_my_hp = -1.0
		return
	if _my_hp >= 0.0 and me.hp < _my_hp - 0.5:
		var lost: float = (_my_hp - me.hp) / maxf(me.max_hp, 1.0)
		_hurt = minf(1.0, _hurt + 0.35 + lost * 2.0)
		m.camera.add_trauma(0.2 + lost)
		sfx.play("hurt")
	_my_hp = me.hp
	var vy: float = (me.global_position.y - _my_y) / maxf(delta, 0.001)
	_my_y = me.global_position.y
	if _my_vy < -6.0 and vy > -1.0:
		sfx.play("land")
	elif _my_vy < 1.0 and vy > 4.0:
		sfx.play("jump")
	_my_vy = vy
	var ult: float = float(m.kit.st(me.peer_id).get("ult", 0.0))
	if ult > _my_ult + 1.0:
		sfx.play("ult")
		m.camera.add_trauma(0.3)
	_my_ult = ult


func _number(e: Node3D, amount: float) -> void:
	var l := Label3D.new()
	l.text = str(roundi(amount))
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0012
	l.font_size = 30 if amount < 40.0 else 42
	l.outline_size = 10
	l.modulate = Color(1, 1, 1) if amount < 40.0 else Color(1.0, 0.85, 0.3)
	add_child(l)
	l.global_position = e.global_position + Vector3(randf_range(-0.4, 0.4), e.body_height() + 0.3, randf_range(-0.4, 0.4))
	var tw: Tween = l.create_tween().set_parallel()
	tw.tween_property(l, "global_position", l.global_position + Vector3(0, 1.2, 0), 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, 0.7).set_delay(0.25)
	tw.chain().tween_callback(l.queue_free)


func _flash(e: Node3D) -> void:
	var id: int = e.get_instance_id()
	var meshes: Array = _flashing[id][0] if _flashing.has(id) else e.find_children("*", "MeshInstance3D", true, false)
	for mesh: MeshInstance3D in meshes:
		if mesh != e._ring:
			mesh.material_overlay = _white
	_flashing[id] = [meshes, 0.07]


func _shake_near(at: Vector3, most: float, reach: float) -> void:
	var d: float = m.camera.global_position.distance_to(at)
	if d < reach:
		m.camera.add_trauma(most * (1.0 - d / reach))


func _me_node() -> Node3D:
	return m.players.get_node_or_null(str(m.camera.local_id))


func _crosshair() -> Control:
	return m.get_node("HUD/Crosshair")
