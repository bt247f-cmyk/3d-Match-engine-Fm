extends CanvasLayer

signal closed

const TEAM_STAT_ROWS := [
	{"key": "possession", "label": "Possession", "format": "percent"},
	{"key": "shots", "label": "Shots", "format": "int"},
	{"key": "shots_on_target", "label": "Shots on Target", "format": "int"},
	{"key": "pass_accuracy", "label": "Pass Accuracy", "format": "percent"},
	{"key": "xg", "label": "Expected Goals (xG)", "format": "xg"},
]
const STAT_COLUMNS := [
	{"key": "min", "label": "MIN", "width": 28.0},
	{"key": "tch", "label": "TCH", "width": 28.0},
	{"key": "pas", "label": "PAS", "width": 32.0},
	{"key": "sho", "label": "SHO", "width": 28.0},
	{"key": "tkl", "label": "TKL", "width": 28.0},
]
const TEAM_COLORS := [
	Color(1.0, 0.42, 0.38, 1.0),
	Color(0.43, 0.66, 1.0, 1.0),
]

var _simulation
var _team_names: Array[String] = ["HOME", "AWAY"]
var _active_team := 0
var _built := false
var _team_stats_open := false

var _score_value_label: Label
var _score_home_label: Label
var _score_away_label: Label
var _team_buttons: Array = []
var _top_rating_badge: PanelContainer
var _top_rating_label: Label
var _top_name_label: Label
var _top_line_label: Label
var _player_list: VBoxContainer
var _team_stats_button: Button
var _team_stats_panel: Control
var _team_stat_labels: Dictionary = {}

var _row_idle_style: StyleBoxFlat
var _row_highlight_style: StyleBoxFlat
var _idle_button_style: StyleBoxFlat
var _hover_button_style: StyleBoxFlat
var _active_button_style: StyleBoxFlat
var _pressed_button_style: StyleBoxFlat


func _ready() -> void:
	_ensure_built()


func setup(
	simulation_node,
	home_name: String = "HOME",
	away_name: String = "AWAY"
) -> void:
	_ensure_built()
	_simulation = simulation_node
	_team_names[0] = _clean_team_name(home_name, "HOME")
	_team_names[1] = _clean_team_name(away_name, "AWAY")
	_active_team = 0
	_apply_team_names()
	_refresh()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_init_styles()
	_build_interface()


func _init_styles() -> void:
	_idle_button_style = _make_button_style(
		Color(0.07, 0.11, 0.16, 0.96),
		Color(1.0, 1.0, 1.0, 0.22)
	)
	_hover_button_style = _make_button_style(
		Color(0.11, 0.16, 0.22, 0.98),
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

	_row_idle_style = StyleBoxFlat.new()
	_row_idle_style.bg_color = Color(0.055, 0.085, 0.12, 0.85)
	_row_idle_style.border_color = Color(1.0, 1.0, 1.0, 0.07)
	_row_idle_style.set_border_width_all(1)
	_row_idle_style.set_corner_radius_all(8)
	_row_idle_style.content_margin_left = 6.0
	_row_idle_style.content_margin_right = 6.0
	_row_idle_style.content_margin_top = 4.0
	_row_idle_style.content_margin_bottom = 4.0

	_row_highlight_style = StyleBoxFlat.new()
	_row_highlight_style.bg_color = Color(0.09, 0.16, 0.16, 0.95)
	_row_highlight_style.border_color = Color(0.54, 0.90, 0.72, 0.85)
	_row_highlight_style.set_border_width_all(1)
	_row_highlight_style.set_corner_radius_all(8)
	_row_highlight_style.content_margin_left = 6.0
	_row_highlight_style.content_margin_right = 6.0
	_row_highlight_style.content_margin_top = 4.0
	_row_highlight_style.content_margin_bottom = 4.0


func _build_interface() -> void:
	var root := Control.new()
	root.name = "AnalysisRoot"
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	root.anchor_left = 0.0
	root.anchor_top = 0.0
	root.anchor_right = 1.0
	root.anchor_bottom = 1.0
	root.offset_left = 0.0
	root.offset_top = 0.0
	root.offset_right = 0.0
	root.offset_bottom = 0.0

	var backdrop := ColorRect.new()
	backdrop.name = "AnalysisBackdrop"
	backdrop.color = Color(0.015, 0.028, 0.045, 1.0)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(backdrop)
	backdrop.anchor_left = 0.0
	backdrop.anchor_top = 0.0
	backdrop.anchor_right = 1.0
	backdrop.anchor_bottom = 1.0
	backdrop.offset_left = 0.0
	backdrop.offset_top = 0.0
	backdrop.offset_right = 0.0
	backdrop.offset_bottom = 0.0

	var margin := MarginContainer.new()
	margin.name = "AnalysisMargin"
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	root.add_child(margin)
	margin.anchor_left = 0.0
	margin.anchor_top = 0.0
	margin.anchor_right = 1.0
	margin.anchor_bottom = 1.0
	margin.offset_left = 0.0
	margin.offset_top = 0.0
	margin.offset_right = 0.0
	margin.offset_bottom = 0.0
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)

	var layout := VBoxContainer.new()
	layout.name = "AnalysisLayout"
	layout.add_theme_constant_override("separation", 8)
	margin.add_child(layout)

	_build_score_banner(layout)
	_build_team_tabs(layout)
	_build_top_performer_card(layout)
	_build_player_table(layout)
	_build_team_stats_strip(layout)


