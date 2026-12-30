extends RefCounted

const Model := preload("res://core/flight_model.gd")
const Kind := Model.Kind
const PALETTE := [Color("#7c5cff"), Color("#28c8d6"), Color("#ff6b9d"), Color("#ff9b54"), Color("#62d391"), Color("#c777ff")]


static func generate(run_seed: int, level: int, origin: Model.Entity, world_time: float, acquire: Callable = Callable()) -> Array[Model.Entity]:
	var random := RandomNumberGenerator.new()
	random.seed = (run_seed ^ (level * 1664525)) & 0xffffffff
	var entities: Array[Model.Entity] = [origin]
	var width := Model.FIELD_SIZE.x
	var height := Model.FIELD_SIZE.y
	var gap := minf(height * 0.37, 205.0 + level * 2.4)
	var reach := minf(width * 0.44, maxf(150.0, height * 0.72))
	var margin := minf(58.0, maxf(34.0, width * 0.12))
	var nearest := Vector2(maxf(margin, origin.center.x - reach), origin.center.y - gap * 1.62)
	var farthest := Vector2(minf(width - margin, origin.center.x + reach), origin.center.y - gap * 0.56)
	var safe_target: Model.Entity
	for index in (4 if level >= 5 else 3):
		var radius := maxf(20.0, 32.0 - level * 0.22 + random.randf() * 9.0)
		var moves := index % 2 == level % 2
		var orbit := random.randf_range(18.0, 38.0) if moves else 0.0
		var center := _pick_position(random, entities, radius + orbit, nearest, farthest, 34.0)
		var planet := _entity(center, radius, Kind.PLANET, acquire)
		planet.target = true
		planet.tint = PALETTE[(level + index * 2) % PALETTE.size()]
		if moves:
			planet.orbit_radius = orbit
			var speed := random.randf_range(0.42, 0.70)
			planet.orbit_speed = speed if random.randf() >= 0.5 else -speed
			planet.orbit_angle = random.randf_range(0.0, TAU) - planet.orbit_speed * world_time
		elif safe_target == null:
			safe_target = planet
		entities.append(planet)
	_add_phenomena(random, entities, origin, safe_target, gap, level, acquire)
	return entities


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
	if level < 3:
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
		var radius := _threat_radius(random, kind)
		var position := _pick_position(random, entities, radius, zone_min, zone_max, 26.0)
		var route := Geometry2D.get_closest_point_to_segment(position, origin.center, safe_target.center)
		if position.distance_to(origin.center) <= origin.radius + radius + 92.0 or position.distance_to(route) <= radius + 30.0:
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
