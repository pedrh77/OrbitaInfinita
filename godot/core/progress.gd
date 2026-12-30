extends RefCounted

const Universe := preload("res://world/sector_generator.gd")
const HISTORY_LIMIT := 20
const GHOST_LIMIT := 124

const SHIPS := [
	["cometa", "Cometa", "#f7f8ff", 0], ["solar", "Solar", "#ffcf5c", 120],
	["nebula", "Nebulosa", "#ff6bce", 280], ["ion", "Íon", "#6ee7ff", 520],
	["void", "Vazio", "#ad8cff", 900], ["nova", "Supernova", "#ff724c", 1500],
	["aurora", "Aurora", "#7dffb2", 2200], ["quantum", "Quântica", "#65a4ff", 3600],
	["eclipse", "Eclipse", "#e3a7ff", 6000],
]
const TRAILS := [
	["classic", "Clássico", "#f7f8ff", 0], ["plasma", "Plasma", "#6ee7ff", 350],
	["solar", "Solar", "#ffcf5c", 700], ["nebula", "Nebulosa", "#ff6bce", 1100],
	["void", "Vácuo", "#9b63ff", 1800], ["aurora", "Aurora", "#70f0aa", 2600],
]
const ITEMS := [["shields", "Escudo de emergência", 250], ["boosters", "Impulso quântico", 180]]
const MISSIONS := {
	"reach": [35, 3, 1, 30, 5, "Alcance %d planetas", false, "Melhor marca em uma viagem"],
	"dust": [35, 20, 10, 25, 6, "Colete %d poeiras", false, "Em uma única viagem"],
	"land": [35, 3, 1, 20, 4, "Pouse em %d planetas", true, "Acumulado no dia"],
	"perfect": [30, 2, 1, 35, 6, "Faça %d pousos perfeitos", true, "Acumulado no dia"],
	"power": [25, 1, 1, 30, 8, "Ative %d benefícios", true, "Qualquer benefício conta"],
	"noShield": [30, 3, 1, 50, 8, "Alcance %d sem escudo", false, "Em uma única viagem"],
}
const LEGACY_KEY := "orbita-infinita-v1"
const SETTINGS_KEY := "orbita-infinita-performance-v1"
const LIMIT := 2147483647

var data := defaults()
var revision := 0
var save_problem := false
var prefix := "user://orbita-progress"


static func defaults() -> Dictionary:
	return {
		"best": 0, "coins": 0, "shields": 0, "boosters": 0, "runs": 0,
		"selected": "cometa", "owned": ["cometa"], "selectedTrail": "classic", "ownedTrails": ["classic"],
		"sound": true, "missionDay": "", "missionIds": [], "missionProgress": {}, "missionClaimed": [],
		"choice": "auto", "cap30": false,
		"volume": 100, "reducedMotion": false, "lightEffects": true, "haptics": false,
		"atlas": [], "history": [], "showGhost": true, "classicVisual": false,
	}


func load_progress() -> void:
	data = defaults()
	revision = 0
	var found_native := false
	for slot in 2:
		var path := "%s-%d.json" % [prefix, slot]
		if not FileAccess.file_exists(path):
			continue
		found_native = true
		var parser := JSON.new()
		if parser.parse(FileAccess.get_file_as_string(path)) != OK:
			continue
		var value: Variant = parser.data
		if value is Dictionary and value.get("schema") == 1 and value.get("data") is Dictionary:
			var candidate := _amount(value.get("revision"))
			if candidate > revision:
				data = normalize(value.data)
				revision = candidate
	if revision > 0:
		return
	save_problem = found_native
	if found_native:
		return
	if OS.has_feature("web"):
		var raw: Variant = JavaScriptBridge.eval(
			"(() => { try { return localStorage.getItem('%s'); } catch (_) { return null; } })()" % LEGACY_KEY, true)
		var options: Variant = JavaScriptBridge.eval(
			"(() => { try { return localStorage.getItem('%s'); } catch (_) { return null; } })()" % SETTINGS_KEY, true)
		if raw is String or options is String:
			var legacy: Variant = JSON.parse_string(raw) if raw is String else {}
			var graphics: Variant = JSON.parse_string(options) if options is String else {}
			import_legacy(legacy if legacy is Dictionary else null, graphics)


func import_legacy(value: Variant, graphics: Variant = null) -> bool:
	if revision > 0 or not value is Dictionary:
		return false
	var combined: Dictionary = value.duplicate()
	if graphics is Dictionary:
		for key in ["choice", "cap30"]:
			if graphics.has(key):
				combined[key] = graphics[key]
	var before := data
	data = normalize(combined)
	if commit():
		return true
	data = before
	return false


