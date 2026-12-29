extends CanvasLayer

signal return_to_season_requested
signal penalty_shootout_requested

const SHOT_MAP_SCRIPT = preload("res://scripts/ShotMapView.gd")
const ANALYSIS_SCENE = preload("res://scenes/MatchAnalysis.tscn")
const CAMERA_PRESETS := [
	{"id": "tv", "label": "TV Broadcast", "node": "TVBroadcastButton"},
	{"id": "topdown", "label": "Tactical Top-Down", "node": "TopDownButton"},
	{"id": "behind", "label": "Behind Goal", "node": "BehindGoalButton"},
]
const SPEED_OPTIONS := [1.0, 2.0, 4.0]
const FORMATION_OPTIONS := ["4-3-3", "4-4-2", "3-5-2", "4-2-3-1"]
const PRESSING_OPTIONS := [
	{"id": "low", "label": "Low"},
	{"id": "balanced", "label": "Balanced"},
	{"id": "high", "label": "High"},
]

var _simulation
var _camera
var _team_names: Array[String] = ["HOME", "AWAY"]

var _home_label: Label
var _away_label: Label
var _summary_home_label: Label
var _summary_away_label: Label
var _stats_home_header: Label
var _stats_away_header: Label

var _score_label: Label
var _timer_label: Label
var _latest_commentary: Label
var _previous_commentary: Label

var _pause_button: Button
var _pause_overlay: Control
var _summary_overlay: Control
var _tactics_overlay: Control
var _tactics_open := false
var _tactics_team := 0
var _tactics_team_buttons: Array = []
var _formation_buttons: Dictionary = {}
var _pressing_buttons: Dictionary = {}
var _out_option: OptionButton
var _in_option: OptionButton
var _substitute_button: Button
var _substitutions_label: Label
var _tactics_message: Label
var _summary_score_label: Label
var _summary_home_possession: Label
var _summary_away_possession: Label
var _summary_home_shots: Label
var _summary_away_shots: Label
var _summary_home_scorers: Label
var _summary_away_scorers: Label
var _return_to_season_button: Button
var _shootout_button: Button
var _season_mode := false
var _analysis_screen
var _audio
var _muted := false
var _mute_button: Button

var _stats_button: Button
var _stats_overlay: Control
var _stats_open := false
var _stats_refresh_timer := 0.0
var _shot_map_view
var _stats_home_possession: Label
var _stats_away_possession: Label
var _stats_home_shots: Label
var _stats_away_shots: Label
var _stats_home_on_target: Label
var _stats_away_on_target: Label
var _stats_home_pass_accuracy: Label
var _stats_away_pass_accuracy: Label
var _stats_home_xg: Label
var _stats_away_xg: Label

var _speed_buttons: Dictionary = {}
var _camera_buttons: Dictionary = {}

var _idle_button_style: StyleBoxFlat
var _hover_button_style: StyleBoxFlat
var _active_button_style: StyleBoxFlat
var _pressed_button_style: StyleBoxFlat

var _last_home_score := -1
var _last_away_score := -1
var _last_clock_text := ""
var _last_speed := -1.0
var _built := false


func _ready() -> void:
	_ensure_built()


func setup(
	simulation_node,
	camera_node,
	home_name: String = "HOME",
	away_name: String = "AWAY",
	season_mode: bool = false,
	audio_node = null
) -> void:
	_ensure_built()
	_simulation = simulation_node
	_camera = camera_node
	_season_mode = season_mode
	_audio = audio_node
	if _audio != null and _audio.has_signal("mute_changed"):
		if not _audio.mute_changed.is_connected(_on_audio_mute_changed):
			_audio.mute_changed.connect(_on_audio_mute_changed)
	_team_names[0] = _clean_team_name(home_name, "HOME")
	_team_names[1] = _clean_team_name(away_name, "AWAY")
	_apply_team_names()
	_sync_mute_button()
	if _return_to_season_button != null:
		_return_to_season_button.visible = _season_mode

	if _simulation != null and _simulation.has_signal("match_event"):
		if not _simulation.match_event.is_connected(_on_match_event):
			_simulation.match_event.connect(_on_match_event)

	if _simulation != null and _simulation.has_signal("match_finished"):
		if not _simulation.match_finished.is_connected(_on_match_finished):
			_simulation.match_finished.connect(_on_match_finished)

	if _camera != null and _camera.has_signal("preset_changed"):
		if not _camera.preset_changed.is_connected(_on_camera_preset_changed):
			_camera.preset_changed.connect(_on_camera_preset_changed)
		_on_camera_preset_changed(String(_camera.current_preset))

	_sync_scoreboard()
	if _simulation != null:
		_sync_speed_buttons(float(_simulation.simulation_speed))
		_set_stats_open(false)
		_sync_pause_state()
		if _simulation.get("is_finished") == true:
			_on_match_finished()


func _process(delta: float) -> void:
	if _simulation == null:
		return

	var home := int(_simulation.home_score)
	var away := int(_simulation.away_score)
	if home != _last_home_score or away != _last_away_score:
		_last_home_score = home
		_last_away_score = away
		_score_label.text = "%d - %d" % [home, away]

	if _simulation.has_method("get_clock_text"):
		var clock_text := String(_simulation.get_clock_text())
		if clock_text != _last_clock_text:
			_last_clock_text = clock_text
			_timer_label.text = clock_text

	var speed := float(_simulation.simulation_speed)
	if absf(speed - _last_speed) > 0.01:
		_sync_speed_buttons(speed)

	if _stats_open:
		_stats_refresh_timer -= delta
		if _stats_refresh_timer <= 0.0:
			_stats_refresh_timer = 0.2
			_refresh_stats_panel()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_init_styles()
	_build_interface()


func _sync_scoreboard() -> void:
	if _simulation == null:
		return
	var home := int(_simulation.home_score)
	var away := int(_simulation.away_score)
	_last_home_score = home
	_last_away_score = away
	_score_label.text = "%d - %d" % [home, away]
	if _simulation.has_method("get_clock_text"):
		_last_clock_text = String(_simulation.get_clock_text())
		_timer_label.text = _last_clock_text


