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
	var possession := [50, 50]
	var goalscorers: Array = []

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
