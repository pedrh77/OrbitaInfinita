extends RefCounted

const Model := preload("res://core/flight_model.gd")
const Generator := preload("res://world/sector_generator.gd")
const MAX_BRANCHES := 4
const MAX_POOL := 40
const BUDGET_USEC := 1400

var seed := 0
var level := 1
var ready := {}
var queue: Array[Dictionary] = []
var pool: Array[Model.Entity] = []
var hit_count := 0
var miss_count := 0
var cooldown := 0


func reset(next_seed: int) -> void:
	_clear_candidates()
	seed = next_seed
	level = 1
	hit_count = 0
	miss_count = 0
	cooldown = 0


func prepare(origin: Model.Entity, sector: int, activation_time: float) -> Array[Model.Entity]:
	return Generator.generate(seed, sector, origin, activation_time, _acquire)


func plan(world: Array[Model.Entity], next_level: int) -> void:
	_clear_candidates()
	level = next_level
	for planet in world:
		if planet.target and planet.orbit_radius == 0.0:
			prioritize(planet, planet.center)


func prioritize(target: Model.Entity, landing: Vector2) -> void:
	var cached: Dictionary = ready.get(target, {})
	if not cached.is_empty() and cached.center.distance_squared_to(landing) < 0.0001:
		return
	for index in range(queue.size() - 1, -1, -1):
		if queue[index].target == target:
			queue.remove_at(index)
	if queue.size() < MAX_BRANCHES:
		queue.push_front({"target": target, "center": landing})


func advance() -> void:
	if cooldown > 0:
		cooldown -= 1
		return
	if queue.is_empty():
		return
	var budget_start := Time.get_ticks_usec()
	var request: Dictionary = queue.pop_front()
	var target: Model.Entity = request.target
	if ready.has(target):
		_recycle(ready[target].world)
	var origin := Model.Entity.new(request.center, target.radius)
	var world := prepare(origin, level, 0.0)
	world.remove_at(0)
	ready[target] = {"center": request.center, "world": world}
	if Time.get_ticks_usec() - budget_start > BUDGET_USEC:
		cooldown = 3


func activate(origin: Model.Entity, sector: int, activation_time: float, old_world: Array[Model.Entity]) -> Array[Model.Entity]:
	var next: Array[Model.Entity] = [origin]
	var cached: Dictionary = ready.get(origin, {})
	if sector == level and not cached.is_empty() and origin.center.distance_squared_to(cached.center) < 0.0001:
		hit_count += 1
		for planet: Model.Entity in cached.world:
			planet.orbit_angle -= planet.orbit_speed * activation_time
			next.append(planet)
		ready.erase(origin)
	else:
		miss_count += 1
		next = prepare(origin, sector, activation_time)
	# Swap only after landing. All forces in the active flight keep their entities until this point.
	_clear_candidates()
	_recycle(old_world, origin)
	plan(next, sector + 1)
	return next


func release(world: Array[Model.Entity]) -> void:
	_clear_candidates()
	_recycle(world)


func recycle_previous(world: Array[Model.Entity]) -> void:
	_recycle(world)


func _acquire(at: Vector2, radius: float, kind: Model.Kind) -> Model.Entity:
	if pool.is_empty():
		return Model.Entity.new(at, radius, kind)
	var entity: Model.Entity = pool.pop_back()
	entity.reset(at, radius, kind)
	return entity


func _recycle(world: Array[Model.Entity], keep: Model.Entity = null) -> void:
	for entity in world:
		if entity != keep and pool.size() < MAX_POOL:
			pool.append(entity)


func _clear_candidates() -> void:
	for candidate: Dictionary in ready.values():
		_recycle(candidate.world)
	ready.clear()
	queue.clear()