func _init_styles() -> void:
	_idle_button_style = _make_button_style(
		Color(0.06, 0.09, 0.13, 0.95),
		Color(1.0, 1.0, 1.0, 0.22)
	)
	_hover_button_style = _make_button_style(
		Color(0.09, 0.14, 0.19, 0.98),
		Color(1.0, 1.0, 1.0, 0.42)
	)
	_active_button_style = _make_button_style(
		Color(0.055, 0.52, 0.31, 0.98),
		Color(0.62, 0.95, 0.78, 0.95)
	)
	_pressed_button_style = _make_button_style(
		Color(0.04, 0.36, 0.22, 0.99),
		Color(0.62, 0.95, 0.78, 0.95)
	)


func _build_interface() -> void:
	var root := Control.new()
	root.name = "HUDRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.anchor_left = 0.0
	root.anchor_top = 0.0
	root.anchor_right = 1.0
	root.anchor_bottom = 1.0
	root.offset_left = 0.0
	root.offset_top = 0.0
	root.offset_right = 0.0
	root.offset_bottom = 0.0

	_build_scoreboard(root)
	_build_camera_switcher(root)
	_build_commentary_ticker(root)
	_build_stats_overlay(root)
	_build_pause_overlay(root)
	_build_summary_overlay(root)
	_build_tactics_overlay(root)


func _build_scoreboard(root: Control) -> void:
	var panel := PanelContainer.new()
	panel.name = "ScoreboardPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_left = 0.5
	panel.anchor_top = 0.0
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.0
	panel.offset_left = -150.0
	panel.offset_top = 12.0
	panel.offset_right = 150.0
	panel.offset_bottom = 144.0
	panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.035, 0.055, 0.075, 0.90),
			Color(1.0, 1.0, 1.0, 0.16),
			14.0,
			8.0,
			16
		)
	)
	root.add_child(panel)

	var layout := VBoxContainer.new()
	layout.name = "ScoreboardLayout"
	layout.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 4)
	panel.add_child(layout)

	var score_row := HBoxContainer.new()
	score_row.name = "ScoreRow"
	score_row.alignment = BoxContainer.ALIGNMENT_CENTER
	score_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	score_row.add_theme_constant_override("separation", 10)
	score_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(score_row)

	var home_label := _make_label("HOME", 14, Color(1.0, 0.42, 0.38, 1.0))
	home_label.name = "HomeLabel"
	home_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	home_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	score_row.add_child(home_label)
	_home_label = home_label

	_score_label = _make_label("0 - 0", 30, Color(0.97, 0.99, 0.98, 1.0))
	_score_label.name = "ScoreLabel"
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_row.add_child(_score_label)

	var away_label := _make_label("AWAY", 14, Color(0.43, 0.66, 1.0, 1.0))
	away_label.name = "AwayLabel"
	away_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	away_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	score_row.add_child(away_label)
	_away_label = away_label

	_timer_label = _make_label("0:00", 16, Color(0.82, 0.93, 0.89, 1.0))
	_timer_label.name = "TimerLabel"
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var timer_row := HBoxContainer.new()
	timer_row.name = "TimerRow"
	timer_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timer_row.add_theme_constant_override("separation", 4)
	layout.add_child(timer_row)
	var timer_spacer := _make_label("", 10, Color(1.0, 1.0, 1.0, 0.0))
	timer_spacer.custom_minimum_size = Vector2(64.0, 0.0)
	timer_row.add_child(timer_spacer)
	timer_row.add_child(_timer_label)
	_mute_button = _make_button("Crowd On", "MuteButton", 9, Vector2(64.0, 26.0))
	_mute_button.tooltip_text = "Toggle stadium crowd audio"
	_mute_button.pressed.connect(_on_mute_pressed)
	timer_row.add_child(_mute_button)

	var speed_row := HBoxContainer.new()
	speed_row.name = "SpeedRow"
	speed_row.alignment = BoxContainer.ALIGNMENT_CENTER
	speed_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_row.add_theme_constant_override("separation", 4)
	layout.add_child(speed_row)

	for speed in SPEED_OPTIONS:
		var speed_value := float(speed)
		var button := _make_button(
			"%dx" % int(speed_value),
			"Speed%dxButton" % int(speed_value),
			11,
			Vector2(44.0, 38.0)
		)
		button.pressed.connect(_on_speed_pressed.bind(speed_value))
		speed_row.add_child(button)
		_speed_buttons[speed_value] = button

	_stats_button = _make_button("Stats", "StatsButton", 11, Vector2(54.0, 38.0))
	_stats_button.pressed.connect(_on_stats_pressed)
	speed_row.add_child(_stats_button)

	_pause_button = _make_button("Pause", "PauseButton", 11, Vector2(62.0, 38.0))
	_pause_button.pressed.connect(_on_pause_pressed)
	speed_row.add_child(_pause_button)


func _build_camera_switcher(root: Control) -> void:
	var panel := PanelContainer.new()
	panel.name = "CameraPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_left = 0.5
	panel.anchor_top = 0.0
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.0
	panel.offset_left = -158.0
	panel.offset_top = 150.0
	panel.offset_right = 158.0
	panel.offset_bottom = 200.0
	panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.035, 0.055, 0.075, 0.84),
			Color(1.0, 1.0, 1.0, 0.14),
			6.0,
			6.0,
			14
		)
	)
	root.add_child(panel)

	var row := HBoxContainer.new()
	row.name = "CameraRow"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	panel.add_child(row)

	for entry in CAMERA_PRESETS:
		var preset_id := String(entry["id"])
		var button := _make_button(
			String(entry["label"]),
			String(entry["node"]),
			10,
			Vector2(0.0, 38.0)
		)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_camera_preset_pressed.bind(preset_id))
		row.add_child(button)
		_camera_buttons[preset_id] = button


func _build_commentary_ticker(root: Control) -> void:
	var panel := PanelContainer.new()
	panel.name = "CommentaryPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_left = 0.0
	panel.anchor_top = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 12.0
	panel.offset_top = -82.0
	panel.offset_right = -12.0
	panel.offset_bottom = -12.0
	panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.03, 0.05, 0.07, 0.90),
			Color(1.0, 1.0, 1.0, 0.14),
			12.0,
			6.0,
			14
		)
	)
	root.add_child(panel)

	var layout := VBoxContainer.new()
	layout.name = "CommentaryLayout"
	layout.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 2)
	panel.add_child(layout)

	var header := _make_label("MATCH COMMENTARY", 10, Color(0.54, 0.90, 0.72, 0.95))
	header.name = "CommentaryHeader"
	header.add_theme_constant_override("outline_size", 0)
	layout.add_child(header)

	_latest_commentary = _make_label("Kick-off!", 14, Color(0.96, 0.99, 0.97, 1.0))
	_latest_commentary.name = "LatestCommentary"
	layout.add_child(_latest_commentary)

	_previous_commentary = _make_label("", 12, Color(0.78, 0.86, 0.84, 0.62))
	_previous_commentary.name = "PreviousCommentary"
	layout.add_child(_previous_commentary)


