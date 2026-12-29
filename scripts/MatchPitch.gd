extends Node3D

const BALL_SCRIPT = preload("res://scripts/MatchBall.gd")
const CAMERA_SCRIPT = preload("res://scripts/BroadcastCamera.gd")
const SIMULATOR_SCRIPT = preload("res://scripts/MatchSimulator.gd")

const PITCH_LENGTH := 105.0
const PITCH_WIDTH := 68.0
const HALF_LENGTH := 52.5
const HALF_WIDTH := 34.0

const GOAL_WIDTH := 7.32
const GOAL_HEIGHT := 2.44
const GOAL_DEPTH := 1.8

const PENALTY_AREA_DEPTH := 16.5
const PENALTY_AREA_HALF_WIDTH := 20.16
const SIX_YARD_DEPTH := 5.5
const SIX_YARD_HALF_WIDTH := 9.16
const PENALTY_SPOT_DISTANCE := 11.0
const CENTER_CIRCLE_RADIUS := 9.15
const LINE_WIDTH := 0.12

var football
var broadcast_camera
var simulation
var _player_nodes: Array = []

var _line_material: StandardMaterial3D
var _goal_frame_material: StandardMaterial3D
var _net_material: StandardMaterial3D

var _camera_buttons: Dictionary = {}
var _idle_button_style: StyleBoxFlat
var _hover_button_style: StyleBoxFlat
var _active_button_style: StyleBoxFlat
var _pressed_button_style: StyleBoxFlat


func _ready() -> void:
	_build_environment()
	_build_lights()
	_build_stadium()
	_build_goals()
	_build_players()
	_build_ball()
	_build_camera()
	_build_camera_controls()
	_start_simulation()


func _build_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.16, 0.36, 0.66)
	sky_material.sky_horizon_color = Color(0.66, 0.80, 0.92)
	sky_material.sky_curve = 0.12
	sky_material.ground_bottom_color = Color(0.055, 0.085, 0.08)
	sky_material.ground_horizon_color = Color(0.47, 0.60, 0.70)
	sky_material.ground_curve = 0.08
	sky_material.sun_angle_max = 8.0
	sky_material.sun_curve = 0.12

	var sky := Sky.new()
	sky.sky_material = sky_material

	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.65
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	var world_environment := WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = environment
	add_child(world_environment)


func _build_lights() -> void:
	var key_light := DirectionalLight3D.new()
	key_light.name = "StadiumKeyLight"
	key_light.rotation_degrees = Vector3(-50.0, -32.0, 0.0)
	key_light.light_color = Color(1.0, 0.96, 0.88)
	key_light.light_energy = 1.65
	key_light.shadow_enabled = true
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.directional_shadow_max_distance = 190.0
	key_light.directional_shadow_fade_start = 0.85
	key_light.shadow_bias = 0.04
	add_child(key_light)

	var fill_light := DirectionalLight3D.new()
	fill_light.name = "StadiumFillLight"
	fill_light.rotation_degrees = Vector3(-38.0, 138.0, 0.0)
	fill_light.light_color = Color(0.62, 0.78, 1.0)
	fill_light.light_energy = 0.35
	fill_light.shadow_enabled = false
	add_child(fill_light)


