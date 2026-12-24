class_name SkyCycle
extends Node3D
## چرخه شب و روز: آسمان پروسیجرال، خورشید/ماه، مه و ستاره‌ها — همه با کد.

const DAY_LENGTH := 260.0

var time_of_day := 0.30  # ۰ بامداد · ۰٫۲۵ سحر · ۰٫۵ ظهر · ۰٫۷۵ غروب
var day_amount := 1.0

var sun: DirectionalLight3D
var world_env: WorldEnvironment
var env: Environment
var sky_mat: ProceduralSkyMaterial
var stars: MeshInstance3D
var stars_mat: StandardMaterial3D


func _ready() -> void:
	_build_environment()
	_build_sun()
	_build_stars()
	_update()


func _process(delta: float) -> void:
	time_of_day = fmod(time_of_day + delta / DAY_LENGTH, 1.0)
	_update()


func _build_environment() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.17, 0.4, 0.84)
	sky_mat.sky_horizon_color = Color(0.6, 0.77, 0.95)
	sky_mat.ground_bottom_color = Color(0.26, 0.3, 0.3)
	sky_mat.ground_horizon_color = Color(0.55, 0.62, 0.66)
	sky_mat.ground_energy_multiplier = 1.0

	var sky := Sky.new()
	sky.sky_material = sky_mat

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTED_LIGHT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.76, 0.9)
	env.fog_density = 0.0016

	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)


func _build_sun() -> void:
	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 150.0
	sun.rotation_degrees = Vector3(-60, 30, 0)
	add_child(sun)


func _build_stars() -> void:
	stars_mat = StandardMaterial3D.new()
	stars_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	stars_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	stars_mat.albedo_color = Color(1, 1, 1, 0.0)

	var rng := RandomNumberGenerator.new()
	rng.seed = 60607
	var parts := []
	for i in 240:
		var az := rng.randf_range(0.0, TAU)
		var el := rng.randf_range(0.1, 1.45)
		var pos := Vector3(cos(el) * cos(az), sin(el), cos(el) * sin(az)) * 320.0
		var box := BoxMesh.new()
		var s := rng.randf_range(0.9, 2.2)
		box.size = Vector3(s, s, s)
		parts.append({"mesh": box, "transform": Transform3D(Basis.IDENTITY, pos), "color": Color.WHITE})

	var mi := MeshInstance3D.new()
	mi.name = "Stars"
	mi.mesh = MeshMerger.merge(parts)
	mi.material_override = stars_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	stars = mi


func _update() -> void:
	var t := time_of_day
	var az := t * TAU
	var el := deg_to_rad(65.0) * sin((t - 0.25) * TAU)

	# ارتفاع واقعی خورشید (برای رنگ‌ها و میزان روز)
	day_amount = smoothstep(-0.1, 0.22, sin(el))

	# در شب نور از بالای افق می‌تابد (مانند ماه) تا جزیره از پایین روشن نشود
	var el_used := maxf(el, deg_to_rad(13.0))
	var to_sun := Vector3(cos(el_used) * cos(az), sin(el_used), cos(el_used) * sin(az))
	var d := -to_sun
	var rx := asin(clampf(d.y, -1.0, 1.0))
	var ry := atan2(-d.x, -d.z)
	sun.rotation = Vector3(rx, ry, 0.0)

	# ── رنگ آسمان ──
	var day_top := Color(0.17, 0.4, 0.84)
	var night_top := Color(0.012, 0.02, 0.07)
	var day_hor := Color(0.6, 0.77, 0.95)
	var night_hor := Color(0.05, 0.07, 0.16)
	var dusk_w := clampf(1.0 - absf(sin(el)) / 0.32, 0.0, 1.0)

	sky_mat.sky_top_color = night_top.lerp(day_top, day_amount)
	var horizon := night_hor.lerp(day_hor, day_amount)
	horizon = horizon.lerp(Color(1.0, 0.52, 0.3), dusk_w * 0.7)
	sky_mat.sky_horizon_color = horizon
	sky_mat.ground_horizon_color = horizon.lerp(Color(0.4, 0.44, 0.46), 0.4)
	sky_mat.ground_bottom_color = Color(0.03, 0.035, 0.05).lerp(Color(0.26, 0.3, 0.3), day_amount)

	# ── نور ──
	var sun_col := Color(1.0, 0.96, 0.88).lerp(Color(1.0, 0.62, 0.36), dusk_w * 0.85)
	var moon_col := Color(0.5, 0.6, 0.95)
	sun.light_color = moon_col.lerp(sun_col, day_amount)
	sun.light_energy = lerpf(0.28, 1.45, day_amount)

	# ── مه و محیط ──
	env.fog_light_color = horizon.lerp(Color(1, 1, 1), 0.15)
	env.fog_density = lerpf(0.0022, 0.0014, day_amount)
	env.ambient_light_energy = lerpf(0.45, 1.0, day_amount)

	# ── ستاره‌ها ──
	var shimmer := 0.78 + 0.22 * sin(Time.get_ticks_msec() * 0.003)
	var star_a := clampf((1.0 - day_amount) * 1.4 - 0.2, 0.0, 1.0) * shimmer
	stars_mat.albedo_color = Color(1, 1, 1, star_a)
	stars.visible = star_a > 0.03