func _build_stats_overlay(root: Control) -> void:
	_stats_overlay = Control.new()
	_stats_overlay.name = "StatsOverlay"
	_stats_overlay.visible = false
	_stats_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_stats_overlay)
	_stats_overlay.anchor_left = 0.0
	_stats_overlay.anchor_top = 0.0
	_stats_overlay.anchor_right = 1.0
	_stats_overlay.anchor_bottom = 1.0
	_stats_overlay.offset_left = 0.0
	_stats_overlay.offset_top = 0.0
	_stats_overlay.offset_right = 0.0
	_stats_overlay.offset_bottom = 0.0

	var panel := PanelContainer.new()
	panel.name = "StatsPanel"
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -150.0
	panel.offset_top = -182.0
	panel.offset_right = 150.0
	panel.offset_bottom = 182.0
	panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.035, 0.055, 0.075, 0.97),
			Color(1.0, 1.0, 1.0, 0.2),
			12.0,
			8.0,
			18
		)
	)
	_stats_overlay.add_child(panel)

	var layout := VBoxContainer.new()
	layout.name = "StatsLayout"
	layout.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 4)
	panel.add_child(layout)

	var header := HBoxContainer.new()
	header.name = "StatsHeader"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 6)
	layout.add_child(header)

	var title := _make_label("MATCH STATS", 16, Color(0.97, 0.99, 0.98, 1.0))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var close_button := _make_button("Close", "StatsCloseButton", 11, Vector2(58.0, 30.0))
	close_button.pressed.connect(_on_stats_close_pressed)
	header.add_child(close_button)

	var team_header := HBoxContainer.new()
	team_header.name = "StatsTeamHeader"
	team_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	team_header.add_theme_constant_override("separation", 6)
	layout.add_child(team_header)

	var spacer := _make_label("", 10, Color(1.0, 1.0, 1.0, 0.0))
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	team_header.add_child(spacer)

	var home_header := _make_label("HOME", 10, Color(1.0, 0.55, 0.5, 0.9))
	home_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	home_header.custom_minimum_size = Vector2(58.0, 0.0)
	team_header.add_child(home_header)
	_stats_home_header = home_header

	var away_header := _make_label("AWAY", 10, Color(0.58, 0.76, 1.0, 0.9))
	away_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	away_header.custom_minimum_size = Vector2(58.0, 0.0)
	team_header.add_child(away_header)
	_stats_away_header = away_header

	var possession_row := _add_summary_stat_row(layout, "Possession")
	_stats_home_possession = possession_row[0]
	_stats_away_possession = possession_row[1]
	_stats_home_possession.name = "StatsHomePossession"
	_stats_away_possession.name = "StatsAwayPossession"

	var shots_row := _add_summary_stat_row(layout, "Shots")
	_stats_home_shots = shots_row[0]
	_stats_away_shots = shots_row[1]
	_stats_home_shots.name = "StatsHomeShots"
	_stats_away_shots.name = "StatsAwayShots"

	var target_row := _add_summary_stat_row(layout, "Shots on Target")
	_stats_home_on_target = target_row[0]
	_stats_away_on_target = target_row[1]
	_stats_home_on_target.name = "StatsHomeShotsOnTarget"
	_stats_away_on_target.name = "StatsAwayShotsOnTarget"

	var accuracy_row := _add_summary_stat_row(layout, "Pass Accuracy")
	_stats_home_pass_accuracy = accuracy_row[0]
	_stats_away_pass_accuracy = accuracy_row[1]
	_stats_home_pass_accuracy.name = "StatsHomePassAccuracy"
	_stats_away_pass_accuracy.name = "StatsAwayPassAccuracy"

	var xg_row := _add_summary_stat_row(layout, "Expected Goals (xG)")
	_stats_home_xg = xg_row[0]
	_stats_away_xg = xg_row[1]
	_stats_home_xg.name = "StatsHomeXg"
	_stats_away_xg.name = "StatsAwayXg"

	var shot_header := HBoxContainer.new()
	shot_header.name = "StatsShotHeader"
	shot_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shot_header.add_theme_constant_override("separation", 6)
	layout.add_child(shot_header)

	var shot_title := _make_label("SHOT MAP", 10, Color(0.54, 0.90, 0.72, 0.95))
	shot_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shot_header.add_child(shot_title)

	_add_stats_legend_item(shot_header, Color(0.40, 0.96, 0.58, 0.98), "Goal")
	_add_stats_legend_item(shot_header, Color(1.0, 0.74, 0.24, 0.95), "Saved")
	_add_stats_legend_item(shot_header, Color(0.93, 0.52, 0.48, 0.9), "Off target")

	_shot_map_view = SHOT_MAP_SCRIPT.new()
	_shot_map_view.name = "ShotMapView"
	_shot_map_view.custom_minimum_size = Vector2(0.0, 156.0)
	_shot_map_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(_shot_map_view)


func _add_stats_legend_item(parent: HBoxContainer, color: Color, text: String) -> void:
	var item := HBoxContainer.new()
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_theme_constant_override("separation", 3)
	parent.add_child(item)

	var marker := ColorRect.new()
	marker.color = color
	marker.custom_minimum_size = Vector2(8.0, 8.0)
	marker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_child(marker)

	var label := _make_label(text, 9, Color(0.82, 0.90, 0.88, 0.85))
	item.add_child(label)


