extends Node2D

const Model := preload("res://core/flight_model.gd")
const Generator := preload("res://world/sector_generator.gd")
const Kind := Model.Kind
const Mode := Model.Mode
const SIZE := Model.FIELD_SIZE
const FONT_COLOR := Color("#f0f1ff")
const MUTED := Color("#abb5d7")
const ACCENT := Color("#9c85ff")
const AIM_INTERVAL := 0.05
const NO_POINTER := -3
const KEYBOARD := -2
const MOUSE := -1

enum Screen { MENU, PLAY, PAUSED, OVER }

var model := Model.new()
var prediction := Model.Prediction.new()
var screen := Screen.MENU
var active_pointer := NO_POINTER
var aim_start := Vector2.ZERO
var angle := -PI / 2.0
var charge := 0.35
var preview_remaining := 0.0
var run_seed := 0
var shown_score := 0
var stars := PackedVector2Array()
var glow: GradientTexture2D
var trail := PackedVector2Array()
var wake_skip := 0
var burst_origin := Vector2.ZERO
var burst_left := 0.0
var hud: Label
var hint: Label
var overlay: CenterContainer
var heading: Label
var details: Label
var action: Button
var exit_button: Button
var pause_button: Button
var landscape := false


func _ready() -> void:
	_build_sky()
	_build_interface()
	landscape = _is_landscape()
	get_viewport().size_changed.connect(_resize)
	_show_menu()


func _build_sky() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 9137
	for index in 116:
		stars.append(Vector2(random.randf() * SIZE.x, random.randf() * SIZE.y))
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


func _build_interface() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = _label(17, FONT_COLOR)
	hud.position = Vector2(22, 19)
	layer.add_child(hud)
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
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = SIZE.x - 52
	var surface := _style(Color("#111830"), 23)
	surface.border_color = Color("#3c3960")
	surface.set_border_width_all(1)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		surface.set_content_margin(side, 23.0)
	panel.add_theme_stylebox_override("panel", surface)
	overlay.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 17)
	panel.add_child(column)
	heading = _label(31, FONT_COLOR)
	details = _label(16, MUTED)
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for label in [heading, details]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(label)
	action = _button("Jogar")
	action.pressed.connect(_primary_action)
	column.add_child(action)
	exit_button = _button("Voltar ao menu")
	exit_button.pressed.connect(_show_menu)
	column.add_child(exit_button)


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _style(color: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	return style


func _button(copy: String) -> Button:
	var button := Button.new()
	button.text = copy
	button.custom_minimum_size.y = 46
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_stylebox_override("normal", _style(Color("#5d45b9"), 12))
	button.add_theme_stylebox_override("hover", _style(Color("#7157cf"), 12))
	button.add_theme_stylebox_override("pressed", _style(Color("#4e389c"), 12))
	var focus := _style(Color.TRANSPARENT, 12)
	focus.border_color = Color("#cfbcff")
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)
	return button


func _show_menu() -> void:
	screen = Screen.MENU
	_reset_aim()
	_update_hud()
	_show_overlay("Órbita Infinita", "Mire, lance e encontre sua próxima órbita.", "Jogar")


func _show_overlay(title: String, copy: String, button: String, can_leave := false) -> void:
	heading.text = title
	details.text = copy
	action.text = button
	exit_button.visible = can_leave
	overlay.show()
	action.grab_focus()
	queue_redraw()


func _primary_action() -> void:
	if screen == Screen.PAUSED:
		_resume_game()
	else:
		_begin(randi_range(100000, 999999))


func _begin(seed_value: int) -> void:
	run_seed = seed_value
	shown_score = 0
	burst_left = 0.0
	trail.clear()
	_reset_aim()
	model.reset(Model.Entity.new(Vector2(SIZE.x * 0.5, SIZE.y * 0.72), 39.0))
	model.entities = Generator.generate(run_seed, 1, model.current, model.world_time)
	screen = Screen.PLAY
	overlay.hide()
	_update_hud()


func _pause_game() -> void:
	if screen != Screen.PLAY:
		return
	screen = Screen.PAUSED
	active_pointer = NO_POINTER
	model.reset_interpolation()
	_update_hud()
	_show_overlay("Em pausa", "Sua nave está à espera.", "Retomar", true)


func _resume_game() -> void:
	screen = Screen.PLAY
	model.reset_interpolation()
	preview_remaining = 0.0
	overlay.hide()
	_update_hud()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_GO_BACK_REQUEST]:
		_pause_game()
	elif what == NOTIFICATION_WM_MOUSE_EXIT:
		_cancel(MOUSE)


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


func _update_hud() -> void:
	var playing := screen == Screen.PLAY
	hud.visible = playing
	hint.visible = playing
	pause_button.visible = playing
	if playing:
		hud.text = "SETOR %02d   /   %d POUSOS" % [model.score + 1, model.score]
		hint.text = "Arraste para mirar. Solte para lançar." if model.mode == Mode.ORBIT else "Em voo"


func _unhandled_input(event: InputEvent) -> void:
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
	if event.keycode == KEY_ESCAPE and event.pressed:
		_pause_game()
	elif event.keycode == KEY_SPACE:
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
	model.launch(angle, charge)
	wake_skip = 0
	trail.clear()
	_burst(model.ship.position)
	_update_hud()


