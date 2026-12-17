extends RefCounted
## Photocard grade from clear time and Doom (docs/cities.md). Grades are
## checked in order; the first whose limits both hold wins.


static func grade(minutes: float, doom: float, grades: Array) -> String:
	for g: Dictionary in grades:
		if minutes <= float(g.get("max_minutes", INF)) and doom <= float(g.get("max_doom", INF)):
			return str(g.get("grade", "C"))
	return "C" if grades.is_empty() else str(grades[-1].get("grade", "C"))