func _build_pause_overlay(root: Control) -> void:
	_pause_overlay = Control.new()
	_pause_overlay.name = "PauseOverlay"
	_pause_overlay.visible = false
	_pause_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_pause_overlay)
	_pause_overlay.anchor_left = 0.0
	_pause_overlay.anchor_top = 0.0
	_pause_overlay.anchor_right = 1.0
	_pause_overlay.anchor_bottom = 1.0
	_pause_overlay.offset_left = 0.0
	_pause_overlay.offset_top = 0.0
	_pause_overlay.offset_right = 0.0
	_pause_overlay.offset_bottom = 0.0

	var backdrop := ColorRect.new()
	backdrop.name = "PauseBackdrop"
	backdrop.color = Color(0.01, 0.02, 0.04, 0.48)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_overlay.add_child(backdrop)
	backdrop.anchor_left = 0.0
	backdrop.anchor_top = 0.0
	backdrop.anchor_right = 1.0
	backdrop.anchor_bottom = 1.0
	backdrop.offset_left = 0.0
	backdrop.offset_top = 0.0
	backdrop.offset_right = 0.0
	backdrop.offset_bottom = 0.0

	var panel := PanelContainer.new()
	panel.name = "PausePanel"
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -136.0
	panel.offset_top = -132.0
	panel.offset_right = 136.0
	panel.offset_bottom = 132.0
	panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.035, 0.055, 0.075, 0.97),
			Color(1.0, 1.0, 1.0, 0.2),
			18.0,
			16.0,
			18
		)
	)
	_pause_overlay.add_child(panel)

	var layout := VBoxContainer.new()
	layout.name = "PauseLayout"
	layout.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 10)
	panel.add_child(layout)

	var title := _make_label("PAUSED", 26, Color(0.97, 0.99, 0.98, 1.0))
	title.name = "PauseTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(title)

	var subtitle := _make_label("Simulation frozen", 12, Color(0.78, 0.88, 0.85, 0.82))
	subtitle.name = "PauseSubtitle"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(subtitle)

	var resume_button := _make_button("Resume", "PauseResumeButton", 14, Vector2(0.0, 44.0))
	resume_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_toggle_button(resume_button, true)
	resume_button.pressed.connect(_on_resume_pressed)
	layout.add_child(resume_button)

	var tactics_button := _make_button("Tactics", "PauseTacticsButton", 14, Vector2(0.0, 44.0))
	tactics_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tactics_button.pressed.connect(_on_tactics_pressed)
	layout.add_child(tactics_button)

	var restart_button := _make_button("Restart Match", "PauseRestartButton", 14, Vector2(0.0, 44.0))
	restart_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restart_button.pressed.connect(_on_restart_pressed)
	layout.add_child(restart_button)


func _build_summary_overlay(root: Control) -> void:
	_summary_overlay = Control.new()
	_summary_overlay.name = "FullTimeOverlay"
	_summary_overlay.visible = false
	_summary_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_summary_overlay)
	_summary_overlay.anchor_left = 0.0
	_summary_overlay.anchor_top = 0.0
	_summary_overlay.anchor_right = 1.0
	_summary_overlay.anchor_bottom = 1.0
	_summary_overlay.offset_left = 0.0
	_summary_overlay.offset_top = 0.0
	_summary_overlay.offset_right = 0.0
	_summary_overlay.offset_bottom = 0.0

	var backdrop := ColorRect.new()
	backdrop.name = "FullTimeBackdrop"
	backdrop.color = Color(0.01, 0.02, 0.04, 0.62)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_summary_overlay.add_child(backdrop)
	backdrop.anchor_left = 0.0
	backdrop.anchor_top = 0.0
	backdrop.anchor_right = 1.0
	backdrop.anchor_bottom = 1.0
	backdrop.offset_left = 0.0
	backdrop.offset_top = 0.0
	backdrop.offset_right = 0.0
	backdrop.offset_bottom = 0.0

	var panel := PanelContainer.new()
	panel.name = "FullTimePanel"
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -150.0
	panel.offset_top = -200.0
	panel.offset_right = 150.0
	panel.offset_bottom = 200.0
	panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.035, 0.055, 0.075, 0.98),
			Color(1.0, 1.0, 1.0, 0.2),
			16.0,
			12.0,
			18
		)
	)
	_summary_overlay.add_child(panel)

	var layout := VBoxContainer.new()
	layout.name = "FullTimeLayout"
	layout.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 6)
	panel.add_child(layout)

	var title := _make_label("FULL TIME", 22, Color(0.97, 0.99, 0.98, 1.0))
	title.name = "FullTimeTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(title)

	var score_row := HBoxContainer.new()
	score_row.name = "FullTimeScoreRow"
	score_row.alignment = BoxContainer.ALIGNMENT_CENTER
	score_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	score_row.add_theme_constant_override("separation", 10)
	score_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(score_row)

	var home_label := _make_label("HOME", 13, Color(1.0, 0.42, 0.38, 1.0))
	home_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	home_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	score_row.add_child(home_label)
	_summary_home_label = home_label

	_summary_score_label = _make_label("0 - 0", 26, Color(0.97, 0.99, 0.98, 1.0))
	_summary_score_label.name = "FullTimeScoreLabel"
	_summary_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_row.add_child(_summary_score_label)

	var away_label := _make_label("AWAY", 13, Color(0.43, 0.66, 1.0, 1.0))
	away_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	away_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	score_row.add_child(away_label)
	_summary_away_label = away_label

	var header_row := HBoxContainer.new()
	header_row.name = "FullTimeHeaderRow"
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_theme_constant_override("separation", 6)
	layout.add_child(header_row)

	var header_spacer := _make_label("", 10, Color(1.0, 1.0, 1.0, 0.0))
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(header_spacer)

	var home_header := _make_label("HOME", 10, Color(1.0, 0.55, 0.5, 0.9))
	home_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	home_header.custom_minimum_size = Vector2(58.0, 0.0)
	header_row.add_child(home_header)

	var away_header := _make_label("AWAY", 10, Color(0.58, 0.76, 1.0, 0.9))
	away_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	away_header.custom_minimum_size = Vector2(58.0, 0.0)
	header_row.add_child(away_header)

	var possession_row := _add_summary_stat_row(layout, "Possession")
	_summary_home_possession = possession_row[0]
	_summary_away_possession = possession_row[1]
	_summary_home_possession.name = "FullTimeHomePossession"
	_summary_away_possession.name = "FullTimeAwayPossession"

	var shots_row := _add_summary_stat_row(layout, "Shots")
	_summary_home_shots = shots_row[0]
	_summary_away_shots = shots_row[1]
	_summary_home_shots.name = "FullTimeHomeShots"
	_summary_away_shots.name = "FullTimeAwayShots"

	var scorers_title := _make_label("GOALSCORERS", 10, Color(0.54, 0.90, 0.72, 0.95))
	scorers_title.name = "FullTimeScorersTitle"
	layout.add_child(scorers_title)

	_summary_home_scorers = _make_wrapped_label(12, Color(1.0, 0.68, 0.64, 0.98))
	_summary_home_scorers.name = "FullTimeHomeScorers"
	layout.add_child(_summary_home_scorers)

	_summary_away_scorers = _make_wrapped_label(12, Color(0.66, 0.82, 1.0, 0.98))
	_summary_away_scorers.name = "FullTimeAwayScorers"
	layout.add_child(_summary_away_scorers)

	_return_to_season_button = _make_button("Return to Season", "ReturnToSeasonButton", 14, Vector2(0.0, 44.0))
	_return_to_season_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_return_to_season_button.visible = false
	_style_toggle_button(_return_to_season_button, true)
	_return_to_season_button.pressed.connect(_on_return_to_season_pressed)
	layout.add_child(_return_to_season_button)

	var action_row := HBoxContainer.new()
	action_row.name = "FullTimeActionRow"
	action_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	action_row.add_theme_constant_override("separation", 6)
	layout.add_child(action_row)

	var analysis_button := _make_button("Match Analysis", "FullTimeAnalysisButton", 13, Vector2(0.0, 44.0))
	analysis_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_toggle_button(analysis_button, true)
	analysis_button.pressed.connect(_on_analysis_pressed)
	action_row.add_child(analysis_button)

	var restart_button := _make_button("Restart Match", "FullTimeRestartButton", 13, Vector2(0.0, 44.0))
	restart_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restart_button.pressed.connect(_on_restart_pressed)
	action_row.add_child(restart_button)

	_shootout_button = _make_button("Penalty Shootout", "FullTimeShootoutButton", 14, Vector2(0.0, 44.0))
	_shootout_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shootout_button.visible = false
	_style_toggle_button(_shootout_button, true)
	_shootout_button.pressed.connect(_on_shootout_pressed)
	layout.add_child(_shootout_button)


