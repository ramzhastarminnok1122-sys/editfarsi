class_name GemField
extends Node3D
## کریستال‌ها: مدل هشت‌وجهی، چرخش، برداشتن و ذرات انفجار — همه با کد.

signal collected(count: int)
signal all_collected

var player: Player
var total := 0
var count := 0

var _gems: Array[Dictionary] = []
var _mat: StandardMaterial3D
var _rng := RandomNumberGenerator.new()


func setup(spots: Array, plyr: Player) -> void:
	player = plyr
	_rng.seed = 424242
	for p in spots:
		_create_gem(p)
	total = _gems.size()


func _create_gem(pos: Vector3) -> void:
	if _mat == null:
		_mat = _make_material()
	var root := Node3D.new()
	root.position = pos + Vector3(0, 0.9, 0)
	var mi := MeshInstance3D.new()
	mi.mesh = _octahedron(0.42)
	mi.material_override = _mat
	root.add_child(mi)
	add_child(root)
	_gems.append({"node": root, "visual": mi, "phase": _rng.randf() * TAU, "taken": false})


func _octahedron(radius: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0, radius, 0)
	var bottom := Vector3(0, -radius, 0)
	var ring := [
		Vector3(radius, 0, 0),
		Vector3(0, 0, radius),
		Vector3(-radius, 0, 0),
		Vector3(0, 0, -radius),
	]
	for i in 4:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 4]
		# بالا — نرمال بیرونی
		st.add_vertex(top)
		st.add_vertex(b)
		st.add_vertex(a)
		# پایین
		st.add_vertex(bottom)
		st.add_vertex(a)
		st.add_vertex(b)
	st.generate_normals()
	return st.commit()


func _make_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.25, 0.85, 1.0)
	m.metallic = 0.35
	m.roughness = 0.12
	m.emission_enabled = true
	m.emission = Color(0.15, 0.8, 1.0)
	m.emission_energy_multiplier = 1.6
	return m


func _process(delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	for g in _gems:
		if g.taken:
			continue
		var node: Node3D = g.node
		node.rotation.y += delta * 2.0
		var vis: MeshInstance3D = g.visual
		vis.position.y = sin(t * 2.4 + g.phase) * 0.16
		if player != null:
			if node.global_position.distance_to(player.global_position) < 1.45:
				_take(g)


func _take(g: Dictionary) -> void:
	g.taken = true
	count += 1
	var node: Node3D = g.node
	_burst(node.global_position)

	var tw := create_tween()
	tw.tween_property(node, "scale", Vector3.ONE * 1.9, 0.16)
	tw.tween_callback(node.set_visible.bind(false))

	collected.emit(count)
	if count >= total:
		all_collected.emit()


func _burst(at: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 16
	p.lifetime = 0.65
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 5.5
	p.gravity = Vector3(0, -7, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.3
	var box := BoxMesh.new()
	box.size = Vector3(0.09, 0.09, 0.09)
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.3, 0.95, 1.0)
	pm.emission_enabled = true
	pm.emission = Color(0.3, 0.95, 1.0)
	pm.emission_energy_multiplier = 2.0
	box.material = pm
	p.mesh = box
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = at
	p.emitting = true
	var tw := create_tween()
	tw.tween_interval(1.3)
	tw.tween_callback(p.queue_free)


## فاصله تا نزدیک‌ترین کریستال باقی‌مانده (INF اگر همه جمع شده باشند)
func nearest_distance() -> float:
	if player == null:
		return INF
	var best := INF
	for g in _gems:
		if g.taken:
			continue
		var node: Node3D = g.node
		best = minf(best, node.global_position.distance_to(player.global_position))
	return best
