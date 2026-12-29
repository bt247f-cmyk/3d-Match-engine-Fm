extends SceneTree

const SIMULATOR_SCRIPT = preload("res://scripts/MatchSimulator.gd")
const ANALYSIS_SCENE = preload("res://scenes/MatchAnalysis.tscn")
const HUD_SCENE = preload("res://scenes/MatchHUD.tscn")


class MockSimulation extends RefCounted:
	signal match_event(event_type: String, team: int, player_number: int, other_number: int)
	signal match_finished()

	var home_score := 2
	var away_score := 1
	var simulation_speed := 1.0
	var match_time := 5400.0
	var is_paused := false
	var is_finished := true
	var possession := [58, 42]
	var shots := [9, 6]
	var shots_on_target := [4, 2]
	var pass_accuracy := [83, 76]
	var xg := [1.85, 0.92]
	var goalscorers: Array = [
		{"team": 0, "number": 9, "minute": 12},
		{"team": 1, "number": 10, "minute": 40},
		{"team": 0, "number": 11, "minute": 71},
	]
	var player_lists: Array = [[], []]

	func _init() -> void:
		player_lists = [_build_team(0), _build_team(1)]

	func _build_team(team: int) -> Array:
		var entries: Array = []
		var numbers := [9, 10, 11, 7, 8, 6, 5, 4, 3, 2, 1]
		var roles := ["FWD", "FWD", "FWD", "MID", "MID", "MID", "DEF", "DEF", "DEF", "DEF", "GK"]
		for index in range(numbers.size()):
			var rating := 8.6 if team == 0 else 7.9
			rating -= float(index) * 0.25
			entries.append({
				"key": "MOCK_%d_%d" % [team, int(numbers[index])],
				"team": team,
				"number": int(numbers[index]),
				"role": String(roles[index]),
				"minutes": 90,
				"touches": 48 - index * 2,
				"passes_attempted": 30 - index,
				"passes_completed": 24 - index,
				"shots": 5 if index == 0 else 0,
				"shots_on_target": 3 if index == 0 else 0,
				"tackles": 4 if index >= 6 and index <= 9 else 0,
				"goals": 1 if index == 0 else 0,
				"saves": 3 if index == 10 else 0,
				"rating": rating,
			})
		if team == 1:
			# Deliberately unsorted so the screen has to order by rating itself.
			entries.reverse()
		return entries

	func get_player_analysis(team: int) -> Array:
		if team < 0 or team > 1:
			return []
		return (player_lists[team] as Array).duplicate(true)

	func get_clock_text() -> String:
		return "90:00"

	func set_simulation_speed(speed: float) -> void:
		if speed <= 1.5:
			simulation_speed = 1.0
		elif speed <= 3.0:
			simulation_speed = 2.0
		else:
			simulation_speed = 4.0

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
		shots = [0, 0]
		shots_on_target = [0, 0]
		pass_accuracy = [0, 0]
		xg = [0.0, 0.0]
		possession = [50, 50]
		goalscorers.clear()

	func get_shots(team: int) -> int:
		if team < 0 or team > 1:
			return 0
		return int(shots[team])

	func get_possession_percent(team: int) -> int:
		if team < 0 or team > 1:
			return 0
		return int(possession[team])

	func get_goalscorers() -> Array:
		return goalscorers.duplicate(true)

	func get_shots_on_target(team: int) -> int:
		if team < 0 or team > 1:
			return 0
		return int(shots_on_target[team])

	func get_pass_accuracy(team: int) -> int:
		if team < 0 or team > 1:
			return 0
		return int(pass_accuracy[team])

	func get_xg(team: int) -> float:
		if team < 0 or team > 1:
			return 0.0
		return float(xg[team])

	func get_shot_events() -> Array:
		return []

	func get_formation(team: int) -> String:
		return "4-3-3" if team == 0 else "4-4-2"

	func set_formation(_team: int, _formation_name: String) -> void:
		pass

	func get_pressing_intensity(_team: int) -> String:
		return "balanced"

	func set_pressing_intensity(_team: int, _level: String) -> void:
		pass

	func get_substitutions_used(_team: int) -> int:
		return 0

	func get_max_substitutions() -> int:
		return 3

	func get_on_field_players(_team: int) -> Array:
		return []

	func get_bench_players(_team: int) -> Array:
		return []

	func substitute_player(_team: int, _out_index: int, _bench_index: int) -> bool:
		return false


