extends SceneTree

const SIMULATOR_SCRIPT = preload("res://scripts/MatchSimulator.gd")


func _initialize() -> void:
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

	simulator.setup(actors, ball)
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

	var max_frames := 3600
	var frames := 0
	while not simulator.is_finished and frames < max_frames:
		simulator._physics_process(1.0 / 60.0)
		frames += 1

		if ball.position.distance_to(start_ball) > 1.5:
			ball_moved = true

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
	if flights.get("pass", 0) < 1:
		failures.append("no passes were played")
	if flights.get("shot", 0) < 1:
		failures.append("no shots were taken")
	if restart_counts.get("kickoff", 0) < 1:
		failures.append("kickoff restart never ran")

	print("SIM_PROBE frames=%d clock=%s score=%d-%d moved=%d" % [
		frames,
		simulator.get_clock_text(),
		simulator.home_score,
		simulator.away_score,
		moved_players,
	])
	print("SIM_PROBE flights=%s" % str(flights))
	print("SIM_PROBE restarts=%s" % str(restart_counts))

	if failures.is_empty():
		print("SIM_PROBE PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
