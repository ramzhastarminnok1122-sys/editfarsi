class_name Player
extends CharacterBody3D
## شخصیت بازیکن: ربات کاوشگر — مدل، حرکت و دوربین سوم‌شخص همه با کد.

signal jumped

const SPEED := 7.5
const JUMP_VELOCITY := 9.2
const MOUSE_SENS := 0.0022
const CAM_DIST := 6.2

var spawn_position := Vector3.ZERO
var yaw := 0.0
var pitch := -0.22

var model: Node3D
var cam_pitch: Node3D
var cam_holder: Node3D
var camera: Camera3D

var _gravity: float = 22.0
var _coyote := 0.0
var _jump_buffer := 0.0
var _bob_t := 0.0
var _squash_tween: Tween


func _init(spawn: Vector3 = Vector3.ZERO) -> void:
	spawn_position = spawn


func _ready() -> void:
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 22.0))
	_build_collision()
	_build_model()
	_build_camera()
	position = spawn_position + Vector3(0, 0.3, 0)
	# رو به مرکز جزیره بایستد
	yaw = atan2(position.x, position.z)
	rotation.y = yaw
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _build_collision() -> void:
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.35
	shape.shape = cap
	shape.position = Vector3(0, 0.675, 0)
	add_child(shape)


func _build_model() -> void:
	model = Node3D.new()
	model.name = "Model"
	add_child(model)

	var parts := []

	# تنه
	var body := CapsuleMesh.new()
	body.radius = 0.33
	body.height = 1.0
	body.radial_segments = 12
	body.rings = 4
	parts.append({"mesh": body, "transform": Transform3D(Basis.IDENTITY, Vector3(0, 0.62, 0)), "color": Color(0.13, 0.36, 0.47)})

	# سر
	var head := SphereMesh.new()
	head.radius = 0.3
	head.height = 0.6
	head.radial_segments = 12
	head.rings = 6
	parts.append({"mesh": head, "transform": Transform3D(Basis.IDENTITY, Vector3(0, 1.32, 0)), "color": Color(0.85, 0.87, 0.9)})

	# ویزور جلوی سر (−Z جهت جلو)
	var visor := BoxMesh.new()
	visor.size = Vector3(0.4, 0.16, 0.1)
	parts.append({"mesh": visor, "transform": Transform3D(Basis.IDENTITY, Vector3(0, 1.35, -0.22)), "color": Color(0.07, 0.09, 0.12)})

	# شاخک
	var ant := CylinderMesh.new()
	ant.top_radius = 0.02
	ant.bottom_radius = 0.02
	ant.height = 0.3
	ant.radial_segments = 5
	parts.append({"mesh": ant, "transform": Transform3D(Basis.IDENTITY, Vector3(0, 1.72, 0)), "color": Color(0.3, 0.33, 0.38)})
	var bulb := SphereMesh.new()
	bulb.radius = 0.06
	bulb.height = 0.12
	bulb.radial_segments = 8
	bulb.rings = 4
	parts.append({"mesh": bulb, "transform": Transform3D(Basis.IDENTITY, Vector3(0, 1.89, 0)), "color": Color(1.0, 0.35, 0.3)})

	# بازوها
	for side in [-1.0, 1.0]:
		var arm := CapsuleMesh.new()
		arm.radius = 0.09
		arm.height = 0.5
		arm.radial_segments = 8
		arm.rings = 3
		var t := Transform3D(Basis(Vector3(0, 0, 1), side * 0.5), Vector3(side * 0.4, 0.78, 0))
		parts.append({"mesh": arm, "transform": t, "color": Color(0.16, 0.42, 0.54)})

	var mi := MeshInstance3D.new()
	mi.mesh = MeshMerger.merge(parts)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.6
	mi.material_override = mat
	model.add_child(mi)

	# چشم‌های درخشان (جدا تا ماده ارسال داشته باشد)
	var eye_parts := []
	for ex in [-0.09, 0.09]:
		var eye := BoxMesh.new()
		eye.size = Vector3(0.07, 0.07, 0.03)
		eye_parts.append({"mesh": eye, "transform": Transform3D(Basis.IDENTITY, Vector3(ex, 1.35, -0.275)), "color": Color.WHITE})
	var eyes := MeshInstance3D.new()
	eyes.mesh = MeshMerger.merge(eye_parts)
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color(0.2, 0.9, 1.0)
	eye_mat.emission_enabled = true
	eye_mat.emission = Color(0.2, 0.9, 1.0)
	eye_mat.emission_energy_multiplier = 1.8
	eyes.material_override = eye_mat
	model.add_child(eyes)


