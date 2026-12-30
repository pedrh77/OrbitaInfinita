extends Node2D

const Model := preload("res://core/flight_model.gd")
const Progress := preload("res://core/progress.gd")
const Audio := preload("res://core/flight_audio.gd")
const SectorStream := preload("res://core/sector_stream.gd")
const Universe := SectorStream.Generator
const Training := preload("res://core/flight_training.gd")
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
const AIM_INTERVAL := 1.0 / 30.0
const AIM_DEADZONE := 12.0
const GHOST_STRIDE := 6
const UPGRADES := ["Escudo orbital · 1 colisão", "Mira avançada · +0,53 s", "Estabilizador · pousos mais tolerantes"]
const NO_POINTER := -3
const KEYBOARD := -2
const MOUSE := -1
const ATLAS_PATH := "res://assets/flight_atlas.png"
const PLANET_CELL := Rect2(0, 0, 64, 64)
const PARTICLE_CELL := Rect2(64, 0, 64, 64)
const CRYSTAL_CELL := Rect2(128, 0, 64, 64)

enum Screen { MENU, PLAY, PAUSED, OVER, QUIT, UPGRADE }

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
var training := false
var prediction := Model.Prediction.new()
var screen := Screen.MENU
var active_pointer := NO_POINTER
var aim_start := Vector2.ZERO
var angle := -PI / 2.0
var charge := 0.35
var preview_remaining := 0.0
var run_seed := 0
var aim_armed := false
var orbit_shield := false
var chosen_upgrades: Array[int] = []
var flight_tick := 0
var run_ghost: Array = []
var ghost_replay: Array = []
var history_written := false
var run_date := 0
var biome_seen := 0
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
var landing_origin := Vector2.ZERO
var landing_age := 1.0
var landing_perfect := false
var hud: Label
var hint: Label
var race_label: Label
var aim_plate: Panel
var aim_title: Label
var aim_status: Label
var power_bar: ProgressBar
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
var preference_timer: Timer


func _ready() -> void:
	progress.load_progress()
	display_bold = FontVariation.new()
	display_bold.base_font = DISPLAY_FACE
	display_bold.variation_opentype = {"wght": 700}
	sound.enabled = progress.data.sound
	sound.volume = progress.data.volume / 100.0
	preference_timer = Timer.new()
	preference_timer.one_shot = true
	preference_timer.wait_time = 0.35
	preference_timer.timeout.connect(progress.commit)
	add_child(preference_timer)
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
	if is_instance_valid(preference_timer) and not preference_timer.is_stopped():
		progress.commit()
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
	race_label = _label(14, MINT)
	race_label.position = Vector2(12, 77)
	race_label.size.x = SIZE.x - 24
	race_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layer.add_child(race_label)
	_build_aim_hud(layer)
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
		["Desistir", _confirm_quit], ["Cancelar", _pause_menu], ["Continuar com anúncio", _show_ad.bind("continue")],
		["Sair do treino", _show_menu]]:
		var button := _button(item[0])
		button.pressed.connect(item[1])
		controls[item[0]] = button
		column.add_child(button)
	for index in UPGRADES.size():
		var upgrade := _button(UPGRADES[index])
		upgrade.pressed.connect(_choose_upgrade.bind(index))
		controls[UPGRADES[index]] = upgrade
		column.add_child(upgrade)
	_build_sheet(surface)


func _build_aim_hud(layer: CanvasLayer) -> void:
	aim_plate = Panel.new()
	aim_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aim_plate.add_theme_stylebox_override("panel", _surface(Color(0.06, 0.10, 0.18, 0.93), HAIRLINE, 14))
	aim_plate.position = Vector2(41, SIZE.y - 101)
	aim_plate.size = Vector2(SIZE.x - 82, 74)
	layer.add_child(aim_plate)
	aim_title = _label(15, FONT_COLOR)
	_place(aim_plate, aim_title, Rect2(13, 5, 328, 24))
	aim_status = _label(14, MUTED)
	_place(aim_plate, aim_status, Rect2(13, 43, 328, 23))
	power_bar = ProgressBar.new()
	power_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	power_bar.max_value = 100.0
	power_bar.show_percentage = false
	power_bar.accessibility_name = "Potência do lançamento"
	power_bar.add_theme_stylebox_override("background", _style(Color("#29334e"), 4))
	power_bar.add_theme_stylebox_override("fill", _style(MINT, 4))
	_place(aim_plate, power_bar, Rect2(13, 32, SIZE.x - 108, 6))
	aim_plate.hide()


