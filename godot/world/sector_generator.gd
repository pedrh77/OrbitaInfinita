extends RefCounted

const Model := preload("res://core/flight_model.gd")
const Kind := Model.Kind
const BIOMES := ["Zona Azul", "Nebulosa Violeta", "Cinturão Carmesim"]
const TERRAINS := ["Oceânico", "Gasoso", "Rochoso", "Gelado", "Anelado"]
const LAYOUT_VERSION := 2
const MARGIN := 38.0
const PALETTE := [Color("#7c5cff"), Color("#28c8d6"), Color("#ff6b9d"), Color("#ff9b54"), Color("#62d391"), Color("#c777ff")]
const EVENTS := {"crystals": "Campo de cristais", "meteors": "Chuva de meteoros"}


static func biome(level: int) -> int:
	return floori(float(level - 1) / 4.0) % BIOMES.size()


static func generate(run_seed: int, level: int, origin: Model.Entity, world_time: float, acquire: Callable = Callable()) -> Array[Model.Entity]:
	var random := RandomNumberGenerator.new()
	random.seed = (run_seed ^ (level * 1664525)) & 0xffffffff
	var entities: Array[Model.Entity] = [origin]
	var gap := random.randf_range(194.0, 223.0)
	var launch := origin.center - Vector2(0, origin.radius + 19.0)
	var left_room := launch.x - MARGIN
	var right_room := Model.FIELD_SIZE.x - MARGIN - launch.x
	var side := 1.0 if right_room >= left_room else -1.0
	var split := minf(left_room, right_room) >= 105.0
	if minf(left_room, right_room) >= 172.0 and random.randf() < 0.5:
		side *= -1.0

	var offsets := [_destination(random, side, 20.0, 25.0, 197.0, 224.0)]
	if split:
		offsets.append(_destination(random, -side, 31.0, 36.0, 147.0, 171.0))
		offsets.append(_destination(random, side, 54.0, 61.0, 161.0, 195.0))
	else:
		offsets.append(_destination(random, side, 43.0, 48.0, 233.0, 263.0))
		offsets.append(_destination(random, side, 68.0, 72.0, 204.0, 233.0))

	var available_colors := PALETTE.duplicate()
	var terrain := random.randi_range(0, TERRAINS.size() - 1)
	var direction := 1 if random.randf() > 0.5 else -1
	for route in offsets.size():
		var planet := _entity(launch + offsets[route], random.randf_range(28.0, 35.0), Kind.PLANET, acquire)
		planet.target = true
		planet.route = route
		planet.terrain = posmod(terrain + route * direction, TERRAINS.size())
		planet.tint = available_colors.pop_at(random.randi_range(0, available_colors.size() - 1))
		entities.append(planet)
	_add_phenomena(random, entities, origin, entities[1], gap, level, acquire)
	if level % 8 == 3:
		var cache: Model.Entity = entities.back()
		if cache.kind == Kind.CACHE:
			cache.discovery = "crystals"
	elif level % 12 == 10:
		for index in 2:
			var center := origin.center + Vector2(side * (88.0 + index * 48.0), -22.0 - index * 14.0)
			var meteor := _entity(center, 11.0, Kind.ASTEROID, acquire)
			meteor.discovery = "meteors"
			meteor.orbit_radius = 13.0
			meteor.orbit_speed = 1.1 + index * 0.23
			meteor.orbit_angle = index * PI - meteor.orbit_speed * world_time
			entities.append(meteor)
	return entities


static func _destination(random: RandomNumberGenerator, side: float, min_angle: float, max_angle: float,
		min_distance: float, max_distance: float) -> Vector2:
	var angle := deg_to_rad(random.randf_range(min_angle, max_angle)) * side
	return Vector2.UP.rotated(angle) * random.randf_range(min_distance, max_distance)


