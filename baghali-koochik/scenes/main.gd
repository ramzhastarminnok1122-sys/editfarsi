extends Control
## صفحه اصلی «بقالی کوچیک» — چیدمان روبه‌رو:
## چپ: قفسه‌های چندطبقه با خانه‌های قابل کلیک · وسط: پیشخوان صندوق + صندوقدار
## راست: درِ ورود با صف مشتری‌ها · بالا: HUD پول/سطح · پایین: دکمه‌های فروشگاه و ارتقا

const ShopPanelScene := preload("res://scenes/shop_panel.tscn")

const SHELF_POS := Vector2(37, 114)
const SLOT_SIZE := Vector2i(68, 60)
const SLOT_COLS := 4
const QUEUE_FRONT_X := 925.0
const QUEUE_GAP := 48.0
const QUEUE_Y := 600.0
const DOOR_SPAWN := Vector2(1205, 600)
const DOOR_EXIT := Vector2(1272, 600)

var _sfx_player: AudioStreamPlayer
var _shop_panel: ShopPanel
var _toast_tween: Tween

var _money_label: Label
var _level_label: Label
var _served_label: Label
var _auto_btn: Button
var _sound_btn: Button
var _pending_label: Label
var _toast_label: Label
var _cashier: TextureRect

var _grid: GridContainer
var _slots: Array[Dictionary] = []
var _customers: Array = []
var _spawn_timer := 2.5
var _elapsed := 0.0
var _warned_empty := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout_direction = Control.LAYOUT_DIRECTION_RTL
	_setup_fonts()

	# ——— پس‌زمینه (دیوار، کف، بدنه قفسه) در _draw کشیده می‌شود ———
	_build_counter_area()
	_build_door_area()
	_build_shelf()
	_build_hud()
	_build_bottom_bar()

	_sfx_player = AudioStreamPlayer.new()
	add_child(_sfx_player)

	var layer := Control.new()
	layer.name = "CustomersLayer"
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)

	# اتصال سیگنال‌ها
	GameState.money_changed.connect(_on_money_changed)
	GameState.level_changed.connect(_on_level_changed)
	GameState.shelf_changed.connect(_refresh_slots)
	GameState.shelf_changed.connect(_on_shelf_changed)
	GameState.pending_changed.connect(_on_pending_changed)
	GameState.served_changed.connect(_on_served_changed)
	GameState.toast.connect(show_toast)

	# پنل فروشگاه (آخرین فرزند تا روی همه بیفتد)
	_shop_panel = ShopPanelScene.instantiate()
	_shop_panel.visible = false
	add_child(_shop_panel)

	_refresh_slots()
	_update_money()
	_update_level()
	_update_pending()
	_update_served()
	_update_auto_btn()
	_update_sound_btn()

	# پیام خوش‌آمد یا درآمد آفلاین
	if GameState.new_game:
		show_toast("خوش اومدی! از فروشگاه جنس بخر تا مشتری‌ها بیان")
	elif not GameState.offline_info.is_empty():
		show_toast("وقتی نبودی %s تومان دراومد!" % FaNum.fa_money(int(GameState.offline_info.amount)))


func _setup_fonts() -> void:
	var path := "res://assets/fonts/Vazirmatn-Regular.ttf"
	if ResourceLoader.exists(path):
		var f: Font = load(path)
		ThemeDB.fallback_font = f
		ThemeDB.fallback_font_size = 18


func _draw() -> void:
	# دیوار و کف
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.96, 0.91, 0.82))
	draw_rect(Rect2(0, 520, 1280, 200), Color(0.75, 0.59, 0.43))
	for x in range(40, 1280, 88):
		draw_line(Vector2(x, 522), Vector2(x, 720), Color(0.66, 0.5, 0.36), 2.0)
	draw_rect(Rect2(0, 512, 1280, 10), Color(0.62, 0.48, 0.35))
	# تابلوی پشت صندوقدار
	draw_rect(Rect2(470, 330, 320, 46), Color(0.24, 0.42, 0.3))
	# بدنه قفسه (سمت چپ)
	draw_rect(Rect2(24, 96, 316, 560), Color(0.44, 0.32, 0.22))
	draw_rect(Rect2(30, 102, 304, 548), Color(0.53, 0.4, 0.29))
	for r in range(9):
		var y := 110.0 + r * 66.0
		draw_rect(Rect2(34, y, 296, 4), Color(0.4, 0.3, 0.21))


