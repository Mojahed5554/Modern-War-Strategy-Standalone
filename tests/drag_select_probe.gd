extends SceneTree
## Reproduces a left-drag box selection with injected mouse events and captures the drawn rectangle.

const OUT := "/tmp/hallhero_captures"
var main: Node
var frame := 0
var step := 0
var wait := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main


func _mouse_button(pos: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = pos
	event.global_position = pos
	if pressed:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(event)


func _mouse_motion(pos: Vector2, relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pos
	event.global_position = pos
	event.relative = relative
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(event)


func _process(_delta: float) -> bool:
	frame += 1
	if wait > 0:
		wait -= 1
		return false
	match step:
		0:
			if frame == 40:
				print("play_rect=", main._play_button.get_global_rect())
				var c: Vector2 = main._play_button.get_global_rect().get_center()
				_mouse_motion(c, Vector2.ZERO)
				_mouse_button(c, true)
				_mouse_button(c, false)
			if frame > 60:
				print("state_after_click=", main.state)
				if main.state != &"match":
					main.start_match()
				main.battlefield.edge_pan_enabled = false
				wait = 30
				step += 1
		1:
			print("camera_before=", main.battlefield.camera.position)
			for hero: Dictionary in main.sim.heroes():
				print("hero_screen=", main.battlefield.world_to_screen(hero["pos"]))
			_mouse_button(Vector2(380, 250), true)
			wait = 2
			step += 1
		2:
			_mouse_motion(Vector2(600, 360), Vector2(140, 80))
			wait = 2
			step += 1
		3:
			_mouse_motion(Vector2(900, 470), Vector2(300, 110))
			wait = 4
			step += 1
		4:
			var bf: Battlefield = main.battlefield
			print("drag_start=", bf._drag_start, " drag_current=", bf._drag_current, " dragging=", bf._dragging)
			print("canvas xform=", bf.get_global_transform_with_canvas(), " viewport=", root.get_viewport().get_visible_rect().size)
			root.get_viewport().get_texture().get_image().save_png(OUT + "/drag_test.png")
			_mouse_button(Vector2(900, 470), false)
			wait = 4
			step += 1
		5:
			print("selected=", main.battlefield.selected.size(), " camera_after=", main.battlefield.camera.position, " touch_mode=", main.touch_mode)
			var key := InputEventKey.new()
			key.keycode = KEY_D
			key.physical_keycode = KEY_D
			key.pressed = true
			Input.parse_input_event(key)
			wait = 20
			step += 1
		6:
			print("camera_after_D=", main.battlefield.camera.position)
			quit()
			return true
	return false
