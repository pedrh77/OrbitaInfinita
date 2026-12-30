extends Node2D

const Model := preload("res://core/flight_model.gd")
const Progress := preload("res://core/progress.gd")
const Audio := preload("res://core/flight_audio.gd")
const SectorStream := preload("res://core/sector_stream.gd")
const DISPLAY_FACE := preload("res://assets/fonts/SpaceGrotesk.ttf")
const Kind := Model.Kind
const Mode := Model.Mode
const SIZE := Model.FIELD_SIZE
const FONT_COLOR := Color("#f0f1ff")
const MUTED := Color("#abb5d7")
const ACCENT := Color("#a997ff")
const MINT := Color("#88f3d2")
const PANEL_COLOR := Color("#10172a")
const HAIRLINE := Color("#3a4665")
const AIM_INTERVAL := 0.05
const NO_POINTER := -3
const KEYBOARD := -2
const MOUSE := -1
const ATLAS_PATH := "res://assets/flight_atlas.png"
const PLANET_CELL := Rect2(0, 0, 64, 64)
const PARTICLE_CELL := Rect2(64, 0, 64, 64)
const CRYSTAL_CELL := Rect2(128, 0, 64, 64)

enum Screen { MENU, PLAY, PAUSED, OVER, QUIT }

var model := Model.new()
var progress := Progress.new()
var sound := Audio.new()
var sectors := SectorStream.new()
var atlas: Texture2D
var atlas_requested := false
var menu_frames := 0
var prepared_seed := 0
var prepared_world: Array[Model.Entity] = []
var next_prediction_prefetch := 0.0
var flight_prefetch_attempts := 0
var platform: Object
var privacy_required := false
var platform_started := false
var migration_pending := false
var migration_failed := false
var ad_context := ""
var ad_id := 0
var ad_run := 0
var run_serial := 0
var continued := false
var prediction := Model.Prediction.new()
var screen := Screen.MENU
var active_pointer := NO_POINTER
var aim_start := Vector2.ZERO
var angle := -PI / 2.0
var charge := 0.35
var preview_remaining := 0.0
var run_seed := 0
var shown_score := 0
var run_best := 0
var run_dust := 0
var shield_used := false
var race_target := 0
var race_left := 0.0
var race_reward := 0
var message := ""
var message_left := 0.0
var star_tiles: Array[ImageTexture] = []
var glow: GradientTexture2D
var trail := PackedVector2Array()
var recent_planets: Array[Dictionary] = []
var last_planet: Model.Entity
var wake_skip := 0
var particle_pool: Array[Vector2] = []
var particle_origin := Vector2.ZERO
var particle_age := 1.0
var particle_count := 0
var hud: Label
var hint: Label
var hud_plate: Panel
var hint_plate: Panel
var overlay: CenterContainer
var heading: Label
var details: Label
var action: Button
var exit_button: Button
var pause_button: Button
var bank: Label
var controls: Dictionary = {}
var panel: PanelContainer
var home: Control
var play_button: Button
var home_best: Label
var home_dust: Label
var display_bold: FontVariation
var sheet: PanelContainer
var sheet_title: Label
var sheet_note: Label
var sheet_rows: VBoxContainer
var scroll: ScrollContainer
var sheet_name := ""
var hangar_tab := 0
var quality := "balanced"
var average_delta := 1.0 / 60.0
var slow_time := 0.0
var good_time := 0.0
var landscape := false


func _ready() -> void:
	progress.load_progress()
	display_bold = FontVariation.new()
	display_bold.base_font = DISPLAY_FACE
	display_bold.variation_opentype = {"wght": 700}
	sound.enabled = progress.data.sound
	_apply_quality(progress.data.choice if progress.data.choice != "auto" else "balanced")
	model.collected.connect(_collect)
	model.phase_consumed.connect(func() -> void: _notice("Fase quântica ativada"))
	_prepare_particles()
	_build_sky()
	_build_interface()
	landscape = _is_landscape()
	get_viewport().size_changed.connect(_resize)
	_show_menu()
	_connect_platform()


func _exit_tree() -> void:
	if is_instance_valid(sound) and sound.get_parent() == null:
		sound.free()


func _build_sky() -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, Color.WHITE)
	gradient.set_color(1, Color(1, 1, 1, 0))
	glow = GradientTexture2D.new()
	glow.gradient = gradient
	glow.width = 96
	glow.height = 96
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1.0, 0.5)


func _prepare_star_tile() -> void:
	if star_tiles.size() >= 3:
		return
	var group := star_tiles.size()
	var image := Image.create(int(SIZE.x), int(SIZE.y), false, Image.FORMAT_RGBA8)
	var random := RandomNumberGenerator.new()
	random.seed = 9137
	for index in 116:
		var point := Vector2(random.randf() * SIZE.x, random.randf() * SIZE.y)
		if index % 3 != group:
			continue
		var radius := 1.4 if index % 13 == 0 else 0.75
		var brightness := 0.18 + 0.12 * (index % 5)
		for y in range(floori(point.y) - 1, floori(point.y) + 3):
			for x in range(floori(point.x) - 1, floori(point.x) + 3):
				var coverage := clampf(radius + 0.5 - point.distance_to(Vector2(x + 0.5, y + 0.5)), 0, 1)
				if coverage > 0:
					image.set_pixel(posmod(x, int(SIZE.x)), posmod(y, int(SIZE.y)),
						Color(0.71, 0.78, 1.0, brightness * coverage))
	star_tiles.append(ImageTexture.create_from_image(image))
	queue_redraw()


