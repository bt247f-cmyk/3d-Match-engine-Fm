extends Control

const SEASON_MANAGER = preload("res://scripts/SeasonManager.gd")
const POSITION_WIDTH := 22.0
const PLAYED_WIDTH := 24.0
const GD_WIDTH := 34.0
const POINTS_WIDTH := 32.0

var save_path := SEASON_MANAGER.SAVE_PATH
var auto_change_scene := true

var _view_root: Control
var _content_margin: MarginContainer
var _force_setup := false
var _setup_club_count := 6
var _setup_selected_club := 0

var _idle_button_style: StyleBoxFlat
var _hover_button_style: StyleBoxFlat
var _active_button_style: StyleBoxFlat
var _pressed_button_style: StyleBoxFlat


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_init_styles()
	var background := ColorRect.new()
	background.name = "SeasonBackground"
	background.color = Color(0.022, 0.038, 0.064, 1.0)
	background.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(background)
	_set_full_rect(background)
	_render()
	var viewport := get_viewport()
	if viewport != null and not viewport.size_changed.is_connected(_update_layout):
		viewport.size_changed.connect(_update_layout)


func _init_styles() -> void:
	_idle_button_style = _make_button_style(
		Color(0.06, 0.09, 0.13, 0.96),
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


func _render() -> void:
	if _view_root != null:
		remove_child(_view_root)
		_view_root.queue_free()
	_view_root = null
	_content_margin = null

	_view_root = Control.new()
	_view_root.name = "HubView"
	_view_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view_root)
	_set_full_rect(_view_root)

	var season := SEASON_MANAGER.load_season(save_path)
	if season.is_empty() or _force_setup:
		_build_setup_view()
	else:
		_build_hub_view(season)
	_update_layout()


func _update_layout() -> void:
	if _content_margin == null or not is_instance_valid(_content_margin):
		return
	var viewport := get_viewport()
	if viewport == null:
		return
	var view_size := viewport.get_visible_rect().size
	var content_width := minf(760.0, maxf(view_size.x - 24.0, 240.0))
	var side_margin := maxf(12.0, (view_size.x - content_width) * 0.5)
	_content_margin.add_theme_constant_override("margin_left", int(side_margin))
	_content_margin.add_theme_constant_override("margin_right", int(side_margin))
	_content_margin.add_theme_constant_override("margin_top", 14)
	_content_margin.add_theme_constant_override("margin_bottom", 96 if _content_margin.has_meta("has_footer") else 16)


