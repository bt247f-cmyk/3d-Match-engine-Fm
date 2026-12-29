extends Camera3D

signal preset_changed(preset_name: String)

const PRESET_TV := "tv"
const PRESET_TOPDOWN := "topdown"
const PRESET_BEHIND := "behind"

const RIG_SMOOTHING := 5.5
const FOCUS_SMOOTHING := 4.5
const PAN_SPEED := 0.0012
const FOCUS_BOUNDS_X := 64.0
const FOCUS_BOUNDS_Z := 42.0

var ball: Node3D
var current_preset := PRESET_TV

var _target_yaw := 0.0
var _target_pitch := deg_to_rad(-24.0)
var _target_distance := 58.0
var _target_fov := 40.0

var _current_yaw := 0.0
var _current_pitch := deg_to_rad(-24.0)
var _current_distance := 58.0
var _current_fov := 40.0

var _focus := Vector3(0.0, 0.9, 0.0)
var _pan_offset := Vector3.ZERO

var _touches: Dictionary = {}
var _last_pinch_distance := 0.0
var _touch_seen := false


func _ready() -> void:
	keep_aspect = Camera3D.KEEP_WIDTH
	near = 0.15
	far = 500.0
	current = true
	apply_preset(PRESET_TV)
	_snap_to_targets()

	var viewport := get_viewport()
	if viewport != null and not viewport.size_changed.is_connected(_on_viewport_size_changed):
		viewport.size_changed.connect(_on_viewport_size_changed)


func apply_preset(preset_name: String) -> void:
	if preset_name != PRESET_TV and preset_name != PRESET_TOPDOWN and preset_name != PRESET_BEHIND:
		return

	current_preset = preset_name
	var settings: Dictionary = _preset_settings(preset_name)
	_target_yaw = deg_to_rad(float(settings["yaw"]))
	_target_pitch = deg_to_rad(float(settings["pitch"]))
	_target_distance = float(settings["distance"])
	_target_fov = float(settings["fov"])

	if preset_name == PRESET_TOPDOWN:
		_target_distance = _topdown_distance(_target_fov)

	_pan_offset = Vector3.ZERO
	preset_changed.emit(current_preset)


func _preset_settings(preset_name: String) -> Dictionary:
	match preset_name:
		PRESET_TOPDOWN:
			return {
				"yaw": 0.0,
				"pitch": -88.0,
				"distance": 110.0,
				"fov": 72.0,
				"min_distance": 55.0,
				"max_distance": 170.0,
			}
		PRESET_BEHIND:
			return {
				"yaw": -90.0,
				"pitch": -11.0,
				"distance": 72.0,
				"fov": 50.0,
				"min_distance": 34.0,
				"max_distance": 120.0,
			}
		_:
			return {
				"yaw": 0.0,
				"pitch": -24.0,
				"distance": 58.0,
				"fov": 40.0,
				"min_distance": 24.0,
				"max_distance": 100.0,
			}


func _topdown_distance(fov_degrees: float) -> float:
	var viewport := get_viewport()
	var aspect := 1.0
	if viewport != null:
		var view_size: Vector2 = viewport.get_visible_rect().size
		aspect = view_size.x / maxf(view_size.y, 1.0)
	var half_fov := deg_to_rad(fov_degrees * 0.5)
	var fit_from_width := 55.0 / tan(half_fov)
	var fit_from_length := 38.0 * aspect / tan(half_fov)
	return clampf(maxf(fit_from_width, fit_from_length) * 1.04, 86.0, 168.0)


func _snap_to_targets() -> void:
	_current_yaw = _target_yaw
	_current_pitch = _target_pitch
	_current_distance = _target_distance
	_current_fov = _target_fov
	fov = _current_fov
	_focus = _desired_focus()
	_apply_camera_transform()


