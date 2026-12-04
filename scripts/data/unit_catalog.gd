class_name ModernWarUnitCatalog
extends RefCounted
## بيانات الوحدات منفصلة عن المحاكاة لتسهيل التوازن وإضافة أنواع جديدة.

static func all() -> Dictionary:
	return {
		"infantry": {"name": "مشاة", "role": "برية", "hp": 90, "speed": 2.3, "vision": 5.0, "range": 3.2, "damage": 18, "cooldown": 1.1, "cost": {"credits": 80, "fuel": 2}, "color": Color("#64d6a5")},
		"scout": {"name": "استطلاع", "role": "برية", "hp": 70, "speed": 3.5, "vision": 8.0, "range": 2.6, "damage": 10, "cooldown": 0.7, "cost": {"credits": 110, "fuel": 3}, "color": Color("#7dd3fc")},
		"armor": {"name": "مدرعة", "role": "برية", "hp": 190, "speed": 1.7, "vision": 5.5, "range": 4.0, "damage": 34, "cooldown": 1.6, "cost": {"credits": 220, "fuel": 8}, "color": Color("#f6c85f")},
		"artillery": {"name": "دعم ناري", "role": "دعم", "hp": 110, "speed": 1.2, "vision": 6.5, "range": 7.0, "damage": 48, "cooldown": 2.8, "cost": {"credits": 300, "fuel": 12}, "color": Color("#fb923c")},
		"drone": {"name": "طائرة مسيّرة", "role": "جوي", "hp": 85, "speed": 4.1, "vision": 9.0, "range": 5.0, "damage": 28, "cooldown": 1.5, "cost": {"credits": 260, "fuel": 10}, "color": Color("#c4b5fd")},
		"repair": {"name": "إمداد وصيانة", "role": "دعم", "hp": 120, "speed": 1.8, "vision": 5.0, "range": 2.0, "damage": 0, "cooldown": 2.0, "cost": {"credits": 180, "fuel": 4}, "color": Color("#a7f3d0")}
	}

static func get_unit(unit_type: String) -> Dictionary:
	var catalog := all()
	return catalog.get(unit_type, catalog["infantry"]).duplicate(true)

static func types() -> Array[String]:
	return ["infantry", "scout", "armor", "artillery", "drone", "repair"]
