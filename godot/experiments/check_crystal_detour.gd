extends SceneTree

const Model := preload("res://core/flight_model.gd")
const Generator := preload("res://world/sector_generator.gd")
const Detour := preload("res://experiments/crystal_detour.gd")


func _initialize() -> void:
	var attempts := 0
	var proposed := 0
	for seed_value in range(100000, 100032):
		for level in [3, 11, 19]:
			attempts += 1
			var origin := Model.Entity.new(Vector2(220, 518), 39)
			var entities := Generator.generate(seed_value, level, origin, 0.0)
			var reserve: Model.Entity = entities.back()
			var original := reserve.center
			var proposal := Detour.propose(seed_value, level, entities, 0.0)
			if reserve.center != original or proposal != Detour.propose(seed_value, level, entities, 0.0):
				push_error("A busca mudou o mapa ou deixou de ser determinística")
				quit(1)
				return
			if proposal.is_empty():
				continue
			proposed += 1
			reserve.center = proposal.position
			var model := Model.new()
			model.reset(origin)
			model.entities = entities
			model.launch(proposal.angle, proposal.charge)
			for step in Model.PREVIEW_STEPS:
				model.step(false)
				if model.mode != Model.Mode.FLIGHT:
					break
			if not reserve.used or model.current != proposal.destination:
				push_error("O desvio precisa coletar a reserva e pousar sem melhoria")
				quit(1)
				return
	print("Desvios validados: %d / %d; mantendo a posição original nos demais." % [proposed, attempts])
	quit(0 if proposed > 0 else 1)
