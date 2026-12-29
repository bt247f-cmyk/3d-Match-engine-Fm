extends SceneTree

const AUDIO_SCRIPT = preload("res://scripts/StadiumAudio.gd")
const HUD_SCENE = preload("res://scenes/MatchHUD.tscn")
const PITCH_SCENE = preload("res://scenes/MatchPitch.tscn")
const TEST_AUDIO_CFG := "user://audio_probe_settings.cfg"
const STADIUM_BUSES := ["StadiumCrowd", "CrowdAmbience", "CrowdReactions", "HomeChants", "AwayChants"]


class MockSimulation extends RefCounted:
	signal match_event(event_type: String, team: int, player_number: int, other_number: int)
	signal match_finished()

	var home_score := 0
	var away_score := 0
	var simulation_speed := 1.0
	var match_time := 0.0
	var is_paused := false
	var is_finished := false
	var attack_pressure := 0.0
	var possession := [50, 50]
	var shot_events: Array = []

	func get_clock_text() -> String:
		return "0:00"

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
		shot_events.clear()

	func get_attack_pressure() -> float:
		return attack_pressure

	func get_possession_percent(team: int) -> int:
		if team < 0 or team > 1:
			return 50
		return int(possession[team])

	func get_shot_events() -> Array:
		return shot_events.duplicate(true)

	func get_shots(_team: int) -> int:
		return 0

	func get_shots_on_target(_team: int) -> int:
		return 0

	func get_pass_accuracy(_team: int) -> int:
		return 0

	func get_xg(_team: int) -> float:
		return 0.0

	func get_goalscorers() -> Array:
		return []

	func get_formation(_team: int) -> String:
		return "4-3-3"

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
	_cleanup()

	_test_streams_and_buses(failures)
	_test_ambience_and_reactions(failures)
	_test_chants(failures)
	_test_mute_and_hud(failures)
	_test_match_pitch_integration(failures)

	_cleanup()
	_set_bus_mutes(false)
	print("AUDIO_PROBE failures=%d" % failures.size())
	if failures.is_empty():
		print("AUDIO_PROBE PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _new_audio(simulation, config_path: String = TEST_AUDIO_CFG):
	var audio = AUDIO_SCRIPT.new()
	root.add_child(audio)
	audio.setup(simulation, config_path)
	return audio


func _free_node(node) -> void:
	root.remove_child(node)
	node.free()


func _cleanup() -> void:
	if FileAccess.file_exists(TEST_AUDIO_CFG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_AUDIO_CFG))


func _set_bus_mutes(muted: bool) -> void:
	for bus_name in STADIUM_BUSES:
		var index := AudioServer.get_bus_index(String(bus_name))
		if index >= 0:
			AudioServer.set_bus_mute(index, muted)


func _test_streams_and_buses(failures: Array[String]) -> void:
	var simulation := MockSimulation.new()
	var audio = _new_audio(simulation)

	for bus_name in STADIUM_BUSES:
		var index := audio.get_bus_index(String(bus_name))
		if index < 0 or AudioServer.get_bus_index(String(bus_name)) < 0:
			failures.append("audio bus %s was not created" % String(bus_name))
			continue
		if String(bus_name) != "StadiumCrowd" and String(AudioServer.get_bus_send(index)) != "StadiumCrowd":
			failures.append("bus %s was not routed to StadiumCrowd" % String(bus_name))

	var ambience: AudioStreamWAV = audio.get_ambience_stream()
	if ambience == null:
		failures.append("ambience stream was missing")
	else:
		if ambience.data.size() < 2000:
			failures.append("ambience stream data was empty")
		if ambience.loop_mode != AudioStreamWAV.LOOP_FORWARD:
			failures.append("ambience stream did not loop")
		if ambience.loop_end <= 0:
			failures.append("ambience loop end was not set")
	var home_chant: AudioStreamWAV = audio.get_chant_stream(0)
	var away_chant: AudioStreamWAV = audio.get_chant_stream(1)
	if home_chant == null or away_chant == null:
		failures.append("chant streams were missing")
	else:
		if home_chant.data.size() < 2000 or away_chant.data.size() < 2000:
			failures.append("chant streams were empty")
		if home_chant.data == away_chant.data:
			failures.append("home and away chants were identical")
		if home_chant.loop_mode != AudioStreamWAV.LOOP_DISABLED:
			failures.append("home chant should play once per trigger")

	var roar_player: AudioStreamPlayer = audio._roar_player
	var gasp_player: AudioStreamPlayer = audio._gasp_player
	if roar_player == null or gasp_player == null:
		failures.append("roar or gasp player was missing")
	else:
		if roar_player.stream == null or gasp_player.stream == null:
			failures.append("roar or gasp stream was missing")
		if roar_player.bus != "CrowdReactions" or gasp_player.bus != "CrowdReactions":
			failures.append("reaction players were routed to the wrong buses")
	if audio._ambience_player == null or audio._ambience_player.bus != "CrowdAmbience":
		failures.append("ambience player was routed to the wrong bus")
	if audio._home_chant_player == null or audio._home_chant_player.bus != "HomeChants":
		failures.append("home chant player was routed to the wrong bus")
	if audio._away_chant_player == null or audio._away_chant_player.bus != "AwayChants":
		failures.append("away chant player was routed to the wrong bus")

	_free_node(audio)