func _build_stadium() -> void:
	_line_material = _material(Color(0.94, 0.97, 0.93), 0.55)
	_line_material.metallic_specular = 0.3

	var stadium := Node3D.new()
	stadium.name = "Stadium"
	add_child(stadium)

	var apron := _add_mesh(
		stadium,
		"StadiumApron",
		_box(Vector3(150.0, 0.20, 110.0)),
		_material(Color(0.055, 0.085, 0.085), 0.96),
		Vector3(0.0, -0.16, 0.0)
	)
	apron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var runoff := _add_mesh(
		stadium,
		"Runoff",
		_box(Vector3(122.0, 0.08, 84.0)),
		_material(Color(0.075, 0.22, 0.14), 0.96),
		Vector3(0.0, -0.08, 0.0)
	)
	runoff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var pitch_base := _add_mesh(
		stadium,
		"PitchBase",
		_box(Vector3(PITCH_LENGTH, 0.10, PITCH_WIDTH)),
		_material(Color(0.08, 0.28, 0.14), 0.96),
		Vector3(0.0, -0.05, 0.0)
	)
	pitch_base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var stripes := Node3D.new()
	stripes.name = "MowStripes"
	stadium.add_child(stripes)

	var stripe_dark := _material(Color(0.085, 0.32, 0.155), 0.96)
	var stripe_light := _material(Color(0.105, 0.365, 0.175), 0.96)
	var strip_count := 14
	var strip_width := PITCH_LENGTH / float(strip_count)

	for index in range(strip_count):
		var plane := PlaneMesh.new()
		plane.size = Vector2(strip_width, PITCH_WIDTH)
		var stripe := MeshInstance3D.new()
		stripe.name = "MowStripe_%02d" % index
		stripe.mesh = plane
		stripe.material_override = stripe_light if index % 2 == 0 else stripe_dark
		stripe.position = Vector3(
			-HALF_LENGTH + strip_width * (float(index) + 0.5),
			0.004,
			0.0
		)
		stripe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stripes.add_child(stripe)

	var markings := Node3D.new()
	markings.name = "Markings"
	stadium.add_child(markings)
	_build_pitch_markings(markings)


func _build_pitch_markings(parent: Node3D) -> void:
	_add_marking_box(parent, "TouchlineNorth", 0.0, -HALF_WIDTH, PITCH_LENGTH, LINE_WIDTH)
	_add_marking_box(parent, "TouchlineSouth", 0.0, HALF_WIDTH, PITCH_LENGTH, LINE_WIDTH)
	_add_marking_box(parent, "GoalLineWest", -HALF_LENGTH, 0.0, LINE_WIDTH, PITCH_WIDTH)
	_add_marking_box(parent, "GoalLineEast", HALF_LENGTH, 0.0, LINE_WIDTH, PITCH_WIDTH)
	_add_marking_box(parent, "HalfwayLine", 0.0, 0.0, LINE_WIDTH, PITCH_WIDTH)

	_add_arc(
		parent,
		"CenterCircle",
		0.0,
		0.0,
		CENTER_CIRCLE_RADIUS,
		0.0,
		TAU,
		64,
		LINE_WIDTH
	)
	_add_spot(parent, "CenterSpot", 0.0, 0.0)

	var area_front := HALF_LENGTH - PENALTY_AREA_DEPTH
	var six_yard_front := HALF_LENGTH - SIX_YARD_DEPTH
	var arc_alpha := acos((PENALTY_AREA_DEPTH - PENALTY_SPOT_DISTANCE) / CENTER_CIRCLE_RADIUS)

	for side in [-1.0, 1.0]:
		var side_label: String = "East" if side > 0.0 else "West"

		_add_marking_box(
			parent,
			"PenaltyAreaFront" + side_label,
			side * area_front,
			0.0,
			LINE_WIDTH,
			PENALTY_AREA_HALF_WIDTH * 2.0
		)
		_add_marking_box(
			parent,
			"PenaltyAreaNorth" + side_label,
			side * (HALF_LENGTH + area_front) * 0.5,
			-PENALTY_AREA_HALF_WIDTH,
			PENALTY_AREA_DEPTH,
			LINE_WIDTH
		)
		_add_marking_box(
			parent,
			"PenaltyAreaSouth" + side_label,
			side * (HALF_LENGTH + area_front) * 0.5,
			PENALTY_AREA_HALF_WIDTH,
			PENALTY_AREA_DEPTH,
			LINE_WIDTH
		)

		_add_marking_box(
			parent,
			"SixYardFront" + side_label,
			side * six_yard_front,
			0.0,
			LINE_WIDTH,
			SIX_YARD_HALF_WIDTH * 2.0
		)
		_add_marking_box(
			parent,
			"SixYardNorth" + side_label,
			side * (HALF_LENGTH + six_yard_front) * 0.5,
			-SIX_YARD_HALF_WIDTH,
			SIX_YARD_DEPTH,
			LINE_WIDTH
		)
		_add_marking_box(
			parent,
			"SixYardSouth" + side_label,
			side * (HALF_LENGTH + six_yard_front) * 0.5,
			SIX_YARD_HALF_WIDTH,
			SIX_YARD_DEPTH,
			LINE_WIDTH
		)

		var spot_x: float = side * (HALF_LENGTH - PENALTY_SPOT_DISTANCE)
		_add_spot(parent, "PenaltySpot" + side_label, spot_x, 0.0)

		if side > 0.0:
			_add_arc(
				parent,
				"PenaltyArcEast",
				spot_x,
				0.0,
				CENTER_CIRCLE_RADIUS,
				PI - arc_alpha,
				PI + arc_alpha,
				18,
				LINE_WIDTH
			)
		else:
			_add_arc(
				parent,
				"PenaltyArcWest",
				spot_x,
				0.0,
				CENTER_CIRCLE_RADIUS,
				-arc_alpha,
				arc_alpha,
				18,
				LINE_WIDTH
			)

	var corner_index := 0
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var start_angle: float = 0.0
			if sx > 0.0 and sz > 0.0:
				start_angle = PI
			elif sx > 0.0:
				start_angle = PI * 0.5
			elif sz > 0.0:
				start_angle = -PI * 0.5
			_add_arc(
				parent,
				"CornerArc_%d" % corner_index,
				sx * HALF_LENGTH,
				sz * HALF_WIDTH,
				1.0,
				start_angle,
				start_angle + PI * 0.5,
				8,
				LINE_WIDTH
			)
			corner_index += 1