func _build_home() -> void:
	home = Control.new()
	home.custom_minimum_size = SIZE
	home.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(home)

	var title := _label(67, FONT_COLOR)
	title.text = "Órbita\nInfinita"
	title.add_theme_font_override("font", display_bold)
	title.add_theme_constant_override("line_spacing", -23)
	_place(home, title, Rect2(26, 34, 285, 158))

	var settings := _button("Ajustes")
	settings.custom_minimum_size.y = 44
	settings.add_theme_font_size_override("font_size", 14)
	settings.pressed.connect(_open_sheet.bind("Configurações"))
	_place(home, settings, Rect2(326, 27, 88, 44))

	var description := _label(15, Color("#c8d3ef"))
	description.text = "Salte de planeta em planeta."
	_place(home, description, Rect2(29, 176, 242, 25))

	var stats := Panel.new()
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.add_theme_stylebox_override("panel", _surface(Color("#101b2f"), Color("#34445f"), 15))
	_place(home, stats, Rect2(26, 434, 388, 61))
	home_best = _stat(stats, "Recorde de pousos", 16, MINT)
	home_dust = _stat(stats, "Poeira estelar", 211, Color("#ffe0a0"))
	var rule := ColorRect.new()
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.color = HAIRLINE
	_place(stats, rule, Rect2(195, 12, 1, 37))

	play_button = _button("Iniciar viagem")
	_primary(play_button)
	play_button.add_theme_font_size_override("font_size", 23)
	play_button.pressed.connect(_primary_action)
	_place(home, play_button, Rect2(26, 509, 388, 62))

	var shortcuts := [
		["Treinar", "training", _begin_training],
		["Atlas e viagens", "atlas", _open_sheet.bind("Atlas")],
		["Hangar", "hangar", _open_sheet.bind("Hangar")],
		["Missões", "missions", _open_sheet.bind("Missões")],
	]
	for index in shortcuts.size():
		var item: Array = shortcuts[index]
		var button := _button(item[0])
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 15)
		for state in ["normal", "hover", "pressed", "focus"]:
			var style: StyleBox = button.get_theme_stylebox(state)
			style.content_margin_left = 46
		button.pressed.connect(item[2])
		var row := floori(index / 2.0)
		_place(home, button, Rect2(26 + 198 * (index % 2), 585 + 56 * row, 190, 47))
		var icon := Control.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.draw.connect(_draw_home_icon.bind(icon, item[1]))
		_place(button, icon, Rect2(13, 11, 24, 24))


func _stat(card: Control, title: String, x: float, tint: Color) -> Label:
	var caption := _label(13, MUTED)
	caption.text = title
	_place(card, caption, Rect2(x, 7, 168, 19))
	var value := _label(23, tint)
	value.add_theme_font_override("font", display_bold)
	_place(card, value, Rect2(x, 23, 165, 33))
	return value


func _draw_home_icon(icon: Control, kind: String) -> void:
	var center := Vector2(12, 12)
	var tint := Color("#aacfef")
	match kind:
		"training":
			icon.draw_circle(center, 8, tint, false, 1.5, true)
			icon.draw_circle(center, 2, MINT, true, -1, true)
			icon.draw_line(Vector2(12, 1), Vector2(12, 6), tint, 1.5, true)
			icon.draw_line(Vector2(18, 12), Vector2(23, 12), tint, 1.5, true)
		"atlas":
			icon.draw_circle(center, 8, tint, false, 1.5, true)
			icon.draw_arc(center, 10, 0.12, 2.61, 16, MINT, 1.5, true)
			icon.draw_circle(Vector2(20, 4), 2.4, MINT, true, -1, true)
		"hangar":
			icon.draw_polyline(PackedVector2Array([Vector2(12, 3), Vector2(21, 19), Vector2(12, 16),
				Vector2(3, 19), Vector2(12, 3)]), tint, 1.5, true)
			icon.draw_line(Vector2(12, 18), Vector2(12, 22), MINT, 1.5, true)
		"missions":
			icon.draw_rect(Rect2(5, 4, 14, 17), tint, false, 1.5)
			icon.draw_polyline(PackedVector2Array([Vector2(8, 12), Vector2(11, 15), Vector2(16, 9)]), MINT, 1.6, true)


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
	training = false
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
		controls[section].visible = screen in [Screen.MENU, Screen.PAUSED] and (not training or section == "Configurações")
	controls["Desistir"].visible = screen == Screen.PAUSED and not training
	controls["Cancelar"].visible = screen == Screen.QUIT
	controls["Continuar com anúncio"].visible = screen == Screen.OVER and not training and platform != null and not continued
	controls["Sair do treino"].visible = screen == Screen.PAUSED and training
	for index in UPGRADES.size():
		controls[UPGRADES[index]].visible = screen == Screen.UPGRADE and not chosen_upgrades.has(index)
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
	elif screen == Screen.UPGRADE:
		_choose_upgrade(-1)
	elif training:
		_begin_training()
	else:
		_begin(prepared_seed if prepared_seed != 0 else randi_range(100000, 999999))


func _begin(seed_value: int) -> void:
	_ensure_audio()
	var after_training := training
	training = false
	run_seed = seed_value
	history_written = false
	run_date = int(Time.get_unix_time_from_system())
	run_ghost.clear()
	ghost_replay = []
	chosen_upgrades.clear()
	orbit_shield = false
	flight_tick = 0
	biome_seen = 0
	run_serial += 1
	shown_score = 0
	run_best = progress.data.best
	run_dust = 0
	shield_used = false
	continued = false
	race_left = 0.0
	message_left = 0.0
	particle_age = 1.0
	landing_age = 1.0
	trail.clear()
	recent_planets.clear()
	_reset_aim()
	var old_entities := model.entities.duplicate()
	if prepared_seed == seed_value and not prepared_world.is_empty():
		model.reset(prepared_world[0])
		model.entities = prepared_world
		sectors.recycle_previous(old_entities)
		if after_training or (sectors.ready.is_empty() and sectors.queue.is_empty()):
			sectors.plan(model.entities, 2)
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
	sheet_name = ""
	screen = Screen.PLAY
	overlay.hide()
	sound.start_music()
	_discover_sector()
	_update_hud()