func _build_score_banner(layout: VBoxContainer) -> void:
	var banner := PanelContainer.new()
	banner.name = "AnalysisScoreBanner"
	banner.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.035, 0.058, 0.08, 0.98),
			Color(1.0, 1.0, 1.0, 0.16),
			12.0,
			8.0,
			14
		)
	)
	layout.add_child(banner)

	var banner_layout := VBoxContainer.new()
	banner_layout.name = "AnalysisBannerLayout"
	banner_layout.add_theme_constant_override("separation", 4)
	banner.add_child(banner_layout)

	var title_row := HBoxContainer.new()
	title_row.name = "AnalysisTitleRow"
	title_row.add_theme_constant_override("separation", 6)
	banner_layout.add_child(title_row)

	var title := _make_label("MATCH ANALYSIS", 10, Color(0.54, 0.90, 0.72, 0.95))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)

	var close_button := _make_button("Close", "AnalysisCloseButton", 11, Vector2(58.0, 30.0))
	close_button.pressed.connect(_on_close_pressed)
	title_row.add_child(close_button)

	var score_row := HBoxContainer.new()
	score_row.name = "AnalysisScoreRow"
	score_row.alignment = BoxContainer.ALIGNMENT_CENTER
	score_row.add_theme_constant_override("separation", 8)
	banner_layout.add_child(score_row)

	_score_home_label = _make_label("HOME", 12, Color(TEAM_COLORS[0]))
	_score_home_label.name = "AnalysisHomeLabel"
	_score_home_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_score_home_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	score_row.add_child(_score_home_label)

	_score_value_label = _make_label("0 - 0", 22, Color(0.97, 0.99, 0.98, 1.0))
	_score_value_label.name = "AnalysisScoreLabel"
	_score_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_row.add_child(_score_value_label)

	_score_away_label = _make_label("AWAY", 12, Color(TEAM_COLORS[1]))
	_score_away_label.name = "AnalysisAwayLabel"
	_score_away_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_score_away_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	score_row.add_child(_score_away_label)


func _build_team_tabs(layout: VBoxContainer) -> void:
	var tab_row := HBoxContainer.new()
	tab_row.name = "AnalysisTabRow"
	tab_row.add_theme_constant_override("separation", 6)
	layout.add_child(tab_row)

	for team in [0, 1]:
		var team_index := int(team)
		var tab_button := _make_button(
			"HOME" if team_index == 0 else "AWAY",
			"Analysis%sTab" % ("Home" if team_index == 0 else "Away"),
			12,
			Vector2(0.0, 36.0)
		)
		tab_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_button.pressed.connect(_on_team_selected.bind(team_index))
		tab_row.add_child(tab_button)
		_team_buttons.append(tab_button)


