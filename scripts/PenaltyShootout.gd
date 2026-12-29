extends Node3D

signal shootout_finished(winner: int)

enum ShootState { AIMING, RESOLVING, FINISHED }

const BALL_SCRIPT = preload("res://scripts/MatchBall.gd")

const GOAL_HALF_WIDTH := 3.66
const GOAL_HEIGHT := 2.44
const GOAL_DEPTH := 1.6
const GOAL_Z := -11.0
const KEEPER_Z := -10.55
const BALL_RADIUS := 0.22
const PENALTY_SPOT := Vector3(0.0, 0.22, 0.0)
const REGULATION_KICKS := 5
const RESULT_DELAY := 1.35
const ZONE_COLUMNS := 3
const ZONE_ROWS := 3
const DEFAULT_POWER := 65.0
const TEAM_COLORS := [
	Color(1.0, 0.42, 0.38, 1.0),
	Color(0.43, 0.66, 1.0, 1.0),
]

var _built := false
var _setup_called := false
static var pending_config: Dictionary = {}
var _home_name := "HOME"
var _away_name := "AWAY"
var _home_color := Color(0.76, 0.055, 0.075)
var _away_color := Color(0.035, 0.18, 0.68)

var _rng := RandomNumberGenerator.new()
var _state := ShootState.AIMING
var _score: Array = [0, 0]
var _kicks_taken: Array = [0, 0]
var _kick_results: Array = [[], []]
var _winner := -1
var _sudden_death := false
var _current_team := 0
var _pending_team := 0
var _selected_zone := 4
var _selected_power := 0.65
var _last_outcome := ""
var _last_target := Vector2(0.0, 1.2)
var _keeper_dive_side := 0
var _result_timer := 0.0

var _ball: MeshInstance3D
var _keeper: Node3D
var _keeper_rig: Node3D
var _camera: Camera3D
var _ball_tween: Tween
var _keeper_tween: Tween

var _ui_layer: CanvasLayer
var _ui_root: Control
var _score_label: Label
var _score_home_label: Label
var _score_away_label: Label
var _round_label: Label
var _result_label: Label
var _prompt_label: Label
var _zone_overlay: Control
var _zone_grid: Control
var _zone_buttons: Array = []
var _power_slider: HSlider
var _power_value_label: Label
var _shoot_button: Button
var _tracker_home_label: Label
var _tracker_away_label: Label
var _home_markers_box: HBoxContainer
var _away_markers_box: HBoxContainer
var _winner_overlay: Control
var _winner_label: Label

var _idle_button_style: StyleBoxFlat
var _hover_button_style: StyleBoxFlat
var _active_button_style: StyleBoxFlat
var _pressed_button_style: StyleBoxFlat
var _zone_idle_style: StyleBoxFlat
var _zone_hover_style: StyleBoxFlat
var _zone_selected_style: StyleBoxFlat
var _zone_disabled_style: StyleBoxFlat


static func queue_launch_config(config: Dictionary) -> void:
	pending_config = config.duplicate(true)


func _ready() -> void:
	_ensure_built()
	if not _setup_called:
		var config := {}
		if not pending_config.is_empty():
			config = pending_config.duplicate(true)
			pending_config = {}
		elif is_inside_tree():
			var tree := get_tree()
			if tree != null and tree.has_meta("penalty_shootout_config"):
				var stored = tree.get_meta("penalty_shootout_config")
				if stored is Dictionary:
					config = (stored as Dictionary).duplicate(true)
				tree.remove_meta("penalty_shootout_config")
		setup(config)
	var viewport := get_viewport()
	if viewport != null and not viewport.size_changed.is_connected(_update_zone_layout):
		viewport.size_changed.connect(_update_zone_layout)
	call_deferred("_update_zone_layout")


func _process(delta: float) -> void:
	if _state != ShootState.RESOLVING:
		return
	_result_timer -= delta
	if _result_timer <= 0.0:
		_advance_after_result()


func setup(config: Dictionary = {}) -> void:
	_ensure_built()
	_setup_called = true
	_home_name = _clean_team_name(String(config.get("home_name", "HOME")), "HOME")
	_away_name = _clean_team_name(String(config.get("away_name", "AWAY")), "AWAY")
	_home_color = Color.from_string(
		String(config.get("home_color", "#d62828")),
		Color(0.76, 0.055, 0.075)
	)
	_away_color = Color.from_string(
		String(config.get("away_color", "#1d4ed8")),
		Color(0.035, 0.18, 0.68)
	)
	if config.has("rng_seed"):
		_rng.seed = int(config["rng_seed"])
	else:
		_rng.randomize()
	_apply_team_labels()
	play_again()
	_update_zone_layout()


func play_again() -> void:
	_ensure_built()
	_score = [0, 0]
	_kicks_taken = [0, 0]
	_kick_results = [[], []]
	_winner = -1
	_sudden_death = false
	_current_team = 0
	_pending_team = 0
	_selected_zone = 4
	_last_outcome = ""
	_result_timer = 0.0
	_state = ShootState.AIMING
	if _result_label != null:
		_result_label.text = ""
	if _power_slider != null:
		_power_slider.value = DEFAULT_POWER
	_selected_power = DEFAULT_POWER / 100.0
	if _power_value_label != null:
		_power_value_label.text = "%d%%" % int(DEFAULT_POWER)
	_reset_keeper_and_ball()
	_refresh_ui()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_init_styles()
	_build_world()
	_build_interface()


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
	_zone_idle_style = _zone_style(Color(0.05, 0.18, 0.10, 0.16), Color(1.0, 1.0, 1.0, 0.45), 1)
	_zone_hover_style = _zone_style(Color(0.10, 0.30, 0.18, 0.28), Color(1.0, 1.0, 1.0, 0.78), 1)
	_zone_selected_style = _zone_style(Color(0.10, 0.62, 0.34, 0.40), Color(0.62, 1.0, 0.82, 1.0), 2)
	_zone_disabled_style = _zone_style(Color(0.05, 0.10, 0.08, 0.10), Color(1.0, 1.0, 1.0, 0.16), 1)


func _build_world() -> void:
	_build_environment()
	_build_lights()
	_build_pitch()
	_build_goal()
	_build_floodlights()
	_build_keeper()
	_build_ball()
	_build_camera()