func _build_goals() -> void:
	_goal_frame_material = _material(Color(0.96, 0.97, 0.95), 0.35, 0.2)
	_net_material = _create_net_material()

	var goals := Node3D.new()
	goals.name = "Goals"
	add_child(goals)

	for side in [-1.0, 1.0]:
		var goal := Node3D.new()
		goal.name = "Goal_East" if side > 0.0 else "Goal_West"
		goals.add_child(goal)
		_build_single_goal(goal, side)


func _build_single_goal(goal: Node3D, side: float) -> void:
	var goal_x: float = side * HALF_LENGTH
	var back_x: float = goal_x + side * GOAL_DEPTH
	var middle_x: float = goal_x + side * GOAL_DEPTH * 0.5
	var half_goal: float = GOAL_WIDTH * 0.5

	_add_mesh(
		goal,
		"PostNorth",
		_cylinder(0.08, GOAL_HEIGHT, 16),
		_goal_frame_material,
		Vector3(goal_x, GOAL_HEIGHT * 0.5, -half_goal)
	)
	_add_mesh(
		goal,
		"PostSouth",
		_cylinder(0.08, GOAL_HEIGHT, 16),
		_goal_frame_material,
		Vector3(goal_x, GOAL_HEIGHT * 0.5, half_goal)
	)
	_add_mesh(
		goal,
		"Crossbar",
		_cylinder(0.08, GOAL_WIDTH + 0.16, 16),
		_goal_frame_material,
		Vector3(goal_x, GOAL_HEIGHT, 0.0),
		Vector3(90.0, 0.0, 0.0)
	)

	_add_mesh(
		goal,
		"BackPostNorth",
		_cylinder(0.055, GOAL_HEIGHT, 12),
		_goal_frame_material,
		Vector3(back_x, GOAL_HEIGHT * 0.5, -half_goal)
	)
	_add_mesh(
		goal,
		"BackPostSouth",
		_cylinder(0.055, GOAL_HEIGHT, 12),
		_goal_frame_material,
		Vector3(back_x, GOAL_HEIGHT * 0.5, half_goal)
	)
	_add_mesh(
		goal,
		"BackTopBar",
		_cylinder(0.055, GOAL_WIDTH, 12),
		_goal_frame_material,
		Vector3(back_x, GOAL_HEIGHT, 0.0),
		Vector3(90.0, 0.0, 0.0)
	)
	_add_mesh(
		goal,
		"BackGroundBar",
		_cylinder(0.055, GOAL_WIDTH, 12),
		_goal_frame_material,
		Vector3(back_x, 0.06, 0.0),
		Vector3(90.0, 0.0, 0.0)
	)

	for z_sign in [-1.0, 1.0]:
		var z_pos: float = z_sign * half_goal
		_add_mesh(
			goal,
			"RoofBar",
			_cylinder(0.045, GOAL_DEPTH, 10),
			_goal_frame_material,
			Vector3(middle_x, GOAL_HEIGHT, z_pos),
			Vector3(0.0, 0.0, 90.0)
		)
		_add_mesh(
			goal,
			"GroundBar",
			_cylinder(0.045, GOAL_DEPTH, 10),
			_goal_frame_material,
			Vector3(middle_x, 0.06, z_pos),
			Vector3(0.0, 0.0, 90.0)
		)

	_add_net(
		goal,
		"BackNet",
		Vector2(GOAL_WIDTH, GOAL_HEIGHT),
		Vector3(back_x, GOAL_HEIGHT * 0.5, 0.0),
		Vector3(0.0, 90.0, 0.0)
	)
	_add_net(
		goal,
		"RoofNet",
		Vector2(GOAL_DEPTH, GOAL_WIDTH),
		Vector3(middle_x, GOAL_HEIGHT, 0.0),
		Vector3(-90.0, 0.0, 0.0)
	)
	_add_net(
		goal,
		"SideNetNorth",
		Vector2(GOAL_DEPTH, GOAL_HEIGHT),
		Vector3(middle_x, GOAL_HEIGHT * 0.5, -half_goal),
		Vector3.ZERO
	)
	_add_net(
		goal,
		"SideNetSouth",
		Vector2(GOAL_DEPTH, GOAL_HEIGHT),
		Vector3(middle_x, GOAL_HEIGHT * 0.5, half_goal),
		Vector3.ZERO
	)


