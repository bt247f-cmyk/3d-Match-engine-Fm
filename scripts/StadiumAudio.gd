extends Node

signal mute_changed(muted: bool)

const MIX_RATE := 22050
const BUS_PARENT := "StadiumCrowd"
const BUS_AMBIENCE := "CrowdAmbience"
const BUS_REACTIONS := "CrowdReactions"
const BUS_HOME_CHANTS := "HomeChants"
const BUS_AWAY_CHANTS := "AwayChants"
const CHANT_DURATION := 2.4
const NEAR_MISS_DELAY := 0.4
const DEFAULT_SAVE_PATH := "user://audio_settings.cfg"

static var _stream_cache: Dictionary = {}

var save_path := DEFAULT_SAVE_PATH

var _simulation
var _muted := false
var _bus_indices: Dictionary = {}
var _layer_levels: Dictionary = {}
var _layer_targets: Dictionary = {}

var _ambience_player: AudioStreamPlayer
var _roar_player: AudioStreamPlayer
var _gasp_player: AudioStreamPlayer
var _home_chant_player: AudioStreamPlayer
var _away_chant_player: AudioStreamPlayer
var _home_chant_stream: AudioStreamWAV
var _away_chant_stream: AudioStreamWAV

var _excitement := 0.0
var _goal_reactions := 0
var _gasp_count := 0
var _near_miss_count := 0
var _home_chant_count := 0
var _away_chant_count := 0
var _last_reaction := "idle"
var _chant_timers: Array = [0.0, 0.0]
var _chant_schedule_timer := 8.0
var _next_chant_team := 0
var _seen_shot_events := 0
var _near_miss_timer := -1.0
var _goal_chant_timer := -1.0
var _goal_chant_team := 0
var _last_match_time := 0.0
var _built_players := false
var _chant_rng: RandomNumberGenerator


func setup(simulation_node, config_path: String = "") -> void:
	if not config_path.is_empty():
		save_path = config_path
	_ensure_buses()
	_init_layers()
	_ensure_players()
	_simulation = simulation_node
	_reset_match_state_tracking()
	_connect_simulation()
	_seen_shot_events = _get_shot_events().size()
	_last_match_time = _get_match_time()
	_muted = _load_muted()
	_apply_mute_to_buses()
	if _ambience_player != null and _ambience_player.is_inside_tree():
		_ambience_player.play()


func _process(delta: float) -> void:
	if _simulation == null:
		return
	_check_match_restart()
	_update_timers(delta)
	_update_shot_polling()
	_update_layer_targets()
	_update_layer_levels(delta)


func _connect_simulation() -> void:
	if _simulation == null:
		return
	if _simulation.has_signal("match_event"):
		if not _simulation.match_event.is_connected(_on_match_event):
			_simulation.match_event.connect(_on_match_event)
	if _simulation.has_signal("match_finished"):
		if not _simulation.match_finished.is_connected(_on_match_finished):
			_simulation.match_finished.connect(_on_match_finished)


func _reset_match_state_tracking() -> void:
	_excitement = 0.0
	_chant_timers = [0.0, 0.0]
	_chant_schedule_timer = 8.0
	_next_chant_team = 0
	_near_miss_timer = -1.0
	_goal_chant_timer = -1.0
	_goal_chant_team = 0
	_last_reaction = "idle"
	if _home_chant_player != null:
		_home_chant_player.stop()
	if _away_chant_player != null:
		_away_chant_player.stop()


func _get_match_time() -> float:
	if _simulation == null:
		return 0.0
	var value = _simulation.get("match_time")
	if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
		return float(value)
	return 0.0


func _check_match_restart() -> void:
	var match_time := _get_match_time()
	if match_time + 1.0 < _last_match_time:
		_reset_match_state_tracking()
		_seen_shot_events = _get_shot_events().size()
	_last_match_time = match_time


func _update_timers(delta: float) -> void:
	_excitement = maxf(0.0, _excitement - delta * 0.62)

	var finished: bool = _simulation.get("is_finished") == true
	var paused: bool = _simulation.get("is_paused") == true
	var live := not finished and not paused

	if _goal_chant_timer >= 0.0:
		_goal_chant_timer -= delta
		if _goal_chant_timer <= 0.0:
			_goal_chant_timer = -1.0
			if live:
				trigger_chant(_goal_chant_team)

	for team in [0, 1]:
		var team_index := int(team)
		if float(_chant_timers[team_index]) > 0.0:
			_chant_timers[team_index] = maxf(0.0, float(_chant_timers[team_index]) - delta)
			if float(_chant_timers[team_index]) <= 0.0:
				_stop_chant_player(team_index)

	if live:
		_chant_schedule_timer -= delta
		if _chant_schedule_timer <= 0.0:
			_schedule_next_chant()

	if _near_miss_timer >= 0.0:
		_near_miss_timer -= delta
		if _near_miss_timer <= 0.0:
			_near_miss_timer = -1.0
			if not finished:
				_play_gasp("near_miss")


