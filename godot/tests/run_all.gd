extends SceneTree

const Model := preload("res://core/flight_model.gd")
const Generator := preload("res://world/sector_generator.gd")
const Scene := preload("res://main.tscn")
const Kind := Model.Kind
const Mode := Model.Mode
const TOLERANCE := 0.03

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/legacy_flight.json"))
	_check(cases.size() == 2, "Carrega as duas fixtures do JavaScript")
	for sample: Dictionary in cases:
		_check_legacy(sample)
	_check_clock()
	_check_sectors()
	_check_scene()
	print("Resultado do spike: %d falhas" % failures)
	quit(1 if failures else 0)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _from_legacy(sample: Dictionary) -> Model:
	var model := Model.new()
	model.ship.position = Vector2(sample.ship.x, sample.ship.y)
	model.reset_interpolation()
	for item: Dictionary in sample.planets:
		var orbit: Dictionary = item.orbitMotion
		var planet := Model.Entity.new(Vector2(orbit.cx, orbit.cy), item.r)
		planet.target = item.target
		planet.orbit_angle = orbit.angle
		planet.orbit_speed = orbit.speed
		planet.orbit_radius = orbit.radius
		model.entities.append(planet)
	var kinds := {"nebula": Kind.NEBULA, "solarWind": Kind.WIND, "gravityRift": Kind.RIFT, "boostGate": Kind.BOOST}
	for item: Dictionary in sample.phenomena:
		var phenomenon := Model.Entity.new(Vector2(item.x, item.y), item.r, kinds[item.type])
		phenomenon.direction = item.get("direction", 1.0)
		model.entities.append(phenomenon)
	return model


func _check_legacy(sample: Dictionary) -> void:
	var model := _from_legacy(sample)
	var result := Model.Prediction.new()
	model.predict(sample.ship.aimAngle, sample.charge, result)
	var outcome := "open" if result.impact == null else ("safe" if result.impact.target else "danger")
	_check(outcome == sample.outcome and result.points.size() == int(sample.steps), "Desfecho e passo da colisão equivalentes ao legado")
	var highest_error := 0.0
	for point: Array in sample.samples:
		var step := int(point[0])
		if step > result.points.size():
			highest_error = INF
			break
		var expected := Vector2(point[1], point[2])
		highest_error = maxf(highest_error, expected.distance_to(result.points[step - 1]))
	_check(highest_error <= TOLERANCE, "Trajetória JS × Godot, maior erro %.6f px" % highest_error)
	_check(not model.entities.back().used and model.world_time == 0.0 and model.score == 0, "Previsão não altera a simulação")
	for fps in [20, 30, 60, 90, 120]:
		var run := _from_legacy(sample)
		run.launch(sample.ship.aimAngle, sample.charge)
		for frame in fps:
			run.advance_frame(1.0 / fps, false)
			if run.score > 0 or run.mode == Mode.LOST:
				break
		_check(run.score == 1 and run.streak == 1 and run.landing_reward == 5 and run.entities.back().used, "Mesmo pouso, bônus e portal a %d Hz" % fps)
	var flight := _from_legacy(sample)
	flight.launch(sample.ship.aimAngle, sample.charge)
	var drift := 0.0
	for index in result.points.size() - 1:
		flight.step(false)
		drift = maxf(drift, flight.ship.position.distance_to(result.points[index]))
	_check(drift <= TOLERANCE, "Amostras da previsão coincidem com o voo, erro %.6f px" % drift)


func _check_clock() -> void:
	var aiming := Model.new()
	var normal := Model.new()
	for model: Model in [aiming, normal]:
		model.camera_target = -150
		for index in 60:
			model.advance_frame(1.0 / 60.0, model == aiming)
	_check(is_equal_approx(aiming.world_time, 0.18) and is_equal_approx(aiming.elapsed, 1.0), "Mira desacelera somente o relógio do mundo")
	_check(is_equal_approx(aiming.camera_y, normal.camera_y), "Câmera usa o mesmo tempo real com e sem mira")
	var snapshot := aiming.world_time
	_check(not aiming.advance_frame(5.0, true) and aiming.world_time == snapshot and aiming.accumulator == 0.0, "Interrupção longa descarta backlog e não avança")


func _check_sectors() -> void:
	var origin := Model.Entity.new(Vector2(220, 518.4), 39)
	var stable := true
	var bounded := true
	for level in range(1, 1001):
		var sector := Generator.generate(12345, level, origin, 0.0)
		var repeat := Generator.generate(12345, level, origin, 10.0)
		bounded = bounded and sector.size() <= 11 and sector[0] == origin
		if sector.size() != repeat.size():
			stable = false
			break
		for index in sector.size():
			stable = stable and sector[index].kind == repeat[index].kind
			stable = stable and sector[index].position_at(0.0).is_equal_approx(repeat[index].position_at(10.0))
	_check(stable, "Mil setores repetíveis por seed e ID, mesmo com outro instante de ativação")
	_check(bounded, "Quantidade limitada de entidades por setor")


func _check_scene() -> void:
	var view := Scene.instantiate()
	root.add_child(view)
	view._begin(12345)
	var target: Model.Entity = view.model.entities[1]
	var direction: Vector2 = target.center - view.model.ship.position
	var point := Vector2(220, 460)
	view._press(0, point)
	view._drag(0, point + direction.normalized() * 75.0)
	view._release(1)
	_check(view.model.mode == Mode.ORBIT and view.active_pointer == 0, "Segundo dedo não lança a nave")
	view._cancel(0)
	view._release(0)
	_check(view.model.mode == Mode.ORBIT, "Cancelar o toque evita lançamento")
	view._press(0, point)
	view._drag(0, point + direction.normalized() * 75.0)
	view._release(0)
	_check(view.model.mode == Mode.FLIGHT, "Arrastar e soltar lança a nave")
	view._pause_game()
	var position: Vector2 = view.model.ship.position
	view._process(1.0)
	_check(view.model.ship.position == position and view.model.accumulator == 0.0, "Pausa mantém a nave em posição")
	view._resume_game()
	for frame in 90:
		view._process(1.0 / 60.0)
		if view.model.score:
			break
	_check(view.model.score == 1 and view.model.current == target and view.model.entities[1] != target, "Pouso repõe o setor e atualiza a partida")
	view.free()
