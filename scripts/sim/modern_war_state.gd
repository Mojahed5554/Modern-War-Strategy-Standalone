class_name ModernWarState
extends Node
## محرك المحاكاة: سلطة اللعبة للحركة والاقتصاد والقتال والنتائج.

signal changed
signal event_emitted(event: Dictionary)
signal finished(won: bool, reason: String)

const UnitCatalog := preload("res://scripts/data/unit_catalog.gd")
const BuildingCatalog := preload("res://scripts/data/building_catalog.gd")
const TEAM_PLAYER := 0
const TEAM_ENEMY := 1
const MAP_WIDTH := 30
const MAP_HEIGHT := 22
const SAVE_PATH := "user://modern_war_save.json"

var terrain: Dictionary = {}
var units: Array = []
var buildings: Array = []
var resources: Dictionary = {"credits": 1250, "energy": 700, "fuel": 180, "materials": 420}
var selected_ids: Array[int] = []
var elapsed := 0.0
var _income_timer := 0.0
var _ai_timer := 0.0
var _next_id := 1
var _ended := false

func setup() -> void:
	reset()
	_generate_terrain()
	_spawn_default_scenario()
	emit_signal("changed")

func reset() -> void:
	terrain.clear()
	units.clear()
	buildings.clear()
	selected_ids.clear()
	resources = {"credits": 1250, "energy": 700, "fuel": 180, "materials": 420}
	elapsed = 0.0
	_income_timer = 0.0
	_ai_timer = 0.0
	_next_id = 1
	_ended = false

func _generate_terrain() -> void:
	for y in MAP_HEIGHT:
		for x in MAP_WIDTH:
			var kind := "grass"
			var noise := (x * 17 + y * 31 + x * y * 3) % 23
			if x >= 13 and x <= 14 and y > 1 and y < MAP_HEIGHT - 2:
				kind = "river"
			elif noise == 0 or (x > 20 and y < 7 and noise % 5 == 0):
				kind = "mountain"
			elif noise in [2, 7, 15]:
				kind = "forest"
			elif noise in [5, 12, 19]:
				kind = "desert"
			elif (x + y) % 11 == 0:
				kind = "road"
			terrain[Vector2i(x, y)] = kind
	# ممرات ثابتة لضمان قابلية لعب الخريطة.
		terrain[Vector2i(13, y)] = "river"
		terrain[Vector2i(14, y)] = "river"
	for y in range(8, 14):
		terrain[Vector2i(13, y)] = "bridge"
		terrain[Vector2i(14, y)] = "bridge"

func _spawn_default_scenario() -> void:
	spawn_building("command", TEAM_PLAYER, Vector2i(3, 5))
	spawn_building("factory", TEAM_PLAYER, Vector2i(6, 7))
	spawn_building("power", TEAM_PLAYER, Vector2i(2, 8))
	spawn_building("warehouse", TEAM_PLAYER, Vector2i(6, 3))
	spawn_building("command", TEAM_ENEMY, Vector2i(26, 16))
	spawn_building("factory", TEAM_ENEMY, Vector2i(23, 14))
	spawn_building("power", TEAM_ENEMY, Vector2i(27, 18))
	var player_spawn := [Vector2i(5, 5), Vector2i(5, 6), Vector2i(4, 7), Vector2i(7, 6), Vector2i(8, 7), Vector2i(4, 3), Vector2i(8, 4)]
	var player_types := ["infantry", "infantry", "scout", "armor", "artillery", "repair", "drone"]
	for i in player_spawn.size():
		spawn_unit(player_types[i], TEAM_PLAYER, player_spawn[i])
	var enemy_spawn := [Vector2i(24, 16), Vector2i(23, 17), Vector2i(25, 18), Vector2i(22, 15), Vector2i(27, 15), Vector2i(24, 19), Vector2i(21, 17), Vector2i(26, 13)]
	var enemy_types := ["infantry", "infantry", "scout", "armor", "armor", "artillery", "infantry", "drone"]
	for i in enemy_spawn.size():
		spawn_unit(enemy_types[i], TEAM_ENEMY, enemy_spawn[i])

func spawn_unit(unit_type: String, team: int, cell: Vector2i) -> int:
	var spec := UnitCatalog.get_unit(unit_type)
	var unit := {"id": _next_id, "type": unit_type, "team": team, "cell": cell, "hp": float(spec["hp"]), "max_hp": float(spec["hp"]), "level": 1, "path": [], "target_id": -1, "move_cd": 0.0, "attack_cd": 0.0}
	_next_id += 1
	units.append(unit)
	return int(unit["id"])

