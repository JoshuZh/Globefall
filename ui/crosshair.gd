extends Control
## The crosshair, drawn at the exact centre of the screen (the old "+" label
## sat a few pixels off). Shots kick it open; a hit flashes a white X, a
## kill a red one (fed by core/juice.gd).

const GAP: float = 5.0
const LENGTH: float = 7.0
const INK := Color(0.08, 0.06, 0.12)

var spread: float = 0.0  # pixels the arms open after a shot
var _hit_t: float = 0.0
var _kill: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func kick(amount: float = 5.0) -> void:
	spread = minf(spread + amount, 14.0)


func hit_marker(kill: bool) -> void:
	if kill:
		_kill = true
	_hit_t = 0.3 if _kill else 0.18


func _process(delta: float) -> void:
	spread = move_toward(spread, 0.0, delta * 60.0)
	_hit_t = maxf(0.0, _hit_t - delta)
	if _hit_t <= 0.0:
		_kill = false
	queue_redraw()


func _draw() -> void:
	var c: Vector2 = get_viewport_rect().size * 0.5
	var g: float = GAP + spread
	for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + d * g, c + d * (g + LENGTH), INK, 4.0)
		draw_line(c + d * g, c + d * (g + LENGTH), Color.WHITE, 2.0)
	draw_rect(Rect2(c - Vector2(1, 1), Vector2(2, 2)), Color.WHITE)
	if _hit_t > 0.0:
		var col: Color = Color(1.0, 0.25, 0.2) if _kill else Color.WHITE
		var r: float = 9.0 + (0.3 - _hit_t) * 20.0
		for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(c + d.normalized() * r, c + d.normalized() * (r + 7.0), col, 2.5)
