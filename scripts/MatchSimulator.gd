extends Node

signal goal_scored(team: int)
signal match_finished()
signal match_event(event_type: String, team: int, player_number: int, other_number: int)

enum AIState { SUPPORT, PRESS, DRIBBLE, PASS, SHOOT, GOALKEEPER_SAVE }
enum RestartKind { NONE, KICKOFF, THROW_IN, GOAL_KICK, OFFSIDE, KEEPER_HOLD }

const TICK_SECONDS := 1.0 / 60.0
const MATCH_CLOCK_RATE := 30.0
const MATCH_DURATION := 5400.0
const MAX_TICKS_PER_FRAME := 12

const HALF_LENGTH := 52.5
const HALF_WIDTH := 34.0
const GOAL_HALF_WIDTH := 3.66
const GOAL_HEIGHT := 2.44
const SIX_YARD_DEPTH := 5.5
const BALL_RADIUS := 0.22
const PLAYER_SEPARATION := 1.15
const MAX_SUBSTITUTIONS := 3
const FATIGUE_BASE_RATE := 0.0015
const FATIGUE_SPRINT_RATE := 0.0045
const FATIGUE_SPEED_PENALTY := 0.22

const FORMATION_NAMES := ["4-3-3", "4-4-2", "3-5-2", "4-2-3-1"]
const DEFAULT_FORMATIONS := ["4-3-3", "4-4-2"]
const PRESSING_NAMES := ["low", "balanced", "high"]

var home_score := 0
var away_score := 0
var match_time := 0.0
var match_duration := MATCH_DURATION
var simulation_speed := 1.0
var is_paused := false
var is_finished := false
var home_shots := 0
var away_shots := 0
var home_shots_on_target := 0
var away_shots_on_target := 0

var _initialized := false
var _agents: Array = []
var _possession_time := [0.0, 0.0]
var _goalscorers: Array = []
var _passes_attempted := [0, 0]
var _passes_completed := [0, 0]
var _xg := [0.0, 0.0]
var _shot_events: Array = []
var _team_formations: Array[String] = ["4-3-3", "4-4-2"]
var _team_pressing: Array[String] = ["balanced", "balanced"]
var _initial_formations: Array[String] = ["4-3-3", "4-4-2"]
var _initial_pressing: Array[String] = ["balanced", "balanced"]
var _substitutions_used := [0, 0]
var _bench: Array = [[], []]
var _starting_lineups: Array = [[], []]
var _player_stats := {}
var _football
var _rng := RandomNumberGenerator.new()
var _accumulator := 0.0
var _tackle_cooldown := 0.0
var _flight_kicker_key := ""

var _ball_pos := Vector2.ZERO
var _ball_altitude := BALL_RADIUS
var _ball_owner := -1
var _ball_possession_team := -1
var _ball_in_flight := false

var _flight_kind := ""
var _flight_outcome := ""
var _flight_from := Vector2.ZERO
var _flight_to := Vector2.ZERO
var _flight_start_height := BALL_RADIUS
var _flight_target_height := BALL_RADIUS
var _flight_arc := 0.0
var _flight_curve := 0.0
var _flight_elapsed := 0.0
var _flight_duration := 1.0
var _flight_receiver := -1
var _flight_kicker := -1
var _flight_team := -1
var _flight_offside := false

var _restart_active := false
var _restart_kind := RestartKind.NONE
var _restart_team := -1
var _restart_timer := 0.0
var _restart_spot := Vector2.ZERO
var _restart_holder := -1
var _restart_holder_spot := Vector2.ZERO


class Agent:
	var index := -1
	var node: CharacterBody3D
	var team := 0
	var number := 0
	var role := "MID"
	var base_x := 0.0
	var base_z := 0.0
	var pace := 0.6
	var passing := 0.6
	var finishing := 0.5
	var positioning := 0.6
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var target := Vector2.ZERO
	var state := 0
	var state_timer := 0.0
	var decision_timer := 0.0
	var is_gk := false
	var fatigue := 0.0
	var stats_key := ""


func _ready() -> void:
	if not _initialized:
		set_physics_process(false)


func setup(
	player_nodes: Array,
	ball_node,
	rng_seed: int = -1,
	home_formation: String = "4-3-3",
	away_formation: String = "4-4-2",
	home_pressing: String = "balanced",
	away_pressing: String = "balanced",
	duration_seconds: float = 5400.0,
	initial_speed: float = 1.0
) -> void:
	_football = ball_node
	_agents.clear()
	_starting_lineups = [[], []]
	_bench = [[], []]

	_team_formations[0] = home_formation if FORMATION_NAMES.has(home_formation) else String(DEFAULT_FORMATIONS[0])
	_team_formations[1] = away_formation if FORMATION_NAMES.has(away_formation) else String(DEFAULT_FORMATIONS[1])
	_team_pressing[0] = home_pressing if PRESSING_NAMES.has(home_pressing) else "balanced"
	_team_pressing[1] = away_pressing if PRESSING_NAMES.has(away_pressing) else "balanced"
	_initial_formations[0] = _team_formations[0]
	_initial_formations[1] = _team_formations[1]
	_initial_pressing[0] = _team_pressing[0]
	_initial_pressing[1] = _team_pressing[1]
	_substitutions_used[0] = 0
	_substitutions_used[1] = 0
	match_duration = clampf(duration_seconds, 60.0, 7200.0)
	set_simulation_speed(initial_speed)

	if rng_seed >= 0:
		_rng.seed = rng_seed
	else:
		_rng.randomize()

	if _football != null:
		_football.set_physics_process(false)

	var home_slots := _formation_slots(_team_formations[0])
	var away_slots := _formation_slots(_team_formations[1])
	var count := mini(player_nodes.size(), 22)

	for index in range(count):
		var team := 0 if index < 11 else 1
		var slot_index := index % 11
		var slots: Array = home_slots if team == 0 else away_slots
		var slot: Dictionary = slots[slot_index]

		var agent := Agent.new()
		agent.index = index
		agent.node = player_nodes[index]
		agent.team = team
		agent.number = slot_index + 1
		agent.role = String(slot["role"])
		agent.base_x = float(slot["x"])
		agent.base_z = float(slot["z"])
		agent.is_gk = agent.role == "GK"
		_assign_attributes(agent)
		agent.pos = Vector2(agent.base_x * _attack_dir(team), agent.base_z)
		agent.target = agent.pos
		agent.node.position = Vector3(agent.pos.x, 0.0, agent.pos.y)
		agent.node.rotation.y = PI * 0.5 if team == 0 else -PI * 0.5
		_agents.append(agent)
		_starting_lineups[team].append({
			"number": agent.number,
			"role": agent.role,
			"pace": agent.pace,
			"passing": agent.passing,
			"finishing": agent.finishing,
			"positioning": agent.positioning,
		})

	_build_bench()
	_reset_match_state()
	_initialized = true
	_start_restart(RestartKind.KICKOFF, 0, Vector2.ZERO, 1.2)
	_push_ball_visual()
	set_physics_process(true)


func _home_slots() -> Array:
	return [
		{"role": "GK", "x": -49.0, "z": 0.0},
		{"role": "DEF", "x": -32.0, "z": -24.0},
		{"role": "DEF", "x": -33.0, "z": -8.0},
		{"role": "DEF", "x": -33.0, "z": 8.0},
		{"role": "DEF", "x": -32.0, "z": 24.0},
		{"role": "MID", "x": -18.0, "z": -14.0},
		{"role": "MID", "x": -21.0, "z": 0.0},
		{"role": "MID", "x": -18.0, "z": 14.0},
		{"role": "FWD", "x": -7.0, "z": -21.0},
		{"role": "FWD", "x": -7.0, "z": 0.0},
		{"role": "FWD", "x": -7.0, "z": 21.0},
	]


func _away_slots() -> Array:
	return [
		{"role": "GK", "x": -49.0, "z": 0.0},
		{"role": "DEF", "x": -32.0, "z": 24.0},
		{"role": "DEF", "x": -33.0, "z": 8.0},
		{"role": "DEF", "x": -33.0, "z": -8.0},
		{"role": "DEF", "x": -32.0, "z": -24.0},
		{"role": "MID", "x": -18.0, "z": 24.0},
		{"role": "MID", "x": -19.0, "z": 8.0},
		{"role": "MID", "x": -19.0, "z": -8.0},
		{"role": "MID", "x": -18.0, "z": -24.0},
		{"role": "FWD", "x": -6.5, "z": -10.0},
		{"role": "FWD", "x": -6.5, "z": 10.0},
	]


func _formation_slots(formation_name: String) -> Array:
	match formation_name:
		"4-4-2":
			return _away_slots()
		"3-5-2":
			return _three_five_two_slots()
		"4-2-3-1":
			return _four_two_three_one_slots()
		_:
			return _home_slots()


