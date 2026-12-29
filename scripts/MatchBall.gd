extends MeshInstance3D

const RADIUS := 0.22
const GRAVITY := 9.81
const RESTITUTION := 0.62
const BOUNCE_STOP_SPEED := 0.55

var altitude := 0.0
var vertical_velocity := 0.0

var _shadow: MeshInstance3D
var _shadow_material: StandardMaterial3D
var _shadow_base_alpha := 0.6
var _is_bouncing := false


func _ready() -> void:
	var ball_mesh := SphereMesh.new()
	ball_mesh.radius = RADIUS
	ball_mesh.height = RADIUS * 2.0
	ball_mesh.radial_segments = 32
	ball_mesh.rings = 16
	mesh = ball_mesh
	material_override = _make_ball_material()
	_add_patch_meshes()
	position.y = RADIUS
	set_physics_process(false)


func _make_ball_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.95, 0.96, 0.93)
	material.roughness = 0.38
	material.metallic_specular = 0.45
	return material


func _add_patch_meshes() -> void:
	var patch_material := StandardMaterial3D.new()
	patch_material.albedo_color = Color(0.035, 0.045, 0.055)
	patch_material.roughness = 0.55

	var phi := (1.0 + sqrt(5.0)) * 0.5
	var directions: Array[Vector3] = []
	for a in [-1.0, 1.0]:
		for b in [-1.0, 1.0]:
			directions.append(Vector3(0.0, a, b * phi).normalized())
			directions.append(Vector3(a, b * phi, 0.0).normalized())
			directions.append(Vector3(b * phi, 0.0, a).normalized())

	for index in range(directions.size()):
		var normal := directions[index]
		var reference := Vector3(1.0, 0.0, 0.0)
		if absf(normal.x) > 0.9:
			reference = Vector3(0.0, 0.0, 1.0)
		var axis_x := normal.cross(reference).normalized()
		var axis_z := axis_x.cross(normal).normalized()

		var patch_mesh := SphereMesh.new()
		patch_mesh.radius = 0.07
		patch_mesh.height = 0.14
		patch_mesh.radial_segments = 14
		patch_mesh.rings = 6
		var patch := MeshInstance3D.new()
		patch.name = "Patch_%02d" % index
		patch.mesh = patch_mesh
		patch.material_override = patch_material
		patch.transform = Transform3D(
			Basis(axis_x, normal, axis_z),
			normal * (RADIUS - 0.006)
		)
		patch.scale = Vector3(1.0, 0.20, 1.0)
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(patch)


func set_shadow_target(shadow: MeshInstance3D) -> void:
	_shadow = shadow
	if _shadow == null:
		return
	if _shadow.material_override is StandardMaterial3D:
		_shadow_material = _shadow.material_override as StandardMaterial3D
		_shadow_base_alpha = _shadow_material.albedo_color.a
	_update_visuals()


func drop_from_height(start_height: float, start_velocity: float = 0.0) -> void:
	altitude = maxf(start_height, 0.0)
	vertical_velocity = start_velocity
	_is_bouncing = true
	set_physics_process(true)
	_update_visuals()


func set_simulated_position(horizontal_position: Vector2, center_height: float) -> void:
	position.x = horizontal_position.x
	position.z = horizontal_position.y
	altitude = maxf(center_height - RADIUS, 0.0)
	_update_visuals()


func _physics_process(delta: float) -> void:
	if not _is_bouncing:
		set_physics_process(false)
		return

	vertical_velocity -= GRAVITY * delta
	altitude += vertical_velocity * delta

	if altitude <= 0.0:
		altitude = 0.0
		if absf(vertical_velocity) > BOUNCE_STOP_SPEED:
			vertical_velocity = -vertical_velocity * RESTITUTION
		else:
			vertical_velocity = 0.0
			_is_bouncing = false
			set_physics_process(false)

	_update_visuals()


func _update_visuals() -> void:
	position.y = RADIUS + altitude

	if not is_instance_valid(_shadow):
		return

	_shadow.global_position = Vector3(global_position.x, 0.027, global_position.z)
	var height_factor := clampf(altitude / 4.0, 0.0, 1.0)
	var shadow_scale := lerpf(1.0, 0.46, height_factor)
	_shadow.scale = Vector3(shadow_scale, shadow_scale, shadow_scale)

	if _shadow_material != null:
		var shadow_color := _shadow_material.albedo_color
		shadow_color.a = _shadow_base_alpha * lerpf(1.0, 0.32, height_factor)
		_shadow_material.albedo_color = shadow_color