func _build_players() -> void:
	_player_nodes.clear()
	var players_root := Node3D.new()
	players_root.name = "Players"
	add_child(players_root)

	var home_jersey := _material(Color(0.76, 0.055, 0.075), 0.72)
	var home_shorts := _material(Color(0.95, 0.95, 0.92), 0.8)
	var home_socks := _material(Color(0.68, 0.045, 0.06), 0.85)
	var away_jersey := _material(Color(0.035, 0.18, 0.68), 0.72)
	var away_shorts := _material(Color(0.92, 0.95, 0.98), 0.8)
	var away_socks := _material(Color(0.035, 0.16, 0.60), 0.85)
	var boots := _material(Color(0.035, 0.04, 0.05), 0.55)
	var hair := _material(Color(0.06, 0.045, 0.035), 0.9)
	var skin_materials: Array[StandardMaterial3D] = [
		_material(Color(0.92, 0.72, 0.58), 0.75),
		_material(Color(0.72, 0.50, 0.36), 0.75),
		_material(Color(0.50, 0.33, 0.22), 0.75),
		_material(Color(0.30, 0.19, 0.12), 0.75),
	]

	var home_layout: Array[Vector2] = [
		Vector2(-49.0, 0.0),
		Vector2(-36.0, -24.0),
		Vector2(-36.0, -8.0),
		Vector2(-36.0, 8.0),
		Vector2(-36.0, 24.0),
		Vector2(-21.0, -13.0),
		Vector2(-21.0, 0.0),
		Vector2(-21.0, 13.0),
		Vector2(-7.0, -20.0),
		Vector2(-7.0, 0.0),
		Vector2(-7.0, 20.0),
	]

	var away_layout: Array[Vector2] = [
		Vector2(49.0, 0.0),
		Vector2(36.0, 24.0),
		Vector2(36.0, 8.0),
		Vector2(36.0, -8.0),
		Vector2(36.0, -24.0),
		Vector2(19.0, -24.0),
		Vector2(19.0, -8.0),
		Vector2(19.0, 8.0),
		Vector2(19.0, 24.0),
		Vector2(7.0, -10.0),
		Vector2(7.0, 10.0),
	]

	for index in range(home_layout.size()):
		var number := index + 1
		var player := _build_player(
			"Home_%02d" % number,
			number,
			home_jersey,
			home_shorts,
			home_socks,
			skin_materials[index % skin_materials.size()],
			boots,
			hair
		)
		player.position = Vector3(home_layout[index].x, 0.0, home_layout[index].y)
		player.rotation.y = PI * 0.5
		players_root.add_child(player)
		_player_nodes.append(player)

	for away_index in range(away_layout.size()):
		var away_number := away_index + 1
		var away_player := _build_player(
			"Away_%02d" % away_number,
			away_number,
			away_jersey,
			away_shorts,
			away_socks,
			skin_materials[(away_index + 2) % skin_materials.size()],
			boots,
			hair
		)
		away_player.position = Vector3(
			away_layout[away_index].x,
			0.0,
			away_layout[away_index].y
		)
		away_player.rotation.y = -PI * 0.5
		players_root.add_child(away_player)
		_player_nodes.append(away_player)