func _build_camera() -> void:
	cam_pitch = Node3D.new()
	cam_pitch.name = "CamPitch"
	cam_pitch.position = Vector3(0, 1.5, 0)
	cam_pitch.rotation.x = pitch
	add_child(cam_pitch)

	cam_holder = Node3D.new()
	cam_holder.name = "CamHolder"
	cam_holder.position = Vector3(0, 0, CAM_DIST)
	cam_pitch.add_child(cam_holder)

	camera = Camera3D.new()
	camera.fov = 66.0
	camera.near = 0.1
	camera.far = 700.0
	camera.current = true
	cam_holder.add_child(camera)


func _process(delta: float) -> void:
	_animate_model(delta)


func _update_camera() -> void:
	# جلوگیری از رفتن دوربین داخل صخره
	var shoulder := cam_pitch.global_position
	var dir := cam_pitch.global_transform.basis.z.normalized()
	var q := PhysicsRayQueryParameters3D.create(shoulder, shoulder + dir * CAM_DIST)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var used := CAM_DIST
	if not hit.is_empty():
		used = maxf(shoulder.distance_to(hit["position"]) - 0.35, 1.3)
	cam_holder.position = Vector3(0, 0, used)


func _animate_model(delta: float) -> void:
	var planar := Vector2(velocity.x, velocity.z)
	if planar.length() > 0.8 and is_on_floor():
		_bob_t += delta * 11.0
		model.position.y = absf(sin(_bob_t)) * 0.07
	else:
		model.position.y = lerpf(model.position.y, 0.0, 1.0 - exp(-10.0 * delta))


func _physics_process(delta: float) -> void:
	_update_camera()
	var on_floor := is_on_floor()
	if on_floor:
		_coyote = 0.12
	else:
		_coyote -= delta
		velocity.y -= _gravity * delta

	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var local_dir := Vector3(input_vec.x, 0, input_vec.y)
	var dir := global_transform.basis * local_dir
	dir.y = 0.0
	if dir.length_squared() > 0.0001:
		dir = dir.normalized()

	# پرش با بافر ورودی
	if Input.is_action_just_pressed("jump"):
		_jump_buffer = 0.14
	else:
		_jump_buffer -= delta
	if _jump_buffer > 0.0 and _coyote > 0.0:
		velocity.y = JUMP_VELOCITY
		_jump_buffer = 0.0
		_coyote = 0.0
		jumped.emit()
		_squash(Vector3(0.88, 1.16, 0.88))

	var target := dir * SPEED
	var accel := 16.0 if on_floor else 7.0
	var w := 1.0 - exp(-accel * delta)
	velocity.x = lerpf(velocity.x, target.x, w)
	velocity.z = lerpf(velocity.z, target.z, w)

	var vy_before := velocity.y
	move_and_slide()

	# فرود نرم
	if is_on_floor() and vy_before < -7.0:
		_squash(Vector3(1.16, 0.82, 1.16))

	# سقوط از لبه → بازگشت به نقطه شروع
	if global_position.y < -35.0:
		global_position = spawn_position + Vector3(0, 0.5, 0)
		velocity = Vector3.ZERO

	# چرخش مدل به سمت حرکت
	if input_vec.length_squared() > 0.001:
		var n := local_dir.normalized()
		var target_yaw := atan2(-n.x, -n.z)
		model.rotation.y = lerp_angle(model.rotation.y, target_yaw, 1.0 - exp(-12.0 * delta))


func _squash(target: Vector3) -> void:
	if _squash_tween and _squash_tween.is_valid():
		_squash_tween.kill()
		model.scale = Vector3.ONE
	_squash_tween = create_tween()
	_squash_tween.tween_property(model, "scale", target, 0.07)
	_squash_tween.tween_property(model, "scale", Vector3.ONE, 0.15)


func _unhandled_input(event: InputEvent) -> void:
	var mm := event as InputEventMouseMotion
	if mm != null:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			yaw -= mm.relative.x * MOUSE_SENS
			pitch = clampf(pitch - mm.relative.y * MOUSE_SENS, -1.15, 0.6)
			rotation.y = yaw
			cam_pitch.rotation.x = pitch
		return
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