func _initialize() -> void:
	var failures: Array[String] = []

	var simulator_failures := _test_simulator_stats()
	for failure in simulator_failures:
		failures.append("simulator: %s" % failure)
	if simulator_failures.is_empty():
		print("ANALYSIS_PROBE simulator stats PASS")

	var screen_failures := _test_analysis_screen()
	for failure in screen_failures:
		failures.append("screen: %s" % failure)
	if screen_failures.is_empty():
		print("ANALYSIS_PROBE analysis screen PASS")

	var hud_failures := _test_hud_launch()
	for failure in hud_failures:
		failures.append("hud: %s" % failure)
	if hud_failures.is_empty():
		print("ANALYSIS_PROBE hud launch PASS")

	if failures.is_empty():
		print("ANALYSIS_PROBE PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _test_simulator_stats() -> Array[String]:
	var failures: Array[String] = []
	var simulator = SIMULATOR_SCRIPT.new()
	root.add_child(simulator)

	var actors: Array = []
	for index in range(22):
		var body := CharacterBody3D.new()
		var number_label := Label3D.new()
		number_label.name = "NumberLabel"
		body.add_child(number_label)
		root.add_child(body)
		actors.append(body)
	var ball := MeshInstance3D.new()
	root.add_child(ball)

	simulator.setup(actors, ball, 9021, "4-3-3", "4-4-2", "balanced", "balanced", 600.0, 1.0)
	simulator.set_physics_process(false)

	for frame in range(240):
		simulator._physics_process(1.0 / 60.0)

	if simulator.match_time <= 0.0:
		failures.append("match clock did not advance")

	for team in [0, 1]:
		var players: Array = simulator.get_player_analysis(team)
		if players.size() != 11:
			failures.append("team %d listed %d players instead of 11" % [team, players.size()])
			continue

		var total_shots := 0
		var total_on_target := 0
		var total_goals := 0
		var total_seconds := 0.0
		var previous_rating := 11.0
		var any_touches := false
		for index in range(players.size()):
			var entry: Dictionary = players[index]
			var rating := float(entry.get("rating", 0.0))
			if rating < 1.0 or rating > 10.0:
				failures.append("team %d player rating %.2f outside 1-10" % [team, rating])
			if rating > previous_rating + 0.0001:
				failures.append("team %d players were not sorted by rating" % team)
			previous_rating = rating

			var attempts := int(entry.get("passes_attempted", 0))
			var completed := int(entry.get("passes_completed", 0))
			if completed > attempts:
				failures.append("team %d player completed more passes than attempted" % team)
			if int(entry.get("shots_on_target", 0)) > int(entry.get("shots", 0)):
				failures.append("team %d player had more shots on target than shots" % team)

			total_shots += int(entry.get("shots", 0))
			total_on_target += int(entry.get("shots_on_target", 0))
			total_goals += int(entry.get("goals", 0))
			total_seconds += float(entry.get("seconds", 0.0))
			if int(entry.get("touches", 0)) > 0:
				any_touches = true
			if int(entry.get("minutes", -1)) < 0 or int(entry.get("minutes", 0)) > 90:
				failures.append("team %d player minutes were invalid" % team)

		if total_shots != simulator.get_shots(team):
			failures.append("team %d player shots %d did not match team shots %d" % [
				team, total_shots, simulator.get_shots(team)
			])
		if total_on_target != simulator.get_shots_on_target(team):
			failures.append("team %d player shots on target %d did not match team value %d" % [
				team, total_on_target, simulator.get_shots_on_target(team)
			])
		if total_goals != int(simulator.home_score if team == 0 else simulator.away_score):
			failures.append("team %d player goals did not match the score" % team)
		if absf(total_seconds - simulator.match_time * 11.0) > 5.0:
			failures.append("team %d minutes played totalled %.1f seconds instead of %.1f" % [
				team, total_seconds, simulator.match_time * 11.0
			])
		if not any_touches:
			failures.append("team %d recorded no touches" % team)

	var baseline_home: Array = simulator.get_player_analysis(0)
	var starter_seconds := 0.0
	for entry in baseline_home:
		if int(entry.get("number", 0)) == 10:
			starter_seconds = float(entry.get("seconds", 0.0))
			break

	if not simulator.substitute_player(0, 9, 6):
		failures.append("substitution failed")
	else:
		for frame in range(60):
			simulator._physics_process(1.0 / 60.0)
		var with_sub: Array = simulator.get_player_analysis(0)
		if with_sub.size() != 12:
			failures.append("substituted team listed %d players instead of 12" % with_sub.size())
		var found_incoming := false
		var found_starter := false
		for entry in with_sub:
			var number := int(entry.get("number", 0))
			if number == 18:
				found_incoming = true
				if float(entry.get("seconds", 0.0)) <= 0.0:
					failures.append("incoming substitute never registered minutes")
			elif number == 10:
				found_starter = true
				if float(entry.get("seconds", 0.0)) < starter_seconds - 0.01:
					failures.append("substituted-off starter lost minutes")
		if not found_incoming:
			failures.append("incoming substitute was missing from the analysis")
		if not found_starter:
			failures.append("substituted-off starter was dropped from the analysis")

	simulator.reset_match()
	var reset_home: Array = simulator.get_player_analysis(0)
	if reset_home.size() != 11:
		failures.append("reset match left %d players in the analysis" % reset_home.size())
	for entry in reset_home:
		if float(entry.get("seconds", 1.0)) > 0.01:
			failures.append("reset match did not clear minutes played")
			break

	root.remove_child(simulator)
	simulator.free()
	for body in actors:
		root.remove_child(body)
		body.free()
	root.remove_child(ball)
	ball.free()

	return failures


func _test_analysis_screen() -> Array[String]:
	var failures: Array[String] = []
	var simulation := MockSimulation.new()

	var screen = ANALYSIS_SCENE.instantiate()
	root.add_child(screen)
	screen.setup(simulation, "HOME", "AWAY")

	var close_requested := [false]
	screen.closed.connect(func(): close_requested[0] = true)

	var score_label: Label = screen.find_child("AnalysisScoreLabel", true, false)
	var top_name: Label = screen.find_child("TopPerformerName", true, false)
	var top_rating: Label = screen.find_child("TopPerformerRating", true, false)
	var top_line: Label = screen.find_child("TopPerformerLine", true, false)
	var player_list: VBoxContainer = screen.find_child("AnalysisPlayerList", true, false)
	var home_tab: Button = screen.find_child("AnalysisHomeTab", true, false)
	var away_tab: Button = screen.find_child("AnalysisAwayTab", true, false)
	var close_button: Button = screen.find_child("AnalysisCloseButton", true, false)
	var stats_button: Button = screen.find_child("TeamStatsToggleButton", true, false)
	var stats_panel: Control = screen.find_child("TeamStatsPanel", true, false)
	var home_possession: Label = screen.find_child("TeamStatHome_possession", true, false)
	var away_possession: Label = screen.find_child("TeamStatAway_possession", true, false)
	var home_shots: Label = screen.find_child("TeamStatHome_shots", true, false)
	var away_shots: Label = screen.find_child("TeamStatAway_shots", true, false)
	var home_target: Label = screen.find_child("TeamStatHome_shots_on_target", true, false)
	var away_target: Label = screen.find_child("TeamStatAway_shots_on_target", true, false)
	var home_accuracy: Label = screen.find_child("TeamStatHome_pass_accuracy", true, false)
	var away_accuracy: Label = screen.find_child("TeamStatAway_pass_accuracy", true, false)
	var home_xg: Label = screen.find_child("TeamStatHome_xg", true, false)
	var away_xg: Label = screen.find_child("TeamStatAway_xg", true, false)

	if score_label == null or top_name == null or top_rating == null or top_line == null or player_list == null or home_tab == null or away_tab == null or close_button == null or stats_button == null or stats_panel == null or home_possession == null or away_possession == null or home_shots == null or away_shots == null or home_target == null or away_target == null or home_accuracy == null or away_accuracy == null or home_xg == null or away_xg == null:
		failures.append("analysis controls are missing")
		root.remove_child(screen)
		screen.free()
		return failures

	if score_label.text != "2 - 1":
		failures.append("score banner showed %s" % score_label.text)
	if not top_name.text.contains("No. 9"):
		failures.append("top performer name was %s" % top_name.text)
	if top_rating.text != "8.6":
		failures.append("top performer rating was %s" % top_rating.text)
	if top_line.text.is_empty():
		failures.append("top performer stat line was empty")
	if player_list.get_child_count() != 11:
		failures.append("home player list had %d rows instead of 11" % player_list.get_child_count())

	var first_row: Control = player_list.get_child(0)
	var second_row: Control = player_list.get_child(1)
	if not (first_row is PanelContainer):
		failures.append("player row was not a panel")
	else:
		var first_name: Label = first_row.find_child("PlayerRowName", true, false)
		var first_rating: Label = first_row.find_child("PlayerRatingLabel", true, false)
		if first_name == null or first_rating == null:
			failures.append("player row labels are missing")
		else:
			if not first_name.text.begins_with("9"):
				failures.append("top row was not the top rated player: %s" % first_name.text)
			if first_rating.text != "8.6":
				failures.append("top row rating was %s" % first_rating.text)
		if second_row != null and first_row.get_theme_stylebox("panel") == second_row.get_theme_stylebox("panel"):
			failures.append("top performer row was not highlighted")

	away_tab.pressed.emit()
	if player_list.get_child_count() != 11:
		failures.append("away player list had %d rows instead of 11" % player_list.get_child_count())
	if not top_name.text.contains("No. 9"):
		failures.append("away top performer name was %s" % top_name.text)
	if top_rating.text != "7.9":
		failures.append("away top performer rating was %s" % top_rating.text)
	var away_first: Control = player_list.get_child(0)
	if away_first != null:
		var away_first_rating: Label = away_first.find_child("PlayerRatingLabel", true, false)
		if away_first_rating == null or away_first_rating.text != "7.9":
			failures.append("away players were not sorted by rating")
	home_tab.pressed.emit()

	if stats_panel.visible:
		failures.append("team statistics started expanded")
	if home_possession.text != "58%" or away_possession.text != "42%":
		failures.append("team possession was %s / %s" % [home_possession.text, away_possession.text])
	if home_shots.text != "9" or away_shots.text != "6":
		failures.append("team shots were %s / %s" % [home_shots.text, away_shots.text])
	if home_target.text != "4" or away_target.text != "2":
		failures.append("team shots on target were %s / %s" % [home_target.text, away_target.text])
	if home_accuracy.text != "83%" or away_accuracy.text != "76%":
		failures.append("team pass accuracy was %s / %s" % [home_accuracy.text, away_accuracy.text])
	if home_xg.text != "1.85" or away_xg.text != "0.92":
		failures.append("team xG was %s / %s" % [home_xg.text, away_xg.text])

	stats_button.pressed.emit()
	if not stats_panel.visible:
		failures.append("team statistics did not expand")
	stats_button.pressed.emit()
	if stats_panel.visible:
		failures.append("team statistics did not collapse")

	close_button.pressed.emit()
	if not close_requested[0]:
		failures.append("close button did not emit the closed signal")

	root.remove_child(screen)
	screen.free()
	return failures


func _test_hud_launch() -> Array[String]:
	var failures: Array[String] = []
	var simulation := MockSimulation.new()

	var hud = HUD_SCENE.instantiate()
	root.add_child(hud)
	hud.setup(simulation, null)

	var summary_overlay: Control = hud.find_child("FullTimeOverlay", true, false)
	var analysis_button: Button = hud.find_child("FullTimeAnalysisButton", true, false)
	if summary_overlay == null or analysis_button == null:
		failures.append("match analysis button is missing from the full-time summary")
		root.remove_child(hud)
		hud.free()
		return failures

	if not summary_overlay.visible:
		failures.append("full-time summary was not shown for a finished match")
	analysis_button.pressed.emit()
	var screen = hud.find_child("MatchAnalysis", true, false)
	if screen == null:
		failures.append("match analysis screen did not open from the summary")
	else:
		var score_label: Label = screen.find_child("AnalysisScoreLabel", true, false)
		if score_label == null or score_label.text != "2 - 1":
			failures.append("analysis opened with the wrong score")
		var close_button: Button = screen.find_child("AnalysisCloseButton", true, false)
		if close_button != null:
			close_button.pressed.emit()
		if hud.get("_analysis_screen") != null:
			failures.append("closing the analysis screen did not clear it")
	if not summary_overlay.visible:
		failures.append("summary was not restored after closing the analysis")

	root.remove_child(hud)
	hud.free()
	return failures