func _build_interface() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud_plate = Panel.new()
	hud_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_plate.add_theme_stylebox_override("panel", _surface(Color(0.06, 0.10, 0.18, 0.90), HAIRLINE, 14))
	hud_plate.position = Vector2(14, 12)
	hud_plate.size = Vector2(291, 57)
	layer.add_child(hud_plate)
	hud = _label(17, FONT_COLOR)
	hud.add_theme_font_override("font", display_bold)
	hud.position = Vector2(26, 19)
	layer.add_child(hud)
	bank = _label(13, MUTED)
	bank.position = Vector2(26, 43)
	layer.add_child(bank)
	hint_plate = Panel.new()
	hint_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_plate.add_theme_stylebox_override("panel", _surface(Color(0.06, 0.10, 0.18, 0.90), HAIRLINE, 14))
	hint_plate.position = Vector2(41, SIZE.y - 52)
	hint_plate.size = Vector2(SIZE.x - 82, 37)
	layer.add_child(hint_plate)
	hint = _label(14, MUTED)
	hint.position = Vector2(0, SIZE.y - 42)
	hint.size.x = SIZE.x
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layer.add_child(hint)
	pause_button = _button("Pausar")
	pause_button.position = Vector2(SIZE.x - 107, 12)
	pause_button.size = Vector2(88, 42)
	pause_button.pressed.connect(_pause_game)
	layer.add_child(pause_button)
	overlay = CenterContainer.new()
	overlay.size = SIZE
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(overlay)
	_build_home()
	panel = PanelContainer.new()
	panel.custom_minimum_size.x = SIZE.x - 52
	var surface := _surface(PANEL_COLOR, HAIRLINE, 22)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		surface.set_content_margin(side, 23.0)
	panel.add_theme_stylebox_override("panel", surface)
	overlay.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 17)
	panel.add_child(column)
	heading = _label(31, FONT_COLOR)
	heading.add_theme_font_override("font", display_bold)
	details = _label(16, MUTED)
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for label in [heading, details]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(label)
	action = _button("Jogar")
	_primary(action)
	action.pressed.connect(_primary_action)
	column.add_child(action)
	exit_button = _button("Voltar ao menu")
	exit_button.pressed.connect(_show_menu)
	column.add_child(exit_button)
	for item: Array in [["Hangar", _open_sheet.bind("Hangar")],
		["Missões", _open_sheet.bind("Missões")], ["Configurações", _open_sheet.bind("Configurações")],
		["Desistir", _confirm_quit], ["Cancelar", _pause_menu], ["Continuar com anúncio", _show_ad.bind("continue")]]:
		var button := _button(item[0])
		button.pressed.connect(item[1])
		controls[item[0]] = button
		column.add_child(button)
	_build_sheet(surface)


func _build_home() -> void:
	home = Control.new()
	home.custom_minimum_size = SIZE
	home.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(home)
	var title := _label(55, FONT_COLOR)
	title.text = "Órbita\nInfinita"
	title.add_theme_font_override("font", display_bold)
	title.add_theme_constant_override("line_spacing", -13)
	_place(home, title, Rect2(25, 39, 320, 154))
	var description := _label(15, MUTED)
	description.text = "Mire. Lance. Pouse no próximo planeta."
	_place(home, description, Rect2(28, 176, 384, 25))
	var settings := _button("Ajustes")
	settings.custom_minimum_size.y = 38
	settings.add_theme_font_size_override("font_size", 13)
	settings.pressed.connect(_open_sheet.bind("Configurações"))
	_place(home, settings, Rect2(326, 38, 88, 38))
	var stats := Panel.new()
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.add_theme_stylebox_override("panel", _surface(Color("#111b30"), HAIRLINE, 17))
	_place(home, stats, Rect2(26, 461, 388, 77))
	home_best = _stat(stats, "RECORDE", 17)
	home_dust = _stat(stats, "POEIRA ESTELAR", 210)
	var rule := ColorRect.new()
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.color = HAIRLINE
	_place(stats, rule, Rect2(195, 15, 1, 46))
	play_button = _button("Jogar")
	_primary(play_button)
	play_button.add_theme_font_size_override("font_size", 22)
	play_button.pressed.connect(_primary_action)
	_place(home, play_button, Rect2(26, 555, 388, 62))
	for item: Array in [["Hangar", 26], ["Missões", 226]]:
		var button := _button(item[0])
		button.pressed.connect(_open_sheet.bind(item[0]))
		_place(home, button, Rect2(item[1], 630, 188, 49))


func _stat(card: Control, title: String, x: float) -> Label:
	var caption := _label(12, MUTED)
	caption.text = title
	_place(card, caption, Rect2(x, 9, 155, 20))
	var value := _label(26, FONT_COLOR)
	value.add_theme_font_override("font", display_bold)
	_place(card, value, Rect2(x, 28, 157, 39))
	return value


func _place(parent: Control, control: Control, bounds: Rect2) -> void:
	parent.add_child(control)
	control.position = bounds.position
	control.size = bounds.size


func _build_sheet(surface: StyleBoxFlat) -> void:
	sheet = PanelContainer.new()
	sheet.custom_minimum_size = Vector2(SIZE.x - 52, 565)
	sheet.add_theme_stylebox_override("panel", surface)
	sheet.hide()
	overlay.add_child(sheet)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	sheet.add_child(column)
	sheet_title = _label(26, FONT_COLOR)
	sheet_title.add_theme_font_override("font", display_bold)
	column.add_child(sheet_title)
	sheet_note = _label(14, MUTED)
	sheet_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(sheet_note)
	scroll = ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	sheet_rows = VBoxContainer.new()
	sheet_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_rows.add_theme_constant_override("separation", 7)
	scroll.add_child(sheet_rows)
	var back := _button("Voltar")
	back.pressed.connect(_close_sheet)
	column.add_child(back)


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", DISPLAY_FACE)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _style(color: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	return style


func _surface(color: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := _style(color, radius)
	style.border_color = border
	style.set_border_width_all(1)
	return style


func _button(copy: String) -> Button:
	var button := Button.new()
	button.text = copy
	button.custom_minimum_size.y = 46
	button.add_theme_font_override("font", display_bold)
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_stylebox_override("normal", _surface(Color("#17223c"), HAIRLINE, 13))
	button.add_theme_stylebox_override("hover", _surface(Color("#222f50"), ACCENT, 13))
	button.add_theme_stylebox_override("pressed", _surface(Color("#121b30"), ACCENT, 13))
	button.add_theme_stylebox_override("disabled", _surface(Color("#141a29"), Color("#2a3349"), 13))
	var focus := _style(Color.TRANSPARENT, 12)
	focus.border_color = ACCENT
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)
	return button


