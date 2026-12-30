extends HBoxContainer


func show_route(textures: Array[Texture2D], colors: Array[Color]) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 8)
	for index in textures.size():
		if index > 0:
			var separator := Label.new()
			separator.text = "·"
			separator.add_theme_color_override("font_color", Color("#a6c7e2"))
			add_child(separator)
		var item := TextureRect.new()
		item.custom_minimum_size = Vector2(41, 41)
		item.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		item.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.texture = textures[index]
		item.modulate = colors[index]
		add_child(item)
	visible = not textures.is_empty()