func _add_summary_stat_row(parent: Control, title_text: String) -> Array:
	var row := HBoxContainer.new()
	row.name = "Summary" + title_text + "Row"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	var title_label := _make_label(title_text, 12, Color(0.82, 0.90, 0.88, 0.92))
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title_label)

	var home_value := _make_label("0", 12, Color(0.96, 0.99, 0.97, 1.0))
	home_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	home_value.custom_minimum_size = Vector2(58.0, 0.0)
	row.add_child(home_value)

	var away_value := _make_label("0", 12, Color(0.96, 0.99, 0.97, 1.0))
	away_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	away_value.custom_minimum_size = Vector2(58.0, 0.0)
	row.add_child(away_value)

	return [home_value, away_value]


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label


func _build_tactics_overlay(root: Control) -> void:
	_tactics_overlay = Control.new()
	_tactics_overlay.name = "TacticsOverlay"
	_tactics_overlay.visible = false
	_tactics_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_tactics_overlay)
	_tactics_overlay.anchor_left = 0.0
	_tactics_overlay.anchor_top = 0.0
	_tactics_overlay.anchor_right = 1.0
	_tactics_overlay.anchor_bottom = 1.0
	_tactics_overlay.offset_left = 0.0
	_tactics_overlay.offset_top = 0.0
	_tactics_overlay.offset_right = 0.0
	_tactics_overlay.offset_bottom = 0.0

	var backdrop := ColorRect.new()
	backdrop.name = "TacticsBackdrop"
	backdrop.color = Color(0.01, 0.02, 0.04, 0.72)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_tactics_overlay.add_child(backdrop)
	backdrop.anchor_left = 0.0
	backdrop.anchor_top = 0.0
	backdrop.anchor_right = 1.0
	backdrop.anchor_bottom = 1.0
	backdrop.offset_left = 0.0
	backdrop.offset_top = 0.0
	backdrop.offset_right = 0.0
	backdrop.offset_bottom = 0.0

	var panel := PanelContainer.new()
	panel.name = "TacticsPanel"
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -156.0
	panel.offset_top = -172.0
	panel.offset_right = 156.0
	panel.offset_bottom = 172.0
	panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.035, 0.055, 0.075, 0.98),
			Color(1.0, 1.0, 1.0, 0.2),
			12.0,
			10.0,
			18
		)
	)
	_tactics_overlay.add_child(panel)

	var layout := VBoxContainer.new()
	layout.name = "TacticsLayout"
	layout.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 4)
	panel.add_child(layout)

	var header := HBoxContainer.new()
	header.name = "TacticsHeader"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 6)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(header)

	var title := _make_label("TACTICS", 18, Color(0.97, 0.99, 0.98, 1.0))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var back_button := _make_button("Back", "TacticsBackButton", 11, Vector2(62.0, 32.0))
	back_button.pressed.connect(_on_tactics_back_pressed)
	header.add_child(back_button)

	var team_row := HBoxContainer.new()
	team_row.name = "TacticsTeamRow"
	team_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	team_row.add_theme_constant_override("separation", 4)
	layout.add_child(team_row)

	for team in [0, 1]:
		var team_index := int(team)
		var team_label := "HOME" if team_index == 0 else "AWAY"
		var tab_button := _make_button(
			team_label,
			"Tactics%sTab" % team_label.capitalize(),
			12,
			Vector2(0.0, 34.0)
		)
		tab_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_button.pressed.connect(_on_tactics_team_selected.bind(team_index))
		team_row.add_child(tab_button)
		_tactics_team_buttons.append(tab_button)

	var formation_row := HBoxContainer.new()
	formation_row.name = "TacticsFormationRow"
	formation_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	formation_row.add_theme_constant_override("separation", 4)
	layout.add_child(formation_row)

	var formation_title := _make_label("FORMATION", 10, Color(0.54, 0.90, 0.72, 0.95))
	formation_title.custom_minimum_size = Vector2(72.0, 0.0)
	formation_row.add_child(formation_title)

	for formation_name in FORMATION_OPTIONS:
		var formation_id := String(formation_name)
		var formation_button := _make_button(
			formation_id,
			"Formation%sButton" % formation_id.replace("-", "_"),
			10,
			Vector2(0.0, 34.0)
		)
		formation_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		formation_button.pressed.connect(_on_formation_pressed.bind(formation_id))
		formation_row.add_child(formation_button)
		_formation_buttons[formation_id] = formation_button

	var pressing_row := HBoxContainer.new()
	pressing_row.name = "TacticsPressingRow"
	pressing_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pressing_row.add_theme_constant_override("separation", 4)
	layout.add_child(pressing_row)

	var pressing_title := _make_label("PRESSING", 10, Color(0.54, 0.90, 0.72, 0.95))
	pressing_title.custom_minimum_size = Vector2(72.0, 0.0)
	pressing_row.add_child(pressing_title)

	for entry in PRESSING_OPTIONS:
		var level_id := String(entry["id"])
		var level_label := String(entry["label"])
		var pressing_button := _make_button(
			level_label,
			"Pressing%sButton" % level_label,
			10,
			Vector2(0.0, 34.0)
		)
		pressing_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pressing_button.pressed.connect(_on_pressing_pressed.bind(level_id))
		pressing_row.add_child(pressing_button)
		_pressing_buttons[level_id] = pressing_button

	_substitutions_label = _make_label("SUBSTITUTIONS 0/3", 10, Color(0.54, 0.90, 0.72, 0.95))
	_substitutions_label.name = "TacticsSubstitutionsLabel"
	layout.add_child(_substitutions_label)

	var out_row := HBoxContainer.new()
	out_row.name = "TacticsOutRow"
	out_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out_row.add_theme_constant_override("separation", 4)
	layout.add_child(out_row)

	var out_title := _make_label("OUT", 10, Color(0.80, 0.90, 0.88, 0.9))
	out_title.custom_minimum_size = Vector2(30.0, 0.0)
	out_row.add_child(out_title)

	_out_option = _make_option_button("TacticsOutOption")
	_out_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out_row.add_child(_out_option)

	var in_row := HBoxContainer.new()
	in_row.name = "TacticsInRow"
	in_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	in_row.add_theme_constant_override("separation", 4)
	layout.add_child(in_row)

	var in_title := _make_label("IN", 10, Color(0.80, 0.90, 0.88, 0.9))
	in_title.custom_minimum_size = Vector2(30.0, 0.0)
	in_row.add_child(in_title)

	_in_option = _make_option_button("TacticsInOption")
	_in_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	in_row.add_child(_in_option)

	_substitute_button = _make_button(
		"Make Substitution",
		"TacticsSubstituteButton",
		12,
		Vector2(0.0, 38.0)
	)
	_substitute_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_toggle_button(_substitute_button, true)
	_substitute_button.pressed.connect(_on_substitute_pressed)
	layout.add_child(_substitute_button)

	_tactics_message = _make_label("", 11, Color(0.82, 0.92, 0.88, 0.85))
	_tactics_message.name = "TacticsMessage"
	layout.add_child(_tactics_message)


