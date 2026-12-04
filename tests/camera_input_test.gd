extends SceneTree
## Run only in a disposable project whose custom user directory contains "Tests".
## RTS_UI_CAPTURE_DIR and RTS_CAMERA_REPORT optionally save acceptance evidence.

const STEP := 0.1
var main: Node
var field: Battlefield
var failures: Array[String] = []
var observations: Array[Dictionary] = []
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, label: String) -> void:
	checks += 1
	if value:
		print("PASS: " + label)
	else:
		failures.append(label)
		push_error("FAIL: " + label)

func _key(logical: Key, physical: Key, pressed: bool, modifier: Key = KEY_NONE) -> void:
	var event := InputEventKey.new()
	event.device = InputEvent.DEVICE_ID_KEYBOARD
	event.keycode = logical
	event.physical_keycode = physical
	event.pressed = pressed
	event.ctrl_pressed = modifier == KEY_CTRL
	event.meta_pressed = modifier == KEY_META
	if logical >= KEY_A and logical <= KEY_Z:
		event.unicode = int(logical) + 32
	Input.parse_input_event(event)

func _mouse(point: Vector2) -> void:
	if DisplayServer.get_name() != "headless":
		root.warp_mouse(point)
	var event := InputEventMouseMotion.new()
	event.device = InputEvent.DEVICE_ID_MOUSE
	event.position = point
	event.global_position = point
	Input.parse_input_event(event)

func _move(label: String, keys: Array, expected: Vector2, modifier: Key = KEY_NONE) -> void:
	field.focus_on(Vector2(24, 26), true)
	var before := field.camera.position
	var distance := Battlefield.PAN_SPEED * STEP / field.camera.zoom.x
	if modifier != KEY_NONE:
		_key(modifier, modifier, true, modifier)
	for spec: Array in keys:
		_key(spec[0], spec[1], true, modifier)
	await process_frame
	field._update_camera(STEP)
	var delta := field.camera.position - before
	_check(delta.is_equal_approx(expected * distance), label)
	observations.append({"label": label, "delta": [delta.x, delta.y], "expected": [expected.x * distance, expected.y * distance]})
	for spec: Array in keys:
		_key(spec[0], spec[1], false, modifier)
	if modifier != KEY_NONE:
		_key(modifier, modifier, false)
	if field.edge_pan_enabled:
		_mouse(root.get_visible_rect().size * 0.5)
	await process_frame
	var released := field.camera.position
	field._update_camera(STEP)
	_check(field.camera.position.is_equal_approx(released), label + ": release stops pan")

func _power_cooldowns() -> Array:
	var values := []
	for unit: Dictionary in main.sim.heroes():
		values.append(unit["power_cooldown"])
	return values

func _capture(label: String) -> void:
	var directory := OS.get_environment("RTS_UI_CAPTURE_DIR")
	if directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(directory)
	field._process(0.0)
	field.camera.force_update_scroll()
	main.hud.refresh()
	await process_frame
	await process_frame
	RenderingServer.force_draw(false)
	_check(root.get_texture().get_image().save_png(directory.path_join(label + ".png")) == OK, "capture " + label)