func _build_setup_view() -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "SetupScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_view_root.add_child(scroll)
	_set_full_rect(scroll)

	_content_margin = MarginContainer.new()
	_content_margin.name = "SetupMargin"
	_content_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(_content_margin)

	var content := VBoxContainer.new()
	content.name = "SeasonSetupContent"
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	_content_margin.add_child(content)

	content.add_child(_build_header("NEW SEASON"))

	var subtitle := _make_label("Create a league season and pick your club", 12, Color(0.70, 0.82, 0.80, 0.82))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(subtitle)

	var panel := PanelContainer.new()
	panel.name = "SeasonSetupPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.04, 0.065, 0.095, 0.96),
			Color(1.0, 1.0, 1.0, 0.16),
			14.0,
			12.0,
			16
		)
	)
	content.add_child(panel)

	var panel_layout := VBoxContainer.new()
	panel_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_layout.add_theme_constant_override("separation", 10)
	panel.add_child(panel_layout)

	var count_title := _make_label("NUMBER OF CLUBS", 10, Color(0.54, 0.90, 0.72, 0.95))
	panel_layout.add_child(count_title)

	var count_row := HBoxContainer.new()
	count_row.name = "ClubCountRow"
	count_row.alignment = BoxContainer.ALIGNMENT_CENTER
	count_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count_row.add_theme_constant_override("separation", 6)
	panel_layout.add_child(count_row)

	for count_option in SEASON_MANAGER.CLUB_COUNT_OPTIONS:
		var count_value := int(count_option)
		var count_button := _make_button(
			"%d Clubs" % count_value,
			"ClubCount%dButton" % count_value,
			11,
			Vector2(62.0, 38.0)
		)
		_style_toggle_button(count_button, count_value == _setup_club_count)
		count_button.pressed.connect(_on_club_count_pressed.bind(count_value))
		count_row.add_child(count_button)

	var choice_title := _make_label("CHOOSE YOUR CLUB", 10, Color(0.54, 0.90, 0.72, 0.95))
	panel_layout.add_child(choice_title)

	var club_grid := GridContainer.new()
	club_grid.name = "ClubChoiceGrid"
	club_grid.columns = 2
	club_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	club_grid.add_theme_constant_override("h_separation", 8)
	club_grid.add_theme_constant_override("v_separation", 8)
	panel_layout.add_child(club_grid)

	for index in range(_setup_club_count):
		var club: Dictionary = SEASON_MANAGER.CLUB_POOL[index]
		var club_color := Color.from_string(String(club["color"]), Color.WHITE)
		var selected := index == _setup_selected_club
		var club_button := _make_button(
			String(club["name"]),
			"ClubChoice%dButton" % index,
			12,
			Vector2(0.0, 46.0)
		)
		club_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if selected:
			_style_toggle_button(club_button, true)
		else:
			club_button.add_theme_stylebox_override(
				"normal",
				_club_choice_style(club_color, false)
			)
			club_button.add_theme_stylebox_override(
				"hover",
				_club_choice_style(club_color, true)
			)
			club_button.add_theme_stylebox_override(
				"pressed",
				_club_choice_style(club_color, true)
			)
		club_button.pressed.connect(_on_club_selected.bind(index))
		club_grid.add_child(club_button)

	var start_button := _make_button("Start Season", "StartSeasonButton", 16, Vector2(0.0, 52.0))
	start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_toggle_button(start_button, true)
	start_button.pressed.connect(_on_start_season_pressed)
	content.add_child(start_button)


func _build_hub_view(season: Dictionary) -> void:
	var standings: Array = SEASON_MANAGER.compute_standings(season)
	var complete := SEASON_MANAGER.is_season_complete(season)
	var champion: Dictionary = SEASON_MANAGER.get_champion(season) if complete else {}
	var clubs: Array = season["clubs"]
	var user_club := int(season["user_club"])
	var fixtures: Array = season["fixtures"]
	var total_rounds := 0
	for fixture in fixtures:
		total_rounds = maxi(total_rounds, int(fixture["round"]))

	var scroll := ScrollContainer.new()
	scroll.name = "HubScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.anchor_left = 0.0
	scroll.anchor_top = 0.0
	scroll.anchor_right = 1.0
	scroll.anchor_bottom = 1.0
	scroll.offset_left = 0.0
	scroll.offset_top = 0.0
	scroll.offset_right = 0.0
	scroll.offset_bottom = -82.0
	_view_root.add_child(scroll)

	_content_margin = MarginContainer.new()
	_content_margin.name = "HubMargin"
	_content_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_margin.set_meta("has_footer", true)
	scroll.add_child(_content_margin)

	var content := VBoxContainer.new()
	content.name = "HubContent"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	_content_margin.add_child(content)

	content.add_child(_build_header("SEASON HUB"))

	var managing_label := _make_label(
		"Managing: %s" % String(clubs[user_club]["name"]),
		12,
		Color(0.62, 0.95, 0.78, 0.95)
	)
	managing_label.name = "ManagingClubLabel"
	content.add_child(managing_label)

	if complete:
		content.add_child(_build_champion_banner(champion))
	else:
		content.add_child(_build_upcoming_section(season, clubs, user_club))

	content.add_child(_build_league_table(standings, user_club, total_rounds, complete))
	content.add_child(_build_recent_results(season, clubs, user_club))

	_build_footer(season, complete)


func _build_header(title_text: String) -> HBoxContainer:
	var header := HBoxContainer.new()
	header.name = "SeasonHeader"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 8)
	var title := _make_label(title_text, 24, Color(0.97, 0.99, 0.98, 1.0))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var back_button := _make_button("Back", "SeasonBackButton", 11, Vector2(62.0, 34.0))
	back_button.pressed.connect(_on_back_pressed)
	header.add_child(back_button)
	return header


