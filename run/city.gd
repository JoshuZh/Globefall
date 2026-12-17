extends Node3D
## One city (M5 Sydney, M6 Tokyo and Washington). Loads its set from data/cities.json and owns what
## is local to it: the ruler boss, civilians, the hired roos, the weather
## numbers and the photocard grade. The wave session calls in at wave
## start / clear; everything here is host-authoritative.

signal liberated(grade: String)
signal switch_requested(city_id: String)  # client: the host moved on to another city

const GameData := preload("res://core/game_data.gd")
const PhotoGrade := preload("res://run/photo_grade.gd")
const MapBuilder := preload("res://run/map_builder.gd")
const WeatherScript := preload("res://run/weather.gd")
const LandmarksScript := preload("res://run/landmarks.gd")
const VehicleScript := preload("res://actors/vehicle.gd")

var id: String = "sydney"
var data: Dictionary = {}
var boss: CharacterBody3D
var grade: String = ""
var clear_time: float = 0.0
var timing: bool = false
var session: Node
var set_scene: Node3D
var layout: Dictionary = {}  # data/maps/<id>.json
var hooks: Dictionary = {}  # boss callables set by the match (damage_player, fire_rocks, call_crew)
var is_replica: bool = false

@onready var civilians: Node3D = $Civilians
@onready var allies: Node3D = $Allies
@onready var ghosts: Node3D = $Ghosts
var field_weather: Node3D  # typhoon gusts, lightning (run/weather.gd)
var landmarks: Node3D  # destructible landmarks (run/landmarks.gd)
var vehicle: CharacterBody3D  # this city's vehicle, or null (actors/vehicle.gd)


func load_city(city_id: String) -> void:
	id = city_id
	data = GameData.load_json("cities.json").get(id, {})
	set_scene = (load(str(data.get("scene", ""))) as PackedScene).instantiate()
	set_scene.name = "Set"
	add_child(set_scene)
	layout = MapBuilder.build(id, set_scene)
	if field_weather == null:
		field_weather = WeatherScript.new()
		field_weather.name = "Weather"
		add_child(field_weather)
	if landmarks == null:
		landmarks = LandmarksScript.new()
		landmarks.name = "Landmarks"
		add_child(landmarks)
	landmarks.build(layout)
	var v: Dictionary = data.get("vehicle", {})
	if not v.is_empty():
		vehicle = VehicleScript.new()
		vehicle.name = "Vehicle"
		vehicle.is_replica = is_replica
		add_child(vehicle)
		var at: Array = v.get("pos", [0, 0, 0])
		vehicle.setup(GameData.load_json("vehicles.json").get(str(v.get("id", "")), {}), Vector3(at[0], at[1], at[2]), float(v.get("rot", 0.0)))
	field_weather.damage_player = hooks.get("damage_player", Callable())
	field_weather.setup(weather(), hash(id) ^ int(session.get("_seed") if session != null else 0))
	for m: Node3D in set_scene.get_node("CivilianSpots").get_children():
		civilians.spots.append(m.global_position)
	allies.keeper_pos = set_scene.get_node("Keeper").global_position
	var ally: Dictionary = data.get("ally", {})
	if not ally.is_empty():
		var sign := Label3D.new()
		sign.text = "%s\n[E] %s  $%d" % [str(ally.get("keeper", "")).to_upper(), ally.get("name", ""), int(ally.get("price", 0))]
		sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sign.font_size = 22
		sign.outline_size = 8
		set_scene.get_node("Keeper").add_child(sign)
		sign.position.y = 3.2
	for prop: Node3D in set_scene.get_node("Damage").get_children():
		prop.visible = false
	var bosses: Dictionary = data.get("boss", {})
	var b: Dictionary = bosses[bosses.keys()[0]]
	boss = (load(str(b.get("script", "res://actors/boss_pit_king.gd"))) as GDScript).new()
	boss.name = "Boss"
	boss.is_replica = is_replica
	add_child(boss)
	boss.setup(b)
	for k: String in hooks:
		boss.set(k, hooks[k])
	boss.arena_centre = zone_centre("boss_area")
	boss.arena_radius = float(layout.get("boss_area", {}).get("radius", 0.0))


## Removes this city's set and boss (before loading the next one).
func unload() -> void:
	reset()
	for n: Node in [set_scene, boss, vehicle]:
		if n != null:
			remove_child(n)
			n.free()
	set_scene = null
	boss = null
	vehicle = null
	civilians.spots.clear()


## Where player `index` (re)appears: around the spawn in the safe zone.
func player_spawn(index: int) -> Vector3:
	var origin: Vector3 = set_scene.get_node("PlayerSpawn").global_position
	return origin + Vector3([-2, 2, -4, 4][index % 4], 0.1, [0, 0, 2, 2][index % 4])