static func _add_phenomena(random: RandomNumberGenerator, entities: Array[Model.Entity], origin: Model.Entity, safe_target: Model.Entity, gap: float, level: int, acquire: Callable) -> void:
	var width := Model.FIELD_SIZE.x
	var zone_min := Vector2(58.0, origin.center.y - gap * 1.24)
	var zone_max := Vector2(width - 58.0, origin.center.y - maxf(132.0, gap * 0.42))
	var target: Model.Entity = entities[random.randi_range(1, entities.size() - 1)]
	var route_point := origin.center.lerp(target.center, random.randf_range(0.38, 0.62))
	var dust_position := _pick_position(random, entities, 7.0, route_point - Vector2(62, 38), route_point + Vector2(62, 38), 16.0)
	dust_position.x = clampf(dust_position.x, 15.0, width - 15.0)
	entities.append(_entity(dust_position, 7.0, Kind.DUST, acquire))
	var powers: Array[Model.Kind] = [Kind.SHIELD, Kind.BOOST]
	if level >= 4:
		powers.append_array([Kind.PHASE, Kind.CACHE])
	var count := 2 if level >= 7 and random.randf() < 0.42 else 1
	for index in count:
		var power := powers[random.randi_range(0, powers.size() - 1)]
		var radius := 17.0 if power == Kind.BOOST else (12.0 if power == Kind.CACHE else 10.0)
		var center := _pick_position(random, entities, radius, zone_min, zone_max, 24.0)
		entities.append(_entity(center, radius, power, acquire))
	if level % 8 == 3:
		var center := _pick_position(random, entities, 14.0, zone_min, zone_max, 20.0)
		entities.append(_entity(center, 14.0, Kind.CACHE, acquire))
		return
	if level < 3 or level % 12 == 10:
		return
	var threats: Array[Model.Kind] = [Kind.BLACK_HOLE]
	var unlocks: Array[Model.Kind] = [Kind.ASTEROID, Kind.NEBULA, Kind.MINE, Kind.PULSAR, Kind.WIND, Kind.RIFT]
	var unlock_levels := [4, 5, 6, 8, 10, 12]
	for index in unlocks.size():
		if level >= unlock_levels[index]:
			threats.append(unlocks[index])
	for index in range(threats.size() - 1, 0, -1):
		var swap_with := random.randi_range(0, index)
		var kind := threats[index]
		threats[index] = threats[swap_with]
		threats[swap_with] = kind
	for index in mini(5, 1 + floori(float(level - 3) / 5.0)):
		var kind := threats[index % threats.size()]
		if index == 0 and biome(level) == 1:
			kind = Kind.NEBULA
		elif index == 0 and biome(level) == 2:
			kind = Kind.ASTEROID
		var radius := _threat_radius(random, kind)
		var position := _pick_position(random, entities, radius, zone_min, zone_max, 26.0)
		if position.distance_to(origin.center) <= origin.radius + radius + 60.0 or not _clears_routes(position, radius, entities, origin, safe_target):
			continue
		var entity := _entity(position, radius, kind, acquire)
		entity.direction = 1.0 if random.randf() >= 0.5 else -1.0
		if kind == Kind.PULSAR:
			entity.gravity = -(265000.0 + level * 4500.0)
		entities.append(entity)


static func _entity(at: Vector2, radius: float, kind: Model.Kind, acquire: Callable) -> Model.Entity:
	if acquire.is_valid():
		return acquire.call(at, radius, kind)
	return Model.Entity.new(at, radius, kind)


static func _threat_radius(random: RandomNumberGenerator, kind: Model.Kind) -> float:
	match kind:
		Kind.ASTEROID:
			return random.randf_range(8, 13)
		Kind.BLACK_HOLE, Kind.PULSAR:
			return random.randf_range(13, 19)
		Kind.MINE:
			return 9.0
		Kind.NEBULA:
			return random.randf_range(38, 48)
		_:
			return random.randf_range(34, 43)


static func _pick_position(random: RandomNumberGenerator, occupied: Array[Model.Entity], radius: float, low: Vector2, high: Vector2, padding: float) -> Vector2:
	var best := low
	var best_clearance := -INF
	for attempt in 28:
		var point := Vector2(random.randf_range(low.x, high.x), random.randf_range(low.y, high.y))
		var clearance := INF
		for other in occupied:
			clearance = minf(clearance, point.distance_to(other.center) - other.radius - other.orbit_radius - radius)
		if clearance >= padding:
			return point
		if clearance > best_clearance:
			best = point
			best_clearance = clearance
	return best


static func _clears_routes(point: Vector2, radius: float, entities: Array[Model.Entity], origin: Model.Entity, safe: Model.Entity) -> bool:
	var launch := origin.center - Vector2(0, origin.radius + 19.0)
	for entity in entities:
		if entity.target:
			var clearance := radius + (46.0 if entity == safe else 27.0)
			if point.distance_to(Geometry2D.get_closest_point_to_segment(point, launch, entity.center)) < clearance:
				return false
	return true
