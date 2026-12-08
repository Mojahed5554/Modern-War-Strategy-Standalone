extends Node2D
## Modern War Strategy — مدير التدفق والواجهة؛ المحاكاة والعرض مستقلان.

const ModernWarState := preload("res://scripts/sim/modern_war_state.gd")
const ModernWarIsoBattlefield := preload("res://scripts/world/iso_battlefield.gd")
const UnitCatalog := preload("res://scripts/data/unit_catalog.gd")
const ARABIC_FONT := preload("res://assets/fonts/NotoSansArabic.ttf")

var state: ModernWarState
var battlefield: ModernWarIsoBattlefield
var ui_layer: CanvasLayer
var ui_root: Control
var title_panel: PanelContainer
var title_side_card: PanelContainer
var hud_root: Control
var results_panel: PanelContainer
var resources_label: Label
var status_label: Label
var selection_label: Label
var toast_label: Label
var objective_label: Label
var pause_button: Button
var mode_label: Label
var _mode := "title"
var _paused := false
var _toast_time := 0.0

var palette := {
	"panel": Color("#0d242c"),
	"panel_alt": Color("#12313a"),
	"line": Color("#2d6870"),
	"mint": Color("#4de1c1"),
	"gold": Color("#f6c85f"),
	"danger": Color("#ff6b78"),
	"text": Color("#e9f7f5"),
	"muted": Color("#9cc5c4")
}

func _ready() -> void:
	battlefield = ModernWarIsoBattlefield.new()
	battlefield.name = "IsoBattlefield"
	battlefield.visible = false
	battlefield.feedback.connect(_show_toast)
	add_child(battlefield)
	_build_ui()
	_show_title()

func _process(delta: float) -> void:
	if _mode == "match" and state != null and not _paused:
		state.advance(delta)
		_update_hud()
	if _toast_time > 0.0:
		_toast_time -= delta
		if _toast_time <= 0.0:
			toast_label.visible = false

func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 20
	add_child(ui_layer)
	ui_root = Control.new()
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_theme_font_override("font", ARABIC_FONT)
	ui_layer.add_child(ui_root)
	# CanvasLayer لا يملك Control أبًا؛ طبّق الامتداد بعد الإضافة حتى يحصل
	# الجذر على مساحة الـViewport فعلًا على Android بدل أن يبدأ بحجم صفري.
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_root.size = get_viewport().get_visible_rect().size
	var background := ColorRect.new()
	background.name = "AndroidBackground"
	background.color = Color("06141a")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_root.add_child(background)
	ui_root.move_child(background, 0)
	_build_title_panel()
	_build_hud()
	_build_results()