func _begin_training() -> void:
	_ensure_audio()
	training = true
	run_serial += 1
	shown_score = 0
	run_dust = 0
	race_left = 0.0
	message_left = 0.0
	landing_age = 1.0
	particle_age = 1.0
	trail.clear()
	recent_planets.clear()
	var old_entities := model.entities.duplicate()
	model.reset(_launch_planet())
	sectors.release(old_entities)
	Training.add_target(model)
	_reset_aim()
	screen = Screen.PLAY
	overlay.hide()
	sound.score = 0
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
	_finish("Viagem encerrada · −%d poeira" % penalty if penalty else "Viagem encerrada sem perda de poeira.", false, penalty)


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
	elif screen == Screen.UPGRADE:
		_choose_upgrade(-1)


func _is_landscape() -> bool:
	var window_size := get_window().size
	return window_size.x > window_size.y


func _resize() -> void:
	var next_landscape := _is_landscape()
	if landscape != next_landscape:
		landscape = next_landscape
		_pause_game()


func _reset_aim() -> void:
	aim_armed = false
	active_pointer = NO_POINTER
	angle = -PI / 2.0
	charge = 0.35
	preview_remaining = 0.0
	prediction.points.clear()
	prediction.impact = null
	next_prediction_prefetch = 0.0
	if aim_plate != null:
		aim_plate.hide()


func _update_hud() -> void:
	var playing := screen == Screen.PLAY
	hud_plate.visible = playing
	hint_plate.visible = playing
	hud.visible = playing
	bank.visible = playing
	hint.visible = playing
	pause_button.visible = playing
	if playing:
		if training:
			hud.text = "TREINO  /  %d DE 2 POUSOS" % model.score
			bank.text = "Simulação sem recompensas"
		else:
			hud.text = "%02d  /  %s" % [model.score + 1, Universe.BIOMES[Universe.biome(model.score + 1)]]
			bank.text = "Poeira %d   ·   Recorde %d" % [progress.data.coins, progress.data.best]
	_update_hint()


func _update_hint() -> void:
	var next := "Arraste para mirar. Solte para lançar." if model.mode == Mode.ORBIT else "Em voo"
	if training and model.mode == Mode.ORBIT:
		next = Training.hint(model.score)
	if message_left > 0.0:
		next = message
	if hint.text != next:
		hint.text = next
	var aiming := screen == Screen.PLAY and model.mode == Mode.ORBIT and active_pointer != NO_POINTER
	hint.visible = screen == Screen.PLAY and not aiming
	hint_plate.visible = hint.visible
	aim_plate.visible = aiming
	if aiming:
		var power := roundi(charge * 100.0)
		power_bar.set_value_no_signal(power)
		aim_title.text = "Potência %d%%" % power
		aim_status.text = _aim_hint()
	race_label.visible = screen == Screen.PLAY and race_left > 0.0
	if race_label.visible:
		var race := "Corrida estelar · %d pouso(s) · %.1f s" % [race_target - model.score, race_left]
		if race_label.text != race:
			race_label.text = race


func _aim_hint() -> String:
	if prediction.impact != null:
		if not prediction.impact.target:
			return "Impacto previsto · " + _hazard_name(prediction.impact.kind)
		if training:
			return "Pouso previsto"
		var target := prediction.impact
		return "%s · %s · +%d poeira" % [
			"Perfeito" if prediction.perfect else "Pouso",
			Model.ROUTES[target.route], _route_reward(target.route, prediction.perfect)]
	if not aim_armed:
		return "Arraste para armar o salto"
	return "Saída do setor prevista" if prediction.escaped else "Fora do alcance da previsão"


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
		"Atlas":
			_sheet_button("Histórico de viagens", _open_sheet.bind("Viagens"))
			var catalog := Progress.atlas_catalog()
			sheet_note.text = "%d / %d descobertas" % [progress.data.atlas.size(), catalog.size()]
			for id: String in catalog:
				var card := _sheet_card()
				if progress.data.atlas.has(id):
					_card_caption(card, catalog[id][0], 17, FONT_COLOR)
					_card_caption(card, catalog[id][1], 13, MUTED)
				else:
					_card_caption(card, "Registro desconhecido", 15, MUTED)
		"Viagens":
			_sheet_button("Voltar ao Atlas", _open_sheet.bind("Atlas"))
			sheet_note.text = "Últimas %d viagens" % Progress.HISTORY_LIMIT
			if progress.data.history.is_empty():
				_sheet_heading("Suas viagens concluídas aparecem aqui.")
			for visit: Dictionary in progress.data.history:
				var card := _sheet_card()
				var day := Time.get_date_dict_from_unix_time(visit.date)
				_card_caption(card, "%02d/%02d/%04d   ·   %d pousos" % [day.day, day.month, day.year, visit.landings], 17, FONT_COLOR)
				_card_caption(card, "%d perfeitos · combo ×%d · %d poeira" % [visit.perfect, visit.combo, visit.dust], 13, MUTED)
				if not visit.ghost.is_empty():
					var replay := _button("Repetir rota com fantasma" if progress.data.showGhost else "Repetir rota")
					replay.pressed.connect(_replay_visit.bind(visit))
					card.add_child(replay)
		"Configurações":
			_sheet_button("Fantasma · %s" % _toggle_text(progress.data.showGhost), _toggle_effect.bind("showGhost"))
			_sheet_button("Som ligado" if progress.data.sound else "Som desligado", _toggle_sound)
			_volume_control()
			_sheet_button("Movimento reduzido · %s" % _toggle_text(progress.data.reducedMotion),
				_toggle_effect.bind("reducedMotion"))
			_sheet_button("Efeitos luminosos · %s" % _toggle_text(progress.data.lightEffects),
				_toggle_effect.bind("lightEffects"))
			if OS.has_feature("android"):
				_sheet_button("Vibração · %s" % _toggle_text(progress.data.haptics), _toggle_effect.bind("haptics"))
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
			sound.volume = progress.data.volume / 100.0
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


