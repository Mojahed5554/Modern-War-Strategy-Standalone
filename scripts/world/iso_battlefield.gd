class_name ModernWarIsoBattlefield
extends Node2D
## طبقة العرض والتفاعل للخريطة الإيزومترية؛ لا تملك منطق القتال.

signal selection_changed
signal feedback(message: String)

const State := preload("res://scripts/sim/modern_war_state.gd")
const UnitCatalog := preload("res://scripts/data/unit_catalog.gd")
const BuildingCatalog := preload("res://scripts/data/building_catalog.gd")
const ARABIC_FONT := preload("res://assets/fonts/NotoSansArabic.ttf")
const TILE_W := 64.0
const TILE_H := 32.0

var game_state: ModernWarState
var zoom := 1.0
var pan := Vector2.ZERO
var input_enabled := true
var _dragging := false
var _drag_start := Vector2.ZERO
var _last_pointer := Vector2.ZERO
var _selection_rect := Rect2()
var _has_selection_rect := false
var _pulse := 0.0

func bind(state: ModernWarState) -> void:
	game_state = state
	game_state.changed.connect(queue_redraw)
	queue_redraw()

func _process(delta: float) -> void:
	_pulse += delta
	if game_state != null:
		queue_redraw()
	var pan_delta := Input.get_vector("camera_left", "camera_right", "camera_up", "camera_down")
	if pan_delta.length() > 0.0:
		pan += pan_delta * 260.0 * delta
		_clamp_pan()

func _draw() -> void:
	if game_state == null:
		return
	_draw_background()
	_draw_map()
	_draw_buildings()
	_draw_units()
	_draw_orders()
	if _has_selection_rect:
		draw_rect(_selection_rect, Color(0.25, 0.85, 0.75, 0.22), true)
		draw_rect(_selection_rect, Color("#5eead4"), false, 2.0)

func _draw_background() -> void:
	draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), Color("#06141a"), true)
	# شريط عمق بصري خلف الخريطة.
	draw_circle(Vector2(470, 360) + pan * 0.15, 440.0 * zoom, Color(0.05, 0.16, 0.19, 0.32))

func _draw_map() -> void:
	for y in State.MAP_HEIGHT:
		for x in State.MAP_WIDTH:
			var cell := Vector2i(x, y)
			var center := cell_to_screen(cell)
			var points := PackedVector2Array([center + Vector2(0, -TILE_H * 0.5 * zoom), center + Vector2(TILE_W * 0.5 * zoom, 0), center + Vector2(0, TILE_H * 0.5 * zoom), center + Vector2(-TILE_W * 0.5 * zoom, 0)])
			var kind := str(game_state.terrain.get(cell, "grass"))
			draw_colored_polygon(points, _terrain_color(kind))
			draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]), Color(0.04, 0.12, 0.14, 0.55), 1.0)
			_draw_terrain_detail(center, kind)

func _terrain_color(kind: String) -> Color:
	match kind:
		"grass": return Color("#275b4e")
		"desert": return Color("#8c7041")
		"mountain": return Color("#45525a")
		"forest": return Color("#21483f")
		"river": return Color("#1e5270")
		"bridge": return Color("#8a6d4b")
		"road": return Color("#53616a")
	return Color("#275b4e")

func _draw_terrain_detail(center: Vector2, kind: String) -> void:
	var s := zoom
	match kind:
		"mountain":
			draw_colored_polygon(PackedVector2Array([center + Vector2(-13, 5) * s, center + Vector2(0, -11) * s, center + Vector2(14, 5) * s]), Color("#8ba0a6"))
			draw_line(center + Vector2(0, -11) * s, center + Vector2(0, 9) * s, Color("#27343a"), 2.0 * s)
		"forest":
			for offset in [-10.0, 0.0, 10.0]:
				draw_circle(center + Vector2(offset, 0) * s, 6.0 * s, Color("#1a342f"))
				draw_colored_polygon(PackedVector2Array([center + Vector2(offset - 6, 2) * s, center + Vector2(offset, -11) * s, center + Vector2(offset + 6, 2) * s]), Color("#4f9a66"))
		"river":
			draw_line(center + Vector2(-12, -2) * s, center + Vector2(12, 2) * s, Color(0.36, 0.76, 0.92, 0.5), 2.0 * s)
		"bridge":
			for i in range(-2, 3):
				draw_line(center + Vector2(-11 + i * 5, -5) * s, center + Vector2(-7 + i * 5, 5) * s, Color("#d6a76b"), 2.0 * s)
		"road":
			draw_line(center + Vector2(-13, 0) * s, center + Vector2(13, 0) * s, Color("#b3a78c"), 2.0 * s)
		"desert":
			draw_circle(center + Vector2(9, -3) * s, 2.0 * s, Color("#d6bb72"))

