extends RefCounted

const Model := preload("res://core/flight_model.gd")
const FIRST_TARGET := Vector2(220.0, 302.0)
const LAST_TARGET := Vector2(334.0, 127.0)


static func add_target(model: Model) -> void:
	var first := model.score == 0
	var target := Model.Entity.new(FIRST_TARGET if first else LAST_TARGET, 39.0 if first else 31.0)
	target.target = true
	target.tint = Color("#66efce") if first else Color("#829aff")
	model.entities.assign([model.current, target])


static func hint(landings: int) -> String:
	if landings == 0:
		return "Mire para cima. Solte ao prever um pouso."
	return "Mire à direita. Menos força ajuda no pouso perfeito."
