extends Node
## Sound effects (feel pass). play(name, at) uses res://assets/sfx/<name>.wav
## when that file exists; until real sounds are made it falls back to a
## short placeholder built in code (noise and tone sweeps), so every hook
## is already wired. Local only: each peer plays what it sees.

const RATE: int = 22050
const VOICES: int = 12
## name: [seconds, start Hz, end Hz, noise 0..1, volume dB]
const RECIPES := {
	"shot": [0.09, 900.0, 220.0, 0.55, -10.0],
	"hit": [0.06, 1400.0, 900.0, 0.2, -14.0],
	"kill": [0.22, 700.0, 120.0, 0.35, -8.0],
	"boom": [0.55, 120.0, 35.0, 0.85, -4.0],
	"hurt": [0.18, 260.0, 90.0, 0.4, -8.0],
	"land": [0.08, 160.0, 60.0, 0.6, -18.0],
	"jump": [0.08, 300.0, 520.0, 0.1, -20.0],
	"ult": [0.6, 180.0, 900.0, 0.3, -6.0],
}

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer3D] = []
var _flat: AudioStreamPlayer
var _next: int = 0


func _ready() -> void:
	for i: int in VOICES:
		var a := AudioStreamPlayer3D.new()
		a.unit_size = 12.0
		a.max_distance = 70.0
		add_child(a)
		_pool.append(a)
	_flat = AudioStreamPlayer.new()
	add_child(_flat)


## Play `name` at a spot in the world, or flat (UI, your own gun) when `at` is INF.
func play(name: String, at: Vector3 = Vector3.INF, pitch_jitter: float = 0.08) -> void:
	var s: AudioStream = _stream(name)
	if s == null:
		return
	var pitch: float = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	var vol: float = float(RECIPES.get(name, [0, 0, 0, 0, -10.0])[4])
	if at == Vector3.INF:
		_flat.stream = s
		_flat.pitch_scale = pitch
		_flat.volume_db = vol
		_flat.play()
		return
	var a: AudioStreamPlayer3D = _pool[_next]
	_next = (_next + 1) % VOICES
	a.stream = s
	a.pitch_scale = pitch
	a.volume_db = vol
	a.global_position = at
	a.play()


func _stream(name: String) -> AudioStream:
	if _streams.has(name):
		return _streams[name]
	var path: String = "res://assets/sfx/%s.wav" % name
	var s: AudioStream = load(path) if ResourceLoader.exists(path) else _placeholder(name)
	_streams[name] = s
	return s


## A stand-in sound: a falling or rising tone mixed with noise, quick attack, fading out.
static func _placeholder(name: String) -> AudioStreamWAV:
	if not RECIPES.has(name):
		return null
	var r: Array = RECIPES[name]
	var n: int = int(float(r[0]) * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name)
	for i: int in n:
		var k: float = float(i) / n
		phase += lerpf(float(r[1]), float(r[2]), k) / RATE
		var tone: float = 1.0 if fmod(phase, 1.0) < 0.5 else -1.0
		var v: float = lerpf(tone, rng.randf_range(-1.0, 1.0), float(r[3]))
		var env: float = minf(1.0, k * 60.0) * pow(1.0 - k, 2.2)
		data.encode_s16(i * 2, int(clampf(v * env, -1.0, 1.0) * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	return w