func _three_five_two_slots() -> Array:
	return [
		{"role": "GK", "x": -49.0, "z": 0.0},
		{"role": "DEF", "x": -33.0, "z": -16.0},
		{"role": "DEF", "x": -35.0, "z": 0.0},
		{"role": "DEF", "x": -33.0, "z": 16.0},
		{"role": "MID", "x": -19.0, "z": -25.0},
		{"role": "MID", "x": -17.0, "z": -12.0},
		{"role": "MID", "x": -20.0, "z": 0.0},
		{"role": "MID", "x": -17.0, "z": 12.0},
		{"role": "MID", "x": -19.0, "z": 25.0},
		{"role": "FWD", "x": -6.0, "z": -9.0},
		{"role": "FWD", "x": -6.0, "z": 9.0},
	]


func _four_two_three_one_slots() -> Array:
	return [
		{"role": "GK", "x": -49.0, "z": 0.0},
		{"role": "DEF", "x": -32.0, "z": -24.0},
		{"role": "DEF", "x": -33.0, "z": -8.0},
		{"role": "DEF", "x": -33.0, "z": 8.0},
		{"role": "DEF", "x": -32.0, "z": 24.0},
		{"role": "MID", "x": -22.0, "z": -9.0},
		{"role": "MID", "x": -22.0, "z": 9.0},
		{"role": "MID", "x": -9.0, "z": -20.0},
		{"role": "MID", "x": -9.0, "z": 0.0},
		{"role": "MID", "x": -9.0, "z": 20.0},
		{"role": "FWD", "x": -5.0, "z": 0.0},
	]


func _role_attribute_bases(role: String) -> Dictionary:
	match role:
		"GK":
			return {"pace": 0.55, "passing": 0.68, "finishing": 0.25, "positioning": 0.86}
		"DEF":
			return {"pace": 0.68, "passing": 0.66, "finishing": 0.38, "positioning": 0.80}
		"MID":
			return {"pace": 0.72, "passing": 0.82, "finishing": 0.60, "positioning": 0.72}
		_:
			return {"pace": 0.82, "passing": 0.68, "finishing": 0.84, "positioning": 0.68}


func _assign_attributes(agent: Agent) -> void:
	var base := _role_attribute_bases(agent.role)
	agent.pace = clampf(float(base["pace"]) + _rng.randf_range(-0.09, 0.09), 0.35, 0.96)
	agent.passing = clampf(float(base["passing"]) + _rng.randf_range(-0.09, 0.09), 0.35, 0.96)
	agent.finishing = clampf(float(base["finishing"]) + _rng.randf_range(-0.09, 0.09), 0.20, 0.96)
	agent.positioning = clampf(float(base["positioning"]) + _rng.randf_range(-0.08, 0.08), 0.35, 0.96)
	agent.fatigue = 0.0


func _build_bench() -> void:
	_bench = [[], []]
	var bench_roles := ["GK", "DEF", "DEF", "MID", "MID", "FWD", "FWD"]
	for team in [0, 1]:
		var team_bench: Array = []
		for index in range(bench_roles.size()):
			team_bench.append(_make_bench_player(12 + index, String(bench_roles[index])))
		_bench[team] = team_bench


func _make_bench_player(number: int, role: String) -> Dictionary:
	var base := _role_attribute_bases(role)
	var tweak := (float((number * 17) % 7) - 3.0) * 0.015
	return {
		"number": number,
		"role": role,
		"pace": clampf(float(base["pace"]) + tweak, 0.35, 0.96),
		"passing": clampf(float(base["passing"]) - tweak * 0.5, 0.35, 0.96),
		"finishing": clampf(float(base["finishing"]) + tweak * 0.8, 0.20, 0.96),
		"positioning": clampf(float(base["positioning"]) - tweak * 0.6, 0.35, 0.96),
		"fatigue": 0.0,
		"used": false,
	}


func _reset_match_state() -> void:
	home_score = 0
	away_score = 0
	home_shots = 0
	away_shots = 0
	home_shots_on_target = 0
	away_shots_on_target = 0
	match_time = 0.0
	is_paused = false
	is_finished = false
	_accumulator = 0.0
	_tackle_cooldown = 0.0
	_possession_time[0] = 0.0
	_possession_time[1] = 0.0
	_goalscorers.clear()
	_passes_attempted[0] = 0
	_passes_attempted[1] = 0
	_passes_completed[0] = 0
	_passes_completed[1] = 0
	_xg[0] = 0.0
	_xg[1] = 0.0
	_shot_events.clear()
	_substitutions_used[0] = 0
	_substitutions_used[1] = 0
	_player_stats.clear()

	_ball_pos = Vector2.ZERO
	_ball_altitude = BALL_RADIUS
	_ball_owner = -1
	_ball_possession_team = -1
	_ball_in_flight = false
	_restart_active = false
	_restart_kind = RestartKind.NONE
	_restart_team = -1
	_restart_timer = 0.0
	_restart_holder = -1
	_clear_flight()

	for i in range(_agents.size()):
		var agent: Agent = _agents[i]
		agent.vel = Vector2.ZERO
		agent.target = agent.pos
		agent.state = AIState.GOALKEEPER_SAVE if agent.is_gk else AIState.SUPPORT
		agent.state_timer = 0.0
		agent.decision_timer = 0.0
		agent.fatigue = 0.0

	_init_player_stats()


func _init_player_stats() -> void:
	_player_stats.clear()
	_flight_kicker_key = ""
	for i in range(_agents.size()):
		var agent: Agent = _agents[i]
		var slot_index := agent.index % 11
		var starters: Array = _starting_lineups[agent.team]
		if slot_index >= starters.size():
			agent.stats_key = ""
			continue
		var starter: Dictionary = starters[slot_index]
		var key := _starter_stats_key(agent.team, slot_index)
		agent.stats_key = key
		_player_stats[key] = _make_player_stat(
			key,
			agent.team,
			int(starter["number"]),
			String(starter.get("role", agent.role))
		)


func _starter_stats_key(team: int, slot_index: int) -> String:
	return "S%d_%d" % [team, slot_index]


func _make_player_stat(key: String, team: int, number: int, role: String) -> Dictionary:
	return {
		"key": key,
		"team": team,
		"number": number,
		"role": role,
		"seconds": 0.0,
		"touches": 0,
		"passes_attempted": 0,
		"passes_completed": 0,
		"shots": 0,
		"shots_on_target": 0,
		"tackles": 0,
		"goals": 0,
		"saves": 0,
	}


func _stat_for_agent(agent: Agent) -> Dictionary:
	if agent == null:
		return {}
	var key := agent.stats_key
	if key.is_empty() or not _player_stats.has(key):
		return {}
	return _player_stats[key]


func _stat_for_key(key: String) -> Dictionary:
	if key.is_empty() or not _player_stats.has(key):
		return {}
	return _player_stats[key]


func _clear_flight() -> void:
	_ball_in_flight = false
	_flight_kind = ""
	_flight_outcome = ""
	_flight_from = Vector2.ZERO
	_flight_to = Vector2.ZERO
	_flight_start_height = BALL_RADIUS
	_flight_target_height = BALL_RADIUS
	_flight_arc = 0.0
	_flight_curve = 0.0
	_flight_elapsed = 0.0
	_flight_duration = 1.0
	_flight_receiver = -1
	_flight_kicker = -1
	_flight_team = -1
	_flight_offside = false
	_flight_kicker_key = ""


func set_simulation_speed(speed: float) -> void:
	if speed <= 1.5:
		simulation_speed = 1.0
	elif speed <= 3.0:
		simulation_speed = 2.0
	else:
		simulation_speed = 4.0


func get_clock_text() -> String:
	var total := int(floor(match_time))
	var minutes := int(total / 60.0)
	var seconds := total % 60
	return "%d:%02d" % [minutes, seconds]


func pause_match() -> void:
	if not _initialized or is_finished:
		return
	is_paused = true


func resume_match() -> void:
	is_paused = false


func reset_match() -> void:
	if not _initialized or _agents.is_empty():
		return
	_reset_match_state()
	_reset_tactics_and_squads()
	for i in range(_agents.size()):
		var agent: Agent = _agents[i]
		agent.pos = Vector2(agent.base_x * _attack_dir(agent.team), agent.base_z)
		agent.vel = Vector2.ZERO
		agent.target = agent.pos
		agent.node.position = Vector3(agent.pos.x, 0.0, agent.pos.y)
		agent.node.rotation.y = PI * 0.5 if agent.team == 0 else -PI * 0.5
	_start_restart(RestartKind.KICKOFF, 0, Vector2.ZERO, 1.2)
	_push_ball_visual()
	set_physics_process(true)


func get_formation(team: int) -> String:
	if team < 0 or team > 1:
		return ""
	return _team_formations[team]


func set_formation(team: int, formation_name: String) -> void:
	if not _initialized or team < 0 or team > 1:
		return
	if not FORMATION_NAMES.has(formation_name):
		return
	_team_formations[team] = formation_name
	_apply_formation_slots(team)


func get_pressing_intensity(team: int) -> String:
	if team < 0 or team > 1:
		return ""
	return _team_pressing[team]


func set_pressing_intensity(team: int, level: String) -> void:
	if not _initialized or team < 0 or team > 1:
		return
	if not PRESSING_NAMES.has(level):
		return
	_team_pressing[team] = level


func get_substitutions_used(team: int) -> int:
	if team < 0 or team > 1:
		return 0
	return _substitutions_used[team]


