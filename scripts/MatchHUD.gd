extends CanvasLayer

const CAMERA_PRESETS := [
	{"id": "tv", "label": "TV Broadcast", "node": "TVBroadcastButton"},
	{"id": "topdown", "label": "Tactical Top-Down", "node": "TopDownButton"},
	{"id": "behind", "label": "Behind Goal", "node": "BehindGoalButton"},
]
const SPEED_OPTIONS := [1.0, 2.0, 4.0]

var _simulation
var _camera

var _score_label: Label
var _timer_label: Label
var _latest_commentary: Label
var _previous_commentary: Label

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


func setup(simulation_node, camera_node) -> void:
	_ensure_built()
	_simulation = simulation_node
	_camera = camera_node

	if _simulation != null and _simulation.has_signal("match_event"):
		if not _simulation.match_event.is_connected(_on_match_event):
			_simulation.match_event.connect(_on_match_event)

	if _camera != null and _camera.has_signal("preset_changed"):
		if not _camera.preset_changed.is_connected(_on_camera_preset_changed):
			_camera.preset_changed.connect(_on_camera_preset_changed)
		_on_camera_preset_changed(String(_camera.current_preset))

	_sync_scoreboard()
	if _simulation != null:
		_sync_speed_buttons(float(_simulation.simulation_speed))


func _process(_delta: float) -> void:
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


func _build_scoreboard(root: Control) -> void:
	var panel := PanelContainer.new()
	panel.name = "ScoreboardPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_left = 0.5
	panel.anchor_top = 0.0
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.0
	panel.offset_left = -126.0
	panel.offset_top = 12.0
	panel.offset_right = 126.0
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

	_score_label = _make_label("0 - 0", 30, Color(0.97, 0.99, 0.98, 1.0))
	_score_label.name = "ScoreLabel"
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_row.add_child(_score_label)

	var away_label := _make_label("AWAY", 14, Color(0.43, 0.66, 1.0, 1.0))
	away_label.name = "AwayLabel"
	away_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	away_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	score_row.add_child(away_label)

	_timer_label = _make_label("0:00", 16, Color(0.82, 0.93, 0.89, 1.0))
	_timer_label.name = "TimerLabel"
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(_timer_label)

	var speed_row := HBoxContainer.new()
	speed_row.name = "SpeedRow"
	speed_row.alignment = BoxContainer.ALIGNMENT_CENTER
	speed_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_row.add_theme_constant_override("separation", 6)
	layout.add_child(speed_row)

	for speed in SPEED_OPTIONS:
		var speed_value := float(speed)
		var button := _make_button(
			"%dx" % int(speed_value),
			"Speed%dxButton" % int(speed_value),
			13,
			Vector2(58.0, 36.0)
		)
		button.pressed.connect(_on_speed_pressed.bind(speed_value))
		speed_row.add_child(button)
		_speed_buttons[speed_value] = button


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


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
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
		return "HOME"
	if team == 1:
		return "AWAY"
	return "TEAM"
