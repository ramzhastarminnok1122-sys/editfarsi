class_name Water
extends Node3D
## استخر جزیره — مِش دایره‌ای با SurfaceTool و شیدر موج‌دار.

const WATER_SHADER := preload("res://shaders/water.gdshader")

var island: Island


func _init(isl: Island) -> void:
	island = isl


func _ready() -> void:
	if not island.cfg.basin:
		return
	position = Vector3(island.basin_center.x, island.water_level, island.basin_center.y)

	var radius: float = island.basin_radius + 3.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 8
	var segs := 56
	for ring in rings:
		var r0 := float(ring) / float(rings) * radius
		var r1 := float(ring + 1) / float(rings) * radius
		for seg in segs:
			var a0 := float(seg) / float(segs) * TAU
			var a1 := float(seg + 1) / float(segs) * TAU
			var s00 := Vector3(cos(a0) * r0, 0.0, sin(a0) * r0)
			var s01 := Vector3(cos(a1) * r0, 0.0, sin(a1) * r0)
			var s10 := Vector3(cos(a0) * r1, 0.0, sin(a0) * r1)
			var s11 := Vector3(cos(a1) * r1, 0.0, sin(a1) * r1)
			if ring == 0:
				_add_tri(st, s00, s11, s10)
			else:
				_add_tri(st, s00, s01, s11)
				_add_tri(st, s00, s11, s10)
	st.generate_normals()

	var mi := MeshInstance3D.new()
	mi.name = "Water"
	mi.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = WATER_SHADER
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_uv(Vector2(a.x, a.z) * 0.06)
	st.add_vertex(a)
	st.set_uv(Vector2(b.x, b.z) * 0.06)
	st.add_vertex(b)
	st.set_uv(Vector2(c.x, c.z) * 0.06)
	st.add_vertex(c)