func _test_ambience_and_reactions(failures: Array[String]) -> void:
	var simulation := MockSimulation.new()
	var audio = _new_audio(simulation)
	audio._chant_schedule_timer = 9999.0

	simulation.attack_pressure = 0.0
	for step in range(70):
		audio._process(0.1)
	var base_level: float = audio.get_bus_level("CrowdAmbience")
	var base_db := AudioServer.get_bus_volume_db(audio.get_bus_index("CrowdAmbience"))
	if base_level < 0.25 or base_level > 0.4:
		failures.append("idle ambience level was %.2f" % base_level)

	simulation.attack_pressure = 1.0
	for step in range(70):
		audio._process(0.1)
	var high_level: float = audio.get_bus_level("CrowdAmbience")
	var high_db := AudioServer.get_bus_volume_db(audio.get_bus_index("CrowdAmbience"))
	if high_level < base_level + 0.3:
		failures.append("ambience did not rise with attacking play: %.2f -> %.2f" % [base_level, high_level])
	if high_db <= base_db + 3.0:
		failures.append("ambience bus volume did not rise in decibels")
	if audio.get_ambience_target() < 0.65:
		failures.append("attacking ambience target was too low")

	simulation.attack_pressure = 0.0
	simulation.is_paused = true
	for step in range(70):
		audio._process(0.1)
	if audio.get_ambience_target() > 0.15:
		failures.append("paused ambience target was not damped")
	if audio.get_bus_level("CrowdAmbience") > 0.16:
		failures.append("paused ambience level was not faded down")

	simulation.is_paused = false
	simulation.is_finished = true
	for step in range(70):
		audio._process(0.1)
	if audio.get_bus_level("CrowdAmbience") > 0.03:
		failures.append("ambience did not fade out at full time")
	if audio.get_bus_level("CrowdReactions") > 0.03:
		failures.append("reaction bus did not fade out at full time")

	simulation.is_finished = false
	for step in range(60):
		audio._process(0.1)
	var home_chant_before: int = audio.get_home_chant_count()
	simulation.match_event.emit("goal", 0, 9, 0)
	if audio.get_goal_reactions() != 1:
		failures.append("goal did not trigger the roar layer")
	if audio.get_last_reaction() != "goal":
		failures.append("goal reaction was recorded as %s" % audio.get_last_reaction())
	audio._process(0.1)
	if audio.get_ambience_target() < 0.45:
		failures.append("goal excitement did not swell the crowd")
	for step in range(12):
		audio._process(0.1)
	if audio.get_home_chant_count() <= home_chant_before:
		failures.append("scoring goal did not trigger the home chant")
	if audio.get_last_reaction() != "chant_home":
		failures.append("goal chant reaction was %s" % audio.get_last_reaction())

	simulation.match_event.emit("save", 1, 1, 9)
	if audio.get_gasp_count() != 1:
		failures.append("save did not trigger a gasp")
	if audio.get_last_reaction() != "save":
		failures.append("save reaction was recorded as %s" % audio.get_last_reaction())

	simulation.shot_events.append({"team": 0, "x": 14.0, "z": 2.0, "outcome": "miss"})
	for step in range(8):
		audio._process(0.1)
	if audio.get_near_miss_count() != 1:
		failures.append("wide shot did not trigger a near-miss gasp")
	if audio.get_gasp_count() != 2:
		failures.append("near miss did not reuse the gasp layer")
	if audio.get_last_reaction() != "near_miss":
		failures.append("near-miss reaction was %s" % audio.get_last_reaction())

	simulation.shot_events.append({"team": 0, "x": 8.0, "z": 1.0, "outcome": "save"})
	for step in range(8):
		audio._process(0.1)
	if audio.get_near_miss_count() != 1:
		failures.append("saved shot was counted as a near miss")

	simulation.match_event.emit("shot", 0, 9, 0)
	if audio.get_last_reaction() != "shot":
		failures.append("shot event did not register with the crowd")
	audio._process(0.1)
	if audio.get_ambience_target() < base_level + 0.1:
		failures.append("shot did not lift the crowd intensity")

	_free_node(audio)