func _style_box(color: Color, border: Color = Color.TRANSPARENT, radius := 14, width := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.border_color = border
	box.border_width_left = width
	box.border_width_right = width
	box.border_width_top = width
	box.border_width_bottom = width
	box.content_margin_left = 20
	box.content_margin_right = 20
	box.content_margin_top = 14
	box.content_margin_bottom = 14
	return box

func _label(text: String, size := 18, color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", ARABIC_FONT)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _button(text: String, callback: Callable, accent := false) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_override("font", ARABIC_FONT)
	button.custom_minimum_size = Vector2(0, 52)
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_color_override("font_color", palette["text"])
	button.add_theme_stylebox_override("normal", _style_box(palette["panel_alt"] if not accent else Color("#17645d"), palette["line"], 10, 1))
	button.add_theme_stylebox_override("hover", _style_box(Color("#1b4d56") if not accent else Color("#238d7c"), palette["mint"], 10, 2))
	button.add_theme_stylebox_override("pressed", _style_box(Color("#0a3036"), palette["mint"], 10, 2))
	button.pressed.connect(callback)
	return button

func _build_title_panel() -> void:
	title_panel = PanelContainer.new()
	title_panel.position = Vector2(54, 52)
	title_panel.size = Vector2(492, 610)
	title_panel.add_theme_stylebox_override("panel", _style_box(palette["panel"], palette["line"], 18, 2))
	ui_root.add_child(title_panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	title_panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	column.add_child(_label("مركز العمليات  /  الإصدار الأول", 14, palette["mint"]))
	var title := _label("MODERN WAR\nSTRATEGY", 36, palette["text"])
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.45))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 3)
	column.add_child(title)
	column.add_child(_label("قيادة قواعدك. إدارة مواردك. حسم المعركة.", 19, palette["gold"]))
	column.add_child(HSeparator.new())
	column.add_child(_label("نسخة لعب استراتيجية إيزومترية مستقلة تعمل دون اتصال. حرّك الكاميرا، حدّد الوحدات، ابنِ منشآتك، وواجه خصمًا آليًا يتوسع مع الوقت.", 16, palette["muted"]))
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 12)
	column.add_child(spacer)
	column.add_child(_button("بدء مناوشة", Callable(self, "_start_match"), true))
	column.add_child(_button("تحميل آخر معركة", Callable(self, "_load_from_title")))
	column.add_child(_button("Sandbox  —  قيد التطوير", Callable(self, "_sandbox_notice")))
	column.add_child(_label("المرحلة الحالية: خريطة قابلة للاستكشاف + وحدات + مبانٍ + اقتصاد + قتال + AI + حفظ محلي.\nالتحكم: لمس / سحب للتحديد، لمس الأرض للحركة، زر يمين للهجوم، WASD للتحريك، عجلة للتكبير.", 13, palette["muted"]))
	column.add_child(_label("Godot 4.x  •  Android Landscape  •  Offline-first", 12, palette["line"]))
	title_side_card = PanelContainer.new()
	title_side_card.position = Vector2(720, 98)
	title_side_card.size = Vector2(470, 430)
	title_side_card.add_theme_stylebox_override("panel", _style_box(Color(0.05, 0.16, 0.19, 0.82), Color("#1d4d55"), 18, 1))
	ui_root.add_child(title_side_card)
	var side_margin := MarginContainer.new()
	side_margin.add_theme_constant_override("margin_left", 26)
	side_margin.add_theme_constant_override("margin_right", 26)
	side_margin.add_theme_constant_override("margin_top", 24)
	side_margin.add_theme_constant_override("margin_bottom", 24)
	title_side_card.add_child(side_margin)
	var side_column := VBoxContainer.new()
	side_column.add_theme_constant_override("separation", 14)
	side_margin.add_child(side_column)
	side_column.add_child(_label("خريطة العمليات: مضيق الفجر", 24, palette["text"]))
	side_column.add_child(_label("مسرح إيزومتري 30 × 22 خلية", 14, palette["mint"]))
	side_column.add_child(_label("تضاريس متاحة", 14, palette["gold"]))
	side_column.add_child(_label("عشب  •  صحراء  •  غابة  •  جبال\nنهر  •  جسر  •  طريق", 16, palette["muted"]))
	side_column.add_child(HSeparator.new())
	side_column.add_child(_label("فئات القوات", 14, palette["gold"]))
	side_column.add_child(_label("مشاة  •  استطلاع  •  مدرعات  •  دعم ناري\nمسيّرات  •  إمداد وصيانة", 16, palette["muted"]))
	side_column.add_child(_label("كل الرسوم الأساسية مرسومة داخل Godot بمرئيات متناسقة، بلا شعارات أو أصول محمية.", 13, palette["muted"]))