func spawn_building(building_type: String, team: int, cell: Vector2i) -> int:
	var spec := BuildingCatalog.get_building(building_type)
	var building := {"id": _next_id, "type": building_type, "team": team, "cell": cell, "hp": float(spec["hp"]), "max_hp": float(spec["hp"]), "level": 1}
	_next_id += 1
	buildings.append(building)
	return int(building["id"])

func advance(delta: float) -> void:
	if _ended:
		return
	elapsed += minf(delta, 0.25)
	_income_timer += delta
	_ai_timer += delta
	if _income_timer >= 1.0:
		_income_timer -= 1.0
		_apply_income()
	_update_movement(delta)
	_update_combat(delta)
	if _ai_timer >= 1.8:
		_ai_timer = 0.0
		_update_ai()
	_check_outcome()
	emit_signal("changed")

func _apply_income() -> void:
	for building: Dictionary in buildings:
		var spec := BuildingCatalog.get_building(str(building["type"]))
		var income: Dictionary = spec["income"]
		if int(building["team"]) == TEAM_PLAYER:
			for key in income.keys():
				resources[key] = maxi(0, int(resources.get(key, 0)) + int(income[key]))
		emit_signal("event_emitted", {"type": "income", "pos": building["cell"]})

func _update_movement(delta: float) -> void:
	for unit: Dictionary in units:
		if unit["path"].is_empty():
			continue
		unit["move_cd"] = float(unit["move_cd"]) - delta
		if unit["move_cd"] > 0.0:
			continue
			var next_cell: Vector2i = unit["path"].pop_front()
			if is_walkable(next_cell) and not _cell_occupied(next_cell, int(unit["id"])):
				unit["cell"] = next_cell
				unit["move_cd"] = 0.18 / maxf(0.5, float(UnitCatalog.get_unit(str(unit["type"]))["speed"]))
			else:
				unit["path"].clear()

func _update_combat(delta: float) -> void:
	var damage_events: Array = []
	for unit: Dictionary in units:
		unit["attack_cd"] = float(unit["attack_cd"]) - delta
		var target := get_unit_by_id(int(unit["target_id"]))
		if target.is_empty() or int(target["team"]) == int(unit["team"]):
			target = _nearest_enemy(unit)
			if not target.is_empty() and int(unit["team"]) == TEAM_ENEMY:
				unit["target_id"] = int(target["id"])
		if target.is_empty():
			continue
		var spec := UnitCatalog.get_unit(str(unit["type"]))
		var distance := _cell_distance(unit["cell"], target["cell"])
		if distance > float(spec["range"]):
			if unit["path"].is_empty():
				unit["path"] = _build_path(unit["cell"], target["cell"])
			continue
		if float(unit["attack_cd"]) <= 0.0:
			unit["attack_cd"] = float(spec["cooldown"])
			var amount := float(spec["damage"]) * (1.0 + 0.12 * (int(unit["level"]) - 1))
			if str(unit["type"]) == "repair":
				unit["hp"] = minf(float(unit["max_hp"]), float(unit["hp"]) + 10.0)
			else:
				damage_events.append({"target": int(target["id"]), "amount": amount, "source": int(unit["id"]), "pos": target["cell"]})
	for hit: Dictionary in damage_events:
		var victim := get_unit_by_id(int(hit["target"]))
		if victim.is_empty():
			continue
		victim["hp"] = float(victim["hp"]) - float(hit["amount"])
		emit_signal("event_emitted", {"type": "hit", "pos": hit["pos"], "team": victim["team"]})
		if float(victim["hp"]) <= 0.0:
			emit_signal("event_emitted", {"type": "unit_destroyed", "pos": victim["cell"], "team": victim["team"]})
			units.erase(victim)

func _update_ai() -> void:
	for unit: Dictionary in units:
		if int(unit["team"]) != TEAM_ENEMY:
			continue
		if int(unit["target_id"]) == -1:
			var target := _nearest_player_target(unit)
			if not target.is_empty():
				unit["target_id"] = int(target["id"])
	for building: Dictionary in buildings:
		if int(building["team"]) == TEAM_ENEMY and str(building["type"]) == "factory" and randf() > 0.45:
			var spawn := Vector2i(building["cell"]) + Vector2i(1, 0)
			if is_walkable(spawn) and not _cell_occupied(spawn, -1):
				spawn_unit("infantry" if randf() > 0.35 else "scout", TEAM_ENEMY, spawn)
				emit_signal("event_emitted", {"type": "ai_production", "pos": spawn})

