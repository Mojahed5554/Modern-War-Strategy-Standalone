extends SceneTree
## AI visuals QA: xvfb-run -a godot --path . -s res://tests/ai_capture.gd
## Captures squads massing, a flank intent arrow with "Under threat" HUD status, and a guard alarm.
const OUT := "/tmp/hallhero_captures"
var main: Node
var frame := 0
var step := 0
var wait := 0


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


func _fast_forward(seconds: float) -> void:
	for index in int(seconds * 30.0):
		main.sim.step(1.0 / 30.0)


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
				wait = 20
				step += 1
		1:
			# Hand the player the gym so Grimsby has a room worth flanking.
			sim.buildings[&"gym"]["owner"] = RtsSimulation.TEAM_PLAYER
			sim.buildings[&"gym"]["control"] = 1.0
			for enemy: Dictionary in sim.enemies():
				if enemy["guard_room"] == &"gym":
					enemy["hp"] = 0.0
			sim.wave_index = 1
			sim._start_wave()
			_fast_forward(4.0)
			var squad: Dictionary = sim.ai.squads[0]
			battlefield.camera.zoom = Vector2(0.75, 0.75)
			battlefield.focus_on(squad["stage"], true)
			wait = 25
			step += 1
		2:
			_capture("ai_01_massing")
			_fast_forward(3.5)
			var target := Vector2(18, 26)
			for squad: Dictionary in sim.ai.squads:
				if squad["objective"] != &"":
					target = ((squad["centroid"] as Vector2) + sim.building_center(squad["objective"])) * 0.5
					print("squad ", squad["lane"], " -> ", squad["objective"], " state ", squad["state"])
			battlefield.camera.zoom = Vector2(0.6, 0.6)
			battlefield.focus_on(target, true)
			wait = 25
			step += 1
		3:
			_capture("ai_02_intent")
			var chem := sim.building_center(&"chem_lab")
			var ids: Array = []
			for hero: Dictionary in sim.heroes():
				ids.append(hero["id"])
				hero["pos"] = sim.free_point_near(chem + Vector2(3.5, 1.0))
			sim.command_move(ids, chem, true)
			_fast_forward(0.6)
			battlefield.camera.zoom = Vector2(0.9, 0.9)
			battlefield.focus_on(chem + Vector2(1.5, 0.5), true)
			wait = 8
			step += 1
		4:
			_capture("ai_03_alarm")
			print("chem alarm=", sim.buildings[&"chem_lab"].get("alarm", 0.0))
			quit(0)
			return true
	return false