func _primary(button: Button) -> void:
	button.add_theme_stylebox_override("normal", _style(MINT, 16))
	button.add_theme_stylebox_override("hover", _style(Color("#b0ffe6"), 16))
	button.add_theme_stylebox_override("pressed", _style(Color("#60d6b2"), 16))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, Color("#0b241f"))


func _show_menu() -> void:
	screen = Screen.MENU
	menu_frames = 0
	sound.stop_music()
	_reset_aim()
	_update_hud()
	sheet_name = ""
	sheet.hide()
	panel.hide()
	home_best.text = str(progress.data.best)
	home_dust.text = str(progress.data.coins)
	home.show()
	overlay.show()
	play_button.grab_focus()
	queue_redraw()
	if migration_pending or migration_failed:
		_show_migration()


func _show_overlay(title: String, copy: String, button: String, can_leave := false) -> void:
	sheet_name = ""
	home.hide()
	sheet.hide()
	panel.show()
	heading.text = title
	details.text = copy
	action.text = button
	exit_button.visible = can_leave
	for section in ["Hangar", "Missões", "Configurações"]:
		controls[section].visible = screen in [Screen.MENU, Screen.PAUSED]
	controls["Desistir"].visible = screen == Screen.PAUSED
	controls["Cancelar"].visible = screen == Screen.QUIT
	controls["Continuar com anúncio"].visible = screen == Screen.OVER and platform != null and not continued
	action.disabled = false
	overlay.show()
	action.grab_focus()
	queue_redraw()


func _primary_action() -> void:
	if migration_pending:
		return
	if migration_failed:
		_begin_migration()
	elif screen == Screen.PAUSED:
		_resume_game()
	elif screen == Screen.QUIT:
		_quit_run()
	else:
		_begin(prepared_seed if prepared_seed != 0 else randi_range(100000, 999999))


func _begin(seed_value: int) -> void:
	_ensure_audio()
	run_seed = seed_value
	run_serial += 1
	shown_score = 0
	run_best = progress.data.best
	run_dust = 0
	shield_used = false
	continued = false
	race_left = 0.0
	message_left = 0.0
	particle_age = 1.0
	trail.clear()
	recent_planets.clear()
	_reset_aim()
	var old_entities := model.entities.duplicate()
	if prepared_seed == seed_value and not prepared_world.is_empty():
		model.reset(prepared_world[0])
		model.entities = prepared_world
		sectors.recycle_previous(old_entities)
	else:
		sectors.release(old_entities)
		if not prepared_world.is_empty():
			sectors.release(prepared_world)
		sectors.reset(run_seed)
		model.reset(_launch_planet())
		model.entities = sectors.prepare(model.current, 1, 0.0)
		sectors.plan(model.entities, 2)
	prepared_seed = 0
	prepared_world = []
	last_planet = model.current
	screen = Screen.PLAY
	overlay.hide()
	sound.start_music()
	_update_hud()


func _pause_game() -> void:
	if screen != Screen.PLAY:
		return
	screen = Screen.PAUSED
	active_pointer = NO_POINTER
	model.reset_interpolation()
	_pause_menu()


func _pause_menu() -> void:
	screen = Screen.PAUSED
	sound.stop_music()
	_update_hud()
	_show_overlay("Em pausa", "Sua nave está à espera.", "Retomar")


func _confirm_quit() -> void:
	screen = Screen.QUIT
	var penalty := mini(progress.data.coins, floori(run_dust * 0.3))
	_show_overlay("Encerrar viagem?", "Você perderá %d de poeira desta viagem." % penalty, "Encerrar viagem")


func _quit_run() -> void:
	var penalty := mini(progress.data.coins, floori(run_dust * 0.3))
	progress.credit(-penalty)
	_finish("Viagem encerrada · −%d poeira" % penalty if penalty else "Viagem encerrada sem perda de poeira.")


func _resume_game() -> void:
	screen = Screen.PLAY
	model.reset_interpolation()
	preview_remaining = 0.0
	overlay.hide()
	sound.start_music()
	_update_hud()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_pause_game()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		_navigate_back()
	elif what == NOTIFICATION_WM_MOUSE_EXIT:
		_cancel(MOUSE)


func _navigate_back() -> void:
	if not sheet_name.is_empty():
		_close_sheet()
	elif screen == Screen.PLAY:
		_pause_game()
	elif screen == Screen.QUIT:
		_pause_menu()
	elif screen == Screen.PAUSED:
		_resume_game()
	elif screen == Screen.OVER:
		_show_menu()


func _is_landscape() -> bool:
	var window_size := get_window().size
	return window_size.x > window_size.y


func _resize() -> void:
	var next_landscape := _is_landscape()
	if landscape != next_landscape:
		landscape = next_landscape
		_pause_game()


func _reset_aim() -> void:
	active_pointer = NO_POINTER
	angle = -PI / 2.0
	charge = 0.35
	preview_remaining = 0.0
	prediction.points.clear()
	prediction.impact = null
	next_prediction_prefetch = 0.0


func _update_hud() -> void:
	var playing := screen == Screen.PLAY
	hud_plate.visible = playing
	hint_plate.visible = playing
	hud.visible = playing
	bank.visible = playing
	hint.visible = playing
	pause_button.visible = playing
	if playing:
		hud.text = "SETOR %02d  /  %d %s" % [model.score + 1, model.score, "POUSO" if model.score == 1 else "POUSOS"]
		bank.text = "Poeira %d   ·   Recorde %d" % [progress.data.coins, progress.data.best]
		_update_hint()


func _update_hint() -> void:
	var next := "Arraste para mirar. Solte para lançar." if model.mode == Mode.ORBIT else "Em voo"
	if race_left > 0.0:
		next = "Corrida estelar · %d pousos · %.1f s" % [race_target - model.score, race_left]
	if message_left > 0.0:
		next = message
	if hint.text != next:
		hint.text = next