func _toggle_text(value: bool) -> String:
	return "Sim" if value else "Não"


func _volume_control() -> void:
	var caption := _label(15, MUTED)
	caption.text = "Volume · %d%%" % progress.data.volume
	sheet_rows.add_child(caption)
	var slider := HSlider.new()
	slider.max_value = 100.0
	slider.step = 5.0
	slider.set_value_no_signal(progress.data.volume)
	slider.accessibility_name = "Volume do jogo"
	slider.custom_minimum_size.y = 36
	sheet_rows.add_child(slider)
	slider.value_changed.connect(func(value: float) -> void:
		progress.data.volume = roundi(value)
		sound.volume = value / 100.0
		caption.text = "Volume · %d%%" % progress.data.volume
		preference_timer.start()
	)


func _toggle_effect(key: String) -> void:
	progress.data[key] = not progress.data[key]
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
			_drag(event.index, event.position)
			_release(event.index)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if event.pressed:
			_press(MOUSE, event.position)
		else:
			_drag(MOUSE, event.position)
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
				angle -= 0.035
			KEY_RIGHT:
				angle += 0.035
			KEY_UP:
				charge = minf(1.0, charge + 0.05)
			KEY_DOWN:
				charge = maxf(0.2, charge - 0.05)


func _press(pointer: int, point: Vector2) -> void:
	if pointer != KEYBOARD and pause_button.get_rect().has_point(point):
		return
	if active_pointer == NO_POINTER and model.mode == Mode.ORBIT:
		active_pointer = pointer
		aim_armed = pointer == KEYBOARD
		aim_start = point
		angle = -PI / 2.0
		charge = 0.25
		preview_remaining = 0.0
		prediction.points.clear()
		prediction.impact = null


func _drag(pointer: int, point: Vector2) -> void:
	if pointer == active_pointer:
		var direction := point - aim_start
		var distance := direction.length()
		aim_armed = distance >= AIM_DEADZONE
		if aim_armed:
			angle = direction.angle()
			charge = lerpf(0.2, 1.0, clampf((distance - AIM_DEADZONE) / 174.0, 0.0, 1.0))
		else:
			prediction.points.clear()
			prediction.impact = null
			charge = 0.0
			preview_remaining = 0.0


func _cancel(pointer: int) -> void:
	if pointer == active_pointer:
		_reset_aim()


func _release(pointer: int) -> void:
	if pointer != active_pointer:
		return
	if not aim_armed:
		_reset_aim()
		_update_hint()
		return
	active_pointer = NO_POINTER
	flight_tick = 0
	if not training and model.score == 0:
		run_ghost = [[model.ship.position.x, model.ship.position.y]]
	var boosted: bool = not training and progress.data.boosters > 0
	if boosted:
		progress.data.boosters -= 1
		progress.commit()
		_notice("Impulso de +15% ativado")
	model.launch(angle, charge, boosted)
	flight_prefetch_attempts = 2
	next_prediction_prefetch = model.elapsed
	sound.ping(490.0 + charge * 85.0, 0.07, "triangle")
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
	if screen != Screen.PLAY:
		return
	particle_age = minf(1.0, particle_age + delta / 0.36)
	landing_age = minf(1.0, landing_age + delta / 0.52)
	message_left = maxf(0.0, message_left - delta)
	_adjust_quality(delta)
	sound.score = model.score
	if model.mode == Mode.ORBIT and aiming and aim_armed:
		preview_remaining -= delta
		if preview_remaining <= 1e-9:
			model.predict(angle, charge, prediction, not training and progress.data.boosters > 0)
			preview_remaining = AIM_INTERVAL
			var target := prediction.impact
			if not training and target != null and target.target and target.orbit_radius > 0 and model.elapsed >= next_prediction_prefetch:
				var landing_time := model.world_time + prediction.points.size() * Model.STEP
				sectors.prioritize(target, target.position_at(landing_time))
				next_prediction_prefetch = model.elapsed + 0.25
	elif model.mode == Mode.LOST:
		sound.ping(110, 0.22, "sawtooth")
		if training:
			_end_training(false)
		else:
			_finish(_loss_description(), true)
	elif not training and model.mode == Mode.FLIGHT and flight_prefetch_attempts > 0 and model.elapsed >= next_prediction_prefetch and delta < 0.019:
		flight_prefetch_attempts -= 1
		next_prediction_prefetch = model.elapsed + 0.24
		model.predict_flight(prediction)
		_prefetch_prediction()
	if not training and delta < 0.019:
		sectors.advance()
	if screen == Screen.PLAY:
		_update_hint()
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
	if screen != Screen.PLAY:
		return
	if not training and model.score == 0 and model.mode == Mode.FLIGHT:
		flight_tick += 1
		if flight_tick % GHOST_STRIDE == 0 and run_ghost.size() < Progress.GHOST_LIMIT:
			run_ghost.append([model.ship.position.x, model.ship.position.y])
	if race_left > 0.0:
		race_left = maxf(0.0, race_left - Model.STEP)
		if race_left == 0.0:
			_notice("Corrida encerrada. Continue a viagem.")
	if shown_score != model.score:
		shown_score = model.score
		if training:
			_training_landing()
			return
		if last_planet != null:
			if recent_planets.size() == 2:
				recent_planets.pop_front()
			recent_planets.append({"center": last_planet.center, "radius": last_planet.radius, "tint": last_planet.tint})
		last_planet = model.current
		model.entities = sectors.activate(model.current, model.score + 1, model.world_time, model.entities)
		trail.clear()
		_reset_aim()
		_landing_feedback()
		var event_hint := _discover_sector()
		_register_landing()
		if not event_hint.is_empty():
			_notice(event_hint)
		if model.score % 5 == 0 and chosen_upgrades.size() < UPGRADES.size():
			screen = Screen.UPGRADE
			_show_overlay("Melhoria de viagem", "Escolha um efeito para esta viagem.", "Seguir sem melhoria")
		_update_hud()
	elif not training and model.mode == Mode.LOST and (orbit_shield or progress.data.shields > 0):
		var temporary := orbit_shield
		if temporary:
			orbit_shield = false
		else:
			progress.data.shields -= 1
			progress.commit()
		shield_used = true
		model.recover_to_orbit()
		_reset_aim()
		trail.clear()
		_burst(model.ship.position)
		sound.ping(820, 0.12, "sine")
		_notice("Escudo orbital ativado" if temporary else "Escudo de emergência ativado")
	elif model.mode == Mode.FLIGHT:
		wake_skip = (wake_skip + 1) % 2
		if wake_skip == 0:
			if trail.size() >= 34:
				trail.remove_at(0)
			trail.append(model.ship.position)