func _start_simulation() -> void:
	if football == null or _player_nodes.size() != 22:
		return
	simulation = SIMULATOR_SCRIPT.new()
	simulation.name = "MatchSimulator"
	add_child(simulation)
	simulation.setup(_player_nodes, football)


func _build_player(
	player_name: String,
	number: int,
	jersey: Material,
	shorts: Material,
	socks: Material,
	skin: Material,
	boots: Material,
	hair_material: Material
) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.name = player_name
	body.collision_layer = 2
	body.collision_mask = 0

	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	var capsule_shape := CapsuleShape3D.new()
	capsule_shape.radius = 0.34
	capsule_shape.height = 1.9
	collision.shape = capsule_shape
	collision.position = Vector3(0.0, 0.95, 0.0)
	body.add_child(collision)

	var leg_mesh := _capsule(0.09, 0.80)
	_add_mesh(body, "LegLeft", leg_mesh, socks, Vector3(-0.16, 0.43, 0.0))
	_add_mesh(body, "LegRight", leg_mesh, socks, Vector3(0.16, 0.43, 0.0))

	var boot_mesh := _box(Vector3(0.18, 0.10, 0.34))
	_add_mesh(body, "BootLeft", boot_mesh, boots, Vector3(-0.16, 0.055, 0.07))
	_add_mesh(body, "BootRight", boot_mesh, boots, Vector3(0.16, 0.055, 0.07))

	_add_mesh(body, "Shorts", _capsule(0.285, 0.48), shorts, Vector3(0.0, 0.84, 0.0))
	_add_mesh(body, "Jersey", _capsule(0.305, 0.86), jersey, Vector3(0.0, 1.34, 0.0))

	var arm_mesh := _capsule(0.068, 0.56)
	_add_mesh(body, "ArmLeft", arm_mesh, jersey, Vector3(-0.40, 1.33, 0.0), Vector3(0.0, 0.0, -8.0))
	_add_mesh(body, "ArmRight", arm_mesh, jersey, Vector3(0.40, 1.33, 0.0), Vector3(0.0, 0.0, 8.0))

	_add_mesh(body, "Neck", _cylinder(0.055, 0.12, 12), skin, Vector3(0.0, 1.80, 0.0))
	_add_mesh(body, "Head", _sphere(0.135, 0.27), skin, Vector3(0.0, 1.925, 0.0))

	var hair := _add_mesh(
		body,
		"Hair",
		_sphere(0.141, 0.282),
		hair_material,
		Vector3(0.0, 1.985, -0.015)
	)
	hair.scale = Vector3(1.0, 0.62, 1.0)

	var number_label := Label3D.new()
	number_label.name = "NumberLabel"
	number_label.text = str(number)
	number_label.font_size = 72
	number_label.pixel_size = 0.0095
	number_label.position = Vector3(0.0, 2.42, 0.0)
	number_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	number_label.no_depth_test = true
	number_label.fixed_size = false
	number_label.outline_size = 18
	number_label.modulate = Color(1.0, 1.0, 1.0, 1.0)
	number_label.outline_modulate = Color(0.025, 0.04, 0.075, 0.95)
	body.add_child(number_label)

	return body


func _build_ball() -> void:
	var shadow_material := StandardMaterial3D.new()
	shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_material.albedo_texture = _create_shadow_texture()
	shadow_material.albedo_color = Color(0.0, 0.0, 0.0, 0.62)
	shadow_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	var ball_shadow := _add_mesh(
		self,
		"BallShadow",
		_quad(Vector2(1.25, 1.25)),
		shadow_material,
		Vector3(0.0, 0.027, 0.0),
		Vector3(-90.0, 0.0, 0.0)
	)
	ball_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	football = BALL_SCRIPT.new()
	football.name = "Football"
	add_child(football)
	football.set_shadow_target(ball_shadow)


