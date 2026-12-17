extends "res://tests/test_case.gd"
## Pure logic behind M1: data, input validation, fire rate, snapshot codec.

const GameData := preload("res://core/game_data.gd")
const PistolScript := preload("res://combat/pistol.gd")
const Snapshot := preload("res://run/snapshot.gd")


func test_courier_stats_from_data() -> void:
	var s: Dictionary = GameData.class_stats("courier")
	check_eq(float(s.get("max_hp", 0)), 100.0, "max_hp")
	check_eq(float(s.get("speed", 0)), 7.0, "speed")
	var primary: Dictionary = s.get("primary", {})
	check_eq(float(primary.get("damage", 0)), 12.0, "pistol damage")
	check_eq(float(primary.get("shots_per_second", 0)), 4.0, "pistol rate")


func test_pistol_dps_is_48() -> void:
	var pistol: RefCounted = PistolScript.new(GameData.class_stats("courier")["primary"])
	var shots: int = 0
	var t: float = 0.0
	while t < 10.0:  # 10 s held at 60 ticks/s
		if pistol.try_fire(t):
			shots += 1
		t += 1.0 / 60.0
	check_eq(shots * pistol.damage / 10.0, 48.0, "damage per second")


func test_input_round_trip() -> void:
	var a := PlayerInput.new()
	a.move = Vector2(0.5, -1.0).limit_length(1.0)
	a.yaw = 1.0
	a.pitch = -0.3
	a.jump = true
	a.fire = true
	var b: PlayerInput = PlayerInput.from_array(a.to_array())
	check(b.move.is_equal_approx(a.move), "move")
	check_near(b.yaw, 1.0, 0.0001, "yaw")
	check_near(b.pitch, -0.3, 0.0001, "pitch")
	check(b.jump and b.fire and not b.sprint, "flags")


func test_input_rejects_bad_data() -> void:
	var huge: PlayerInput = PlayerInput.from_array([50.0, 50.0, 0.0, 99.0, 0])
	check(huge.move.length() <= 1.0001, "move not clamped (speed hack)")
	check(huge.pitch <= PlayerInput.MAX_PITCH, "pitch not clamped")
	var junk: PlayerInput = PlayerInput.from_array(["x", null])
	check(junk.move == Vector2.ZERO and not junk.fire, "junk not ignored")
	var nan_in: PlayerInput = PlayerInput.from_array([NAN, 0.0, INF, 0.0, 0])
	check(nan_in.move == Vector2.ZERO and nan_in.yaw == 0.0, "NaN/INF not ignored")


func test_snapshot_round_trip() -> void:
	var entry: Array = [7, Vector3(1, 2, 3), 0.5, -0.1, 88.0, 110.0, 1, 2.0, 3.0, 2, 12.0, 67.5, 140, 0.0, 30.0, 0.0, "boxer"]
	var raw: Dictionary = {"p": [entry], "e": PackedFloat32Array([1, 2]), "x": PackedFloat32Array(), "s": [0]}
	var s: Dictionary = Snapshot.decode(raw)
	check_eq(s["players"][0]["id"], 7, "id")
	check_eq(s["players"][0]["pos"], Vector3(1, 2, 3), "pos")
	check(s["players"][0]["downed"] and not s["players"][0]["dead"], "flags")
	check_eq(s["players"][0]["level"], 2, "level")
	check_eq(s["players"][0]["cls"], "boxer", "class id")
	check_eq(s["enemies"].size(), 2, "enemy floats")
	check(Snapshot.decode([1.0]).is_empty(), "array snapshot accepted")
	check(Snapshot.decode({"p": [["bad"]], "e": PackedFloat32Array(), "x": PackedFloat32Array(), "s": []}).is_empty(), "bad entry accepted")
	check(Snapshot.decode({"p": []}).is_empty(), "missing fields accepted")
