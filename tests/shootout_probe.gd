extends SceneTree

const SHOOTOUT_SCENE = preload("res://scenes/PenaltyShootout.tscn")
const PENALTY_SCRIPT = preload("res://scripts/PenaltyShootout.gd")
const SETUP_SCENE = preload("res://scenes/MatchSetup.tscn")
const HUD_SCENE = preload("res://scenes/MatchHUD.tscn")
const PITCH_SCENE = preload("res://scenes/MatchPitch.tscn")
const TEST_SAVE_PATH := "user://shootout_probe_setup.cfg"
const VALID_OUTCOMES := ["goal", "save", "post", "crossbar", "wide", "over"]


class MockSimulation extends RefCounted:
	signal match_event(event_type: String, team: int, player_number: int, other_number: int)
	signal match_finished()

	var home_score := 2
	var away_score := 2
	var simulation_speed := 1.0
	var match_time := 5400.0
	var is_paused := false
	var is_finished := true

	func get_clock_text() -> String:
		return "90:00"

	func set_simulation_speed(_speed: float) -> void:
		pass

	func pause_match() -> void:
		is_paused = true

	func resume_match() -> void:
		is_paused = false

	func reset_match() -> void:
		home_score = 0
		away_score = 0
		match_time = 0.0
		is_paused = false
		is_finished = false

	func get_shots(_team: int) -> int:
		return 5

	func get_possession_percent(_team: int) -> int:
		return 50

	func get_goalscorers() -> Array:
		return [
			{"team": 0, "number": 9, "minute": 20},
			{"team": 1, "number": 10, "minute": 60},
		]