func _schedule_next_chant() -> void:
	var home_possession := 50
	if _simulation.has_method("get_possession_percent"):
		home_possession = int(_simulation.get_possession_percent(0))
	var team := _next_chant_team
	if home_possession > 52:
		team = 0
	elif home_possession < 48:
		team = 1
	_next_chant_team = 1 - team
	trigger_chant(team)
	_chant_schedule_timer = 10.0 + _get_chant_rng().randf() * 5.0


func _get_chant_rng() -> RandomNumberGenerator:
	if _chant_rng == null:
		_chant_rng = RandomNumberGenerator.new()
		_chant_rng.randomize()
	return _chant_rng


func _update_shot_polling() -> void:
	var events := _get_shot_events()
	if events.size() < _seen_shot_events:
		_seen_shot_events = events.size()
	while _seen_shot_events < events.size():
		var event = events[_seen_shot_events]
		_seen_shot_events += 1
		if event is Dictionary:
			var outcome := String((event as Dictionary).get("outcome", ""))
			if outcome == "miss":
				_near_miss_timer = NEAR_MISS_DELAY


func _update_layer_targets() -> void:
	var finished: bool = _simulation.get("is_finished") == true
	var paused: bool = _simulation.get("is_paused") == true
	var ambience_target := 0.0
	var reaction_target := 0.0

	if finished:
		ambience_target = 0.0
		reaction_target = 0.0
	elif paused:
		ambience_target = 0.1
		reaction_target = 0.3
	else:
		var pressure := 0.0
		if _simulation.has_method("get_attack_pressure"):
			pressure = clampf(float(_simulation.get_attack_pressure()), 0.0, 1.0)
		ambience_target = clampf(0.30 + 0.42 * pressure + 0.22 * _excitement, 0.0, 1.0)
		reaction_target = 1.0

	_layer_targets[BUS_AMBIENCE] = ambience_target
	_layer_targets[BUS_REACTIONS] = reaction_target

	for team in [0, 1]:
		var team_index := int(team)
		var bus_name := BUS_HOME_CHANTS if team_index == 0 else BUS_AWAY_CHANTS
		var chant_target := 0.0
		if not finished and not paused and float(_chant_timers[team_index]) > 0.0:
			chant_target = 1.0
		_layer_targets[bus_name] = chant_target


func _update_layer_levels(delta: float) -> void:
	for bus_name in _layer_targets.keys():
		var key := String(bus_name)
		var current := float(_layer_levels.get(key, 0.0))
		var target := float(_layer_targets[key])
		var speed := 0.9
		if key == BUS_REACTIONS:
			speed = 2.6
		var next := move_toward(current, target, delta * speed)
		_layer_levels[key] = next
		_apply_bus_level(key, next)


func _on_match_event(event_type: String, team: int, _player_number: int, _other_number: int) -> void:
	match event_type:
		"goal":
			_play_roar(team)
		"save":
			_play_gasp("save")
		"shot":
			_excitement = maxf(_excitement, 0.62)
			_last_reaction = "shot"
		"cross":
			_excitement = maxf(_excitement, 0.38)
		_:
			pass


func _on_match_finished() -> void:
	_excitement = 0.0
	_goal_chant_timer = -1.0


func _play_roar(team: int) -> void:
	_goal_reactions += 1
	_excitement = 1.0
	_last_reaction = "goal"
	_goal_chant_timer = 0.9
	_goal_chant_team = 0 if team != 1 else 1
	if _roar_player != null:
		_stop_and_play(_roar_player)


func _play_gasp(reason: String) -> void:
	_gasp_count += 1
	if reason == "near_miss":
		_near_miss_count += 1
		_last_reaction = "near_miss"
	else:
		_last_reaction = "save"
	_excitement = maxf(_excitement, 0.48)
	if _gasp_player != null:
		_stop_and_play(_gasp_player)


