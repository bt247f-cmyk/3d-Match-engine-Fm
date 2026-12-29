extends SceneTree

const HUD_SCENE = preload("res://scenes/MatchHUD.tscn")


class MockSimulation extends RefCounted:
	signal match_event(event_type: String, team: int, player_number: int, other_number: int)
	signal match_finished()

	var home_score := 0
	var away_score := 0
	var simulation_speed := 1.0
	var match_time := 0.0
	var is_paused := false
	var is_finished := false
	var shots := [0, 0]
	var shots_on_target := [0, 0]
	var pass_accuracy := [0, 0]
	var xg := [0.0, 0.0]
	var shot_events: Array = []
	var possession := [50, 50]
	var goalscorers: Array = []
	var formations := ["4-3-3", "4-4-2"]
	var pressing := ["balanced", "balanced"]
	var subs_used := [0, 0]
	var on_field_players: Array = [[], []]
	var bench_players: Array = [[], []]

	func _init() -> void:
		_setup_mock_squads()

	func _setup_mock_squads() -> void:
		on_field_players = [[], []]
		bench_players = [[], []]
		for team in [0, 1]:
			var team_index := int(team)
			var field_entries: Array = []
			for slot in range(11):
				var role := "GK" if slot == 0 else "MID"
				if slot >= 1 and slot <= 4:
					role = "DEF"
				elif slot >= 8:
					role = "FWD"
				field_entries.append({
					"index": team_index * 11 + slot,
					"number": slot + 1,
					"role": role,
					"fatigue": 0.25,
				})
			on_field_players[team_index] = field_entries
			var bench_entries: Array = []
			for bench_slot in range(7):
				bench_entries.append({
					"bench_index": bench_slot,
					"number": 12 + bench_slot,
					"role": "MID",
					"fatigue": 0.0,
					"used": false,
				})
			bench_players[team_index] = bench_entries

	func get_clock_text() -> String:
		var total := int(floor(match_time))
		return "%d:%02d" % [int(total / 60.0), total % 60]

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
		shot_events.clear()
		possession = [50, 50]
		goalscorers.clear()
		formations = ["4-3-3", "4-4-2"]
		pressing = ["balanced", "balanced"]
		subs_used = [0, 0]
		_setup_mock_squads()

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
		return shot_events.duplicate(true)

	func get_formation(team: int) -> String:
		if team < 0 or team > 1:
			return ""
		return String(formations[team])

	func set_formation(team: int, formation_name: String) -> void:
		if team < 0 or team > 1:
			return
		formations[team] = formation_name

	func get_pressing_intensity(team: int) -> String:
		if team < 0 or team > 1:
			return ""
		return String(pressing[team])

	func set_pressing_intensity(team: int, level: String) -> void:
		if team < 0 or team > 1:
			return
		pressing[team] = level

	func get_substitutions_used(team: int) -> int:
		if team < 0 or team > 1:
			return 0
		return int(subs_used[team])

	func get_max_substitutions() -> int:
		return 3

	func get_on_field_players(team: int) -> Array:
		if team < 0 or team > 1:
			return []
		return on_field_players[team].duplicate(true)

	func get_bench_players(team: int) -> Array:
		var result: Array = []
		if team < 0 or team > 1:
			return result
		for entry in bench_players[team]:
			if bool(entry["used"]):
				continue
			result.append({
				"bench_index": int(entry["bench_index"]),
				"number": int(entry["number"]),
				"role": String(entry["role"]),
				"fatigue": float(entry["fatigue"]),
			})
		return result

	func substitute_player(team: int, out_index: int, bench_index: int) -> bool:
		if team < 0 or team > 1:
			return false
		if int(subs_used[team]) >= 3:
			return false
		var field_entries: Array = on_field_players[team]
		var bench_entries: Array = bench_players[team]
		if bench_index < 0 or bench_index >= bench_entries.size():
			return false
		var incoming: Dictionary = bench_entries[bench_index]
		if bool(incoming["used"]):
			return false
		var found := -1
		for i in range(field_entries.size()):
			if int(field_entries[i]["index"]) == out_index:
				found = i
				break
		if found < 0:
			return false
		var outgoing: Dictionary = field_entries[found]
		outgoing["number"] = int(incoming["number"])
		outgoing["role"] = String(incoming["role"])
		outgoing["fatigue"] = float(incoming["fatigue"])
		field_entries[found] = outgoing
		incoming["used"] = true
		bench_entries[bench_index] = incoming
		subs_used[team] = int(subs_used[team]) + 1
		return true