func _build_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.012, 0.025, 0.06)
	sky_material.sky_horizon_color = Color(0.055, 0.08, 0.14)
	sky_material.sky_curve = 0.1
	sky_material.ground_bottom_color = Color(0.01, 0.02, 0.03)
	sky_material.ground_horizon_color = Color(0.04, 0.06, 0.10)
	sky_material.sun_angle_max = 4.0
	sky_material.sun_curve = 0.1

	var sky := Sky.new()
	sky.sky_material = sky_material

	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.55
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	var world_environment := WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = environment
	add_child(world_environment)


func _build_lights() -> void:
	var moon := DirectionalLight3D.new()
	moon.name = "MoonLight"
	moon.rotation_degrees = Vector3(-42.0, 24.0, 0.0)
	moon.light_color = Color(0.62, 0.72, 0.95)
	moon.light_energy = 0.3
	add_child(moon)


func _build_pitch() -> void:
	var stadium := Node3D.new()
	stadium.name = "NightStadium"
	add_child(stadium)

	var turf_material := _material(Color(0.055, 0.19, 0.095), 0.95)
	_add_mesh(
		stadium,
		"Pitch",
		_box(Vector3(44.0, 0.1, 38.0)),
		turf_material,
		Vector3(0.0, -0.05, -3.0)
	)

	var stripe_material := _material(Color(0.065, 0.21, 0.105), 0.95)
	for index in range(6):
		var stripe_x := -18.0 + float(index) * 7.2
		var stripe := _add_mesh(
			stadium,
			"MowStripe%d" % index,
			_box(Vector3(3.6, 0.012, 36.0)),
			stripe_material,
			Vector3(stripe_x, 0.006, -4.0)
		)
		stripe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var stand_material := _material(Color(0.032, 0.045, 0.075), 0.88)
	_add_mesh(
		stadium,
		"StandBack",
		_box(Vector3(44.0, 8.5, 1.2)),
		stand_material,
		Vector3(0.0, 4.25, GOAL_Z - 8.5)
	)
	_add_mesh(
		stadium,
		"StandLeft",
		_box(Vector3(1.2, 7.0, 34.0)),
		stand_material,
		Vector3(-17.0, 3.5, -3.0)
	)
	_add_mesh(
		stadium,
		"StandRight",
		_box(Vector3(1.2, 7.0, 34.0)),
		stand_material,
		Vector3(17.0, 3.5, -3.0)
	)

	var line_material := _material(Color(0.92, 0.95, 0.93), 0.55)
	_add_mesh(
		stadium,
		"GoalLine",
		_box(Vector3(30.0, 0.02, 0.12)),
		line_material,
		Vector3(0.0, 0.02, GOAL_Z)
	)
	_add_mesh(
		stadium,
		"SixYardFront",
		_box(Vector3(11.0, 0.02, 0.12)),
		line_material,
		Vector3(0.0, 0.02, GOAL_Z + 5.5)
	)
	for side in [-1.0, 1.0]:
		var side_label := "Left" if side < 0.0 else "Right"
		_add_mesh(
			stadium,
			"SixYardSide" + side_label,
			_box(Vector3(0.12, 0.02, 5.5)),
			line_material,
			Vector3(side * 5.5, 0.02, GOAL_Z + 2.75)
		)
		_add_mesh(
			stadium,
			"PenaltySide" + side_label,
			_box(Vector3(0.12, 0.02, 16.5)),
			line_material,
			Vector3(side * 10.0, 0.02, GOAL_Z + 8.25)
		)
	_add_mesh(
		stadium,
		"PenaltyFront",
		_box(Vector3(20.0, 0.02, 0.12)),
		line_material,
		Vector3(0.0, 0.02, GOAL_Z + 16.5)
	)
	_add_mesh(
		stadium,
		"PenaltySpot",
		_cylinder(0.13, 0.02, 16),
		line_material,
		Vector3(0.0, 0.03, 0.0)
	)


func _build_goal() -> void:
	var goal := Node3D.new()
	goal.name = "Goal"
	add_child(goal)

	var frame_material := _material(Color(0.96, 0.97, 0.95), 0.35, 0.2)
	var net_panel := StandardMaterial3D.new()
	net_panel.albedo_color = Color(0.75, 0.82, 0.85, 0.10)
	net_panel.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	net_panel.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	net_panel.cull_mode = BaseMaterial3D.CULL_DISABLED
	var net_line := StandardMaterial3D.new()
	net_line.albedo_color = Color(0.78, 0.86, 0.9, 0.36)
	net_line.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	net_line.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	net_line.cull_mode = BaseMaterial3D.CULL_DISABLED

	var back_z := GOAL_Z - GOAL_DEPTH
	var width := GOAL_HALF_WIDTH * 2.0
	var half_height := GOAL_HEIGHT * 0.5

	_add_mesh(
		goal,
		"PostLeft",
		_cylinder(0.08, GOAL_HEIGHT, 16),
		frame_material,
		Vector3(-GOAL_HALF_WIDTH, half_height, GOAL_Z)
	)
	_add_mesh(
		goal,
		"PostRight",
		_cylinder(0.08, GOAL_HEIGHT, 16),
		frame_material,
		Vector3(GOAL_HALF_WIDTH, half_height, GOAL_Z)
	)
	_add_mesh(
		goal,
		"Crossbar",
		_cylinder(0.08, width + 0.16, 16),
		frame_material,
		Vector3(0.0, GOAL_HEIGHT, GOAL_Z),
		Vector3(0.0, 0.0, 90.0)
	)
	for side in [-1.0, 1.0]:
		var side_label := "Left" if side < 0.0 else "Right"
		_add_mesh(
			goal,
			"BackPost" + side_label,
			_cylinder(0.05, half_height, 10),
			frame_material,
			Vector3(side * GOAL_HALF_WIDTH, half_height * 0.5, back_z)
		)
		_add_mesh(
			goal,
			"RoofBar" + side_label,
			_cylinder(0.045, GOAL_DEPTH, 10),
			frame_material,
			Vector3(side * GOAL_HALF_WIDTH, GOAL_HEIGHT, GOAL_Z - GOAL_DEPTH * 0.5),
			Vector3(90.0, 0.0, 0.0)
		)
	_add_mesh(
		goal,
		"BackTopBar",
		_cylinder(0.045, width, 10),
		frame_material,
		Vector3(0.0, GOAL_HEIGHT * 0.55, back_z),
		Vector3(0.0, 0.0, 90.0)
	)
	_add_mesh(
		goal,
		"BackGroundBar",
		_cylinder(0.045, width, 10),
		frame_material,
		Vector3(0.0, 0.06, back_z),
		Vector3(0.0, 0.0, 90.0)
	)

	_add_mesh(
		goal,
		"BackNet",
		_quad(Vector2(width, GOAL_HEIGHT * 0.55)),
		net_panel,
		Vector3(0.0, GOAL_HEIGHT * 0.275, back_z)
	)
	_add_mesh(
		goal,
		"RoofNet",
		_quad(Vector2(width, GOAL_DEPTH)),
		net_panel,
		Vector3(0.0, GOAL_HEIGHT, GOAL_Z - GOAL_DEPTH * 0.5),
		Vector3(-90.0, 0.0, 0.0)
	)
	for side in [-1.0, 1.0]:
		var side_label := "Left" if side < 0.0 else "Right"
		_add_mesh(
			goal,
			"SideNet" + side_label,
			_quad(Vector2(GOAL_DEPTH, GOAL_HEIGHT)),
			net_panel,
			Vector3(side * GOAL_HALF_WIDTH, half_height, GOAL_Z - GOAL_DEPTH * 0.5),
			Vector3(0.0, 90.0, 0.0)
		)

	for index in range(1, 12):
		var line_x := -GOAL_HALF_WIDTH + width * float(index) / 12.0
		_add_mesh(
			goal,
			"BackNetV%d" % index,
			_box(Vector3(0.022, GOAL_HEIGHT * 0.55, 0.022)),
			net_line,
			Vector3(line_x, GOAL_HEIGHT * 0.275, back_z)
		)
		_add_mesh(
			goal,
			"RoofNetV%d" % index,
			_box(Vector3(0.022, 0.022, GOAL_DEPTH)),
			net_line,
			Vector3(line_x, GOAL_HEIGHT, GOAL_Z - GOAL_DEPTH * 0.5)
		)
	for index in range(1, 5):
		var line_y := GOAL_HEIGHT * 0.55 * float(index) / 5.0
		_add_mesh(
			goal,
			"BackNetH%d" % index,
			_box(Vector3(width, 0.022, 0.022)),
			net_line,
			Vector3(0.0, line_y, back_z)
		)
	for index in range(1, 3):
		var line_z := GOAL_Z - GOAL_DEPTH * float(index) / 3.0
		_add_mesh(
			goal,
			"RoofNetH%d" % index,
			_box(Vector3(width, 0.022, 0.022)),
			net_line,
			Vector3(0.0, GOAL_HEIGHT, line_z)
		)


