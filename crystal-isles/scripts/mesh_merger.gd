class_name MeshMerger
extends RefCounted
## ابزار ادغام مدل‌های اولیه (Cylinder/Sphere/Box...) به یک ArrayMesh واحد.
## همه مدل‌سازی‌های بازی با همین کلاس انجام می‌شود — بدون هیچ فایل مدلی.

## ادغام چند بخش به یک مدل واحد.
## هر بخش: { "mesh": Mesh, "transform": Transform3D (اختیاری), "color": Color (اختیاری) }
static func merge(parts: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()

	for part in parts:
		var mesh: Mesh = part["mesh"]
		var xform: Transform3D = part.get("transform", Transform3D.IDENTITY)
		var col: Color = part.get("color", Color.WHITE)
		var arrays := mesh.get_mesh_arrays()

		var src_v := PackedVector3Array()
		if arrays[Mesh.ARRAY_VERTEX] != null:
			src_v = arrays[Mesh.ARRAY_VERTEX]
		var src_n := PackedVector3Array()
		if arrays[Mesh.ARRAY_NORMAL] != null:
			src_n = arrays[Mesh.ARRAY_NORMAL]
		var src_uv := PackedVector2Array()
		if arrays[Mesh.ARRAY_TEX_UV] != null:
			src_uv = arrays[Mesh.ARRAY_TEX_UV]
		var src_i := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			src_i = arrays[Mesh.ARRAY_INDEX]

		var base := verts.size()
		# معکوس--transpose ماتریس برای نرمال‌ها تا مقیاس غیریکنواخت هم درست بماند
		var n_basis := xform.basis.inverse().transposed()
		for i in src_v.size():
			verts.append(xform * src_v[i])
			if i < src_n.size() and src_n[i].length_squared() > 0.0:
				norms.append((n_basis * src_n[i]).normalized())
			else:
				norms.append(Vector3.UP)
			if i < src_uv.size():
				uvs.append(src_uv[i])
			else:
				uvs.append(Vector2.ZERO)
			cols.append(col)

		if src_i.size() > 0:
			for i in src_i.size():
				idx.append(base + src_i[i])
		else:
			for i in src_v.size():
				idx.append(base + i)

	return _build(verts, norms, uvs, cols, idx)


## تبدیل مدل ایندکس‌شده به مدل با سطوح تیز (Flat Shading) با امکان نویز روی رأس‌ها.
## برای سنگ‌های کم‌پلی استفاده می‌شود.
static func flat_from_arrays(arrays: Array, color: Color, jitter := 0.0, rng: RandomNumberGenerator = null) -> ArrayMesh:
	var src_v := PackedVector3Array()
	if arrays[Mesh.ARRAY_VERTEX] != null:
		src_v = arrays[Mesh.ARRAY_VERTEX]
	var src_uv := PackedVector2Array()
	if arrays[Mesh.ARRAY_TEX_UV] != null:
		src_uv = arrays[Mesh.ARRAY_TEX_UV]
	var src_i := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		src_i = arrays[Mesh.ARRAY_INDEX]

	var positions := PackedVector3Array()
	positions.resize(src_v.size())
	for i in src_v.size():
		var p := src_v[i]
		if jitter > 0.0 and rng != null:
			p += Vector3(
				rng.randf_range(-jitter, jitter),
				rng.randf_range(-jitter, jitter),
				rng.randf_range(-jitter, jitter)
			)
		positions[i] = p

	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()

	var tri_count := src_i.size() / 3
	for t in tri_count:
		var ia: int = src_i[t * 3]
		var ib: int = src_i[t * 3 + 1]
		var ic: int = src_i[t * 3 + 2]
		var a: Vector3 = positions[ia]
		var b: Vector3 = positions[ib]
		var c: Vector3 = positions[ic]
		var n := (b - a).cross(c - a)
		if n.length_squared() > 0.000001:
			n = n.normalized()
		else:
			n = Vector3.UP
		for vi in [ia, ib, ic]:
			verts.append(positions[vi])
			norms.append(n)
			if vi < src_uv.size():
				uvs.append(src_uv[vi])
			else:
				uvs.append(Vector2.ZERO)
			cols.append(color)

	return _build(verts, norms, uvs, cols, PackedInt32Array())


static func _build(verts: PackedVector3Array, norms: PackedVector3Array, uvs: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	if idx.size() > 0:
		arrays[Mesh.ARRAY_INDEX] = idx
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out