func _draw_buildings() -> void:
	for building: Dictionary in game_state.buildings:
		var center := cell_to_screen(building["cell"])
		var spec := BuildingCatalog.get_building(str(building["type"]))
		var team_color := Color("#43d5c0") if int(building["team"]) == State.TEAM_PLAYER else Color("#ee6472")
		var base := PackedVector2Array([center + Vector2(-19, 3) * zoom, center + Vector2(0, -12) * zoom, center + Vector2(19, 3) * zoom, center + Vector2(0, 16) * zoom])
		draw_colored_polygon(base, Color(spec["color"]).darkened(0.35))
		draw_polyline(PackedVector2Array([base[0], base[1], base[2], base[3], base[0]]), team_color, 2.0 * zoom)
		draw_circle(center + Vector2(0, -4) * zoom, 7.0 * zoom, Color(spec["color"]))
		draw_string(ARABIC_FONT, center + Vector2(-30, 29) * zoom, str(spec["name"]), HORIZONTAL_ALIGNMENT_CENTER, 60.0 * zoom, int(9.0 * zoom), Color("#e9f7f5"))
		var ratio := clampf(float(building["hp"]) / float(building["max_hp"]), 0.0, 1.0)
		draw_rect(Rect2(center + Vector2(-18, 19) * zoom, Vector2(36, 3) * zoom), Color("#17252b"), true)
		draw_rect(Rect2(center + Vector2(-18, 19) * zoom, Vector2(36 * ratio, 3) * zoom), team_color, true)

func _draw_units() -> void:
	for unit: Dictionary in game_state.units:
		var center := cell_to_screen(unit["cell"]) + Vector2(0, -9) * zoom
		var spec := UnitCatalog.get_unit(str(unit["type"]))
		var team_color := Color("#4de1c1") if int(unit["team"]) == State.TEAM_PLAYER else Color("#ff6b78")
		var selected := int(unit["id"]) in game_state.selected_ids
		if selected:
			draw_arc(center + Vector2(0, 11) * zoom, 19.0 * zoom, 0.0, TAU, 32, Color(0.40, 1.0, 0.86, 0.9), 2.0 * zoom)
			var vision := float(spec["vision"]) * 3.0 * zoom
			draw_arc(center + Vector2(0, 11) * zoom, vision, -PI, PI, 32, Color(0.35, 0.9, 0.8, 0.08), 1.0 * zoom)
		draw_circle(center + Vector2(0, 9) * zoom, 11.0 * zoom, Color(0.02, 0.08, 0.09, 0.75))
		draw_circle(center + Vector2(0, 5) * zoom, 9.0 * zoom, team_color.darkened(0.3))
		_draw_unit_icon(center, str(unit["type"]), team_color)
		var ratio := clampf(float(unit["hp"]) / float(unit["max_hp"]), 0.0, 1.0)
		draw_rect(Rect2(center + Vector2(-15, 20) * zoom, Vector2(30, 3) * zoom), Color("#17252b"), true)
		draw_rect(Rect2(center + Vector2(-15, 20) * zoom, Vector2(30 * ratio, 3) * zoom), team_color, true)

func _draw_unit_icon(center: Vector2, unit_type: String, color: Color) -> void:
	var s := zoom
	match unit_type:
		"infantry", "repair":
			draw_circle(center + Vector2(0, 2) * s, 4 * s, color)
			draw_line(center + Vector2(0, 6) * s, center + Vector2(0, -6) * s, Color("#effffb"), 2 * s)
			draw_line(center + Vector2(-5, 0) * s, center + Vector2(5, 0) * s, Color("#effffb"), 2 * s)
		"scout":
			draw_colored_polygon(PackedVector2Array([center + Vector2(0, -8) * s, center + Vector2(7, 6) * s, center + Vector2(-7, 6) * s]), color)
		"armor":
			draw_rect(Rect2(center + Vector2(-7, -5) * s, Vector2(14, 10) * s), color, true)
			draw_line(center + Vector2(0, -5) * s, center + Vector2(8, -9) * s, Color("#effffb"), 2 * s)
		"artillery":
			draw_circle(center + Vector2(0, 3) * s, 6 * s, color)
			draw_line(center + Vector2(0, 1) * s, center + Vector2(8, -8) * s, Color("#effffb"), 3 * s)
		"drone":
			draw_line(center + Vector2(-8, -5) * s, center + Vector2(8, 5) * s, color, 3 * s)
			draw_line(center + Vector2(-8, 5) * s, center + Vector2(8, -5) * s, color, 3 * s)