func _build_floodlights() -> void:
	var rig := Node3D.new()
	rig.name = "Floodlights"
	add_child(rig)

	var pole_material := _material(Color(0.08, 0.10, 0.14), 0.8)
	var panel_material := StandardMaterial3D.new()
	panel_material.albedo_color = Color(1.0, 0.97, 0.88)
	panel_material.emission_enabled = true
	panel_material.emission = Color(1.0, 0.95, 0.82)
	panel_material.emission_energy_multiplier = 3.0

	var side_index := 0
	for side in [-1.0, 1.0]:
		var x: float = side * 10.5
		var pole_z := GOAL_Z - 2.8
		_add_mesh(
			rig,
			"FloodlightPole%d" % side_index,
			_cylinder(0.14, 8.0, 10),
			pole_material,
			Vector3(x, 4.0, pole_z)
		)
		_add_mesh(
			rig,
			"FloodlightPanel%d" % side_index,
			_box(Vector3(2.2, 0.9, 0.2)),
			panel_material,
			Vector3(x, 8.2, pole_z)
		)
		var spot := SpotLight3D.new()
		spot.name = "FloodlightSpot%d" % side_index
		spot.light_color = Color(0.95, 0.98, 1.0)
		spot.light_energy = 6.0
		spot.spot_range = 34.0
		spot.spot_angle = 34.0
		spot.spot_attenuation = 0.8
		var spot_pos := Vector3(x, 8.2, pole_z)
		var target := Vector3(0.0, 0.8, -4.0)
		var dir := (target - spot_pos).normalized()
		spot.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), spot_pos)
		rig.add_child(spot)
		side_index += 1


func _build_keeper() -> void:
	_keeper = Node3D.new()
	_keeper.name = "Keeper"
	_keeper.position = Vector3(0.0, 0.0, KEEPER_Z)
	add_child(_keeper)

	_keeper_rig = Node3D.new()
	_keeper_rig.name = "KeeperRig"
	_keeper_rig.position = Vector3(0.0, 1.0, 0.0)
	_keeper.add_child(_keeper_rig)

	var kit := _material(Color(0.88, 0.86, 0.16), 0.7)
	var shorts := _material(Color(0.06, 0.07, 0.09), 0.8)
	var socks := _material(Color(0.88, 0.86, 0.16), 0.85)
	var skin := _material(Color(0.82, 0.60, 0.45), 0.75)
	var boots := _material(Color(0.04, 0.04, 0.05), 0.55)
	var glove := _material(Color(0.92, 0.94, 0.95), 0.6)

	_add_mesh(_keeper_rig, "LegLeft", _capsule(0.09, 0.80), socks, Vector3(-0.16, -0.57, 0.0))
	_add_mesh(_keeper_rig, "LegRight", _capsule(0.09, 0.80), socks, Vector3(0.16, -0.57, 0.0))
	_add_mesh(_keeper_rig, "BootLeft", _box(Vector3(0.18, 0.10, 0.34)), boots, Vector3(-0.16, -0.945, 0.07))
	_add_mesh(_keeper_rig, "BootRight", _box(Vector3(0.18, 0.10, 0.34)), boots, Vector3(0.16, -0.945, 0.07))
	_add_mesh(_keeper_rig, "Shorts", _capsule(0.285, 0.48), shorts, Vector3(0.0, -0.16, 0.0))
	_add_mesh(_keeper_rig, "Jersey", _capsule(0.305, 0.86), kit, Vector3(0.0, 0.34, 0.0))
	_add_mesh(
		_keeper_rig,
		"ArmLeft",
		_capsule(0.068, 0.78),
		kit,
		Vector3(-0.56, 0.34, 0.0),
		Vector3(0.0, 0.0, -62.0)
	)
	_add_mesh(
		_keeper_rig,
		"ArmRight",
		_capsule(0.068, 0.78),
		kit,
		Vector3(0.56, 0.34, 0.0),
		Vector3(0.0, 0.0, 62.0)
	)
	_add_mesh(_keeper_rig, "GloveLeft", _sphere(0.085, 0.17), glove, Vector3(-0.92, 0.48, 0.0))
	_add_mesh(_keeper_rig, "GloveRight", _sphere(0.085, 0.17), glove, Vector3(0.92, 0.48, 0.0))
	_add_mesh(_keeper_rig, "Neck", _cylinder(0.055, 0.12, 12), skin, Vector3(0.0, 0.80, 0.0))
	_add_mesh(_keeper_rig, "Head", _sphere(0.135, 0.27), skin, Vector3(0.0, 0.925, 0.0))