func _run() -> void:
	if not ProjectSettings.get_setting("application/config/use_custom_user_dir", false) or not "Tests" in str(ProjectSettings.get_setting("application/config/custom_user_dir_name", "")):
		push_error("Use an isolated custom Tests user directory")
		quit(2)
		return
	AudioServer.set_bus_mute(0, true)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	main.tweak_service.persistence_enabled = false
	main.start_match()
	main.set_process(false)
	field = main.battlefield
	field.set_process(false)
	field.edge_pan_enabled = false
	await process_frame
	for spec: Array in [[KEY_W, Vector2.UP], [KEY_A, Vector2.LEFT], [KEY_S, Vector2.DOWN], [KEY_D, Vector2.RIGHT]]:
		await _move("WASD " + OS.get_keycode_string(spec[0]), [[spec[0], spec[0]]], spec[1])
	for spec: Array in [[KEY_UP, Vector2.UP], [KEY_LEFT, Vector2.LEFT], [KEY_DOWN, Vector2.DOWN], [KEY_RIGHT, Vector2.RIGHT]]:
		await _move("arrow " + OS.get_keycode_string(spec[0]), [[spec[0], spec[0]]], spec[1])
	await _move("diagonal speed stays normalized", [[KEY_W, KEY_W], [KEY_D, KEY_D]], Vector2(1, -1).normalized())
	await _move("opposite keys cancel", [[KEY_A, KEY_A], [KEY_D, KEY_D]], Vector2.ZERO)
	await _move("logical W at physical Z pans up", [[KEY_W, KEY_Z]], Vector2.UP)
	await _move("logical A at physical Q pans left", [[KEY_A, KEY_Q]], Vector2.LEFT)
	await _move("logical S at physical O pans down", [[KEY_S, KEY_O]], Vector2.DOWN)
	await _move("logical D at physical H pans right", [[KEY_D, KEY_H]], Vector2.RIGHT)
	field.select_all_heroes()
	for unit: Dictionary in main.sim.heroes():
		unit["power_cooldown"] = 0.0
	var cooldowns := _power_cooldowns()
	await _move("logical Q at physical A does not pan", [[KEY_Q, KEY_A]], Vector2.ZERO)
	_check(_power_cooldowns() != cooldowns, "AZERTY logical Q still uses powers")
	field.attack_move_armed = false
	await _move("logical E at physical D does not pan", [[KEY_E, KEY_D]], Vector2.ZERO)
	_check(field.attack_move_armed, "Dvorak logical E still arms attack")
	field.attack_move_armed = false
	var muted: bool = main.tweak_service.requested_value(&"audio.master.muted")
	await _move("logical M at physical S does not pan", [[KEY_M, KEY_S]], Vector2.ZERO)
	_check(main.tweak_service.requested_value(&"audio.master.muted") != muted, "logical M still toggles mute")
	main.tweak_service.set_requested(&"audio.master.muted", muted)
	main.sim.rally_cooldown = 0.0
	main.sim.reputation = maxf(main.sim.reputation, float(RtsSimulation.RALLY_COST))
	var reputation: float = main.sim.reputation
	await _move("logical R at physical S does not pan", [[KEY_R, KEY_S]], Vector2.ZERO)
	_check(main.sim.rally_timer > 0.0 and is_equal_approx(main.sim.reputation, reputation - float(RtsSimulation.RALLY_COST)), "Colemak logical R still triggers Pep Rally")
	await _move("Ctrl blocks WASD pan", [[KEY_W, KEY_W]], Vector2.ZERO, KEY_CTRL)
	await _move("Meta blocks WASD pan", [[KEY_W, KEY_W]], Vector2.ZERO, KEY_META)
	var line := LineEdit.new()
	line.size = Vector2(200, 40)
	main._ui.add_child(line)
	line.grab_focus()
	await process_frame
	_check(field._text_input_focused(), "text field owns focus")
	await _move("text entry blocks WASD pan", [[KEY_W, KEY_W]], Vector2.ZERO)
	line.release_focus()
	line.queue_free()
	main._set_paused(true)
	await _move("pause blocks WASD pan", [[KEY_D, KEY_D]], Vector2.ZERO)
	main._set_paused(false)
	await _move("Resume restores WASD pan", [[KEY_D, KEY_D]], Vector2.RIGHT)
	if DisplayServer.get_name() != "headless":
		_check(DisplayServer.window_is_focused(), "native window focused for edge-pan regression")
		field.edge_pan_enabled = true
		var viewport_size := root.get_visible_rect().size
		_mouse(Vector2(viewport_size.x * 0.5, viewport_size.y - 1))
		await process_frame
		await _move("W wins over opposing bottom edge", [[KEY_W, KEY_W]], Vector2.UP)
		_mouse(Vector2(1, viewport_size.y * 0.5))
		await process_frame
		await _move("D wins over opposing left edge", [[KEY_D, KEY_D]], Vector2.RIGHT)
		_mouse(Vector2(1, viewport_size.y * 0.5))
		await process_frame
		await _move("edge pan still works without keyboard direction", [], Vector2.LEFT)
		field.edge_pan_enabled = false
	else:
		print("SKIP: edge-pan regression requires a focused native window")
	field.select_all_heroes()
	field.attack_move_armed = false
	_key(KEY_E, KEY_E, true)
	await process_frame
	_key(KEY_E, KEY_E, false)
	_check(field.attack_move_armed, "non-camera E still arms attack")
	field.attack_move_armed = false
	_key(KEY_M, KEY_M, true)
	await process_frame
	_key(KEY_M, KEY_M, false)
	_check(main.tweak_service.requested_value(&"audio.master.muted") != muted, "non-camera M still toggles mute")
	main.tweak_service.set_requested(&"audio.master.muted", muted)
	field.focus_on(Vector2(24, 26), true)
	await _capture("camera-before")
	_key(KEY_D, KEY_D, true)
	await process_frame
	field._update_camera(0.4)
	_key(KEY_D, KEY_D, false)
	await process_frame
	await _capture("camera-after-D")
	var report := OS.get_environment("RTS_CAMERA_REPORT")
	if not report.is_empty():
		var file := FileAccess.open(report, FileAccess.WRITE)
		file.store_string(JSON.stringify({"checks": checks, "failures": failures, "observations": observations}, "  "))
		file.close()
	print("CAMERA_INPUT_TEST: %d checks, %d failures" % [checks, failures.size()])
	main.queue_free()
	await create_timer(0.2).timeout
	quit(0 if failures.is_empty() else 1)