func _collect(kind: Model.Kind) -> void:
	if training:
		return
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
			for entity in model.entities:
				if entity.kind == Kind.CACHE and entity.used and entity.discovery == "crystals":
					progress.discover("crystals")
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
	progress.discover("planet-%d" % model.current.terrain)
	_reward(model.landing_reward * (model.current.route + 1))
	progress.record("reach", model.score)
	progress.record("land", 1)
	if model.streak > 0:
		progress.record("perfect", 1)
	if not shield_used:
		progress.record("noShield", model.score)
	var landing := _landing_label()
	if model.current.route > 0:
		landing += " · ×%d poeira" % (model.current.route + 1)
	if race_left > 0.0 and model.score >= race_target:
		race_left = 0.0
		_reward(race_reward)
		landing = "Corrida vencida"
	elif (model.score + 1) % 10 == 0:
		race_left = 18.0
		race_target = model.score + 3
		race_reward = 100 + 25 * floori(float(model.score + 1) / 10.0)
	if model.score == run_best + 1:
		landing += " · Novo recorde"
	_notice(landing)
	progress.commit()


func _training_landing() -> void:
	trail.clear()
	_reset_aim()
	_landing_feedback()
	if model.score >= 2:
		_end_training(true)
		return
	Training.add_target(model)
	_notice("%s · Agora mire à direita" % _landing_label())
	_update_hud()


func _end_training(completed: bool) -> void:
	screen = Screen.OVER
	active_pointer = NO_POINTER
	sound.stop_music()
	_update_hud()
	var title := "Treino concluído" if completed else "Tente outro salto"
	var copy := "%d pousos · %d perfeitos\nVocê pode voltar ao menu e iniciar uma viagem." % [model.score, model.perfect_landings] if completed else _loss_description()
	_show_overlay(title, copy, "Treinar novamente", true)


func _landing_label() -> String:
	if model.streak >= 2:
		return "Pouso perfeito ×%d" % model.streak
	return "Pouso perfeito" if model.streak == 1 else "Pouso confirmado"


func _landing_feedback() -> void:
	landing_origin = model.current.center
	landing_age = 0.0
	landing_perfect = model.streak > 0
	if landing_perfect:
		sound.ping(1040, 0.15, "triangle")
		if OS.has_feature("android") and progress.data.haptics:
			Input.vibrate_handheld(28)
	else:
		sound.ping(620, 0.09, "sine")


func _loss_description() -> String:
	match model.loss:
		Model.Loss.MINE:
			return "Você atingiu uma mina. Use a previsão para contorná-la."
		Model.Loss.OUT_OF_BOUNDS:
			return "A nave saiu da área de voo. Experimente um lançamento mais curto."
		Model.Loss.IMPACT:
			match model.impact_kind:
				Kind.ASTEROID:
					return "A nave atingiu um asteroide. Ajuste a direção para contorná-lo."
				Kind.BLACK_HOLE, Kind.PULSAR:
					return "A nave atingiu uma anomalia. Procure uma rota que passe ao largo."
				_:
					return "A nave colidiu com um planeta sem alvo de pouso."
	return "A viagem terminou."


func _record_label() -> String:
	if model.score > run_best:
		return "Novo recorde: %d" % model.score
	if model.score > 0 and model.score == run_best:
		return "Recorde igualado: %d" % run_best
	return "Seu recorde: %d" % run_best


func _finish(copy: String, defeated := false, forfeited := 0) -> void:
	race_left = 0.0
	active_pointer = NO_POINTER
	screen = Screen.OVER
	var visit := {"seed": run_seed, "date": run_date, "landings": model.score,
		"perfect": model.perfect_landings, "combo": model.best_streak, "dust": maxi(0, run_dust - forfeited),
		"ghost": run_ghost.duplicate(true) if model.score > 0 and run_ghost.size() >= 2 else []}
	if history_written:
		progress.data.history[0] = visit
	else:
		progress.data.runs = mini(Progress.LIMIT, progress.data.runs + 1)
		progress.data.history.push_front(visit)
		if progress.data.history.size() > Progress.HISTORY_LIMIT:
			progress.data.history.pop_back()
		history_written = true
	progress.commit()
	sound.stop_music()
	_update_hud()
	var summary := "%s\n\n%d pousos · %d perfeitos\nMelhor combo ×%d · %d poeira obtida\n%s" % [
		copy, model.score, model.perfect_landings, model.best_streak, run_dust, _record_label(),
	]
	_show_overlay("Viagem encerrada", summary, "Jogar novamente", true)
	controls["Continuar com anúncio"].visible = defeated and platform != null and not continued
	if defeated and progress.data.runs >= 3 and progress.data.runs % 2 == 1:
		_show_ad("interstitial")