func _process(delta: float) -> void:
	if screen != Screen.PLAY:
		return
	var aiming := active_pointer != NO_POINTER
	if not model.advance_frame(delta, aiming, _after_step):
		_pause_game()
		return
	burst_left = maxf(0.0, burst_left - delta)
	if model.mode == Mode.ORBIT:
		preview_remaining -= delta
		if preview_remaining <= 1e-9:
			model.predict(angle, charge, prediction)
			preview_remaining = AIM_INTERVAL
	elif model.mode == Mode.LOST:
		screen = Screen.OVER
		_update_hud()
		_show_overlay("Viagem encerrada", "Planetas alcançados: %d" % model.score, "Jogar novamente", true)
	queue_redraw()


func _after_step() -> void:
	if shown_score != model.score:
		shown_score = model.score
		model.entities = Generator.generate(run_seed, model.score + 1, model.current, model.world_time)
		trail.clear()
		_reset_aim()
		_burst(model.ship.position)
		_update_hud()
	elif model.mode == Mode.FLIGHT:
		wake_skip = (wake_skip + 1) % 2
		if wake_skip == 0:
			if trail.size() >= 34:
				trail.remove_at(0)
			trail.append(model.ship.position)


func _burst(at: Vector2) -> void:
	burst_origin = at
	burst_left = 0.36


func _draw() -> void:
	var alpha := clampf(model.accumulator / Model.STEP, 0.0, 1.0)
	var camera := Vector2(0, lerpf(model.previous_camera_y, model.camera_y, alpha))
	_draw_sky(camera.y if screen != Screen.MENU else 0.0)
	if screen == Screen.MENU:
		_draw_planet(Vector2(354, 142), 49.0, Color("#28c8d6"), true)
		_draw_planet(Vector2(88, 554), 68.0, Color("#7c5cff"), false)
		return
	var world_time := lerpf(model.previous_world_time, model.world_time, alpha)
	for entity in model.entities:
		var point := entity.position_at(world_time) - camera
		if point.y + entity.radius >= -32 and point.y - entity.radius <= SIZE.y + 32:
			_draw_entity(entity, point)
	if model.mode == Mode.ORBIT:
		var color := Color("#aab4dc") if prediction.impact == null else (Color("#7af1cb") if prediction.impact.target else Color("#ff7897"))
		var skip := 5 if active_pointer != NO_POINTER else 9
		for index in range(0, prediction.points.size(), skip):
			draw_circle(prediction.points[index] - camera, 1.7, color, true, -1, true)
	elif model.mode == Mode.FLIGHT:
		for index in trail.size():
			var strength := float(index + 1) / trail.size()
			draw_circle(trail[index] - camera, 2.5 * strength, Color(0.58, 0.50, 1.0, strength * 0.65))
	if burst_left > 0.0:
		var phase := 1.0 - burst_left / 0.36
		for index in 16:
			var offset := Vector2.from_angle(index * TAU / 16.0) * (8.0 + phase * (27.0 + index % 4 * 5.0))
			draw_circle(burst_origin - camera + offset, 2.0, Color(0.70, 0.83, 1.0, 1.0 - phase))
	if model.mode != Mode.LOST:
		var ship_position := model.previous_ship.lerp(model.ship.position, alpha) - camera
		var direction := model.ship.velocity.angle() if model.mode == Mode.FLIGHT else angle
		_draw_ship(ship_position, direction)


func _draw_sky(camera: float) -> void:
	draw_rect(Rect2(Vector2.ZERO, SIZE), Color("#070b20"))
	_draw_glow(Vector2(30, 130), 310, Color("#241a62"))
	_draw_glow(Vector2(419, 535), 285, Color("#113047"))
	for index in stars.size():
		var point := stars[index]
		point.y = fposmod(point.y - camera * (0.09 + index % 3 * 0.05), SIZE.y)
		var brightness := 0.18 + 0.12 * (index % 5)
		draw_circle(point, 1.4 if index % 13 == 0 else 0.75, Color(0.71, 0.78, 1.0, brightness))


func _draw_glow(at: Vector2, radius: float, tint: Color) -> void:
	var extent := Vector2.ONE * radius
	draw_texture_rect(glow, Rect2(at - extent, extent * 2.0), false, tint)


func _draw_planet(at: Vector2, radius: float, tint: Color, target: bool) -> void:
	_draw_glow(at, radius * 1.9, Color(tint, 0.37))
	draw_circle(at, radius, tint.darkened(0.37), true, -1, true)
	draw_circle(at - Vector2(0.18, 0.20) * radius, radius * 0.73, tint, true, -1, true)
	draw_circle(at + radius * Vector2(-0.33, -0.35), radius * 0.14, tint.lightened(0.27), true, -1, true)
	draw_circle(at + radius * Vector2(0.39, 0.29), radius * 0.20, tint.darkened(0.22), true, -1, true)
	if target:
		draw_arc(at, radius + 6, 0.24, TAU - 0.24, 38, Color(tint, 0.55), 1.2, true)


func _draw_entity(entity: Model.Entity, at: Vector2) -> void:
	match entity.kind:
		Kind.PLANET:
			_draw_planet(at, entity.radius, entity.tint, entity.target)
		Kind.BOOST:
			if not entity.used:
				_draw_glow(at, 31.0, Color("#a466285c"))
				draw_arc(at, entity.radius, 0.0, TAU, 24, Color("#ffd880"), 2.0, true)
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
	_draw_glow(at, 23.0, Color(ACCENT, 0.62))
	draw_colored_polygon(ship_points, FONT_COLOR)
	draw_circle(at + Vector2.from_angle(direction) * 2.0, 2.7, Color("#251f53"), true, -1, true)