func _draw_orders() -> void:
	for unit: Dictionary in game_state.units:
		if not unit["path"].is_empty():
			var previous := cell_to_screen(unit["cell"])
			for cell: Vector2i in unit["path"]:
				var next := cell_to_screen(cell)
				draw_line(previous, next, Color(0.35, 0.95, 0.85, 0.7), 2.0 * zoom)
				previous = next

func cell_to_screen(cell: Vector2i) -> Vector2:
	var origin := Vector2(485, 150) + pan
	return origin + Vector2((cell.x - cell.y) * TILE_W * 0.5, (cell.x + cell.y) * TILE_H * 0.5) * zoom

func screen_to_cell(position: Vector2) -> Vector2i:
	var origin := Vector2(485, 150) + pan
	var local := (position - origin) / maxf(zoom, 0.01)
	var a := local.x / (TILE_W * 0.5)
	var b := local.y / (TILE_H * 0.5)
	return Vector2i(floori((a + b) * 0.5 + 0.5), floori((b - a) * 0.5 + 0.5))

func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or game_state == null:
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_WHEEL_UP and mouse.pressed:
			zoom = clampf(zoom + 0.1, 0.65, 1.45)
			queue_redraw()
			return
		if mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN and mouse.pressed:
			zoom = clampf(zoom - 0.1, 0.65, 1.45)
			queue_redraw()
			return
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			if mouse.pressed:
				_begin_pointer(mouse.position)
			else:
				_end_pointer(mouse.position)
			return
		if mouse.button_index == MOUSE_BUTTON_RIGHT and mouse.pressed:
			_command_at(mouse.position)
			return
	if event is InputEventMouseMotion and _dragging:
		_update_pointer((event as InputEventMouseMotion).position)
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_begin_pointer(touch.position)
		else:
			_end_pointer(touch.position)
	if event is InputEventScreenDrag:
		_update_pointer((event as InputEventScreenDrag).position)

func _begin_pointer(position: Vector2) -> void:
	_dragging = true
	_drag_start = position
	_last_pointer = position
	_selection_rect = Rect2(position, Vector2.ZERO)
	_has_selection_rect = false

func _update_pointer(position: Vector2) -> void:
	if not _dragging:
		return
	if _has_selection_rect or _drag_start.distance_to(position) > 12.0:
		_has_selection_rect = true
		_selection_rect = Rect2(_drag_start, position - _drag_start).abs()
	else:
		pan += position - _last_pointer
		_clamp_pan()
	_last_pointer = position
	queue_redraw()

func _end_pointer(position: Vector2) -> void:
	if not _dragging:
		return
	_dragging = false
	if _has_selection_rect:
		_select_in_rect(_selection_rect)
	else:
		_select_or_command(position)
	_has_selection_rect = false
	queue_redraw()

func _select_in_rect(rect: Rect2) -> void:
	game_state.selected_ids.clear()
	for unit: Dictionary in game_state.units:
		if int(unit["team"]) == State.TEAM_PLAYER and rect.has_point(cell_to_screen(unit["cell"])):
			game_state.selected_ids.append(int(unit["id"]))
	emit_signal("selection_changed")

func _select_or_command(position: Vector2) -> void:
	var cell := screen_to_cell(position)
	var unit := game_state.get_unit_at(cell)
	if not unit.is_empty():
		if int(unit["team"]) == State.TEAM_PLAYER:
			game_state.selected_ids = [int(unit["id"])]
			emit_signal("selection_changed")
		else:
			if not game_state.selected_ids.is_empty():
				game_state.order_attack(game_state.selected_ids, int(unit["id"]))
				emit_signal("feedback", "تم إصدار أمر اشتباك")
		return
	var building := game_state.get_building_at(cell)
	if not building.is_empty():
		if int(building["team"]) == State.TEAM_PLAYER:
			emit_signal("selection_changed")
		else:
			emit_signal("feedback", "منشأة خصم: %s" % BuildingCatalog.get_building(str(building["type"]))["name"])
		return
	if not game_state.selected_ids.is_empty():
		game_state.order_move(game_state.selected_ids, cell)
		emit_signal("feedback", "تم تحديد الوجهة")

func _command_at(position: Vector2) -> void:
	var cell := screen_to_cell(position)
	var unit := game_state.get_unit_at(cell)
	if not unit.is_empty() and int(unit["team"]) == State.TEAM_ENEMY:
		game_state.order_attack(game_state.selected_ids, int(unit["id"]))
		emit_signal("feedback", "هجوم تكتيكي")
	else:
		game_state.order_move(game_state.selected_ids, cell)
		emit_signal("feedback", "تحرك إلى الإحداثيات %d، %d" % [cell.x, cell.y])

func _clamp_pan() -> void:
	pan.x = clampf(pan.x, -380.0, 250.0)
	pan.y = clampf(pan.y, -120.0, 260.0)