func commit() -> bool:
	var next := revision + 1
	var path := "%s-%d.json" % [prefix, next % 2]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		save_problem = true
		return false
	var content := JSON.stringify({"schema": 1, "revision": next, "data": data})
	file.store_string(content)
	file.flush()
	file.close()
	save_problem = FileAccess.get_file_as_string(path) != content
	if not save_problem:
		revision = next
	return not save_problem


static func _amount(value: Variant) -> int:
	if not (value is int or value is float) or not is_finite(float(value)):
		return 0
	return int(clampf(float(value), 0, LIMIT))


static func _owned(raw: Variant, catalog: Array) -> Array:
	var valid := [catalog[0][0]]
	if raw is Array:
		for item: Array in catalog:
			if item[3] > 0 and raw.has(item[0]):
				valid.append(item[0])
	return valid


static func normalize(raw: Dictionary) -> Dictionary:
	var clean := defaults()
	for key in ["best", "coins", "shields", "boosters", "runs"]:
		clean[key] = _amount(raw.get(key))
	clean.owned = _owned(raw.get("owned"), SHIPS)
	clean.ownedTrails = _owned(raw.get("ownedTrails"), TRAILS)
	for pair: Array in [["selected", "owned"], ["selectedTrail", "ownedTrails"]]:
		if clean[pair[1]].has(raw.get(pair[0])):
			clean[pair[0]] = raw[pair[0]]
	clean.sound = raw.get("sound") != false
	if typeof(raw.get("volume")) in [TYPE_INT, TYPE_FLOAT]:
		clean.volume = mini(100, _amount(raw["volume"]))
	clean.reducedMotion = raw.get("reducedMotion") == true
	clean.lightEffects = raw.get("lightEffects") != false
	clean.haptics = raw.get("haptics") == true
	clean.showGhost = raw.get("showGhost") != false
	clean.classicVisual = raw.get("classicVisual") == true
	var known: Variant = raw.get("atlas")
	if known is Array:
		for id: String in atlas_catalog():
			if known.has(id):
				clean.atlas.append(id)
	var visits: Variant = raw.get("history")
	if visits is Array:
		for row: Variant in visits.slice(0, HISTORY_LIMIT):
			if row is Dictionary and _amount(row.get("seed")) > 0:
				var visit := {}
				for key in ["seed", "date", "landings", "perfect", "combo", "dust", "layout"]:
					visit[key] = _amount(row.get(key))
				visit.ghost = _ghost(row.get("ghost"))
				clean.history.append(visit)
	var quality: Variant = raw.get("choice")
	if quality in ["auto", "eco", "balanced", "high"]:
		clean.choice = quality
	clean.cap30 = raw.get("cap30") == true
	var ids: Variant = raw.get("missionIds")
	var day: Variant = raw.get("missionDay")
	if ids is Array and ids.size() == MISSIONS.size() and day is String and day.length() == 10:
		var by_type := {}
		for id: Variant in ids:
			var mission := describe(id)
			if not mission.is_empty():
				by_type[mission.type] = id
		if by_type.size() == MISSIONS.size():
			clean.missionDay = day
			var progress: Variant = raw.get("missionProgress")
			var claimed: Variant = raw.get("missionClaimed")
			for type: String in MISSIONS:
				var id: String = by_type[type]
				clean.missionIds.append(id)
				if progress is Dictionary:
					clean.missionProgress[id] = _amount(progress.get(id))
				if claimed is Array and claimed.has(id):
					clean.missionClaimed.append(id)
	return clean


static func _ghost(raw: Variant) -> Array:
	if not raw is Array or raw.size() > GHOST_LIMIT:
		return []
	var points := []
	for point: Variant in raw:
		if not point is Array or point.size() != 2:
			return []
		for coordinate: Variant in point:
			if not (coordinate is float or coordinate is int) or not is_finite(float(coordinate)) or absf(float(coordinate)) > 2048:
				return []
		points.append(point)
	return points if points.size() >= 2 else []


static func atlas_catalog() -> Dictionary:
	var catalog := {}
	var biome_notes := ["Planetas de órbita estável.", "Nuvens reduzem a velocidade.", "Rochas dificultam as rotas."]
	var planet_notes := ["Uma atmosfera com brilho suave.", "A luz ressalta a atmosfera.",
		"Brilho mais discreto.", "Um reflexo frio no horizonte.", "Um fino anel de poeira."]
	for index in Universe.BIOMES.size():
		catalog["biome-%d" % index] = [Universe.BIOMES[index], biome_notes[index]]
	for index in Universe.TERRAINS.size():
		catalog["planet-%d" % index] = [Universe.TERRAINS[index], planet_notes[index]]
	catalog["crystals"] = [Universe.EVENTS.crystals, "Atravesse o campo para coletar 35 de poeira."]
	catalog["meteors"] = [Universe.EVENTS.meteors, "Meteoros em movimento. O símbolo marca a posição de cada rocha."]
	return catalog