func get_max_substitutions() -> int:
	return MAX_SUBSTITUTIONS


func get_on_field_players(team: int) -> Array:
	var result: Array = []
	if team < 0 or team > 1:
		return result
	for i in range(_agents.size()):
		var agent: Agent = _agents[i]
		if agent.team != team:
			continue
		result.append({
			"index": agent.index,
			"number": agent.number,
			"role": agent.role,
			"fatigue": agent.fatigue,
		})
	return result


func get_bench_players(team: int) -> Array:
	var result: Array = []
	if team < 0 or team > 1:
		return result
	var team_bench: Array = _bench[team]
	for i in range(team_bench.size()):
		var player: Dictionary = team_bench[i]
		if bool(player.get("used", false)):
			continue
		result.append({
			"bench_index": i,
			"number": int(player["number"]),
			"role": String(player["role"]),
			"fatigue": float(player.get("fatigue", 0.0)),
		})
	return result


func substitute_player(team: int, out_index: int, bench_index: int) -> bool:
	if not _initialized or team < 0 or team > 1:
		return false
	if _substitutions_used[team] >= MAX_SUBSTITUTIONS:
		return false
	var agent := _agent_at(out_index)
	if agent == null or agent.team != team:
		return false
	var team_bench: Array = _bench[team]
	if bench_index < 0 or bench_index >= team_bench.size():
		return false
	var incoming: Dictionary = team_bench[bench_index]
	if bool(incoming.get("used", false)):
		return false

	var incoming_key := "B%d_%d_%d" % [team, int(incoming["number"]), bench_index]
	_player_stats[incoming_key] = _make_player_stat(
		incoming_key,
		team,
		int(incoming["number"]),
		String(incoming["role"])
	)
	agent.stats_key = incoming_key
	agent.number = int(incoming["number"])
	agent.pace = float(incoming["pace"])
	agent.passing = float(incoming["passing"])
	agent.finishing = float(incoming["finishing"])
	agent.positioning = float(incoming["positioning"])
	agent.fatigue = float(incoming.get("fatigue", 0.0))
	agent.state_timer = 0.0
	agent.decision_timer = 0.35
	incoming["used"] = true
	team_bench[bench_index] = incoming
	_substitutions_used[team] += 1
	_update_number_label(agent)
	return true


func _apply_formation_slots(team: int) -> void:
	var slots := _formation_slots(_team_formations[team])
	for i in range(_agents.size()):
		var agent: Agent = _agents[i]
		if agent.team != team:
			continue
		var slot_index := agent.index % 11
		if slot_index >= slots.size():
			continue
		var slot: Dictionary = slots[slot_index]
		agent.role = String(slot["role"])
		agent.base_x = float(slot["x"])
		agent.base_z = float(slot["z"])
		agent.is_gk = agent.role == "GK"


func _reset_tactics_and_squads() -> void:
	_team_formations[0] = _initial_formations[0]
	_team_formations[1] = _initial_formations[1]
	_team_pressing[0] = _initial_pressing[0]
	_team_pressing[1] = _initial_pressing[1]
	_apply_formation_slots(0)
	_apply_formation_slots(1)

	for i in range(_agents.size()):
		var agent: Agent = _agents[i]
		var slot_index := agent.index % 11
		var starters: Array = _starting_lineups[agent.team]
		if slot_index < starters.size():
			var starter: Dictionary = starters[slot_index]
			agent.number = int(starter["number"])
			agent.pace = float(starter["pace"])
			agent.passing = float(starter["passing"])
			agent.finishing = float(starter["finishing"])
			agent.positioning = float(starter["positioning"])
			agent.fatigue = 0.0
			agent.stats_key = _starter_stats_key(agent.team, slot_index)
			_update_number_label(agent)
		agent.state = AIState.GOALKEEPER_SAVE if agent.is_gk else AIState.SUPPORT
		agent.state_timer = 0.0
		agent.decision_timer = 0.0

	for team in [0, 1]:
		_substitutions_used[team] = 0
		var team_bench: Array = _bench[team]
		for j in range(team_bench.size()):
			var player: Dictionary = team_bench[j]
			player["used"] = false
			player["fatigue"] = 0.0
			team_bench[j] = player


func _update_number_label(agent: Agent) -> void:
	if agent == null or agent.node == null:
		return
	var label := agent.node.get_node_or_null("NumberLabel")
	if label is Label3D:
		(label as Label3D).text = str(agent.number)


func get_shots(team: int) -> int:
	if team == 0:
		return home_shots
	if team == 1:
		return away_shots
	return 0


func get_possession_percent(team: int) -> int:
	var total: float = _possession_time[0] + _possession_time[1]
	if total <= 0.0001:
		return 50
	var home_percent := int(round(float(_possession_time[0]) / total * 100.0))
	if team == 0:
		return home_percent
	if team == 1:
		return 100 - home_percent
	return 0


func get_goalscorers() -> Array:
	return _goalscorers.duplicate(true)


func get_shots_on_target(team: int) -> int:
	if team == 0:
		return home_shots_on_target
	if team == 1:
		return away_shots_on_target
	return 0


func get_pass_accuracy(team: int) -> int:
	if team < 0 or team > 1:
		return 0
	var attempts := int(_passes_attempted[team])
	if attempts <= 0:
		return 0
	return int(round(float(_passes_completed[team]) / float(attempts) * 100.0))


func get_xg(team: int) -> float:
	if team < 0 or team > 1:
		return 0.0
	return float(_xg[team])


func get_shot_events() -> Array:
	return _shot_events.duplicate(true)


func get_attack_pressure() -> float:
	if not _initialized or is_finished:
		return 0.0
	var ball_pos := _ball_pos
	if _ball_in_flight:
		ball_pos = _flight_to
	var progress := clampf((absf(ball_pos.x) - 10.0) / (HALF_LENGTH - 10.0), 0.0, 1.0)
	return progress


func get_player_analysis(team: int) -> Array:
	var result: Array = []
	if team < 0 or team > 1:
		return result
	for key in _player_stats.keys():
		var stat: Dictionary = _player_stats[key]
		if int(stat["team"]) != team:
			continue
		var rating := _calculate_player_rating(stat)
		var attempts := int(stat["passes_attempted"])
		var completed := int(stat["passes_completed"])
		var accuracy := 0
		if attempts > 0:
			accuracy = int(round(float(completed) / float(attempts) * 100.0))
		var seconds := float(stat["seconds"])
		result.append({
			"key": String(stat["key"]),
			"team": team,
			"number": int(stat["number"]),
			"role": String(stat["role"]),
			"minutes": int(round(seconds / 60.0)),
			"seconds": seconds,
			"touches": int(stat["touches"]),
			"passes_attempted": attempts,
			"passes_completed": completed,
			"pass_accuracy": accuracy,
			"shots": int(stat["shots"]),
			"shots_on_target": int(stat["shots_on_target"]),
			"tackles": int(stat["tackles"]),
			"goals": int(stat["goals"]),
			"saves": int(stat["saves"]),
			"rating": rating,
		})
	result.sort_custom(func(a, b):
		var rating_a := float(a["rating"])
		var rating_b := float(b["rating"])
		if absf(rating_a - rating_b) > 0.0001:
			return rating_a > rating_b
		if int(a["goals"]) != int(b["goals"]):
			return int(a["goals"]) > int(b["goals"])
		if int(a["touches"]) != int(b["touches"]):
			return int(a["touches"]) > int(b["touches"])
		return int(a["number"]) < int(b["number"])
	)
	return result


func _calculate_player_rating(stat: Dictionary) -> float:
	var rating := 6.0
	var goals := int(stat.get("goals", 0))
	var shots := int(stat.get("shots", 0))
	var on_target := int(stat.get("shots_on_target", 0))
	var attempts := int(stat.get("passes_attempted", 0))
	var completed := int(stat.get("passes_completed", 0))
	var tackles := int(stat.get("tackles", 0))
	var saves := int(stat.get("saves", 0))
	var touches := int(stat.get("touches", 0))

	rating += float(goals) * 1.35
	rating += float(on_target) * 0.22
	rating -= float(maxi(shots - on_target, 0)) * 0.04
	if attempts > 0:
		var accuracy := float(completed) / float(attempts)
		rating += (accuracy - 0.5) * 1.1
	rating += float(completed) * 0.012
	rating += float(tackles) * 0.16
	rating += float(saves) * 0.32
	rating += minf(float(touches) * 0.006, 0.45)
	return clampf(rating, 1.0, 10.0)


func _calculate_xg(distance: float, lateral: float) -> float:
	var angle_factor := 1.0 - clampf(absf(lateral) / 32.0, 0.0, 0.45)
	return clampf(1.05 * exp(-distance / 9.0) * angle_factor, 0.01, 0.85)


func _physics_process(delta: float) -> void:
	if not _initialized or is_finished or is_paused:
		return

	_accumulator += minf(delta, 0.1) * simulation_speed
	_accumulator = minf(_accumulator, TICK_SECONDS * float(MAX_TICKS_PER_FRAME))

	var ticks := 0
	while _accumulator >= TICK_SECONDS and ticks < MAX_TICKS_PER_FRAME and not is_finished:
		_accumulator -= TICK_SECONDS
		ticks += 1
		_simulation_tick(TICK_SECONDS)