func _test_chants(failures: Array[String]) -> void:
	var simulation := MockSimulation.new()
	var audio = _new_audio(simulation)

	audio.trigger_chant(0)
	if audio.get_home_chant_count() != 1 or audio.get_last_reaction() != "chant_home":
		failures.append("home chant did not trigger")
	if not audio.is_chant_active(0) or audio.is_chant_active(1):
		failures.append("home chant activity state was wrong")
	var home_stream: AudioStreamWAV = audio.get_chant_stream(0)
	var away_stream: AudioStreamWAV = audio.get_chant_stream(1)
	if home_stream == null or away_stream == null or home_stream.data == away_stream.data:
		failures.append("home and away chant streams were not distinct")
	for step in range(10):
		audio._process(0.1)
	if audio.get_bus_level("HomeChants") < 0.6:
		failures.append("home chant bus did not fade in")
	if audio.get_bus_level("AwayChants") > 0.08:
		failures.append("away chant bus rose without an away chant")

	audio.trigger_chant(1)
	if audio.get_away_chant_count() != 1 or audio.get_last_reaction() != "chant_away":
		failures.append("away chant did not trigger")
	for step in range(10):
		audio._process(0.1)
	if audio.get_bus_level("AwayChants") < 0.6:
		failures.append("away chant bus did not fade in")

	for step in range(45):
		audio._process(0.1)
	if audio.is_chant_active(0) or audio.is_chant_active(1):
		failures.append("chants did not finish")
	if audio.get_bus_level("HomeChants") > 0.05 or audio.get_bus_level("AwayChants") > 0.05:
		failures.append("chant buses did not fade out")

	audio._chant_schedule_timer = 0.05
	simulation.possession = [70, 30]
	audio._process(0.1)
	if audio.get_home_chant_count() != 2:
		failures.append("possession did not schedule the home chant")
	if audio._chant_schedule_timer < 5.0:
		failures.append("chant schedule timer was not reset")

	_free_node(audio)