func _build_ball() -> void:
	_ball = BALL_SCRIPT.new()
	_ball.name = "Football"
	add_child(_ball)
	_ball.position = PENALTY_SPOT


func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "ShootoutCamera"
	_camera.fov = 60.0
	_camera.near = 0.05
	_camera.far = 120.0
	var pos := Vector3(0.0, 1.55, 5.6)
	var target := Vector3(0.0, 1.15, GOAL_Z)
	_camera.transform = Transform3D(
		Basis.looking_at((target - pos).normalized(), Vector3.UP),
		pos
	)
	add_child(_camera)
	_camera.current = true


func _build_interface() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "ShootoutUI"
	_ui_layer.layer = 10
	add_child(_ui_layer)

	_ui_root = Control.new()
	_ui_root.name = "ShootoutRoot"
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_ui_root)
	_set_full_rect(_ui_root)

	_build_top_bar()
	_build_zone_overlay()
	_build_result_label()
	_build_bottom_panel()
	_build_winner_overlay()


func _build_top_bar() -> void:
	var panel := PanelContainer.new()
	panel.name = "ShootoutScoreboard"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_left = 0.5
	panel.anchor_top = 0.0
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.0
	panel.offset_left = -166.0
	panel.offset_top = 12.0
	panel.offset_right = 166.0
	panel.offset_bottom = 96.0
	panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.025, 0.04, 0.065, 0.92),
			Color(1.0, 1.0, 1.0, 0.16),
			14.0,
			8.0,
			14
		)
	)
	_ui_root.add_child(panel)

	var layout := VBoxContainer.new()
	layout.name = "ShootoutScoreboardLayout"
	layout.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.add_theme_constant_override("separation", 2)
	panel.add_child(layout)

	var score_row := HBoxContainer.new()
	score_row.name = "ShootoutScoreRow"
	score_row.alignment = BoxContainer.ALIGNMENT_CENTER
	score_row.add_theme_constant_override("separation", 8)
	layout.add_child(score_row)

	_score_home_label = _make_label("HOME", 12, Color(TEAM_COLORS[0]))
	_score_home_label.name = "ShootoutHomeLabel"
	_score_home_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_score_home_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	score_row.add_child(_score_home_label)

	_score_label = _make_label("0 - 0", 26, Color(0.97, 0.99, 0.98, 1.0))
	_score_label.name = "ShootoutScoreLabel"
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_row.add_child(_score_label)

	_score_away_label = _make_label("AWAY", 12, Color(TEAM_COLORS[1]))
	_score_away_label.name = "ShootoutAwayLabel"
	_score_away_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_score_away_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	score_row.add_child(_score_away_label)

	_round_label = _make_label("ROUND 1 OF 5", 11, Color(0.54, 0.90, 0.72, 0.95))
	_round_label.name = "RoundLabel"
	_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(_round_label)


func _build_zone_overlay() -> void:
	_zone_overlay = Control.new()
	_zone_overlay.name = "AimZoneOverlay"
	_zone_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_zone_overlay)
	_set_full_rect(_zone_overlay)

	_zone_grid = Control.new()
	_zone_grid.name = "AimZoneGrid"
	_zone_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_zone_overlay.add_child(_zone_grid)

	for index in range(ZONE_COLUMNS * ZONE_ROWS):
		var zone := int(index)
		var button := Button.new()
		button.name = "AimZone%d" % zone
		button.text = ""
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		button.add_theme_stylebox_override("normal", _zone_idle_style)
		button.add_theme_stylebox_override("hover", _zone_hover_style)
		button.add_theme_stylebox_override("pressed", _zone_selected_style)
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		button.pressed.connect(_on_zone_pressed.bind(zone))
		_zone_grid.add_child(button)
		_zone_buttons.append(button)


func _build_result_label() -> void:
	_result_label = _make_label("", 30, Color(0.98, 1.0, 0.98, 1.0))
	_result_label.name = "ResultLabel"
	_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_label.add_theme_constant_override("outline_size", 10)
	_result_label.add_theme_color_override("font_outline_color", Color(0.01, 0.02, 0.03, 0.92))
	_ui_root.add_child(_result_label)
	_result_label.anchor_left = 0.0
	_result_label.anchor_top = 0.0
	_result_label.anchor_right = 1.0
	_result_label.anchor_bottom = 0.0
	_result_label.offset_left = 12.0
	_result_label.offset_top = 112.0
	_result_label.offset_right = -12.0
	_result_label.offset_bottom = 162.0