func _simulation_tick(dt: float) -> void:
	if is_finished:
		return

	var elapsed := minf(dt * MATCH_CLOCK_RATE, maxf(match_duration - match_time, 0.0))
	match_time = minf(match_time + dt * MATCH_CLOCK_RATE, match_duration)
	if elapsed > 0.0:
		for i in range(_agents.size()):
			var active_agent: Agent = _agents[i]
			var active_stat := _stat_for_agent(active_agent)
			if not active_stat.is_empty():
				active_stat["seconds"] = float(active_stat["seconds"]) + elapsed
	if match_time >= match_duration:
		is_finished = true
		_restart_active = false
		_ball_in_flight = false
		set_physics_process(false)
		match_finished.emit()
		return

	var possession_team := _possession_team_for_shape()
	if possession_team == 0:
		_possession_time[0] += dt
	elif possession_team == 1:
		_possession_time[1] += dt

	if _tackle_cooldown > 0.0:
		_tackle_cooldown = maxf(0.0, _tackle_cooldown - dt)

	for i in range(_agents.size()):
		var agent: Agent = _agents[i]
		if agent.state_timer > 0.0:
			agent.state_timer = maxf(0.0, agent.state_timer - dt)

	if _restart_active:
		_tick_restart(dt)
	elif _ball_in_flight:
		_tick_ball_flight(dt)
	elif _ball_owner >= 0:
		_tick_carrier(dt)

	_update_agent_targets()
	_move_agents(dt)

	if _restart_active:
		_ball_pos = _restart_spot
		_ball_altitude = BALL_RADIUS
	elif not _ball_in_flight and _ball_owner >= 0:
		_attach_ball_to_owner()

	_push_ball_visual()


func _attack_dir(team: int) -> float:
	return 1.0 if team == 0 else -1.0


func _goal_kick_spot(team: int) -> Vector2:
	return Vector2((-HALF_LENGTH + SIX_YARD_DEPTH) * _attack_dir(team), 0.0)


func _agent_at(index: int) -> Agent:
	if index < 0 or index >= _agents.size():
		return null
	return _agents[index]


func _goalkeeper_index(team: int) -> int:
	for i in range(_agents.size()):
		var agent: Agent = _agents[i]
		if agent.team == team and agent.is_gk:
			return i
	return -1


func _nearest_agent_to(pos: Vector2, team: int, exclude_gk: bool = false, exclude_index: int = -1) -> int:
	var best := -1
	var best_distance := 1.0e20
	for i in range(_agents.size()):
		var agent: Agent = _agents[i]
		if team >= 0 and agent.team != team:
			continue
		if exclude_gk and agent.is_gk:
			continue
		if i == exclude_index:
			continue
		var distance := agent.pos.distance_squared_to(pos)
		if distance < best_distance:
			best_distance = distance
			best = i
	return best


func _nearest_opponent_distance(agent: Agent) -> float:
	return _nearest_opponent_distance_to_position(agent.pos, 1 - agent.team)


func _nearest_opponent_distance_to_position(pos: Vector2, opponent_team: int) -> float:
	var best := 1.0e20
	for i in range(_agents.size()):
		var agent: Agent = _agents[i]
		if agent.team != opponent_team:
			continue
		var distance := agent.pos.distance_to(pos)
		if distance < best:
			best = distance
	return best


func _nearest_opponent_index_to_position(pos: Vector2, opponent_team: int) -> int:
	var best := -1
	var best_distance := 1.0e20
	for i in range(_agents.size()):
		var agent: Agent = _agents[i]
		if agent.team != opponent_team:
			continue
		var distance := agent.pos.distance_squared_to(pos)
		if distance < best_distance:
			best_distance = distance
			best = i
	return best


func _point_segment_distance(point: Vector2, segment_a: Vector2, segment_b: Vector2) -> float:
	var ab := segment_b - segment_a
	var length_squared := ab.length_squared()
	if length_squared < 0.0001:
		return point.distance_to(segment_a)
	var t := clampf((point - segment_a).dot(ab) / length_squared, 0.0, 1.0)
	return point.distance_to(segment_a + ab * t)


func _closest_opponent_lane_distance(segment_a: Vector2, segment_b: Vector2, defending_team: int) -> float:
	var best := 1.0e20
	for i in range(_agents.size()):
		var agent: Agent = _agents[i]
		if agent.team != defending_team:
			continue
		var distance := _point_segment_distance(agent.pos, segment_a, segment_b)
		if distance < best:
			best = distance
	return best


func _closest_opponent_on_lane(segment_a: Vector2, segment_b: Vector2, defending_team: int) -> int:
	var best := -1
	var best_distance := 1.0e20
	for i in range(_agents.size()):
		var agent: Agent = _agents[i]
		if agent.team != defending_team:
			continue
		var distance := _point_segment_distance(agent.pos, segment_a, segment_b)
		if distance < best_distance:
			best_distance = distance
			best = i
	return best


func _start_restart(kind: int, team: int, spot: Vector2, duration: float) -> void:
	_restart_active = true
	_restart_kind = kind
	_restart_team = team
	_restart_timer = maxf(duration, 0.1)

	var clamped := Vector2(
		clampf(spot.x, -HALF_LENGTH + 0.25, HALF_LENGTH - 0.25),
		clampf(spot.y, -HALF_WIDTH + 0.25, HALF_WIDTH - 0.25)
	)
	if kind == RestartKind.KICKOFF:
		clamped = Vector2.ZERO
	elif kind == RestartKind.GOAL_KICK:
		clamped = _goal_kick_spot(team)
	elif kind == RestartKind.THROW_IN:
		var side_sign := -1.0 if spot.y < 0.0 else 1.0
		clamped = Vector2(
			clampf(spot.x, -HALF_LENGTH + 1.5, HALF_LENGTH - 1.5),
			side_sign * (HALF_WIDTH - 0.22)
		)

	_restart_spot = clamped
	_restart_holder = _select_restart_holder(kind, team, _restart_spot)
	_restart_holder_spot = _restart_holder_position(kind, team, _restart_spot)

	_clear_flight()
	_ball_owner = -1
	_ball_possession_team = team
	_ball_pos = _restart_spot
	_ball_altitude = BALL_RADIUS

	if _restart_holder >= 0:
		var holder: Agent = _agents[_restart_holder]
		holder.pos = _restart_holder_spot
		holder.vel = Vector2.ZERO
		holder.target = _restart_holder_spot
		holder.state_timer = 0.0
		holder.decision_timer = 0.0
		holder.node.position = Vector3(holder.pos.x, 0.0, holder.pos.y)


func _select_restart_holder(kind: int, team: int, spot: Vector2) -> int:
	if kind == RestartKind.GOAL_KICK or kind == RestartKind.KEEPER_HOLD:
		return _goalkeeper_index(team)
	var index := _nearest_agent_to(spot, team, true)
	if index < 0:
		index = _nearest_agent_to(spot, team, false)
	return index


func _restart_holder_position(kind: int, team: int, spot: Vector2) -> Vector2:
	if kind == RestartKind.THROW_IN:
		var side_sign := -1.0 if spot.y < 0.0 else 1.0
		return Vector2(spot.x, spot.y - side_sign * 0.55)
	return spot - Vector2(_attack_dir(team) * 0.55, 0.0)


func _tick_restart(dt: float) -> void:
	_restart_timer -= dt
	_ball_pos = _restart_spot
	_ball_altitude = BALL_RADIUS
	if _restart_timer > 0.0:
		return

	_restart_active = false
	var kind := _restart_kind
	_restart_kind = RestartKind.NONE
	var holder := _agent_at(_restart_holder)
	if holder == null:
		return

	holder.pos = _restart_holder_spot
	_ball_owner = holder.index
	_ball_possession_team = holder.team
	_ball_pos = holder.pos
	_ball_altitude = BALL_RADIUS
	var holder_stat := _stat_for_agent(holder)
	if not holder_stat.is_empty():
		holder_stat["touches"] = int(holder_stat["touches"]) + 1
	_execute_restart(kind, holder)


func _execute_restart(kind: int, holder: Agent) -> void:
	match kind:
		RestartKind.KICKOFF:
			_force_pass(holder, false, true)
		RestartKind.THROW_IN:
			_force_pass(holder, false, true)
		RestartKind.GOAL_KICK:
			_force_pass(holder, true, true)
		RestartKind.OFFSIDE:
			_force_pass(holder, false, false)
		RestartKind.KEEPER_HOLD:
			_force_pass(holder, false, false)
		_:
			_force_pass(holder, false, false)


func _force_pass(agent: Agent, lofted: bool, no_offside: bool) -> void:
	var receiver_index := _choose_forced_receiver(agent, lofted, no_offside)
	if receiver_index < 0:
		agent.state = AIState.SUPPORT
		agent.decision_timer = 0.35
		return
	_ball_pos = agent.pos
	_ball_altitude = BALL_RADIUS
	_start_pass(agent, receiver_index, lofted, false, no_offside)


