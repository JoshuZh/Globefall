extends Control
## Last few enemies (feel pass): when MAX_SHOWN or fewer are left in a wave,
## each gets a red marker with its distance, pinned to the screen edge with
## an arrow when it is off screen or behind you. Drawn from what every peer
## already knows (live enemies), so clients see the same.

const MAX_SHOWN: int = 3
const EDGE: float = 48.0
const RED := Color(1.0, 0.3, 0.22)
const INK := Color(0.08, 0.06, 0.12)

var _t: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var m: Node = get_parent().get_parent()
	if m == null or m.get_node_or_null("Session") == null or m.session.phase != "active":
		return
	var list: Array = m.enemies.live_enemies()
	var left: int = m.session.remaining() if multiplayer.is_server() else m.session.enemies_left
	if list.is_empty() or left > MAX_SHOWN:
		return
	var cam: Camera3D = m.camera
	var size: Vector2 = get_viewport_rect().size
	if size.x < EDGE * 3.0 or size.y < EDGE * 3.0:
		return
	var centre: Vector2 = size * 0.5
	var font: Font = ThemeDB.fallback_font
	var pulse: float = 0.75 + 0.25 * sin(_t * 6.0)
	for e: Node3D in list:
		var at: Vector3 = e.global_position + Vector3(0, 2.6, 0)
		var behind: bool = cam.is_position_behind(at)
		var p: Vector2 = cam.unproject_position(at)
		if behind:
			p = centre + (centre - p) * 1000.0  # mirror: it is behind you
		var inside: bool = not behind and Rect2(Vector2(EDGE, EDGE), size - Vector2(EDGE, EDGE) * 2.0).has_point(p)
		var dist: int = int(cam.global_position.distance_to(e.global_position))
		if inside:
			_diamond(p, 9.0 * pulse)
			_text(font, p + Vector2(0, -16), "%d m" % dist)
			continue
		var dir: Vector2 = (p - centre).normalized()
		var scale: float = minf((centre.x - EDGE) / maxf(absf(dir.x), 0.001), (centre.y - EDGE) / maxf(absf(dir.y), 0.001))
		var pin: Vector2 = centre + dir * scale
		var tip: Vector2 = pin + dir * 14.0
		var side: Vector2 = Vector2(-dir.y, dir.x) * 9.0
		draw_colored_polygon(PackedVector2Array([tip, pin + side, pin - side]), RED * Color(1, 1, 1, pulse))
		draw_polyline(PackedVector2Array([tip, pin + side, pin - side, tip]), INK, 2.0)
		_text(font, pin - dir * 18.0, "%d m" % dist)


func _diamond(p: Vector2, r: float) -> void:
	var pts := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
	draw_colored_polygon(pts, RED)
	pts.append(pts[0])
	draw_polyline(pts, INK, 2.0)


func _text(font: Font, at: Vector2, s: String) -> void:
	var w: float = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	draw_string_outline(font, at - Vector2(w * 0.5, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, INK)
	draw_string(font, at - Vector2(w * 0.5, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
