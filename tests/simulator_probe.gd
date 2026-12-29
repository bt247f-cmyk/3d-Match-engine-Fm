extends SceneTree

const SIMULATOR_SCRIPT = preload("res://scripts/MatchSimulator.gd")
const MATCH_SEEDS := [1103, 2207, 3301]


func _initialize() -> void:
	var failures: Array[String] = []
	var total_flights := {"pass": 0, "cross": 0, "shot": 0}
	var total_restarts := {"kickoff": 0, "throw_in": 0, "goal_kick": 0, "offside": 0, "keeper_hold": 0}
	var total_goals := 0

	var pause_failures := _test_pause_and_reset()
	for failure in pause_failures:
		failures.append("pause/reset: %s" % failure)
	if pause_failures.is_empty():
		print("SIM_PROBE pause/reset PASS")

	for seed_value in MATCH_SEEDS:
		var result := _run_match(seed_value)
		var match_failures: Array = result["failures"]
		for failure in match_failures:
			failures.append("seed %d: %s" % [seed_value, failure])

		var flights: Dictionary = result["flights"]
		var restarts: Dictionary = result["restarts"]
		for key in total_flights.keys():
			total_flights[key] += int(flights.get(key, 0))
		for key in total_restarts.keys():
			total_restarts[key] += int(restarts.get(key, 0))
		total_goals += int(result["score_home"]) + int(result["score_away"])

		print("SIM_PROBE seed=%d frames=%d clock=%s score=%d-%d moved=%d" % [
			seed_value,
			int(result["frames"]),
			String(result["clock"]),
			int(result["score_home"]),
			int(result["score_away"]),
			int(result["moved"]),
		])
		print("SIM_PROBE seed=%d flights=%s" % [seed_value, str(flights)])
		print("SIM_PROBE seed=%d restarts=%s" % [seed_value, str(restarts)])
		print("SIM_PROBE seed=%d offside_runner_frames=%d" % [seed_value, int(result["offside_runner_frames"])])

	if total_flights["pass"] < 3:
		failures.append("too few passes: %d" % total_flights["pass"])
	if total_flights["shot"] < 3:
		failures.append("too few shots: %d" % total_flights["shot"])
	if total_flights["cross"] < 1:
		failures.append("no lofted crosses were played")
	if total_restarts["throw_in"] < 1:
		failures.append("no throw-in restart occurred")
	if total_restarts["goal_kick"] < 1:
		failures.append("no goal-kick restart occurred")
	if total_restarts["offside"] < 1:
		failures.append("no offside was called")

	print("SIM_PROBE totals flights=%s restarts=%s goals=%d" % [
		str(total_flights),
		str(total_restarts),
		total_goals,
	])

	if failures.is_empty():
		print("SIM_PROBE PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _test_pause_and_reset() -> Array[String]:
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

	simulator.setup(actors, ball, 4242)
	simulator.set_physics_process(false)
	simulator.set_simulation_speed(4.0)

	var initial_positions: Array[Vector3] = []
	for body in actors:
		initial_positions.append(body.position)

	if simulator.get_formation(0) != "4-3-3" or simulator.get_formation(1) != "4-4-2":
		failures.append("default formations were not 4-3-3 vs 4-4-2")
	if simulator.get_pressing_intensity(0) != "balanced" or simulator.get_pressing_intensity(1) != "balanced":
		failures.append("default pressing intensity was not balanced")

	simulator.set_pressing_intensity(0, "low")
	var low_pressers: int = simulator._choose_pressers(0, Vector2.ZERO).size()
	simulator.set_pressing_intensity(0, "high")
	var high_pressers: int = simulator._choose_pressers(0, Vector2.ZERO).size()
	if high_pressers <= low_pressers:
		failures.append("high pressing did not add pressers compared with low pressing")
	simulator.set_pressing_intensity(0, "balanced")

	for frame in range(60):
		simulator._physics_process(1.0 / 60.0)

	simulator.pause_match()
	if not simulator.is_paused:
		failures.append("pause_match did not set paused state")
	var paused_time: float = simulator.match_time
	var paused_positions: Array[Vector3] = []
	for body in actors:
		paused_positions.append(body.position)
	var paused_ball := ball.position

	for frame in range(120):
		simulator._physics_process(1.0 / 60.0)

	if simulator.match_time != paused_time:
		failures.append("clock advanced while paused")
	for index in range(actors.size()):
		if actors[index].position != paused_positions[index]:
			failures.append("player %d moved while paused" % index)
			break
	if ball.position != paused_ball:
		failures.append("ball moved while paused")

	simulator.resume_match()
	if simulator.is_paused:
		failures.append("resume_match did not clear paused state")
	for frame in range(30):
		simulator._physics_process(1.0 / 60.0)
	if simulator.match_time <= paused_time:
		failures.append("clock did not resume after pause")

	simulator.home_score = 2
	simulator.away_score = 1
	simulator.home_shots = 7
	simulator.away_shots = 3
	simulator._possession_time[0] = 6.0
	simulator._possession_time[1] = 4.0
	simulator._goalscorers.append({"team": 0, "number": 9, "minute": 23})

	if simulator.get_shots(0) != 7 or simulator.get_shots(1) != 3:
		failures.append("shot totals getter returned wrong values")
	if simulator.get_possession_percent(0) != 60 or simulator.get_possession_percent(1) != 40:
		failures.append("possession percentages were not 60/40")
	if simulator.get_goalscorers().size() != 1:
		failures.append("goalscorer list getter returned wrong size")

	simulator._passes_attempted[0] = 10
	simulator._passes_completed[0] = 7
	simulator._xg[0] = 1.25
	simulator.home_shots_on_target = 3
	simulator._shot_events.append({"team": 0, "x": 10.0, "z": 2.0, "outcome": "goal"})
	if simulator.get_pass_accuracy(0) != 70:
		failures.append("pass accuracy getter returned wrong value")
	if absf(simulator.get_xg(0) - 1.25) > 0.001:
		failures.append("xg getter returned wrong value")
	if simulator.get_shots_on_target(0) != 3:
		failures.append("shots-on-target getter returned wrong value")
	if simulator.get_shot_events().size() != 1:
		failures.append("shot events getter returned wrong size")

	simulator.set_formation(0, "3-5-2")
	if simulator.get_formation(0) != "3-5-2":
		failures.append("formation setter did not store 3-5-2")
	if absf(float(simulator._agents[1].base_z) + 16.0) > 0.01:
		failures.append("3-5-2 shape was not applied to the players")
	simulator.set_formation(1, "4-2-3-1")
	if simulator.get_formation(1) != "4-2-3-1":
		failures.append("formation setter did not store 4-2-3-1")
	if absf(float(simulator._agents[21].base_z)) > 0.01:
		failures.append("4-2-3-1 shape was not applied to the away players")

	simulator.set_pressing_intensity(1, "high")
	if simulator.get_pressing_intensity(1) != "high":
		failures.append("pressing setter did not store high")

	var outgoing = simulator._agents[9]
	outgoing.fatigue = 0.6
	if int(outgoing.number) != 10:
		failures.append("unexpected starting number for player 9")
	if not simulator.substitute_player(0, 9, 5):
		failures.append("first substitution failed")
	if int(simulator._agents[9].number) != 17:
		failures.append("substitute number was not applied to the on-field player")
	if float(simulator._agents[9].fatigue) > 0.05:
		failures.append("substitute did not enter with reduced fatigue")
	var replaced_label: Node = actors[9].get_node_or_null("NumberLabel")
	if not (replaced_label is Label3D) or String((replaced_label as Label3D).text) != "17":
		failures.append("substitute number label was not updated")
	if simulator.get_substitutions_used(0) != 1:
		failures.append("first substitution was not counted")
	if simulator.get_bench_players(0).size() != 6:
		failures.append("used substitute remained on the bench list")

	if not simulator.substitute_player(0, 8, 4):
		failures.append("second substitution failed")
	if not simulator.substitute_player(0, 7, 3):
		failures.append("third substitution failed")
	if simulator.substitute_player(0, 6, 2):
		failures.append("fourth home substitution was allowed")
	if simulator.get_substitutions_used(0) != 3:
		failures.append("home substitutions were not capped at three")
	if not simulator.substitute_player(1, 19, 0):
		failures.append("away substitution failed")
	if simulator.get_substitutions_used(1) != 1:
		failures.append("away substitution count was not independent")

	simulator.reset_match()
	if simulator.is_paused:
		failures.append("reset_match left match paused")
	if simulator.is_finished:
		failures.append("reset_match left match finished")
	if simulator.home_score != 0 or simulator.away_score != 0:
		failures.append("reset_match did not clear the score")
	if simulator.home_shots != 0 or simulator.away_shots != 0:
		failures.append("reset_match did not clear shots")
	if simulator.match_time != 0.0 or simulator.get_clock_text() != "0:00":
		failures.append("reset_match did not reset the clock")
	if simulator.get_goalscorers().is_empty() == false:
		failures.append("reset_match did not clear goalscorers")
	if simulator.get_possession_percent(0) != 50 or simulator.get_possession_percent(1) != 50:
		failures.append("reset_match did not reset possession")
	if simulator.get_shots_on_target(0) != 0 or simulator.get_shots_on_target(1) != 0:
		failures.append("reset_match did not clear shots on target")
	if simulator.get_pass_accuracy(0) != 0 or simulator.get_pass_accuracy(1) != 0:
		failures.append("reset_match did not reset pass accuracy")
	if absf(simulator.get_xg(0)) > 0.0001 or absf(simulator.get_xg(1)) > 0.0001:
		failures.append("reset_match did not reset xg")
	if not simulator.get_shot_events().is_empty():
		failures.append("reset_match did not clear the shot map events")
	if simulator.get_formation(0) != "4-3-3" or simulator.get_formation(1) != "4-4-2":
		failures.append("reset_match did not restore default formations")
	if simulator.get_pressing_intensity(0) != "balanced" or simulator.get_pressing_intensity(1) != "balanced":
		failures.append("reset_match did not restore default pressing")
	if simulator.get_substitutions_used(0) != 0 or simulator.get_substitutions_used(1) != 0:
		failures.append("reset_match did not clear substitutions")
	if simulator.get_bench_players(0).size() != 7:
		failures.append("reset_match did not restore the bench")
	if int(simulator._agents[9].number) != 10 or float(simulator._agents[9].fatigue) > 0.01:
		failures.append("reset_match did not restore the starting player")
	if not (replaced_label is Label3D) or String((replaced_label as Label3D).text) != "10":
		failures.append("reset_match did not restore the number label")

	var near_initial := 0
	for index in range(actors.size()):
		if actors[index].position.distance_to(initial_positions[index]) < 0.01:
			near_initial += 1
	if near_initial < 21:
		failures.append("only %d players returned to their starting positions" % near_initial)

	root.remove_child(simulator)
	simulator.free()
	for body in actors:
		root.remove_child(body)
		body.free()
	root.remove_child(ball)
	ball.free()

	return failures


func _run_match(seed_value: int) -> Dictionary:
	var failures: Array[String] = []
	var simulator = SIMULATOR_SCRIPT.new()
	root.add_child(simulator)

	var actors: Array = []
	for index in range(22):
		var body := CharacterBody3D.new()
		root.add_child(body)
		actors.append(body)

	var ball := MeshInstance3D.new()
	root.add_child(ball)

	simulator.setup(actors, ball, seed_value)
	simulator.set_physics_process(false)

	simulator.set_simulation_speed(1.0)
	if simulator.simulation_speed != 1.0:
		failures.append("speed 1x was not applied")
	simulator.set_simulation_speed(2.0)
	if simulator.simulation_speed != 2.0:
		failures.append("speed 2x was not applied")
	simulator.set_simulation_speed(4.0)
	if simulator.simulation_speed != 4.0:
		failures.append("speed 4x was not applied")

	var start_positions: Array[Vector3] = []
	for body in actors:
		start_positions.append(body.position)

	var start_ball := ball.position
	var ball_moved := false
	var flights := {"pass": 0, "cross": 0, "shot": 0}
	var restart_counts := {"kickoff": 0, "throw_in": 0, "goal_kick": 0, "offside": 0, "keeper_hold": 0}
	var restart_names := ["none", "kickoff", "throw_in", "goal_kick", "offside", "keeper_hold"]
	var was_flight := false
	var was_restart := false
	var last_restart_kind := 0
	var offside_runner_frames := 0

	var max_frames := 3600
	var frames := 0
	while not simulator.is_finished and frames < max_frames:
		simulator._physics_process(1.0 / 60.0)
		frames += 1

		if ball.position.distance_to(start_ball) > 1.5:
			ball_moved = true

		if simulator._ball_owner >= 0 and not simulator._ball_in_flight and not simulator._restart_active:
			var owner = simulator._agents[simulator._ball_owner]
			if simulator._find_offside_runner(owner) >= 0:
				offside_runner_frames += 1

		if simulator._ball_in_flight and not was_flight:
			var flight_kind: String = simulator._flight_kind
			flights[flight_kind] = flights.get(flight_kind, 0) + 1
		was_flight = simulator._ball_in_flight

		if simulator._restart_active:
			var restart_kind: int = simulator._restart_kind
			if not was_restart or restart_kind != last_restart_kind:
				var restart_name: String = restart_names[restart_kind]
				restart_counts[restart_name] = restart_counts.get(restart_name, 0) + 1
			last_restart_kind = restart_kind
		was_restart = simulator._restart_active

	var moved_players := 0
	for index in range(actors.size()):
		if actors[index].position.distance_to(start_positions[index]) > 1.5:
			moved_players += 1

	if not simulator.is_finished:
		failures.append("match did not reach full time")
	if simulator.get_clock_text() != "90:00":
		failures.append("clock ended at %s instead of 90:00" % simulator.get_clock_text())
	if moved_players < 10:
		failures.append("only %d players moved" % moved_players)
	if not ball_moved:
		failures.append("ball never moved")

	if simulator.get_shots_on_target(0) > simulator.home_shots or simulator.get_shots_on_target(1) > simulator.away_shots:
		failures.append("shots on target exceeded total shots")
	var shot_events: Array = simulator.get_shot_events()
	if shot_events.size() != simulator.home_shots + simulator.away_shots:
		failures.append("shot map events did not match total shots")
	var goal_outcomes_home := 0
	var goal_outcomes_away := 0
	for event in shot_events:
		if not (event is Dictionary):
			failures.append("shot map event was not a dictionary")
			continue
		var event_team := int(event.get("team", -1))
		var event_outcome := String(event.get("outcome", ""))
		if event_team != 0 and event_team != 1:
			failures.append("shot map event had invalid team")
		if event_outcome != "goal" and event_outcome != "save" and event_outcome != "miss":
			failures.append("shot map event had invalid outcome")
		if event_outcome == "goal":
			if event_team == 0:
				goal_outcomes_home += 1
			else:
				goal_outcomes_away += 1
	if goal_outcomes_home < simulator.home_score or goal_outcomes_away < simulator.away_score:
		failures.append("goal shot outcomes were fewer than the final score")
	for team in [0, 1]:
		var accuracy := simulator.get_pass_accuracy(team)
		if accuracy < 0 or accuracy > 100:
			failures.append("pass accuracy was outside 0-100")
		if simulator.get_xg(team) < 0.0:
			failures.append("xg was negative")

	var result := {
		"failures": failures,
		"frames": frames,
		"clock": simulator.get_clock_text(),
		"score_home": simulator.home_score,
		"score_away": simulator.away_score,
		"moved": moved_players,
		"flights": flights,
		"restarts": restart_counts,
		"offside_runner_frames": offside_runner_frames,
	}

	root.remove_child(simulator)
	simulator.free()
	for body in actors:
		root.remove_child(body)
		body.free()
	root.remove_child(ball)
	ball.free()

	return result