func _choose_forced_receiver(agent: Agent, lofted: bool, no_offside: bool) -> int:
	var best := -1
	var best_score := -1.0e20
	var dir := _attack_dir(agent.team)

	for i in range(_agents.size()):
		var other: Agent = _agents[i]
		if other.team != agent.team or other.index == agent.index:
			continue

		var distance := agent.pos.distance_to(other.pos)
		var score := 0.0
		if agent.is_gk:
			if other.is_gk:
				score = -100.0
			else:
				score = (other.pos.x * dir) * 0.35 - absf(distance - 26.0) * 0.35
				if other.role == "MID":
					score += 2.0
		else:
			score = -distance
			if other.is_gk:
				score -= 8.0
			if lofted:
				score += 2.0 if distance > 18.0 else -1.0

		if not no_offside and _is_offside(agent.team, agent.pos, other.pos):
			score -= 25.0
		if other.is_gk and not agent.is_gk:
			score -= 4.0
		if score > best_score:
			best_score = score
			best = other.index

	return best


func _tick_carrier(dt: float) -> void:
	var carrier := _agent_at(_ball_owner)
	if carrier == null:
		return

	var pressure := _nearest_opponent_distance(carrier)
	if pressure < 1.25:
		carrier.decision_timer = minf(carrier.decision_timer, 0.16)

	carrier.decision_timer -= dt
	if carrier.decision_timer <= 0.0:
		_carrier_decide(carrier)

	if _ball_owner < 0 or _ball_in_flight:
		return
	if _ball_owner != carrier.index:
		return
	if _tackle_cooldown <= 0.0:
		_try_tackle(carrier)


func _carrier_decide(agent: Agent) -> void:
	var dir := _attack_dir(agent.team)
	var goal_center := Vector2(dir * HALF_LENGTH, 0.0)
	var distance_to_goal := agent.pos.distance_to(goal_center)
	var pressure := _nearest_opponent_distance(agent)
	var team_progress := agent.pos.x * dir

	if agent.is_gk:
		_force_pass(agent, false, false)
		return

	if team_progress > 15.0:
		var offside_runner := _find_offside_runner(agent)
		if offside_runner >= 0 and _rng.randf() < 0.16:
			_start_pass(agent, offside_runner, false, false, false)
			return

	if team_progress > 12.0 and absf(agent.pos.y) > 11.0:
		var cross_target := _find_teammate_in_box(agent)
		if cross_target >= 0 and _rng.randf() < 0.70:
			_start_pass(agent, cross_target, true, true, false)
			return

	var shoot_chance := 0.0
	if distance_to_goal < 12.0:
		shoot_chance = 0.72 + 0.25 * agent.finishing
	elif distance_to_goal < 23.0:
		shoot_chance = 0.30 + 0.36 * agent.finishing
	elif distance_to_goal < 32.0:
		if agent.role == "FWD":
			shoot_chance = 0.10 + 0.18 * agent.finishing
		else:
			shoot_chance = 0.04 + 0.08 * agent.finishing
	if pressure < 1.4:
		shoot_chance += 0.05

	if _rng.randf() < clampf(shoot_chance, 0.0, 0.95):
		_attempt_shot(agent)
		return

	var pass_probability := 0.44 + (3.0 - minf(pressure, 3.0)) * 0.09 + 0.24 * agent.passing
	if distance_to_goal < 24.0:
		pass_probability -= 0.10
	pass_probability = clampf(pass_probability, 0.25, 0.90)

	if _rng.randf() < pass_probability:
		var receiver_index := _choose_pass_receiver(agent, pressure)
		if receiver_index >= 0:
			_start_pass(agent, receiver_index, false, false, false)
			return

	agent.state = AIState.DRIBBLE
	agent.decision_timer = _rng.randf_range(0.28, 0.62)


func _choose_pass_receiver(agent: Agent, pressure: float) -> int:
	var dir := _attack_dir(agent.team)
	var own_progress := agent.pos.x * dir
	var best := -1
	var best_score := -1.0e20
	var through_ball_chance := 0.16 if own_progress > 15.0 else 0.06
	var through_ball := _rng.randf() < through_ball_chance

	for i in range(_agents.size()):
		var other: Agent = _agents[i]
		if other.team != agent.team or other.index == agent.index:
			continue
		if other.is_gk and pressure > 3.0:
			continue

		var distance := agent.pos.distance_to(other.pos)
		if distance < 3.0 or distance > 44.0:
			continue

		var forward := (other.pos.x - agent.pos.x) * dir
		var openness := minf(_nearest_opponent_distance_to_position(other.pos, 1 - agent.team), 7.0)
		var lane := minf(_closest_opponent_lane_distance(agent.pos, other.pos, 1 - agent.team), 5.0)
		var score := forward * 0.26 + openness * 0.60 + lane * 0.32
		score += _rng.randf_range(-2.2, 2.2) - distance * 0.035

		if other.is_gk:
			score -= 4.0
			if pressure < 2.2:
				score += 3.0
		if _is_offside(agent.team, agent.pos, other.pos) and not through_ball:
			score -= 9.0
		if forward < -4.0 and own_progress > 10.0:
			score -= 1.2
		if other.role == "FWD" and (other.pos.x * dir) > 28.0 and own_progress > 10.0:
			score += 1.5

		if score > best_score:
			best_score = score
			best = other.index

	return best


func _find_offside_runner(passer: Agent) -> int:
	var dir := _attack_dir(passer.team)
	var best := -1
	var best_run := 1.5
	for i in range(_agents.size()):
		var runner: Agent = _agents[i]
		if runner.team != passer.team or runner.index == passer.index or runner.is_gk:
			continue
		if not _is_offside(passer.team, passer.pos, runner.pos):
			continue
		var run := (runner.pos.x - passer.pos.x) * dir
		if run > best_run:
			best_run = run
			best = runner.index
	return best


func _find_teammate_in_box(carrier: Agent) -> int:
	var dir := _attack_dir(carrier.team)
	var goal_center := Vector2(dir * HALF_LENGTH, 0.0)
	var best := -1
	var best_score := -1.0e20

	for i in range(_agents.size()):
		var other: Agent = _agents[i]
		if other.team != carrier.team or other.index == carrier.index or other.is_gk:
			continue
		if (other.pos.x * dir) < HALF_LENGTH - 24.0:
			continue
		if absf(other.pos.y) > 17.0:
			continue
		var score := -other.pos.distance_to(goal_center)
		score -= _nearest_opponent_distance_to_position(other.pos, 1 - carrier.team) * 0.4
		if score > best_score:
			best_score = score
			best = other.index

	return best


