extends "res://actors/boss_pit_king.gd"
## Chairman Kurogane, "Thousand Bodies" (Tokyo, M6). Same slam and weak-point
## rules as the Pit King, but his weak point is the core under his chest
## and, each time he drops past a split threshold, two of the six drones
## carrying him break off and fight as enemies (the "drone" type).

var _drones: Array[Node3D] = []


func setup(p_stats: Dictionary) -> void:
	super.setup(p_stats)
	for i: int in 6:
		var d: Node3D = _model.find_child("drone_%d" % i, true, false)
		if d != null:
			_drones.append(d)


func activate(pos: Vector3, p_hp: float) -> void:
	super.activate(pos, p_hp)
	for d: Node3D in _drones:
		d.visible = true


func _process(delta: float) -> void:
	super._process(delta)
	if not active:
		return
	var gone: int = crew_called * int(stats.get("drones_per_split", 2))
	for i: int in _drones.size():
		_drones[i].visible = i >= gone
		_drones[i].position.y += sin(Time.get_ticks_msec() / 250.0 + i) * 0.002