func _burst(at: Vector2) -> void:
	particle_origin = at
	particle_age = 0.0
	particle_count = 0 if progress.data.reducedMotion else (8 if quality == "eco" else (24 if quality == "high" else 16))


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
	if model.mode == Mode.ORBIT and aim_armed:
		_draw_trajectory(camera)
	elif model.mode == Mode.FLIGHT:
		if not training and model.score == 0 and ghost_replay.size() >= 2:
			_draw_ghost(camera)
		var trail_tint := progress.selected_color(true)
		for index in trail.size():
			var strength := float(index + 1) / trail.size()
			_draw_sprite(trail[index] - camera, 2.5 * strength, PARTICLE_CELL, Color(trail_tint, strength * 0.65))
	if particle_age < 1.0:
		for index in particle_count:
			var ray := particle_pool[floori(float(index * particle_pool.size()) / particle_count)]
			var offset := ray.normalized() * 8.0 + ray * particle_age
			_draw_sprite(particle_origin - camera + offset, 2.0, PARTICLE_CELL, Color(0.70, 0.83, 1.0, 1.0 - particle_age))
	if landing_age < 1.0:
		_draw_landing_ring(landing_origin - camera)
	if model.mode != Mode.LOST:
		var ship_position := model.previous_ship.lerp(model.ship.position, alpha) - camera
		var direction := model.ship.velocity.angle() if model.mode == Mode.FLIGHT else angle
		_draw_ship(ship_position, direction)


func _draw_trajectory(camera: Vector2) -> void:
	if prediction.points.is_empty():
		return
	var origin := model.ship.position - camera
	var path := PackedVector2Array([origin])
	for index in range(3, prediction.points.size() - 1, 4):
		path.append(prediction.points[index] - camera)
	path.append(prediction.points[-1] - camera)
	var color := Color("#c5d3f8")
	if prediction.impact != null:
		color = MINT if prediction.impact.target else Color("#ff9f85")
	elif prediction.escaped:
		color = Color("#ffcb86")
	draw_polyline(path, Color("#070b20"), 6.0, true)
	draw_polyline(path, Color(color, 0.91), 2.4, true)
	for index in range(2, path.size() - 1, 4):
		draw_circle(path[index], 2.9, color, true, -1, true)
	var radius := 20.0
	draw_arc(origin, radius, 0, TAU, 28, Color("#536583"), 2.0, true)
	draw_arc(origin, radius, -PI / 2.0, -PI / 2.0 + TAU * charge, 28, MINT, 2.5, true)
	var endpoint := path[-1]
	if prediction.impact != null and prediction.impact.target:
		draw_arc(prediction.impact_center - camera, prediction.impact.radius + 7, 0, TAU, 40, color, 2.8, true)
		_symbol(endpoint, "landing", color, 9.0)
	elif prediction.impact != null or prediction.escaped:
		_symbol(endpoint, "warning", color, 9.0)
	else:
		draw_circle(endpoint, 5, color, false, 2.0, true)


func _draw_ghost(camera: Vector2) -> void:
	var sample := float(flight_tick) / GHOST_STRIDE
	var index := floori(sample)
	if index >= ghost_replay.size() - 1:
		return
	var first := Vector2(ghost_replay[index][0], ghost_replay[index][1])
	var next := Vector2(ghost_replay[index + 1][0], ghost_replay[index + 1][1])
	var at := first.lerp(next, sample - index) - camera
	var direction := first.angle_to_point(next)
	var ghost := PackedVector2Array([Vector2(10, 0), Vector2(-7, 6), Vector2(-4, 0), Vector2(-7, -6), Vector2(10, 0)])
	for point in ghost.size():
		ghost[point] = at + ghost[point].rotated(direction)
	draw_polyline(ghost, Color("#85c3ffb8"), 1.7, true)


func _draw_landing_ring(at: Vector2) -> void:
	var radius: float = model.current.radius + 7.0
	var tint := MINT if landing_perfect else Color("#c6d5f8")
	if progress.data.reducedMotion:
		tint.a = 0.68 if progress.data.lightEffects else 0.40
	else:
		radius += landing_age * (30.0 if landing_perfect else 17.0)
		tint.a = (1.0 - landing_age) * (0.86 if progress.data.lightEffects else 0.48)
	draw_arc(at, radius, 0.0, TAU, 30, tint, 2.2 if landing_perfect else 1.4, true)
	if landing_perfect and quality != "eco" and progress.data.lightEffects and not progress.data.reducedMotion:
		draw_arc(at, radius + 6.0, 0.0, TAU, 30, Color(tint, tint.a * 0.55), 1.2, true)


func _draw_sky(camera: float) -> void:
	var region := biome_seen if screen != Screen.MENU and not training else 0
	var skies := [Color("#070b20"), Color("#12091e"), Color("#170b15")]
	var clouds := [Color("#26316c"), Color("#5d226e"), Color("#6c273a")]
	draw_rect(Rect2(Vector2.ZERO, SIZE), skies[region])
	_draw_glow(Vector2(30, 130), 310, clouds[region])
	_draw_glow(Vector2(419, 535), 285, Color("#113047"))
	for index in (mini(2, star_tiles.size()) if quality == "eco" else star_tiles.size()):
		var offset := fposmod(-camera * (0.09 + index * 0.05), SIZE.y)
		draw_texture(star_tiles[index], Vector2(0, offset))
		if offset > 0.0:
			draw_texture(star_tiles[index], Vector2(0, offset - SIZE.y))