func _build_top_performer_card(layout: VBoxContainer) -> void:
	var card := PanelContainer.new()
	card.name = "TopPerformerCard"
	card.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.04, 0.07, 0.10, 0.96),
			Color(1.0, 1.0, 1.0, 0.14),
			10.0,
			8.0,
			12
		)
	)
	layout.add_child(card)

	var row := HBoxContainer.new()
	row.name = "TopPerformerRow"
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)

	_top_rating_badge = PanelContainer.new()
	_top_rating_badge.name = "TopPerformerBadge"
	_top_rating_badge.custom_minimum_size = Vector2(58.0, 58.0)
	_top_rating_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_top_rating_badge.add_theme_stylebox_override(
		"panel",
		_rating_chip_style(6.0, true)
	)
	row.add_child(_top_rating_badge)

	_top_rating_label = _make_label("-", 24, Color(1.0, 1.0, 1.0, 1.0))
	_top_rating_label.name = "TopPerformerRating"
	_top_rating_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_top_rating_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_top_rating_badge.add_child(_top_rating_label)

	var info := VBoxContainer.new()
	info.name = "TopPerformerInfo"
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)

	var caption := _make_label("TOP PERFORMER", 9, Color(0.54, 0.90, 0.72, 0.95))
	info.add_child(caption)

	_top_name_label = _make_label("No player data", 14, Color(0.97, 0.99, 0.98, 1.0))
	_top_name_label.name = "TopPerformerName"
	info.add_child(_top_name_label)

	_top_line_label = _make_label("", 10, Color(0.76, 0.86, 0.84, 0.9))
	_top_line_label.name = "TopPerformerLine"
	_top_line_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_top_line_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	info.add_child(_top_line_label)


func _build_player_table(layout: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	header.name = "AnalysisTableHeader"
	header.add_theme_constant_override("separation", 3)
	layout.add_child(header)

	var player_title := _make_label("PLAYER", 9, Color(0.54, 0.90, 0.72, 0.95))
	player_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(player_title)

	for column in STAT_COLUMNS:
		var column_label := _make_label(String(column["label"]), 9, Color(0.54, 0.90, 0.72, 0.95))
		column_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		column_label.custom_minimum_size = Vector2(float(column["width"]), 0.0)
		header.add_child(column_label)

	var rating_title := _make_label("RTG", 9, Color(0.54, 0.90, 0.72, 0.95))
	rating_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rating_title.custom_minimum_size = Vector2(38.0, 0.0)
	header.add_child(rating_title)

	var scroll := ScrollContainer.new()
	scroll.name = "AnalysisPlayerScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)

	_player_list = VBoxContainer.new()
	_player_list.name = "AnalysisPlayerList"
	_player_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_player_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_player_list)


func _build_team_stats_strip(layout: VBoxContainer) -> void:
	var strip := PanelContainer.new()
	strip.name = "AnalysisTeamStatsStrip"
	strip.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.035, 0.058, 0.08, 0.98),
			Color(1.0, 1.0, 1.0, 0.14),
			10.0,
			8.0,
			12
		)
	)
	layout.add_child(strip)

	var strip_layout := VBoxContainer.new()
	strip_layout.name = "TeamStatsStripLayout"
	strip_layout.add_theme_constant_override("separation", 6)
	strip.add_child(strip_layout)

	_team_stats_button = _make_button(
		"Team Statistics",
		"TeamStatsToggleButton",
		11,
		Vector2(0.0, 34.0)
	)
	_team_stats_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_team_stats_button.pressed.connect(_on_team_stats_toggle_pressed)
	strip_layout.add_child(_team_stats_button)

	_team_stats_panel = VBoxContainer.new()
	_team_stats_panel.name = "TeamStatsPanel"
	_team_stats_panel.visible = false
	_team_stats_panel.add_theme_constant_override("separation", 4)
	strip_layout.add_child(_team_stats_panel)

	for row_def in TEAM_STAT_ROWS:
		var stat_key := String(row_def["key"])
		var row := HBoxContainer.new()
		row.name = "TeamStatRow_%s" % stat_key
		row.add_theme_constant_override("separation", 6)
		_team_stats_panel.add_child(row)

		var home_value := _make_label("0", 11, Color(0.96, 0.99, 0.97, 1.0))
		home_value.name = "TeamStatHome_%s" % stat_key
		home_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		home_value.custom_minimum_size = Vector2(52.0, 0.0)
		row.add_child(home_value)

		var title := _make_label(String(row_def["label"]), 10, Color(0.80, 0.90, 0.88, 0.88))
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(title)

		var away_value := _make_label("0", 11, Color(0.96, 0.99, 0.97, 1.0))
		away_value.name = "TeamStatAway_%s" % stat_key
		away_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		away_value.custom_minimum_size = Vector2(52.0, 0.0)
		row.add_child(away_value)

		_team_stat_labels[stat_key] = [home_value, away_value]