# ───────────────────────── پیشخوان صندوق (وسط) ─────────────────────────

func _build_counter_area() -> void:
	# صندوقدار (پشت پیشخوان — اول اضافه شود تا پشت پیشخوان بماند)
	_cashier = TextureRect.new()
	_cashier.texture = AssetLoader.load_texture_or_placeholder(
		"res://assets/characters/cashier_idle.png", Color(0.3, 0.58, 0.85), Vector2i(60, 90)
	)
	_cashier.position = Vector2(560, 395)
	_cashier.size = Vector2(60, 90)
	_cashier.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_cashier.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(_cashier)

	# خود پیشخوان
	var counter := TextureRect.new()
	counter.texture = AssetLoader.load_texture_or_placeholder(
		"res://assets/props/cash_counter.png", Color(0.6, 0.43, 0.29), Vector2i(470, 140)
	)
	counter.position = Vector2(420, 470)
	counter.size = Vector2(470, 140)
	counter.stretch_mode = TextureRect.STRETCH_SCALE
	counter.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(counter)

	# دستگاه کارتخوان/صندوق روی پیشخوان
	var register := TextureRect.new()
	register.texture = AssetLoader.load_texture_or_placeholder(
		"res://assets/props/register.png", Color(0.33, 0.36, 0.4), Vector2i(100, 60)
	)
	register.position = Vector2(670, 410)
	register.size = Vector2(100, 60)
	register.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	register.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(register)

	# مبلغ داخل صندوق
	_pending_label = Label.new()
	_pending_label.layout_direction = Control.LAYOUT_DIRECTION_RTL
	_pending_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pending_label.position = Vector2(620, 366)
	_pending_label.size = Vector2(250, 34)
	_pending_label.add_theme_font_size_override("font_size", 19)
	_pending_label.add_theme_color_override("font_color", Color(1, 0.85, 0.35))
	_pending_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	_pending_label.add_theme_constant_override("shadow_offset_y", 2)
	add_child(_pending_label)

	# برچسب «صندوق» روی پیشخوان
	var cash_label := Label.new()
	cash_label.layout_direction = Control.LAYOUT_DIRECTION_RTL
	cash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cash_label.position = Vector2(445, 495)
	cash_label.size = Vector2(130, 40)
	cash_label.text = "صندوق"
	cash_label.add_theme_font_size_override("font_size", 24)
	cash_label.add_theme_color_override("font_color", Color(1, 1, 0.95))
	cash_label.add_theme_color_override("font_shadow_color", Color(0.2, 0.12, 0.05, 0.9))
	cash_label.add_theme_constant_override("shadow_offset_y", 2)
	add_child(cash_label)

	# دکمه جمع کردن پول
	var collect := Button.new()
	collect.text = "جمع کردن پول"
	collect.position = Vector2(605, 545)
	collect.size = Vector2(170, 40)
	_style_button(collect, Color(0.2, 0.62, 0.35), 17)
	collect.pressed.connect(_on_collect_pressed)
	add_child(collect)

	# متن تابلوی بالای صندوقدار
	var board_text := Label.new()
	board_text.layout_direction = Control.LAYOUT_DIRECTION_RTL
	board_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	board_text.position = Vector2(475, 336)
	board_text.size = Vector2(310, 34)
	board_text.text = "آبمیوه تازه · کیفیت تضمینی"
	board_text.add_theme_font_size_override("font_size", 19)
	board_text.add_theme_color_override("font_color", Color(0.98, 0.96, 0.88))
	add_child(board_text)


# ───────────────────────── درِ ورود (راست) ─────────────────────────

func _build_door_area() -> void:
	var frame := TextureRect.new()
	frame.texture = AssetLoader.load_texture_or_placeholder(
		"res://assets/props/door_en.png", Color(0.52, 0.36, 0.24), Vector2i(130, 470)
	)
	frame.position = Vector2(1140, 150)
	frame.size = Vector2(130, 470)
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(frame)

	# دهانه تاریک داخل
	var opening := ColorRect.new()
	opening.color = Color(0.2, 0.15, 0.12)
	opening.position = Vector2(1150, 200)
	opening.size = Vector2(60, 410)
	add_child(opening)

	# لنگه در نیمه‌باز
	var leaf := ColorRect.new()
	leaf.color = Color(0.64, 0.47, 0.31)
	leaf.position = Vector2(1214, 158)
	leaf.size = Vector2(48, 454)
	add_child(leaf)

	var sign := Label.new()
	sign.layout_direction = Control.LAYOUT_DIRECTION_RTL
	sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sign.position = Vector2(1150, 162)
	sign.size = Vector2(110, 32)
	sign.text = "ورود"
	sign.add_theme_font_size_override("font_size", 21)
	sign.add_theme_color_override("font_color", Color(1, 1, 1))
	sign.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	sign.add_theme_constant_override("shadow_offset_y", 2)
	add_child(sign)