func _test_mute_and_hud(failures: Array[String]) -> void:
	_cleanup()
	var simulation := MockSimulation.new()
	var audio = _new_audio(simulation)
	if audio.is_muted():
		failures.append("audio started muted without a saved setting")
	if AudioServer.is_bus_mute(audio.get_bus_index("StadiumCrowd")):
		failures.append("stadium bus started muted")

	var hud = HUD_SCENE.instantiate()
	root.add_child(hud)
	hud.setup(simulation, null, "HOME", "AWAY", false, audio)
	var mute_button: Button = hud.find_child("MuteButton", true, false)
	if mute_button == null:
		failures.append("HUD mute button is missing")
	else:
		if mute_button.text != "Crowd On":
			failures.append("mute button started as %s" % mute_button.text)
		var changes: Array = []
		audio.mute_changed.connect(func(muted: bool): changes.append(muted))
		mute_button.pressed.emit()
		if not audio.is_muted():
			failures.append("mute button did not mute the crowd audio")
		if mute_button.text != "Crowd Off":
			failures.append("mute button text was %s while muted" % mute_button.text)
		if not AudioServer.is_bus_mute(audio.get_bus_index("StadiumCrowd")):
			failures.append("mute button did not mute the stadium bus")
		if not AudioServer.is_bus_mute(audio.get_bus_index("CrowdAmbience")):
			failures.append("mute button did not mute the ambience bus")
		if changes.size() != 1 or not bool(changes[0]):
			failures.append("mute_changed signal did not report muting")
		var saved := ConfigFile.new()
		if saved.load(TEST_AUDIO_CFG) != OK:
			failures.append("mute setting was not persisted")
		elif not bool(saved.get_value("audio", "muted", false)):
			failures.append("persisted mute setting was not true")

		mute_button.pressed.emit()
		if audio.is_muted():
			failures.append("mute button did not unmute the crowd audio")
		if mute_button.text != "Crowd On":
			failures.append("mute button text was %s after unmuting" % mute_button.text)
		if AudioServer.is_bus_mute(audio.get_bus_index("StadiumCrowd")):
			failures.append("stadium bus stayed muted after unmuting")
		if changes.size() != 2 or bool(changes[1]):
			failures.append("mute_changed signal did not report unmuting")
		if saved.load(TEST_AUDIO_CFG) != OK or bool(saved.get_value("audio", "muted", true)):
			failures.append("persisted mute setting was not cleared")

		mute_button.pressed.emit()
		if not audio.is_muted():
			failures.append("could not mute again before reloading")

	_free_node(hud)
	_free_node(audio)

	var simulation_reloaded := MockSimulation.new()
	var audio_reloaded = _new_audio(simulation_reloaded)
	if not audio_reloaded.is_muted():
		failures.append("saved mute setting was not restored")
	if not AudioServer.is_bus_mute(audio_reloaded.get_bus_index("StadiumCrowd")):
		failures.append("restored mute setting was not applied to the buses")

	var hud_reloaded = HUD_SCENE.instantiate()
	root.add_child(hud_reloaded)
	hud_reloaded.setup(simulation_reloaded, null, "HOME", "AWAY", false, audio_reloaded)
	var reloaded_button: Button = hud_reloaded.find_child("MuteButton", true, false)
	if reloaded_button == null or reloaded_button.text != "Crowd Off":
		failures.append("HUD did not restore the remembered mute state")
	else:
		reloaded_button.pressed.emit()
		if audio_reloaded.is_muted():
			failures.append("HUD mute button did not unmute after restoring")
		if reloaded_button.text != "Crowd On":
			failures.append("HUD mute button did not refresh after unmuting")

	_free_node(hud_reloaded)
	audio_reloaded.set_muted(false, false)
	_free_node(audio_reloaded)


func _test_match_pitch_integration(failures: Array[String]) -> void:
	var pitch = PITCH_SCENE.instantiate()
	root.add_child(pitch)
	pitch._ready()
	if pitch._setup_screen == null:
		failures.append("match pitch did not open the setup screen")
		_free_node(pitch)
		return

	pitch._setup_screen.kick_off_requested.emit({
		"home_name": "Rovers",
		"away_name": "United",
		"home_color": "#15803d",
		"away_color": "#facc15",
		"home_formation": "4-3-3",
		"away_formation": "4-4-2",
		"home_pressing": "balanced",
		"away_pressing": "balanced",
		"match_minutes": 45,
		"simulation_speed": 1,
	})

	if pitch.stadium_audio == null:
		failures.append("match pitch did not create the stadium audio")
	if pitch.match_hud == null:
		failures.append("match pitch did not create the HUD")
	else:
		if pitch.match_hud.get("_audio") != pitch.stadium_audio:
			failures.append("HUD was not given the stadium audio controller")
		if pitch.match_hud.find_child("MuteButton", true, false) == null:
			failures.append("match HUD is missing its mute toggle")

	if pitch.simulation != null and pitch.stadium_audio != null:
		pitch.simulation._ball_pos = Vector2.ZERO
		var low_pressure: float = pitch.simulation.get_attack_pressure()
		pitch.simulation._ball_pos = Vector2(45.0, 0.0)
		var high_pressure: float = pitch.simulation.get_attack_pressure()
		if low_pressure > 0.05:
			failures.append("center ball produced attacking pressure %.2f" % low_pressure)
		if high_pressure < 0.7:
			failures.append("advanced ball produced only %.2f attacking pressure" % high_pressure)
		pitch.simulation._ball_pos = Vector2.ZERO

		pitch.simulation.match_event.emit("goal", 0, 9, 0)
		if pitch.stadium_audio.get_goal_reactions() < 1:
			failures.append("match events were not connected to the stadium audio")
		pitch.simulation.match_event.emit("save", 1, 1, 9)
		if pitch.stadium_audio.get_gasp_count() < 1:
			failures.append("save events were not connected to the stadium audio")

		pitch.stadium_audio.set_muted(true, false)
		var mute_button: Button = pitch.match_hud.find_child("MuteButton", true, false) if pitch.match_hud != null else null
		if mute_button != null and mute_button.text != "Crowd Off":
			failures.append("match HUD did not follow the mute state")
		pitch.stadium_audio.set_muted(false, false)

	_free_node(pitch)