func _build_bottom_panel() -> void:
	var panel := PanelContainer.new()
	panel.name = "ShootoutBottomPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.02, 0.035, 0.055, 0.94),
			Color(1.0, 1.0, 1.0, 0.16),
			12.0,
			10.0,
			14
		)
	)
	_ui_root.add_child(panel)
	panel.anchor_left = 0.0
	panel.anchor_top = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 12.0
	panel.offset_top = -218.0
	panel.offset_right = -12.0
	panel.offset_bottom = -12.0

	var layout := VBoxContainer.new()
	layout.name = "ShootoutBottomLayout"
	layout.add_theme_constant_override("separation", 6)
	panel.add_child(layout)

	_prompt_label = _make_label("HOME to shoot", 11, Color(0.54, 0.90, 0.72, 0.95))
	_prompt_label.name = "ShootoutPromptLabel"
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(_prompt_label)

	var power_row := HBoxContainer.new()
	power_row.name = "PowerRow"
	power_row.add_theme_constant_override("separation", 8)
	layout.add_child(power_row)

	var power_title := _make_label("POWER", 10, Color(0.54, 0.90, 0.72, 0.95))
	power_title.custom_minimum_size = Vector2(46.0, 0.0)
	power_row.add_child(power_title)

	_power_slider = HSlider.new()
	_power_slider.name = "PowerSlider"
	_power_slider.min_value = 10.0
	_power_slider.max_value = 100.0
	_power_slider.step = 1.0
	_power_slider.value = DEFAULT_POWER
	_power_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_power_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_power_slider.custom_minimum_size = Vector2(0.0, 32.0)
	_power_slider.focus_mode = Control.FOCUS_NONE
	_power_slider.value_changed.connect(_on_power_changed)
	power_row.add_child(_power_slider)

	_power_value_label = _make_label("65%", 11, Color(0.96, 0.99, 0.97, 1.0))
	_power_value_label.name = "PowerValueLabel"
	_power_value_label.custom_minimum_size = Vector2(42.0, 0.0)
	_power_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	power_row.add_child(_power_value_label)

	_shoot_button = _make_button("SHOOT", "ShootButton", 20, Vector2(0.0, 54.0))
	_shoot_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_toggle_button(_shoot_button, true)
	_shoot_button.pressed.connect(_on_shoot_pressed)
	layout.add_child(_shoot_button)

	var tracker := PanelContainer.new()
	tracker.name = "TrackerPanel"
	tracker.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.03, 0.05, 0.075, 0.9),
			Color(1.0, 1.0, 1.0, 0.1),
			8.0,
			6.0,
			10
		)
	)
	layout.add_child(tracker)

	var tracker_layout := VBoxContainer.new()
	tracker_layout.name = "TrackerLayout"
	tracker_layout.add_theme_constant_override("separation", 4)
	tracker.add_child(tracker_layout)

	_tracker_home_label = _make_label("HOME", 10, Color(TEAM_COLORS[0]))
	_tracker_home_label.custom_minimum_size = Vector2(54.0, 0.0)
	_home_markers_box = HBoxContainer.new()
	_home_markers_box.name = "HomeMarkers"
	_home_markers_box.add_theme_constant_override("separation", 3)
	_home_markers_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var home_row := HBoxContainer.new()
	home_row.name = "HomeTrackerRow"
	home_row.add_theme_constant_override("separation", 6)
	home_row.add_child(_tracker_home_label)
	home_row.add_child(_home_markers_box)
	tracker_layout.add_child(home_row)

	_tracker_away_label = _make_label("AWAY", 10, Color(TEAM_COLORS[1]))
	_tracker_away_label.custom_minimum_size = Vector2(54.0, 0.0)
	_away_markers_box = HBoxContainer.new()
	_away_markers_box.name = "AwayMarkers"
	_away_markers_box.add_theme_constant_override("separation", 3)
	_away_markers_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var away_row := HBoxContainer.new()
	away_row.name = "AwayTrackerRow"
	away_row.add_theme_constant_override("separation", 6)
	away_row.add_child(_tracker_away_label)
	away_row.add_child(_away_markers_box)
	tracker_layout.add_child(away_row)


func _build_winner_overlay() -> void:
	_winner_overlay = Control.new()
	_winner_overlay.name = "WinnerOverlay"
	_winner_overlay.visible = false
	_winner_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_ui_root.add_child(_winner_overlay)
	_set_full_rect(_winner_overlay)

	var backdrop := ColorRect.new()
	backdrop.name = "WinnerBackdrop"
	backdrop.color = Color(0.01, 0.02, 0.04, 0.66)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_winner_overlay.add_child(backdrop)
	_set_full_rect(backdrop)

	var panel := PanelContainer.new()
	panel.name = "WinnerPanel"
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -148.0
	panel.offset_top = -104.0
	panel.offset_right = 148.0
	panel.offset_bottom = 104.0
	panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.035, 0.055, 0.075, 0.98),
			Color(1.0, 1.0, 1.0, 0.2),
			16.0,
			14.0,
			16
		)
	)
	_winner_overlay.add_child(panel)

	var layout := VBoxContainer.new()
	layout.name = "WinnerLayout"
	layout.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.add_theme_constant_override("separation", 10)
	panel.add_child(layout)

	var title := _make_label("SHOOTOUT COMPLETE", 10, Color(0.54, 0.90, 0.72, 0.95))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(title)

	_winner_label = _make_label("", 19, Color(0.97, 0.99, 0.98, 1.0))
	_winner_label.name = "WinnerLabel"
	_winner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_winner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_winner_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	layout.add_child(_winner_label)

	var buttons_row := HBoxContainer.new()
	buttons_row.name = "WinnerButtonsRow"
	buttons_row.add_theme_constant_override("separation", 8)
	layout.add_child(buttons_row)

	var play_again_button := _make_button("Play Again", "PlayAgainButton", 13, Vector2(0.0, 44.0))
	play_again_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_toggle_button(play_again_button, true)
	play_again_button.pressed.connect(_on_play_again_pressed)
	buttons_row.add_child(play_again_button)

	var exit_button := _make_button("Exit", "ExitButton", 13, Vector2(0.0, 44.0))
	exit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	exit_button.pressed.connect(_on_exit_pressed)
	buttons_row.add_child(exit_button)


func _apply_team_labels() -> void:
	if _score_home_label == null:
		return
	_score_home_label.text = _home_name
	_score_away_label.text = _away_name
	_score_home_label.add_theme_color_override("font_color", _readable_color(_home_color))
	_score_away_label.add_theme_color_override("font_color", _readable_color(_away_color))
	_tracker_home_label.text = _home_name
	_tracker_away_label.text = _away_name
	_tracker_home_label.add_theme_color_override("font_color", _readable_color(_home_color))
	_tracker_away_label.add_theme_color_override("font_color", _readable_color(_away_color))


func _readable_color(color: Color) -> Color:
	var luminance := 0.2126 * color.r + 0.7152 * color.g + 0.0722 * color.b
	var result := color
	if luminance < 0.42:
		result = color.lerp(Color(1.0, 1.0, 1.0, 1.0), 0.55)
	else:
		result = color.lightened(0.1)
	result.a = 1.0
	return result


func _zone_aim(zone: int) -> Vector2:
	var column := zone % ZONE_COLUMNS
	var row := int(zone / ZONE_COLUMNS)
	var x := 0.0
	if column == 0:
		x = -2.75
	elif column == 2:
		x = 2.75
	var y := 1.28
	if row == 0:
		y = 2.22
	elif row == 2:
		y = 0.36
	return Vector2(x, y)


