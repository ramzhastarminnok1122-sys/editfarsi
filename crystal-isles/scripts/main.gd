extends Node3D
## «جزیره‌های کریستال» — صحنه اصلی.
## تمام دنیا (جزیره‌ها، درختان، آب، آسمان، بازیکن، کریستال‌ها، UI و صداها)
## در همین اسکریپت و اسکریپت‌های هم‌پوشه‌اش با کد ساخته می‌شود.

var island: Island
var player: Player
var hud: Hud
var gems: GemField
var sky: SkyCycle

var elapsed := 0.0
var _clock_timer := 0.0
var _clouds: Array[Dictionary] = []
var _audio: Dictionary = {}


func _ready() -> void:
	_register_inputs()
	_setup_audio()

	sky = SkyCycle.new()
	sky.name = "SkyCycle"
	add_child(sky)

	# جزیره اصلی + گیاهان و آب به‌عنوان فرزند (مختصات محلی یکسان)
	island = Island.new()
	island.name = "MainIsland"
	add_child(island)
	island.add_child(Vegetation.new(island))
	island.add_child(Water.new(island))

	# جزیره‌های کوچک تزئینی در اطراف
	for cfg in _satellite_configs():
		var sat := Island.new(cfg)
		sat.name = "SatelliteIsland"
		add_child(sat)
		sat.add_child(Vegetation.new(sat))

	# بازیکن
	var spawn := island.to_global(island.get_spawn_position())
	player = Player.new(spawn)
	player.name = "Player"
	add_child(player)
	player.jumped.connect(_on_jumped)

	# کریستال‌ها (داخل جزیره تا مختصات محلی بماند)
	gems = GemField.new()
	gems.name = "GemField"
	island.add_child(gems)
	var rng := RandomNumberGenerator.new()
	rng.seed = 98765
	gems.setup(island.pick_gem_spots(12, rng), player)
	gems.collected.connect(_on_gem_collected)
	gems.all_collected.connect(_on_all_collected)

	# رابط کاربری
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.set_crystals(0, gems.total)
	hud.set_hint_count(gems.total)
	hud.set_time(sky.time_of_day)

	_spawn_clouds()


func _satellite_configs() -> Array:
	return [
		{
			"seed": 91, "radius": 8.0, "rings": 20, "segments": 48, "side_rings": 10,
			"depth": 8.0, "base_height": 3.0, "amplitude": 2.0,
			"basin": false, "collision": false, "position": Vector3(70, 9, -34),
		},
		{
			"seed": 512, "radius": 6.5, "rings": 18, "segments": 44, "side_rings": 9,
			"depth": 6.5, "base_height": 2.6, "amplitude": 1.7,
			"basin": false, "collision": false, "position": Vector3(-62, 15, 40),
		},
		{
			"seed": 777, "radius": 10.0, "rings": 22, "segments": 52, "side_rings": 11,
			"depth": 9.5, "base_height": 3.4, "amplitude": 2.4,
			"basin": false, "collision": false, "position": Vector3(-18, 20, -84),
		},
	]


# ───────────────────────── ورودی (کد به‌جای تنظیمات پروژه) ─────────────────────────

func _register_inputs() -> void:
	_bind_key_action("move_forward", [KEY_W, KEY_UP])
	_bind_key_action("move_back", [KEY_S, KEY_DOWN])
	_bind_key_action("move_left", [KEY_A, KEY_LEFT])
	_bind_key_action("move_right", [KEY_D, KEY_RIGHT])
	_bind_key_action("jump", [KEY_SPACE])


func _bind_key_action(action: String, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.2)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


# ───────────────────────── صدا ─────────────────────────

func _setup_audio() -> void:
	for n in ["pickup", "jump", "win"]:
		var p := AudioStreamPlayer.new()
		p.name = "Sfx_" + n
		add_child(p)
		_audio[n] = p
	var pu: AudioStreamPlayer = _audio["pickup"]
	pu.stream = Sfx.pickup()
	var jp: AudioStreamPlayer = _audio["jump"]
	jp.stream = Sfx.jump()
	var wn: AudioStreamPlayer = _audio["win"]
	wn.stream = Sfx.win()


func _play_sfx(sfx_name: String) -> void:
	var p: AudioStreamPlayer = _audio.get(sfx_name)
	if p != null:
		p.play()


func _on_jumped() -> void:
	_play_sfx("jump")


func _on_gem_collected(count: int) -> void:
	hud.set_crystals(count, gems.total)
	_play_sfx("pickup")


func _on_all_collected() -> void:
	_play_sfx("win")
	hud.show_win(_format_time(elapsed))


func _format_time(sec: float) -> String:
	var total := int(sec)
	return "%d:%02d" % [total / 60, total % 60]


# ───────────────────────── ابرها ─────────────────────────

func _spawn_clouds() -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 2025
	for i in 9:
		var parts := []
		var blobs := rng.randi_range(3, 5)
		for b in blobs:
			var r := rng.randf_range(2.2, 4.6)
			var sph := SphereMesh.new()
			sph.radius = r
			sph.height = r * 2.0
			sph.radial_segments = 8
			sph.rings = 5
			var off := Vector3(rng.randf_range(-4.5, 4.5), rng.randf_range(-0.8, 0.8), rng.randf_range(-2.5, 2.5))
			var tr := Transform3D(Basis().scaled(Vector3(1.0, 0.55, 1.0)), off)
			var shade := rng.randf_range(0.85, 1.0)
			parts.append({"mesh": sph, "transform": tr, "color": Color(shade, shade, shade * 1.02)})
		var mi := MeshInstance3D.new()
		mi.name = "Cloud"
		mi.mesh = MeshMerger.merge(parts)
		mi.material_override = mat
		var angle := rng.randf_range(0.0, TAU)
		var dist := rng.randf_range(55.0, 130.0)
		mi.position = Vector3(cos(angle) * dist, rng.randf_range(7.0, 26.0), sin(angle) * dist)
		add_child(mi)
		_clouds.append({
			"node": mi,
			"speed": rng.randf_range(1.5, 4.0),
			"base_y": mi.position.y,
			"phase": rng.randf() * TAU,
		})


func _update_clouds(delta: float) -> void:
	for c in _clouds:
		var node: MeshInstance3D = c.node
		node.position.x += c.speed * delta
		if node.position.x > 165.0:
			node.position.x = -165.0
		node.position.y = c.base_y + sin(elapsed * 0.4 + c.phase) * 0.8


# ───────────────────────── حلقه اصلی ─────────────────────────

func _process(delta: float) -> void:
	elapsed += delta
	_update_clouds(delta)
	_clock_timer -= delta
	if _clock_timer <= 0.0:
		_clock_timer = 0.35
		if hud != null and sky != null:
			hud.set_time(sky.time_of_day)
		if hud != null and gems != null:
			hud.set_nearest(gems.nearest_distance())


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.physical_keycode == KEY_R:
			get_tree().reload_current_scene()
		elif key.physical_keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
