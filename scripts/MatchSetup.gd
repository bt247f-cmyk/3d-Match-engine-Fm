extends CanvasLayer

signal kick_off_requested(config: Dictionary)
signal season_requested()
signal shootout_requested(config: Dictionary)

const DEFAULT_SAVE_PATH := "user://match_setup.cfg"
const SAVE_SECTION := "match_setup"

const FORMATION_OPTIONS := ["4-3-3", "4-4-2", "3-5-2", "4-2-3-1"]
const PRESSING_OPTIONS := [
	{"id": "low", "label": "Low"},
	{"id": "balanced", "label": "Balanced"},
	{"id": "high", "label": "High"},
]
const MATCH_LENGTH_OPTIONS := [45, 60, 90]
const SPEED_OPTIONS := [1, 2, 4]
const TEAM_COLORS := [
	{"name": "Red", "hex": "#d62828"},
	{"name": "Blue", "hex": "#1d4ed8"},
	{"name": "Green", "hex": "#15803d"},
	{"name": "Yellow", "hex": "#facc15"},
	{"name": "White", "hex": "#f1f5f9"},
	{"name": "Black", "hex": "#111827"},
	{"name": "Orange", "hex": "#ea580c"},
	{"name": "Purple", "hex": "#7c3aed"},
]

var save_path := DEFAULT_SAVE_PATH

var _built := false
var _name_edits: Array[LineEdit] = []
var _formation_options: Array[OptionButton] = []
var _pressing_options: Array[OptionButton] = []
var _color_buttons: Array = [[], []]
var _swatch_previews: Array[PanelContainer] = []
var _team_cards: Array[PanelContainer] = []
var _selected_colors: Array[String] = ["#d62828", "#1d4ed8"]
var _length_buttons: Dictionary = {}
var _speed_buttons: Dictionary = {}
var _selected_minutes := 90
var _selected_speed := 1

var _teams_grid: GridContainer
var _content_margin: MarginContainer

var _idle_button_style: StyleBoxFlat
var _hover_button_style: StyleBoxFlat
var _active_button_style: StyleBoxFlat
var _pressed_button_style: StyleBoxFlat


func _ready() -> void:
	_ensure_built()
	var viewport := get_viewport()
	if viewport != null and not viewport.size_changed.is_connected(_update_layout):
		viewport.size_changed.connect(_update_layout)
	_update_layout()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_init_styles()
	_build_interface()
	_apply_config(load_saved_config())


func _init_styles() -> void:
	_idle_button_style = _make_button_style(
		Color(0.06, 0.09, 0.13, 0.96),
		Color(1.0, 1.0, 1.0, 0.22),
		8.0,
		5.0
	)
	_hover_button_style = _make_button_style(
		Color(0.09, 0.14, 0.19, 0.98),
		Color(1.0, 1.0, 1.0, 0.42),
		8.0,
		5.0
	)
	_active_button_style = _make_button_style(
		Color(0.055, 0.52, 0.31, 0.98),
		Color(0.62, 0.95, 0.78, 0.95),
		8.0,
		5.0
	)
	_pressed_button_style = _make_button_style(
		Color(0.04, 0.36, 0.22, 0.99),
		Color(0.62, 0.95, 0.78, 0.95),
		8.0,
		5.0
	)