func _build_hud() -> void:
	hud_root = Control.new()
	hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.visible = false
	ui_root.add_child(hud_root)
	var top := PanelContainer.new()
	top.position = Vector2(18, 16)
	top.size = Vector2(1244, 66)
	top.mouse_filter = Control.MOUSE_FILTER_STOP
	top.add_theme_stylebox_override("panel", _style_box(Color(0.04, 0.13, 0.16, 0.96), palette["line"], 12, 1))
	hud_root.add_child(top)
	var top_margin := MarginContainer.new()
	top_margin.add_theme_constant_override("margin_left", 18)
	top_margin.add_theme_constant_override("margin_right", 18)
	top.add_child(top_margin)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 18)
	top_margin.add_child(top_row)
	mode_label = _label("مناوشة  /  مضيق الفجر", 17, palette["gold"])
	mode_label.custom_minimum_size.x = 215
	top_row.add_child(mode_label)
	resources_label = _label("", 16, palette["text"])
	resources_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(resources_label)
	status_label = _label("", 14, palette["muted"])
	status_label.custom_minimum_size.x = 300
	top_row.add_child(status_label)
	pause_button = _button("إيقاف مؤقت", Callable(self, "_toggle_pause"))
	pause_button.custom_minimum_size.x = 125
	top_row.add_child(pause_button)
	var side := PanelContainer.new()
	side.position = Vector2(968, 100)
	side.size = Vector2(294, 492)
	side.mouse_filter = Control.MOUSE_FILTER_STOP
	side.add_theme_stylebox_override("panel", _style_box(Color(0.04, 0.14, 0.17, 0.95), palette["line"], 14, 1))
	hud_root.add_child(side)
	var side_margin := MarginContainer.new()
	side_margin.add_theme_constant_override("margin_left", 18)
	side_margin.add_theme_constant_override("margin_right", 18)
	side_margin.add_theme_constant_override("margin_top", 18)
	side_margin.add_theme_constant_override("margin_bottom", 18)
	side.add_child(side_margin)
	var side_column := VBoxContainer.new()
	side_column.add_theme_constant_override("separation", 8)
	side_margin.add_child(side_column)
	side_column.add_child(_label("لوحة القيادة", 22, palette["text"]))
	objective_label = _label("الهدف: احمِ مركز القيادة\nثم حيّد مركز الخصم.", 14, palette["gold"])
	side_column.add_child(objective_label)
	side_column.add_child(HSeparator.new())
	selection_label = _label("لا توجد وحدة محددة\nحدّد وحدة أو اسحب إطارًا فوق عدة وحدات.", 15, palette["muted"])
	selection_label.custom_minimum_size.y = 110
	side_column.add_child(selection_label)
	side_column.add_child(_button("تدريب مشاة  —  80¤", Callable(self, "_train_infantry")))
	side_column.add_child(_button("إنتاج مدرعة  —  220¤", Callable(self, "_train_armor")))
	side_column.add_child(_button("بناء برج حماية", Callable(self, "_build_defense"), true))
	side_column.add_child(_button("حفظ المعركة", Callable(self, "_save_game")))
	side_column.add_child(_button("العودة للقائمة", Callable(self, "_back_to_title")))
	toast_label = _label("", 16, palette["text"])
	toast_label.position = Vector2(38, 640)
	toast_label.size = Vector2(820, 46)
	toast_label.add_theme_stylebox_override("normal", _style_box(Color(0.04, 0.15, 0.17, 0.94), palette["mint"], 10, 1))
	toast_label.visible = false
	hud_root.add_child(toast_label)
	var hint := _label("اللمس: تحديد / حركة   •   السحب: تحديد متعدد   •   زر يمين: هجوم   •   عجلة: تكبير", 13, palette["muted"])
	hint.position = Vector2(32, 92)
	hud_root.add_child(hint)

func _build_results() -> void:
	results_panel = PanelContainer.new()
	results_panel.position = Vector2(380, 170)
	results_panel.size = Vector2(520, 350)
	results_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	results_panel.add_theme_stylebox_override("panel", _style_box(Color("#0d242c"), palette["mint"], 18, 2))
	results_panel.visible = false
	ui_root.add_child(results_panel)

func _show_title() -> void:
	_mode = "title"
	_paused = false
	title_panel.visible = true
	title_side_card.visible = true
	hud_root.visible = false
	results_panel.visible = false
	battlefield.visible = false

func _start_match() -> void:
	if state != null:
		state.queue_free()
	state = ModernWarState.new()
	state.name = "GameState"
	add_child(state)
	state.setup()
	state.event_emitted.connect(_on_state_event)
	state.finished.connect(_on_finished)
	battlefield.bind(state)
	battlefield.visible = true
	battlefield.input_enabled = true
	title_panel.visible = false
	title_side_card.visible = false
	hud_root.visible = true
	results_panel.visible = false
	_mode = "match"
	_paused = false
	pause_button.text = "إيقاف مؤقت"
	_show_toast("بدأت المعركة. حرّك الكاميرا وحدّد قواتك.")
	_update_hud()

func _load_from_title() -> void:
	_start_match()
	if state.load_game():
		_show_toast("تم تحميل آخر حفظ محلي.")
	else:
		_show_toast("لا يوجد حفظ سابق، بدأنا سيناريو جديدًا.")
	_update_hud()