func _start_pass(passer: Agent, receiver_index: int, lofted: bool, cross: bool, no_offside: bool) -> void:
	var receiver := _agent_at(receiver_index)
	if receiver == null:
		return

	_passes_attempted[passer.team] += 1
	var passer_stat := _stat_for_agent(passer)
	if not passer_stat.is_empty():
		passer_stat["passes_attempted"] = int(passer_stat["passes_attempted"]) + 1

	var dir := _attack_dir(passer.team)
	var distance := passer.pos.distance_to(receiver.pos)
	var offside := false
	if not no_offside:
		offside = _is_offside(passer.team, passer.pos, receiver.pos)

	var target := receiver.pos + Vector2(dir * 0.8, 0.0)
	if cross:
		target = receiver.pos + Vector2(dir * 1.2, 0.0)
	else:
		var lead := clampf(distance / 22.0, 0.0, 1.0) * 0.45
		target += receiver.vel * lead
	target.x = clampf(target.x, -HALF_LENGTH + 0.9, HALF_LENGTH - 0.9)
	target.y = clampf(target.y, -HALF_WIDTH + 0.9, HALF_WIDTH - 0.9)

	var lane_gap := _closest_opponent_lane_distance(passer.pos, target, 1 - passer.team)
	var pressure := _nearest_opponent_distance(passer)
	var completion := 0.80 + 0.22 * passer.passing - 0.010 * distance
	completion -= clampf(2.2 - lane_gap, 0.0, 2.2) * 0.11
	completion -= clampf(2.0 - pressure, 0.0, 2.0) * 0.08
	if cross:
		completion -= 0.09
	if lofted:
		completion -= 0.03
	completion = clampf(completion, 0.34, 0.96)

	var outcome := "complete"
	var flight_receiver := receiver_index

	if _rng.randf() > completion:
		if _rng.randf() < 0.24:
			if (target.x * dir) > 18.0 and _rng.randf() < 0.45:
				outcome = "out_goal"
				var wide_sign := -1.0 if _rng.randf() < 0.5 else 1.0
				target = Vector2(dir * HALF_LENGTH, wide_sign * _rng.randf_range(6.5, 20.0))
			else:
				outcome = "out_side"
				var side_sign := -1.0 if _rng.randf() < 0.5 else 1.0
				if absf(target.y) > 4.0:
					side_sign = -1.0 if target.y < 0.0 else 1.0
				var crossing_x := clampf(
					lerpf(passer.pos.x, target.x, 0.70) + _rng.randf_range(-5.0, 5.0),
					-HALF_LENGTH + 2.0,
					HALF_LENGTH - 2.0
				)
				target = Vector2(crossing_x, side_sign * HALF_WIDTH)
			flight_receiver = -1
			offside = false
		else:
			outcome = "intercept"
			var interceptor := _closest_opponent_on_lane(passer.pos, target, 1 - passer.team)
			if interceptor < 0:
				outcome = "out_side"
				var fallback_sign := -1.0 if _rng.randf() < 0.5 else 1.0
				if absf(target.y) > 4.0:
					fallback_sign = -1.0 if target.y < 0.0 else 1.0
				target = Vector2(
					clampf(target.x, -HALF_LENGTH + 2.0, HALF_LENGTH - 2.0),
					fallback_sign * HALF_WIDTH
				)
				flight_receiver = -1
				offside = false
			else:
				flight_receiver = interceptor
				var defender: Agent = _agents[interceptor]
				target = Vector2(
					clampf(defender.pos.x + defender.vel.x * 0.25 + _rng.randf_range(-0.6, 0.6), -HALF_LENGTH + 0.8, HALF_LENGTH - 0.8),
					clampf(defender.pos.y + defender.vel.y * 0.25 + _rng.randf_range(-0.6, 0.6), -HALF_WIDTH + 0.8, HALF_WIDTH - 0.8)
				)
				offside = false

	var flight_distance := passer.pos.distance_to(target)
	var speed := 15.0 + 7.0 * passer.passing
	if cross:
		speed = 13.5 + 4.0 * passer.passing
	elif lofted:
		speed = 12.5 + 4.5 * passer.passing
	var minimum_duration := 0.26
	if lofted or cross:
		minimum_duration = 0.75

	_flight_kind = "cross" if cross else "pass"
	_flight_outcome = outcome
	_flight_from = passer.pos
	_flight_to = target
	_flight_start_height = BALL_RADIUS
	_flight_target_height = BALL_RADIUS
	_flight_arc = 0.035
	_flight_curve = 0.0
	if cross:
		_flight_arc = 3.2 + _rng.randf_range(0.0, 0.7)
		_flight_curve = _rng.randf_range(-0.7, 0.7)
	elif lofted:
		_flight_arc = 2.6 + _rng.randf_range(0.0, 0.6)
		_flight_curve = _rng.randf_range(-0.7, 0.7)
	_flight_elapsed = 0.0
	_flight_duration = clampf(flight_distance / speed, minimum_duration, 2.4)
	_flight_receiver = flight_receiver
	_flight_kicker = passer.index
	_flight_kicker_key = passer.stats_key
	_flight_team = passer.team
	_flight_offside = offside and outcome == "complete"

	_ball_in_flight = true
	_ball_owner = -1
	_ball_possession_team = passer.team
	_ball_pos = passer.pos
	_ball_altitude = BALL_RADIUS

	passer.state = AIState.PASS
	passer.state_timer = 0.45
	passer.decision_timer = 0.0
	match_event.emit("cross" if cross else "pass", passer.team, passer.number, receiver.number)


func _attempt_shot(shooter: Agent) -> void:
	var team := shooter.team
	var dir := _attack_dir(team)
	var goal_x := dir * HALF_LENGTH
	var gk_index := _goalkeeper_index(1 - team)
	var goalkeeper := _agent_at(gk_index)
	var distance := shooter.pos.distance_to(Vector2(goal_x, 0.0))
	var pressure := _nearest_opponent_distance(shooter)

	var on_target_chance := 0.43 + 0.36 * shooter.finishing - distance * 0.0045
	on_target_chance -= clampf(2.0 - pressure, 0.0, 2.0) * 0.04
	on_target_chance = clampf(on_target_chance, 0.18, 0.90)

	var outcome := "miss"
	var target_x := goal_x + dir * 0.55
	var target_z := 0.0
	var target_height := BALL_RADIUS + 0.9

	if _rng.randf() < on_target_chance:
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		target_z = side * _rng.randf_range(0.9, 2.9)
		target_height = BALL_RADIUS + _rng.randf_range(0.10, 1.65)

		var keeper_positioning := 0.5
		if goalkeeper != null:
			keeper_positioning = goalkeeper.positioning
		var corner_factor := absf(target_z) / GOAL_HALF_WIDTH
		var save_chance := 0.26 + 0.45 * keeper_positioning - 0.25 * shooter.finishing
		save_chance -= 0.18 * corner_factor
		save_chance += distance * 0.003
		save_chance = clampf(save_chance, 0.06, 0.85)

		if _rng.randf() < save_chance:
			outcome = "save"
			target_x = goal_x - dir * 0.45
		else:
			outcome = "goal"
			target_x = goal_x + dir * 0.85
	else:
		if _rng.randf() < 0.62:
			var wide_side := -1.0 if _rng.randf() < 0.5 else 1.0
			target_z = wide_side * _rng.randf_range(GOAL_HALF_WIDTH + 0.45, GOAL_HALF_WIDTH + 2.8)
			target_height = BALL_RADIUS + _rng.randf_range(0.2, 1.2)
		else:
			target_z = _rng.randf_range(-2.8, 2.8)
			target_height = BALL_RADIUS + GOAL_HEIGHT + _rng.randf_range(0.35, 1.0)

	var target := Vector2(target_x, target_z)
	var flight_distance := shooter.pos.distance_to(target)
	var shot_speed := 21.0 + 8.0 * shooter.finishing + _rng.randf_range(-1.0, 1.0)

	_flight_kind = "shot"
	_flight_outcome = outcome
	_flight_from = shooter.pos
	_flight_to = target
	_flight_start_height = BALL_RADIUS
	_flight_target_height = target_height
	_flight_arc = 0.0
	_flight_curve = _rng.randf_range(-2.3, 2.3) * (0.35 + 0.65 * shooter.finishing)
	_flight_elapsed = 0.0
	_flight_duration = clampf(flight_distance / shot_speed, 0.24, 1.25)
	_flight_receiver = -1
	_flight_kicker = shooter.index
	_flight_kicker_key = shooter.stats_key
	_flight_team = team
	_flight_offside = false

	_ball_in_flight = true
	_ball_owner = -1
	_ball_possession_team = team
	_ball_pos = shooter.pos
	_ball_altitude = BALL_RADIUS

	shooter.state = AIState.SHOOT
	shooter.state_timer = 0.55
	shooter.decision_timer = 0.0
	var shooter_stat := _stat_for_agent(shooter)
	if not shooter_stat.is_empty():
		shooter_stat["shots"] = int(shooter_stat["shots"]) + 1
		if outcome == "goal" or outcome == "save":
			shooter_stat["shots_on_target"] = int(shooter_stat["shots_on_target"]) + 1
	if team == 0:
		home_shots += 1
	else:
		away_shots += 1
	if outcome == "goal" or outcome == "save":
		if team == 0:
			home_shots_on_target += 1
		else:
			away_shots_on_target += 1
	_xg[team] += _calculate_xg(distance, shooter.pos.y)
	_shot_events.append({
		"team": team,
		"x": shooter.pos.x,
		"z": shooter.pos.y,
		"outcome": outcome,
	})
	match_event.emit("shot", shooter.team, shooter.number, 0)


func _try_tackle(carrier: Agent) -> void:
	var best := -1
	var best_distance := 1.0e20
	for i in range(_agents.size()):
		var agent: Agent = _agents[i]
		if agent.team == carrier.team or agent.is_gk:
			continue
		var distance := agent.pos.distance_to(carrier.pos)
		if distance < best_distance:
			best_distance = distance
			best = i

	if best < 0 or best_distance > 1.35:
		return

	var defender: Agent = _agents[best]
	_tackle_cooldown = 0.65
	var tackle_chance := 0.25 + 0.45 * defender.positioning + 0.15 * defender.pace
	tackle_chance -= 0.35 * carrier.pace + 0.18 * carrier.positioning
	tackle_chance = clampf(tackle_chance, 0.10, 0.72)

	if _rng.randf() < tackle_chance:
		var defender_stat := _stat_for_agent(defender)
		if not defender_stat.is_empty():
			defender_stat["tackles"] = int(defender_stat["tackles"]) + 1
		_give_ball_to(best)
		_tackle_cooldown = 1.0
		match_event.emit("tackle", defender.team, defender.number, carrier.number)


func _give_ball_to(index: int) -> void:
	var agent := _agent_at(index)
	if agent == null:
		return

	var touch_stat := _stat_for_agent(agent)
	if not touch_stat.is_empty():
		touch_stat["touches"] = int(touch_stat["touches"]) + 1

	_ball_owner = index
	_ball_in_flight = false
	_ball_possession_team = agent.team

	agent.state = AIState.DRIBBLE
	agent.state_timer = 0.0
	var dir := _attack_dir(agent.team)
	var distance_to_goal := agent.pos.distance_to(Vector2(dir * HALF_LENGTH, 0.0))
	agent.decision_timer = _rng.randf_range(0.28, 0.75)
	if distance_to_goal < 20.0:
		agent.decision_timer = minf(agent.decision_timer, 0.30)
	if agent.is_gk:
		agent.decision_timer = 0.6

	_attach_ball_to_owner()