func _build_interface() -> void:
	var background := ColorRect.new()
	background.name = "SetupBackground"
	background.color = Color(0.022, 0.038, 0.064, 1.0)
	background.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(background)
	_set_full_rect(background)

	var scroll := ScrollContainer.new()
	scroll.name = "SetupScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(scroll)
	_set_full_rect(scroll)

	_content_margin = MarginContainer.new()
	_content_margin.name = "SetupMargin"
	_content_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(_content_margin)

	var content := VBoxContainer.new()
	content.name = "SetupContent"
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	_content_margin.add_child(content)

	var title := _make_label("MATCH SETUP", 28, Color(0.97, 0.99, 0.98, 1.0))
	title.name = "SetupTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)

	var subtitle := _make_label("Configure your fixture", 12, Color(0.70, 0.82, 0.80, 0.82))
	subtitle.name = "SetupSubtitle"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(subtitle)

	_teams_grid = GridContainer.new()
	_teams_grid.name = "TeamsGrid"
	_teams_grid.columns = 3
	_teams_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_teams_grid.add_theme_constant_override("h_separation", 12)
	_teams_grid.add_theme_constant_override("v_separation", 10)
	content.add_child(_teams_grid)

	_teams_grid.add_child(_build_team_card(0))
	_teams_grid.add_child(_build_vs_badge())
	_teams_grid.add_child(_build_team_card(1))

	var length_row := HBoxContainer.new()
	length_row.name = "MatchLengthRow"
	length_row.alignment = BoxContainer.ALIGNMENT_CENTER
	length_row.add_theme_constant_override("separation", 6)
	content.add_child(length_row)

	var length_title := _make_label("MATCH LENGTH", 10, Color(0.54, 0.90, 0.72, 0.95))
	length_row.add_child(length_title)

	for minutes in MATCH_LENGTH_OPTIONS:
		var minutes_value := int(minutes)
		var length_button := _make_chip(
			"%d min" % minutes_value,
			"SetupLength%dButton" % minutes_value
		)
		length_button.pressed.connect(_on_length_pressed.bind(minutes_value))
		length_row.add_child(length_button)
		_length_buttons[minutes_value] = length_button

	var speed_row := HBoxContainer.new()
	speed_row.name = "SetupSpeedRow"
	speed_row.alignment = BoxContainer.ALIGNMENT_CENTER
	speed_row.add_theme_constant_override("separation", 6)
	content.add_child(speed_row)

	var speed_title := _make_label("SIM SPEED", 10, Color(0.54, 0.90, 0.72, 0.95))
	speed_row.add_child(speed_title)

	for speed in SPEED_OPTIONS:
		var speed_value := int(speed)
		var speed_button := _make_chip(
			"%dx" % speed_value,
			"SetupSpeed%dxButton" % speed_value
		)
		speed_button.pressed.connect(_on_speed_pressed.bind(speed_value))
		speed_row.add_child(speed_button)
		_speed_buttons[speed_value] = speed_button

	var kick_off := _make_button("Kick Off", "KickOffButton", 18, Vector2(0.0, 54.0))
	kick_off.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_toggle_button(kick_off, true)
	kick_off.pressed.connect(_on_kick_off_pressed)
	content.add_child(kick_off)

	var season_button := _make_button("Season Mode", "SeasonModeButton", 13, Vector2(0.0, 42.0))
	season_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	season_button.pressed.connect(_on_season_mode_pressed)
	content.add_child(season_button)

	var shootout_button := _make_button("Penalty Shootout", "PenaltyShootoutButton", 13, Vector2(0.0, 42.0))
	shootout_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shootout_button.pressed.connect(_on_shootout_pressed)
	content.add_child(shootout_button)