# ───────────────────────── قفسه (چپ) ─────────────────────────

func _build_shelf() -> void:
	_grid = GridContainer.new()
	_grid.columns = SLOT_COLS
	_grid.position = SHELF_POS
	_grid.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_grid)

	for i in GameState.MAX_SLOTS:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(SLOT_SIZE)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_filter = Control.MOUSE_FILTER_STOP

		var icon := TextureRect.new()
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.position = Vector2(12, 4)
		icon.size = Vector2(44, 44)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(icon)

		var count := Label.new()
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.position = Vector2(4, 42)
		count.size = Vector2(60, 16)
		count.add_theme_font_size_override("font_size", 13)
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(count)

		var idx := i
		btn.pressed.connect(_on_slot_pressed.bind(idx))
		_grid.add_child(btn)
		_slots.append({"btn": btn, "icon": icon, "count": count})


func _refresh_slots() -> void:
	for i in _slots.size():
		var w := _slots[i]
		var btn: Button = w.btn
		var icon: TextureRect = w.icon
		var count: Label = w.count
		if not GameState.is_slot_available(i):
			btn.visible = true
			btn.disabled = false
			btn.tooltip_text = "با ارتقا به سطح %s باز می‌شه" % FaNum.fa(_slot_unlock_level(i))
			btn.add_theme_stylebox_override("normal", _slot_style(Color(0.24, 0.19, 0.15), Color(0.33, 0.27, 0.21)))
			btn.add_theme_stylebox_override("hover", _slot_style(Color(0.3, 0.24, 0.19), Color(0.4, 0.33, 0.26)))
			btn.add_theme_stylebox_override("pressed", _slot_style(Color(0.2, 0.16, 0.13), Color(0.33, 0.27, 0.21)))
			icon.visible = false
			count.visible = true
			count.text = "قفل"
			count.add_theme_color_override("font_color", Color(0.62, 0.55, 0.48))
			count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			count.position = Vector2(4, 44)
			count.size = Vector2(60, 14)
			continue

		var s = GameState.shelf[i]
		if s == null:
			btn.tooltip_text = "خالی — کلیک کن تا پر شه"
			btn.add_theme_stylebox_override("normal", _slot_style(Color(0.42, 0.32, 0.23), Color(0.56, 0.45, 0.33)))
			btn.add_theme_stylebox_override("hover", _slot_style(Color(0.5, 0.39, 0.29), Color(0.66, 0.55, 0.41)))
			btn.add_theme_stylebox_override("pressed", _slot_style(Color(0.36, 0.27, 0.19), Color(0.56, 0.45, 0.33)))
			icon.visible = false
			count.visible = false
		else:
			var p := GameData.product(s.product)
			btn.tooltip_text = "%s — برای شارژ کلیک کن" % p.name
			btn.add_theme_stylebox_override("normal", _slot_style(Color(0.97, 0.94, 0.86), Color(0.72, 0.62, 0.48)))
			btn.add_theme_stylebox_override("hover", _slot_style(Color(1.0, 0.98, 0.92), Color(0.6, 0.5, 0.36)))
			btn.add_theme_stylebox_override("pressed", _slot_style(Color(0.9, 0.86, 0.76), Color(0.72, 0.62, 0.48)))
			icon.visible = true
			icon.texture = AssetLoader.load_texture_or_placeholder(p.icon, p.color, Vector2i(44, 44))
			count.visible = true
			count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			count.position = Vector2(4, 42)
			count.size = Vector2(60, 16)
			count.text = FaNum.fa(int(s.count))
			var low := int(s.count) <= 1
			count.add_theme_color_override("font_color", Color(0.85, 0.25, 0.2) if low else Color(0.25, 0.2, 0.15))