func _build_champion_banner(champion: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "ChampionBanner"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.12, 0.11, 0.045, 0.92),
			Color(0.96, 0.80, 0.35, 0.85),
			14.0,
			12.0,
			16
		)
	)
	var layout := VBoxContainer.new()
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 2)
	panel.add_child(layout)
	var title := _make_label("CHAMPIONS", 10, Color(0.98, 0.85, 0.48, 0.95))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(title)
	var name_label := _make_label(String(champion.get("club_name", "Champion")), 24, Color(1.0, 0.96, 0.82, 1.0))
	name_label.name = "ChampionName"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(name_label)
	var subtitle := _make_label("Final standings", 11, Color(0.86, 0.82, 0.68, 0.8))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(subtitle)
	return panel


func _build_upcoming_section(season: Dictionary, clubs: Array, user_club: int) -> VBoxContainer:
	var section := VBoxContainer.new()
	section.name = "UpcomingSection"
	section.mouse_filter = Control.MOUSE_FILTER_IGNORE
	section.add_theme_constant_override("separation", 6)
	var title := _make_label("UPCOMING FIXTURES", 10, Color(0.54, 0.90, 0.72, 0.95))
	section.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.name = "UpcomingFixturesScroll"
	scroll.custom_minimum_size = Vector2(0.0, 92.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	section.add_child(scroll)

	var row := HBoxContainer.new()
	row.name = "UpcomingFixturesRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	scroll.add_child(row)

	var upcoming: Array = SEASON_MANAGER.get_upcoming_fixtures(season, 6)
	for entry in upcoming:
		row.add_child(_build_fixture_card(entry, clubs, user_club))
	return section


func _build_fixture_card(entry: Dictionary, clubs: Array, user_club: int) -> PanelContainer:
	var home_index := int(entry["home"])
	var away_index := int(entry["away"])
	var is_user_match := home_index == user_club or away_index == user_club
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(176.0, 82.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.06, 0.14, 0.11, 0.95) if is_user_match else Color(0.05, 0.078, 0.112, 0.95),
			Color(0.55, 0.93, 0.76, 0.75) if is_user_match else Color(1.0, 1.0, 1.0, 0.15),
			8.0,
			6.0,
			12
		)
	)
	var layout := VBoxContainer.new()
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 2)
	panel.add_child(layout)

	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 4)
	layout.add_child(top_row)
	var round_label := _make_label("ROUND %d" % int(entry["round"]), 9, Color(0.54, 0.90, 0.72, 0.95))
	round_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(round_label)
	if is_user_match:
		var badge := _make_label("YOUR MATCH", 8, Color(0.98, 0.86, 0.48, 0.95))
		top_row.add_child(badge)

	layout.add_child(_build_fixture_team_row(clubs[home_index], user_club))
	layout.add_child(_build_fixture_team_row(clubs[away_index], user_club))
	return panel


func _build_fixture_team_row(club: Dictionary, user_club: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
	var dot := ColorRect.new()
	dot.color = Color.from_string(String(club["color"]), Color.WHITE)
	dot.custom_minimum_size = Vector2(8.0, 8.0)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(dot)
	var name_label := _make_label(String(club["name"]), 11, Color(0.94, 0.98, 0.96, 0.96))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	return row


func _build_league_table(
	standings: Array,
	user_club: int,
	total_rounds: int,
	complete: bool
) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "LeagueTablePanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.04, 0.065, 0.095, 0.96),
			Color(1.0, 1.0, 1.0, 0.16),
			8.0,
			8.0,
			14
		)
	)
	var layout := VBoxContainer.new()
	layout.name = "LeagueTableRows"
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 2)
	panel.add_child(layout)

	var title_row := HBoxContainer.new()
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_theme_constant_override("separation", 6)
	layout.add_child(title_row)
	var title := _make_label("LEAGUE TABLE", 10, Color(0.54, 0.90, 0.72, 0.95))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	var round_info := _make_label(
		"FINAL" if complete else "SEASON IN PROGRESS",
		9,
		Color(0.70, 0.82, 0.80, 0.75)
	)
	title_row.add_child(round_info)

	layout.add_child(_build_table_header_row())

	for index in range(standings.size()):
		var row: Dictionary = standings[index]
		layout.add_child(_build_standings_row(row, index + 1, int(row["club"]) == user_club))
		if index < standings.size() - 1:
			var divider := ColorRect.new()
			divider.color = Color(1.0, 1.0, 1.0, 0.06)
			divider.custom_minimum_size = Vector2(0.0, 1.0)
			divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
			layout.add_child(divider)
	return panel