func _draw_home_system() -> void:
	var center := Vector2(281, 280)
	_draw_glow(center, 194, Color("#5674dd75"))
	_draw_glow(Vector2(400, 297), 157, Color("#267da44c"))
	var orbit := PackedVector2Array()
	var foreground := PackedVector2Array()
	var outer := PackedVector2Array()
	for index in range(97):
		var phase := TAU * index / 96.0
		var radial := Vector2(cos(phase), sin(phase))
		var point := center + (radial * Vector2(156, 54)).rotated(-0.38)
		orbit.append(point)
		outer.append(center + (radial * Vector2(191, 74)).rotated(-0.38))
		if index <= 48:
			foreground.append(point)
	draw_polyline(outer, Color("#56618e63"), 1.0, true)
	draw_polyline(orbit, Color("#8c9dda83"), 1.3, true)
	_draw_planet(Vector2(89, 290), 25, Color("#48bace"), true, 0)
	_draw_planet(Vector2(385, 176), 15, Color("#ffaa71"), false, 2)
	_draw_planet(center, 93, Color("#747ae3"), false, 1)
	draw_polyline(foreground, Color("#b1bbefb3"), 1.6, true)
	var start := Vector2(86, 387)
	var ship_at := Vector2(166, 342)
	var curve := Curve2D.new()
	curve.add_point(start, Vector2.ZERO, Vector2(32, 2))
	curve.add_point(ship_at, Vector2(-26, 34), Vector2.ZERO)
	for step in 15:
		var ratio := float(step) / 14.0
		_draw_sprite(curve.sample(0, ratio), 0.7 + ratio * 1.6, PARTICLE_CELL, Color(MINT, lerpf(0.12, 0.85, ratio)))
	_draw_ship(ship_at, -0.92)
	_draw_sprite(Vector2(375, 363), 4, CRYSTAL_CELL, Color("#ffe19d"))


func _draw_glow(at: Vector2, radius: float, tint: Color) -> void:
	var extent := Vector2.ONE * radius
	draw_texture_rect(glow, Rect2(at - extent, extent * 2.0), false, tint)


func _draw_planet(at: Vector2, radius: float, tint: Color, target: bool, terrain := 0) -> void:
	_draw_glow(at, radius * 1.9, Color(tint, 0.37))
	_draw_sprite(at, radius, PLANET_CELL, tint)
	match terrain:
		0:
			draw_colored_polygon(_shape(at, radius, [Vector2(-.68,-.2), Vector2(-.43,-.52), Vector2(.03,-.47),
				Vector2(.17,-.13), Vector2(-.15,-.04), Vector2(-.28,.32), Vector2(-.52,.23)]), Color("#98e8c579"))
			draw_circle(at + Vector2(.38,.28) * radius, radius * .19, Color("#98e8c579"), true, -1, true)
		1:
			for latitude in [-0.61, -0.32, 0.02, 0.36, 0.60]:
				var width := sqrt(1.0 - latitude * latitude) * 0.76
				var band := _shape(at, radius, [Vector2(-width, latitude - .08), Vector2(-width * .2, latitude + .03),
					Vector2(width * .42, latitude + .06), Vector2(width, latitude - .03)])
				draw_polyline(band, Color(tint.lightened(.44), .55), maxf(2, radius * .09), true)
		2:
			for offset in [Vector2(-.32,-.32), Vector2(.4,-.14), Vector2(.12,.44)]:
				draw_circle(at + offset * radius, radius * .19, Color(tint.darkened(.63), .61), true, -1, true)
				draw_arc(at + offset * radius, radius * .19, .1, 2.7, 12, Color(tint.lightened(.55), .57), 1.1, true)
		3:
			var cracks := _shape(at, radius, [Vector2(-.71,-.38), Vector2(-.15,-.2), Vector2(-.27,.06),
				Vector2(.11,.19), Vector2(.4,.61)])
			draw_polyline(cracks, Color("#e0f8ffd0"), 1.8, true)
			draw_polyline(_shape(at, radius, [Vector2(-.27,.06), Vector2(.17,-.13), Vector2(.63,-.36)]), Color("#e0f8ffad"), 1.2, true)
		4:
			var ring := PackedVector2Array()
			for index in range(33):
				var phase := TAU * index / 32.0
				ring.append(at + Vector2(cos(phase) * 1.45, sin(phase) * .27).rotated(-.36) * radius)
			draw_polyline(ring, Color(tint.lightened(.6), .72), 2.2, true)
	if target:
		draw_arc(at, radius + 6, 0.24, TAU - 0.24, 38, Color(tint, 0.52), 1.2, true)


