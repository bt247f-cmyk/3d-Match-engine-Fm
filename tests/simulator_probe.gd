extends SceneTree

const SIMULATOR_SCRIPT = preload("res://scripts/MatchSimulator.gd")
const MATCH_SEEDS := [1103, 2207, 3301]


func _initialize() -> void:
	var failures: Array[String] = []
	var total_flights := {"pass": 0, "cross": 0, "shot": 0}
	var total_restarts := {"kickoff": 0, "throw_in": 0, "goal_kick": 0, "offside": 0, "keeper_hold": 0}
	var total_goals := 0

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