func _attach_ball_to_owner() -> void:
	var carrier := _agent_at(_ball_owner)
	if carrier == null:
		return
	var facing := carrier.vel
	if facing.length_squared() < 0.2:
		facing = Vector2(_attack_dir(carrier.team), 0.0)
	else:
		facing = facing.normalized()

	_ball_pos = carrier.pos + facing * 0.48
	_ball_pos.x = clampf(_ball_pos.x, -HALF_LENGTH + 0.3, HALF_LENGTH - 0.3)
	_ball_pos.y = clampf(_ball_pos.y, -HALF_WIDTH + 0.3, HALF_WIDTH - 0.3)
	_ball_altitude = BALL_RADIUS


func _tick_ball_flight(dt: float) -> void:
	_flight_elapsed += dt
	var t := clampf(_flight_elapsed / maxf(_flight_duration, 0.05), 0.0, 1.0)

	var horizontal := _flight_from.lerp(_flight_to, t)
	var travel := _flight_to - _flight_from
	if absf(_flight_curve) > 0.001 and travel.length_squared() > 0.01:
		var perpendicular := Vector2(-travel.y, travel.x).normalized()
		horizontal += perpendicular * (sin(t * PI) * _flight_curve)

	var height := lerpf(_flight_start_height, _flight_target_height, t)
	height += _flight_arc * 4.0 * t * (1.0 - t)

	_ball_pos = horizontal
	_ball_altitude = maxf(height, BALL_RADIUS)

	if t >= 1.0:
		_resolve_flight()


func _resolve_flight() -> void:
	var kind := _flight_kind
	var outcome := _flight_outcome
	var receiver_index := _flight_receiver
	var team := _flight_team
	var offside := _flight_offside
	var kicker := _flight_kicker
	var kicker_key := _flight_kicker_key
	var landing := _flight_to

	_clear_flight()

	if kind == "shot":
		_resolve_shot(outcome, team, kicker, kicker_key)
		return

	if outcome == "complete":
		_passes_completed[team] += 1
		var kicker_stat := _stat_for_key(kicker_key)
		if not kicker_stat.is_empty():
			kicker_stat["passes_completed"] = int(kicker_stat["passes_completed"]) + 1
		if receiver_index < 0:
			receiver_index = _nearest_agent_to(landing, team, false)
		var receiver := _agent_at(receiver_index)
		if receiver == null:
			_start_restart(RestartKind.THROW_IN, 1 - team, landing, 0.9)
			return
		if offside:
			_start_restart(RestartKind.OFFSIDE, 1 - team, receiver.pos, 0.9)
			return
		_give_ball_to(receiver_index)
		if kind == "cross":
			receiver.decision_timer = 0.06
		return

	if outcome == "intercept":
		if receiver_index < 0 or _agents[receiver_index].team == team:
			receiver_index = _nearest_agent_to(landing, 1 - team, false)
		if receiver_index >= 0:
			_give_ball_to(receiver_index)
		else:
			_start_restart(RestartKind.THROW_IN, 1 - team, landing, 0.9)
		return

	if outcome == "out_side":
		_start_restart(RestartKind.THROW_IN, 1 - team, _ball_pos, 0.9)
		return

	if outcome == "out_goal":
		var defending_team := 1 - team
		_start_restart(RestartKind.GOAL_KICK, defending_team, _goal_kick_spot(defending_team), 1.0)
		return

	var fallback := _nearest_agent_to(_ball_pos, -1, false)
	if fallback >= 0:
		_give_ball_to(fallback)


func _resolve_shot(outcome: String, team: int, kicker_index: int, kicker_key: String = "") -> void:
	var defending_team := 1 - team
	var gk_index := _goalkeeper_index(defending_team)
	var shooter := _agent_at(kicker_index)
	var kicker_stat := _stat_for_key(kicker_key)
	var shooter_number := 0
	if not kicker_stat.is_empty():
		shooter_number = int(kicker_stat["number"])
	elif shooter != null:
		shooter_number = shooter.number

	if outcome == "goal":
		if team == 0:
			home_score += 1
		else:
			away_score += 1
		if not kicker_stat.is_empty():
			kicker_stat["goals"] = int(kicker_stat["goals"]) + 1
		match_event.emit("goal", team, shooter_number, 0)
		var goal_minute := mini(int(match_time / 60.0) + 1, 90)
		_goalscorers.append({"team": team, "number": shooter_number, "minute": goal_minute})
		goal_scored.emit(team)
		_start_restart(RestartKind.KICKOFF, defending_team, Vector2.ZERO, 1.4)
	elif outcome == "save":
		var keeper := _agent_at(gk_index)
		if keeper != null:
			var keeper_stat := _stat_for_agent(keeper)
			if not keeper_stat.is_empty():
				keeper_stat["saves"] = int(keeper_stat["saves"]) + 1
			match_event.emit("save", defending_team, keeper.number, shooter_number)
			var hold_spot := keeper.pos + Vector2(_attack_dir(defending_team) * 0.45, 0.0)
			_start_restart(RestartKind.KEEPER_HOLD, defending_team, hold_spot, 0.85)
		else:
			_start_restart(RestartKind.GOAL_KICK, defending_team, _goal_kick_spot(defending_team), 1.0)
	else:
		_start_restart(RestartKind.GOAL_KICK, defending_team, _goal_kick_spot(defending_team), 1.0)


func _is_offside(attacking_team: int, passer_pos: Vector2, receiver_pos: Vector2) -> bool:
	var dir := _attack_dir(attacking_team)
	var receiver_progress := receiver_pos.x * dir
	if receiver_progress <= 0.25:
		return false
	var ball_progress := _ball_pos.x * dir
	if receiver_progress <= ball_progress + 0.10:
		return false
	var offside_line := maxf(maxf(ball_progress, _second_last_defender_line(attacking_team)), 0.0)
	return receiver_progress > offside_line + 0.25


func _second_last_defender_line(attacking_team: int) -> float:
	var dir := _attack_dir(attacking_team)
	var defender_positions: Array[float] = []
	for i in range(_agents.size()):
		var agent: Agent = _agents[i]
		if agent.team != attacking_team:
			defender_positions.append(agent.pos.x * dir)
	defender_positions.sort()
	if defender_positions.size() < 2:
		return 0.0
	return defender_positions[defender_positions.size() - 2]


func _update_agent_targets() -> void:
	var attacking_team := _possession_team_for_shape()
	var press_target := _ball_pos
	if _ball_in_flight:
		press_target = _ball_pos if _flight_kind == "shot" else _flight_to
	elif _ball_owner >= 0:
		press_target = _agents[_ball_owner].pos

	var press_sets := {}
	if not _restart_active:
		for team in [0, 1]:
			if team != attacking_team:
				press_sets[team] = _choose_pressers(team, press_target)

	for i in range(_agents.size()):
		var agent: Agent = _agents[i]

		if _restart_active:
			if agent.is_gk:
				_assign_state(agent, AIState.GOALKEEPER_SAVE, true)
				agent.target = _goalkeeper_target(agent)
			elif i == _restart_holder:
				var holder_state := AIState.PASS
				if _restart_kind == RestartKind.KEEPER_HOLD:
					holder_state = AIState.GOALKEEPER_SAVE
				_assign_state(agent, holder_state, true)
				agent.target = _restart_holder_spot
			else:
				var attacking := agent.team == _restart_team and _restart_kind == RestartKind.THROW_IN
				if agent.team != _restart_team and _restart_kind == RestartKind.THROW_IN:
					_assign_state(agent, AIState.PRESS, false)
				else:
					_assign_state(agent, AIState.SUPPORT, false)
				agent.target = _formation_target(agent, attacking)
			continue

		if agent.is_gk:
			_assign_state(agent, AIState.GOALKEEPER_SAVE, true)
			agent.target = _goalkeeper_target(agent)
			continue

		if i == _ball_owner:
			_assign_state(agent, AIState.DRIBBLE, true)
			agent.target = _dribble_target(agent)
			continue

		if agent.team == attacking_team:
			var support_target := _formation_target(agent, true)
			if _ball_in_flight and _flight_team == agent.team and _flight_receiver == i:
				support_target = _flight_to
			elif _ball_in_flight and _flight_kind == "shot" and _flight_team == agent.team:
				var box_point := Vector2(
					_attack_dir(agent.team) * (HALF_LENGTH - 8.0),
					clampf(agent.pos.y * 0.5, -10.0, 10.0)
				)
				support_target = support_target.lerp(box_point, 0.25)
			agent.target = support_target
			_assign_state(agent, AIState.SUPPORT, false)
			continue

		var press_list: Array = press_sets.get(agent.team, [])
		var rank := press_list.find(i)
		if rank >= 0:
			var press_point := press_target
			if rank > 0:
				press_point += Vector2(0.0, 0.9 if i % 2 == 0 else -0.9)
				press_point = press_point.lerp(
					Vector2(-_attack_dir(agent.team) * HALF_LENGTH, 0.0),
					0.10
				)
			agent.target = press_point
			_assign_state(agent, AIState.PRESS, false)
		else:
			var shape_target := _formation_target(agent, false)
			if _ball_in_flight and _flight_team != agent.team and _flight_receiver == i:
				shape_target = _flight_to
			agent.target = shape_target
			_assign_state(agent, AIState.SUPPORT, false)


