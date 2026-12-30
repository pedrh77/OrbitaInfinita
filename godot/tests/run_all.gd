extends SceneTree

const Model := preload("res://core/flight_model.gd")
const Generator := preload("res://world/sector_generator.gd")
const Stream := preload("res://core/sector_stream.gd")
const Progress := preload("res://core/progress.gd")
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
	_check_exploration_routes()
	_check_stream()
	_check_save()
	_check_loss_reasons()
	await _check_scene()
	print("Resultado da V2: %d falhas" % failures)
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
		bounded = bounded and sector.size() <= 13 and sector[0] == origin
		if sector.size() != repeat.size():
			stable = false
			break
		for index in sector.size():
			stable = stable and sector[index].kind == repeat[index].kind
			stable = stable and sector[index].position_at(0.0).is_equal_approx(repeat[index].position_at(10.0))
	_check(stable, "Mil setores repetíveis por seed e ID, mesmo com outro instante de ativação")
	_check(bounded, "Quantidade limitada de entidades por setor")


func _check_exploration_routes() -> void:
	var reachable := true
	var straight_misses := true
	var events := {}
	for seed_value in [100001, 123456, 277721, 624019, 950817]:
		for level in range(1, 33):
			for x in [38.0, 102.0, 142.0, 220.0, 298.0, 338.0, 402.0]:
				var origin := Model.Entity.new(Vector2(x, 475.0), 28.0 + level % 12)
				var model := Model.new()
				model.reset(origin)
				model.entities = Generator.generate(seed_value, level, origin, 0.0)
				var vertical := Model.Prediction.new()
				for power in [0.2, 0.4, 0.7, 1.0]:
					model.predict(-PI / 2, power, vertical)
					if vertical.impact != null and vertical.impact.target:
						straight_misses = false
				for entity in model.entities:
					if not entity.discovery.is_empty():
						events[entity.discovery] = true
					if not entity.target:
						continue
					var result := Model.Prediction.new()
					var direction := model.ship.position.angle_to_point(entity.center)
					for offset in [0.0, -0.04, 0.04, -0.08, 0.08, -0.13, 0.13]:
						model.predict(direction + offset, 0.4, result)
						if result.impact == entity:
							break
					if result.impact != entity:
						print("ROUTE ", seed_value, " ", level, " ", x, " ", entity.route)
						reachable = false
	_check(reachable, "As três rotas têm um lançamento válido em 1120 configurações")
	_check(straight_misses, "Lançar em linha vertical não alcança um destino nas quatro potências testadas")
	_check(events.has("crystals") and events.has("meteors"), "A geração inclui campo de cristais e chuva de meteoros")


func _check_stream() -> void:
	var stream := Stream.new()
	stream.reset(12345)
	var origin := Model.Entity.new(Vector2(220, 518.4), 39.0)
	var world := stream.prepare(origin, 1, 0.0)
	stream.plan(world, 2)
	for frame in 30:
		stream.advance()
	var landing: Model.Entity
	for candidate in world:
		if candidate.target and candidate.orbit_radius == 0.0:
			landing = candidate
			break
	if landing == null:
		_check(false, "Setor inicial possui alvo que pode ser preparado antecipadamente")
		return
	var at := 8.0
	landing.target = false
	var baseline := Generator.generate(12345, 2, landing, at)
	var next := stream.activate(landing, 2, at, world)
	var equal := next.size() == baseline.size()
	for index in mini(next.size(), baseline.size()):
		equal = equal and next[index].kind == baseline[index].kind
		equal = equal and next[index].position_at(at).distance_to(baseline[index].position_at(at)) < 0.001
	_check(equal and stream.hit_count == 1, "Ativação do setor preparado preserva seed, posição e órbitas do setor síncrono")
	_check(stream.pool.size() <= Stream.MAX_POOL and next[0] == landing and not stream.pool.has(landing),
		"Troca do setor aposenta as entidades antigas e preserva o planeta de pouso")