func _build_team_card(team: int) -> PanelContainer:
	var team_name := "HOME" if team == 0 else "AWAY"
	var team_prefix := "Home" if team == 0 else "Away"
	var team_accent := Color(1.0, 0.42, 0.38, 1.0) if team == 0 else Color(0.43, 0.66, 1.0, 1.0)

	var card := PanelContainer.new()
	card.name = "%sTeamCard" % team_prefix
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var initial_color := Color.from_string(_selected_colors[team], Color.WHITE)
	card.add_theme_stylebox_override("panel", _card_style(initial_color))
	_team_cards.append(card)

	var layout := VBoxContainer.new()
	layout.name = "%sCardLayout" % team_prefix
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 8)
	card.add_child(layout)

	var header := HBoxContainer.new()
	header.name = "%sHeader" % team_prefix
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 10)
	layout.add_child(header)

	var preview := PanelContainer.new()
	preview.name = "%sShirtSwatch" % team_prefix
	preview.custom_minimum_size = Vector2(48.0, 48.0)
	preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.add_theme_stylebox_override("panel", _swatch_preview_style(initial_color))
	header.add_child(preview)
	_swatch_previews.append(preview)

	var name_box := VBoxContainer.new()
	name_box.name = "%sNameBox" % team_prefix
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_box.add_theme_constant_override("separation", 2)
	header.add_child(name_box)

	var role_label := _make_label("%s TEAM" % team_name, 10, team_accent)
	role_label.name = "%sRoleLabel" % team_prefix
	name_box.add_child(role_label)

	var name_edit := LineEdit.new()
	name_edit.name = "%sNameEdit" % team_prefix
	name_edit.max_length = 12
	name_edit.placeholder_text = "Home" if team == 0 else "Away"
	name_edit.custom_minimum_size = Vector2(0.0, 38.0)
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.add_theme_font_size_override("font_size", 14)
	name_edit.add_theme_color_override("font_color", Color(0.94, 0.98, 0.96, 1.0))
	name_edit.add_theme_color_override("font_placeholder_color", Color(0.58, 0.68, 0.66, 0.75))
	name_edit.add_theme_color_override("caret_color", Color(0.55, 0.93, 0.76, 1.0))
	name_edit.add_theme_color_override("selection_color", Color(0.18, 0.60, 0.38, 0.75))
	name_edit.add_theme_stylebox_override(
		"normal",
		_make_input_style(Color(0.03, 0.05, 0.075, 0.96), Color(1.0, 1.0, 1.0, 0.18))
	)
	name_edit.add_theme_stylebox_override(
		"focus",
		_make_input_style(Color(0.035, 0.06, 0.085, 0.98), Color(0.55, 0.93, 0.76, 0.85))
	)
	name_box.add_child(name_edit)
	_name_edits.append(name_edit)

	var color_title := _make_label("SHIRT COLOUR", 9, Color(0.68, 0.80, 0.78, 0.85))
	layout.add_child(color_title)

	var colors_flow := HFlowContainer.new()
	colors_flow.name = "%sColorRow" % team_prefix
	colors_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	colors_flow.add_theme_constant_override("h_separation", 4)
	colors_flow.add_theme_constant_override("v_separation", 4)
	layout.add_child(colors_flow)

	for index in range(TEAM_COLORS.size()):
		var entry: Dictionary = TEAM_COLORS[index]
		var color_hex := String(entry["hex"])
		var color_button := Button.new()
		color_button.name = "%sColor%dButton" % [team_prefix, index]
		color_button.custom_minimum_size = Vector2(32.0, 32.0)
		color_button.focus_mode = Control.FOCUS_NONE
		color_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		color_button.tooltip_text = String(entry["name"])
		color_button.pressed.connect(_on_color_pressed.bind(team, index, color_hex))
		colors_flow.add_child(color_button)
		_color_buttons[team].append(color_button)

	layout.add_child(_build_selector_row(team, team_prefix, "FORMATION", FORMATION_OPTIONS, _formation_options, "FormationOption"))
	var pressing_labels: Array = []
	for entry in PRESSING_OPTIONS:
		pressing_labels.append(String(entry["label"]))
	layout.add_child(_build_selector_row(team, team_prefix, "PRESSING", pressing_labels, _pressing_options, "PressingOption"))

	return card


func _build_selector_row(
	team: int,
	team_prefix: String,
	label_text: String,
	items: Array,
	store: Array,
	node_suffix: String
) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "%s%sRow" % [team_prefix, label_text.capitalize().replace(" ", "")]
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)

	var label := _make_label(label_text, 9, Color(0.68, 0.80, 0.78, 0.85))
	label.custom_minimum_size = Vector2(78.0, 0.0)
	row.add_child(label)

	var option := OptionButton.new()
	option.name = "%s%s" % [team_prefix, node_suffix]
	option.custom_minimum_size = Vector2(0.0, 36.0)
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	for index in range(items.size()):
		option.add_item(String(items[index]), index)
	row.add_child(option)
	store.append(option)
	return row