func _make_option_button(node_name: String) -> OptionButton:
	var option := OptionButton.new()
	option.name = node_name
	option.custom_minimum_size = Vector2(0.0, 34.0)
	option.focus_mode = Control.FOCUS_NONE
	option.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	option.add_theme_font_size_override("font_size", 11)
	option.add_theme_color_override("font_color", Color(0.90, 0.96, 0.94))
	option.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	option.add_theme_color_override("font_pressed_color", Color(1.0, 1.0, 1.0))
	option.add_theme_stylebox_override("normal", _idle_button_style)
	option.add_theme_stylebox_override("hover", _hover_button_style)
	option.add_theme_stylebox_override("pressed", _pressed_button_style)
	option.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return option


func _make_wrapped_label(font_size: int, color: Color) -> Label:
	var label := _make_label("", font_size, color)
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _make_button(
	text: String,
	node_name: String,
	font_size: int,
	min_size: Vector2
) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = min_size
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", Color(0.86, 0.94, 0.92))
	button.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	button.add_theme_color_override("font_pressed_color", Color(1.0, 1.0, 1.0))
	button.add_theme_stylebox_override("normal", _idle_button_style)
	button.add_theme_stylebox_override("hover", _hover_button_style)
	button.add_theme_stylebox_override("pressed", _pressed_button_style)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return button