func trigger_chant(team: int) -> void:
	if team < 0 or team > 1:
		return
	var team_index := int(team)
	_chant_timers[team_index] = CHANT_DURATION
	if team_index == 0:
		_home_chant_count += 1
		_last_reaction = "chant_home"
		if _home_chant_player != null:
			_stop_and_play(_home_chant_player)
	else:
		_away_chant_count += 1
		_last_reaction = "chant_away"
		if _away_chant_player != null:
			_stop_and_play(_away_chant_player)


func _stop_and_play(player: AudioStreamPlayer) -> void:
	player.stop()
	if player.is_inside_tree():
		player.play()


func _stop_chant_player(team: int) -> void:
	if team == 0 and _home_chant_player != null:
		_home_chant_player.stop()
	elif team == 1 and _away_chant_player != null:
		_away_chant_player.stop()


func is_chant_active(team: int) -> bool:
	if team < 0 or team > 1:
		return false
	return float(_chant_timers[team]) > 0.0


func set_muted(value: bool, persist: bool = true) -> void:
	var changed := _muted != value
	_muted = value
	_apply_mute_to_buses()
	if persist:
		_save_muted()
	if changed:
		mute_changed.emit(_muted)


func toggle_muted() -> bool:
	set_muted(not _muted)
	return _muted


func is_muted() -> bool:
	return _muted


func get_goal_reactions() -> int:
	return _goal_reactions


func get_gasp_count() -> int:
	return _gasp_count


func get_near_miss_count() -> int:
	return _near_miss_count


func get_home_chant_count() -> int:
	return _home_chant_count


func get_away_chant_count() -> int:
	return _away_chant_count


func get_last_reaction() -> String:
	return _last_reaction


func get_ambience_target() -> float:
	return float(_layer_targets.get(BUS_AMBIENCE, 0.0))


func get_bus_level(bus_name: String) -> float:
	return float(_layer_levels.get(bus_name, 0.0))


func get_bus_index(bus_name: String) -> int:
	return int(_bus_indices.get(bus_name, -1))


func get_ambience_stream() -> AudioStreamWAV:
	if _ambience_player != null:
		return _ambience_player.stream as AudioStreamWAV
	return null


func get_chant_stream(team: int) -> AudioStreamWAV:
	if team == 0:
		return _home_chant_stream
	if team == 1:
		return _away_chant_stream
	return null


func _ensure_buses() -> void:
	_bus_indices.clear()
	var parent_index := _ensure_single_bus(BUS_PARENT, "Master")
	_bus_indices[BUS_PARENT] = parent_index
	for bus_name in [BUS_AMBIENCE, BUS_REACTIONS, BUS_HOME_CHANTS, BUS_AWAY_CHANTS]:
		var name_string := String(bus_name)
		_bus_indices[name_string] = _ensure_single_bus(name_string, BUS_PARENT)


func _ensure_single_bus(bus_name: String, send_target: String) -> int:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		index = AudioServer.bus_count
		AudioServer.add_bus(index)
		AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, send_target)
	return index


func _init_layers() -> void:
	_layer_levels = {
		BUS_AMBIENCE: 0.0,
		BUS_REACTIONS: 1.0,
		BUS_HOME_CHANTS: 0.0,
		BUS_AWAY_CHANTS: 0.0,
	}
	_layer_targets = {
		BUS_AMBIENCE: 0.30,
		BUS_REACTIONS: 1.0,
		BUS_HOME_CHANTS: 0.0,
		BUS_AWAY_CHANTS: 0.0,
	}
	for bus_name in _layer_levels.keys():
		var key := String(bus_name)
		_apply_bus_level(key, float(_layer_levels[key]))


func _apply_bus_level(bus_name: String, level: float) -> void:
	if not _bus_indices.has(bus_name):
		return
	var index := int(_bus_indices[bus_name])
	var clamped := clampf(level, 0.0001, 1.2)
	AudioServer.set_bus_volume_db(index, linear_to_db(clamped))


func _apply_mute_to_buses() -> void:
	for bus_name in _bus_indices.keys():
		var index := int(_bus_indices[bus_name])
		AudioServer.set_bus_mute(index, _muted)


func _load_muted() -> bool:
	var config := ConfigFile.new()
	if config.load(save_path) != OK:
		return false
	return bool(config.get_value("audio", "muted", false))


func _save_muted() -> void:
	var config := ConfigFile.new()
	config.load(save_path)
	config.set_value("audio", "muted", _muted)
	config.save(save_path)