func _apply_team_names() -> void:
	if _score_home_label != null:
		_score_home_label.text = _team_names[0]
	if _score_away_label != null:
		_score_away_label.text = _team_names[1]
	for index in range(_team_buttons.size()):
		var button: Button = _team_buttons[index]
		button.text = _team_names[index]


func _on_team_selected(team: int) -> void:
	_active_team = clampi(team, 0, 1)
	_refresh()


func _on_team_stats_toggle_pressed() -> void:
	_team_stats_open = not _team_stats_open
	if _team_stats_panel != null:
		_team_stats_panel.visible = _team_stats_open
	if _team_stats_button != null:
		_team_stats_button.text = "Hide Team Statistics" if _team_stats_open else "Team Statistics"
		_style_toggle_button(_team_stats_button, _team_stats_open)


func _on_close_pressed() -> void:
	closed.emit()


func _refresh() -> void:
	if _simulation == null:
		return
	if _score_value_label != null:
		_score_value_label.text = "%d - %d" % [
			int(_simulation.home_score),
			int(_simulation.away_score),
		]
	for index in range(_team_buttons.size()):
		var button: Button = _team_buttons[index]
		_style_toggle_button(button, index == _active_team)
	var players := _sorted_players(_active_team)
	_refresh_top_performer(players)
	_refresh_player_list(players)
	_refresh_team_stats()


func _sorted_players(team: int) -> Array:
	var result: Array = []
	if _simulation != null and _simulation.has_method("get_player_analysis"):
		var data = _simulation.get_player_analysis(team)
		if data is Array:
			result = (data as Array).duplicate(true)
	result.sort_custom(func(a, b):
		var rating_a := float(a.get("rating", 0.0))
		var rating_b := float(b.get("rating", 0.0))
		if absf(rating_a - rating_b) > 0.0001:
			return rating_a > rating_b
		if int(a.get("goals", 0)) != int(b.get("goals", 0)):
			return int(a.get("goals", 0)) > int(b.get("goals", 0))
		if int(a.get("touches", 0)) != int(b.get("touches", 0)):
			return int(a.get("touches", 0)) > int(b.get("touches", 0))
		return int(a.get("number", 0)) < int(b.get("number", 0))
	)
	return result


func _refresh_top_performer(players: Array) -> void:
	if _top_rating_label == null:
		return
	if players.is_empty():
		_top_rating_label.text = "-"
		_top_rating_badge.add_theme_stylebox_override("panel", _rating_chip_style(0.0, true))
		_top_name_label.text = "No player data"
		_top_line_label.text = ""
		return
	var top: Dictionary = players[0]
	var rating := float(top.get("rating", 0.0))
	_top_rating_label.text = "%.1f" % rating
	_top_rating_badge.add_theme_stylebox_override("panel", _rating_chip_style(rating, true))
	_top_name_label.text = "%s No. %d · %s" % [
		_team_names[_active_team],
		int(top.get("number", 0)),
		String(top.get("role", "")),
	]
	_top_line_label.text = _format_top_line(top)


func _format_top_line(player: Dictionary) -> String:
	var parts := PackedStringArray()
	var goals := int(player.get("goals", 0))
	if goals > 0:
		parts.append("%d %s" % [goals, "goal" if goals == 1 else "goals"])
	var shots := int(player.get("shots", 0))
	parts.append("%d %s" % [shots, "shot" if shots == 1 else "shots"])
	parts.append("%d/%d passes" % [
		int(player.get("passes_completed", 0)),
		int(player.get("passes_attempted", 0)),
	])
	var tackles := int(player.get("tackles", 0))
	if tackles > 0:
		parts.append("%d %s" % [tackles, "tackle" if tackles == 1 else "tackles"])
	var saves := int(player.get("saves", 0))
	if saves > 0:
		parts.append("%d %s" % [saves, "save" if saves == 1 else "saves"])
	parts.append("%d touches" % int(player.get("touches", 0)))
	return " · ".join(parts)


func _refresh_player_list(players: Array) -> void:
	if _player_list == null:
		return
	for child in _player_list.get_children():
		_player_list.remove_child(child)
		child.queue_free()
	if players.is_empty():
		var empty_label := _make_label("No player data available.", 12, Color(0.78, 0.88, 0.85, 0.8))
		_player_list.add_child(empty_label)
		return
	for index in range(players.size()):
		var entry: Dictionary = players[index]
		_player_list.add_child(_build_player_row(index, entry))