func _on_zone_pressed(zone: int) -> void:
	set_selected_zone(zone)


func set_selected_zone(zone: int) -> void:
	if zone < 0 or zone >= ZONE_COLUMNS * ZONE_ROWS:
		return
	if _state != ShootState.AIMING:
		return
	_selected_zone = zone
	_refresh_zone_styles()


func get_selected_zone() -> int:
	return _selected_zone


func _on_power_changed(value: float) -> void:
	_selected_power = clampf(value / 100.0, 0.1, 1.0)
	if _power_value_label != null:
		_power_value_label.text = "%d%%" % int(round(value))


func set_power(value: float) -> void:
	var clamped := clampf(value, 10.0, 100.0)
	if _power_slider != null:
		_power_slider.value = clamped
	_selected_power = clampf(clamped / 100.0, 0.1, 1.0)
	if _power_value_label != null:
		_power_value_label.text = "%d%%" % int(round(clamped))


func get_power() -> float:
	return _selected_power


func _on_shoot_pressed() -> void:
	take_shot()


func take_shot() -> String:
	if not _built:
		return ""
	if _state != ShootState.AIMING or _winner >= 0:
		return ""
	var power := _selected_power
	if _power_slider != null:
		power = clampf(float(_power_slider.value) / 100.0, 0.1, 1.0)
	_selected_power = power
	var team := _current_team
	var aim := _zone_aim(_selected_zone)
	var outcome := _resolve_outcome(aim, power)
	_pending_team = team
	_state = ShootState.RESOLVING
	_result_timer = RESULT_DELAY
	_last_outcome = outcome
	if _result_label != null:
		_result_label.text = _outcome_text(outcome)
	_record_kick(team, outcome)
	_play_shot_animation(outcome, aim, power)
	_refresh_ui()
	return outcome


func _resolve_outcome(aim: Vector2, power: float) -> String:
	var spread := 0.24 + 0.80 * power * power
	var offset := Vector2(
		_rng.randf_range(-spread, spread),
		_rng.randf_range(-spread * 0.8, spread * 0.8)
	)
	var target := Vector2(aim.x + offset.x, maxf(aim.y + offset.y, 0.12))
	_last_target = target

	var target_side := 0
	if target.x < -1.2:
		target_side = -1
	elif target.x > 1.2:
		target_side = 1

	var classification := _classify_target(target.x, target.y)
	if classification != "on_target":
		if target_side == 0:
			_keeper_dive_side = -1 if _rng.randf() < 0.5 else 1
		elif _rng.randf() < 0.65:
			_keeper_dive_side = -target_side
		else:
			_keeper_dive_side = target_side
		return classification

	var save_chance := 0.16 + 0.30 * (1.0 - power)
	if absf(target.x) < 1.4:
		save_chance += 0.26
	if target.y > 1.7 or target.y < 0.5:
		save_chance -= 0.10
	if absf(target.x) > 2.0:
		save_chance -= 0.14
	save_chance = clampf(save_chance, 0.05, 0.86)

	if _rng.randf() < save_chance:
		_keeper_dive_side = target_side
		return "save"
	if target_side == 0:
		_keeper_dive_side = -1 if _rng.randf() < 0.5 else 1
	elif _rng.randf() < 0.65:
		_keeper_dive_side = -target_side
	else:
		_keeper_dive_side = target_side
	return "goal"


func _classify_target(x: float, y: float) -> String:
	if y > GOAL_HEIGHT + 0.16:
		return "over"
	if absf(x) > GOAL_HALF_WIDTH + 0.14:
		return "wide"
	if absf(absf(x) - GOAL_HALF_WIDTH) <= 0.14:
		return "post"
	if absf(y - GOAL_HEIGHT) <= 0.14:
		return "crossbar"
	return "on_target"


func _outcome_text(outcome: String) -> String:
	match outcome:
		"goal":
			return "GOAL!"
		"save":
			return "SAVED!"
		"post":
			return "OFF THE POST!"
		"crossbar":
			return "OFF THE CROSSBAR!"
		"over":
			return "OVER THE BAR!"
		"wide":
			return "WIDE!"
		_:
			return ""


