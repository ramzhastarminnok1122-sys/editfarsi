class_name Island
extends Node3D
## جزیره شناور — مدل کامل با SurfaceTool و ریاضیات.
## سطح بالا (چمن)، صخره‌ها و کف همگی در همین اسکریپت ساخته می‌شوند.

const DEFAULTS := {
	"seed": 7,
	"radius": 42.0,
	"rings": 44,
	"segments": 110,
	"side_rings": 14,
	"base_height": 4.0,
	"amplitude": 5.5,
	"depth": 16.0,
	"basin": true,
	"collision": true,
	"position": Vector3.ZERO,
}

var cfg: Dictionary = {}
var noise: FastNoiseLite
var outline_noise: FastNoiseLite
var basin_center := Vector2(-8.0, 6.0)
var basin_radius := 10.0
var water_level := 1.2


func _init(config: Dictionary = {}) -> void:
	cfg = DEFAULTS.duplicate()
	for k in config:
		cfg[k] = config[k]
	noise = FastNoiseLite.new()
	noise.seed = int(cfg.seed)
	noise.frequency = 0.05
	noise.fractal_octaves = 4
	outline_noise = FastNoiseLite.new()
	outline_noise.seed = int(cfg.seed) + 101
	outline_noise.frequency = 0.55


func _ready() -> void:
	if cfg.basin:
		_compute_water_level()
	else:
		water_level = -999.0
	position = cfg.position
	_build()


# ───────────────────────── هندسه و ارتفاع ─────────────────────────

func _edge_radius(angle: float) -> float:
	# نیم‌قطر نامنظم با نویز روی دایره → لبه ارگانیک و پیوسته
	return float(cfg.radius) * (1.0 + 0.18 * outline_noise.get_noise_2d(cos(angle), sin(angle)))


func _falloff(r: float) -> float:
	return 1.0 - smoothstep(0.62, 1.0, r)


func _height_world(x: float, z: float, r: float) -> float:
	var f := _falloff(r)
	var h := float(cfg.base_height) + noise.get_noise_2d(x * 0.05, z * 0.05) * float(cfg.amplitude)
	h += noise.get_noise_2d(x * 0.16 + 41.0, z * 0.16 - 17.0) * 1.2
	h *= f
	if cfg.basin:
		var d := Vector2(x - basin_center.x, z - basin_center.y).length()
		h -= 3.6 * exp(-(d * d) / (2.0 * 8.5 * 8.5)) * f
	return h


## ارتفاع سطح در مختصات جهانی (دقیقاً همان تابعی که مش را می‌سازد)
func height_at(x: float, z: float) -> float:
	var l := sqrt(x * x + z * z)
	var angle := atan2(z, x)
	var r := l / _edge_radius(angle)
	if r >= 1.0:
		return 0.0
	return _height_world(x, z, r)


## شیب تقریبی در مختصات جهانی (ارتفاع بر واحد افقی)
func slope_at(x: float, z: float) -> float:
	var d := 0.9
	var hx := height_at(x + d, z) - height_at(x - d, z)
	var hz := height_at(x, z + d) - height_at(x, z - d)
	return Vector2(hx, hz).length() / (2.0 * d)


## نقطه‌ای روی سطح جزیره بر اساس نیم‌قطر نسبی و زاویه
func surface_point(r01: float, angle: float) -> Vector3:
	var er := _edge_radius(angle)
	var x := cos(angle) * r01 * er
	var z := sin(angle) * r01 * er
	return Vector3(x, _height_world(x, z, r01), z)


func _compute_water_level() -> void:
	var min_h := INF
	for i in 24:
		for j in 24:
			var x := basin_center.x + (float(i) / 23.0 - 0.5) * 2.0 * basin_radius * 0.8
			var z := basin_center.y + (float(j) / 23.0 - 0.5) * 2.0 * basin_radius * 0.8
			var rr := Vector2(x, z).length() / _edge_radius(atan2(z, x))
			if rr >= 1.0:
				continue
			min_h = minf(min_h, _height_world(x, z, rr))
	water_level = clampf(min_h + 1.35, -2.0, float(cfg.base_height))