func _process(delta: float) -> void:
	var target_focus := _desired_focus()
	var focus_weight := 1.0 - exp(-FOCUS_SMOOTHING * delta)
	_focus = _focus.lerp(target_focus, focus_weight)

	var rig_weight := 1.0 - exp(-RIG_SMOOTHING * delta)
	_current_yaw = lerp_angle(_current_yaw, _target_yaw, rig_weight)
	_current_pitch = lerpf(_current_pitch, _target_pitch, rig_weight)
	_current_distance = lerpf(_current_distance, _target_distance, rig_weight)
	_current_fov = lerpf(_current_fov, _target_fov, rig_weight)

	if absf(fov - _current_fov) > 0.001:
		fov = _current_fov

	_apply_camera_transform()


func _apply_camera_transform() -> void:
	var cos_pitch := cos(_current_pitch)
	var offset := Vector3(
		sin(_current_yaw) * cos_pitch,
		-sin(_current_pitch),
		cos(_current_yaw) * cos_pitch
	) * _current_distance
	global_position = _focus + offset
	look_at(_focus, Vector3.UP)


func _desired_focus() -> Vector3:
	var base := Vector3(0.0, 0.9, 0.0)
	var lift := 0.0
	if is_instance_valid(ball):
		var ball_position := ball.global_position
		base.x = ball_position.x
		base.z = ball_position.z
		lift = clampf(ball_position.y - 0.22, 0.0, 5.0) * 0.12

	var focus := base + _pan_offset
	focus.x = clampf(focus.x, -FOCUS_BOUNDS_X, FOCUS_BOUNDS_X)
	focus.z = clampf(focus.z, -FOCUS_BOUNDS_Z, FOCUS_BOUNDS_Z)
	focus.y = 0.9 + lift
	return focus


func _pan_by(relative: Vector2) -> void:
	var pan_scale := _current_distance * PAN_SPEED
	var forward := Vector3(-sin(_current_yaw), 0.0, -cos(_current_yaw))
	var right := Vector3(cos(_current_yaw), 0.0, -sin(_current_yaw))
	_pan_offset -= right * (relative.x * pan_scale)
	_pan_offset += forward * (relative.y * pan_scale)
	_pan_offset.x = clampf(_pan_offset.x, -FOCUS_BOUNDS_X, FOCUS_BOUNDS_X)
	_pan_offset.z = clampf(_pan_offset.z, -FOCUS_BOUNDS_Z, FOCUS_BOUNDS_Z)


func _zoom_by_factor(factor: float) -> void:
	if factor <= 0.0:
		return
	var settings: Dictionary = _preset_settings(current_preset)
	var min_distance := float(settings["min_distance"])
	var max_distance := float(settings["max_distance"])
	_target_distance = clampf(_target_distance * factor, min_distance, max_distance)


func _on_viewport_size_changed() -> void:
	if current_preset != PRESET_TOPDOWN:
		return
	var settings: Dictionary = _preset_settings(PRESET_TOPDOWN)
	_target_distance = _topdown_distance(float(settings["fov"]))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_touch_seen = true
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
		if _touches.size() < 2:
			_last_pinch_distance = 0.0
	elif event is InputEventScreenDrag:
		_touch_seen = true
		_touches[event.index] = event.position
		if _touches.size() >= 2:
			var points: Array[Vector2] = _two_touch_points()
			if points.size() >= 2:
				var pinch_distance := points[0].distance_to(points[1])
				if _last_pinch_distance > 1.0 and pinch_distance > 1.0:
					_zoom_by_factor(_last_pinch_distance / pinch_distance)
				_last_pinch_distance = pinch_distance
		else:
			_pan_by(event.relative)
	elif event is InputEventMouseButton:
		if _touch_seen:
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom_by_factor(0.88)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom_by_factor(1.14)
	elif event is InputEventMouseMotion:
		if _touch_seen:
			return
		if (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_pan_by(event.relative)
	elif event is InputEventMagnifyGesture:
		_zoom_by_factor(1.0 / clampf(event.factor, 0.05, 20.0))


func _two_touch_points() -> Array[Vector2]:
	var points: Array[Vector2] = []
	for key in _touches.keys():
		var point: Vector2 = _touches[key]
		points.append(point)
		if points.size() == 2:
			break
	return points