func _notice(copy: String) -> void:
	message = copy
	message_left = 2.3
	_update_hint()


func _open_sheet(section: String, feedback := "") -> void:
	var position := scroll.scroll_vertical if sheet_name == section else 0
	sheet_name = section
	home.hide()
	panel.hide()
	sheet.show()
	sheet_title.text = section
	sheet_note.text = feedback if not feedback.is_empty() else "Poeira estelar  ·  %d" % progress.data.coins
	for child in sheet_rows.get_children():
		sheet_rows.remove_child(child)
		child.queue_free()
	match section:
		"Hangar":
			_hangar()
		"Missões":
			var previous_day: String = progress.data.missionDay
			var missions := progress.daily()
			if progress.data.missionDay != previous_day:
				progress.commit()
			for mission: Dictionary in missions:
				_mission_card(mission)
		"Configurações":
			_sheet_button("Som ligado" if progress.data.sound else "Som desligado", _toggle_sound)
			if platform != null and privacy_required:
				_sheet_button("Opções de privacidade", platform.privacyOptions)
			_sheet_button("Política de privacidade", _open_privacy_policy)
			_sheet_heading("Gráficos")
			for option in [["auto", "Automática"], ["eco", "Econômica"], ["balanced", "Balanceada"], ["high", "Alta"]]:
				var label: String = option[1] + (" · Selecionada" if progress.data.choice == option[0] else "")
				_sheet_button(label, _select_quality.bind(option[0]))
			_sheet_button("Limite de 30 FPS · %s" % ("Ligado" if progress.data.cap30 else "Desligado"), _toggle_cap)
			var note := _label(13, MUTED)
			note.text = "O limite de quadros é aplicado no perfil Econômica."
			note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sheet_rows.add_child(note)
			if progress.save_problem:
				_sheet_heading("O último salvamento não pôde ser verificado.")
	scroll.set_deferred("scroll_vertical", position)
	get_viewport().gui_release_focus()
	for child in sheet_rows.get_children():
		if child is Button and not child.disabled:
			child.grab_focus()
			break


func _hangar() -> void:
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 7)
	sheet_rows.add_child(tabs)
	for index in 3:
		var tab := _button(["Naves", "Rastros", "Itens"][index])
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(_hangar_tab.bind(index))
		tabs.add_child(tab)
		if index == hangar_tab:
			tab.add_theme_stylebox_override("normal", _surface(Color("#1b3b40"), MINT, 12))
			tab.add_theme_color_override("font_color", MINT)
			tab.grab_focus()
	if hangar_tab == 2:
		for item: Array in Progress.ITEMS:
			var container := _sheet_card()
			_card_caption(container, item[1], 17, FONT_COLOR)
			var description := "Salva a nave após uma colisão" if item[0] == "shields" else "+15% de força no próximo lançamento"
			_card_caption(container, description + " · Estoque %d" % progress.data[item[0]], 13, MUTED)
			var purchase := _button("Comprar · %d poeira" % item[2])
			purchase.pressed.connect(_buy_item.bind(item))
			container.add_child(purchase)
		if platform != null:
			_sheet_button("Anúncio premiado · +150 poeira", _show_ad.bind("dust"))
		return
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 7)
	grid.add_theme_constant_override("v_separation", 7)
	sheet_rows.add_child(grid)
	for item: Array in (Progress.TRAILS if hangar_tab == 1 else Progress.SHIPS):
		_shop_cosmetic(grid, item, hangar_tab == 1)


func _hangar_tab(index: int) -> void:
	hangar_tab = index
	scroll.scroll_vertical = 0
	_open_sheet("Hangar")


func _sheet_card() -> VBoxContainer:
	var card := PanelContainer.new()
	var surface := _surface(Color("#151f36"), HAIRLINE, 14)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		surface.set_content_margin(side, 11.0)
	card.add_theme_stylebox_override("panel", surface)
	sheet_rows.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	card.add_child(column)
	return column


func _card_caption(parent: Control, copy: String, size: int, color: Color) -> void:
	var label := _label(size, color)
	label.text = copy
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)


func _mission_card(mission: Dictionary) -> void:
	var value := mini(mission.target, progress.data.missionProgress.get(mission.id, 0))
	var claimed: bool = progress.data.missionClaimed.has(mission.id)
	var card := _sheet_card()
	_card_caption(card, mission.title, 17, FONT_COLOR)
	_card_caption(card, "%s · %d/%d" % [mission.copy, value, mission.target], 13, MUTED)
	var bar := ProgressBar.new()
	bar.max_value = mission.target
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size.y = 6
	bar.add_theme_stylebox_override("background", _style(Color("#263453"), 3))
	bar.add_theme_stylebox_override("fill", _style(MINT, 3))
	card.add_child(bar)
	var reward := _button("Recolhida" if claimed else "Recolher %d poeira" % mission.reward)
	reward.disabled = claimed or value < mission.target
	reward.pressed.connect(_claim.bind(mission.id))
	card.add_child(reward)


func _sheet_heading(copy: String) -> void:
	var label := _label(17, FONT_COLOR)
	label.text = copy
	sheet_rows.add_child(label)


func _sheet_button(copy: String, callback: Callable) -> Button:
	var button := _button(copy)
	button.add_theme_font_size_override("font_size", 14)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.pressed.connect(callback)
	sheet_rows.add_child(button)
	return button


func _shop_cosmetic(grid: GridContainer, item: Array, is_trail: bool) -> void:
	var selected: String = progress.data.selectedTrail if is_trail else progress.data.selected
	var owned: Array = progress.data.ownedTrails if is_trail else progress.data.owned
	var status := "Equipado" if selected == item[0] else ("Equipar" if owned.has(item[0]) else "%d poeira" % item[3])
	var card := _button("")
	card.custom_minimum_size = Vector2(136, 91)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.tooltip_text = "%s · %s" % [item[1], status]
	card.accessibility_name = card.tooltip_text
	card.pressed.connect(_equip.bind(item, is_trail))
	grid.add_child(card)
	var accent := Panel.new()
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	accent.add_theme_stylebox_override("panel", _style(Color(item[2]), 4))
	_place(card, accent, Rect2(12, 14, 27, 5))
	var name_label := _label(17, FONT_COLOR)
	name_label.text = item[1]
	_place(card, name_label, Rect2(12, 25, 125, 23))
	var status_label := _label(13, MINT if selected == item[0] else MUTED)
	status_label.text = status
	_place(card, status_label, Rect2(12, 55, 125, 20))


