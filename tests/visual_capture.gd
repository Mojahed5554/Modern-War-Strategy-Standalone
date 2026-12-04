extends SceneTree
## Scripted screenshots for visual QA: xvfb-run -a godot --path . -s res://tests/visual_capture.gd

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
	var sim: RtsSimulation = main.sim
	var ticks := int(seconds * 30.0)
	for index in ticks:
		sim.step(1.0 / 30.0)


func _hero_ids() -> Array:
	var ids: Array = []
	for hero: Dictionary in main.sim.heroes():
		ids.append(int(hero["id"]))
	return ids


func _process(_delta: float) -> bool:
	frame += 1
	if wait > 0:
		wait -= 1
		return false
	var battlefield: Battlefield = main.battlefield
	var sim: RtsSimulation = main.sim
	match step:
		0:
			if frame > 50:
				_capture("01_title")
				main.start_match()
				wait = 30
				step += 1
		1:
			_capture("02_match_start")
			battlefield.select_all_heroes()
			wait = 10
			step += 1
		2:
			_capture("03_selected_squad")
			sim.command_move(_hero_ids(), sim.building_center(&"gym") + Vector2(0, 2.5), true)
			_fast_forward(14.0)
			battlefield.focus_on(sim.building_center(&"gym"), true)
			wait = 20
			step += 1
		3:
			_capture("04_gym_fight")
			_fast_forward(16.0)
			battlefield.focus_on(sim.building_center(&"gym") + Vector2(1, 1), true)
			wait = 20
			step += 1
		4:
			_capture("05_gym_progress")
			sim.reputation += 600
			sim.buildings[&"gym"]["owner"] = RtsSimulation.TEAM_PLAYER
			sim.buildings[&"gym"]["control"] = 1.0
			battlefield.select_building(&"gym")
			sim.queue_training(&"gym")
			sim.queue_training(&"gym")
			wait = 15
			step += 1
		5:
			_capture("06_room_selected")
			sim.call_wave_early()
			_fast_forward(0.5)
			wait = 12
			step += 1
		6:
			_capture("07_wave_banner")
			_fast_forward(14.0)
			var ids := _hero_ids()
			var foes := sim.enemies()
			if not foes.is_empty():
				sim.command_move(ids, foes[0]["pos"], true)
				_fast_forward(6.0)
				battlefield.focus_on(sim.heroes()[0]["pos"] if not sim.heroes().is_empty() else foes[0]["pos"], true)
				battlefield.selected.clear()
				for id: int in ids:
					if sim.units.has(id):
						battlefield.selected.append(id)
				battlefield.selection_changed.emit()
				sim.command_power(battlefield.selected)
			wait = 8
			step += 1
		7:
			_capture("08_combat_powers")
			sim.hype = RtsSimulation.HYPE_MAX
			wait = 20
			step += 1
		8:
			_capture("09_hype_full")
			main._cmd_surge()
			wait = 24
			step += 1
		9:
			_capture("10_surge")
			main._help.visible = true
			wait = 8
			step += 1
		10:
			_capture("11_help")
			main._help.visible = false
			main._set_paused(true)
			wait = 8
			step += 1
		11:
			_capture("12_pause")
			main._set_paused(false)
			sim.result = &"victory"
			sim.score = maxi(sim.score, 4200)
			main._show_result(&"victory")
			wait = 50
			step += 1
		12:
			_capture("13_result")
			main.results._name_edit.text = "JUN"
			main.results._sign()
			wait = 30
			step += 1
		13:
			_capture("14_result_signed")
			main._show_title()
			main.results.show_table(&"varsity")
			wait = 30
			step += 1
		14:
			_capture("15_hall_of_fame")
			main.results.visible = false
			main.start_match()
			main.set_touch_mode(true)
			root.get_viewport().size = Vector2i(1560, 720)
			wait = 30
			step += 1
		15:
			main.battlefield.select_all_heroes()
			wait = 10
			step += 1
		16:
			_capture("16_touch_landscape")
			root.get_viewport().size = Vector2i(720, 1560)
			wait = 20
			step += 1
		17:
			_capture("17_touch_portrait_prompt")
			quit()
			return true
	return false
