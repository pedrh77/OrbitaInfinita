extends RefCounted

const STEP := 1.0 / 120.0
const AIM_TIME_SCALE := 0.18
const PREVIEW_STEPS := 184
const MAX_FRAME_TIME := 0.25
const FIELD_SIZE := Vector2(440, 720)

enum Kind { PLANET, BLACK_HOLE, PULSAR, ASTEROID, MINE, NEBULA, WIND, RIFT, BOOST, DUST, SHIELD, PHASE, CACHE }
enum Mode { ORBIT, FLIGHT, LOST }
enum Loss { NONE, IMPACT, MINE, OUT_OF_BOUNDS }

signal collected(kind: Kind)
signal phase_consumed


class Body:
	var position: Vector2
	var velocity: Vector2

	func _init(at: Vector2, speed := Vector2.ZERO) -> void:
		position = at
		velocity = speed


class Entity:
	var center: Vector2
	var radius: float
	var kind: Kind
	var target := false
	var orbit_radius := 0.0
	var orbit_angle := 0.0
	var orbit_speed := 0.0
	var gravity := 0.0
	var direction := 1.0
	var tint := Color("#8071fa")
	var used := false
	var route := 0
	var terrain := 0
	var discovery := ""

	func _init(at: Vector2, size: float, type := Kind.PLANET) -> void:
		reset(at, size, type)

	func reset(at: Vector2, size: float, type: Kind) -> void:
		center = at
		radius = size
		kind = type
		target = false
		orbit_radius = 0.0
		orbit_angle = 0.0
		orbit_speed = 0.0
		gravity = 0.0
		direction = 1.0
		tint = Color("#8071fa")
		used = false
		route = 0
		terrain = 0
		discovery = ""

	func position_at(seconds: float) -> Vector2:
		if orbit_radius == 0.0:
			return center
		return center + Vector2.from_angle(orbit_angle + orbit_speed * seconds) * orbit_radius


class Prediction:
	var points := PackedVector2Array()
	var impact: Entity
	var impact_center := Vector2.ZERO
	var escaped := false
	var perfect := false


var ship := Body.new(Vector2.ZERO)
var previous_ship := Vector2.ZERO
var entities: Array[Entity] = []
var current: Entity
var mode := Mode.ORBIT
var score := 0
var streak := 0
var best_streak := 0
var perfect_landings := 0
var landing_reward := 0
var landing_contact := Vector2.ZERO
var loss := Loss.NONE
var impact_kind: int = -1
var phase_charges := 0
var expanded_preview := false
var stabilized := false
var elapsed := 0.0
var world_time := 0.0
var previous_world_time := 0.0
var camera_y := 0.0
var previous_camera_y := 0.0
var camera_target := 0.0
var accumulator := 0.0


func reset(start: Entity) -> void:
	entities.assign([start])
	current = start
	mode = Mode.ORBIT
	score = 0
	streak = 0
	best_streak = 0
	perfect_landings = 0
	landing_reward = 0
	_clear_loss()
	phase_charges = 0
	expanded_preview = false
	stabilized = false
	elapsed = 0.0
	world_time = 0.0
	previous_world_time = 0.0
	camera_y = 0.0
	previous_camera_y = 0.0
	camera_target = 0.0
	accumulator = 0.0
	_park_at_current()


func launch(angle: float, charge: float, boosted := false) -> void:
	if mode == Mode.ORBIT:
		mode = Mode.FLIGHT
		ship.velocity = launch_velocity(angle, charge, boosted)


func advance_frame(delta: float, aiming: bool, on_step: Callable = Callable()) -> bool:
	if delta > MAX_FRAME_TIME:
		reset_interpolation()
		return false
	accumulator += delta
	while accumulator + 1e-10 >= STEP:
		accumulator = maxf(0.0, accumulator - STEP)
		step(aiming)
		if on_step.is_valid():
			on_step.call()
		if mode == Mode.LOST:
			reset_interpolation()
			break
	return true


func reset_interpolation() -> void:
	accumulator = 0.0
	previous_ship = ship.position
	previous_camera_y = camera_y
	previous_world_time = world_time


