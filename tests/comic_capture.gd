extends SceneTree
## Comic intro QA: xvfb-run -a godot --path . -s res://tests/comic_capture.gd
## Captures the title (Story button), each panel slam and completed panel, the page turn, the mission splash,
## the hand-off into the match, and a 4:3 replay that is skipped back to the title.
const OUT := "/tmp/hallhero_captures"
var main: Node
var intro: ComicIntro
var frame := 0
var step := 0
var wait := 0
var panel := 0
var failures: Array[String] = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://story.cfg"))
	var packed := load("res://scenes/main.tscn") as PackedScene
	main = packed.instantiate()
	root.add_child(main)
	current_scene = main


func _capture(name_text: String) -> void:
	var image := root.get_viewport().get_texture().get_image()
	image.save_png("%s/%s.png" % [OUT, name_text])
	print("captured ", name_text)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error("FAIL: " + message)


func _process(_delta: float) -> bool:
	frame += 1
	if wait > 0:
		wait -= 1
		return false
	match step:
		0:
			if frame > 40:
				intro = main.intro
				_check(not main.intro_seen(), "intro should be unseen on first run")
				_capture("comic_00_title")
				main._begin_from_title()
				_check(main.state == &"intro", "Play should open the intro on first run")
				wait = 14
				step = 1
		1:
			_capture("comic_01_slam")
			wait = 170
			step = 2
		2:
			_capture("comic_02_panel1")
			panel = 0
			step = 3
		3:
			# Complete the current panel, capture, then open the next one.
			if not intro.is_panel_complete():
				intro.advance()
			wait = 30
			step = 4
		4:
			_capture("comic_%02d_done_p%d" % [3 + panel * 2, panel + 1])
			if panel >= intro.total_panels() - 1:
				step = 7
				return false
			intro.advance()
			panel += 1
			if panel == 3:
				wait = 10
				step = 5
			else:
				wait = 40
				step = 6
		5:
			_capture("comic_turn")
			wait = 45
			step = 6
		6:
			_capture("comic_%02d_slam_p%d" % [2 + panel * 2, panel + 1])
			step = 3
		7:
			_check(intro.beats_shown == 17, "expected 17 beats, got %d" % intro.beats_shown)
			_check(intro.page_index == 1, "should end on page 2")
			intro.advance()
			wait = 40
			step = 8
		8:
			_check(main.state == &"match", "finishing the intro should start the match (state=%s)" % main.state)
			_check(main.intro_seen(), "intro should be marked seen")
			_check(not intro.visible, "intro should be hidden in the match")
			_capture("comic_20_match")
			main._show_title()
			DisplayServer.window_set_size(Vector2i(1024, 768))
			wait = 20
			step = 9
		9:
			main._play_intro(true)
			wait = 200
			step = 10
		10:
			_capture("comic_21_tablet_replay")
			intro.skip()
			wait = 40
			step = 11
		11:
			_check(main.state == &"title", "skipping a replay should return to the title (state=%s)" % main.state)
			_capture("comic_22_back_to_title")
			if failures.is_empty():
				print("COMIC CAPTURE PASS")
			else:
				print("COMIC CAPTURE FAIL: ", failures)
			quit(0 if failures.is_empty() else 1)
			return true
	return false