func _slot_unlock_level(i: int) -> int:
	for lv in range(1, 11):
		if int(GameData.tier(lv).slots) > i:
			return lv
	return 10


func _on_slot_pressed(i: int) -> void:
	if not GameState.is_slot_available(i):
		GameState.toast.emit("این خانه با ارتقا به سطح %s باز می‌شه" % FaNum.fa(_slot_unlock_level(i)))
		return
	var s = GameState.shelf[i]
	if s != null:
		if GameState.buy_stock(s.product):
			_play_sfx("click")
	else:
		# خانه خالی: پر کردن با ارزون‌ترین جنس باز
		var pid := GameData.cheapest_unlocked(GameState.level)
		if pid == "":
			GameState.toast.emit("از فروشگاه یک محصول جدید باز کن")
		elif GameState.buy_stock(pid):
			_play_sfx("click")


# ───────────────────────── نوار بالا (HUD) ─────────────────────────

func _build_hud() -> void:
	var bar := ColorRect.new()
	bar.color = Color(0.16, 0.12, 0.09, 0.94)
	bar.position = Vector2(0, 0)
	bar.size = Vector2(1280, 76)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)

	var title := Label.new()
	title.layout_direction = Control.LAYOUT_DIRECTION_RTL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	title.position = Vector2(24, 12)
	title.size = Vector2(320, 34)
	title.text = "بقالی کوچیک"
	title.add_theme_font_size_override("font_size", 25)
	title.add_theme_color_override("font_color", Color(1, 0.9, 0.6))
	add_child(title)

	_served_label = Label.new()
	_served_label.layout_direction = Control.LAYOUT_DIRECTION_RTL
	_served_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_served_label.position = Vector2(24, 48)
	_served_label.size = Vector2(240, 22)
	_served_label.add_theme_font_size_override("font_size", 15)
	_served_label.add_theme_color_override("font_color", Color(0.85, 0.82, 0.76))
	add_child(_served_label)

	_auto_btn = Button.new()
	_auto_btn.position = Vector2(420, 19)
	_auto_btn.size = Vector2(172, 40)
	_style_button(_auto_btn, Color(0.35, 0.42, 0.55), 15)
	_auto_btn.pressed.connect(_on_auto_pressed)
	add_child(_auto_btn)

	var invite := Button.new()
	invite.text = "مشتری بیار"
	invite.position = Vector2(600, 19)
	invite.size = Vector2(110, 40)
	_style_button(invite, Color(0.5, 0.38, 0.5), 15)
	invite.pressed.connect(_on_invite_pressed)
	add_child(invite)

	var save := Button.new()
	save.text = "ذخیره"
	save.position = Vector2(718, 19)
	save.size = Vector2(96, 40)
	_style_button(save, Color(0.36, 0.5, 0.36), 15)
	save.pressed.connect(_on_save_pressed)
	add_child(save)

	_sound_btn = Button.new()
	_sound_btn.position = Vector2(822, 19)
	_sound_btn.size = Vector2(132, 40)
	_style_button(_sound_btn, Color(0.55, 0.44, 0.3), 15)
	_sound_btn.pressed.connect(_on_sound_pressed)
	add_child(_sound_btn)

	_money_label = Label.new()
	_money_label.layout_direction = Control.LAYOUT_DIRECTION_RTL
	_money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_money_label.position = Vector2(970, 10)
	_money_label.size = Vector2(286, 36)
	_money_label.add_theme_font_size_override("font_size", 27)
	_money_label.add_theme_color_override("font_color", Color(1, 0.85, 0.35))
	add_child(_money_label)

	_level_label = Label.new()
	_level_label.layout_direction = Control.LAYOUT_DIRECTION_RTL
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_level_label.position = Vector2(940, 48)
	_level_label.size = Vector2(316, 22)
	_level_label.add_theme_font_size_override("font_size", 15)
	_level_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.88))
	add_child(_level_label)

	# پیام موقت (توست)
	_toast_label = Label.new()
	_toast_label.layout_direction = Control.LAYOUT_DIRECTION_RTL
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.position = Vector2(340, 86)
	_toast_label.size = Vector2(600, 34)
	_toast_label.add_theme_font_size_override("font_size", 18)
	_toast_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_toast_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_toast_label.add_theme_constant_override("shadow_offset_x", 1)
	_toast_label.add_theme_constant_override("shadow_offset_y", 2)
	_toast_label.visible = false
	add_child(_toast_label)


