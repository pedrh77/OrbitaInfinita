extends VBoxContainer

signal selected(index: int)
signal skipped

var options: Array[Button] = []


func configure(names: Array, descriptions: Array, taken: Array[int], button_factory: Callable) -> void:
	add_theme_constant_override("separation", 8)
	var group := ButtonGroup.new()
	for index in names.size():
		var button: Button = button_factory.call("%s  %s" % [["◇", "◎", "△"][index], names[index]])
		button.toggle_mode = true
		button.button_group = group
		button.tooltip_text = descriptions[index]
		button.accessibility_description = descriptions[index]
		button.disabled = taken.has(index)
		button.pressed.connect(selected.emit.bind(index))
		add_child(button)
		options.append(button)
	var skip: Button = button_factory.call("Seguir sem melhoria")
	skip.pressed.connect(skipped.emit)
	add_child(skip)


func reset() -> void:
	for button in options:
		button.set_pressed_no_signal(false)
