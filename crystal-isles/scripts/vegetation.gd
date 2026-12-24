class_name Vegetation
extends Node3D
## گیاهان جزیره: درختان کاج و گرد، سنگ‌ها، علف‌ها و گل‌ها.
## همه با ادغام مدل‌های اولیه به چند MeshInstance واحد ساخته می‌شوند.

var island: Island


func _init(isl: Island) -> void:
	island = isl


func _ready() -> void:
	_build()


func _build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(island.cfg.seed) * 37 + 13
	var area_scale := pow(float(island.cfg.radius) / 42.0, 2.0)

	var tree_count := maxi(1, int(46.0 * area_scale))
	var rock_count := maxi(1, int(28.0 * area_scale))
	var tuft_count := maxi(3, int(340.0 * area_scale))
	var flower_count := maxi(2, int(48.0 * area_scale))

	# درختان + گل‌ها (بدون بافت، فقط رنگ رأس)
	var plain_parts := []
	var tree_spots := _pick_spots(rng, tree_count, 0.26, 0.8, 5.5, 0.42)
	for p in tree_spots:
		if rng.randf() < 0.62:
			plain_parts.append_array(_pine_parts(p, rng))
		else:
			plain_parts.append_array(_round_tree_parts(p, rng))

	var flower_spots := _pick_spots(rng, flower_count, 0.14, 0.82, 1.6, 0.5)
	for p in flower_spots:
		plain_parts.append_array(_flower_parts(p, rng))

	if plain_parts.size() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "Flora"
		mi.mesh = MeshMerger.merge(plain_parts)
		mi.material_override = _plain_material()
		add_child(mi)

	# سنگ‌ها
	var rock_parts := []
	var rock_spots := _pick_spots(rng, rock_count, 0.1, 0.86, 3.0, 0.75)
	for p in rock_spots:
		rock_parts.append(_rock_part(p, rng))
	if rock_parts.size() > 0:
		var mi2 := MeshInstance3D.new()
		mi2.name = "Rocks"
		mi2.mesh = MeshMerger.merge(rock_parts)
		mi2.material_override = _rock_material()
		add_child(mi2)

	# علف‌ها (دو‌طرفه با بافت شفاف)
	var tuft_spots := _pick_spots(rng, tuft_count, 0.08, 0.88, 0.45, 0.55)
	if tuft_spots.size() > 0:
		var mi3 := MeshInstance3D.new()
		mi3.name = "Tufts"
		mi3.mesh = _tufts_mesh(tuft_spots, rng)
		mi3.material_override = _tuft_material()
		add_child(mi3)


## انتخاب نقاط معتبر روی سطح با رعایت شیب، آب، حوضه و حداقل فاصله
func _pick_spots(rng: RandomNumberGenerator, count: int, r_min: float, r_max: float, gap: float, max_slope: float) -> Array:
	var out := []
	var attempts := 0
	var max_attempts := count * 60 + 200
	while out.size() < count and attempts < max_attempts:
		attempts += 1
		var a := rng.randf_range(0.0, TAU)
		var rr := rng.randf_range(r_min, r_max)
		var p := island.surface_point(rr, a)
		if island.cfg.basin and Vector2(p.x - island.basin_center.x, p.z - island.basin_center.y).length() < island.basin_radius + 1.0:
			continue
		if p.y < island.water_level + 0.5:
			continue
		if island.slope_at(p.x, p.z) > max_slope:
			continue
		var ok := true
		for s in out:
			if Vector2(s.x - p.x, s.z - p.z).length() < gap:
				ok = false
				break
		if ok:
			out.append(p)
	return out


# ───────────────────────── مدل‌سازی اشیاء ─────────────────────────

func _pine_parts(base: Vector3, rng: RandomNumberGenerator) -> Array:
	var s := rng.randf_range(0.8, 1.4)
	var yaw := rng.randf_range(0.0, TAU)
	var root := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), base + Vector3(0, -0.1, 0))
	var parts := []

	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.13
	trunk.bottom_radius = 0.24
	trunk.height = 1.6
	trunk.radial_segments = 6
	parts.append({
		"mesh": trunk,
		"transform": root * Transform3D(Basis.IDENTITY, Vector3(0, 0.8, 0)),
		"color": Color(0.4, 0.29, 0.19),
	})

	var greens := [Color(0.16, 0.44, 0.24), Color(0.2, 0.51, 0.27), Color(0.24, 0.58, 0.3)]
	var radii := [1.15, 0.88, 0.6]
	var heights := [1.5, 1.3, 1.15]
	var ys := [1.7, 2.55, 3.3]
	for i in 3:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = radii[i]
		cone.height = heights[i]
		cone.radial_segments = 7
		parts.append({
			"mesh": cone,
			"transform": root * Transform3D(Basis.IDENTITY, Vector3(0, ys[i], 0)),
			"color": greens[i],
		})
	return parts


