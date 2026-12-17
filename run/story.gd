extends Node
## The run as a story (M6B): ruler taunts, the plane's news broadcast and
## end-of-run awards, plus the per-player tallies they are built from.
## Host decides; clients get [taunt, news, awards] in snapshots.

const GameData := preload("res://core/game_data.gd")
const SeededRng := preload("res://core/rng.gd")
const TAUNT_SECONDS: float = 5.0
## [award, stat, most (true) or fewest, blurb]
const AWARDS: Array = [
	["Wrecking Ball", "landmarks", true, "toppled %d landmarks"],
	["Guardian Angel", "revives", true, "revived teammates %d times"],
	["Most Revived", "downs", true, "went down %d times"],
	["Public Menace", "harms", true, "hit %d civilians"],
	["Big Spender", "spent", true, "spent $%d"],
	["Crate Gremlin", "crates", true, "opened %d crates"],
	["Sharpshooter", "kills", true, "%d kills"],
]

var stats: Dictionary = {}  # peer -> {stat: n}
var city_stats: Dictionary = {}  # this city: saved, lost, harms, landmarks, deaths
var taunt: String = ""
var taunt_t: float = 0.0
var news: String = ""
var awards: Array = []  # [peer, award, blurb]
var version: int = 0  # bumps on every change the clients must see
var _taunts: Dictionary = {}
var _news: Dictionary = {}
var _used: Dictionary = {}  # taunt lines already said this run
var _rng: SeededRng
var _was_down: Dictionary = {}
var _last: Dictionary = {}  # what was seen last tick (phase, boss, doom stage, winds, city)


func setup(seed: int) -> void:
	_taunts = GameData.load_json("taunts.json")
	_news = GameData.load_json("news.json")
	_rng = SeededRng.new(seed).fork("story")


func reset() -> void:
	stats.clear()
	city_stats.clear()
	_used.clear()
	awards.clear()
	news = ""
	_last.clear()
	version += 1


func add(peer: int, stat: String, n: int = 1) -> void:
	if not stats.has(peer):
		stats[peer] = {}
	stats[peer][stat] = int(stats[peer].get(stat, 0)) + n
	if stat in ["harms", "deaths"]:
		city_add(stat, n)


func city_add(stat: String, n: int) -> void:
	city_stats[stat] = int(city_stats.get(stat, 0)) + n


func on_landmark(peer: int, _name: String) -> void:
	add(peer, "landmarks")
	city_add("landmarks", 1)


## Host, every tick: spot the moments a ruler talks about.
func host_step(delta: float, m: Node) -> void:
	if taunt_t > 0.0:
		taunt_t -= delta
		if taunt_t <= 0.0:
			taunt = ""
			version += 1
	var s: Node = m.session
	var now: Dictionary = {"phase": s.phase, "city": m.city.id, "boss": m.city.boss.active,
		"hurt": m.city.boss.active and m.city.boss.phase2, "stage": s.doom.stage_index(), "winds": s.second_winds}
	if not _last.is_empty():
		if now["phase"] == "intermission" and s.wave_index == 0 and (now["city"] != _last["city"] or _last["phase"] in ["flight", "victory", "run_over"]):
			say(m, "arrival")
		elif now["phase"] == "active" and _last["phase"] != "active" and not m.city.boss_alive():
			say(m, "wave")
		if now["boss"] and not _last["boss"]:
			say(m, "boss")
		if now["hurt"] and not _last["hurt"]:
			say(m, "boss_hurt")
		if now["stage"] > _last["stage"]:
			say(m, "doom")
		if now["winds"] < _last["winds"]:
			say(m, "wipe")
	for p: Node in m.players.get_children():
		if p.downed and not _was_down.get(p.peer_id, false):
			add(p.peer_id, "downs")
			say(m, "down")
		_was_down[p.peer_id] = p.downed
	_last = now


func say(m: Node, event: String) -> void:
	var lines: Array = _taunts.get(m.city.id, {}).get(event, [])
	var fresh: Array = lines.filter(func(l: String) -> bool: return not _used.has(l))
	if fresh.is_empty():
		return
	var line: String = fresh[_rng.randi_range(0, fresh.size() - 1)]
	_used[line] = true
	taunt = "%s: \"%s\"" % [str(m.city.data.get("ruler", "")).to_upper(), line]
	taunt_t = TAUNT_SECONDS
	version += 1


## Host, after each city: the plane TV's report.
func make_news(m: Node) -> String:
	var tone: int = clampi(m.session.doom.stage_index(), 0, 3)
	var heads: Array = _news.get("headlines", [[""]])[tone]
	var fill: Dictionary = {"city": m.city.data.get("name", ""), "grade": m.city.grade, "doom": int(m.session.doom.value),
		"saved": city_stats.get("saved", 0), "lost": city_stats.get("lost", 0), "harms": city_stats.get("harms", 0),
		"landmarks": city_stats.get("landmarks", 0), "deaths": city_stats.get("deaths", 0)}
	var lines: Array = [str(heads[_rng.randi_range(0, heads.size() - 1)]).format(fill)]
	var det: Dictionary = _news.get("details", {})
	for k: String in ["saved", "lost", "harms", "landmarks", "deaths"]:
		if int(fill[k]) > 0:
			lines.append(str(det.get(k, "")).format(fill))
	if lines.size() == 1:
		lines.append(str(det.get("clean", "")))
	news = "GNN  |  %s\n%s" % [_news.get("anchor", ""), "\n".join(PackedStringArray(lines))]
	city_stats.clear()
	version += 1
	return news


## Host, at the end of a run: every player gets at least one award.
func make_awards(peers: Array) -> Array:
	awards.clear()
	var got: Dictionary = {}
	for a: Array in AWARDS:
		var best: int = 0
		var best_n: int = 0
		for peer: int in peers:
			var n: int = int(stats.get(peer, {}).get(a[1], 0))
			if n > best_n:
				best_n = n
				best = peer
		if best_n > 0:
			awards.append([best, a[0], a[3] % best_n])
			got[best] = true
	for peer: int in peers:
		if not got.has(peer):
			awards.append([peer, "Steady Hands", "kept their cool all run"])
	version += 1
	return awards


func encode() -> Array:
	var flat: Array = []
	for a: Array in awards:
		flat.append_array(a)
	return [taunt, news, flat]


func apply_snapshot(s: Variant) -> void:
	if not s is Array or (s as Array).size() != 3:
		return
	taunt = str(s[0])
	news = str(s[1])
	awards.clear()
	for i: int in range(0, (s[2] as Array).size() - 2, 3):
		awards.append([int(s[2][i]), str(s[2][i + 1]), str(s[2][i + 2])])
