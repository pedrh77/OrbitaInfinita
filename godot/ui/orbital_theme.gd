extends RefCounted

const ATLAS_PATH := "res://assets/orbital_theme_atlas.png"
const SKY_PATH := "res://assets/orbital_theme_sky.jpg"
const CELL := Vector2(160, 160)
const TYPES := [1, 0, 2, 3, 4]
const SHIP_SPRITES := [0, 1, 2, 0, 1, 2, 0, 1, 2]

var atlas: Texture2D
var sky: Texture2D
var _pending := ""


func prepare() -> bool:
	if atlas != null and sky != null:
		return false
	var path := ATLAS_PATH if atlas == null else SKY_PATH
	if OS.has_feature("web") or DisplayServer.get_name() == "headless":
		_store(path, load(path))
		return true
	if _pending.is_empty():
		if ResourceLoader.load_threaded_request(path, "Texture2D") == OK:
			_pending = path
		else:
			_store(path, load(path))
		return true
	match ResourceLoader.load_threaded_get_status(_pending):
		ResourceLoader.THREAD_LOAD_LOADED:
			_store(_pending, ResourceLoader.load_threaded_get(_pending))
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_store(_pending, load(_pending))
		_:
			return false
	_pending = ""
	return true


func _store(path: String, texture: Texture2D) -> void:
	if path == ATLAS_PATH:
		atlas = texture
	else:
		sky = texture


func planet_texture(terrain: int) -> AtlasTexture:
	return _texture(planet_region(terrain))


func ship_texture(index: int) -> AtlasTexture:
	return _texture(ship_region(index))


func _texture(region: Rect2) -> AtlasTexture:
	var texture := AtlasTexture.new()
	texture.atlas = atlas
	texture.region = region
	texture.filter_clip = true
	return texture


static func planet_region(terrain: int) -> Rect2:
	return Rect2(Vector2(TYPES[clampi(terrain, 0, TYPES.size() - 1)] * CELL.x, 0), CELL)


static func ship_region(index: int) -> Rect2:
	return Rect2(Vector2(SHIP_SPRITES[posmod(index, SHIP_SPRITES.size())] * CELL.x, CELL.y), CELL)


static func draw_rings(canvas: CanvasItem, at: Vector2, radius: float, front: bool, strength := 1.0) -> void:
	var start := 0.0 if front else PI
	canvas.draw_set_transform(at, -0.39, Vector2(1.0, 0.21))
	canvas.draw_arc(Vector2.ZERO, radius * 1.48, start, start + PI, 42, Color("#c7abff66") * Color(1, 1, 1, strength), maxf(2.0, radius * 0.10), true)
	canvas.draw_arc(Vector2.ZERO, radius * 1.58, start, start + PI, 42, Color("#ece6ffbb") * Color(1, 1, 1, strength), 1.4, true)
	canvas.draw_set_transform(Vector2.ZERO)