func _build_vs_badge() -> PanelContainer:
	var badge := PanelContainer.new()
	badge.name = "VsBadge"
	badge.custom_minimum_size = Vector2(56.0, 56.0)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.11, 1.0)
	style.border_color = Color(0.55, 0.93, 0.76, 0.55)
	style.set_border_width_all(2)
	style.set_corner_radius_all(28)
	badge.add_theme_stylebox_override("panel", style)

	var label := _make_label("VS", 18, Color(0.95, 0.99, 0.97, 1.0))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(label)
	return badge


func _update_layout() -> void:
	if not _built or _teams_grid == null:
		return
	var viewport := get_viewport()
	if viewport == null:
		return
	var view_size := viewport.get_visible_rect().size
	var portrait := view_size.x < view_size.y
	_teams_grid.columns = 1 if portrait else 3
	var content_width := minf(760.0, maxf(view_size.x - 24.0, 240.0))
	var side_margin := maxf(12.0, (view_size.x - content_width) * 0.5)
	_content_margin.add_theme_constant_override("margin_left", int(side_margin))
	_content_margin.add_theme_constant_override("margin_right", int(side_margin))
	_content_margin.add_theme_constant_override("margin_top", 18)
	_content_margin.add_theme_constant_override("margin_bottom", 20)


func _apply_config(config: Dictionary) -> void:
	var clean := _sanitize_config(config)
	_name_edits[0].text = String(clean["home_name"])
	_name_edits[1].text = String(clean["away_name"])
	_selected_colors[0] = String(clean["home_color"])
	_selected_colors[1] = String(clean["away_color"])
	_select_option_by_id(_formation_options[0], FORMATION_OPTIONS.find(String(clean["home_formation"])))
	_select_option_by_id(_formation_options[1], FORMATION_OPTIONS.find(String(clean["away_formation"])))
	_select_option_by_id(_pressing_options[0], _pressing_index(String(clean["home_pressing"])))
	_select_option_by_id(_pressing_options[1], _pressing_index(String(clean["away_pressing"])))
	_selected_minutes = int(clean["match_minutes"])
	_selected_speed = int(clean["simulation_speed"])
	_refresh_team_visuals(0)
	_refresh_team_visuals(1)
	_refresh_chip_styles()


func _select_option_by_id(option: OptionButton, target_id: int) -> void:
	if option == null or target_id < 0:
		return
	for index in range(option.item_count):
		if option.get_item_id(index) == target_id:
			option.select(index)
			return


func _pressing_index(level_id: String) -> int:
	for index in range(PRESSING_OPTIONS.size()):
		if String(PRESSING_OPTIONS[index]["id"]) == level_id:
			return index
	return 1


func _refresh_team_visuals(team: int) -> void:
	var selected_index := _color_index_for_hex(_selected_colors[team])
	var color := Color.from_string(_selected_colors[team], Color.WHITE)
	var buttons: Array = _color_buttons[team]
	for index in range(buttons.size()):
		var button: Button = buttons[index]
		var swatch_color := Color.from_string(String(TEAM_COLORS[index]["hex"]), Color.WHITE)
		var selected := index == selected_index
		button.add_theme_stylebox_override(
			"normal",
			_color_button_style(swatch_color, Color(1.0, 1.0, 1.0, 0.95) if selected else Color(0.0, 0.0, 0.0, 0.4), 2 if selected else 1)
		)
		button.add_theme_stylebox_override(
			"hover",
			_color_button_style(swatch_color, Color(1.0, 1.0, 1.0, 0.75), 2)
		)
		button.add_theme_stylebox_override(
			"pressed",
			_color_button_style(swatch_color, Color(1.0, 1.0, 1.0, 0.95), 2)
		)
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	if team < _swatch_previews.size():
		_swatch_previews[team].add_theme_stylebox_override("panel", _swatch_preview_style(color))
	if team < _team_cards.size():
		_team_cards[team].add_theme_stylebox_override("panel", _card_style(color))


