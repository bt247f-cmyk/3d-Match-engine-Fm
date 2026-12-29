extends SceneTree

const SETUP_SCENE = preload("res://scenes/MatchSetup.tscn")
const PITCH_SCENE = preload("res://scenes/MatchPitch.tscn")
const TEST_SAVE_PATH := "user://match_setup_probe.cfg"
const EXPECTED_COLOR_HOME := "#15803d"
const EXPECTED_COLOR_AWAY := "#facc15"


func _initialize() -> void:
	var failures: Array[String] = []
	_remove_test_save()

	var screen = SETUP_SCENE.instantiate()
	screen.save_path = TEST_SAVE_PATH
	root.add_child(screen)
	screen._ready()

	var home_edit: LineEdit = screen.find_child("HomeNameEdit", true, false)
	var away_edit: LineEdit = screen.find_child("AwayNameEdit", true, false)
	var home_formation: OptionButton = screen.find_child("HomeFormationOption", true, false)
	var away_formation: OptionButton = screen.find_child("AwayFormationOption", true, false)
	var home_pressing: OptionButton = screen.find_child("HomePressingOption", true, false)
	var away_pressing: OptionButton = screen.find_child("AwayPressingOption", true, false)
	var home_color_green: Button = screen.find_child("HomeColor2Button", true, false)
	var away_color_yellow: Button = screen.find_child("AwayColor3Button", true, false)
	var length_45: Button = screen.find_child("SetupLength45Button", true, false)
	var speed_4x: Button = screen.find_child("SetupSpeed4xButton", true, false)
	var kick_off: Button = screen.find_child("KickOffButton", true, false)

	if home_edit == null or away_edit == null or home_formation == null or away_formation == null or home_pressing == null or away_pressing == null or home_color_green == null or away_color_yellow == null or length_45 == null or speed_4x == null or kick_off == null:
		failures.append("setup screen controls are missing")
	else:
		var initial_config: Dictionary = screen.get_current_config()
		if String(initial_config["home_name"]) != "HOME" or String(initial_config["away_name"]) != "AWAY":
			failures.append("default team names were not HOME/AWAY")
		if String(initial_config["home_color"]) != "#d62828" or String(initial_config["away_color"]) != "#1d4ed8":
			failures.append("default shirt colours were not red/blue")
		if String(initial_config["home_formation"]) != "4-3-3" or String(initial_config["away_formation"]) != "4-4-2":
			failures.append("default formations were not 4-3-3/4-4-2")
		if String(initial_config["home_pressing"]) != "balanced" or String(initial_config["away_pressing"]) != "balanced":
			failures.append("default pressing levels were not balanced")
		if int(initial_config["match_minutes"]) != 90 or int(initial_config["simulation_speed"]) != 1:
			failures.append("default match length or speed was wrong")

		home_edit.text = "Rovers"
		away_edit.text = "United"
		_select_option_by_id(home_formation, 2)
		_select_option_by_id(away_formation, 3)
		_select_option_by_id(home_pressing, 2)
		_select_option_by_id(away_pressing, 0)
		home_color_green.pressed.emit()
		away_color_yellow.pressed.emit()
		length_45.pressed.emit()
		speed_4x.pressed.emit()

		var captured: Array = []
		screen.kick_off_requested.connect(func(config): captured.append(config))
		kick_off.pressed.emit()

		if captured.size() != 1:
			failures.append("Kick Off did not emit one setup request")
		else:
			var emitted: Dictionary = captured[0]
			_assert_config(failures, emitted, "emitted config")

		var saved_file := ConfigFile.new()
		if saved_file.load(TEST_SAVE_PATH) != OK:
			failures.append("Kick Off did not save the setup")
		else:
			if String(saved_file.get_value("match_setup", "home_name", "")) != "Rovers" or String(saved_file.get_value("match_setup", "away_name", "")) != "United":
				failures.append("saved team names were wrong")
			if String(saved_file.get_value("match_setup", "home_color", "")) != EXPECTED_COLOR_HOME or String(saved_file.get_value("match_setup", "away_color", "")) != EXPECTED_COLOR_AWAY:
				failures.append("saved shirt colours were wrong")
			if String(saved_file.get_value("match_setup", "home_formation", "")) != "3-5-2" or String(saved_file.get_value("match_setup", "away_formation", "")) != "4-2-3-1":
				failures.append("saved formations were wrong")
			if String(saved_file.get_value("match_setup", "home_pressing", "")) != "high" or String(saved_file.get_value("match_setup", "away_pressing", "")) != "low":
				failures.append("saved pressing levels were wrong")
			if int(saved_file.get_value("match_setup", "match_minutes", 0)) != 45 or int(saved_file.get_value("match_setup", "simulation_speed", 0)) != 4:
				failures.append("saved match length or speed was wrong")

	root.remove_child(screen)
	screen.free()

	var restored = SETUP_SCENE.instantiate()
	restored.save_path = TEST_SAVE_PATH
	root.add_child(restored)
	restored._ready()
	_assert_config(failures, restored.get_current_config(), "restored config")
	var restored_name: LineEdit = restored.find_child("HomeNameEdit", true, false)
	var restored_formation: OptionButton = restored.find_child("HomeFormationOption", true, false)
	if restored_name == null or restored_name.text != "Rovers":
		failures.append("restored screen did not load the saved team name")
	if restored_formation == null or restored_formation.get_selected_id() != 2:
		failures.append("restored screen did not load the saved formation")
	root.remove_child(restored)
	restored.free()

	_test_match_pitch_integration(failures)

	_remove_test_save()
	print("SETUP_PROBE failures=%d" % failures.size())
	if failures.is_empty():
		print("SETUP_PROBE PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _test_match_pitch_integration(failures: Array[String]) -> void:
	var pitch = PITCH_SCENE.instantiate()
	root.add_child(pitch)
	pitch._ready()
	if pitch._setup_screen == null:
		failures.append("match setup did not open over MatchPitch")
		root.remove_child(pitch)
		pitch.free()
		return

	pitch._setup_screen.kick_off_requested.emit({
		"home_name": "Rovers",
		"away_name": "United",
		"home_color": EXPECTED_COLOR_HOME,
		"away_color": EXPECTED_COLOR_AWAY,
		"home_formation": "3-5-2",
		"away_formation": "4-2-3-1",
		"home_pressing": "high",
		"away_pressing": "low",
		"match_minutes": 45,
		"simulation_speed": 4,
	})

	if not pitch._match_started:
		failures.append("Kick Off did not start the match")
	if pitch._player_nodes.size() != 22:
		failures.append("Kick Off did not create 22 players")
	if pitch.simulation == null:
		failures.append("Kick Off did not create the simulator")
	else:
		if pitch.simulation.get_formation(0) != "3-5-2" or pitch.simulation.get_formation(1) != "4-2-3-1":
			failures.append("selected formations were not applied to the simulator")
		if pitch.simulation.get_pressing_intensity(0) != "high" or pitch.simulation.get_pressing_intensity(1) != "low":
			failures.append("selected pressing levels were not applied to the simulator")
		if absf(float(pitch.simulation.match_duration) - 2700.0) > 0.01:
			failures.append("selected match length was not applied to the simulator")
		if absf(float(pitch.simulation.simulation_speed) - 4.0) > 0.01:
			failures.append("selected simulation speed was not applied to the simulator")
		pitch.simulation.reset_match()
		if pitch.simulation.get_formation(0) != "3-5-2" or pitch.simulation.get_formation(1) != "4-2-3-1":
			failures.append("restart did not keep the pre-match formations")
		if pitch.simulation.get_pressing_intensity(0) != "high" or pitch.simulation.get_pressing_intensity(1) != "low":
			failures.append("restart did not keep the pre-match pressing levels")

	if pitch.match_hud == null:
		failures.append("Kick Off did not create the match HUD")
	else:
		var home_label: Label = pitch.match_hud.find_child("HomeLabel", true, false)
		var away_label: Label = pitch.match_hud.find_child("AwayLabel", true, false)
		if home_label == null or away_label == null:
			failures.append("HUD team labels were missing")
		elif home_label.text != "Rovers" or away_label.text != "United":
			failures.append("custom team names were not applied to the HUD")
		var commentary: String = pitch.match_hud._format_commentary("goal", 0, 9, 0)
		if commentary != "GOAL! Rovers No. 9 scores!":
			failures.append("custom team name was not used in commentary")

	if pitch._player_nodes.size() > 0:
		var jersey = pitch._player_nodes[0].get_node_or_null("Jersey")
		if jersey is MeshInstance3D:
			var material = (jersey as MeshInstance3D).material_override
			if material is StandardMaterial3D:
				var expected := Color.from_string(EXPECTED_COLOR_HOME, Color.WHITE)
				if not (material as StandardMaterial3D).albedo_color.is_equal_approx(expected):
					failures.append("custom shirt colour was not applied to the home kit")
			else:
				failures.append("home jersey material was missing")
		else:
			failures.append("home jersey mesh was missing")

	root.remove_child(pitch)
	pitch.free()


func _assert_config(failures: Array[String], config: Dictionary, label: String) -> void:
	if String(config.get("home_name", "")) != "Rovers" or String(config.get("away_name", "")) != "United":
		failures.append("%s had wrong team names" % label)
	if String(config.get("home_color", "")) != EXPECTED_COLOR_HOME or String(config.get("away_color", "")) != EXPECTED_COLOR_AWAY:
		failures.append("%s had wrong shirt colours" % label)
	if String(config.get("home_formation", "")) != "3-5-2" or String(config.get("away_formation", "")) != "4-2-3-1":
		failures.append("%s had wrong formations" % label)
	if String(config.get("home_pressing", "")) != "high" or String(config.get("away_pressing", "")) != "low":
		failures.append("%s had wrong pressing levels" % label)
	if int(config.get("match_minutes", 0)) != 45 or int(config.get("simulation_speed", 0)) != 4:
		failures.append("%s had wrong match length or speed" % label)


func _select_option_by_id(option: OptionButton, target_id: int) -> void:
	for index in range(option.item_count):
		if option.get_item_id(index) == target_id:
			option.select(index)
			return


func _remove_test_save() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