func in_safe_zone(p: Vector3) -> bool:
	return _in_zone(layout.get("safe_zone", {}), p)


func in_boss_area(p: Vector3) -> bool:
	return _in_zone(layout.get("boss_area", {}), p)


func zone_centre(zone: String) -> Vector3:
	var a: Array = layout.get(zone, {}).get("pos", [0, 0, 0])
	return Vector3(a[0], a[1], a[2])


func _in_zone(zone: Dictionary, p: Vector3) -> bool:
	if zone.is_empty():
		return false
	var a: Array = zone["pos"]
	return Vector2(p.x - a[0], p.z - a[2]).length() <= float(zone.get("radius", 0.0))


func waves() -> Array:
	return data.get("waves", [])


func weather() -> Dictionary:
	return data.get("weather", {})


func boss_alive() -> bool:
	return boss != null and boss.active


func display_name() -> String:
	return "%s, %s" % [data.get("ruler", ""), data.get("title", "")]


func reset() -> void:
	clear()
	allies.clear()
	ghosts.clear()
	if landmarks != null:
		landmarks.build(layout)
	grade = ""
	clear_time = 0.0
	timing = false


func clear() -> void:
	civilians.clear()
	if field_weather != null:
		field_weather.clear()
	if boss != null:
		boss.deactivate()


## Host: a wave begins.
func on_wave_start(wave: Dictionary, players: int, hp_mult: float) -> void:
	timing = true
	if vehicle != null and vehicle.broken:
		vehicle.restore()  # broken vehicles come back next wave
	var civ: Dictionary = data.get("civilian", {})
	if int(wave.get("civilians", 0)) > 0:
		civilians.spawn(int(wave["civilians"]), float(civ.get("hp", 60)))
	if wave.has("boss"):
		var b: Dictionary = data.get("boss", {}).get(wave["boss"], {})
		var hp: float = float(b.get("hp", 1000)) * hp_mult * (1.0 + float(b.get("extra_player_hp", 0.6)) * maxi(players - 1, 0))
		boss.activate(set_scene.get_node("BossSpawn").global_position, hp)
		var rules: RefCounted = get_parent().run.rules
		if rules.ally != "":
			boss.lend = get_parent().run._lend(rules.ally)  # an allied ruler lends a gimmick (M6C)
			boss.lend_uses = rules.ally_uses


## Host: the wave ended with the team standing. Returns true if it was the
## boss wave (the city is liberated).
func on_wave_cleared(wave: Dictionary, economy: Node, player_nodes: Array) -> bool:
	if int(wave.get("civilians", 0)) > 0:
		get_parent().run.story.city_add("saved", maxi(0, int(wave["civilians"]) - civilians.lost))
		get_parent().run.story.city_add("lost", civilians.lost)
		if civilians.lost == 0:
			for p: Node in player_nodes:
				economy.give_crate(p.peer_id)
				economy._notify(p.peer_id, "Everyone safe! Free Supply Crate")
		civilians.clear()
	if wave.has("boss"):
		timing = false
		grade = PhotoGrade.grade(clear_time / 60.0, session.doom.value, data.get("grades", []))
		grade = landmarks.lower(grade, landmarks.broken_count())  # each fallen landmark costs a grade
		session.doom.add(float(data.get("doom_on_liberation", -5.0)))
		for i: int in get_parent().run.rules.ruler_crates():  # 1, +1 for a beaten alliance, -1 after Evacuation
			for p: Node in player_nodes:
				economy.give_crate(p.peer_id)
		economy.luggage.add_souvenir(id, grade)  # M6E: one each, no luggage slot
		allies.clear()
		economy.new_city()
		liberated.emit(grade)
		return true
	return false


func tick(delta: float) -> void:
	if timing:
		clear_time += delta


func encode() -> Array:
	return [boss.encode(), civilians.encode(), allies.encode(), grade, clear_time, id, ghosts.encode(), field_weather.encode(), landmarks.encode(), vehicle.encode() if vehicle != null else []]


func apply_snapshot(s: Array) -> void:
	if s.size() != 10 or not s[6] is Array or not s[7] is Array or not s[0] is Array or not s[1] is PackedFloat32Array or not s[2] is Array:
		return
	if str(s[5]) != id:
		switch_requested.emit(str(s[5]))
		return
	boss.apply_snapshot(s[0])
	civilians.apply_snapshot(s[1])
	allies.apply_snapshot(s[2])
	grade = str(s[3])
	clear_time = float(s[4])
	ghosts.apply_snapshot(s[6])
	field_weather.apply_snapshot(s[7])
	landmarks.apply_snapshot(int(s[8]))
	if vehicle != null:
		vehicle.apply_snapshot(s[9])