func _refresh_chip_styles() -> void:
	for minutes in _length_buttons.keys():
		var button: Button = _length_buttons[minutes]
		_style_toggle_button(button, int(minutes) == _selected_minutes)
	for speed in _speed_buttons.keys():
		var button: Button = _speed_buttons[speed]
		_style_toggle_button(button, int(speed) == _selected_speed)


func _on_color_pressed(team: int, _index: int, color_hex: String) -> void:
	_selected_colors[team] = color_hex
	_refresh_team_visuals(team)


func _on_length_pressed(minutes: int) -> void:
	_selected_minutes = minutes
	_refresh_chip_styles()


func _on_speed_pressed(speed: int) -> void:
	_selected_speed = speed
	_refresh_chip_styles()


func _on_kick_off_pressed() -> void:
	var config := get_current_config()
	_name_edits[0].text = String(config["home_name"])
	_name_edits[1].text = String(config["away_name"])
	save_config(config)
	kick_off_requested.emit(config)


func _on_season_mode_pressed() -> void:
	season_requested.emit()


func _on_shootout_pressed() -> void:
	var config := get_current_config()
	_name_edits[0].text = String(config["home_name"])
	_name_edits[1].text = String(config["away_name"])
	save_config(config)
	shootout_requested.emit(config)


func get_current_config() -> Dictionary:
	var home_formation_id := _formation_options[0].get_selected_id()
	var away_formation_id := _formation_options[1].get_selected_id()
	var home_pressing_id := _pressing_options[0].get_selected_id()
	var away_pressing_id := _pressing_options[1].get_selected_id()
	return _sanitize_config({
		"home_name": _name_edits[0].text,
		"away_name": _name_edits[1].text,
		"home_color": _selected_colors[0],
		"away_color": _selected_colors[1],
		"home_formation": FORMATION_OPTIONS[clampi(home_formation_id, 0, FORMATION_OPTIONS.size() - 1)],
		"away_formation": FORMATION_OPTIONS[clampi(away_formation_id, 0, FORMATION_OPTIONS.size() - 1)],
		"home_pressing": String(PRESSING_OPTIONS[clampi(home_pressing_id, 0, PRESSING_OPTIONS.size() - 1)]["id"]),
		"away_pressing": String(PRESSING_OPTIONS[clampi(away_pressing_id, 0, PRESSING_OPTIONS.size() - 1)]["id"]),
		"match_minutes": _selected_minutes,
		"simulation_speed": _selected_speed,
	})


func load_saved_config() -> Dictionary:
	var defaults := _default_config()
	var config_file := ConfigFile.new()
	if config_file.load(save_path) != OK:
		return _sanitize_config(defaults)
	var raw := {}
	for key in defaults.keys():
		raw[key] = config_file.get_value(SAVE_SECTION, key, defaults[key])
	return _sanitize_config(raw)


func save_config(config: Dictionary) -> void:
	var clean := _sanitize_config(config)
	var config_file := ConfigFile.new()
	for key in clean.keys():
		config_file.set_value(SAVE_SECTION, key, clean[key])
	config_file.save(save_path)


func _default_config() -> Dictionary:
	return {
		"home_name": "HOME",
		"away_name": "AWAY",
		"home_color": "#d62828",
		"away_color": "#1d4ed8",
		"home_formation": "4-3-3",
		"away_formation": "4-4-2",
		"home_pressing": "balanced",
		"away_pressing": "balanced",
		"match_minutes": 90,
		"simulation_speed": 1,
	}


