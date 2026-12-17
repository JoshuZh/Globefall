extends RefCounted
## Sydney's heatwave: every shot heats the gun; at 100 it jams for a moment.
## It cools once you stop firing. Numbers come from the city's weather.


static func can_fire(p: Variant) -> bool:
	return p.jam <= 0.0


static func on_shot(p: Variant, weather: Dictionary) -> void:
	p.heat = minf(100.0, p.heat + float(weather.get("heat_per_shot", 0.0)))
	p.since_shot = 0.0
	if p.heat >= 100.0:
		p.jam = float(weather.get("jam_seconds", 1.5))


static func step(p: Variant, weather: Dictionary, delta: float) -> void:
	p.since_shot += delta
	p.jam = maxf(0.0, p.jam - delta)
	if p.since_shot >= float(weather.get("cool_delay", 0.3)):
		p.heat = maxf(0.0, p.heat - float(weather.get("cool_per_second", 35.0)) * delta)