func _round_tree_parts(base: Vector3, rng: RandomNumberGenerator) -> Array:
	var s := rng.randf_range(0.85, 1.3)
	var yaw := rng.randf_range(0.0, TAU)
	var root := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), base + Vector3(0, -0.1, 0))
	var parts := []

	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.16
	trunk.bottom_radius = 0.26
	trunk.height = 1.7
	trunk.radial_segments = 6
	parts.append({
		"mesh": trunk,
		"transform": root * Transform3D(Basis.IDENTITY, Vector3(0, 0.85, 0)),
		"color": Color(0.42, 0.31, 0.2),
	})

	var blobs := [
		[Vector3(0, 2.1, 0), 1.0, Color(0.23, 0.52, 0.22)],
		[Vector3(0.7, 1.85, 0.2), 0.66, Color(0.28, 0.58, 0.25)],
		[Vector3(-0.6, 1.9, -0.3), 0.6, Color(0.2, 0.47, 0.2)],
		[Vector3(0.1, 2.7, -0.2), 0.55, Color(0.33, 0.64, 0.29)],
	]
	for b in blobs:
		var sph := SphereMesh.new()
		sph.radius = b[1]
		sph.height = b[1] * 2.0
		sph.radial_segments = 8
		sph.rings = 5
		parts.append({
			"mesh": sph,
			"transform": root * Transform3D(Basis.IDENTITY, b[0]),
			"color": b[2],
		})
	return parts


func _flower_parts(base: Vector3, rng: RandomNumberGenerator) -> Array:
	var petal_colors := [
		Color(0.95, 0.4, 0.5), Color(0.98, 0.9, 0.35),
		Color(0.93, 0.93, 0.97), Color(0.72, 0.5, 0.95),
	]
	var pc: Color = petal_colors[rng.randi_range(0, petal_colors.size() - 1)]
	var s := rng.randf_range(0.7, 1.25)
	var root := Transform3D(Basis().scaled(Vector3(s, s, s)), base + Vector3(0, 0.02, 0))
	var parts := []

	var stem := CylinderMesh.new()
	stem.top_radius = 0.02
	stem.bottom_radius = 0.03
	stem.height = 0.34
	stem.radial_segments = 5
	parts.append({
		"mesh": stem,
		"transform": root * Transform3D(Basis.IDENTITY, Vector3(0, 0.17, 0)),
		"color": Color(0.25, 0.45, 0.18),
	})

	for i in 5:
		var ang := float(i) / 5.0 * TAU
		var petal := SphereMesh.new()
		petal.radius = 0.1
		petal.height = 0.2
		petal.radial_segments = 6
		petal.rings = 4
		var off := Vector3(cos(ang) * 0.11, 0.36, sin(ang) * 0.11)
		var tr := root * Transform3D(Basis(Vector3.UP, ang).scaled(Vector3(1.0, 0.45, 1.5)), off)
		parts.append({"mesh": petal, "transform": tr, "color": pc})

	var center := SphereMesh.new()
	center.radius = 0.07
	center.height = 0.14
	center.radial_segments = 6
	center.rings = 4
	parts.append({
		"mesh": center,
		"transform": root * Transform3D(Basis.IDENTITY, Vector3(0, 0.38, 0)),
		"color": Color(1.0, 0.85, 0.25),
	})
	return parts


func _rock_part(base: Vector3, rng: RandomNumberGenerator) -> Dictionary:
	var radius := rng.randf_range(0.45, 1.5)
	var sph := SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.0
	sph.radial_segments = 7
	sph.rings = 4
	var arrays := sph.get_mesh_arrays()
	var flat := MeshMerger.flat_from_arrays(arrays, Color.WHITE, radius * 0.24, rng)
	var tr := Transform3D(
		Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(
			Vector3(rng.randf_range(0.8, 1.3), rng.randf_range(0.55, 0.9), rng.randf_range(0.8, 1.3))
		),
		base + Vector3(0, -radius * 0.3, 0)
	)
	return {"mesh": flat, "transform": tr, "color": Color(0.92, 0.9, 0.86)}


# ───────────────────────── علف‌ها ─────────────────────────

func _tufts_mesh(spot: Array, rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in spot:
		var s := rng.randf_range(0.7, 1.5)
		var yaw := rng.randf_range(0.0, TAU)
		for q in 2:
			_add_tuft_quad(st, p, yaw + float(q) * PI * 0.5, s)
	st.generate_normals()
	return st.commit()


func _add_tuft_quad(st: SurfaceTool, base: Vector3, ang: float, s: float) -> void:
	var w := 0.4 * s
	var h := 0.62 * s
	var dir := Vector3(cos(ang), 0, sin(ang))
	var c0 := base + Vector3(0, 0.02, 0)
	var a := c0 - dir * w
	var b := c0 + dir * w
	var c := b + Vector3(0, h, 0)
	var d := a + Vector3(0, h, 0)
	var col_b := Color(0.15, 0.35, 0.13)
	var col_t := Color(0.48, 0.75, 0.3)
	# جلو
	_add_uv_tri(st, a, b, c, col_b, col_b, col_t, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0))
	_add_uv_tri(st, a, c, d, col_b, col_t, col_t, Vector2(0, 1), Vector2(1, 0), Vector2(0, 0))
	# پشت (برای نوردهی درست از دو طرف)
	_add_uv_tri(st, a, c, b, col_b, col_t, col_b, Vector2(0, 1), Vector2(1, 0), Vector2(1, 1))
	_add_uv_tri(st, a, d, c, col_b, col_t, col_t, Vector2(0, 1), Vector2(0, 0), Vector2(1, 0))


func _add_uv_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	st.set_color(ca)
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_color(cb)
	st.set_uv(ub)
	st.add_vertex(b)
	st.set_color(cc)
	st.set_uv(uc)
	st.add_vertex(c)


# ───────────────────────── مواد ─────────────────────────

func _plain_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.95
	m.metallic = 0.0
	return m


func _rock_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = ProcTex.rock()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	return m


func _tuft_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = ProcTex.blades()
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.4
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	return m