func _sanitize_config(raw: Dictionary) -> Dictionary:
	var defaults := _default_config()
	var clean := defaults.duplicate(true)
	clean["home_name"] = _clean_name(String(raw.get("home_name", defaults["home_name"])), "HOME")
	clean["away_name"] = _clean_name(String(raw.get("away_name", defaults["away_name"])), "AWAY")

	var home_color := _canonical_color(String(raw.get("home_color", defaults["home_color"])))
	clean["home_color"] = home_color if not home_color.is_empty() else String(defaults["home_color"])
	var away_color := _canonical_color(String(raw.get("away_color", defaults["away_color"])))
	clean["away_color"] = away_color if not away_color.is_empty() else String(defaults["away_color"])

	var home_formation := String(raw.get("home_formation", defaults["home_formation"]))
	clean["home_formation"] = home_formation if FORMATION_OPTIONS.has(home_formation) else String(defaults["home_formation"])
	var away_formation := String(raw.get("away_formation", defaults["away_formation"]))
	clean["away_formation"] = away_formation if FORMATION_OPTIONS.has(away_formation) else String(defaults["away_formation"])

	var home_pressing := String(raw.get("home_pressing", defaults["home_pressing"]))
	clean["home_pressing"] = home_pressing if _pressing_exists(home_pressing) else String(defaults["home_pressing"])
	var away_pressing := String(raw.get("away_pressing", defaults["away_pressing"]))
	clean["away_pressing"] = away_pressing if _pressing_exists(away_pressing) else String(defaults["away_pressing"])

	var minutes := int(raw.get("match_minutes", defaults["match_minutes"]))
	clean["match_minutes"] = minutes if MATCH_LENGTH_OPTIONS.has(minutes) else int(defaults["match_minutes"])
	var speed := int(raw.get("simulation_speed", defaults["simulation_speed"]))
	clean["simulation_speed"] = speed if SPEED_OPTIONS.has(speed) else int(defaults["simulation_speed"])
	return clean


func _pressing_exists(level_id: String) -> bool:
	for entry in PRESSING_OPTIONS:
		if String(entry["id"]) == level_id:
			return true
	return false


func _clean_name(value: String, fallback: String) -> String:
	var trimmed := value.strip_edges()
	if trimmed.is_empty():
		return fallback
	if trimmed.length() > 12:
		return trimmed.substr(0, 12)
	return trimmed


func _canonical_color(hex: String) -> String:
	for entry in TEAM_COLORS:
		if String(entry["hex"]).to_lower() == hex.to_lower():
			return String(entry["hex"])
	return ""


func _color_index_for_hex(hex: String) -> int:
	for index in range(TEAM_COLORS.size()):
		if String(TEAM_COLORS[index]["hex"]).to_lower() == hex.to_lower():
			return index
	return 0


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label


func _make_chip(text: String, node_name: String) -> Button:
	return _make_button(text, node_name, 12, Vector2(64.0, 38.0))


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


func _style_toggle_button(button: Button, active: bool) -> void:
	button.add_theme_stylebox_override(
		"normal",
		_active_button_style if active else _idle_button_style
	)
	button.add_theme_color_override(
		"font_color",
		Color(1.0, 1.0, 1.0) if active else Color(0.86, 0.94, 0.92)
	)


func _make_button_style(
	background: Color,
	border: Color,
	margin_h: float,
	margin_v: float
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = margin_h
	style.content_margin_right = margin_h
	style.content_margin_top = margin_v
	style.content_margin_bottom = margin_v
	return style


func _make_input_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(9)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	return style


func _card_style(team_color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.078, 0.112, 0.96)
	style.border_color = Color(team_color.r, team_color.g, team_color.b, 0.62)
	style.set_border_width_all(1)
	style.set_corner_radius_all(16)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	return style


func _swatch_preview_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = Color(1.0, 1.0, 1.0, 0.38)
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	return style


func _color_button_style(color: Color, border: Color, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(16)
	return style


func _set_full_rect(control: Control) -> void:
	control.anchor_left = 0.0
	control.anchor_top = 0.0
	control.anchor_right = 1.0
	control.anchor_bottom = 1.0
	control.offset_left = 0.0
	control.offset_top = 0.0
	control.offset_right = 0.0
	control.offset_bottom = 0.0
