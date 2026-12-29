extends SceneTree

const HUD_SCENE = preload("res://scenes/MatchHUD.tscn")


class MockSimulation extends RefCounted:
	signal match_event(event_type: String, team: int, player_number: int, other_number: int)

	var home_score := 0
	var away_score := 0
	var simulation_speed := 1.0
	var match_time := 0.0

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