## نقطه شروع بازیکن: اولین نقطه معتبر از فهرست کاندیداها
func get_spawn_position() -> Vector3:
	var candidates := [
		Vector2(14.0, -12.0), Vector2(10.0, -18.0), Vector2(20.0, 4.0),
		Vector2(-18.0, -14.0), Vector2(6.0, -26.0), Vector2(-24.0, -8.0),
	]
	for c in candidates:
		var x: float = c.x
		var z: float = c.y
		var l := sqrt(x * x + z * z)
		var r := l / _edge_radius(atan2(z, x))
		if r >= 0.9 or r <= 0.05:
			continue
		if cfg.basin and Vector2(x - basin_center.x, z - basin_center.y).length() < basin_radius + 1.0:
			continue
		var h := _height_world(x, z, r)
		if h < water_level + 0.6:
			continue
		if slope_at(x, z) > 0.45:
			continue
		return Vector3(x, h, z)
	return Vector3(0.0, float(cfg.base_height) + 3.0, 0.0)


## انتخاب نقاط پراکنده برای کریستال‌ها (با حداقل فاصله از هم)
func pick_gem_spots(count: int, rng: RandomNumberGenerator) -> Array:
	var out := []
	var guard := 0
	while out.size() < count and guard < 1500:
		guard += 1
		var a := rng.randf_range(0.0, TAU)
		var rr := rng.randf_range(0.18, 0.8)
		var p := surface_point(rr, a)
		if cfg.basin and Vector2(p.x - basin_center.x, p.z - basin_center.y).length() < basin_radius + 1.5:
			continue
		if p.y < water_level + 0.7:
			continue
		if slope_at(p.x, p.z) > 0.45:
			continue
		var ok := true
		for s in out:
			if Vector2(s.x - p.x, s.z - p.z).length() < 7.5:
				ok = false
				break
		if ok:
			out.append(p)
	return out


# ───────────────────────── ساخت مش ─────────────────────────

func _build() -> void:
	var top_mi := MeshInstance3D.new()
	top_mi.name = "IslandTop"
	top_mi.mesh = _build_top()
	top_mi.material_override = _make_grass_material()
	add_child(top_mi)

	var cliff_mi := MeshInstance3D.new()
	cliff_mi.name = "IslandCliff"
	cliff_mi.mesh = _build_cliff()
	cliff_mi.material_override = _make_rock_material()
	add_child(cliff_mi)

	if cfg.collision:
		top_mi.create_trimesh_collision()


func _build_top() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := int(cfg.rings)
	var segs := int(cfg.segments)
	for ring in rings:
		var r0 := float(ring) / float(rings)
		var r1 := float(ring + 1) / float(rings)
		for seg in segs:
			var a0 := float(seg) / float(segs) * TAU
			var a1 := float(seg + 1) / float(segs) * TAU
			var s00 := _top_point(r0, a0)
			var s01 := _top_point(r0, a1)
			var s10 := _top_point(r1, a0)
			var s11 := _top_point(r1, a1)
			if ring == 0:
				# حلقه مرکزی: فقط یک مثلث (دو گوشه مرکزی یکسان‌اند)
				_add_tri(st, s00, s11, s10)
			else:
				_add_tri(st, s00, s01, s11)
				_add_tri(st, s00, s11, s10)
	st.generate_normals()
	return st.commit()


func _top_point(r: float, angle: float) -> Dictionary:
	var er := _edge_radius(angle)
	var x := cos(angle) * r * er
	var z := sin(angle) * r * er
	var h := _height_world(x, z, r)
	return {
		"pos": Vector3(x, h, z),
		"color": _grass_color(x, z, r),
		"uv": Vector2(x, z) * 0.05,
	}


func _grass_color(x: float, z: float, r: float) -> Color:
	var n := noise.get_noise_2d(x * 0.13 + 9.0, z * 0.13 - 4.0) * 0.5 + 0.5
	var c := Color(0.29, 0.54, 0.21).lerp(Color(0.47, 0.69, 0.27), n)
	# لبه‌های جزیره شنی می‌شوند
	var rim := smoothstep(0.8, 0.98, r)
	c = c.lerp(Color(0.74, 0.66, 0.44), rim * 0.85)
	# شیب‌های تند سنگی می‌شوند
	var slope := slope_at(x, z)
	c = c.lerp(Color(0.5, 0.43, 0.34), smoothstep(0.5, 0.9, slope))
	# اطراف آب چمن تیره‌تر است
	if cfg.basin:
		var d := Vector2(x - basin_center.x, z - basin_center.y).length()
		var w := exp(-(d * d) / (2.0 * 9.0 * 9.0))
		c = c.lerp(Color(0.2, 0.42, 0.22), w * 0.45)
	return c