func _build_camera() -> void:
	broadcast_camera = CAMERA_SCRIPT.new()
	broadcast_camera.name = "BroadcastCamera"
	broadcast_camera.ball = football
	add_child(broadcast_camera)


func _build_camera_controls() -> void:
	var layer := CanvasLayer.new()
	layer.name = "CameraControls"
	layer.layer = 10
	add_child(layer)

	var root_control := Control.new()
	root_control.name = "Root"
	root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root_control)
	root_control.anchor_left = 0.0
	root_control.anchor_top = 0.0
	root_control.anchor_right = 1.0
	root_control.anchor_bottom = 1.0
	root_control.offset_left = 0.0
	root_control.offset_top = 0.0
	root_control.offset_right = 0.0
	root_control.offset_bottom = 0.0

	var panel := VBoxContainer.new()
	panel.name = "CameraPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_left = 1.0
	panel.anchor_top = 0.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 0.0
	panel.offset_left = -206.0
	panel.offset_top = 14.0
	panel.offset_right = -14.0
	panel.offset_bottom = 220.0
	panel.add_theme_constant_override("separation", 8)
	root_control.add_child(panel)

	var title := Label.new()
	title.name = "CameraTitle"
	title.text = "CAMERA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", Color(0.88, 0.94, 0.92, 0.92))
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.75))
	title.add_theme_constant_override("shadow_offset_x", 1)
	title.add_theme_constant_override("shadow_offset_y", 1)
	panel.add_child(title)

	_idle_button_style = _button_style(Color(0.05, 0.075, 0.10, 0.88), Color(1.0, 1.0, 1.0, 0.2))
	_hover_button_style = _button_style(Color(0.085, 0.13, 0.17, 0.96), Color(1.0, 1.0, 1.0, 0.4))
	_active_button_style = _button_style(Color(0.06, 0.54, 0.32, 0.97), Color(0.62, 0.95, 0.78, 0.95))
	_pressed_button_style = _button_style(Color(0.045, 0.40, 0.24, 0.99), Color(0.62, 0.95, 0.78, 0.95))

	var presets: Array = [
		{"id": CAMERA_SCRIPT.PRESET_TV, "label": "TV Broadcast", "node": "TVBroadcastButton"},
		{"id": CAMERA_SCRIPT.PRESET_TOPDOWN, "label": "Tactical Top-Down", "node": "TopDownButton"},
		{"id": CAMERA_SCRIPT.PRESET_BEHIND, "label": "Behind Goal", "node": "BehindGoalButton"},
	]

	for entry in presets:
		var preset_id: String = entry["id"]
		var button := Button.new()
		button.name = String(entry["node"])
		button.text = String(entry["label"])
		button.custom_minimum_size = Vector2(0.0, 46.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_font_size_override("font_size", 15)
		button.add_theme_color_override("font_color", Color(0.88, 0.95, 0.93))
		button.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
		button.add_theme_color_override("font_pressed_color", Color(1.0, 1.0, 1.0))
		button.add_theme_stylebox_override("normal", _idle_button_style)
		button.add_theme_stylebox_override("hover", _hover_button_style)
		button.add_theme_stylebox_override("pressed", _pressed_button_style)
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		button.pressed.connect(_on_camera_preset_pressed.bind(preset_id))
		panel.add_child(button)
		_camera_buttons[preset_id] = button

	var hint := Label.new()
	hint.name = "ControlHint"
	hint.text = "Drag to pan  |  Pinch or scroll to zoom"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.anchor_left = 0.0
	hint.anchor_top = 1.0
	hint.anchor_right = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 16.0
	hint.offset_top = -36.0
	hint.offset_right = -16.0
	hint.offset_bottom = -10.0
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.94, 0.98, 0.96, 0.78))
	hint.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.78))
	hint.add_theme_constant_override("shadow_offset_x", 1)
	hint.add_theme_constant_override("shadow_offset_y", 1)
	root_control.add_child(hint)

	if broadcast_camera != null:
		if not broadcast_camera.preset_changed.is_connected(_on_camera_preset_changed):
			broadcast_camera.preset_changed.connect(_on_camera_preset_changed)
		_on_camera_preset_changed(broadcast_camera.current_preset)