func _build_table_header_row() -> MarginContainer:
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	margin.add_child(row)

	var pos_label := _make_label("#", 9, Color(0.68, 0.80, 0.78, 0.8))
	pos_label.custom_minimum_size = Vector2(POSITION_WIDTH, 0.0)
	pos_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(pos_label)

	var club_label := _make_label("CLUB", 9, Color(0.68, 0.80, 0.78, 0.8))
	club_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(club_label)

	var played_label := _make_label("P", 9, Color(0.68, 0.80, 0.78, 0.8))
	played_label.custom_minimum_size = Vector2(PLAYED_WIDTH, 0.0)
	played_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(played_label)

	var gd_label := _make_label("GD", 9, Color(0.68, 0.80, 0.78, 0.8))
	gd_label.custom_minimum_size = Vector2(GD_WIDTH, 0.0)
	gd_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(gd_label)

	var pts_label := _make_label("PTS", 9, Color(0.68, 0.80, 0.78, 0.8))
	pts_label.custom_minimum_size = Vector2(POINTS_WIDTH, 0.0)
	pts_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(pts_label)
	return margin


func _build_standings_row(row: Dictionary, position: int, is_user: bool) -> PanelContainer:
	var row_panel := PanelContainer.new()
	row_panel.name = "StandingsRow%d" % position
	row_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.20, 0.13, 0.72) if is_user else Color(0.0, 0.0, 0.0, 0.0)
	style.border_color = Color(0.55, 0.93, 0.76, 0.5) if is_user else Color(1.0, 1.0, 1.0, 0.0)
	style.set_border_width_all(1 if is_user else 0)
	style.set_corner_radius_all(8)
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	row_panel.add_theme_stylebox_override("panel", style)

	var layout := VBoxContainer.new()
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 2)
	row_panel.add_child(layout)

	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 4)
	layout.add_child(top_row)

	var position_color := Color(0.62, 0.95, 0.78, 0.95) if position <= 3 else Color(0.82, 0.90, 0.88, 0.72)
	var pos_label := _make_label(str(position), 11, position_color)
	pos_label.custom_minimum_size = Vector2(POSITION_WIDTH, 0.0)
	pos_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top_row.add_child(pos_label)

	var club_label := _make_label(
		String(row["club_name"]),
		12,
		Color(0.86, 1.0, 0.92, 1.0) if is_user else Color(0.94, 0.98, 0.96, 0.95)
	)
	club_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(club_label)

	if is_user:
		var you_label := _make_label("YOU", 8, Color(0.54, 0.90, 0.72, 0.95))
		top_row.add_child(you_label)

	var played_label := _make_label(str(int(row["played"])), 11, Color(0.82, 0.90, 0.88, 0.9))
	played_label.custom_minimum_size = Vector2(PLAYED_WIDTH, 0.0)
	played_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_row.add_child(played_label)

	var goal_difference := int(row["goal_difference"])
	var gd_text := ("+%d" % goal_difference) if goal_difference > 0 else str(goal_difference)
	var gd_color := Color(0.82, 0.90, 0.88, 0.9)
	if goal_difference > 0:
		gd_color = Color(0.62, 0.95, 0.78, 0.95)
	elif goal_difference < 0:
		gd_color = Color(0.95, 0.66, 0.62, 0.9)
	var gd_label := _make_label(gd_text, 11, gd_color)
	gd_label.custom_minimum_size = Vector2(GD_WIDTH, 0.0)
	gd_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_row.add_child(gd_label)

	var points_label := _make_label(str(int(row["points"])), 13, Color(0.98, 1.0, 0.99, 1.0))
	points_label.custom_minimum_size = Vector2(POINTS_WIDTH, 0.0)
	points_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_row.add_child(points_label)

	var detail_row := HBoxContainer.new()
	detail_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_row.add_theme_constant_override("separation", 4)
	layout.add_child(detail_row)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(POSITION_WIDTH, 0.0)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_row.add_child(spacer)

	detail_row.add_child(_make_stat_text("W %d" % int(row["wins"])))
	detail_row.add_child(_make_stat_text("D %d" % int(row["draws"])))
	detail_row.add_child(_make_stat_text("L %d" % int(row["losses"])))
	detail_row.add_child(_make_stat_text("GF %d" % int(row["goals_for"])))
	detail_row.add_child(_make_stat_text("GA %d" % int(row["goals_against"])))
	var form_title := _make_label("FORM", 8, Color(0.68, 0.80, 0.78, 0.75))
	detail_row.add_child(form_title)

	var form: Array = row["form"]
	var form_start := maxi(0, form.size() - 5)
	if form_start >= form.size():
		detail_row.add_child(_make_stat_text("-"))
	else:
		for form_index in range(form_start, form.size()):
			detail_row.add_child(_make_form_chip(String(form[form_index])))
	return row_panel