func _initialize() -> void:
	var failures: Array[String] = []
	_cleanup()

	_test_ui_and_flow(failures)
	_test_outcome_classification(failures)
	_test_rules(failures)
	_test_seeded_shootouts(failures)
	_test_winner_and_play_again(failures)
	_test_launch_integrations(failures)

	_cleanup()
	print("SHOOTOUT_PROBE failures=%d" % failures.size())
	if failures.is_empty():
		print("SHOOTOUT_PROBE PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _new_game(config: Dictionary = {}):
	var game = SHOOTOUT_SCENE.instantiate()
	root.add_child(game)
	game.set_process(false)
	if not config.is_empty():
		game.setup(config)
	return game


func _free_game(game) -> void:
	root.remove_child(game)
	game.free()


func _test_ui_and_flow(failures: Array[String]) -> void:
	var game = _new_game({
		"home_name": "Rovers",
		"away_name": "United",
		"home_color": "#15803d",
		"away_color": "#facc15",
		"rng_seed": 1234,
	})

	var score_label: Label = game.find_child("ShootoutScoreLabel", true, false)
	var home_label: Label = game.find_child("ShootoutHomeLabel", true, false)
	var away_label: Label = game.find_child("ShootoutAwayLabel", true, false)
	var round_label: Label = game.find_child("RoundLabel", true, false)
	var result_label: Label = game.find_child("ResultLabel", true, false)
	var prompt_label: Label = game.find_child("ShootoutPromptLabel", true, false)
	var zone_overlay: Control = game.find_child("AimZoneOverlay", true, false)
	var zone_buttons: Array = []
	for index in range(9):
		zone_buttons.append(game.find_child("AimZone%d" % index, true, false))
	var power_slider: HSlider = game.find_child("PowerSlider", true, false)
	var power_label: Label = game.find_child("PowerValueLabel", true, false)
	var shoot_button: Button = game.find_child("ShootButton", true, false)
	var keeper = game.find_child("Keeper", true, false)
	var ball = game.find_child("Football", true, false)
	var camera = game.find_child("ShootoutCamera", true, false)
	var winner_overlay: Control = game.find_child("WinnerOverlay", true, false)
	var play_again_button: Button = game.find_child("PlayAgainButton", true, false)

	var missing := []
	for node in zone_buttons:
		if node == null:
			missing.append("aim zone")
	if score_label == null or home_label == null or away_label == null or round_label == null or result_label == null or prompt_label == null or zone_overlay == null or power_slider == null or power_label == null or shoot_button == null or keeper == null or ball == null or camera == null or winner_overlay == null or play_again_button == null or not missing.is_empty():
		failures.append("shootout controls are missing")
		_free_game(game)
		return

	if home_label.text != "Rovers" or away_label.text != "United":
		failures.append("team names were %s / %s" % [home_label.text, away_label.text])
	if score_label.text != "0 - 0":
		failures.append("initial score was %s" % score_label.text)
	if not round_label.text.contains("ROUND 1"):
		failures.append("initial round label was %s" % round_label.text)
	if prompt_label.text != "Rovers to shoot":
		failures.append("initial prompt was %s" % prompt_label.text)
	if shoot_button.disabled:
		failures.append("shoot button started disabled")
	if not zone_overlay.visible:
		failures.append("aim zones started hidden")
	if winner_overlay.visible:
		failures.append("winner overlay started visible")

	var markers_found := true
	for index in range(5):
		for prefix in ["HomeKick", "AwayKick"]:
			var marker: Control = game.find_child("%s%d" % [prefix, index], true, false)
			if marker == null:
				markers_found = false
				continue
			var marker_label: Label = marker.find_child("KickMarkerLabel", true, false)
			if marker_label == null or marker_label.text != "-":
				markers_found = false
	if not markers_found:
		failures.append("five-kick tracker markers were missing or not pending")

	zone_buttons[2].pressed.emit()
	if game.get_selected_zone() != 2:
		failures.append("tapping a target zone did not select it")
	power_slider.value = 85.0
	power_slider.value_changed.emit(power_slider.value)
	if power_label.text != "85%":
		failures.append("power label was %s after setting 85" % power_label.text)
	if absf(game.get_power() - 0.85) > 0.001:
		failures.append("power value was not stored")

	shoot_button.pressed.emit()
	var first_outcome: String = String(game.get_last_outcome())
	if not VALID_OUTCOMES.has(first_outcome):
		failures.append("first shot produced invalid outcome %s" % first_outcome)
	if game.get_kicks_taken(0) != 1:
		failures.append("first kick was not credited to the home team")
	if result_label.text.is_empty():
		failures.append("result label did not show the outcome")
	if not shoot_button.disabled:
		failures.append("shoot button stayed enabled during the shot")
	var first_marker: Control = game.find_child("HomeKick0", true, false)
	if first_marker != null:
		var first_marker_label: Label = first_marker.find_child("KickMarkerLabel", true, false)
		var expected_mark := "G" if first_outcome == "goal" else "M"
		if first_marker_label == null or first_marker_label.text != expected_mark:
			failures.append("tracker marker did not match the first outcome")
	var expected_score := "1 - 0" if first_outcome == "goal" else "0 - 0"
	if score_label.text != expected_score:
		failures.append("scoreboard showed %s after a %s" % [score_label.text, first_outcome])

	game._process(2.0)
	if game.get_current_team() != 1:
		failures.append("turn did not pass to the away team")
	if game.get_round_number() != 1:
		failures.append("round advanced too early")
	if shoot_button.disabled:
		failures.append("shoot button did not re-enable for the next kick")
	if not zone_overlay.visible:
		failures.append("aim zones did not return for the next kick")
	if not result_label.text.is_empty():
		failures.append("result label was not cleared for the next kick")

	zone_buttons[8].pressed.emit()
	game.set_power(40.0)
	shoot_button.pressed.emit()
	if game.get_kicks_taken(1) != 1:
		failures.append("away kick was not recorded")
	game._process(2.0)
	if game.get_current_team() != 0:
		failures.append("turn did not return to the home team")
	if game.get_round_number() != 2:
		failures.append("round 2 did not start after both teams kicked")
	if not round_label.text.contains("ROUND 2"):
		failures.append("round label was %s in round 2" % round_label.text)

	_free_game(game)


func _test_outcome_classification(failures: Array[String]) -> void:
	var game = _new_game({"rng_seed": 99})

	var cases := [
		[3.66, 1.0, "post"],
		[-3.66, 0.8, "post"],
		[0.5, 2.44, "crossbar"],
		[-1.2, 2.38, "crossbar"],
		[4.2, 1.0, "wide"],
		[-4.4, 0.5, "wide"],
		[0.0, 3.2, "over"],
		[2.7, 1.1, "on_target"],
	]
	for entry in cases:
		var classification: String = String(game._classify_target(float(entry[0]), float(entry[1])))
		if classification != String(entry[2]):
			failures.append("target %.2f, %.2f classified as %s instead of %s" % [
				float(entry[0]), float(entry[1]), classification, String(entry[2])
			])

	for outcome in ["goal", "save", "post", "crossbar", "over", "wide"]:
		if String(game._outcome_text(outcome)).is_empty():
			failures.append("outcome %s had no result text" % outcome)

	game._rng.seed = 777
	var seen := {}
	for index in range(500):
		var outcome := String(game._resolve_outcome(Vector2(2.75, 2.22), 1.0))
		if not VALID_OUTCOMES.has(outcome):
			failures.append("resolved shot returned invalid outcome %s" % outcome)
			break
		seen[outcome] = true
	if not seen.has("goal") or not seen.has("save"):
		failures.append("corner shots did not produce both goals and saves: %s" % str(seen.keys()))
	var frame_hit := false
	for outcome in ["post", "crossbar", "wide", "over"]:
		if seen.has(outcome):
			frame_hit = true
	if not frame_hit:
		failures.append("maximum power corner shots never missed the target: %s" % str(seen.keys()))

	_free_game(game)


func _test_rules(failures: Array[String]) -> void:
	var game = _new_game({"home_name": "Rovers", "away_name": "United", "rng_seed": 5})

	# Early clinch: 3-0 after three rounds.
	for round_index in range(3):
		game._record_kick(0, "goal")
		game._record_kick(1, "miss")
	if game.get_winner() != 0:
		failures.append("3-0 after three rounds did not end the shootout")
	if game.is_sudden_death():
		failures.append("early clinch was marked as sudden death")
	if game.get_home_score() != 3 or game.get_away_score() != 0:
		failures.append("early clinch score was wrong")

	# Five kicks each, tied, then sudden death.
	game.play_again()
	for round_index in range(4):
		game._record_kick(0, "goal")
		game._record_kick(1, "goal")
	if game.get_winner() >= 0:
		failures.append("shootout ended before five kicks each")
	game._record_kick(0, "miss")
	game._record_kick(1, "miss")
	if game.get_winner() >= 0:
		failures.append("tied shootout after five kicks did not enter sudden death")
	if not game.is_sudden_death():
		failures.append("sudden death was not flagged after five tied rounds")
	game._refresh_ui()
	var round_label: Label = game.find_child("RoundLabel", true, false)
	if round_label == null or not round_label.text.contains("SUDDEN DEATH"):
		failures.append("round indicator did not show sudden death")
	for prefix in ["HomeKick5", "AwayKick5"]:
		if game.find_child(prefix, true, false) == null:
			failures.append("sudden death marker %s was missing" % prefix)

	game._record_kick(0, "goal")
	if game.get_winner() >= 0:
		failures.append("sudden death ended before the away team replied")
	game._record_kick(1, "goal")
	if game.get_winner() >= 0 or not game.is_sudden_death():
		failures.append("sudden death did not continue after matching goals")
	game._record_kick(0, "goal")
	game._record_kick(1, "miss")
	if game.get_winner() != 0:
		failures.append("sudden death did not award the home team the win")
	if game.get_home_score() != 6 or game.get_away_score() != 5:
		failures.append("sudden death final score was wrong")

	# Sudden death with the away team winning.
	game.play_again()
	for round_index in range(5):
		game._record_kick(0, "miss")
		game._record_kick(1, "miss")
	if not game.is_sudden_death() or game.get_winner() >= 0:
		failures.append("goalless five-round shootout did not reach sudden death")
	game._record_kick(0, "miss")
	game._record_kick(1, "goal")
	if game.get_winner() != 1:
		failures.append("sudden death did not award the away team the win")

	# Regulation decided on the final kick without sudden death.
	game.play_again()
	game._record_kick(0, "goal")
	game._record_kick(1, "goal")
	game._record_kick(0, "goal")
	game._record_kick(1, "miss")
	for round_index in range(2):
		game._record_kick(0, "miss")
		game._record_kick(1, "miss")
	if game.get_winner() >= 0:
		failures.append("regulation shootout ended before all five kicks")
	game._record_kick(0, "miss")
	if game.get_winner() >= 0:
		failures.append("regulation shootout ended before the away team's fifth kick")
	game._record_kick(1, "miss")
	if game.get_winner() != 0:
		failures.append("regulation shootout did not award the home team the win")
	if game.is_sudden_death():
		failures.append("regulation win was marked as sudden death")

	_free_game(game)


func _test_seeded_shootouts(failures: Array[String]) -> void:
	var total_goals := 0
	var total_misses := 0
	for seed_value in range(101, 131):
		var game = _new_game({"home_name": "Rovers", "away_name": "United", "rng_seed": seed_value})
		var guard := 0
		while game.get_winner() < 0 and guard < 80:
			if not game.is_aiming():
				game._process(2.0)
				continue
			var zone := (guard * 7 + seed_value) % 9
			game.set_selected_zone(zone)
			game.set_power(20.0 + float((guard * 13 + seed_value) % 81))
			var outcome := String(game.take_shot())
			if outcome.is_empty() or not VALID_OUTCOMES.has(outcome):
				failures.append("seed %d produced invalid outcome %s" % [seed_value, outcome])
				break
			guard += 1
			game._process(2.0)

		if guard >= 80 or not game.is_finished():
			failures.append("seed %d shootout did not finish" % seed_value)
			_free_game(game)
			continue
		var winner: int = game.get_winner()
		var home_score: int = game.get_home_score()
		var away_score: int = game.get_away_score()
		if winner != 0 and winner != 1:
			failures.append("seed %d finished without a valid winner" % seed_value)
		if winner == 0 and home_score <= away_score:
			failures.append("seed %d winner did not have the higher score" % seed_value)
		if winner == 1 and away_score <= home_score:
			failures.append("seed %d winner did not have the higher score" % seed_value)
		var kicks_home: int = game.get_kicks_taken(0)
		var kicks_away: int = game.get_kicks_taken(1)
		if kicks_home != kicks_away and kicks_home != kicks_away + 1:
			failures.append("seed %d kick order was not alternating (%d vs %d)" % [
				seed_value, kicks_home, kicks_away
			])
		for team in [0, 1]:
			var team_index := int(team)
			var results: Array = game.get_kick_results(team_index)
			var goals := 0
			for outcome in results:
				if String(outcome) == "goal":
					goals += 1
			var reported: int = game.get_home_score() if team_index == 0 else game.get_away_score()
			if goals != reported:
				failures.append("seed %d team %d score did not match its kick results" % [seed_value, team_index])
			total_goals += goals
			total_misses += results.size() - goals
		if not game.is_sudden_death() and kicks_home < 3 and kicks_away < 3:
			failures.append("seed %d ended before three kicks each" % seed_value)
		_free_game(game)

	if total_goals <= 0:
		failures.append("seeded shootouts produced no goals")
	if total_misses <= 0:
		failures.append("seeded shootouts produced no misses")


func _test_winner_and_play_again(failures: Array[String]) -> void:
	var game = _new_game({"home_name": "Rovers", "away_name": "United", "rng_seed": 42})
	var finished_winner := [-2]
	game.shootout_finished.connect(func(winner: int): finished_winner[0] = winner)

	for round_index in range(3):
		game._record_kick(0, "goal")
		game._record_kick(1, "miss")
	if game.get_winner() != 0:
		failures.append("winner scenario did not reach a result")
	game._enter_finished_state()

	var winner_overlay: Control = game.find_child("WinnerOverlay", true, false)
	var winner_label: Label = game.find_child("WinnerLabel", true, false)
	var shoot_button: Button = game.find_child("ShootButton", true, false)
	var round_label: Label = game.find_child("RoundLabel", true, false)
	var play_again_button: Button = game.find_child("PlayAgainButton", true, false)
	if winner_overlay == null or not winner_overlay.visible:
		failures.append("winner overlay did not appear")
	if winner_label == null or not winner_label.text.contains("Rovers") or not winner_label.text.contains("3 - 0"):
		failures.append("winner text was wrong: %s" % (winner_label.text if winner_label != null else "missing"))
	if shoot_button == null or not shoot_button.disabled:
		failures.append("shoot button was not disabled at full time")
	if round_label == null or round_label.text != "FULL TIME":
		failures.append("round indicator did not show full time")
	if finished_winner[0] != 0:
		failures.append("shootout_finished signal did not carry the winner")

	if play_again_button != null:
		play_again_button.pressed.emit()
	if winner_overlay != null and winner_overlay.visible:
		failures.append("play again did not hide the winner overlay")
	if game.get_home_score() != 0 or game.get_away_score() != 0:
		failures.append("play again did not reset the score")
	if game.get_kicks_taken(0) != 0 or game.get_kicks_taken(1) != 0:
		failures.append("play again did not reset the kicks")
	if game.get_winner() != -1 or game.is_finished():
		failures.append("play again left the shootout finished")
	if shoot_button != null and shoot_button.disabled:
		failures.append("play again did not re-enable the shoot button")
	if game.find_child("HomeKick5", true, false) != null:
		failures.append("play again left sudden death markers behind")
	if game.find_child("HomeKick0", true, false) == null:
		failures.append("play again did not restore the five-kick tracker")

	_free_game(game)


func _test_launch_integrations(failures: Array[String]) -> void:
	# Standalone launch from the match setup screen.
	var setup_screen = SETUP_SCENE.instantiate()
	setup_screen.save_path = TEST_SAVE_PATH
	root.add_child(setup_screen)
	setup_screen._ready()
	var home_edit: LineEdit = setup_screen.find_child("HomeNameEdit", true, false)
	var away_edit: LineEdit = setup_screen.find_child("AwayNameEdit", true, false)
	var shootout_button: Button = setup_screen.find_child("PenaltyShootoutButton", true, false)
	if home_edit == null or away_edit == null or shootout_button == null:
		failures.append("setup screen shootout button is missing")
	else:
		home_edit.text = "Rovers"
		away_edit.text = "United"
		var captured: Array = []
		setup_screen.shootout_requested.connect(func(config: Dictionary): captured.append(config))
		shootout_button.pressed.emit()
		if captured.size() != 1:
			failures.append("Penalty Shootout button did not emit a launch request")
		else:
			var config: Dictionary = captured[0]
			if String(config.get("home_name", "")) != "Rovers" or String(config.get("away_name", "")) != "United":
				failures.append("shootout launch config lost the team names")
		var saved_file := ConfigFile.new()
		if saved_file.load(TEST_SAVE_PATH) != OK:
			failures.append("standalone shootout launch did not save the setup")
		elif String(saved_file.get_value("match_setup", "home_name", "")) != "Rovers":
			failures.append("standalone shootout launch saved the wrong team name")
	root.remove_child(setup_screen)
	setup_screen.free()

	# Launch after a drawn match from the full-time summary.
	var simulation := MockSimulation.new()
	var hud = HUD_SCENE.instantiate()
	root.add_child(hud)
	hud.setup(simulation, null, "Rovers", "United")
	var summary_shootout: Button = hud.find_child("FullTimeShootoutButton", true, false)
	if summary_shootout == null:
		failures.append("drawn full-time summary has no shootout button")
	else:
		if not summary_shootout.visible:
			failures.append("drawn match did not offer the penalty shootout")
		var requests := [0]
		hud.penalty_shootout_requested.connect(func(): requests[0] += 1)
		summary_shootout.pressed.emit()
		if requests[0] != 1:
			failures.append("full-time shootout button did not request the shootout")
		simulation.home_score = 3
		simulation.away_score = 2
		simulation.match_finished.emit()
		if summary_shootout.visible:
			failures.append("decisive match still offered the penalty shootout")
	root.remove_child(hud)
	hud.free()

	# MatchPitch wiring and config handoff.
	var pitch = PITCH_SCENE.instantiate()
	root.add_child(pitch)
	pitch._ready()
	if pitch._setup_screen == null:
		failures.append("match pitch did not open the setup screen")
	else:
		if pitch._setup_screen.shootout_requested.get_connections().is_empty():
			failures.append("setup shootout request was not connected to MatchPitch")
	var launch_config: Dictionary = pitch._build_shootout_config()
	if String(launch_config.get("home_name", "")) != "HOME" or String(launch_config.get("away_name", "")) != "AWAY":
		failures.append("shootout config handoff lost the match team names")
	var home_hex := String(launch_config.get("home_color", ""))
	if not home_hex.begins_with("#") or home_hex.length() != 7:
		failures.append("shootout config handoff had an invalid home colour")
	root.remove_child(pitch)
	pitch.free()

	# Queued launch config is consumed and applied by the shootout scene.
	PENALTY_SCRIPT.queue_launch_config({
		"home_name": "Rovers",
		"away_name": "United",
		"home_color": "#15803d",
		"away_color": "#facc15",
	})
	var launched = SHOOTOUT_SCENE.instantiate()
	root.add_child(launched)
	launched._ready()
	launched.set_process(false)
	var launched_home: Label = launched.find_child("ShootoutHomeLabel", true, false)
	var launched_away: Label = launched.find_child("ShootoutAwayLabel", true, false)
	if launched_home == null or launched_home.text != "Rovers" or launched_away == null or launched_away.text != "United":
		failures.append("shootout scene did not apply the handed-off team names")
	if not PENALTY_SCRIPT.pending_config.is_empty():
		failures.append("shootout launch config was not cleared after use")
	root.remove_child(launched)
	launched.free()


func _cleanup() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