func _on_camera_preset_pressed(preset_id: String) -> void:
	if broadcast_camera != null:
		broadcast_camera.apply_preset(preset_id)


func _on_camera_preset_changed(preset_id: String) -> void:
	for key in _camera_buttons.keys():
		var button: Button = _camera_buttons[key]
		var is_active: bool = str(key) == preset_id
		button.add_theme_stylebox_override(
			"normal",
			_active_button_style if is_active else _idle_button_style
		)
		button.add_theme_color_override(
			"font_color",
			Color(1.0, 1.0, 1.0) if is_active else Color(0.88, 0.95, 0.93)
		)


func _button_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style


func _create_net_material() -> StandardMaterial3D:
	var image := Image.create_empty(128, 128, true, Image.FORMAT_RGBA8)
	image.fill(Color(0.94, 0.98, 0.95, 0.0))
	var net_pixel := Color(0.94, 0.98, 0.95, 0.85)

	for index in range(0, 128, 8):
		for offset in range(2):
			var line_index := clampi(index + offset, 0, 127)
			for across in range(128):
				image.set_pixel(line_index, across, net_pixel)
				image.set_pixel(across, line_index, net_pixel)

	image.generate_mipmaps()

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.albedo_color = Color(1.0, 1.0, 1.0, 0.85)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return material


func _create_shadow_texture() -> ImageTexture:
	var image := Image.create_empty(64, 64, true, Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(64):
			var dx := (float(x) + 0.5) / 64.0 * 2.0 - 1.0
			var dy := (float(y) + 0.5) / 64.0 * 2.0 - 1.0
			var distance := sqrt(dx * dx + dy * dy)
			var alpha := 0.0
			if distance < 1.0:
				alpha = 1.0 - smoothstep(0.18, 1.0, distance)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))

	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _add_net(
	parent: Node,
	node_name: String,
	size: Vector2,
	pos: Vector3,
	rot_deg: Vector3
) -> void:
	var net := _add_mesh(parent, node_name, _quad(size), _net_material, pos, rot_deg)
	net.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _add_marking_box(
	parent: Node,
	node_name: String,
	center_x: float,
	center_z: float,
	size_x: float,
	size_z: float,
	angle: float = 0.0
) -> MeshInstance3D:
	var marking := _add_mesh(
		parent,
		node_name,
		_box(Vector3(size_x, 0.02, size_z)),
		_line_material,
		Vector3(center_x, 0.02, center_z)
	)
	marking.rotation.y = angle
	marking.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return marking


func _add_spot(parent: Node, node_name: String, center_x: float, center_z: float) -> void:
	var spot := _add_mesh(
		parent,
		node_name,
		_cylinder(0.15, 0.02, 20),
		_line_material,
		Vector3(center_x, 0.022, center_z)
	)
	spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _add_arc(
	parent: Node,
	prefix: String,
	center_x: float,
	center_z: float,
	radius: float,
	start_angle: float,
	end_angle: float,
	segments: int,
	width: float
) -> void:
	var step := (end_angle - start_angle) / float(segments)
	for index in range(segments):
		var angle_a := start_angle + step * float(index)
		var angle_b := start_angle + step * float(index + 1)
		var point_a := Vector2(
			center_x + cos(angle_a) * radius,
			center_z + sin(angle_a) * radius
		)
		var point_b := Vector2(
			center_x + cos(angle_b) * radius,
			center_z + sin(angle_b) * radius
		)
		var midpoint := (point_a + point_b) * 0.5
		var chord := point_b - point_a
		if chord.length() < 0.001:
			continue
		var angle := atan2(-chord.y, chord.x)
		_add_marking_box(
			parent,
			"%s_%02d" % [prefix, index],
			midpoint.x,
			midpoint.y,
			chord.length() * 1.06,
			width,
			angle
		)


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