func _make_stat_text(text: String) -> Label:
	return _make_label(text, 9, Color(0.80, 0.89, 0.87, 0.8))


func _make_form_chip(result: String) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.custom_minimum_size = Vector2(13.0, 13.0)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(3)
	if result == "W":
		style.bg_color = Color(0.16, 0.55, 0.34, 0.95)
	elif result == "D":
		style.bg_color = Color(0.58, 0.48, 0.14, 0.95)
	else:
		style.bg_color = Color(0.55, 0.20, 0.20, 0.95)
	chip.add_theme_stylebox_override("panel", style)
	var label := _make_label(result, 8, Color(1.0, 1.0, 1.0, 0.95))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chip.add_child(label)
	return chip


func _build_recent_results(season: Dictionary, clubs: Array, user_club: int) -> VBoxContainer:
	var section := VBoxContainer.new()
	section.name = "RecentResultsSection"
	section.mouse_filter = Control.MOUSE_FILTER_IGNORE
	section.add_theme_constant_override("separation", 6)
	var title := _make_label("RECENT RESULTS", 10, Color(0.54, 0.90, 0.72, 0.95))
	section.add_child(title)

	var panel := PanelContainer.new()
	panel.name = "RecentResultsPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.04, 0.065, 0.095, 0.96),
			Color(1.0, 1.0, 1.0, 0.14),
			10.0,
			8.0,
			14
		)
	)
	section.add_child(panel)

	var layout := VBoxContainer.new()
	layout.name = "RecentResultsList"
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 4)
	panel.add_child(layout)

	var results: Array = SEASON_MANAGER.get_recent_results(season, 8)
	if results.is_empty():
		var empty_label := _make_label("No matches played yet.", 11, Color(0.74, 0.84, 0.82, 0.75))
		layout.add_child(empty_label)
		return section

	for result in results:
		var home_index := int(result["home"])
		var away_index := int(result["away"])
		var row_panel := PanelContainer.new()
		row_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var row_style := StyleBoxFlat.new()
		var involves_user := home_index == user_club or away_index == user_club
		row_style.bg_color = Color(0.06, 0.20, 0.13, 0.5) if involves_user else Color(0.0, 0.0, 0.0, 0.0)
		row_style.set_corner_radius_all(7)
		row_style.content_margin_left = 6.0
		row_style.content_margin_right = 6.0
		row_style.content_margin_top = 3.0
		row_style.content_margin_bottom = 3.0
		row_panel.add_theme_stylebox_override("panel", row_style)
		layout.add_child(row_panel)

		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 6)
		row_panel.add_child(row)

		var round_label := _make_label("R%d" % int(result["round"]), 9, Color(0.68, 0.80, 0.78, 0.75))
		round_label.custom_minimum_size = Vector2(30.0, 0.0)
		row.add_child(round_label)

		var home_label := _make_label(
			String(clubs[home_index]["name"]),
			10,
			Color(0.62, 0.95, 0.78, 0.98) if home_index == user_club else Color(0.90, 0.96, 0.94, 0.9)
		)
		home_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		home_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(home_label)

		var score_label := _make_label(
			"%d - %d" % [int(result["home_goals"]), int(result["away_goals"])],
			12,
			Color(0.98, 1.0, 0.99, 1.0)
		)
		score_label.custom_minimum_size = Vector2(44.0, 0.0)
		score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(score_label)

		var away_label := _make_label(
			String(clubs[away_index]["name"]),
			10,
			Color(0.62, 0.95, 0.78, 0.98) if away_index == user_club else Color(0.90, 0.96, 0.94, 0.9)
		)
		away_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		away_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(away_label)
	return section