func _equip(item: Array, is_trail: bool) -> void:
	if progress.equip(item, is_trail):
		_open_sheet("Hangar", "%s equipado · %d poeira restante" % [item[1], progress.data.coins])
	else:
		sheet_note.text = "Faltam %d de poeira para equipar %s." % [maxi(0, item[3] - progress.data.coins), item[1]]


func _buy_item(item: Array) -> void:
	if progress.buy(item):
		_open_sheet("Hangar", "%s adquirido · %d poeira restante" % [item[1], progress.data.coins])
	else:
		sheet_note.text = "Faltam %d de poeira para comprar %s." % [maxi(0, item[2] - progress.data.coins), item[1]]


func _claim(id: String) -> void:
	var reward := progress.claim(id)
	if reward > 0:
		sound.ping(1080, 0.12, "sine")
		_open_sheet("Missões", "Missão concluída · +%d poeira" % reward)


func _close_sheet() -> void:
	if screen == Screen.PAUSED:
		_pause_menu()
	else:
		_show_menu()


func _open_privacy_policy() -> void:
	OS.shell_open("https://pedrh77.github.io/OrbitaInfinita/privacy.html")


func _connect_platform() -> void:
	if not Engine.has_singleton("OrbitaPlatform"):
		return
	platform = Engine.get_singleton("OrbitaPlatform")
	platform.connect("ad_result", _ad_result)
	platform.connect("legacy_result", _legacy_result)
	platform.connect("privacy_required", func(required: bool) -> void:
		privacy_required = required
		if sheet_name == "Configurações":
			_open_sheet("Configurações")
	)
	if progress.revision == 0 and platform.needsLegacyRead():
		_begin_migration()


func _begin_migration() -> void:
	migration_pending = true
	migration_failed = false
	_show_migration()
	platform.readLegacy()


func _show_migration() -> void:
	var copy := "Verificando seu progresso anterior neste aparelho."
	if migration_failed:
		copy = "O progresso anterior ainda não pôde ser verificado. Tente novamente."
	_show_overlay("Seu progresso", copy, "Tentar novamente")
	action.disabled = migration_pending
	for section in ["Hangar", "Missões", "Configurações"]:
		controls[section].hide()


func _legacy_result(raw: String, ok: bool) -> void:
	if not migration_pending:
		return
	migration_pending = false
	var response: Variant = JSON.parse_string(raw) if ok and raw.length() < 131072 else null
	if response is Array and response.size() == 2:
		var legacy: Variant = {} if response[0] == null else JSON.parse_string(String(response[0]))
		var graphics: Variant = null if response[1] == null else JSON.parse_string(String(response[1]))
		if progress.import_legacy(legacy, graphics):
			sound.enabled = progress.data.sound
			_apply_quality("balanced" if progress.data.choice == "auto" else progress.data.choice)
			_show_menu()
			return
	migration_failed = true
	_show_migration()


func _show_ad(placement: String) -> void:
	if platform == null or not ad_context.is_empty():
		return
	ad_context = placement
	ad_id += 1
	ad_run = run_serial
	var ticket := ad_id
	platform.showAd(str(ticket), placement != "interstitial")
	await get_tree().create_timer(150.0).timeout
	if ad_id == ticket and not ad_context.is_empty():
		_ad_result(str(ticket), false, false)


func _ad_result(ticket: String, shown: bool, rewarded: bool) -> void:
	if ticket != str(ad_id) or ad_context.is_empty():
		return
	var placement := ad_context
	ad_context = ""
	if placement == "dust":
		if rewarded:
			progress.credit(150)
			progress.commit()
		if sheet_name == "Hangar":
			_open_sheet("Hangar", "+150 poeira estelar" if rewarded else _ad_failure(shown))
	elif placement == "continue" and screen == Screen.OVER and ad_run == run_serial:
		if rewarded and not continued:
			continued = true
			model.recover_to_orbit()
			_reset_aim()
			_resume_game()
			_notice("Sinal recuperado")
		else:
			details.text = _ad_failure(shown)


func _ad_failure(shown: bool) -> String:
	return "Anúncio encerrado sem recompensa." if shown else "Anúncio indisponível agora."


func _toggle_sound() -> void:
	progress.data.sound = not progress.data.sound
	sound.enabled = progress.data.sound
	progress.commit()
	_open_sheet("Configurações")


func _select_quality(option: String) -> void:
	progress.data.choice = option
	_apply_quality("balanced" if option == "auto" else option)
	progress.commit()
	_open_sheet("Configurações")


func _toggle_cap() -> void:
	progress.data.cap30 = not progress.data.cap30
	_apply_quality(quality)
	progress.commit()
	_open_sheet("Configurações")


func _apply_quality(option: String) -> void:
	quality = option
	average_delta = 1.0 / 60.0
	slow_time = 0.0
	good_time = 0.0
	Engine.max_fps = 30 if quality == "eco" and progress.data.cap30 else 0
	queue_redraw()


func _adjust_quality(delta: float) -> void:
	if progress.data.choice != "auto" or delta > 0.1:
		return
	average_delta = lerpf(average_delta, delta, 0.04)
	slow_time = slow_time + delta if average_delta > 0.0195 else maxf(0, slow_time - delta * 2.0)
	good_time = good_time + delta if average_delta < 0.0178 and Engine.max_fps != 30 else 0.0
	if quality == "balanced" and slow_time >= 3.0:
		_apply_quality("eco")
	elif quality == "eco" and good_time >= 20.0:
		_apply_quality("balanced")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed:
		_navigate_back()
		return
	if screen != Screen.PLAY:
		return
	if event is InputEventScreenTouch:
		if event.canceled:
			_cancel(event.index)
		elif event.pressed:
			_press(event.index, event.position)
		else:
			_release(event.index)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if event.pressed:
			_press(MOUSE, event.position)
		else:
			_release(MOUSE)
	elif event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if active_pointer == MOUSE and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			_cancel(MOUSE)
		else:
			_drag(MOUSE, event.position)
	elif event is InputEventKey:
		_handle_key(event)