func _nearest_enemy(unit: Dictionary) -> Dictionary:
	var best := {}
	var best_distance := 9999.0
	for other: Dictionary in units:
		if int(other["team"]) == int(unit["team"]):
			continue
		var distance := _cell_distance(unit["cell"], other["cell"])
		if distance < best_distance:
			best = other
			best_distance = distance
	return best

func _nearest_player_target(unit: Dictionary) -> Dictionary:
	var target := _nearest_enemy(unit)
	if not target.is_empty():
		return target
	var best := {}
	var best_distance := 9999.0
	for building: Dictionary in buildings:
		if int(building["team"]) == TEAM_PLAYER:
			var distance := _cell_distance(unit["cell"], building["cell"])
			if distance < best_distance:
				best = building
				best_distance = distance
	return best

func _check_outcome() -> void:
	if _ended:
		return
	var player_hq := _find_building("command", TEAM_PLAYER)
	var enemy_hq := _find_building("command", TEAM_ENEMY)
	if player_hq.is_empty() or float(player_hq["hp"]) <= 0.0:
		_ended = true
		emit_signal("finished", false, "تم تدمير مركز قيادتك")
	elif enemy_hq.is_empty() or float(enemy_hq["hp"]) <= 0.0:
		_ended = true
		emit_signal("finished", true, "تم تحييد مركز قيادة الخصم")

func _find_building(building_type: String, team: int) -> Dictionary:
	for building: Dictionary in buildings:
		if str(building["type"]) == building_type and int(building["team"]) == team:
			return building
	return {}

func get_unit_by_id(unit_id: int) -> Dictionary:
	for unit: Dictionary in units:
		if int(unit["id"]) == unit_id:
			return unit
	return {}

func get_building_at(cell: Vector2i) -> Dictionary:
	for building: Dictionary in buildings:
		if building["cell"] == cell:
			return building
	return {}

func get_unit_at(cell: Vector2i) -> Dictionary:
	for unit: Dictionary in units:
		if unit["cell"] == cell:
			return unit
	return {}

func is_walkable(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= MAP_WIDTH or cell.y >= MAP_HEIGHT:
		return false
	var kind := str(terrain.get(cell, "grass"))
	return kind not in ["mountain", "river", "water"]

func _cell_occupied(cell: Vector2i, except_id: int) -> bool:
	for unit: Dictionary in units:
		if int(unit["id"]) != except_id and unit["cell"] == cell:
			return true
	return false

func _cell_distance(a: Vector2i, b: Vector2i) -> float:
	return absf(float(a.x - b.x)) + absf(float(a.y - b.y))

func _build_path(start: Vector2i, target: Vector2i) -> Array:
	var path: Array = []
	var cursor := start
	var guard := 0
	while cursor != target and guard < 80:
		guard += 1
		var step := cursor
		if cursor.x != target.x:
			step.x += 1 if target.x > cursor.x else -1
		elif cursor.y != target.y:
			step.y += 1 if target.y > cursor.y else -1
		if not is_walkable(step):
			var alternatives := [cursor + Vector2i(0, 1), cursor + Vector2i(0, -1), cursor + Vector2i(1, 0), cursor + Vector2i(-1, 0)]
			var found := false
			for candidate: Vector2i in alternatives:
				if is_walkable(candidate) and _cell_distance(candidate, target) < _cell_distance(cursor, target) + 3.0:
					step = candidate
					found = true
					break
			if not found:
				break
		path.append(step)
		cursor = step
	return path

func order_move(ids: Array[int], target: Vector2i) -> void:
	for unit_id: int in ids:
		var unit := get_unit_by_id(unit_id)
		if unit.is_empty() or int(unit["team"]) != TEAM_PLAYER:
			continue
		unit["path"] = _build_path(unit["cell"], target)
		unit["target_id"] = -1
	emit_signal("event_emitted", {"type": "move_order", "pos": target})
	emit_signal("changed")

func order_attack(ids: Array[int], target_id: int) -> void:
	for unit_id: int in ids:
		var unit := get_unit_by_id(unit_id)
		if not unit.is_empty() and int(unit["team"]) == TEAM_PLAYER:
			unit["target_id"] = target_id
		emit_signal("event_emitted", {"type": "attack_order", "pos": get_unit_by_id(target_id).get("cell", Vector2i.ZERO)})

func build_at(building_type: String, cell: Vector2i) -> bool:
	var spec := BuildingCatalog.get_building(building_type)
	if not is_walkable(cell) or not get_building_at(cell).is_empty() or not get_unit_at(cell).is_empty():
		return false
	var cost: Dictionary = spec["cost"]
	if int(resources["credits"]) < int(cost["credits"]) or int(resources["materials"]) < int(cost["materials"]):
		return false
	resources["credits"] -= int(cost["credits"])
	resources["materials"] -= int(cost["materials"])
	spawn_building(building_type, TEAM_PLAYER, cell)
	emit_signal("event_emitted", {"type": "building_created", "pos": cell})
	emit_signal("changed")
	return true

func save_game() -> bool:
	var payload := {"version": 1, "elapsed": elapsed, "resources": resources, "units": _serialize_entities(units), "buildings": _serialize_entities(buildings), "terrain": _serialize_terrain()}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(payload))
	file.close()
	return true

