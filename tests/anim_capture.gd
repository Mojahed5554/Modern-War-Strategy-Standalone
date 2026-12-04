extends SceneTree
## Animation QA: xvfb-run -a godot --path . -s res://tests/anim_capture.gd
## Freezes the simulation, lines up one of every animated unit kind and captures
## idle, mirrored idle, walk and attack poses close up with the HUD hidden.
const OUT := "/tmp/hallhero_captures"
const KINDS: Array[StringName] = [
	&"monitor", &"blaze", &"frost", &"psi", &"stretch", &"goon", &"blaster", &"brute", &"mech",
]
var main: Node
var frame := 0
var step := 0
var wait := 0
var lineup: Array[int] = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var packed := load("res://scenes/main.tscn") as PackedScene
	main = packed.instantiate()
	root.add_child(main)
	current_scene = main


func _capture(name_text: String) -> void:
	var image := root.get_viewport().get_texture().get_image()
	image.save_png("%s/%s.png" % [OUT, name_text])
	print("captured ", name_text)


func _units() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for id: int in lineup:
		if main.sim.units.has(id):
			list.append(main.sim.units[id])
	return list


func _pose(moving: bool, facing: float) -> void:
	for unit: Dictionary in _units():
		unit["moving"] = moving
		unit["facing"] = facing
		unit["attack_anim"] = 0.0
		unit["stun_timer"] = 0.0
		unit["slow_timer"] = 0.0


func _process(_delta: float) -> bool:
	frame += 1
	if wait > 0:
		wait -= 1
		return false
	var battlefield: Battlefield = main.battlefield
	var sim: RtsSimulation = main.sim
	match step:
		0:
			if frame > 40:
				main.start_match()
				wait = 10
				step += 1
		1:
			main.set_process(false)
			main.hud.visible = false
			var center: Vector2 = sim.building_center(&"main_hall") + Vector2(6.0, 4.0)
			for id: int in sim.units.keys():
				sim.units.erase(id)
			for index in KINDS.size():
				var offset := Vector2(float(index % 5) * 2.1 - 4.2, float(index / 5) * 3.4 - 1.2)
				if KINDS[index] == &"mech":
					offset = Vector2(4.6, 3.6)
				var unit := sim.spawn_unit(KINDS[index], center + offset)
				lineup.append(int(unit["id"]))
			_pose(false, 1.0)
			battlefield._zoom_target = 1.1
			battlefield.camera.zoom = Vector2(1.1, 1.1)
			battlefield.focus_on(center + Vector2(0.0, 1.1), true)
			wait = 30
			step += 1
		2:
			_capture("anim_01_idle")
			_pose(false, -1.0)
			wait = 12
			step += 1
		3:
			_capture("anim_02_idle_mirrored")
			_pose(true, 1.0)
			wait = 9
			step += 1
		4:
			_capture("anim_03_walk")
			_pose(false, 1.0)
			for unit: Dictionary in _units():
				unit["attack_anim"] = 0.35
			wait = 8
			step += 1
		5:
			_capture("anim_04_attack_a")
			wait = 7
			step += 1
		6:
			_capture("anim_05_attack_b")
			quit(0)
			return true
	return false