func _ensure_players() -> void:
	if _built_players:
		return
	_built_players = true
	var ambience_stream := _get_stream_cached("ambience")
	_home_chant_stream = _get_stream_cached("chant_home")
	_away_chant_stream = _get_stream_cached("chant_away")

	_ambience_player = _make_player("AmbiencePlayer", BUS_AMBIENCE, ambience_stream, -4.0)
	add_child(_ambience_player)
	_roar_player = _make_player("RoarPlayer", BUS_REACTIONS, _get_stream_cached("roar"), -2.0)
	add_child(_roar_player)
	_gasp_player = _make_player("GaspPlayer", BUS_REACTIONS, _get_stream_cached("gasp"), -2.0)
	add_child(_gasp_player)
	_home_chant_player = _make_player("HomeChantPlayer", BUS_HOME_CHANTS, _home_chant_stream, -3.0)
	add_child(_home_chant_player)
	_away_chant_player = _make_player("AwayChantPlayer", BUS_AWAY_CHANTS, _away_chant_stream, -3.0)
	add_child(_away_chant_player)


func _make_player(
	node_name: String,
	bus_name: String,
	stream: AudioStream,
	volume: float
) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = node_name
	player.bus = bus_name
	player.stream = stream
	player.volume_db = volume
	return player


func _get_shot_events() -> Array:
	if _simulation != null and _simulation.has_method("get_shot_events"):
		var events = _simulation.get_shot_events()
		if events is Array:
			return events as Array
	return []


func _get_stream_cached(key: String) -> AudioStreamWAV:
	if _stream_cache.has(key):
		return _stream_cache[key] as AudioStreamWAV
	var stream: AudioStreamWAV
	match key:
		"ambience":
			stream = _make_ambience_stream()
		"roar":
			stream = _make_roar_stream()
		"gasp":
			stream = _make_gasp_stream()
		"chant_home":
			stream = _make_chant_stream(0)
		"chant_away":
			stream = _make_chant_stream(1)
		_:
			stream = _make_ambience_stream()
	_stream_cache[key] = stream
	return stream