func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary or int(parsed.get("version", 0)) != 1:
		return false
	resources = parsed.get("resources", resources)
	elapsed = float(parsed.get("elapsed", 0.0))
	units = _deserialize_entities(parsed.get("units", []))
	buildings = _deserialize_entities(parsed.get("buildings", []))
	if parsed.has("terrain"):
		terrain.clear()
		for item in parsed["terrain"]:
			terrain[Vector2i(int(item["x"]), int(item["y"]))] = str(item["kind"])
	_ended = false
	emit_signal("changed")
	return true

func _serialize_entities(items: Array) -> Array:
	var result: Array = []
	for item: Dictionary in items:
		var copy := item.duplicate(true)
		copy["x"] = int(item["cell"].x)
		copy["y"] = int(item["cell"].y)
		copy.erase("cell")
		copy.erase("path")
		result.append(copy)
	return result

func _deserialize_entities(items: Array) -> Array:
	var result: Array = []
	for item in items:
		var copy: Dictionary = item.duplicate(true)
		copy["cell"] = Vector2i(int(copy.get("x", 0)), int(copy.get("y", 0)))
		copy.erase("x")
		copy.erase("y")
		copy["path"] = []
		copy["target_id"] = -1
		result.append(copy)
		_next_id = maxi(_next_id, int(copy.get("id", 0)) + 1)
	return result

func _serialize_terrain() -> Array:
	var result: Array = []
	for cell in terrain.keys():
		result.append({"x": cell.x, "y": cell.y, "kind": terrain[cell]})
	return result

func summary() -> String:
	var alive_player := 0
	var alive_enemy := 0
	for unit: Dictionary in units:
		if int(unit["team"]) == TEAM_PLAYER:
			alive_player += 1
		else:
			alive_enemy += 1
	return "قواتك: %d   |   قوات الخصم: %d   |   زمن المعركة: %02d:%02d" % [alive_player, alive_enemy, int(elapsed) / 60, int(elapsed) % 60]

func train_unit(unit_type: String) -> bool:
	var spec := UnitCatalog.get_unit(unit_type)
	var cost: Dictionary = spec["cost"]
	if int(resources["credits"]) < int(cost["credits"]) or int(resources["fuel"]) < int(cost["fuel"]):
		return false
	var factory := {}
	for building: Dictionary in buildings:
		if int(building["team"]) == TEAM_PLAYER and str(building["type"]) == "factory":
			factory = building
			break
	if factory.is_empty():
		return false
	var spawn := Vector2i(factory["cell"]) + Vector2i(1, 0)
	if not is_walkable(spawn) or _cell_occupied(spawn, -1):
		spawn = Vector2i(factory["cell"]) + Vector2i(0, 1)
	if not is_walkable(spawn) or _cell_occupied(spawn, -1):
		return false
	resources["credits"] -= int(cost["credits"])
	resources["fuel"] -= int(cost["fuel"])
	spawn_unit(unit_type, TEAM_PLAYER, spawn)
	emit_signal("event_emitted", {"type": "production", "pos": spawn})
	emit_signal("changed")
	return true