func _handle_key(event: InputEventKey) -> void:
	if event.keycode == KEY_SPACE:
		if event.pressed and not event.echo:
			_press(KEYBOARD, Vector2.ZERO)
		elif not event.pressed:
			_release(KEYBOARD)
	elif active_pointer == KEYBOARD and event.pressed:
		match event.keycode:
			KEY_LEFT:
				angle -= 0.10
			KEY_RIGHT:
				angle += 0.10
			KEY_UP:
				charge = minf(1.0, charge + 0.05)
			KEY_DOWN:
				charge = maxf(0.2, charge - 0.05)


func _press(pointer: int, point: Vector2) -> void:
	if pointer != KEYBOARD and pause_button.get_rect().has_point(point):
		return
	if active_pointer == NO_POINTER and model.mode == Mode.ORBIT:
		active_pointer = pointer
		aim_start = point
		angle = -PI / 2.0
		charge = 0.25
		preview_remaining = 0.0


func _drag(pointer: int, point: Vector2) -> void:
	if pointer == active_pointer:
		var direction := point - aim_start
		if direction.length_squared() > 49.0:
			angle = direction.angle()
		charge = clampf(direction.length() / minf(190.0, SIZE.x * 0.42), 0.2, 1.0)


func _cancel(pointer: int) -> void:
	if pointer == active_pointer:
		_reset_aim()


func _release(pointer: int) -> void:
	if pointer != active_pointer:
		return
	active_pointer = NO_POINTER
	var boosted: bool = progress.data.boosters > 0
	if boosted:
		progress.data.boosters -= 1
		progress.commit()
		_notice("Impulso de +15% ativado")
	model.launch(angle, charge, boosted)
	flight_prefetch_attempts = 2
	next_prediction_prefetch = model.elapsed
	sound.ping(520, 0.07, "triangle")
	wake_skip = 0
	trail.clear()
	_burst(model.ship.position)
	_update_hud()


func _process(delta: float) -> void:
	if screen == Screen.MENU:
		_prepare_menu()
	elif screen == Screen.PLAY and atlas == null:
		_load_atlas()
	elif screen == Screen.PLAY and star_tiles.size() < 3 and delta < 0.023:
		_prepare_star_tile()
	if screen != Screen.PLAY:
		return
	var aiming := active_pointer != NO_POINTER
	if not model.advance_frame(delta, aiming, _after_step):
		_pause_game()
		return
	particle_age = minf(1.0, particle_age + delta / 0.36)
	message_left = maxf(0.0, message_left - delta)
	_update_hint()
	_adjust_quality(delta)
	sound.score = model.score
	if model.mode == Mode.ORBIT:
		preview_remaining -= delta
		if preview_remaining <= 1e-9:
			model.predict(angle, charge, prediction, progress.data.boosters > 0)
			preview_remaining = AIM_INTERVAL
			var target := prediction.impact
			if target != null and target.target and target.orbit_radius > 0 and model.elapsed >= next_prediction_prefetch:
				var landing_time := model.world_time + prediction.points.size() * Model.STEP
				sectors.prioritize(target, target.position_at(landing_time))
				next_prediction_prefetch = model.elapsed + 0.25
	elif model.mode == Mode.LOST:
		var copy := "A próxima órbita é sua."
		if model.score > run_best:
			copy = "Novo recorde!"
		elif model.score > 0 and model.score == run_best:
			copy = "Recorde igualado. Mais um planeta para superar."
		elif run_best > 0:
			copy = "Próxima meta: superar %d pousos." % run_best
		sound.ping(110, 0.22, "sawtooth")
		_finish(copy, true)
	elif model.mode == Mode.FLIGHT and flight_prefetch_attempts > 0 and model.elapsed >= next_prediction_prefetch and delta < 0.019:
		flight_prefetch_attempts -= 1
		next_prediction_prefetch = model.elapsed + 0.24
		model.predict_flight(prediction)
		_prefetch_prediction()
	if delta < 0.019:
		sectors.advance()
	queue_redraw()


func _prefetch_prediction() -> void:
	var target := prediction.impact
	if target != null and target.target and target.orbit_radius > 0:
		var landing_time := model.world_time + prediction.points.size() * Model.STEP
		sectors.prioritize(target, target.position_at(landing_time))


func _launch_planet() -> Model.Entity:
	return Model.Entity.new(Vector2(SIZE.x * 0.5, SIZE.y * 0.72), 39.0)


func _prepare_menu() -> void:
	menu_frames += 1
	if menu_frames < 3 or not sheet_name.is_empty():
		return
	if atlas == null and _load_atlas():
		return
	if star_tiles.size() < 3:
		_prepare_star_tile()
		return
	if sound.get_parent() == null:
		_ensure_audio()
		return
	if prepared_seed == 0:
		prepared_seed = randi_range(100000, 999999)
		sectors.reset(prepared_seed)
		prepared_world = sectors.prepare(_launch_planet(), 1, 0.0)
		sectors.plan(prepared_world, 2)
	else:
		sectors.advance()
	if platform != null and not platform_started and not migration_pending and not migration_failed and menu_frames >= 6:
		platform_started = true
		platform.startAds()


func _ensure_audio() -> void:
	if sound.get_parent() == null:
		add_child(sound)


func _load_atlas() -> bool:
	if OS.has_feature("web") or DisplayServer.get_name() == "headless":
		atlas = load(ATLAS_PATH)
		queue_redraw()
		return true
	if not atlas_requested:
		atlas_requested = ResourceLoader.load_threaded_request(ATLAS_PATH, "Texture2D") == OK
		return true
	match ResourceLoader.load_threaded_get_status(ATLAS_PATH):
		ResourceLoader.THREAD_LOAD_LOADED:
			atlas = ResourceLoader.load_threaded_get(ATLAS_PATH)
			queue_redraw()
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			atlas = load(ATLAS_PATH)
			queue_redraw()
	return false