func _play_shot_animation(outcome: String, _aim: Vector2, power: float) -> void:
	_reset_keeper_and_ball()
	var target := _last_target
	var flight_time := clampf(0.46 - 0.16 * power, 0.26, 0.46)
	var dive_height := 0.38 if target.y > 1.4 else 0.0
	var keeper_end_x := float(_keeper_dive_side) * 1.85

	_keeper_tween = create_tween().set_parallel(true)
	_keeper_tween.tween_property(_keeper, "position:x", keeper_end_x, flight_time * 1.05)
	_keeper_tween.tween_property(_keeper, "position:y", dive_height, flight_time * 0.9)
	_keeper_tween.tween_property(
		_keeper_rig,
		"rotation:z",
		-float(_keeper_dive_side) * 1.05,
		flight_time
	)

	var ball_end := Vector3(target.x, target.y, GOAL_Z)
	var deflect := Vector3.ZERO
	match outcome:
		"goal":
			ball_end = Vector3(target.x, target.y, GOAL_Z - 0.6)
		"save":
			ball_end = Vector3(target.x * 0.85, maxf(target.y, 0.35), GOAL_Z + 0.35)
			var save_side := 1.0 if target.x >= 0.0 else -1.0
			deflect = Vector3(save_side * 4.0, 0.35, GOAL_Z + 4.0)
		"post":
			var post_side := 1.0 if target.x >= 0.0 else -1.0
			ball_end = Vector3(post_side * GOAL_HALF_WIDTH, target.y, GOAL_Z + 0.1)
			deflect = Vector3(post_side * 4.5, 0.3, GOAL_Z + 4.5)
		"crossbar":
			ball_end = Vector3(target.x, GOAL_HEIGHT, GOAL_Z + 0.1)
			deflect = Vector3(target.x * 0.4, 0.4, GOAL_Z + 5.0)
		"over":
			ball_end = Vector3(target.x, target.y, GOAL_Z - 0.5)
		"wide":
			ball_end = Vector3(target.x, target.y, GOAL_Z - 0.5)
		_:
			pass

	_ball_tween = create_tween()
	_ball_tween.tween_property(_ball, "position", ball_end, flight_time)
	if deflect != Vector3.ZERO:
		_ball_tween.tween_property(_ball, "position", deflect, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


func _reset_keeper_and_ball() -> void:
	if _ball_tween != null:
		_ball_tween.kill()
		_ball_tween = null
	if _keeper_tween != null:
		_keeper_tween.kill()
		_keeper_tween = null
	if _ball != null:
		_ball.position = PENALTY_SPOT
	if _keeper != null:
		_keeper.position = Vector3(0.0, 0.0, KEEPER_Z)
	if _keeper_rig != null:
		_keeper_rig.rotation = Vector3.ZERO


func _record_kick(team: int, outcome: String) -> void:
	_kicks_taken[team] = int(_kicks_taken[team]) + 1
	var results: Array = _kick_results[team]
	results.append(outcome)
	_kick_results[team] = results
	if outcome == "goal":
		_score[team] = int(_score[team]) + 1
	_evaluate_finish()


func _evaluate_finish() -> void:
	if _winner >= 0:
		return
	var kicks_home := int(_kicks_taken[0])
	var kicks_away := int(_kicks_taken[1])
	var score_home := int(_score[0])
	var score_away := int(_score[1])

	if kicks_home < REGULATION_KICKS or kicks_away < REGULATION_KICKS:
		var remaining_home := maxi(0, REGULATION_KICKS - kicks_home)
		var remaining_away := maxi(0, REGULATION_KICKS - kicks_away)
		if score_home > score_away + remaining_away:
			_winner = 0
			return
		if score_away > score_home + remaining_home:
			_winner = 1
			return
		return

	if kicks_home == kicks_away:
		if score_home != score_away:
			_winner = 0 if score_home > score_away else 1
		else:
			_sudden_death = true


func _advance_after_result() -> void:
	if _state != ShootState.RESOLVING:
		return
	if _winner >= 0:
		_enter_finished_state()
		return
	_current_team = 1 - _pending_team
	_state = ShootState.AIMING
	_result_timer = 0.0
	if _result_label != null:
		_result_label.text = ""
	_reset_keeper_and_ball()
	_refresh_ui()


func _enter_finished_state() -> void:
	_state = ShootState.FINISHED
	_result_timer = 0.0
	if _result_label != null:
		_result_label.text = ""
	_refresh_ui()
	shootout_finished.emit(_winner)


func _on_play_again_pressed() -> void:
	play_again()


func _on_exit_pressed() -> void:
	var tree := get_tree()
	if tree == null:
		return
	tree.change_scene_to_file("res://scenes/MatchPitch.tscn")


func _refresh_ui() -> void:
	if not _built or _score_label == null:
		return
	_score_label.text = "%d - %d" % [int(_score[0]), int(_score[1])]
	_round_label.text = _round_text()
	if _state == ShootState.AIMING:
		_prompt_label.text = "%s to shoot" % _team_name(_current_team)
	elif _state == ShootState.RESOLVING:
		_prompt_label.text = "%s shot" % _team_name(_pending_team)
	else:
		_prompt_label.text = "Shootout complete"
	if _shoot_button != null:
		_shoot_button.disabled = _state != ShootState.AIMING
	if _power_slider != null:
		_power_slider.modulate.a = 1.0 if _state == ShootState.AIMING else 0.55
	if _zone_overlay != null:
		_zone_overlay.visible = _state == ShootState.AIMING
	_refresh_zone_styles()
	_refresh_tracker()
	_refresh_winner()


func _round_text() -> String:
	if _state == ShootState.FINISHED and _winner >= 0:
		return "FULL TIME"
	var round_number := mini(int(_kicks_taken[0]), int(_kicks_taken[1])) + 1
	if _sudden_death:
		return "SUDDEN DEATH · ROUND %d" % round_number
	return "ROUND %d OF %d" % [mini(round_number, REGULATION_KICKS), REGULATION_KICKS]


func _refresh_zone_styles() -> void:
	for index in range(_zone_buttons.size()):
		var button: Button = _zone_buttons[index]
		var aiming := _state == ShootState.AIMING
		var normal := _zone_idle_style
		if not aiming:
			normal = _zone_disabled_style
		elif index == _selected_zone:
			normal = _zone_selected_style
		button.add_theme_stylebox_override("normal", normal)
		button.add_theme_stylebox_override(
			"hover",
			_zone_hover_style if aiming else _zone_disabled_style
		)
		button.add_theme_stylebox_override("pressed", _zone_selected_style)
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		button.disabled = not aiming


func _marker_count() -> int:
	var count_home := (_kick_results[0] as Array).size()
	var count_away := (_kick_results[1] as Array).size()
	var marker_count := maxi(REGULATION_KICKS, maxi(count_home, count_away))
	if _sudden_death and count_home == count_away:
		marker_count = maxi(marker_count, count_home + 1)
	return marker_count


func _refresh_tracker() -> void:
	if _home_markers_box == null or _away_markers_box == null:
		return
	_rebuild_marker_row(_home_markers_box, 0)
	_rebuild_marker_row(_away_markers_box, 1)


func _rebuild_marker_row(box: HBoxContainer, team: int) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	var results: Array = _kick_results[team]
	var count := _marker_count()
	for index in range(count):
		var outcome := ""
		if index < results.size():
			outcome = String(results[index])
		box.add_child(_make_kick_marker(team, index, outcome))


func _make_kick_marker(team: int, index: int, outcome: String) -> PanelContainer:
	var marker := PanelContainer.new()
	marker.name = "%sKick%d" % ["Home" if team == 0 else "Away", index]
	marker.custom_minimum_size = Vector2(18.0, 18.0)
	var style := StyleBoxFlat.new()
	if outcome == "goal":
		style.bg_color = Color(0.12, 0.62, 0.36, 0.98)
		style.border_color = Color(0.66, 1.0, 0.82, 0.95)
	elif outcome.is_empty():
		style.bg_color = Color(0.05, 0.08, 0.11, 0.9)
		style.border_color = Color(1.0, 1.0, 1.0, 0.24)
	else:
		style.bg_color = Color(0.66, 0.24, 0.22, 0.98)
		style.border_color = Color(1.0, 0.66, 0.62, 0.9)
	style.set_border_width_all(1)
	style.set_corner_radius_all(9)
	marker.add_theme_stylebox_override("panel", style)

	var label := _make_label("", 9, Color(1.0, 1.0, 1.0, 0.95))
	label.name = "KickMarkerLabel"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if outcome == "goal":
		label.text = "G"
	elif not outcome.is_empty():
		label.text = "M"
	else:
		label.text = "-"
	marker.add_child(label)
	return marker


func _refresh_winner() -> void:
	if _winner_overlay == null:
		return
	var show_winner := _state == ShootState.FINISHED and _winner >= 0
	_winner_overlay.visible = show_winner
	if show_winner and _winner_label != null:
		_winner_label.text = "%s win %d - %d on penalties" % [
			_team_name(_winner),
			int(_score[0]),
			int(_score[1]),
		]


func _team_name(team: int) -> String:
	if team == 0:
		return _home_name
	if team == 1:
		return _away_name
	return "TEAM"


func _clean_team_name(value: String, fallback: String) -> String:
	var trimmed := value.strip_edges()
	if trimmed.is_empty():
		return fallback
	if trimmed.length() > 12:
		return trimmed.substr(0, 12)
	return trimmed


func _update_camera_framing(view_size: Vector2) -> void:
	if _camera == null or view_size.x <= 1.0 or view_size.y <= 1.0:
		return
	var aspect := view_size.x / view_size.y
	var distance := 16.6
	var half_width_needed := 5.2
	var horizontal_fov := 2.0 * atan(half_width_needed / distance)
	var vertical_fov := 2.0 * atan(tan(horizontal_fov * 0.5) / aspect)
	_camera.fov = clampf(rad_to_deg(vertical_fov), 26.0, 75.0)


func _update_zone_layout() -> void:
	if _zone_grid == null:
		return
	var viewport := get_viewport()
	if viewport == null:
		return
	var view_size := viewport.get_visible_rect().size
	if view_size.x <= 1.0 or view_size.y <= 1.0:
		return
	_update_camera_framing(view_size)
	var goal_width_ratio := 0.72
	var fallback_width := view_size.x * goal_width_ratio
	var fallback_height := fallback_width * (GOAL_HEIGHT / (GOAL_HALF_WIDTH * 2.0))
	var rect := Rect2(
		Vector2(
			(view_size.x - fallback_width) * 0.5,
			maxf(view_size.y * 0.2, 108.0)
		),
		Vector2(fallback_width, fallback_height)
	)
	if _camera != null and _camera.is_inside_tree():
		var corners: Array[Vector2] = [
			_camera.unproject_position(Vector3(-GOAL_HALF_WIDTH, GOAL_HEIGHT, GOAL_Z)),
			_camera.unproject_position(Vector3(GOAL_HALF_WIDTH, GOAL_HEIGHT, GOAL_Z)),
			_camera.unproject_position(Vector3(-GOAL_HALF_WIDTH, 0.0, GOAL_Z)),
			_camera.unproject_position(Vector3(GOAL_HALF_WIDTH, 0.0, GOAL_Z)),
		]
		var finite_ok := true
		var min_x := corners[0].x
		var max_x := corners[0].x
		var min_y := corners[0].y
		var max_y := corners[0].y
		for corner in corners:
			if not is_finite(corner.x) or not is_finite(corner.y):
				finite_ok = false
				break
			min_x = minf(min_x, corner.x)
			max_x = maxf(max_x, corner.x)
			min_y = minf(min_y, corner.y)
			max_y = maxf(max_y, corner.y)
		if finite_ok:
			min_x = maxf(min_x, 0.0)
			max_x = minf(max_x, view_size.x)
			min_y = maxf(min_y, 108.0)
			max_y = minf(max_y, view_size.y - 230.0)
			if max_x - min_x > 30.0 and max_y - min_y > 16.0:
				rect = Rect2(min_x, min_y, max_x - min_x, max_y - min_y)
	_zone_grid.position = rect.position
	_zone_grid.size = rect.size
	var cell_size := Vector2(rect.size.x / float(ZONE_COLUMNS), rect.size.y / float(ZONE_ROWS))
	for index in range(_zone_buttons.size()):
		var button: Button = _zone_buttons[index]
		var column := index % ZONE_COLUMNS
		var row := int(index / ZONE_COLUMNS)
		button.position = Vector2(
			float(column) * cell_size.x + 2.0,
			float(row) * cell_size.y + 2.0
		)
		button.size = Vector2(
			maxf(cell_size.x - 4.0, 1.0),
			maxf(cell_size.y - 4.0, 1.0)
		)


func get_home_score() -> int:
	return int(_score[0])


func get_away_score() -> int:
	return int(_score[1])


func get_current_team() -> int:
	return _current_team


func get_round_number() -> int:
	return mini(int(_kicks_taken[0]), int(_kicks_taken[1])) + 1


func is_sudden_death() -> bool:
	return _sudden_death


func is_finished() -> bool:
	return _state == ShootState.FINISHED


func is_aiming() -> bool:
	return _state == ShootState.AIMING


func get_winner() -> int:
	return _winner


func get_winner_name() -> String:
	if _winner < 0:
		return ""
	return _team_name(_winner)


func get_kick_results(team: int) -> Array:
	if team < 0 or team > 1:
		return []
	return (_kick_results[team] as Array).duplicate()


func get_kicks_taken(team: int) -> int:
	if team < 0 or team > 1:
		return 0
	return int(_kicks_taken[team])


func get_last_outcome() -> String:
	return _last_outcome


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


func _zone_style(background: Color, border: Color, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(4)
	style.content_margin_left = 0.0
	style.content_margin_right = 0.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 0.0
	return style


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


func _add_mesh(
	parent: Node,
	node_name: String,
	mesh: Mesh,
	material: Material,
	pos: Vector3 = Vector3.ZERO,
	rot_deg: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	if material != null:
		instance.material_override = material
	instance.position = pos
	instance.rotation_degrees = rot_deg
	parent.add_child(instance)
	return instance


func _material(color: Color, roughness: float = 0.85, metallic: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _quad(size: Vector2) -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.size = size
	return mesh


func _cylinder(radius: float, height: float, segments: int = 16) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 2
	return mesh


func _capsule(radius: float, height: float) -> CapsuleMesh:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 4
	return mesh


func _sphere(radius: float, height: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 8
	return mesh


func _set_full_rect(control: Control) -> void:
	control.anchor_left = 0.0
	control.anchor_top = 0.0
	control.anchor_right = 1.0
	control.anchor_bottom = 1.0
	control.offset_left = 0.0
	control.offset_top = 0.0
	control.offset_right = 0.0
	control.offset_bottom = 0.0