func _assign_state(agent: Agent, new_state: int, force: bool) -> void:
	if not force and agent.state_timer > 0.0:
		if agent.state == AIState.PASS or agent.state == AIState.SHOOT:
			return
	agent.state = new_state


func _possession_team_for_shape() -> int:
	if _restart_active:
		return _restart_team
	if _ball_in_flight:
		return _flight_team
	if _ball_owner >= 0:
		return _agents[_ball_owner].team
	return _ball_possession_team


func _choose_pressers(team: int, target: Vector2) -> Array:
	var dir := _attack_dir(team)
	var ball_progress := _ball_pos.x * dir

	var count := 1
	if ball_progress < 8.0:
		count = 2
	if ball_progress < -22.0:
		count = 3
	if ball_progress < -36.0:
		count = 4
	if _ball_in_flight and _flight_team != team:
		count += 1
	match _team_pressing[team]:
		"low":
			count -= 1
		"high":
			count += 1
	count = clampi(count, 1, 4)

	var candidates: Array = []
	for i in range(_agents.size()):
		var agent: Agent = _agents[i]
		if agent.team != team or agent.is_gk:
			continue
		var key := agent.pos.distance_to(target) - agent.positioning * 1.8
		candidates.append([key, i])

	candidates.sort_custom(func(a, b): return a[0] < b[0])

	var result: Array = []
	for k in range(mini(count, candidates.size())):
		result.append(candidates[k][1])
	return result


func _formation_target(agent: Agent, attacking: bool) -> Vector2:
	if agent.is_gk:
		return _goalkeeper_target(agent)

	var dir := _attack_dir(agent.team)
	var ball_progress := _ball_pos.x * dir
	var target_progress := 0.0

	if attacking:
		match agent.role:
			"DEF":
				target_progress = agent.base_x * 0.45 + clampf(ball_progress * 0.50, -24.0, 24.0) + 8.0
			"MID":
				target_progress = agent.base_x * 0.50 + ball_progress * 0.45 + 11.0
			_:
				target_progress = clampf(ball_progress + 7.0, -6.0, 46.0)
	else:
		match agent.role:
			"DEF":
				target_progress = agent.base_x + ball_progress * 0.25 + 3.0
			"MID":
				target_progress = agent.base_x + ball_progress * 0.35 - 2.0
			_:
				target_progress = agent.base_x + ball_progress * 0.18 - 2.0

	if attacking and agent.role == "FWD" and ball_progress > 8.0:
		var opponent_line := _second_last_defender_line(agent.team)
		target_progress = maxf(target_progress, opponent_line + 0.8 + 1.8 * agent.positioning)

	target_progress = clampf(target_progress, -47.0, 50.5)

	var width_scale := 0.86 if attacking else 0.70
	if absf(agent.base_z) >= 19.0:
		width_scale = 0.95 if attacking else 0.86
	var target_lateral := agent.base_z * width_scale
	target_lateral += _ball_pos.y * (0.20 if attacking else 0.24)
	target_lateral = clampf(target_lateral, -30.5, 30.5)

	return Vector2(target_progress * dir, target_lateral)


func _goalkeeper_target(agent: Agent) -> Vector2:
	var dir := _attack_dir(agent.team)
	var own_goal := Vector2(-dir * HALF_LENGTH, 0.0)

	if _ball_in_flight and _flight_kind == "shot" and _flight_team != agent.team:
		return Vector2(own_goal.x + dir * 0.55, clampf(_flight_to.y, -3.3, 3.3))

	var distance_to_goal := _ball_pos.distance_to(own_goal)
	var advance := clampf(2.2 + (22.0 - distance_to_goal) * 0.12, 2.2, 7.0)
	if _ball_owner >= 0 and _agents[_ball_owner].team != agent.team and distance_to_goal < 14.0:
		advance = clampf(advance + 3.0, 2.2, 10.0)
	var target_lateral := clampf(_ball_pos.y * 0.30, -3.4, 3.4)
	return Vector2(own_goal.x + dir * advance, target_lateral)


func _dribble_target(agent: Agent) -> Vector2:
	var dir := _attack_dir(agent.team)
	var goal := Vector2(dir * (HALF_LENGTH - 1.5), 0.0)
	var to_goal := goal - agent.pos
	var distance := to_goal.length()
	if distance < 0.01:
		return agent.pos

	var target := agent.pos + (to_goal / distance) * 8.0
	var opponent_index := _nearest_opponent_index_to_position(agent.pos, 1 - agent.team)
	if opponent_index >= 0:
		var opponent: Agent = _agents[opponent_index]
		var to_opponent := opponent.pos - agent.pos
		if to_opponent.length() < 6.0:
			var side := Vector2(-to_opponent.y, to_opponent.x).normalized()
			if side.dot(to_goal) < 0.0:
				side = -side
			target += side * clampf(6.0 - to_opponent.length(), 0.0, 4.0) * 1.2
			target -= to_opponent.normalized() * 0.8

	if distance < 24.0:
		var shooting_point := Vector2(
			dir * (HALF_LENGTH - 6.0),
			clampf(agent.pos.y * 0.6, -8.0, 8.0)
		)
		target = target.lerp(shooting_point, 0.5)

	target.x = clampf(target.x, -HALF_LENGTH + 1.5, HALF_LENGTH - 1.5)
	target.y = clampf(target.y, -HALF_WIDTH + 1.5, HALF_WIDTH - 1.5)
	return target


func _agent_max_speed(agent: Agent) -> float:
	var speed := 4.2 + 2.3 * agent.pace
	if agent.is_gk:
		if _ball_in_flight and _flight_kind == "shot" and _flight_team != agent.team:
			speed = 7.2 + 1.8 * agent.pace
		else:
			speed = 4.0 + 2.0 * agent.pace
	elif _ball_owner == agent.index:
		speed = 4.9 + 2.3 * agent.pace
	elif agent.state == AIState.PRESS:
		speed = 5.0 + 2.7 * agent.pace
	elif _ball_in_flight and _flight_receiver == agent.index:
		speed = 5.2 + 2.5 * agent.pace
	elif agent.role == "FWD":
		if _ball_in_flight and _flight_team == agent.team:
			speed = 5.2 + 2.8 * agent.pace
		elif _ball_owner >= 0 and _agents[_ball_owner].team == agent.team:
			speed = 5.2 + 2.8 * agent.pace
	var fatigue_factor := 1.0 - FATIGUE_SPEED_PENALTY * clampf(agent.fatigue, 0.0, 1.0)
	return speed * fatigue_factor


func _move_agents(dt: float) -> void:
	for i in range(_agents.size()):
		var agent: Agent = _agents[i]
		var max_speed := _agent_max_speed(agent)
		var desired := Vector2.ZERO

		if not (_restart_active and i == _restart_holder):
			var to_target := agent.target - agent.pos
			var distance := to_target.length()
			if distance > 0.12:
				var speed_scale := clampf(distance / 1.2, 0.0, 1.0)
				desired = (to_target / distance) * max_speed * speed_scale

			for j in range(_agents.size()):
				if j == i:
					continue
				var other: Agent = _agents[j]
				var offset := agent.pos - other.pos
				var offset_length := offset.length()
				if offset_length > 0.001 and offset_length < PLAYER_SEPARATION:
					desired += (offset / offset_length) * (PLAYER_SEPARATION - offset_length) * 2.4

			if desired.length() > max_speed:
				desired = desired.normalized() * max_speed

		var blend := clampf(10.0 * dt, 0.0, 1.0)
		agent.vel = agent.vel.lerp(desired, blend)
		if agent.vel.length_squared() < 0.001:
			agent.vel = Vector2.ZERO

		agent.pos += agent.vel * dt
		agent.pos.x = clampf(agent.pos.x, -HALF_LENGTH + 0.7, HALF_LENGTH - 0.7)
		agent.pos.y = clampf(agent.pos.y, -HALF_WIDTH + 0.7, HALF_WIDTH - 0.7)
		agent.node.position = Vector3(agent.pos.x, 0.0, agent.pos.y)

		var exertion := clampf(agent.vel.length() / 7.5, 0.0, 1.0)
		agent.fatigue = minf(1.0, agent.fatigue + dt * (FATIGUE_BASE_RATE + FATIGUE_SPRINT_RATE * exertion))

		var face := agent.vel
		if face.length_squared() < 0.04:
			if _ball_owner == i:
				face = Vector2(_attack_dir(agent.team), 0.0)
			else:
				face = _ball_pos - agent.pos
		if face.length_squared() > 0.0001:
			agent.node.rotation.y = atan2(face.x, face.y)


func _push_ball_visual() -> void:
	if _football == null:
		return
	if _football.has_method("set_simulated_position"):
		_football.set_simulated_position(_ball_pos, _ball_altitude)
	else:
		_football.position = Vector3(_ball_pos.x, _ball_altitude, _ball_pos.y)