func _build_player_row(row_index: int, entry: Dictionary) -> PanelContainer:
	var row := PanelContainer.new()
	row.name = "PlayerRow%d" % row_index
	row.add_theme_stylebox_override(
		"panel",
		_row_highlight_style if row_index == 0 else _row_idle_style
	)

	var box := HBoxContainer.new()
	box.name = "PlayerRowLayout"
	box.add_theme_constant_override("separation", 3)
	row.add_child(box)

	var name_color := Color(0.96, 0.99, 0.97, 1.0)
	if row_index == 0:
		name_color = Color(0.70, 0.98, 0.84, 1.0)
	var name_label := _make_label(
		"%d  %s" % [int(entry.get("number", 0)), String(entry.get("role", ""))],
		11,
		name_color
	)
	name_label.name = "PlayerRowName"
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(name_label)

	var values := {
		"min": str(int(entry.get("minutes", 0))),
		"tch": str(int(entry.get("touches", 0))),
		"pas": str(int(entry.get("passes_completed", 0))),
		"sho": str(int(entry.get("shots", 0))),
		"tkl": str(int(entry.get("tackles", 0))),
	}
	for column in STAT_COLUMNS:
		var column_key := String(column["key"])
		var value_label := _make_label(String(values.get(column_key, "0")), 11, Color(0.86, 0.94, 0.92, 0.95))
		value_label.name = "PlayerRowStat_%s" % column_key
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.custom_minimum_size = Vector2(float(column["width"]), 0.0)
		if column_key == "pas":
			value_label.tooltip_text = "%d/%d passes" % [
				int(entry.get("passes_completed", 0)),
				int(entry.get("passes_attempted", 0)),
			]
		box.add_child(value_label)

	var rating := float(entry.get("rating", 0.0))
	var chip := PanelContainer.new()
	chip.name = "PlayerRowRatingChip"
	chip.custom_minimum_size = Vector2(38.0, 22.0)
	chip.add_theme_stylebox_override("panel", _rating_chip_style(rating, false))
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(chip)

	var rating_label := _make_label("%.1f" % rating, 11, Color(1.0, 1.0, 1.0, 1.0))
	rating_label.name = "PlayerRatingLabel"
	rating_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rating_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chip.add_child(rating_label)

	return row


func _refresh_team_stats() -> void:
	_set_team_stat_row("possession", "%d%%" % _get_possession(0), "%d%%" % _get_possession(1))
	_set_team_stat_row("shots", str(_get_shots(0)), str(_get_shots(1)))
	_set_team_stat_row("shots_on_target", str(_get_shots_on_target(0)), str(_get_shots_on_target(1)))
	_set_team_stat_row("pass_accuracy", "%d%%" % _get_pass_accuracy(0), "%d%%" % _get_pass_accuracy(1))
	_set_team_stat_row("xg", "%.2f" % _get_xg(0), "%.2f" % _get_xg(1))


func _set_team_stat_row(key: String, home_text: String, away_text: String) -> void:
	if not _team_stat_labels.has(key):
		return
	var labels: Array = _team_stat_labels[key]
	var home_label: Label = labels[0]
	var away_label: Label = labels[1]
	home_label.text = home_text
	away_label.text = away_text


func _get_possession(team: int) -> int:
	if _simulation != null and _simulation.has_method("get_possession_percent"):
		return int(_simulation.get_possession_percent(team))
	return 50


func _get_shots(team: int) -> int:
	if _simulation != null and _simulation.has_method("get_shots"):
		return int(_simulation.get_shots(team))
	return 0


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


func _rating_color(rating: float) -> Color:
	if rating >= 8.0:
		return Color(0.12, 0.63, 0.38, 0.98)
	if rating >= 7.0:
		return Color(0.34, 0.62, 0.24, 0.98)
	if rating >= 6.0:
		return Color(0.72, 0.55, 0.16, 0.98)
	return Color(0.68, 0.27, 0.24, 0.98)


func _rating_chip_style(rating: float, large: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = _rating_color(rating)
	style.set_corner_radius_all(18 if large else 8)
	style.content_margin_left = 4.0
	style.content_margin_right = 4.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	return style


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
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


func _clean_team_name(value: String, fallback: String) -> String:
	var trimmed := value.strip_edges()
	if trimmed.is_empty():
		return fallback
	if trimmed.length() > 12:
		return trimmed.substr(0, 12)
	return trimmed