# ───────────────────────── نوار پایین ─────────────────────────

func _build_bottom_bar() -> void:
	var bar := ColorRect.new()
	bar.color = Color(0.16, 0.12, 0.09, 0.9)
	bar.position = Vector2(0, 660)
	bar.size = Vector2(1280, 60)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)

	var shop := Button.new()
	shop.text = "فروشگاه"
	shop.position = Vector2(24, 668)
	shop.size = Vector2(160, 44)
	_style_button(shop, Color(0.9, 0.5, 0.2), 18)
	shop.pressed.connect(_on_shop_pressed)
	add_child(shop)

	var upgrade := Button.new()
	upgrade.text = "ارتقا"
	upgrade.position = Vector2(196, 668)
	upgrade.size = Vector2(160, 44)
	_style_button(upgrade, Color(0.25, 0.6, 0.45), 18)
	upgrade.pressed.connect(_on_upgrade_pressed)
	add_child(upgrade)

	var hint := Label.new()
	hint.layout_direction = Control.LAYOUT_DIRECTION_RTL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.position = Vector2(640, 678)
	hint.size = Vector2(616, 26)
	hint.text = "روی خانه‌های قفسه کلیک کن تا شارژ بشن — پول صندوق رو جمع کن!"
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color(0.8, 0.78, 0.72))
	add_child(hint)


# ───────────────────────── به‌روزرسانی HUD ─────────────────────────

func _on_money_changed(_m: int) -> void:
	_update_money()


func _update_money() -> void:
	_money_label.text = "%s تومان" % FaNum.fa_money(GameState.money)


func _on_level_changed(_l: int) -> void:
	_update_level()
	_refresh_slots()


func _update_level() -> void:
	_level_label.text = "سطح %s — %s" % [FaNum.fa(GameState.level), GameState.tier_name()]


func _on_pending_changed(_p: int) -> void:
	_update_pending()


func _update_pending() -> void:
	_pending_label.text = "صندوق: %s تومان" % FaNum.fa_money(GameState.pending)


func _on_served_changed(_s: int) -> void:
	_update_served()


func _on_shelf_changed() -> void:
	# اجازه هشدار «جنس نداری» دوباره صادر بشه وقتی قفسه عوض می‌شود
	_warned_empty = false


func _update_served() -> void:
	_served_label.text = "مشتری‌ها: %s" % FaNum.fa(GameState.served)


func _on_auto_pressed() -> void:
	var on := GameState.toggle_auto()
	_update_auto_btn()
	_play_sfx("click")
	show_toast("مشتری خودکار: %s" % ("روشن" if on else "خاموش"))


func _update_auto_btn() -> void:
	_auto_btn.text = "مشتری خودکار: %s" % ("روشن" if GameState.auto_customers else "خاموش")


func _on_sound_pressed() -> void:
	var on := GameState.toggle_sound()
	_update_sound_btn()
	if on:
		_play_sfx("click")


func _update_sound_btn() -> void:
	_sound_btn.text = "صدا: %s" % ("روشن" if GameState.sound_on else "خاموش")


func _on_save_pressed() -> void:
	_play_sfx("click")
	GameState.save_game()


func _on_invite_pressed() -> void:
	_play_sfx("click")
	_try_spawn_customer(true)


func _on_shop_pressed() -> void:
	_play_sfx("click")
	_open_shop(0)


func _on_upgrade_pressed() -> void:
	_play_sfx("click")
	_open_shop(1)


func _on_collect_pressed() -> void:
	var got := GameState.collect_cash()
	if got > 0:
		_play_sfx("coin")
		show_toast("%s تومان جمع کردی!" % FaNum.fa_money(got))


func _open_shop(tab: int) -> void:
	_shop_panel.open_tab(tab)


# ───────────────────────── مشتری‌ها ─────────────────────────

func _process(delta: float) -> void:
	_elapsed += delta
	# تکان خوردن آرام صندوقدار
	if _cashier != null:
		_cashier.position.y = 395.0 + sin(_elapsed * 2.0) * 2.0

	if GameState.auto_customers:
		_spawn_timer -= delta
		if _spawn_timer <= 0.0:
			_spawn_timer = GameState.spawn_interval()
			_try_spawn_customer(false)


