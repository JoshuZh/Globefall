extends StaticBody3D
## Training dummy for M1 shooting. The host applies damage; clients show the
## HP from snapshots. Refills when emptied and counts the knockdown.

var max_hp: float = 300.0
var hp: float = 300.0
var knockdowns: int = 0
@onready var _label: Label3D = $Label


func take_damage(amount: float) -> void:
	hp -= amount
	if hp <= 0.0:
		knockdowns += 1
		hp = max_hp


func set_remote(p_hp: float, p_knockdowns: int) -> void:
	hp = p_hp
	knockdowns = p_knockdowns


func _process(_delta: float) -> void:
	_label.text = "DUMMY  %d / %d\nknockdowns %d" % [ceili(hp), int(max_hp), knockdowns]