class MockCamera extends RefCounted:
	signal preset_changed(preset_name: String)

	var current_preset := "tv"

	func apply_preset(preset_id: String) -> void:
		current_preset = preset_id
		preset_changed.emit(preset_id)


func _initialize() -> void:
	var failures: Array[String] = []
	var simulation := MockSimulation.new()
	var camera := MockCamera.new()

	var hud = HUD_SCENE.instantiate()
	root.add_child(hud)
	hud.setup(simulation, camera)

	var score_label: Label = hud.find_child("ScoreLabel", true, false)
	var timer_label: Label = hud.find_child("TimerLabel", true, false)
	var latest_label: Label = hud.find_child("LatestCommentary", true, false)
	var previous_label: Label = hud.find_child("PreviousCommentary", true, false)

	if score_label == null or timer_label == null or latest_label == null or previous_label == null:
		failures.append("HUD labels are missing")
	else:
		if score_label.text != "0 - 0":
			failures.append("initial score was %s" % score_label.text)
		if timer_label.text != "0:00":
			failures.append("initial timer was %s" % timer_label.text)

		simulation.home_score = 2
		simulation.away_score = 1
		simulation.match_time = 754.0
		hud._process(1.0 / 60.0)
		if score_label.text != "2 - 1":
			failures.append("score did not update: %s" % score_label.text)
		if timer_label.text != "12:34":
			failures.append("timer did not update: %s" % timer_label.text)

		var speed_2x: Button = hud.find_child("Speed2xButton", true, false)
		var speed_4x: Button = hud.find_child("Speed4xButton", true, false)
		var speed_1x: Button = hud.find_child("Speed1xButton", true, false)
		if speed_1x == null or speed_2x == null or speed_4x == null:
			failures.append("speed buttons are missing")
		else:
			speed_2x.pressed.emit()
			if simulation.simulation_speed != 2.0:
				failures.append("2x button set speed to %s" % str(simulation.simulation_speed))
			speed_4x.pressed.emit()
			if simulation.simulation_speed != 4.0:
				failures.append("4x button set speed to %s" % str(simulation.simulation_speed))
			speed_1x.pressed.emit()
			if simulation.simulation_speed != 1.0:
				failures.append("1x button set speed to %s" % str(simulation.simulation_speed))

		var top_down_button: Button = hud.find_child("TopDownButton", true, false)
		var tv_button: Button = hud.find_child("TVBroadcastButton", true, false)
		var behind_button: Button = hud.find_child("BehindGoalButton", true, false)
		if top_down_button == null or tv_button == null or behind_button == null:
			failures.append("camera buttons are missing")
		else:
			top_down_button.pressed.emit()
			if camera.current_preset != "topdown":
				failures.append("top-down camera button did not switch preset")
			behind_button.pressed.emit()
			if camera.current_preset != "behind":
				failures.append("behind-goal camera button did not switch preset")
			tv_button.pressed.emit()
			if camera.current_preset != "tv":
				failures.append("TV camera button did not switch preset")

		simulation.match_event.emit("pass", 0, 8, 10)
		if latest_label.text != "HOME No. 8 passes to No. 10.":
			failures.append("pass commentary was %s" % latest_label.text)

		simulation.match_event.emit("tackle", 1, 4, 9)
		if latest_label.text != "AWAY No. 4 tackles HOME No. 9.":
			failures.append("tackle commentary was %s" % latest_label.text)
		if previous_label.text != "HOME No. 8 passes to No. 10.":
			failures.append("previous commentary was %s" % previous_label.text)

		simulation.match_event.emit("cross", 0, 7, 0)
		if latest_label.text != "HOME No. 7 swings in a cross.":
			failures.append("cross commentary was %s" % latest_label.text)

		simulation.match_event.emit("shot", 1, 10, 0)
		if latest_label.text != "AWAY No. 10 lets fly!":
			failures.append("shot commentary was %s" % latest_label.text)

		simulation.match_event.emit("save", 0, 1, 10)
		if latest_label.text != "Save by HOME No. 1!":
			failures.append("save commentary was %s" % latest_label.text)

		simulation.match_event.emit("goal", 0, 9, 0)
		if latest_label.text != "GOAL! HOME No. 9 scores!":
			failures.append("goal commentary was %s" % latest_label.text)
		if previous_label.text != "Save by HOME No. 1!":
			failures.append("previous commentary after goal was %s" % previous_label.text)

		var pause_button: Button = hud.find_child("PauseButton", true, false)
		var pause_overlay: Control = hud.find_child("PauseOverlay", true, false)
		var resume_button: Button = hud.find_child("PauseResumeButton", true, false)
		var pause_restart_button: Button = hud.find_child("PauseRestartButton", true, false)
		if pause_button == null or pause_overlay == null or resume_button == null or pause_restart_button == null:
			failures.append("pause controls are missing")
		else:
			pause_button.pressed.emit()
			if not simulation.is_paused:
				failures.append("pause button did not pause the simulation")
			if not pause_overlay.visible:
				failures.append("pause overlay did not appear")
			if pause_button.text != "Resume":
				failures.append("pause button label was %s while paused" % pause_button.text)

			resume_button.pressed.emit()
			if simulation.is_paused:
				failures.append("resume button did not resume the simulation")
			if pause_overlay.visible:
				failures.append("pause overlay did not hide after resuming")
			if pause_button.text != "Pause":
				failures.append("pause button label was %s after resuming" % pause_button.text)

			pause_button.pressed.emit()
			simulation.home_score = 4
			pause_restart_button.pressed.emit()
			if simulation.is_paused:
				failures.append("restart from pause left the simulation paused")
			if pause_overlay.visible:
				failures.append("pause overlay stayed visible after restart")
			if score_label.text != "0 - 0":
				failures.append("restart did not clear the live score: %s" % score_label.text)
			if latest_label.text != "Kick-off!":
				failures.append("restart did not reset commentary: %s" % latest_label.text)

		simulation.home_score = 3
		simulation.away_score = 2
		simulation.match_time = 5400.0
		simulation.is_finished = true
		simulation.shots = [8, 6]
		simulation.possession = [57, 43]
		simulation.goalscorers = [
			{"team": 0, "number": 9, "minute": 12},
			{"team": 1, "number": 7, "minute": 30},
			{"team": 0, "number": 10, "minute": 55},
			{"team": 1, "number": 11, "minute": 80},
		]
		simulation.match_finished.emit()

		var summary_overlay: Control = hud.find_child("FullTimeOverlay", true, false)
		var summary_score: Label = hud.find_child("FullTimeScoreLabel", true, false)
		var home_possession: Label = hud.find_child("FullTimeHomePossession", true, false)
		var away_possession: Label = hud.find_child("FullTimeAwayPossession", true, false)
		var home_shots: Label = hud.find_child("FullTimeHomeShots", true, false)
		var away_shots: Label = hud.find_child("FullTimeAwayShots", true, false)
		var home_scorers: Label = hud.find_child("FullTimeHomeScorers", true, false)
		var away_scorers: Label = hud.find_child("FullTimeAwayScorers", true, false)
		var full_restart: Button = hud.find_child("FullTimeRestartButton", true, false)

		if summary_overlay == null or summary_score == null or home_possession == null or away_possession == null or home_shots == null or away_shots == null or home_scorers == null or away_scorers == null or full_restart == null:
			failures.append("full-time summary controls are missing")
		else:
			if not summary_overlay.visible:
				failures.append("full-time summary did not appear")
			if summary_score.text != "3 - 2":
				failures.append("summary score was %s" % summary_score.text)
			if home_possession.text != "57%" or away_possession.text != "43%":
				failures.append("summary possession was %s / %s" % [home_possession.text, away_possession.text])
			if home_shots.text != "8" or away_shots.text != "6":
				failures.append("summary shots were %s / %s" % [home_shots.text, away_shots.text])
			if home_scorers.text != "HOME: No. 9 12', No. 10 55'":
				failures.append("home scorers summary was %s" % home_scorers.text)
			if away_scorers.text != "AWAY: No. 7 30', No. 11 80'":
				failures.append("away scorers summary was %s" % away_scorers.text)

			full_restart.pressed.emit()
			if simulation.is_finished:
				failures.append("full-time restart did not clear finished state")
			if summary_overlay.visible:
				failures.append("full-time summary stayed visible after restart")
			if score_label.text != "0 - 0":
				failures.append("full-time restart did not clear the score: %s" % score_label.text)
			if timer_label.text != "0:00":
				failures.append("full-time restart did not reset the timer: %s" % timer_label.text)
			if latest_label.text != "Kick-off!":
				failures.append("full-time restart did not reset commentary: %s" % latest_label.text)

		var stats_button: Button = hud.find_child("StatsButton", true, false)
		var stats_overlay: Control = hud.find_child("StatsOverlay", true, false)
		var stats_close: Button = hud.find_child("StatsCloseButton", true, false)
		var stats_home_possession: Label = hud.find_child("StatsHomePossession", true, false)
		var stats_away_possession: Label = hud.find_child("StatsAwayPossession", true, false)
		var stats_home_shots: Label = hud.find_child("StatsHomeShots", true, false)
		var stats_away_shots: Label = hud.find_child("StatsAwayShots", true, false)
		var stats_home_on_target: Label = hud.find_child("StatsHomeShotsOnTarget", true, false)
		var stats_away_on_target: Label = hud.find_child("StatsAwayShotsOnTarget", true, false)
		var stats_home_accuracy: Label = hud.find_child("StatsHomePassAccuracy", true, false)
		var stats_away_accuracy: Label = hud.find_child("StatsAwayPassAccuracy", true, false)
		var stats_home_xg: Label = hud.find_child("StatsHomeXg", true, false)
		var stats_away_xg: Label = hud.find_child("StatsAwayXg", true, false)
		var shot_map = hud.find_child("ShotMapView", true, false)

		if stats_button == null or stats_overlay == null or stats_close == null or stats_home_possession == null or stats_away_possession == null or stats_home_shots == null or stats_away_shots == null or stats_home_on_target == null or stats_away_on_target == null or stats_home_accuracy == null or stats_away_accuracy == null or stats_home_xg == null or stats_away_xg == null or shot_map == null:
			failures.append("statistics panel controls are missing")
		else:
			simulation.possession = [58, 42]
			simulation.shots = [8, 5]
			simulation.shots_on_target = [4, 2]
			simulation.pass_accuracy = [83, 76]
			simulation.xg = [1.85, 0.92]
			simulation.shot_events = [
				{"team": 0, "x": 10.0, "z": 2.0, "outcome": "goal"},
				{"team": 0, "x": 20.0, "z": -5.0, "outcome": "save"},
				{"team": 1, "x": -15.0, "z": 3.0, "outcome": "miss"},
				{"team": 0, "x": 5.0, "z": 0.0, "outcome": "miss"},
			]

			if stats_overlay.visible:
				failures.append("statistics panel started expanded")
			stats_button.pressed.emit()
			if not stats_overlay.visible:
				failures.append("statistics panel did not expand")
			if stats_button.text != "Hide":
				failures.append("stats button label was %s while expanded" % stats_button.text)
			if stats_home_possession.text != "58%" or stats_away_possession.text != "42%":
				failures.append("stats possession was %s / %s" % [stats_home_possession.text, stats_away_possession.text])
			if stats_home_shots.text != "8" or stats_away_shots.text != "5":
				failures.append("stats shots were %s / %s" % [stats_home_shots.text, stats_away_shots.text])
			if stats_home_on_target.text != "4" or stats_away_on_target.text != "2":
				failures.append("stats shots on target were %s / %s" % [stats_home_on_target.text, stats_away_on_target.text])
			if stats_home_accuracy.text != "83%" or stats_away_accuracy.text != "76%":
				failures.append("stats pass accuracy was %s / %s" % [stats_home_accuracy.text, stats_away_accuracy.text])
			if stats_home_xg.text != "1.85" or stats_away_xg.text != "0.92":
				failures.append("stats xG was %s / %s" % [stats_home_xg.text, stats_away_xg.text])
			if not shot_map.has_method("get_shot_count") or int(shot_map.get_shot_count()) != 4:
				failures.append("shot map did not receive every attempt")

			simulation.shots = [9, 5]
			simulation.xg = [2.01, 0.92]
			hud._process(0.25)
			if stats_home_shots.text != "9" or stats_home_xg.text != "2.01":
				failures.append("statistics panel did not update live")

			stats_button.pressed.emit()
			if stats_overlay.visible:
				failures.append("stats button did not collapse the panel")
			if stats_button.text != "Stats":
				failures.append("stats button label was %s after collapsing" % stats_button.text)
			stats_button.pressed.emit()
			stats_close.pressed.emit()
			if stats_overlay.visible:
				failures.append("stats close button did not collapse the panel")
			if stats_button.text != "Stats":
				failures.append("stats button label was %s after close" % stats_button.text)

		var pause_tactics_button: Button = hud.find_child("PauseTacticsButton", true, false)
		var pause_panel_overlay: Control = hud.find_child("PauseOverlay", true, false)
		var tactics_overlay: Control = hud.find_child("TacticsOverlay", true, false)
		var tactics_back: Button = hud.find_child("TacticsBackButton", true, false)
		var home_tab: Button = hud.find_child("TacticsHomeTab", true, false)
		var away_tab: Button = hud.find_child("TacticsAwayTab", true, false)
		var formation_352: Button = hud.find_child("Formation3_5_2Button", true, false)
		var formation_4231: Button = hud.find_child("Formation4_2_3_1Button", true, false)
		var pressing_high: Button = hud.find_child("PressingHighButton", true, false)
		var pressing_low: Button = hud.find_child("PressingLowButton", true, false)
		var out_option: OptionButton = hud.find_child("TacticsOutOption", true, false)
		var in_option: OptionButton = hud.find_child("TacticsInOption", true, false)
		var substitute_button: Button = hud.find_child("TacticsSubstituteButton", true, false)
		var subs_label: Label = hud.find_child("TacticsSubstitutionsLabel", true, false)
		var tactics_message: Label = hud.find_child("TacticsMessage", true, false)
		var live_pause_button: Button = hud.find_child("PauseButton", true, false)
		var overlay_resume: Button = hud.find_child("PauseResumeButton", true, false)

		if pause_tactics_button == null or pause_panel_overlay == null or tactics_overlay == null or tactics_back == null or home_tab == null or away_tab == null or formation_352 == null or formation_4231 == null or pressing_high == null or pressing_low == null or out_option == null or in_option == null or substitute_button == null or subs_label == null or tactics_message == null or live_pause_button == null or overlay_resume == null:
			failures.append("tactics controls are missing")
		else:
			live_pause_button.pressed.emit()
			if not simulation.is_paused:
				failures.append("pause button did not pause before opening tactics")
			pause_tactics_button.pressed.emit()
			if pause_panel_overlay.visible:
				failures.append("pause menu stayed visible while tactics panel was open")
			if not tactics_overlay.visible:
				failures.append("tactics panel did not open from the pause menu")

			away_tab.pressed.emit()
			formation_352.pressed.emit()
			if String(simulation.formations[1]) != "3-5-2":
				failures.append("away formation did not switch to 3-5-2")
			pressing_high.pressed.emit()
			if String(simulation.pressing[1]) != "high":
				failures.append("away pressing was not set to high")
			home_tab.pressed.emit()
			formation_4231.pressed.emit()
			if String(simulation.formations[0]) != "4-2-3-1":
				failures.append("home formation did not switch to 4-2-3-1")
			pressing_low.pressed.emit()
			if String(simulation.pressing[0]) != "low":
				failures.append("home pressing was not set to low")

			substitute_button.pressed.emit()
			substitute_button.pressed.emit()
			substitute_button.pressed.emit()
			if int(simulation.subs_used[0]) != 3:
				failures.append("home substitutions were not capped at three")
			if not substitute_button.disabled or not out_option.disabled or not in_option.disabled:
				failures.append("substitution controls were not disabled after three substitutions")
			if subs_label.text != "SUBSTITUTIONS 3/3":
				failures.append("substitution counter was %s" % subs_label.text)
			if tactics_message.text != "Substitution made. All 3 substitutions used.":
				failures.append("substitution feedback was %s" % tactics_message.text)
			if int(simulation.on_field_players[0][0]["number"]) != 14:
				failures.append("substitute did not replace the on-field player")
			if simulation.get_bench_players(0).size() != 4:
				failures.append("used substitutes were not removed from the bench list")

			away_tab.pressed.emit()
			if subs_label.text != "SUBSTITUTIONS 0/3":
				failures.append("away substitution counter was %s" % subs_label.text)
			if substitute_button.disabled:
				failures.append("away substitution controls were disabled too early")
			substitute_button.pressed.emit()
			if int(simulation.subs_used[1]) != 1:
				failures.append("away substitution did not count")
			if subs_label.text != "SUBSTITUTIONS 1/3":
				failures.append("away substitution counter was %s" % subs_label.text)

			tactics_back.pressed.emit()
			if tactics_overlay.visible:
				failures.append("tactics panel did not close with Back")
			if not pause_panel_overlay.visible:
				failures.append("pause menu did not return after closing tactics")
			overlay_resume.pressed.emit()
			if simulation.is_paused:
				failures.append("resume from the pause menu did not resume the match")
			if pause_panel_overlay.visible or tactics_overlay.visible:
				failures.append("pause overlays stayed visible after resuming")

	print("HUD_PROBE score=%s timer=%s latest=%s" % [
		score_label.text if score_label != null else "missing",
		timer_label.text if timer_label != null else "missing",
		latest_label.text if latest_label != null else "missing",
	])

	if failures.is_empty():
		print("HUD_PROBE PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