func _check_save() -> void:
	var progress := Progress.new()
	progress.prefix = "user://orbita-save-test-%d" % Time.get_ticks_usec()
	var imported := progress.import_legacy({
		"coins": 700, "best": 4, "owned": ["cometa", "solar"], "selected": "solar",
		"boosters": 3, "sound": false,
	}, {"choice": "eco", "cap30": true})
	_check(imported and progress.data.best == 4 and progress.data.selected == "solar" and progress.data.boosters == 3
		and progress.data.choice == "eco" and progress.data.cap30, "Migração preserva saldo, recorde, cosmético, itens e qualidade")
	_check(not progress.import_legacy({"coins": 700}) and progress.data.coins == 700, "Segunda migração não duplica ou sobrescreve progresso")
	progress.buy(Progress.ITEMS[0])
	var replay := Progress.new()
	replay.prefix = progress.prefix
	replay.load_progress()
	_check(replay.data.coins == 450 and replay.data.shields == 1, "Compra do Hangar persiste após reabertura")
	var bad := FileAccess.open("%s-%d.json" % [progress.prefix, replay.revision % 2], FileAccess.WRITE)
	bad.store_string("{")
	bad.close()
	replay.load_progress()
	_check(replay.data.coins == 700 and replay.data.selected == "solar", "Salvamento mais recente corrompido recupera a cópia anterior")
	var daily := replay.daily()
	var mission: Dictionary = daily[0]
	replay.record(mission.type, mission.target)
	_check(replay.claim(mission.id) == mission.reward and replay.claim(mission.id) == 0,
		"Missão concluída pode ser recolhida uma única vez")
	replay.data.volume = 35
	replay.data.reducedMotion = true
	replay.data.lightEffects = false
	replay.data.haptics = true
	replay.commit()
	replay.load_progress()
	_check(replay.data.volume == 35 and replay.data.reducedMotion and not replay.data.lightEffects and replay.data.haptics,
		"Preferências de volume, movimento, luz e vibração sobrevivem à reabertura")
	for slot in 2:
		var path := "%s-%d.json" % [progress.prefix, slot]
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _check_loss_reasons() -> void:
	var model := Model.new()
	for kind in [Model.Kind.ASTEROID, Model.Kind.MINE]:
		model.reset(Model.Entity.new(Vector2(220, 518), 39.0))
		model.entities.append(Model.Entity.new(model.ship.position, 8.0, kind))
		model.launch(-PI / 2.0, 0.25)
		model.step(false)
		var expected := Model.Loss.MINE if kind == Model.Kind.MINE else Model.Loss.IMPACT
		_check(model.mode == Model.Mode.LOST and model.loss == expected and model.impact_kind == kind,
			"Perda identifica o obstáculo responsável (%s)" % Model.Kind.keys()[kind])
		model.recover_to_orbit()
		_check(model.mode == Model.Mode.ORBIT and model.loss == Model.Loss.NONE,
			"Recuperação limpa a causa anterior de derrota")
	model.launch(-PI / 2.0, 0.25)
	model.ship.position = Vector2(-150, 150)
	model.step(false)
	_check(model.loss == Model.Loss.OUT_OF_BOUNDS, "Saída do setor tem causa própria")


