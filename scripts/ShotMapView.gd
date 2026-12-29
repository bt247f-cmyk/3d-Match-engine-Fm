extends Control

const PITCH_LENGTH := 105.0
const PITCH_WIDTH := 68.0
const GOAL_WIDTH := 7.32
const PENALTY_DEPTH := 16.5
const PENALTY_WIDTH := 40.32
const SIX_YARD_DEPTH := 5.5
const SIX_YARD_WIDTH := 18.32
const CENTER_CIRCLE_RADIUS := 9.15

var shots: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func set_shots(value: Array) -> void:
	shots = value.duplicate(true)
	queue_redraw()


func get_shot_count() -> int:
	return shots.size()


func _draw() -> void:
	var view_size := size
	if view_size.x <= 4.0 or view_size.y <= 4.0:
		return

	var side_reserve := 6.0
	var available := Vector2(
		maxf(view_size.x - side_reserve * 2.0, 1.0),
		maxf(view_size.y - 4.0, 1.0)
	)
	var pitch_width := minf(available.x, available.y * PITCH_LENGTH / PITCH_WIDTH)
	var pitch_height := pitch_width * PITCH_WIDTH / PITCH_LENGTH
	var pitch_origin := Vector2(
		(view_size.x - pitch_width) * 0.5,
		(view_size.y - pitch_height) * 0.5
	)
	var pitch := Rect2(pitch_origin, Vector2(pitch_width, pitch_height))

	draw_rect(pitch, Color(0.065, 0.24, 0.14, 1.0))
	var line_color := Color(0.88, 0.95, 0.90, 0.62)
	draw_rect(pitch, line_color, false, 1.2)

	var center := pitch_origin + Vector2(pitch_width * 0.5, pitch_height * 0.5)
	draw_line(
		Vector2(center.x, pitch.position.y),
		Vector2(center.x, pitch.end.y),
		line_color,
		1.0
	)
	var center_radius := CENTER_CIRCLE_RADIUS / PITCH_LENGTH * pitch_width
	draw_arc(center, center_radius, 0.0, TAU, 32, line_color, 1.0)
	draw_circle(center, 1.8, line_color)

	var penalty_depth := PENALTY_DEPTH / PITCH_LENGTH * pitch_width
	var penalty_height := PENALTY_WIDTH / PITCH_WIDTH * pitch_height
	var penalty_y := center.y - penalty_height * 0.5
	draw_rect(
		Rect2(pitch.position.x, penalty_y, penalty_depth, penalty_height),
		line_color,
		false,
		1.0
	)
	draw_rect(
		Rect2(pitch.end.x - penalty_depth, penalty_y, penalty_depth, penalty_height),
		line_color,
		false,
		1.0
	)

	var six_depth := SIX_YARD_DEPTH / PITCH_LENGTH * pitch_width
	var six_height := SIX_YARD_WIDTH / PITCH_WIDTH * pitch_height
	var six_y := center.y - six_height * 0.5
	draw_rect(
		Rect2(pitch.position.x, six_y, six_depth, six_height),
		line_color,
		false,
		1.0
	)
	draw_rect(
		Rect2(pitch.end.x - six_depth, six_y, six_depth, six_height),
		line_color,
		false,
		1.0
	)

	var goal_half := GOAL_WIDTH * 0.5 / PITCH_WIDTH * pitch_height
	var goal_depth := clampf(pitch_width * 0.018, 3.0, 5.0)
	draw_rect(
		Rect2(pitch.position.x - goal_depth, center.y - goal_half, goal_depth, goal_half * 2.0),
		line_color,
		false,
		1.0
	)
	draw_rect(
		Rect2(pitch.end.x, center.y - goal_half, goal_depth, goal_half * 2.0),
		line_color,
		false,
		1.0
	)

	for shot in shots:
		if not (shot is Dictionary):
			continue
		var world_x := float(shot.get("x", 0.0))
		var world_z := float(shot.get("z", 0.0))
		var marker_x := pitch.position.x + clampf((world_x + PITCH_LENGTH * 0.5) / PITCH_LENGTH, 0.0, 1.0) * pitch_width
		var marker_y := pitch.position.y + clampf((world_z + PITCH_WIDTH * 0.5) / PITCH_WIDTH, 0.0, 1.0) * pitch_height
		var marker := Vector2(marker_x, marker_y)
		var outcome := String(shot.get("outcome", "miss"))

		match outcome:
			"goal":
				draw_circle(marker, 4.5, Color(0.40, 0.96, 0.58, 0.98))
				draw_arc(marker, 5.6, 0.0, TAU, 16, Color(1.0, 1.0, 1.0, 0.9), 1.0)
			"save":
				draw_circle(marker, 4.0, Color(1.0, 0.74, 0.24, 0.95))
				draw_arc(marker, 4.0, 0.0, TAU, 16, Color(0.08, 0.08, 0.08, 0.55), 1.0)
			_:
				var miss_color := Color(0.93, 0.52, 0.48, 0.85)
				draw_line(marker + Vector2(-3.5, -3.5), marker + Vector2(3.5, 3.5), miss_color, 1.7)
				draw_line(marker + Vector2(-3.5, 3.5), marker + Vector2(3.5, -3.5), miss_color, 1.7)
