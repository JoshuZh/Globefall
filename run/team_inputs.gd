extends RefCounted
## What players do through their inputs during the wave set (host): hold E
## by a downed teammate to revive them (or they bleed out and leave a
## ghost), and press G to ready up between waves. `s` is the wave session.


static func revive_step(s: Node, delta: float, inputs: Dictionary) -> void:
	var death: Dictionary = s.rules.get("death", {})
	var need: float = float(death.get("revive_seconds", 4.0)) * preload("res://run/modifiers.gd").get_fx("revive_mult")
	var reach: float = float(death.get("revive_range", 2.2))
	for p: Node3D in s.players.get_children():
		if not p.downed:
			continue
		var helped: bool = false
		var helper: int = 0
		for q: Node3D in s.standing_players():
			var input: PlayerInput = inputs.get(q.peer_id)
			if input != null and input.interact and q.position.distance_to(p.position) <= reach:
				helped = true
				helper = q.peer_id
		if helped:
			p.revive += delta
			if p.revive >= need:
				p.revive_up(float(death.get("revive_hp_fraction", 0.5)))
				_story(s).add(helper, "revives")
		else:
			p.revive = 0.0
			p.bleed += delta
			if p.bleed >= float(death.get("bleed_out_seconds", 20.0)):
				p.bleed_out()
				_story(s).add(p.peer_id, "deaths")
				if s.city != null:
					s.city.ghosts.drop(p)  # leaves 25% cash and XP behind


static func ready_step(s: Node, inputs: Dictionary) -> void:
	for p: Node in s.players.get_children():
		var input: PlayerInput = inputs.get(p.peer_id)
		if input != null and input.ready:
			s.ready_peers[p.peer_id] = true
	s.ready_count = s.ready_peers.size()
	if s.ready_count >= s.players.get_child_count() and s.players.get_child_count() > 0:
		s.timer = minf(s.timer, 3.0)


static func _story(s: Node) -> Node:
	return s.get_parent().get_node("Story")
