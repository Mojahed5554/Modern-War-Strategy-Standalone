extends SceneTree
## اختبار محدود للأنظمة الحرجة في النسخة الأولى.

const State := preload("res://scripts/sim/modern_war_state.gd")

func _init() -> void:
	var game := State.new()
	root.add_child(game)
	game.setup()
	if game.units.size() < 12 or game.buildings.size() < 6:
		_fail("السيناريو الأساسي لم يُنشئ الوحدات والمباني المتوقعة")
		return
	var first_id := int(game.units[0]["id"])
	game.order_move([first_id], Vector2i(8, 5))
	if game.get_unit_by_id(first_id).get("path", []).is_empty():
		_fail("لم يتم إنشاء مسار الحركة")
		return
	var credits_before := int(game.resources["credits"])
	for i in 30:
		game.advance(0.2)
	if int(game.resources["credits"]) <= credits_before:
		_fail("لم يعمل دخل الاقتصاد الدوري")
		return
	if not game.train_unit("infantry"):
		_fail("فشل إنتاج وحدة من المصنع")
		return
	if not game.build_at("defense", Vector2i(10, 9)):
		_fail("فشل إنشاء مبنى دفاعي")
		return
	if not game.save_game():
		_fail("فشل الحفظ المحلي")
		return
	if not game.load_game():
		_fail("فشل تحميل الحفظ المحلي")
		return
	print("MODERN_WAR_SMOKE_OK units=%d buildings=%d resources=%s" % [game.units.size(), game.buildings.size(), str(game.resources)])
	quit(0)

func _fail(message: String) -> void:
	push_error("MODERN_WAR_SMOKE_FAILED: " + message)
	quit(1)