func discover(id: String) -> void:
	if not data.atlas.has(id):
		data.atlas.append(id)


static func describe(id: Variant) -> Dictionary:
	if not id is String:
		return {}
	var parts := String(id).split("-")
	if parts.size() != 2 or not MISSIONS.has(parts[0]) or not parts[1].is_valid_int():
		return {}
	var spec: Array = MISSIONS[parts[0]]
	var index := int(parts[1]) - 1
	if index < 0 or index >= spec[0] or id != "%s-%d" % [parts[0], index + 1]:
		return {}
	var target: int = spec[1] + index * spec[2]
	return {"id": id, "type": parts[0], "target": target, "reward": spec[3] + index * spec[4],
		"title": spec[5] % target, "accumulate": spec[6], "copy": spec[7]}


func daily(day := "") -> Array:
	var date := Time.get_date_string_from_system() if day.is_empty() else day
	if data.missionDay != date:
		data.missionDay = date
		data.missionIds = []
		data.missionProgress = {}
		data.missionClaimed = []
		var state := 2166136261
		for byte in date.to_utf8_buffer():
			state = ((state ^ byte) * 16777619) & 0xffffffff
		for type: String in MISSIONS:
			var band := 12 if type == "power" else 18
			if type in ["reach", "noShield"]:
				band = mini(MISSIONS[type][0], maxi(7, data.best + 6))
			state = (state + 0x6d2b79f5) & 0xffffffff
			var t := ((state ^ (state >> 15)) * (state | 1)) & 0xffffffff
			t = (t ^ ((t + (t ^ (t >> 7)) * (t | 61)) & 0xffffffff)) & 0xffffffff
			var value := float((t ^ (t >> 14)) & 0xffffffff) / 4294967296.0
			data.missionIds.append("%s-%d" % [type, 1 + floori(value * band)])
	return data.missionIds.map(describe)


func record(type: String, amount: int) -> void:
	for mission: Dictionary in daily():
		if mission.type == type and not data.missionClaimed.has(mission.id):
			var before: int = data.missionProgress.get(mission.id, 0)
			data.missionProgress[mission.id] = mini(LIMIT, before + amount) if mission.accumulate else maxi(before, amount)
			return


func claim(id: String) -> int:
	for mission: Dictionary in daily():
		if mission.id == id and data.missionProgress.get(id, 0) >= mission.target and not data.missionClaimed.has(id):
			data.missionClaimed.append(id)
			credit(mission.reward)
			commit()
			return mission.reward
	return 0


func equip(item: Array, is_trail: bool) -> bool:
	var catalog := TRAILS if is_trail else SHIPS
	if not catalog.has(item):
		return false
	if not _owns_cosmetic(item, is_trail) and not _acquire_cosmetic(item, is_trail):
		return false
	data["selectedTrail" if is_trail else "selected"] = item[0]
	commit()
	return true


func purchase_cosmetic(item: Array, is_trail: bool) -> bool:
	var catalog := TRAILS if is_trail else SHIPS
	if not catalog.has(item) or _owns_cosmetic(item, is_trail) or not _acquire_cosmetic(item, is_trail):
		return false
	commit()
	return true


func _owns_cosmetic(item: Array, is_trail: bool) -> bool:
	var owned: Array = data.ownedTrails if is_trail else data.owned
	return owned.has(item[0])


func _acquire_cosmetic(item: Array, is_trail: bool) -> bool:
	if data.coins < item[3]:
		return false
	var owned: Array = data.ownedTrails if is_trail else data.owned
	data.coins -= item[3]
	owned.append(item[0])
	return true


func buy(item: Array) -> bool:
	if not ITEMS.has(item) or data.coins < item[2] or data[item[0]] >= LIMIT:
		return false
	data.coins -= item[2]
	data[item[0]] += 1
	commit()
	return true


func credit(amount: int) -> void:
	data.coins = clampi(data.coins + amount, 0, LIMIT)


func selected_color(is_trail: bool) -> Color:
	var selected: String = data.selectedTrail if is_trail else data.selected
	for item: Array in (TRAILS if is_trail else SHIPS):
		if item[0] == selected:
			return Color(item[2])
	return Color.WHITE


func ship_index() -> int:
	for index in SHIPS.size():
		if SHIPS[index][0] == data.selected:
			return index
	return 0