func _make_panel_style(
	background: Color,
	border: Color,
	margin_h: float,
	margin_v: float,
	radius: int
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = margin_h
	style.content_margin_right = margin_h
	style.content_margin_top = margin_v
	style.content_margin_bottom = margin_v
	return style


func _make_button_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 4.0
	style.content_margin_right = 4.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	return style


func _style_toggle_button(button: Button, active: bool) -> void:
	button.add_theme_stylebox_override(
		"normal",
		_active_button_style if active else _idle_button_style
	)
	button.add_theme_color_override(
		"font_color",
		Color(1.0, 1.0, 1.0) if active else Color(0.86, 0.94, 0.92)
	)


func _on_speed_pressed(speed: float) -> void:
	if _simulation == null:
		return
	_simulation.set_simulation_speed(speed)
	_sync_speed_buttons(float(_simulation.simulation_speed))


func _sync_speed_buttons(speed: float) -> void:
	_last_speed = speed
	for key in _speed_buttons.keys():
		var button: Button = _speed_buttons[key]
		var active := absf(float(key) - speed) < 0.01
		_style_toggle_button(button, active)


func _on_camera_preset_pressed(preset_id: String) -> void:
	if _camera != null:
		_camera.apply_preset(preset_id)


func _on_camera_preset_changed(preset_id: String) -> void:
	for key in _camera_buttons.keys():
		var button: Button = _camera_buttons[key]
		var active := String(key) == preset_id
		_style_toggle_button(button, active)


func _sync_pause_state() -> void:
	if _simulation == null:
		return
	var paused := bool(_simulation.get("is_paused"))
	var finished: bool = _simulation.get("is_finished") == true
	if not paused or finished:
		_tactics_open = false
	if _pause_overlay != null:
		_pause_overlay.visible = paused and not finished and not _tactics_open
	if _tactics_overlay != null:
		_tactics_overlay.visible = paused and not finished and _tactics_open
	if _pause_button != null:
		_pause_button.text = "Resume" if paused and not finished else "Pause"


func _on_pause_pressed() -> void:
	if _simulation == null or _simulation.get("is_finished") == true:
		return
	_tactics_open = false
	if bool(_simulation.get("is_paused")):
		_simulation.resume_match()
	else:
		_set_stats_open(false)
		_simulation.pause_match()
	_sync_pause_state()


func _on_resume_pressed() -> void:
	_tactics_open = false
	if _simulation != null:
		_simulation.resume_match()
	_sync_pause_state()


func _on_restart_pressed() -> void:
	_tactics_open = false
	_set_stats_open(false)
	_close_analysis()
	if _simulation != null and _simulation.has_method("reset_match"):
		_simulation.reset_match()
	if _previous_commentary != null:
		_previous_commentary.text = ""
	if _latest_commentary != null:
		_latest_commentary.text = "Kick-off!"
	if _summary_overlay != null:
		_summary_overlay.visible = false
	_sync_scoreboard()
	if _simulation != null:
		_sync_speed_buttons(float(_simulation.simulation_speed))
	_sync_pause_state()


func _on_match_finished() -> void:
	if _simulation == null:
		return
	_tactics_open = false
	_set_stats_open(false)
	_update_summary()
	if _summary_overlay != null:
		_summary_overlay.visible = true
	_sync_pause_state()


func _on_return_to_season_pressed() -> void:
	return_to_season_requested.emit()


func _on_mute_pressed() -> void:
	if _audio != null and _audio.has_method("toggle_muted"):
		_audio.toggle_muted()
	else:
		_muted = not _muted
	_sync_mute_button()


func _on_audio_mute_changed(_muted_value: bool) -> void:
	_sync_mute_button()


func _is_muted_state() -> bool:
	if _audio != null and _audio.has_method("is_muted"):
		return bool(_audio.is_muted())
	return _muted


func _sync_mute_button() -> void:
	if _mute_button == null:
		return
	_muted = _is_muted_state()
	_mute_button.text = "Crowd Off" if _muted else "Crowd On"
	_style_toggle_button(_mute_button, not _muted)


func _on_shootout_pressed() -> void:
	_close_analysis()
	penalty_shootout_requested.emit()


func _on_analysis_pressed() -> void:
	if _simulation == null:
		return
	if _analysis_screen != null:
		_close_analysis()
		return
	var screen = ANALYSIS_SCENE.instantiate()
	screen.name = "MatchAnalysis"
	add_child(screen)
	screen.setup(_simulation, _team_names[0], _team_names[1])
	screen.closed.connect(_on_analysis_closed)
	_analysis_screen = screen


func _on_analysis_closed() -> void:
	_close_analysis()


func _close_analysis() -> void:
	if _analysis_screen == null:
		return
	if is_instance_valid(_analysis_screen):
		_analysis_screen.queue_free()
	_analysis_screen = null


func _on_tactics_pressed() -> void:
	if _simulation == null or _simulation.get("is_finished") == true:
		return
	if not bool(_simulation.get("is_paused")):
		return
	_tactics_open = true
	_tactics_team = 0
	_refresh_tactics_panel()
	var used := int(_simulation.get_substitutions_used(_tactics_team))
	var maximum := int(_simulation.get_max_substitutions())
	if used >= maximum:
		_tactics_message.text = "All %d substitutions used." % maximum
	else:
		_tactics_message.text = "Select a player to replace and a fresh substitute."
	_sync_pause_state()


func _on_tactics_back_pressed() -> void:
	_tactics_open = false
	_sync_pause_state()


func _on_tactics_team_selected(team: int) -> void:
	_tactics_team = team
	_refresh_tactics_panel()
	_tactics_message.text = "Managing %s." % _team_name(team)


func _on_formation_pressed(formation_name: String) -> void:
	if _simulation == null:
		return
	_simulation.set_formation(_tactics_team, formation_name)
	_refresh_tactics_panel()
	_tactics_message.text = "Formation %s set for %s." % [
		formation_name,
		_team_name(_tactics_team),
	]


func _on_pressing_pressed(level: String) -> void:
	if _simulation == null:
		return
	_simulation.set_pressing_intensity(_tactics_team, level)
	_refresh_tactics_panel()
	_tactics_message.text = "%s pressing set for %s." % [
		_pressing_label(level),
		_team_name(_tactics_team),
	]


func _on_substitute_pressed() -> void:
	if _simulation == null:
		return
	if _out_option.item_count == 0 or _in_option.item_count == 0:
		_tactics_message.text = "No substitution available."
		return
	var out_index := _out_option.get_selected_id()
	var bench_index := _in_option.get_selected_id()
	if out_index < 0 or bench_index < 0:
		_tactics_message.text = "Choose a player and a substitute."
		return

	var made := bool(_simulation.substitute_player(_tactics_team, out_index, bench_index))
	_refresh_tactics_panel()
	if made:
		var used := int(_simulation.get_substitutions_used(_tactics_team))
		var maximum := int(_simulation.get_max_substitutions())
		if used >= maximum:
			_tactics_message.text = "Substitution made. All %d substitutions used." % maximum
		else:
			_tactics_message.text = "Substitution made. Fresh legs on."
	else:
		_tactics_message.text = "Substitution unavailable."


func _refresh_tactics_panel() -> void:
	if _simulation == null or _tactics_overlay == null:
		return

	for i in range(_tactics_team_buttons.size()):
		var tab_button: Button = _tactics_team_buttons[i]
		_style_toggle_button(tab_button, i == _tactics_team)

	var current_formation := String(_simulation.get_formation(_tactics_team))
	for key in _formation_buttons.keys():
		var formation_button: Button = _formation_buttons[key]
		_style_toggle_button(formation_button, String(key) == current_formation)

	var current_pressing := String(_simulation.get_pressing_intensity(_tactics_team))
	for key in _pressing_buttons.keys():
		var pressing_button: Button = _pressing_buttons[key]
		_style_toggle_button(pressing_button, String(key) == current_pressing)

	var used := int(_simulation.get_substitutions_used(_tactics_team))
	var maximum := int(_simulation.get_max_substitutions())
	_substitutions_label.text = "SUBSTITUTIONS %d/%d" % [used, maximum]

	_out_option.clear()
	var on_field: Array = _simulation.get_on_field_players(_tactics_team)
	for entry in on_field:
		var fatigue_percent := int(round(float(entry["fatigue"]) * 100.0))
		_out_option.add_item(
			"No. %d  %s  %d%%" % [
				int(entry["number"]),
				String(entry["role"]),
				fatigue_percent,
			],
			int(entry["index"])
		)
	if _out_option.item_count > 0:
		_out_option.select(0)

	_in_option.clear()
	var bench_players: Array = _simulation.get_bench_players(_tactics_team)
	for entry in bench_players:
		_in_option.add_item(
			"No. %d  %s  Fresh" % [int(entry["number"]), String(entry["role"])],
			int(entry["bench_index"])
		)
	if _in_option.item_count > 0:
		_in_option.select(0)

	var has_subs_left := used < maximum
	var has_out := _out_option.item_count > 0
	var has_in := _in_option.item_count > 0
	_out_option.disabled = not has_subs_left or not has_out
	_in_option.disabled = not has_subs_left or not has_in
	_substitute_button.disabled = not has_subs_left or not has_out or not has_in


func _pressing_label(level: String) -> String:
	for entry in PRESSING_OPTIONS:
		if String(entry["id"]) == level:
			return String(entry["label"])
	return level.capitalize()


func _on_stats_pressed() -> void:
	_set_stats_open(not _stats_open)


func _on_stats_close_pressed() -> void:
	_set_stats_open(false)


func _set_stats_open(open: bool) -> void:
	_stats_open = open
	if _stats_overlay != null:
		_stats_overlay.visible = open
	if _stats_button != null:
		_stats_button.text = "Hide" if open else "Stats"
		_style_toggle_button(_stats_button, open)
	if open:
		_stats_refresh_timer = 0.0
		_refresh_stats_panel()


func _refresh_stats_panel() -> void:
	if _simulation == null or _stats_overlay == null:
		return
	_stats_home_possession.text = "%d%%" % _get_possession_percent(0)
	_stats_away_possession.text = "%d%%" % _get_possession_percent(1)
	_stats_home_shots.text = str(_get_shot_count(0))
	_stats_away_shots.text = str(_get_shot_count(1))
	_stats_home_on_target.text = str(_get_shots_on_target(0))
	_stats_away_on_target.text = str(_get_shots_on_target(1))
	_stats_home_pass_accuracy.text = "%d%%" % _get_pass_accuracy(0)
	_stats_away_pass_accuracy.text = "%d%%" % _get_pass_accuracy(1)
	_stats_home_xg.text = "%.2f" % _get_xg(0)
	_stats_away_xg.text = "%.2f" % _get_xg(1)
	if _shot_map_view != null:
		_shot_map_view.set_shots(_get_shot_events())


func _get_shots_on_target(team: int) -> int:
	if _simulation != null and _simulation.has_method("get_shots_on_target"):
		return int(_simulation.get_shots_on_target(team))
	return 0


func _get_pass_accuracy(team: int) -> int:
	if _simulation != null and _simulation.has_method("get_pass_accuracy"):
		return int(_simulation.get_pass_accuracy(team))
	return 0


func _get_xg(team: int) -> float:
	if _simulation != null and _simulation.has_method("get_xg"):
		return float(_simulation.get_xg(team))
	return 0.0


func _get_shot_events() -> Array:
	if _simulation != null and _simulation.has_method("get_shot_events"):
		return _simulation.get_shot_events()
	return []


func _update_summary() -> void:
	if _simulation == null or _summary_score_label == null:
		return
	_summary_score_label.text = "%d - %d" % [
		int(_simulation.home_score),
		int(_simulation.away_score),
	]
	_summary_home_possession.text = "%d%%" % _get_possession_percent(0)
	_summary_away_possession.text = "%d%%" % _get_possession_percent(1)
	_summary_home_shots.text = str(_get_shot_count(0))
	_summary_away_shots.text = str(_get_shot_count(1))
	_summary_home_scorers.text = _format_scorers(0)
	_summary_away_scorers.text = _format_scorers(1)
	var home_score := int(_simulation.home_score)
	var away_score := int(_simulation.away_score)
	if _shootout_button != null:
		_shootout_button.visible = home_score == away_score


func _get_possession_percent(team: int) -> int:
	if _simulation != null and _simulation.has_method("get_possession_percent"):
		return int(_simulation.get_possession_percent(team))
	return 50


func _get_shot_count(team: int) -> int:
	if _simulation != null and _simulation.has_method("get_shots"):
		return int(_simulation.get_shots(team))
	return 0


func _format_scorers(team: int) -> String:
	var entries := PackedStringArray()
	if _simulation != null and _simulation.has_method("get_goalscorers"):
		var goals: Array = _simulation.get_goalscorers()
		for goal in goals:
			if int(goal.get("team", -1)) != team:
				continue
			var number := int(goal.get("number", 0))
			var minute := int(goal.get("minute", 0))
			if number > 0:
				entries.append("No. %d %d'" % [number, minute])
			else:
				entries.append("%d'" % minute)
	if entries.is_empty():
		return "%s: -" % _team_name(team)
	return "%s: %s" % [_team_name(team), ", ".join(entries)]


func _on_match_event(event_type: String, team: int, player_number: int, other_number: int) -> void:
	var line := _format_commentary(event_type, team, player_number, other_number)
	if line.is_empty():
		return
	_previous_commentary.text = _latest_commentary.text
	_latest_commentary.text = line


func _format_commentary(event_type: String, team: int, player_number: int, other_number: int) -> String:
	var team_name := _team_name(team)
	var opponent_name := _team_name(1 - team)
	var player_ref := team_name
	if player_number > 0:
		player_ref = "%s No. %d" % [team_name, player_number]

	match event_type:
		"pass":
			if other_number > 0:
				return "%s passes to No. %d." % [player_ref, other_number]
			return "%s keeps the ball moving." % player_ref
		"cross":
			return "%s swings in a cross." % player_ref
		"tackle":
			if other_number > 0:
				return "%s tackles %s No. %d." % [player_ref, opponent_name, other_number]
			return "%s wins the tackle." % player_ref
		"shot":
			return "%s lets fly!" % player_ref
		"save":
			return "Save by %s!" % player_ref
		"goal":
			return "GOAL! %s scores!" % player_ref
		_:
			return ""


func _team_name(team: int) -> String:
	if team == 0:
		return _team_names[0]
	if team == 1:
		return _team_names[1]
	return "TEAM"


func _clean_team_name(value: String, fallback: String) -> String:
	var trimmed := value.strip_edges()
	if trimmed.is_empty():
		return fallback
	if trimmed.length() > 12:
		return trimmed.substr(0, 12)
	return trimmed


func _apply_team_names() -> void:
	if _home_label != null:
		_home_label.text = _team_names[0]
	if _away_label != null:
		_away_label.text = _team_names[1]
	if _summary_home_label != null:
		_summary_home_label.text = _team_names[0]
	if _summary_away_label != null:
		_summary_away_label.text = _team_names[1]
	if _stats_home_header != null:
		_stats_home_header.text = _team_names[0]
	if _stats_away_header != null:
		_stats_away_header.text = _team_names[1]
	for index in range(_tactics_team_buttons.size()):
		var button: Button = _tactics_team_buttons[index]
		button.text = _team_names[index]