func step(aiming: bool) -> void:
	previous_ship = ship.position
	previous_camera_y = camera_y
	previous_world_time = world_time
	elapsed += STEP
	world_time += STEP * AIM_TIME_SCALE if aiming and mode == Mode.ORBIT else STEP
	var camera_delta := camera_target - camera_y
	camera_y += camera_delta * minf(1.0, STEP * 3.5)
	if absf(camera_delta) < 0.35:
		camera_y = camera_target
	if mode != Mode.FLIGHT:
		return
	integrate(ship, entities, world_time, STEP)
	var impact := check_impact(ship, entities, world_time)
	if impact != null:
		if impact.target:
			_land(impact)
		elif phase_charges > 0:
			phase_charges -= 1
			entities.erase(impact)
			phase_consumed.emit()
		else:
			_lose(Loss.IMPACT, impact.kind)
		return
	_check_pickups()
	if mode != Mode.LOST and _outside(ship.position, camera_y):
		_lose(Loss.OUT_OF_BOUNDS)


func _check_pickups() -> void:
	for entity in entities:
		if entity.kind == Kind.DUST and not entity.used and touches(ship.position, entity, world_time, 11.0):
			entity.used = true
			collected.emit(entity.kind)
	var mine := _find_mine(ship, entities, world_time, [])
	for entity in entities:
		if entity == mine:
			break
		if entity.kind < Kind.BOOST or entity.kind == Kind.DUST or entity.used or not touches(ship.position, entity, world_time, 8.0):
			continue
		entity.used = true
		if entity.kind == Kind.BOOST:
			ship.velocity *= 1.18
		elif entity.kind == Kind.PHASE:
			phase_charges = mini(2, phase_charges + 1)
		collected.emit(entity.kind)
	if mine != null:
		if phase_charges > 0:
			phase_charges -= 1
			entities.erase(mine)
			phase_consumed.emit()
		else:
			_lose(Loss.MINE, Kind.MINE)


func _lose(cause: Loss, kind: int = -1) -> void:
	loss = cause
	impact_kind = kind
	mode = Mode.LOST


func _clear_loss() -> void:
	loss = Loss.NONE
	impact_kind = -1


func recover_to_orbit() -> void:
	_clear_loss()
	mode = Mode.ORBIT
	_park_at_current()
	reset_interpolation()


func _land(planet: Entity) -> void:
	landing_contact = ship.position
	streak = streak + 1 if _is_perfect(ship.velocity) else 0
	if streak > 0:
		perfect_landings += 1
		best_streak = maxi(best_streak, streak)
	landing_reward = 3 + mini(12, streak * 2)
	score += 1
	planet.center = planet.position_at(world_time)
	planet.orbit_radius = 0.0
	planet.target = false
	current = planet
	mode = Mode.ORBIT
	camera_target = current.center.y - FIELD_SIZE.y * 0.66
	_park_at_current()


func _is_perfect(velocity: Vector2) -> bool:
	return velocity.length_squared() < (535.0 if stabilized else 480.0) ** 2


static func _outside(point: Vector2, camera: float) -> bool:
	var y := point.y - camera
	return y > FIELD_SIZE.y + 90 or y < -160 or point.x < -120 or point.x > FIELD_SIZE.x + 120


func _park_at_current() -> void:
	ship.position = current.center - Vector2(0.0, current.radius + 19.0)
	previous_ship = ship.position
	ship.velocity = Vector2.ZERO


func predict(angle: float, charge: float, result: Prediction, boosted := false) -> void:
	_trace(Body.new(ship.position, launch_velocity(angle, charge, boosted)), result)


func predict_flight(result: Prediction) -> void:
	_trace(Body.new(ship.position, ship.velocity), result)