func _build_footer(season: Dictionary, complete: bool) -> void:
	var footer := PanelContainer.new()
	footer.name = "HubFooter"
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.anchor_left = 0.0
	footer.anchor_top = 1.0
	footer.anchor_right = 1.0
	footer.anchor_bottom = 1.0
	footer.offset_left = 12.0
	footer.offset_top = -76.0
	footer.offset_right = -12.0
	footer.offset_bottom = -10.0
	footer.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.025, 0.042, 0.065, 0.96),
			Color(1.0, 1.0, 1.0, 0.16),
			8.0,
			8.0,
			16
		)
	)
	_view_root.add_child(footer)

	if complete:
		var new_button := _make_button("Start New Season", "NewSeasonButton", 15, Vector2(0.0, 48.0))
		new_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_toggle_button(new_button, true)
		new_button.pressed.connect(_on_new_season_pressed)
		footer.add_child(new_button)
		return

	var fixtures: Array = season["fixtures"]
	var active := int(season.get("active_fixture", -1))
	var resuming := active >= 0 and active < fixtures.size() and not bool(fixtures[active]["played"])
	var play_button := _make_button(
		"Resume Match" if resuming else "Play Next Match",
		"PlayNextMatchButton",
		15,
		Vector2(0.0, 48.0)
	)
	play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_toggle_button(play_button, true)
	play_button.pressed.connect(_on_play_next_match_pressed)
	footer.add_child(play_button)


func _on_club_count_pressed(count: int) -> void:
	_setup_club_count = count
	_setup_selected_club = clampi(_setup_selected_club, 0, count - 1)
	_render()


func _on_club_selected(index: int) -> void:
	_setup_selected_club = clampi(index, 0, _setup_club_count - 1)
	_render()


func _on_start_season_pressed() -> void:
	SEASON_MANAGER.create_season(_setup_club_count, _setup_selected_club, -1, save_path)
	_force_setup = false
	_render()


func _on_play_next_match_pressed() -> void:
	var info := SEASON_MANAGER.begin_next_user_match(save_path)
	if info.is_empty():
		return
	if auto_change_scene and get_tree() != null:
		get_tree().change_scene_to_file("res://scenes/MatchPitch.tscn")


func _on_new_season_pressed() -> void:
	_force_setup = true
	_setup_club_count = 6
	_setup_selected_club = 0
	_render()


func _on_back_pressed() -> void:
	if auto_change_scene and get_tree() != null:
		get_tree().change_scene_to_file("res://scenes/MatchPitch.tscn")


func _club_choice_style(club_color: Color, hovered: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.11, 0.145, 0.98) if hovered else Color(0.05, 0.078, 0.112, 0.96)
	style.border_color = Color(club_color.r, club_color.g, club_color.b, 0.9)
	style.set_border_width_all(2 if hovered else 1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	return style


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


func _style_toggle_button(button: Button, active: bool) -> void:
	button.add_theme_stylebox_override(
		"normal",
		_active_button_style if active else _idle_button_style
	)
	button.add_theme_color_override(
		"font_color",
		Color(1.0, 1.0, 1.0) if active else Color(0.86, 0.94, 0.92)
	)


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
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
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