func _check_scene() -> void:
	var view := Scene.instantiate()
	view.progress.prefix = "user://orbita-scene-test-%d" % Time.get_ticks_usec()
	root.add_child(view)
	view.sound.enabled = false
	await process_frame
	var point_on_button: Vector2 = view.play_button.get_global_rect().get_center()
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = point_on_button
	mouse.pressed = true
	root.push_input(mouse, true)
	mouse = mouse.duplicate()
	mouse.pressed = false
	root.push_input(mouse, true)
	_check(view.screen == view.Screen.PLAY, "O botão Iniciar viagem da tela inicial inicia a viagem pelo ponteiro")
	view._begin(12345)
	var target: Model.Entity = view.model.entities[1]
	for entity: Model.Entity in view.model.entities:
		if entity.kind >= Model.Kind.BOOST:
			entity.used = true
	var direction: Vector2 = target.center - view.model.ship.position
	var point := Vector2(220, 460)
	view._press(0, point)
	view._release(0)
	_check(view.model.mode == Mode.ORBIT, "Toque curto não lança a nave")
	view._press(0, point)
	view._drag(0, point + direction.normalized() * 75.0)
	view._drag(0, point)
	view._release(0)
	_check(view.model.mode == Mode.ORBIT, "Voltar ao ponto inicial cancela a mira")
	view._press(0, point)
	view._drag(0, point + direction.normalized() * 75.0)
	view._process(1.0 / 60.0)
	_check(view.prediction.impact == target and not view.aim_status.text.contains("Pouso previsto")
		and not view.aim_status.text.contains("poeira"), "A mira da partida não revela o resultado ou a recompensa")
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
	_check(view.progress.data.best == 1 and view.progress.data.coins == 5, "Pouso perfeito concede poeira e grava recorde")
	view._pause_game()
	view._open_sheet("Hangar")
	var hangar: Node = view.sheet_rows.get_child(view.sheet_rows.get_child_count() - 1)
	_check(view.sheet.visible and hangar.tiles.get_child_count() == 9, "Hangar abre com os nove cartões de nave")
	view.progress.credit(300)
	view._open_sheet("Hangar")
	hangar = view.sheet_rows.get_child(view.sheet_rows.get_child_count() - 1)
	var starting_coins: int = view.progress.data.coins
	hangar.tiles.get_child(1).pressed.emit()
	hangar.primary.pressed.emit()
	hangar.cancel.pressed.emit()
	_check(view.progress.data.coins == starting_coins and view.progress.data.selected == "cometa"
		and not view.progress.data.owned.has("solar"), "Prévia e cancelamento não compram nem equipam")
	hangar.primary.pressed.emit()
	hangar.primary.pressed.emit()
	_check(view.progress.data.coins == starting_coins - 120 and view.progress.data.selected == "cometa"
		and view.progress.data.owned.has("solar"), "Compra confirmada libera a nave sem equipá-la")
	hangar = view.sheet_rows.get_child(view.sheet_rows.get_child_count() - 1)
	hangar.primary.pressed.emit()
	_check(view.progress.data.coins == starting_coins - 120 and view.progress.data.selected == "solar",
		"Equipar uma nave adquirida não cobra novamente")
	view.progress.credit(-180)
	view._open_sheet("Missões")
	_check(view.progress.daily().size() == 6 and view.sheet_rows.get_child_count() == 6, "Painel exibe as seis missões")
	view._close_sheet()
	view._confirm_quit()
	view._quit_run()
	_check(view.progress.data.coins == 4 and view.progress.data.runs == 1, "Desistência aplica penalidade e registra a viagem")
	var reopened := Progress.new()
	reopened.prefix = view.progress.prefix
	reopened.load_progress()
	_check(reopened.data.atlas.has("biome-0") and reopened.data.history.size() == 1
		and reopened.data.history[0].layout == Generator.LAYOUT_VERSION
		and reopened.data.history[0].dust == 4 and not reopened.data.history[0].ghost.is_empty(),
		"Atlas, histórico e trajetória do primeiro pouso persistem")
	_check(view.details.text.contains("1 perfeitos") and view.details.text.contains("Melhor combo ×1")
		and view.details.text.contains("5 poeira obtida") and view.details.text.contains("Novo recorde"),
		"Resumo mostra precisão, combo, poeira bruta e recorde")
	_check(view.trip_result.visible and view.trip_result.get_child_count() == 1,
		"Resumo mostra apenas destinos visitados nesta viagem")
	view._show_menu()
	var old_route: Dictionary = reopened.data.history[0].duplicate(true)
	old_route.layout = 0
	view.progress.data.history.push_back(old_route)
	view._open_sheet("Viagens")
	var previous: Control = view.sheet_rows.get_child(view.sheet_rows.get_child_count() - 1).get_child(0)
	_check(previous.get_child(previous.get_child_count() - 1).text == "Rota de uma versão anterior",
		"Viagem antiga fica legível sem oferecer replay incompatível")
	var before_offline: int = view.progress.data.coins
	view._show_ad("dust")
	_check(view.progress.data.coins == before_offline and view.ad_context.is_empty(),
		"Anúncio sem plugin não altera saldo nem abre transação")
	view._open_sheet("Configurações")
	view._toggle_visual()
	_check(view.classic_visual and view.classic_title.visible and not view.orbital_title.visible
		and view.progress.data.classicVisual, "Ajustes restauram a arte clássica e guardam a opção")
	view._toggle_visual()
	view._show_menu()
	_check_training(view)
	_check_recovery(view)
	_check_upgrade(view)
	for slot in 2:
		var path := "%s-%d.json" % [view.progress.prefix, slot]
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	view.free()