func _sandbox_notice() -> void:
	_show_toast("محرر Sandbox قيد البناء؛ الحفظ المحلي متاح في وضع المناوشة الآن.")

func _toggle_pause() -> void:
	_paused = not _paused
	pause_button.text = "استئناف" if _paused else "إيقاف مؤقت"
	_show_toast("اللعبة متوقفة مؤقتًا." if _paused else "استؤنفت المعركة.")

func _update_hud() -> void:
	if state == null:
		return
	resources_label.text = "الطاقة %d   |   المواد %d   |   الوقود %d   |   الرصيد %d" % [int(state.resources["energy"]), int(state.resources["materials"]), int(state.resources["fuel"]), int(state.resources["credits"])]
	status_label.text = state.summary()
	var selected: Array = []
	for unit_id: int in state.selected_ids:
		var unit := state.get_unit_by_id(unit_id)
		if not unit.is_empty():
			selected.append(unit)
	if selected.is_empty():
		selection_label.text = "لا توجد وحدة محددة\nحدّد وحدة أو اسحب إطارًا فوق عدة وحدات."
	else:
		var first: Dictionary = selected[0]
		var spec := UnitCatalog.get_unit(str(first["type"]))
		selection_label.text = "%s  •  %s\nالفريق: صديق\nالصحة: %d / %d\nالسرعة: %.1f   الرؤية: %.1f\nالمحددون: %d" % [spec["name"], spec["role"], int(first["hp"]), int(first["max_hp"]), float(spec["speed"]), float(spec["vision"]), selected.size()]

func _train_infantry() -> void:
	_train_unit("infantry")

func _train_armor() -> void:
	_train_unit("armor")

func _train_unit(unit_type: String) -> void:
	if state == null:
		return
	if state.train_unit(unit_type):
		_show_toast("تم إرسال طلب إنتاج: %s" % UnitCatalog.get_unit(unit_type)["name"])
	else:
		_show_toast("الموارد أو المصنع غير كافٍ.")

func _build_defense() -> void:
	if state == null:
		return
	var target := Vector2i(5, 9)
	if not state.selected_ids.is_empty():
		var unit := state.get_unit_by_id(state.selected_ids[0])
		if not unit.is_empty():
			target = Vector2i(unit["cell"]) + Vector2i(1, 0)
	if state.build_at("defense", target):
		_show_toast("تم إنشاء برج حماية في %d، %d." % [target.x, target.y])
	else:
		_show_toast("لا يمكن البناء هنا أو الموارد غير كافية.")

func _save_game() -> void:
	if state != null and state.save_game():
		_show_toast("تم حفظ المعركة محليًا.")
	else:
		_show_toast("تعذر إنشاء ملف الحفظ.")

func _back_to_title() -> void:
	if state != null:
		state.queue_free()
		state = null
	_show_title()

func _on_state_event(event: Dictionary) -> void:
	var event_type := str(event.get("type", ""))
	if event_type == "unit_destroyed":
		_show_toast("تم تحييد وحدة معادية." if int(event.get("team", 0)) == ModernWarState.TEAM_ENEMY else "فقدت إحدى وحداتك.")
	elif event_type == "building_created":
		_show_toast("اكتمل البناء.")

func _on_finished(won: bool, reason: String) -> void:
	_mode = "result"
	_paused = true
	battlefield.input_enabled = false
	results_panel.visible = true
	for child in results_panel.get_children():
		child.queue_free()
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 26)
	results_panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)
	column.add_child(_label("انتصار عملياتي" if won else "خسارة عملياتية", 32, palette["mint"] if won else palette["danger"]))
	column.add_child(_label(reason, 20, palette["text"]))
	column.add_child(_label(state.summary() if state != null else "", 15, palette["muted"]))
	column.add_child(_label("هذه نتيجة النسخة الأولى القابلة للعب. ستتوسع الحملة وSandbox في المراحل اللاحقة.", 14, palette["gold"]))
	column.add_child(_button("إعادة المحاولة", Callable(self, "_restart_from_result"), true))
	column.add_child(_button("العودة للقائمة", Callable(self, "_back_to_title")))

func _restart_from_result() -> void:
	_start_match()

func _show_toast(message: String) -> void:
	if toast_label == null:
		return
	toast_label.text = message
	toast_label.visible = true
	_toast_time = 3.5