func _build_cliff() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := int(cfg.segments)
	var side_rings := int(cfg.side_rings)
	var depth := float(cfg.depth)

	for k in side_rings:
		var t0 := float(k) / float(side_rings)
		var t1 := float(k + 1) / float(side_rings)
		var y0 := -depth * (t0 * t0 * 0.55 + t0 * 0.45)
		var y1 := -depth * (t1 * t1 * 0.55 + t1 * 0.45)
		var rs0 := 1.0 - pow(t0, 1.25) * 0.84
		var rs1 := 1.0 - pow(t1, 1.25) * 0.84
		for seg in segs:
			var a0 := float(seg) / float(segs) * TAU
			var a1 := float(seg + 1) / float(segs) * TAU
			var p00 := _cliff_point(a0, y0, rs0, t0)
			var p01 := _cliff_point(a1, y0, rs0, t0)
			var p10 := _cliff_point(a0, y1, rs1, t1)
			var p11 := _cliff_point(a1, y1, rs1, t1)
			_add_tri(st, p00, p01, p10)
			_add_tri(st, p01, p11, p10)

	# کف صخره‌ای
	var last_t := 1.0
	var last_y := -depth
	var last_rs := 1.0 - 0.84
	var cpos := Vector3(0.0, last_y - 2.5, 0.0)
	var center := {
		"pos": cpos,
		"color": _rock_color(cpos, last_t),
		"uv": Vector2(cpos.x, cpos.z) * 0.06,
	}
	for seg in segs:
		var a0 := float(seg) / float(segs) * TAU
		var a1 := float(seg + 1) / float(segs) * TAU
		var p0 := _cliff_point(a0, last_y, last_rs, last_t)
		var p1 := _cliff_point(a1, last_y, last_rs, last_t)
		_add_tri(st, p0, p1, center)

	st.generate_normals()
	return st.commit()


func _cliff_point(angle: float, y: float, rs: float, t: float) -> Dictionary:
	var er := _edge_radius(angle)
	var bump := 0.0
	if t > 0.0:
		# نویز پیوسته روی دایره تا درزی در زاویه صفر ایجاد نشود
		var na := noise.get_noise_2d(cos(angle) * 2.2 + 50.0, sin(angle) * 2.2)
		var nb := noise.get_noise_2d(cos(angle) * 5.0, sin(angle) * 5.0 + t * 4.0)
		bump = (na * 1.5 + nb * 0.7) * t
	var rad := er * rs + bump
	var x := cos(angle) * rad
	var z := sin(angle) * rad
	var pos := Vector3(x, y, z)
	return {
		"pos": pos,
		"color": _rock_color(pos, t),
		"uv": Vector2(angle * er * 0.08, y * 0.08),
	}


func _rock_color(pos: Vector3, t: float) -> Color:
	var strat := sin(pos.y * 0.85 + noise.get_noise_2d(pos.x * 0.18, pos.z * 0.18) * 3.5) * 0.5 + 0.5
	var c := Color(0.44, 0.35, 0.27).lerp(Color(0.6, 0.51, 0.39), strat)
	c = c.lerp(Color(0.27, 0.22, 0.19), clampf(t, 0.0, 1.0) * 0.7)
	# خزه در بالای صخره
	c = c.lerp(Color(0.3, 0.48, 0.23), smoothstep(0.1, 0.0, t) * 0.55)
	return c


func _add_tri(st: SurfaceTool, a: Dictionary, b: Dictionary, c: Dictionary) -> void:
	for p in [a, b, c]:
		st.set_color(p.color)
		st.set_uv(p.uv)
		st.add_vertex(p.pos)


func _make_grass_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = ProcTex.grass()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.metallic = 0.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	return m


func _make_rock_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = ProcTex.rock()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.metallic = 0.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	return m