func _check_upgrade(view: Node) -> void:
	view.progress.data.boosters = 0
	view._begin(882731)
	for landing in 5:
		var target: Model.Entity = view.model.entities[1]
		var launch: Vector2 = view.model.ship.position
		view.model.launch(launch.angle_to_point(target.center), 0.4)
		for frame in 90:
			view._process(1.0 / 60.0)
			if view.model.score > landing or view.screen != view.Screen.PLAY:
				break
	_check(view.model.score == 5 and view.screen == view.Screen.UPGRADE, "Quinto pouso oferece melhorias em órbita")
	_check(view.action.disabled and not view.model.expanded_preview, "Confirmação de melhoria exige seleção")
	view.upgrade_panel.options[1].pressed.emit()
	_check(not view.action.disabled and not view.model.expanded_preview, "Selecionar melhoria não aplica o efeito")
	view.action.pressed.emit()
	_check(view.model.expanded_preview and view.screen == view.Screen.PLAY,
		"Mira avançada ativa a previsão estendida e retoma a viagem")
	view._begin(882731)
	_check(not view.model.expanded_preview and view.chosen_upgrades.is_empty(),
		"Melhorias temporárias são removidas na próxima viagem")


func _check_training(view: Node) -> void:
	view.progress.data.shields = 2
	view.progress.data.boosters = 3
	var before: Dictionary = view.progress.data.duplicate(true)
	var revision: int = view.progress.revision
	view._begin_training()
	for index in 2:
		var from := Vector2(220, 460)
		var target: Model.Entity = view.model.entities[1]
		var angle: Vector2 = (target.center - view.model.ship.position).normalized()
		view._press(0, from)
		view._drag(0, from + angle * 60.0)
		view._process(1.0 / 60.0)
		_check(view.aim_plate.visible and view.aim_status.text == "Pouso previsto",
			"Treino mostra potência e resultado textual durante a mira no salto %d" % (index + 1))
		view._release(0)
		for frame in 120:
			view._process(1.0 / 60.0)
			if view.model.score > index or view.screen != view.Screen.PLAY:
				break
	_check(view.screen == view.Screen.OVER and view.model.score == 2 and view.heading.text == "Treino concluído",
		"Treino tem dois saltos alcançáveis com o integrador real")
	_check(view.progress.data == before and view.progress.revision == revision and view.ad_context.is_empty(),
		"Treino concluído preserva poeira, itens, missões, recorde, viagens e anúncios")
	view._primary_action()
	_check(view.training and view.model.score == 0 and view.screen == view.Screen.PLAY,
		"Um toque repete o treino sem voltar ao menu")
	view._press(0, Vector2(220, 460))
	view._drag(0, Vector2(220, 540))
	view._release(0)
	for frame in 60:
		view._process(1.0 / 60.0)
		if view.screen == view.Screen.OVER:
			break
	_check(view.screen == view.Screen.OVER and view.details.text.contains("colidiu") and view.progress.data.shields == 2,
		"Falha do treino explica a colisão sem consumir escudo")
	view._primary_action()
	view._press(0, Vector2(220, 460))
	view._pause_game()
	view._show_menu()
	_check(not view.training and view.active_pointer == view.NO_POINTER
		and view.progress.data == before and view.progress.revision == revision,
		"Sair do treino com a mira cancelada conserva o progresso")


func _check_recovery(view: Node) -> void:
	view.progress.data.shields = 1
	view.progress.data.boosters = 0
	var previous_runs: int = view.progress.data.runs
	view._begin(12345)
	view.model.launch(PI / 2.0, 0.25)
	for frame in 16:
		view._process(1.0 / 60.0)
		if view.model.mode != Model.Mode.FLIGHT:
			break
	_check(view.screen == view.Screen.PLAY and view.model.mode == Model.Mode.ORBIT
		and view.model.loss == Model.Loss.NONE and view.progress.data.shields == 0
		and view.progress.data.runs == previous_runs, "Escudo resolve a colisão antes do resumo da derrota")
	view.model.launch(PI / 2.0, 0.25)
	for frame in 16:
		view._process(1.0 / 60.0)
		if view.screen == view.Screen.OVER:
			break
	_check(view.details.text.contains("colidiu") and view.progress.data.runs == previous_runs + 1,
		"Viagem sem escudo registra a derrota uma vez e exibe a causa")
	view.ad_context = "continue"
	view.ad_id = 88
	view.ad_run = view.run_serial
	view._ad_result("88", true, true)
	view._ad_result("88", true, true)
	_check(view.screen == view.Screen.PLAY and view.continued and view.model.loss == Model.Loss.NONE
		and view.progress.data.runs == previous_runs + 1,
		"Continuação simulada limpa a derrota sem recontar a viagem")