func _trace(probe: Body, result: Prediction) -> void:
	var boosts: Array[Entity] = []
	var exclusions: Array[Entity] = []
	var phases := phase_charges
	var preview_camera := camera_y
	result.impact = null
	result.escaped = false
	result.perfect = false
	result.points.clear()
	for index in (PREVIEW_STEPS + 64 if expanded_preview else PREVIEW_STEPS):
		var time := world_time + (index + 1) * STEP
		var camera_delta := camera_target - preview_camera
		preview_camera = camera_target if absf(camera_delta) < 0.35 else preview_camera + camera_delta * STEP * 3.5
		integrate(probe, entities, time, STEP, exclusions)
		result.points.append(probe.position)
		result.impact = check_impact(probe, entities, time, exclusions)
		if result.impact != null:
			if result.impact.target or phases == 0:
				result.impact_center = result.impact.position_at(time)
				result.perfect = result.impact.target and _is_perfect(probe.velocity)
				break
			phases -= 1
			exclusions.append(result.impact)
			result.impact = null
			continue
		var mine := _find_mine(probe, entities, time, exclusions)
		for entity in entities:
			if entity == mine:
				break
			if entity.kind in [Kind.BOOST, Kind.PHASE] and not entity.used and not boosts.has(entity) and touches(probe.position, entity, time, 8.0):
				boosts.append(entity)
				if entity.kind == Kind.BOOST:
					probe.velocity *= 1.18
				else:
					phases = mini(2, phases + 1)
		if mine != null:
			if phases == 0:
				result.impact = mine
				result.impact_center = mine.position_at(time)
				break
			phases -= 1
			exclusions.append(mine)
		elif _outside(probe.position, preview_camera):
			result.escaped = true
			break


static func launch_velocity(angle: float, charge: float, boosted := false) -> Vector2:
	return Vector2.from_angle(angle) * (255.0 + charge * 290.0) * (1.15 if boosted else 1.0)


static func integrate(body: Body, world: Array[Entity], time: float, delta: float, exclusions: Array[Entity] = []) -> void:
	var acceleration := Vector2.ZERO
	for entity in world:
		if (entity.kind != Kind.PLANET and entity.kind != Kind.PULSAR) or exclusions.has(entity):
			continue
		var hazard := entity.kind == Kind.PULSAR
		var influence := 210.0 + entity.radius * 6.0 if hazard else 190.0 + entity.radius * 3.4
		var offset := entity.position_at(time) - body.position
		var distance := maxf(1.0, offset.length())
		if distance >= influence:
			continue
		var proximity := 1.0 - distance / influence
		var smooth_influence := proximity * proximity * (3.0 - 2.0 * proximity)
		var mass := absf(entity.gravity) if hazard else 850000.0 * (0.72 + entity.radius / 52.0)
		var strength := minf(135.0 if hazard else 190.0, mass / (distance * distance + 1200.0) * smooth_influence)
		acceleration += offset / distance * strength * (-1.0 if hazard and entity.gravity < 0.0 else 1.0)
	body.velocity += acceleration * delta
	for entity in world:
		if entity.kind != Kind.NEBULA and entity.kind != Kind.WIND and entity.kind != Kind.RIFT:
			continue
		var offset := body.position - entity.center
		var distance := offset.length()
		if distance >= entity.radius:
			continue
		if entity.kind == Kind.NEBULA:
			body.velocity *= exp(-0.65 * delta)
		elif distance >= 1.0:
			var influence := (1.0 - distance / entity.radius) * delta * entity.direction
			if entity.kind == Kind.RIFT:
				body.velocity += Vector2(-offset.y, offset.x) / distance * 165.0 * influence
			else:
				body.velocity.x += 115.0 * influence
	body.position += body.velocity * delta


static func touches(position: Vector2, entity: Entity, time: float, padding: float) -> bool:
	var range_squared := (entity.radius + padding) * (entity.radius + padding)
	return position.distance_squared_to(entity.position_at(time)) < range_squared


static func check_impact(body: Body, world: Array[Entity], time: float, exclusions: Array[Entity] = []) -> Entity:
	for entity in world:
		if entity.kind <= Kind.PULSAR and not exclusions.has(entity) and touches(body.position, entity, time, 8.0):
			return entity
	for index in range(world.size() - 1, -1, -1):
		var entity := world[index]
		if entity.kind == Kind.ASTEROID and not exclusions.has(entity) and touches(body.position, entity, time, 7.0):
			return entity
	return null


static func _find_mine(body: Body, world: Array[Entity], time: float, exclusions: Array[Entity]) -> Entity:
	for entity in world:
		if entity.kind == Kind.MINE and not exclusions.has(entity) and touches(body.position, entity, time, 8.0):
			return entity
	return null
