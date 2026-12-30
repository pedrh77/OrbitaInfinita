extends VBoxContainer

signal selected(index: int)
signal confirmed(index: int, purchase: bool)
signal canceled

const INK := Color("#f4f8ff")
const MUTED := Color("#b3c4e1")
const MINT := Color("#7dffdc")
const DEEP := Color("#122340")

var preview: TextureRect
var name_label: Label
var caption: Label
var primary: Button
var cancel: Button
var tiles: GridContainer
var selected_index := -1
var rows: Array[Dictionary] = []


func _ready() -> void:
	add_theme_constant_override("separation", 6)


func configure(entries: Array[Dictionary], index: int, button_factory: Callable) -> void:
	rows = entries
	selected_index = clampi(index, 0, maxi(0, rows.size() - 1))
	preview = TextureRect.new()
	preview.custom_minimum_size.y = 116
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(preview)
	name_label = _label(20, INK)
	caption = _label(13, MUTED)
	tiles = GridContainer.new()
	tiles.columns = columns
	tiles.add_theme_constant_override("h_separation", 5)
	tiles.add_theme_constant_override("v_separation", 5)
	add_child(tiles)
	for i in rows.size():
		var row := rows[i]
		var tile: Button = button_factory.call(row.label)
		tile.custom_minimum_size = Vector2(0, 49)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.add_theme_font_size_override("font_size", 11)
		tile.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tile.icon = row.get("texture")
		tile.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		tile.add_theme_constant_override("icon_max_width", 25)
		tile.disabled = row.get("locked", false)
		tile.pressed.connect(_select.bind(i))
		tiles.add_child(tile)
	primary = button_factory.call("")
	primary.pressed.connect(_action)
	add_child(primary)
	cancel = button_factory.call("Cancelar compra")
	cancel.hide()
	cancel.pressed.connect(_cancel_purchase)
	add_child(cancel)
	_show()


@export var columns := 3


func _label(size: int, color: Color) -> Label:
	var result := Label.new()
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", color)
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(result)
	return result


func _select(index: int) -> void:
	selected_index = index
	cancel.hide()
	selected.emit(index)
	_show()


func _show() -> void:
	if rows.is_empty():
		preview.hide()
		name_label.text = "Explore para encontrar sua primeira descoberta"
		primary.hide()
		return
	var row := rows[selected_index]
	preview.texture = row.get("texture")
	preview.modulate = row.get("tint", Color.WHITE)
	preview.visible = preview.texture != null
	name_label.text = row.label
	caption.text = row.get("description", "")
	primary.visible = not str(row.get("action", "")).is_empty()
	primary.disabled = row.get("disabled", false)
	primary.text = row.get("action", "")
	for i in tiles.get_child_count():
		var tile: Button = tiles.get_child(i)
		var surface := StyleBoxFlat.new()
		surface.bg_color = Color("#184443") if i == selected_index else DEEP
		surface.border_color = MINT if i == selected_index else Color("#3a4665")
		surface.set_border_width_all(1)
		surface.set_corner_radius_all(11)
		tile.add_theme_stylebox_override("normal", surface)


func _action() -> void:
	if selected_index < 0 or primary.disabled:
		return
	var purchase: bool = rows[selected_index].get("purchase", false)
	if purchase and not cancel.visible:
		primary.text = "Confirmar · %s" % rows[selected_index].action.trim_prefix("Comprar · ")
		cancel.show()
		return
	cancel.hide()
	_show()
	confirmed.emit(selected_index, purchase)


func _cancel_purchase() -> void:
	cancel.hide()
	_show()
	canceled.emit()
