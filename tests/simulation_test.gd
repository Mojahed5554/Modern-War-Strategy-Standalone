extends SceneTree
## Headless rules and balance checks for the campus-invasion simulation.
## Run: godot --headless --path . -s res://tests/simulation_test.gd

const Catalog := preload("res://scripts/data/hero_catalog.gd")
const Map := preload("res://scripts/data/campus_map.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	if OS.get_environment("AI_PROBE") == "1":
		_test_autopilot_victory(failures)
		for failure in failures:
			print("FAIL: ", failure)
		quit(0 if failures.is_empty() else 1)
		return
	_test_setup(failures)
	_test_rescue(failures)
	_test_capture_and_train(failures)
	_test_powers(failures)
	_test_levels(failures)
	_test_hype_and_surge(failures)
	_test_telegraphs(failures)
	_test_death_is_final(failures)
	_test_dead_units_do_not_act(failures)
	_test_seeded_rockets(failures)
	_test_tweak_boundaries(failures)
	_test_tweak_run_reset(failures)
	_test_stars(failures)
	_test_high_scores(failures)
	_test_idle_defeat(failures)
	_test_invader_ai(failures)
	_test_autopilot_victory(failures)
	if failures.is_empty():
		print("simulation_test: PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
			print("FAIL: ", failure)
		quit(1)


func _advance(simulation: RtsSimulation, seconds: float) -> void:
	for _index in range(int(seconds / RtsSimulation.TICK_SECONDS)):
		simulation.step(RtsSimulation.TICK_SECONDS)
		if simulation.result != &"":
			return


func _test_setup(failures: Array[String]) -> void:
	var simulation := RtsSimulation.new()
	simulation.setup()
	if simulation.heroes().size() != 4:
		failures.append("expected 4 starting heroes, got %d" % simulation.heroes().size())
	if simulation.civilians().size() != 5:
		failures.append("expected 5 trapped civilians")
	if simulation.secured_rooms() != 0:
		failures.append("no classroom should start secured")
	if simulation.population_cap() != Catalog.BASE_POP_CAP:
		failures.append("unexpected starting pop cap")
	for value: Dictionary in simulation.units.values():
		if not simulation.is_walkable(Vector2i((value["pos"] as Vector2).floor())):
			failures.append("unit %s spawned inside a blocked cell" % value["kind"])


func _test_rescue(failures: Array[String]) -> void:
	var simulation := RtsSimulation.new()
	simulation.setup()
	var civilian: Dictionary = simulation.civilians()[0]
	var hero: Dictionary = simulation.heroes()[0]
	var hero_id := int(hero["id"])
	simulation.command_move([hero_id], civilian["pos"], false)
	_advance(simulation, 8.0)
	if civilian["order"] != &"follow":
		failures.append("civilian did not start following the hero after contact")
	var rep_before := simulation.reputation
	simulation.command_move([hero_id], Vector2(26.0, 25.8), false)
	_advance(simulation, 12.0)
	if int(simulation.stats["rescued"]) < 1:
		failures.append("escorted civilian was not rescued at the Main Hall")
	if simulation.reputation < rep_before + Catalog.RESCUE_REWARD:
		failures.append("rescue did not award reputation")


func _test_capture_and_train(failures: Array[String]) -> void:
	var simulation := RtsSimulation.new()
	simulation.setup()
	var ids: Array = []
	for hero: Dictionary in simulation.heroes():
		ids.append(hero["id"])
	var gym_center := simulation.building_center(&"gym")
	simulation.command_move(ids, gym_center + Vector2(0.0, 2.2), true)
	_advance(simulation, 30.0)
	if int(simulation.buildings[&"gym"]["owner"]) != RtsSimulation.TEAM_PLAYER:
		failures.append("four heroes failed to clear and secure the gym within 30s (control %.2f, heroes %d)" % [
			simulation.buildings[&"gym"]["control"], simulation.heroes().size()])
		return
	if simulation.population_cap() != Catalog.BASE_POP_CAP + Catalog.POP_PER_ROOM:
		failures.append("securing the gym did not raise the squad cap")
	simulation.reputation = 500.0
	if not simulation.queue_training(&"gym"):
		failures.append("could not queue Stretch training in the secured gym")
	_advance(simulation, 8.0)
	var stretch_count := 0
	for hero: Dictionary in simulation.heroes():
		if hero["kind"] == &"stretch":
			stretch_count += 1
	if stretch_count < 2:
		failures.append("gym training did not produce a new Stretch")


func _test_powers(failures: Array[String]) -> void:
	var simulation := RtsSimulation.new()
	simulation.setup()
	for kind: StringName in Catalog.HERO_ORDER:
		var hero := simulation.spawn_unit(kind, Vector2(20.5, 30.5))
		hero["power_cooldown"] = 0.0
		var foe := simulation.spawn_unit(&"goon", Vector2(22.0, 30.5))
		foe["guard_room"] = &""
		var used := simulation.command_power([hero["id"]])
		if used != 1:
			failures.append("%s power could not be used with an enemy nearby" % kind)
		if float(hero["power_cooldown"]) <= 0.0:
			failures.append("%s power did not start its cooldown" % kind)
		simulation.units.erase(int(foe["id"]))


func _test_levels(failures: Array[String]) -> void:
	var simulation := RtsSimulation.new()
	simulation.setup()
	var hero := simulation.spawn_unit(&"blaze", Vector2(20.5, 30.5))
	var base_hp := float(hero["max_hp"])
	for index in 4:
		var foe := simulation.spawn_unit(&"goon", Vector2(21.5, 30.5))
		foe["hp"] = 1.0
		simulation._apply_hit(hero, foe, 5.0, &"fire")
	if int(hero["level"]) != 2:
		failures.append("four goon knockouts (%.0f XP) should reach level 2, got %d" % [hero["xp"], hero["level"]])
	if absf(float(hero["max_hp"]) - base_hp * 1.2) > 0.1 or float(hero["hp"]) < float(hero["max_hp"]):
		failures.append("level-up did not raise max HP by 20% and fully heal")
	if simulation.hero_damage_multiplier(hero) < 1.14:
		failures.append("level 2 did not raise damage")
	var saw_event := false
	for event: Dictionary in simulation.drain_events():
		if event["type"] == &"level_up":
			saw_event = true
	if not saw_event:
		failures.append("level-up event was not emitted")


func _test_hype_and_surge(failures: Array[String]) -> void:
	var simulation := RtsSimulation.new()
	simulation.setup()
	if simulation.spirit_surge():
		failures.append("Spirit Surge should require a full Hype meter")
	var hero := simulation.spawn_unit(&"monitor", Vector2(20.5, 30.5))
	for index in 3:
		var foe := simulation.spawn_unit(&"goon", Vector2(21.5, 30.5))
		foe["hp"] = 1.0
		simulation._apply_hit(hero, foe, 5.0, &"melee")
	if simulation.combo != 3 or int(simulation.stats["best_combo"]) != 3:
		failures.append("three quick knockouts should chain a x3 combo (got %d)" % simulation.combo)
	if simulation.hype < 3.0 * RtsSimulation.HYPE_KO:
		failures.append("knockouts did not add hype")
	simulation.add_hype(200.0)
	var before := simulation.hero_damage_multiplier(hero)
	if not simulation.spirit_surge():
		failures.append("Spirit Surge failed with a full meter")
	if simulation.hype != 0.0 or simulation.surge_timer <= 0.0:
		failures.append("Spirit Surge did not consume hype and start its timer")
	if simulation.hero_damage_multiplier(hero) < before * 1.49:
		failures.append("Spirit Surge did not boost hero damage")
	_advance(simulation, RtsSimulation.SURGE_DURATION + 0.5)
	if simulation.surge_timer > 0.0:
		failures.append("Spirit Surge did not expire")
	_advance(simulation, RtsSimulation.COMBO_WINDOW + 0.2)
	if simulation.combo != 0:
		failures.append("combo did not reset after the window")


func _test_telegraphs(failures: Array[String]) -> void:
	var simulation := RtsSimulation.new()
	simulation.setup()
	for id: int in simulation.units.keys():
		simulation.units.erase(id)
	var brute := simulation.spawn_unit(&"brute", Vector2(20.5, 31.5))
	brute["special_cooldown"] = 0.0
	var tank := simulation.spawn_unit(&"frost", Vector2(21.6, 31.5))
	var dodger := simulation.spawn_unit(&"monitor", Vector2(21.7, 31.2))
	simulation.step(RtsSimulation.TICK_SECONDS)
	if simulation.telegraphs.size() != 1:
		failures.append("brute did not telegraph a ground slam (telegraphs %d)" % simulation.telegraphs.size())
		return
	var marker: Dictionary = simulation.telegraphs[0]
	dodger["pos"] = (marker["pos"] as Vector2) + Vector2(4.0, 0.0)
	dodger["order"] = &"hold"
	var tank_hp := float(tank["hp"])
	var dodger_hp := float(dodger["hp"])
	for index in int(0.8 / RtsSimulation.TICK_SECONDS):
		dodger["pos"] = (marker["pos"] as Vector2) + Vector2(4.0, 0.0)
		dodger["cooldown"] = 99.0
		simulation.step(RtsSimulation.TICK_SECONDS)
	if float(tank["hp"]) > tank_hp - RtsSimulation.BRUTE_SLAM["damage"] * 0.3:
		failures.append("hero standing in the slam marker was not hit")
	if float(dodger["hp"]) < dodger_hp:
		failures.append("hero that left the marker still took slam damage")
	var mech := simulation.spawn_unit(&"mech", Vector2(14.5, 31.5))
	mech["special_cooldown"] = 0.0
	var close := simulation.spawn_unit(&"stretch", Vector2(15.8, 31.5))
	var _unused := close
	simulation.step(RtsSimulation.TICK_SECONDS)
	var kinds: Array = []
	for telegraph: Dictionary in simulation.telegraphs:
		kinds.append(telegraph["kind"])
	if not kinds.has(&"stomp"):
		failures.append("Mecha-Mascot did not open with a Talon Stomp (got %s)" % [kinds])
	mech["special_cooldown"] = 0.0
	mech["winding"] = 0.0
	simulation.step(RtsSimulation.TICK_SECONDS)
	var rockets := 0
	for telegraph: Dictionary in simulation.telegraphs:
		if telegraph["kind"] == &"rocket":
			rockets += 1
	if rockets < 1:
		failures.append("Mecha-Mascot did not follow with a Rocket Barrage")


func _test_death_is_final(failures: Array[String]) -> void:
	var simulation := RtsSimulation.new()
	simulation.setup()
	_clear_units(simulation)
	var center := simulation.building_center(&"gym")
	var foe := simulation.spawn_unit(&"goon", center + Vector2(0.0, 2.0))
	var survivor := simulation.spawn_unit(&"goon", center + Vector2(0.0, 2.5))
	survivor["hp"] = 50.0
	foe["hp"] = 0.1
	foe["wave"] = 0
	simulation.wave_enemies_alive = 2
	var source := {"id": 0, "team": RtsSimulation.TEAM_PLAYER, "kind": &"monitor", "pos": Vector2.ZERO}
	simulation._apply_hit(source, foe, 0.2, &"melee")
	var score_after := simulation.score
	var reputation_after := simulation.reputation
	var hype_after := simulation.hype
	simulation._update_rooms(RtsSimulation.TICK_SECONDS)
	if float(foe["hp"]) > 0.0 or float(survivor["hp"]) <= 50.0:
		failures.append("hostile room healing must help living invaders without reviving a knockout")
	simulation._apply_hit(source, foe, 1.0, &"melee")
	if int(simulation.stats["defeated"]) != 1 or simulation.wave_enemies_alive != 1 or simulation.combo != 1:
		failures.append("one knockout must settle defeat, wave and combo counts exactly once")
	if simulation.score != score_after or simulation.reputation != reputation_after or simulation.hype != hype_after:
		failures.append("a corpse must not award score, reputation or Hype again")
	var death_events := 0
	for event: Dictionary in simulation.drain_events():
		if event["type"] == &"death": death_events += 1
		if event["type"] == &"wave_cleared": failures.append("a corpse cleared a wave with a living enemy remaining")
	if death_events != 1: failures.append("one knockout must emit exactly one death event")

	# A dead guard cannot contest capture; a dead hero cannot recapture or heal.
	simulation.units.erase(int(survivor["id"]))
	var hero := simulation.spawn_unit(&"monitor", center + Vector2(0.0, 2.5))
	var room: Dictionary = simulation.buildings[&"gym"]
	room["control"] = 0.0
	simulation._update_rooms(RtsSimulation.TICK_SECONDS)
	if bool(room["contested"]) or float(room["control"]) <= 0.0:
		failures.append("a dead guard must not contest a living hero's room capture")
	hero["hp"] = 0.1
	simulation._apply_hit({"kind": &"goon", "pos": center}, hero, 0.2, &"melee")
	room["owner"] = RtsSimulation.TEAM_PLAYER
	room["control"] = 0.0
	simulation._update_rooms(RtsSimulation.TICK_SECONDS)
	if float(room["control"]) != 0.0 or float(hero["hp"]) > 0.0:
		failures.append("dead occupants must neither change room control nor receive friendly room healing")
	hero["pos"] = simulation.building_center(&"main_hall") + Vector2(0.0, 3.0)
	simulation._update_rooms(RtsSimulation.TICK_SECONDS)
	simulation.reputation = 500.0
	simulation.rally_cooldown = 0.0
	simulation.pep_rally()
	if float(hero["hp"]) > 0.0 or not simulation.heroes().is_empty() or not simulation.enemies().is_empty():
		failures.append("Main Hall healing, Pep Rally and team queries must exclude dead units")

	# A projectile fired before its hero died may land, but cannot resurrect its owner through XP.
	hero["xp"] = 50.0
	var target := simulation.spawn_unit(&"goon", Vector2(20.5, 30.5))
	target["hp"] = 1.0
	simulation._fire_projectile(hero, int(target["id"]), target["pos"], 5.0, 0.0, &"fire")
	simulation._projectile_arrive(simulation.projectiles.back(), target)
	if float(target["hp"]) > 0.0 or float(hero["hp"]) > 0.0 or int(hero["level"]) != 1:
		failures.append("a posthumous projectile may hit but must not level up or revive its dead hero")
	simulation._remove_dead()
	if not simulation.units.is_empty(): failures.append("all dead units should be removed at tick end")


func _test_dead_units_do_not_act(failures: Array[String]) -> void:
	# The first actor kills the second before the second gets its turn in this same tick.
	for killer_is_hero in [true, false]:
		var simulation := RtsSimulation.new()
		simulation.set_tweak_values({&"enemies.ai.level": 0})
		simulation.setup()
		_clear_units(simulation)
		var killer := simulation.spawn_unit(&"monitor" if killer_is_hero else &"goon", Vector2(20.5, 31.5))
		var victim := simulation.spawn_unit(&"goon" if killer_is_hero else &"monitor", Vector2(21.0, 31.5))
		killer["cooldown"] = 0.0
		victim["cooldown"] = 0.0
		victim["hp"] = 0.1
		var killer_hp := float(killer["hp"])
		simulation.step(RtsSimulation.TICK_SECONDS)
		if simulation.units.has(int(victim["id"])) or float(killer["hp"]) != killer_hp:
			failures.append("a unit killed earlier in the tick must not take its attack turn (hero killer: %s)" % killer_is_hero)


func _test_seeded_rockets(failures: Array[String]) -> void:
	var reference: Array[Dictionary] = []
	for run in 4:
		var simulation := RtsSimulation.new(428)
		simulation.setup()
		_clear_units(simulation)
		var mech := simulation.spawn_unit(&"mech", Vector2(20.5, 31.5))
		mech["special_cooldown"] = 0.0
		mech["special_toggle"] = 1
		for index in 5:
			simulation.spawn_unit(&"monitor", Vector2(24.0 + index * 0.6, 30.0 + index * 0.5))
		seed(900 + run)
		var expected_global_next := randi()
		seed(900 + run)
		if not simulation._try_heavy_attack(mech) or simulation.telegraphs.size() != 3:
			failures.append("rocket determinism fixture must launch a three-rocket barrage")
		if randi() != expected_global_next:
			failures.append("rocket targeting must not consume the global RNG")
		if run == 0:
			reference = simulation.telegraphs.duplicate(true)
		elif simulation.telegraphs != reference:
			failures.append("same simulation seed must produce identical rocket targets despite global RNG changes")


func _test_tweak_boundaries(failures: Array[String]) -> void:
	var service := TweakService.new()
	service.persistence_enabled = false
	service.setup()
	service.begin_run()
	var simulation := RtsSimulation.new()
	simulation.set_tweak_values(service.active_values())
	simulation.setup()
	_clear_units(simulation)
	var apply_tweaks := func(mode: StringName) -> void:
		service.apply_boundary(mode)
		simulation.set_tweak_values(service.active_values())
	simulation.tweak_boundary_reached.connect(apply_tweaks)
	service.set_requested(&"player.health.multiplier", 2.0)
	service.set_requested(&"player.move.speed_multiplier", 1.5)
	if not service.run_is_rank_eligible(): failures.append("pending spawn tweaks must not taint a run before application")
	var hero := simulation.spawn_unit(&"monitor", Vector2(20.5, 30.5))
	if float(hero["max_hp"]) != float(Catalog.stats(&"monitor")["hp"]) * 2.0 or not is_equal_approx(float(hero["speed"]), 2.8 * 1.5):
		failures.append("the first spawned hero must consume pending health and speed tweaks")
	if service.run_is_rank_eligible(): failures.append("the spawn that uses a gameplay tweak must taint the run")
	service.set_requested(&"enemies.health.multiplier", 1.5)
	service.set_requested(&"enemies.speed.multiplier", 0.75)
	var foe := simulation.spawn_unit(&"goon", Vector2(22.5, 30.5))
	if float(foe["max_hp"]) != 70.0 * 1.5 or not is_equal_approx(float(foe["speed"]), 2.1 * 0.75):
		failures.append("the first spawned invader must consume pending health and speed tweaks")
	service.set_requested(&"gameplay.build.duration_multiplier", 1.5)
	simulation.reputation = 500.0
	var hall: Dictionary = simulation.buildings[&"main_hall"]
	if not simulation.queue_training(&"main_hall") or not is_equal_approx(float(hall["train_timer"]), 7.5):
		failures.append("new training must consume a pending duration tweak before starting its timer")
	service.set_requested(&"gameplay.build.duration_multiplier", 0.5)
	if not simulation.queue_training(&"main_hall") or not is_equal_approx(float(hall["train_timer"]), 7.5):
		failures.append("queueing behind active training must leave its existing timer unchanged")
	if service.pending_for(&"NEXT_ACTION") != 1:
		failures.append("a queued training duration must remain pending until that training starts")
	hall["train_timer"] = RtsSimulation.TICK_SECONDS
	simulation._update_training(RtsSimulation.TICK_SECONDS)
	if not is_equal_approx(float(hall["train_timer"]), 2.5) or service.pending_for(&"NEXT_ACTION") != 0:
		failures.append("the next queued training must use its newly applied duration immediately")
	simulation.tweak_boundary_reached.disconnect(apply_tweaks)
	service.free()


func _test_tweak_run_reset(failures: Array[String]) -> void:
	var service := TweakService.new()
	service.persistence_enabled = false
	service.setup()
	service.set_requested(&"player.health.multiplier", 2.0)
	service.set_requested(&"enemies.health.multiplier", 1.5)
	service.set_requested(&"gameplay.build.duration_multiplier", 0.5)
	service.set_requested(&"player.attack.damage_multiplier", 1.5)
	service.set_requested(&"gameplay.resource.starting_multiplier", 2.0)
	service.begin_run()
	var simulation := RtsSimulation.new()
	simulation.set_tweak_values(service.active_values())
	simulation.setup()
	for hero: Dictionary in simulation.heroes():
		if float(hero["max_hp"]) != float(Catalog.stats(hero["kind"])["hp"]) * 2.0:
			failures.append("all starting heroes must receive pending next-spawn tweaks at match start")
	for foe: Dictionary in simulation.enemies():
		if float(foe["max_hp"]) != float(Catalog.stats(foe["kind"])["hp"]) * 1.5:
			failures.append("all starting guards must receive pending next-spawn tweaks at match start")
	if service.pending_count() != 0 or service.run_is_rank_eligible() or simulation.reputation != Catalog.STARTING_REPUTATION * 2.0:
		failures.append("a new match must activate every pending boundary and record gameplay integrity")
	if simulation._train_time(&"monitor") != 2.5 or simulation.hero_damage_multiplier(simulation.heroes()[0]) != 1.5:
		failures.append("next-action tweaks must be active from the start of a new match")
	# Also exercise reset after these modes have been consumed during a previous run.
	service.apply_boundary(&"NEXT_SPAWN")
	service.apply_boundary(&"NEXT_ACTION")
	service.reset_all()
	if service.run_is_rank_eligible(): failures.append("resetting controls must not untaint the current run")
	service.end_run()
	service.begin_run()
	simulation = RtsSimulation.new()
	simulation.set_tweak_values(service.active_values())
	simulation.setup()
	if not service.run_is_rank_eligible() or service.pending_count() != 0 or service.run_configuration_marker() != "baseline":
		failures.append("reset controls must restore baseline eligibility on the next match")
	for value: Dictionary in simulation.units.values():
		if int(value["team"]) != RtsSimulation.TEAM_CIVILIAN and float(value["max_hp"]) != float(Catalog.stats(value["kind"])["hp"]):
			failures.append("reset controls must restore baseline health for every starting unit")
	service.free()


func _test_stars(failures: Array[String]) -> void:
	var simulation := RtsSimulation.new()
	simulation.setup()
	simulation.result = &"victory"
	simulation.buildings[&"main_hall"]["hp"] = Catalog.MAIN_HALL_HP * 0.9
	simulation.stats["rescued"] = 12
	if int(simulation.compute_stars()["total"]) != 3:
		failures.append("healthy hall plus 12 rescues should earn 3 stars")
	simulation.buildings[&"main_hall"]["hp"] = Catalog.MAIN_HALL_HP * 0.3
	simulation.stats["rescued"] = 2
	if int(simulation.compute_stars()["total"]) != 1:
		failures.append("a scraped victory should earn 1 star")
	simulation.result = &"defeat"
	if int(simulation.compute_stars()["total"]) != 0:
		failures.append("defeat should earn no stars")


func _test_high_scores(failures: Array[String]) -> void:
	var store := HighScoreStore.new("user://test_high_scores.json")
	store.clear_all()
	for index in 12:
		store.submit(&"varsity", {"name": "P%d" % index, "score": 1000 + index * 100, "stars": index % 4, "waves": 8, "time": 600.0})
	var table := store.table(&"varsity")
	if table.size() != HighScoreStore.MAX_ENTRIES:
		failures.append("high-score table should keep the top %d (got %d)" % [HighScoreStore.MAX_ENTRIES, table.size()])
	elif int(table[0]["score"]) != 2100 or int(table[table.size() - 1]["score"]) != 1200:
		failures.append("high-score table is not sorted best-first")
	if store.qualifies(&"varsity", 1100):
		failures.append("a score below the table should not qualify")
	if not store.qualifies(&"rookie", 10):
		failures.append("any score should qualify for an empty table")
	var reloaded := HighScoreStore.new("user://test_high_scores.json")
	if reloaded.table(&"varsity").size() != HighScoreStore.MAX_ENTRIES:
		failures.append("high scores did not persist to disk")
	if String(reloaded.table(&"varsity")[0]["name"]).length() > HighScoreStore.NAME_LIMIT:
		failures.append("names should be clamped")
	store.clear_all()


func _test_idle_defeat(failures: Array[String]) -> void:
	var simulation := RtsSimulation.new()
	simulation.setup()
	for id: int in simulation.units.keys():
		if int(simulation.units[id]["team"]) == RtsSimulation.TEAM_PLAYER:
			simulation.units.erase(id)
	_advance(simulation, 900.0)
	if simulation.result != &"defeat":
		failures.append("an undefended school should fall (result %s, wave %d)" % [simulation.result, simulation.wave_index])
	else:
		print("idle defeat at %.0fs during wave %d" % [simulation.elapsed, simulation.wave_index + 1])

func _clear_units(simulation: RtsSimulation) -> void:
	for id: int in simulation.units.keys():
		simulation.units.erase(id)


func _test_invader_ai(failures: Array[String]) -> void:
	# Squads gather at a staging point before pushing.
	var simulation := RtsSimulation.new()
	simulation.set_tweak_values({&"enemies.ai.level": 2})
	simulation.setup()
	simulation._start_wave()
	_advance(simulation, 2.5)
	if simulation.ai.squads.size() != 1:
		failures.append("wave 1 should form one lane squad (got %d)" % simulation.ai.squads.size())
		return
	var squad: Dictionary = simulation.ai.squads[0]
	if squad["state"] != &"gather":
		failures.append("a fresh squad should be gathering, got %s" % squad["state"])
	_advance(simulation, 12.0)
	squad = simulation.ai.squads[0] if not simulation.ai.squads.is_empty() else {}
	if squad.is_empty() or squad["state"] == &"gather" or squad["objective"] == &"":
		failures.append("gathered squad never launched toward an objective")
	var tagged := 0
	for enemy: Dictionary in simulation.enemies():
		if int(enemy["squad"]) > 0:
			tagged += 1
	if tagged < 5:
		failures.append("wave invaders were not assigned to their lane squad (%d)" % tagged)

	# Blasters kite away from melee heroes.
	simulation = RtsSimulation.new()
	simulation.set_tweak_values({&"enemies.ai.level": 2})
	simulation.setup()
	_clear_units(simulation)
	var blaster := simulation.spawn_unit(&"blaster", Vector2(20.5, 30.5))
	var chaser := simulation.spawn_unit(&"monitor", Vector2(21.4, 30.5))
	chaser["stun_timer"] = 5.0
	_advance(simulation, 0.9)
	var gap := (blaster["pos"] as Vector2).distance_to(chaser["pos"])
	if gap < 2.0:
		failures.append("blaster did not kite away from an adjacent melee hero (gap %.2f)" % gap)

	# Focus fire: invaders prefer the wounded hero at equal distance.
	simulation = RtsSimulation.new()
	simulation.set_tweak_values({&"enemies.ai.level": 2})
	simulation.setup()
	_clear_units(simulation)
	var goon := simulation.spawn_unit(&"goon", Vector2(20.5, 30.5))
	var healthy := simulation.spawn_unit(&"frost", Vector2(22.0, 30.5))
	var wounded := simulation.spawn_unit(&"monitor", Vector2(19.0, 30.5))
	wounded["hp"] = float(wounded["max_hp"]) * 0.2
	var _unused := healthy
	var pick: Dictionary = simulation._find_target(goon, 4.5)
	if pick.is_empty() or int(pick["id"]) != int(wounded["id"]):
		failures.append("smart invaders should finish off the wounded hero first")
	var legacy := RtsSimulation.new()
	legacy.set_tweak_values({&"enemies.ai.level": 0})
	legacy.setup()
	if legacy.ai.level != 0:
		failures.append("AI level tweak was not applied")

	# Wounded invaders retreat to a quiet Grimsby room and heal there.
	simulation = RtsSimulation.new()
	simulation.set_tweak_values({&"enemies.ai.level": 2})
	simulation.setup()
	_clear_units(simulation)
	var gym := simulation.building_center(&"gym")
	var limper := simulation.spawn_unit(&"goon", simulation.free_point_near(gym + Vector2(0.0, 6.5)))
	limper["hp"] = float(limper["max_hp"]) * 0.2
	limper["objective"] = &"main_hall"
	simulation.step(RtsSimulation.TICK_SECONDS)
	if limper["retreat_room"] != &"gym":
		failures.append("a badly hurt goon should fall back to the gym (got '%s')" % limper["retreat_room"])
	var hp_before := float(limper["hp"])
	_advance(simulation, 9.0)
	if float(limper["hp"]) <= hp_before + 10.0:
		failures.append("retreating goon was not patched up inside the Grimsby room (%.0f -> %.0f)" % [hp_before, limper["hp"]])

	# Guards raise the room alarm when a hero shows up.
	simulation = RtsSimulation.new()
	simulation.set_tweak_values({&"enemies.ai.level": 1})
	simulation.setup()
	var guard: Dictionary = {}
	for enemy: Dictionary in simulation.enemies():
		if enemy["guard_room"] == &"gym":
			guard = enemy
			break
	var scout := simulation.spawn_unit(&"monitor", simulation.free_point_near((guard["pos"] as Vector2) + Vector2(2.0, 0.0)))
	scout["stun_timer"] = 3.0
	simulation.step(RtsSimulation.TICK_SECONDS)
	if float(simulation.buildings[&"gym"].get("alarm", 0.0)) <= 0.0:
		failures.append("gym guards did not raise the alarm when a hero approached")

	# Brute slams aim at the hero cluster rather than the lone hero.
	simulation = RtsSimulation.new()
	simulation.set_tweak_values({&"enemies.ai.level": 1})
	simulation.setup()
	_clear_units(simulation)
	var brute := simulation.spawn_unit(&"brute", Vector2(20.5, 31.5))
	brute["special_cooldown"] = 0.0
	var lone := simulation.spawn_unit(&"monitor", Vector2(19.3, 31.5))
	var pair_a := simulation.spawn_unit(&"frost", Vector2(21.9, 31.4))
	var pair_b := simulation.spawn_unit(&"stretch", Vector2(21.9, 31.9))
	for hero: Dictionary in [lone, pair_a, pair_b]:
		hero["stun_timer"] = 2.0
	simulation.step(RtsSimulation.TICK_SECONDS)
	if simulation.telegraphs.is_empty():
		failures.append("brute did not slam with heroes in reach")
	elif (simulation.telegraphs[0]["pos"] as Vector2).x < 20.5:
		failures.append("brute slam should target the two-hero cluster")


func _run_autopilot(level: int, hp_multiplier: float, speed_multiplier: float, reputation_multiplier: float) -> RtsSimulation:
	var simulation := RtsSimulation.new()
	simulation.set_tweak_values({
		&"enemies.ai.level": level, &"enemies.health.multiplier": hp_multiplier,
		&"enemies.speed.multiplier": speed_multiplier, &"gameplay.resource.starting_multiplier": reputation_multiplier,
	})
	simulation.setup()
	var order: Array[StringName] = [&"gym", &"chem_lab", &"library", &"cafeteria"]
	var think := 0.0
	while simulation.result == &"" and simulation.elapsed < 1500.0:
		simulation.step(RtsSimulation.TICK_SECONDS)
		think -= RtsSimulation.TICK_SECONDS
		if think > 0.0:
			continue
		think = 2.0
		if OS.get_environment("AI_PROBE") == "1" and int(simulation.elapsed) % 60 < 2:
			print("    [ai %d] t=%.0f heroes=%d rooms=%d enemies=%d wave=%d hall=%.0f rep=%.0f" % [level, simulation.elapsed,
				simulation.heroes().size(), simulation.secured_rooms(), simulation.enemies().size(), simulation.wave_index + 1,
				simulation.buildings[&"main_hall"]["hp"], simulation.reputation])
		for building: Dictionary in simulation.buildings.values():
			if int(building["owner"]) == RtsSimulation.TEAM_PLAYER and (building["queue"] as Array).size() < 1:
				if bool(simulation.can_train(building["id"])["ok"]):
					simulation.queue_training(building["id"])
		var ids: Array = []
		for hero: Dictionary in simulation.heroes():
			ids.append(hero["id"])
			if float(hero["power_cooldown"]) <= 0.0:
				simulation.command_power([hero["id"]])
		if bool(simulation.can_surge()["ok"]):
			simulation.spirit_surge()
		var hall_center := simulation.building_center(&"main_hall")
		var nearest := Vector2.INF
		var nearest_distance := INF
		for enemy: Dictionary in simulation.enemies():
			if enemy["guard_room"] != &"":
				continue
			var distance := (enemy["pos"] as Vector2).distance_to(hall_center)
			if distance < nearest_distance:
				nearest_distance = distance
				nearest = enemy["pos"]
		if nearest != Vector2.INF and simulation.reputation > 260.0 and bool(simulation.can_pep_rally()["ok"]):
			simulation.pep_rally()
		var target_room: StringName = &""
		for id in order:
			if int(simulation.buildings[id]["owner"]) != RtsSimulation.TEAM_PLAYER:
				target_room = id
				break
		# React to flank alerts like a player would: defend owned rooms with invaders closing in.
		var threat := Vector2.INF
		var threat_distance := 10.0
		for building: Dictionary in simulation.buildings.values():
			if int(building["owner"]) != RtsSimulation.TEAM_PLAYER or building["id"] == &"main_hall":
				continue
			var center := simulation.building_center(building["id"])
			for enemy: Dictionary in simulation.enemies():
				if enemy["guard_room"] != &"":
					continue
				var gap := (enemy["pos"] as Vector2).distance_to(center)
				if gap < threat_distance:
					threat_distance = gap
					threat = enemy["pos"]
		if nearest != Vector2.INF and nearest_distance < 22.0:
			simulation.command_move(ids, nearest, true)
		elif threat != Vector2.INF:
			simulation.command_move(ids, threat, true)
		elif target_room == &"" or ids.size() < 4:
			simulation.command_move(ids, Vector2(24.5, 24.5), true)
		else:
			simulation.command_move(ids, simulation.building_center(target_room) + Vector2(0.0, 2.0), true)
	print("autopilot[ai %d]: result=%s time=%.0fs wave=%d rooms=%d heroes=%d rescued=%d defeated=%d lost=%d score=%d hall=%.0f stars=%d" % [
		level, simulation.result, simulation.elapsed, simulation.wave_index + 1, simulation.secured_rooms(),
		simulation.heroes().size(), simulation.stats["rescued"], simulation.stats["defeated"], simulation.stats["heroes_lost"],
		simulation.score, simulation.buildings[&"main_hall"]["hp"], simulation.stars])
	return simulation


## Autopilot commander at every AI level. Rookie and Varsity must stay winnable;
## Legend and the legacy brain are reported for balance comparison.
func _test_autopilot_victory(failures: Array[String]) -> void:
	var legacy := _run_autopilot(0, 1.0, 1.0, 1.0)
	var rookie := _run_autopilot(1, 0.8, 0.95, 1.25)
	var varsity := _run_autopilot(2, 1.0, 1.0, 1.0)
	var legend := _run_autopilot(3, 1.25, 1.08, 0.9)
	for entry: Array in [["legacy", legacy], ["rookie", rookie], ["varsity", varsity], ["legend", legend]]:
		var simulation: RtsSimulation = entry[1]
		if simulation.result == &"":
			failures.append("%s autopilot match did not finish" % entry[0])
	if rookie.result != &"victory":
		failures.append("Rookie AI should be beatable by the autopilot")
	if varsity.result != &"victory":
		failures.append("Varsity AI should be beatable by the autopilot")