func _after_step() -> void:
	if race_left > 0.0:
		race_left = maxf(0.0, race_left - Model.STEP)
		if race_left == 0.0:
			_notice("Corrida encerrada. Continue a viagem.")
	if shown_score != model.score:
		shown_score = model.score
		if last_planet != null:
			if recent_planets.size() == 2:
				recent_planets.pop_front()
			recent_planets.append({"center": last_planet.center, "radius": last_planet.radius, "tint": last_planet.tint})
		last_planet = model.current
		model.entities = sectors.activate(model.current, model.score + 1, model.world_time, model.entities)
		trail.clear()
		_reset_aim()
		_burst(model.ship.position)
		_register_landing()
		_update_hud()
	elif model.mode == Mode.LOST and progress.data.shields > 0:
		progress.data.shields -= 1
		progress.commit()
		shield_used = true
		model.recover_to_orbit()
		_reset_aim()
		trail.clear()
		_burst(model.ship.position)
		sound.ping(820, 0.12, "sine")
		_notice("Escudo de emergência ativado")
	elif model.mode == Mode.FLIGHT:
		wake_skip = (wake_skip + 1) % 2
		if wake_skip == 0:
			if trail.size() >= 34:
				trail.remove_at(0)
			trail.append(model.ship.position)


func _collect(kind: Model.Kind) -> void:
	var reward := 0
	var copy := ""
	match kind:
		Kind.DUST:
			reward = 15
			copy = "Poeira estelar · +15"
		Kind.BOOST:
			reward = 8
			copy = "Portal de impulso · +8"
		Kind.SHIELD:
			progress.data.shields = mini(Progress.LIMIT, progress.data.shields + 1)
			copy = "Escudo encontrado"
		Kind.PHASE:
			copy = "Fase quântica · atravesse uma ameaça"
		Kind.CACHE:
			reward = 35
			copy = "Reserva estelar · +35"
	if kind != Kind.DUST:
		progress.record("power", 1)
	_reward(reward)
	progress.commit()
	_burst(model.ship.position)
	_update_hud()
	_notice(copy)
	sound.ping(980, 0.08, "sine")


func _reward(amount: int) -> void:
	if amount > 0:
		run_dust += amount
		progress.credit(amount)
		progress.record("dust", run_dust)


func _register_landing() -> void:
	progress.data.best = maxi(progress.data.best, model.score)
	_reward(model.landing_reward)
	progress.record("reach", model.score)
	progress.record("land", 1)
	if model.streak > 0:
		progress.record("perfect", 1)
	if not shield_used:
		progress.record("noShield", model.score)
	if race_left > 0.0 and model.score >= race_target:
		race_left = 0.0
		_reward(race_reward)
		_notice("Corrida vencida · +%d poeira" % race_reward)
	elif (model.score + 1) % 10 == 0:
		race_left = 18.0
		race_target = model.score + 3
		race_reward = 100 + 25 * floori(float(model.score + 1) / 10.0)
		message_left = 0.0
	elif model.score == run_best + 1:
		_notice("Novo recorde · %d pousos" % model.score)
	elif model.streak >= 2:
		_notice("Pouso perfeito ×%d" % model.streak)
	sound.ping(700 + mini(model.score, 12) * 28, 0.1, "sine")
	progress.commit()


func _finish(copy: String, defeated := false) -> void:
	race_left = 0.0
	active_pointer = NO_POINTER
	screen = Screen.OVER
	progress.data.runs = mini(Progress.LIMIT, progress.data.runs + 1)
	progress.commit()
	sound.stop_music()
	_update_hud()
	_show_overlay("Viagem encerrada", "Planetas alcançados: %d\n%s" % [model.score, copy], "Jogar novamente", true)
	controls["Continuar com anúncio"].visible = defeated and platform != null and not continued
	if defeated and progress.data.runs >= 3 and progress.data.runs % 2 == 1:
		_show_ad("interstitial")


func _burst(at: Vector2) -> void:
	particle_origin = at
	particle_age = 0.0
	particle_count = 8 if quality == "eco" else (24 if quality == "high" else 16)


func _prepare_particles() -> void:
	for index in 24:
		var direction := Vector2.from_angle(index * TAU / 24.0)
		particle_pool.append(direction * (27.0 + index % 4 * 5.0))


func _draw() -> void:
	var alpha := clampf(model.accumulator / Model.STEP, 0.0, 1.0)
	var camera := Vector2(0, lerpf(model.previous_camera_y, model.camera_y, alpha))
	_draw_sky(camera.y if screen != Screen.MENU else 0.0)
	if screen == Screen.MENU:
		_draw_home_system()
		return
	var world_time := lerpf(model.previous_world_time, model.world_time, alpha)
	for previous in recent_planets:
		var at: Vector2 = previous.center - camera
		var radius: float = previous.radius
		if at.y >= -radius and at.y <= SIZE.y + radius:
			_draw_sprite(at, radius, PLANET_CELL, Color(previous.tint.darkened(0.38), 0.45))
	for entity in model.entities:
		var point := entity.position_at(world_time) - camera
		var margin := entity.radius * 2.0 + 12.0
		if point.y >= -margin and point.y <= SIZE.y + margin and point.x >= -margin and point.x <= SIZE.x + margin:
			_draw_entity(entity, point)
	if model.mode == Mode.ORBIT:
		var color := Color("#aab4dc") if prediction.impact == null else (Color("#7af1cb") if prediction.impact.target else Color("#ff7897"))
		var skip := 5 if active_pointer != NO_POINTER else 9
		for index in range(0, prediction.points.size(), skip):
			_draw_sprite(prediction.points[index] - camera, 1.7, PARTICLE_CELL, color)
	elif model.mode == Mode.FLIGHT:
		var trail_tint := progress.selected_color(true)
		for index in trail.size():
			var strength := float(index + 1) / trail.size()
			_draw_sprite(trail[index] - camera, 2.5 * strength, PARTICLE_CELL, Color(trail_tint, strength * 0.65))
	if particle_age < 1.0:
		for index in particle_count:
			var ray := particle_pool[floori(float(index * particle_pool.size()) / particle_count)]
			var offset := ray.normalized() * 8.0 + ray * particle_age
			_draw_sprite(particle_origin - camera + offset, 2.0, PARTICLE_CELL, Color(0.70, 0.83, 1.0, 1.0 - particle_age))
	if model.mode != Mode.LOST:
		var ship_position := model.previous_ship.lerp(model.ship.position, alpha) - camera
		var direction := model.ship.velocity.angle() if model.mode == Mode.FLIGHT else angle
		_draw_ship(ship_position, direction)