func _samples_to_stream(samples: PackedFloat32Array, looped: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for index in range(samples.size()):
		var value := int(round(clampf(samples[index], -1.0, 1.0) * 32767.0))
		if value < 0:
			value += 65536
		bytes[2 * index] = value & 0xFF
		bytes[2 * index + 1] = (value >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = bytes
	if looped:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	else:
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _make_ambience_stream() -> AudioStreamWAV:
	var duration := 2.4
	var frames := int(float(MIX_RATE) * duration)
	var samples := PackedFloat32Array()
	samples.resize(frames)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9127
	var low := 0.0
	var band := 0.0
	var high := 0.0
	for index in range(frames):
		var t := float(index) / float(MIX_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		low = low * 0.985 + white * 0.015
		band = band * 0.86 + white * 0.14
		high = high * 0.55 + white * 0.45
		var swell := 0.78 + 0.14 * sin(TAU * 0.21 * t) + 0.08 * sin(TAU * 0.53 * t + 1.1)
		var distant_pulse := 0.06 * sin(TAU * 1.35 * t) * (0.5 + 0.5 * sin(TAU * 0.13 * t))
		var value := (low * 2.1 + band * 0.52 + high * 0.10) * swell
		samples[index] = clampf((value + distant_pulse) * 0.65, -1.0, 1.0)
	var fade := int(frames / 10)
	for index in range(fade):
		var f := float(index) / float(fade)
		var tail_index := frames - fade + index
		samples[tail_index] = lerpf(samples[tail_index], samples[index], f)
	return _samples_to_stream(samples, true)


func _make_roar_stream() -> AudioStreamWAV:
	var duration := 2.0
	var frames := int(float(MIX_RATE) * duration)
	var samples := PackedFloat32Array()
	samples.resize(frames)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4471
	var low := 0.0
	var band := 0.0
	var high := 0.0
	for index in range(frames):
		var t := float(index) / float(MIX_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		low = low * 0.97 + white * 0.03
		band = band * 0.78 + white * 0.22
		high = high * 0.42 + white * 0.58
		var attack := smoothstep(0.0, 0.16, t)
		var decay := exp(-maxf(t - 0.55, 0.0) * 2.1)
		var env := attack * decay
		var tone := sin(TAU * 146.8 * t) * 0.08 + sin(TAU * 220.0 * t + 0.6) * 0.06
		var value := (low * 2.4 + band * 0.65 + high * 0.25 + tone) * env
		samples[index] = clampf(value * 0.85, -1.0, 1.0)
	return _samples_to_stream(samples, false)


func _make_gasp_stream() -> AudioStreamWAV:
	var duration := 0.75
	var frames := int(float(MIX_RATE) * duration)
	var samples := PackedFloat32Array()
	samples.resize(frames)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5519
	var band := 0.0
	var phase := 0.0
	for index in range(frames):
		var t := float(index) / float(MIX_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		band = band * 0.58 + white * 0.42
		var env := smoothstep(0.0, 0.06, t) * exp(-maxf(t - 0.08, 0.0) * 4.6)
		var freq := 620.0 - 260.0 * clampf(t / duration, 0.0, 1.0)
		phase += TAU * freq / float(MIX_RATE)
		var voice := sin(phase) * 0.22 + sin(phase * 1.5) * 0.07
		samples[index] = clampf((band * 0.55 + voice) * env * 0.75, -1.0, 1.0)
	return _samples_to_stream(samples, false)


func _make_chant_stream(team: int) -> AudioStreamWAV:
	var duration := 2.6
	var frames := int(float(MIX_RATE) * duration)
	var samples := PackedFloat32Array()
	samples.resize(frames)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7301 if team == 0 else 8917
	var notes: Array = []
	var claps: Array = []
	if team == 0:
		notes = [
			{"start": 0.12, "dur": 0.20, "freq": 392.0, "gain": 0.42},
			{"start": 0.42, "dur": 0.20, "freq": 392.0, "gain": 0.42},
			{"start": 0.72, "dur": 0.20, "freq": 392.0, "gain": 0.44},
			{"start": 1.02, "dur": 1.15, "freq": 523.25, "gain": 0.50},
			{"start": 1.28, "dur": 1.05, "freq": 440.0, "gain": 0.34},
		]
		claps = [0.05, 0.35, 0.65, 0.95, 1.95]
	else:
		notes = [
			{"start": 0.10, "dur": 0.24, "freq": 293.66, "gain": 0.40},
			{"start": 0.52, "dur": 0.24, "freq": 349.23, "gain": 0.42},
			{"start": 0.98, "dur": 0.20, "freq": 293.66, "gain": 0.38},
			{"start": 1.36, "dur": 0.30, "freq": 392.0, "gain": 0.45},
			{"start": 1.78, "dur": 0.55, "freq": 261.63, "gain": 0.42},
		]
		claps = [0.08, 0.50, 0.96, 1.34, 1.76, 2.16]

	for note in notes:
		var note_data: Dictionary = note
		var start := int(float(note_data["start"]) * float(MIX_RATE))
		var length := int(float(note_data["dur"]) * float(MIX_RATE))
		var freq := float(note_data["freq"])
		var gain := float(note_data["gain"])
		var note_duration := float(note_data["dur"])
		for offset in range(length):
			var sample_index := start + offset
			if sample_index >= frames:
				break
			var t := float(offset) / float(MIX_RATE)
			var env := minf(t / 0.035, 1.0) * minf((note_duration - t) / 0.12, 1.0)
			env = maxf(env, 0.0)
			var vibrato := 1.0 + 0.006 * sin(TAU * 5.2 * t)
			var voice := sin(TAU * freq * vibrato * t)
			voice += sin(TAU * (freq * 1.008) * t + 0.8) * 0.6
			voice += sin(TAU * (freq * 0.992) * t + 1.9) * 0.6
			voice += sin(TAU * freq * 2.0 * t) * 0.18
			samples[sample_index] = samples[sample_index] + voice * env * gain * 0.35

	for clap_time in claps:
		var clap_start := int(float(clap_time) * float(MIX_RATE))
		var clap_length := int(0.09 * float(MIX_RATE))
		for offset in range(clap_length):
			var sample_index := clap_start + offset
			if sample_index >= frames:
				break
			var t := float(offset) / float(MIX_RATE)
			var env := exp(-t * 38.0)
			samples[sample_index] = samples[sample_index] + rng.randf_range(-1.0, 1.0) * env * 0.28

	var bed_low := 0.0
	for index in range(frames):
		var white := rng.randf_range(-1.0, 1.0)
		bed_low = bed_low * 0.93 + white * 0.07
		samples[index] = clampf(samples[index] + bed_low * 0.22, -1.0, 1.0)

	return _samples_to_stream(samples, false)
