class_name ModernWarBuildingCatalog
extends RefCounted
## بيانات المباني مستقلة عن المحاكاة لتوازن الاقتصاد والإنتاج.

static func all() -> Dictionary:
	return {
		"command": {"name": "مركز القيادة", "hp": 900, "income": {"credits": 45, "energy": 20, "materials": 12}, "cost": {"credits": 0, "materials": 0}, "color": Color("#38bdf8")},
		"factory": {"name": "مصنع المدرعات", "hp": 420, "income": {"credits": 8, "energy": -6, "materials": -5}, "cost": {"credits": 260, "materials": 80}, "color": Color("#f59e0b")},
		"power": {"name": "منشأة الطاقة", "hp": 300, "income": {"credits": 4, "energy": 55, "materials": 4}, "cost": {"credits": 160, "materials": 45}, "color": Color("#fde047")},
		"warehouse": {"name": "مستودع إمداد", "hp": 340, "income": {"credits": 6, "energy": 4, "materials": 28}, "cost": {"credits": 190, "materials": 55}, "color": Color("#a78bfa")},
		"research": {"name": "مركز التطوير", "hp": 260, "income": {"credits": 10, "energy": -14, "materials": 8}, "cost": {"credits": 310, "materials": 100}, "color": Color("#34d399")},
		"defense": {"name": "برج الحماية", "hp": 500, "income": {"credits": 0, "energy": -8, "materials": 0}, "cost": {"credits": 240, "materials": 70}, "color": Color("#fb7185")}
	}

static func get_building(building_type: String) -> Dictionary:
	var catalog := all()
	return catalog.get(building_type, catalog["command"]).duplicate(true)

static func types() -> Array[String]:
	return ["command", "factory", "power", "warehouse", "research", "defense"]