func _draw_sky(camera: float) -> void:
	draw_rect(Rect2(Vector2.ZERO, SIZE), Color("#070b20"))
	_draw_glow(Vector2(30, 130), 310, Color("#241a62"))
	_draw_glow(Vector2(419, 535), 285, Color("#113047"))
	for index in (mini(2, star_tiles.size()) if quality == "eco" else star_tiles.size()):
		var offset := fposmod(-camera * (0.09 + index * 0.05), SIZE.y)
		draw_texture(star_tiles[index], Vector2(0, offset))
		if offset > 0.0:
			draw_texture(star_tiles[index], Vector2(0, offset - SIZE.y))


func _draw_home_system() -> void:
	var center := Vector2(263, 324)
	var orbit := PackedVector2Array()
	var foreground := PackedVector2Array()
	for index in range(97):
		var angle := TAU * index / 96.0
		var position := center + (Vector2(cos(angle), sin(angle)) * Vector2(147, 47)).rotated(-0.32)
		orbit.append(position)
		if index <= 48:
			foreground.append(position)
	draw_polyline(orbit, Color("#414b82"), 1.3, true)
	_draw_planet(Vector2(106, 273), 23.0, Color("#43b9e3"), true)
	_draw_planet(Vector2(363, 230), 16.0, Color("#ffb36b"), false)
	_draw_planet(center, 73.0, Color("#7864e8"), false)
	draw_polyline(foreground, Color("#9b8de1"), 1.6, true)
	var curve := Curve2D.new()
	curve.add_point(Vector2(83, 412), Vector2.ZERO, Vector2(48, 5))
	curve.add_point(Vector2(180, 359), Vector2(-32, 47), Vector2.ZERO)
	for step in 13:
		var ratio := float(step) / 12.0
		_draw_sprite(curve.sample(0, ratio), 1.0 + ratio, PARTICLE_CELL, Color(MINT, lerpf(0.13, 0.82, ratio)))
	_draw_ship(Vector2(180, 359), -0.99)
	_draw_sprite(Vector2(341, 376), 4.0, CRYSTAL_CELL, Color("#ffd880"))


func _draw_glow(at: Vector2, radius: float, tint: Color) -> void:
	var extent := Vector2.ONE * radius
	draw_texture_rect(glow, Rect2(at - extent, extent * 2.0), false, tint)


func _draw_planet(at: Vector2, radius: float, tint: Color, target: bool) -> void:
	_draw_glow(at, radius * 1.9, Color(tint, 0.37))
	_draw_sprite(at, radius, PLANET_CELL, tint)
	if target:
		draw_arc(at, radius + 6, 0.24, TAU - 0.24, 38, Color(tint, 0.55), 1.2, true)


func _draw_sprite(at: Vector2, radius: float, region: Rect2, tint: Color) -> void:
	if atlas == null:
		draw_circle(at, radius, tint, true, -1, true)
		return
	var extent := Vector2.ONE * radius
	draw_texture_rect_region(atlas, Rect2(at - extent, extent * 2), region, tint)


func _draw_entity(entity: Model.Entity, at: Vector2) -> void:
	if entity.used:
		return
	match entity.kind:
		Kind.PLANET:
			_draw_planet(at, entity.radius, entity.tint, entity.target)
		Kind.BOOST:
			_draw_glow(at, 31.0, Color("#a466285c"))
			draw_arc(at, entity.radius, 0.0, TAU, 24, Color("#ffd880"), 2.0, true)
		Kind.DUST, Kind.SHIELD, Kind.PHASE, Kind.CACHE:
			var tint := Color("#ffd880")
			if entity.kind == Kind.SHIELD:
				tint = Color("#6ee7ff")
			elif entity.kind == Kind.PHASE:
				tint = Color("#c894ff")
			_draw_glow(at, entity.radius * 2.1, Color(tint, 0.6))
			_draw_sprite(at, entity.radius * 0.72, CRYSTAL_CELL, tint)
		Kind.NEBULA, Kind.WIND, Kind.RIFT:
			_draw_glow(at, entity.radius, Color("#7845c6b0"))
			draw_arc(at, entity.radius, 0.0, TAU, 24, Color("#aa76da"), 1.0, true)
		_:
			draw_circle(at, entity.radius, Color("#201326"), true, -1, true)
			draw_arc(at, entity.radius, 0.0, TAU, 24, Color("#f481ad"), 2.0, true)


func _draw_ship(at: Vector2, direction: float) -> void:
	var ship_points := PackedVector2Array([Vector2(11, 0), Vector2(-8, 7), Vector2(-6, 2), Vector2(-12, 0), Vector2(-6, -2), Vector2(-8, -7)])
	for index in ship_points.size():
		ship_points[index] = at + ship_points[index].rotated(direction)
	var tint := progress.selected_color(false)
	_draw_glow(at, 23.0, Color(tint.lerp(ACCENT, 0.34), 0.62))
	draw_colored_polygon(ship_points, tint)
	if model.phase_charges > 0:
		draw_arc(at, 15.0, 0.0, TAU, 28, Color("#d9adff"), 1.6, true)
	draw_circle(at + Vector2.from_angle(direction) * 2.0, 2.7, Color("#251f53"), true, -1, true)