func _try_spawn_customer(manual: bool) -> void:
	if _customers.size() >= GameState.queue_cap():
		if manual:
			show_toast("صف پر است! صبر کن مشتری‌ها برن")
		return
	var wanted := GameState.random_wanted_product()
	if wanted == "" and not manual:
		return
	var hue := randf()
	var body := Color.from_hsv(hue, 0.35, 0.92)
	var c := Customer.new(wanted, body)
	c.position = DOOR_SPAWN
	c.target = _queue_pos(_customers.size())
	c.exit_point = DOOR_EXIT
	c.wants_to_pay.connect(_on_customer_wants_to_pay)
	c.exited.connect(_on_customer_exited)
	_customers.append(c)
	get_node("CustomersLayer").add_child(c)
	_reposition_queue()


func _queue_pos(i: int) -> Vector2:
	return Vector2(QUEUE_FRONT_X + i * QUEUE_GAP, QUEUE_Y)


func _reposition_queue() -> void:
	for i in _customers.size():
		var c = _customers[i]
		c.is_front = i == 0
		c.target = _queue_pos(i)


func _on_customer_wants_to_pay(c) -> void:
	var price := -1
	if c.wanted_product != "":
		price = GameState.take_product(c.wanted_product)
	if price >= 0:
		_play_sfx("coin")
		_spawn_popup(c.position + Vector2(-18, -92), price)
	else:
		if not _warned_empty:
			_warned_empty = true
			GameState.toast.emit("جنسی تو قفسه نیست! از فروشگاه بخر")
	c.finish_pay(price >= 0)


func _on_customer_exited(c) -> void:
	_customers.erase(c)
	c.queue_free()
	_reposition_queue()


func _spawn_popup(pos: Vector2, amount: int) -> void:
	var popup := Label.new()
	popup.layout_direction = Control.LAYOUT_DIRECTION_RTL
	popup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	popup.position = pos
	popup.size = Vector2(90, 28)
	popup.text = "+%s" % FaNum.fa_money(amount)
	popup.add_theme_font_size_override("font_size", 19)
	popup.add_theme_color_override("font_color", Color(1, 0.85, 0.35))
	popup.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	popup.add_theme_constant_override("shadow_offset_y", 2)
	get_node("CustomersLayer").add_child(popup)
	var tw := popup.create_tween()
	tw.set_parallel(true)
	tw.tween_property(popup, "position:y", pos.y - 36.0, 0.75)
	tw.tween_property(popup, "modulate:a", 0.0, 0.75).set_delay(0.3)
	tw.chain().tween_callback(popup.queue_free)


# ───────────────────────── توست و صدا ─────────────────────────

func show_toast(text: String) -> void:
	# توست همیشه روی همه چیز (حتی پنل فروشگاه) نمایش داده بشه
	move_child(_toast_label, get_child_count() - 1)
	_toast_label.text = text
	_toast_label.visible = true
	_toast_label.modulate.a = 1.0
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = _toast_label.create_tween()
	_toast_tween.tween_interval(2.4)
	_toast_tween.tween_property(_toast_label, "modulate:a", 0.0, 0.5)


func _play_sfx(id: String) -> void:
	if not GameState.sound_on:
		return
	_sfx_player.stream = Sfx.get_sound(id)
	_sfx_player.play()


# ───────────────────────── استایل دکمه‌ها ─────────────────────────

func _style_button(btn: Button, bg: Color, font_size: int) -> void:
	btn.add_theme_stylebox_override("normal", _btn_style(bg, 1.0))
	btn.add_theme_stylebox_override("hover", _btn_style(bg.lightened(0.12), 1.0))
	btn.add_theme_stylebox_override("pressed", _btn_style(bg.darkened(0.18), 1.0))
	btn.add_theme_stylebox_override("disabled", _btn_style(Color(0.4, 0.4, 0.4), 0.6))
	btn.add_theme_color_override("font_color", Color(1, 1, 1))
	btn.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	btn.add_theme_color_override("font_pressed_color", Color(0.95, 0.95, 0.95))
	btn.add_theme_color_override("font_disabled_color", Color(0.75, 0.75, 0.75))
	btn.add_theme_font_size_override("font_size", font_size)


func _btn_style(bg: Color, alpha: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(bg.r, bg.g, bg.b, alpha)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(8)
	sb.border_color = bg.darkened(0.4)
	sb.set_border_width_all(2)
	return sb


func _slot_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(7)
	return sb