static func _shape(at: Vector2, radius: float, points: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point: Vector2 in points:
		result.append(at + point * radius)
	return result


func _symbol(at: Vector2, type: String, color: Color, radius: float) -> void:
	draw_circle(at, radius + 3, Color("#111524"), true, -1, true)
	match type:
		"landing":
			draw_circle(at, radius, color, false, 1.5, true)
			draw_polyline(_shape(at, radius, [Vector2(-.56,0), Vector2(-.14,.37), Vector2(.58,-.40)]), color, 2.0, true)
		"mine", "warning":
			draw_polyline(_shape(at, radius, [Vector2(0,-1), Vector2(.97,.72), Vector2(-.97,.72), Vector2(0,-1)]), color, 2.0, true)
			draw_line(at + Vector2(0,-radius * .44), at + Vector2(0,radius * .10), color, 2.0, true)
			draw_circle(at + Vector2(0,radius * .43), 1.1, color, true, -1, true)
		"hole":
			draw_arc(at, radius * .85, -.8, 4.6, 22, color, 2.3, true)
			draw_arc(at, radius * .47, 1.0, 5.4, 16, color, 1.4, true)
		"pulse":
			draw_polyline(_shape(at, radius, [Vector2(-1,.08), Vector2(-.45,.08), Vector2(-.09,-.78),
				Vector2(.27,.71), Vector2(.57,.08), Vector2(1,.08)]), color, 1.9, true)
		"rock":
			draw_polyline(_shape(at, radius, [Vector2(-.9,-.17), Vector2(-.48,-.87), Vector2(.32,-.9), Vector2(.92,-.18),
				Vector2(.57,.82), Vector2(-.39,.69), Vector2(-.9,-.17)]), color, 2.0, true)
			draw_circle(at + Vector2(.19,-.25) * radius, radius * .19, color, true, -1, true)
		"wind", "cloud", "rift":
			var glyph: String = {"wind": "»", "cloud": "≈", "rift": "↻"}[type]
			_center_copy(at + Vector2(0, 5), glyph, color, 18)


func _center_copy(at: Vector2, copy: String, tint: Color, font_size: int) -> void:
	var width := display_bold.get_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var start := at - Vector2(width / 2.0, 0)
	draw_string_outline(display_bold, start, copy, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color("#101220"))
	draw_string(display_bold, start, copy, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, tint)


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
			_draw_planet(at, entity.radius, entity.tint, entity.target, entity.terrain)
			if entity.target and not training:
				_center_copy(at + Vector2(0, entity.radius + 22), "%s ×%d" % [Model.ROUTES[entity.route], entity.route + 1], FONT_COLOR, 12)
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
			if entity.discovery == "crystals":
				_draw_sprite(at + Vector2(-11, 4), 5, CRYSTAL_CELL, tint)
				_draw_sprite(at + Vector2(11, 4), 5, CRYSTAL_CELL, tint)
				_center_copy(at + Vector2(0, 24), "+35", tint, 12)
		Kind.NEBULA, Kind.WIND, Kind.RIFT:
			_draw_glow(at, entity.radius, Color("#7845c6b0"))
			draw_arc(at, entity.radius, 0.0, TAU, 32, Color("#bc9df0"), 1.3, true)
			var field_icon: String = {Kind.NEBULA: "cloud", Kind.WIND: "wind", Kind.RIFT: "rift"}[entity.kind]
			_symbol(at, field_icon, Color("#dfcbff"), 10.0)
		_:
			var hazard_icon: String = {Kind.BLACK_HOLE: "hole", Kind.PULSAR: "pulse", Kind.ASTEROID: "rock", Kind.MINE: "mine"}[entity.kind]
			_symbol(at, hazard_icon, Color("#ffad91"), maxf(10, entity.radius))


func _draw_ship(at: Vector2, direction: float) -> void:
	var ship_points := PackedVector2Array([Vector2(11, 0), Vector2(-8, 7), Vector2(-6, 2), Vector2(-12, 0), Vector2(-6, -2), Vector2(-8, -7)])
	for index in ship_points.size():
		ship_points[index] = at + ship_points[index].rotated(direction)
	var tint := progress.selected_color(false)
	var intensity := 0.62 if progress.data.lightEffects else 0.34
	var radius := 23.0
	if active_pointer != NO_POINTER and not progress.data.reducedMotion:
		radius += charge * 7.0
	_draw_glow(at, radius, Color(tint.lerp(ACCENT, 0.34), intensity))
	draw_colored_polygon(ship_points, tint)
	if model.phase_charges > 0:
		draw_arc(at, 15.0, 0.0, TAU, 28, Color("#d9adff"), 1.6, true)
	draw_circle(at + Vector2.from_angle(direction) * 2.0, 2.7, Color("#251f53"), true, -1, true)


func _route_reward(route: int, perfect: bool) -> int:
	var combo_bonus := mini(12, (model.streak + 1) * 2) if perfect else 0
	return (3 + combo_bonus) * (route + 1)


func _discover_sector() -> String:
	biome_seen = Universe.biome(model.score + 1)
	progress.discover("biome-%d" % biome_seen)
	for entity in model.entities:
		if entity.discovery == "meteors":
			progress.discover("meteors")
			return "Chuva de meteoros · rochas em movimento"
		if entity.discovery == "crystals":
			return "Campo de cristais · colete a reserva dourada"
	return ""


func _choose_upgrade(index: int) -> void:
	if screen != Screen.UPGRADE:
		return
	if index >= 0 and not chosen_upgrades.has(index):
		chosen_upgrades.append(index)
		match index:
			0: orbit_shield = true
			1: model.expanded_preview = true
			2: model.stabilized = true
		_notice(UPGRADES[index].get_slice(" · ", 0) + " equipado")
	_resume_game()


func _replay_visit(visit: Dictionary) -> void:
	_begin(visit.seed)
	ghost_replay = visit.ghost if progress.data.showGhost else []


static func _hazard_name(kind: Model.Kind) -> String:
	match kind:
		Kind.BLACK_HOLE: return "buraco negro"
		Kind.PULSAR: return "pulsar"
		Kind.ASTEROID: return "asteroide"
		Kind.MINE: return "mina"
		_: return "planeta de saída"
