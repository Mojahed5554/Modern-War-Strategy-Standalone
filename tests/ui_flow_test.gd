extends SceneTree
## Run in a disposable project with a custom user directory containing "Tests".
## RTS_UI_CAPTURE_DIR optionally saves native screenshots of the verified overlays.

class VoiceProbe extends AudioDirector:
	var starts := 0
	func play_story_voice(_key: StringName) -> bool:
		starts += 1
		return true
	func play_cue(_cue: StringName, _event: Dictionary = {}, _pitch: float = 0.0) -> bool:
		return true
	func play_ui(_cue: StringName) -> bool:
		return true
	func stop_voice() -> void:
		pass
	func is_voice_playing() -> bool:
		return false

var main: Node
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error("FAIL: " + label)
	else:
		print("PASS: " + label)

func _button(node: Node, text: String) -> Button:
	if node is Button and node.text == text:
		return node
	for child in node.get_children():
		var found := _button(child, text)
		if found != null:
			return found
	return null

func _click_at(point: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	Input.parse_input_event(motion)
	await process_frame
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await process_frame

func _click(button: Button) -> void:
	_check(button != null and button.is_visible_in_tree(), "visible button for native click")
	if button != null:
		await _click_at(button.get_global_rect().get_center())
	await create_timer(0.1).timeout

func _capture(label: String) -> void:
	var directory := OS.get_environment("RTS_UI_CAPTURE_DIR")
	if directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(directory)
	RenderingServer.force_draw(false)
	_check(root.get_texture().get_image().save_png(directory.path_join(label + ".png")) == OK, "capture " + label)

func _run() -> void:
	if not ProjectSettings.get_setting("application/config/use_custom_user_dir", false) or not "Tests" in str(ProjectSettings.get_setting("application/config/custom_user_dir_name", "")):
		push_error("Use an isolated custom Tests user directory")
		quit(2)
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://story.cfg"))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	await create_timer(0.3).timeout
	main.set_process(false)
	main.battlefield.set_process(false)
	await _click(main.find_child("HallOfFameButton", true, false))
	await _click(main.results._again_button)
	_check(main.state == &"intro", "Hall of Fame first Play opens unseen story")
	main.intro.skip()
	await create_timer(0.4).timeout
	main.battlefield.set_process(false)
	_check(main.state == &"match" and main.intro_seen(), "first story skip begins match and persists seen flag")
	await _click(main.hud.command_button(&"pause"))
	await _click(_button(main._pause, I18n.t(&"title.how")))
	_check(main.paused and main._help.visible and not main._pause.visible, "pause Help replaces pause overlay")
	var elapsed: float = main.sim.elapsed
	main._process(1.0)
	_check(main.sim.elapsed == elapsed, "Help pauses simulation")
	_capture("pause-help")
	await _click(_button(main._help, I18n.t(&"help.close")))
	_check(not main._help.visible and main._pause.visible and main.paused, "Close restores paused menu")
	await _click(_button(main._pause, I18n.t(&"pause.resume")))
	_check(not main.paused and main.battlefield.input_enabled, "Resume re-enables match")
	await _click(_button(main.hud, "?"))
	_check(main.paused and main._help.visible and not main._pause.visible, "HUD Help also pauses match")
	main._close_help()
	main._set_paused(false)
	var bf: Battlefield = main.battlefield
	bf.set_process(false)
	bf.select_all_heroes()
	var selection := bf.selected.duplicate()
	for panel in [main.hud._spirit_panel, main.hud._hype_row, main.hud.blockers()[0]]:
		await _click_at(panel.get_global_rect().get_center())
		_check(bf.selected == selection, "HUD panel left click preserves selection")
		bf.attack_move_armed = true
		await _click_at(panel.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
		_check(bf.attack_move_armed, "HUD panel right click does not issue or cancel command")
		await _click_at(panel.get_global_rect().get_center())
		_check(bf.attack_move_armed, "HUD panel left click does not issue armed attack")
	bf.attack_move_armed = false
	bf._touch_points[0] = Vector2(400, 400)
	bf._left_down = true
	main.sim.result = &"defeat"
	main._on_match_ended(&"defeat")
	var music: StringName = main.audio.music_state
	main._on_hud_command(&"pause")
	main._set_paused(false)
	main._on_hud_command(&"help")
	_check(not bf.input_enabled and not main._pause.visible and not main._help.visible and main.audio.music_state == music, "outcome rejects pause/help/resume without changing music")
	_check(bf._touch_points.is_empty() and not bf._left_down, "outcome clears pending pointer and touch input")
	main._process(2.1)
	_check(main.state == &"result" and not main.paused and not main._pause.visible and not main._help.visible, "result clears pause and Help overlays")
	await create_timer(0.3).timeout
	_capture("result")
	for index in 4:
		bf._touch_points[index] = Vector2(100, 100)
		bf._touch_pinch_distance = 20
		bf._pan_dragging = true
		bf.bind(main.sim)
	_check(bf._touch_points.is_empty() and bf._touch_pinch_distance == 0 and not bf._pan_dragging, "rebind clears gesture state")
	var decals := 0
	for child in bf.get_children():
		if child is Sprite2D and child.texture == Battlefield.FIELD_TEXTURE:
			decals += 1
	_check(decals == 1, "repeated same-frame bind retains exactly one field decal")
	bf.input_enabled = true
	var edge := InputEventMouseMotion.new()
	edge.position = Vector2(1, 350)
	Input.parse_input_event(edge)
	await process_frame
	bf.notification(Node.NOTIFICATION_WM_MOUSE_EXIT)
	var camera_position := bf.camera.position
	bf._update_camera(1.0)
	_check(not bf._pointer_inside and bf.camera.position == camera_position, "pointer exit prevents stale edge pan")
	bf.notification(Node.NOTIFICATION_WM_MOUSE_ENTER)
	_check(bf._pointer_inside, "pointer entry restores edge-pan eligibility")
	bf._touch_points[7] = Vector2.ONE
	bf.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(not bf._pointer_inside and bf._touch_points.is_empty(), "focus loss clears gestures and edge-pan eligibility")
	main._show_title()
	main._play_intro(true)
	while main.intro.is_playing():
		main.intro.advance()
		await create_timer(0.04 if not main.intro._turning else 0.8).timeout
	await create_timer(0.4).timeout
	_check(main.state == &"title", "completed Story replay returns to title")
	var probe := VoiceProbe.new()
	main.add_child(probe)
	main.intro.audio = probe
	for turn_delay in [0.05, 0.48]:
		main._play_intro(true)
		while not main.intro._turning:
			main.intro.advance()
			await process_frame
		await create_timer(turn_delay).timeout
		main.intro.skip()
		var starts := probe.starts
		await create_timer(1.0).timeout
		_check(main.state == &"title" and probe.starts == starts, "Skip during page turn cancels later narration: %s" % turn_delay)
	main.intro.audio = main.audio
	_capture("story-replay-title")
	print("UI_FLOW_TEST: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
