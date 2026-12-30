extends RefCounted
## Offline placement study. SectorStream does not call this experiment.

const Model := preload("res://core/flight_model.gd")
const PICKUP_DISTANCE := 25.0
const CHARGE := 0.40
const ANGLES := [0.0, -0.07, 0.07, -0.14, 0.14]
const DEVIATIONS := [0.09, 0.14, 0.19, 0.24]


static func propose(seed_value: int, level: int, world: Array[Model.Entity], time: float) -> Dictionary:
	if world.is_empty():
		return {}
	var reserve: Model.Entity
	var destinations: Array[Model.Entity] = []
	for entity in world:
		if entity.discovery == "crystals" and entity.kind == Model.Kind.CACHE:
			reserve = entity
		if entity.target:
			destinations.append(entity)
	if reserve == null or destinations.is_empty():
		return {}

	var model := Model.new()
	model.reset(world[0])
	model.entities = world
	model.world_time = time
	model.camera_y = world[0].center.y - Model.FIELD_SIZE.y * 0.66
	model.camera_target = model.camera_y
	var direct_paths := {}
	for destination in destinations:
		var angle := _direct_angle(model, destination)
		if is_nan(angle):
			return {}
		direct_paths[destination] = angle

	var random := RandomNumberGenerator.new()
	random.seed = (seed_value ^ (level * 1013904223)) & 0xffffffff
	var order := random.randi_range(0, destinations.size() - 1)
	var side := 1.0 if random.randf() < 0.5 else -1.0
	var result := Model.Prediction.new()
	var baseline := Model.Prediction.new()
	for index in destinations.size():
		var destination := destinations[(order + index) % destinations.size()]
		var direct: float = direct_paths[destination]
		model.predict(direct, CHARGE, baseline)
		for deviation: float in DEVIATIONS:
			for sign_value: float in [side, -side]:
				var angle := direct + deviation * sign_value
				model.predict(angle, CHARGE, result)
				if result.impact != destination:
					continue
				for fraction in [0.40, 0.52, 0.63]:
					var at := result.points[floori((result.points.size() - 1) * fraction)]
					if _fits(world, reserve, at, time) and _separated(at, baseline.points):
						return {"position": at, "angle": angle, "charge": CHARGE, "destination": destination}
	return {}


static func _direct_angle(model: Model, destination: Model.Entity) -> float:
	var direct := model.ship.position.angle_to_point(destination.position_at(model.world_time))
	var result := Model.Prediction.new()
	for offset: float in ANGLES:
		model.predict(direct + offset, CHARGE, result)
		if result.impact == destination:
			return direct + offset
	return NAN


static func _fits(world: Array[Model.Entity], reserve: Model.Entity, point: Vector2, time: float) -> bool:
	if point.x < 20.0 or point.x > Model.FIELD_SIZE.x - 20.0:
		return false
	for entity in world:
		if entity != reserve and Model.touches(point, entity, time, reserve.radius + entity.orbit_radius + 6.0):
			return false
	return true


static func _separated(point: Vector2, points: PackedVector2Array) -> bool:
	for query in points:
		if point.distance_squared_to(query) < PICKUP_DISTANCE * PICKUP_DISTANCE:
			return false
	return true
