class_name ShopPanel
extends Control
## پنل «فروشگاه» و «ارتقا»: خرید جنس، ارتقای دکه از سطح ۱ تا ۱۰
## و دکمه‌های نمونه تبلیغ (پاداش نقدی / پر کردن قفسه).

var _tabs: TabContainer
var _rows: Dictionary = {}
var _info_now: Label
var _info_next: Label
var _info_cost: Label
var _info_slots: Label
var _upgrade_btn: Button
var _dots: Array = []
var _ad_cash_btn: Button
var _ad_refill_btn: Button
var _sfx_player: AudioStreamPlayer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout_direction = Control.LAYOUT_DIRECTION_RTL

	_sfx_player = AudioStreamPlayer.new()
	add_child(_sfx_player)

	# پس‌زمینه تیره — کلیک پشت پنل را می‌گیرد
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.04, 0.03, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	# پنل وسط صفحه
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.99, 0.97, 0.92)
	sb.set_corner_radius_all(16)
	sb.set_content_margin_all(18.0)
	sb.border_color = Color(0.75, 0.65, 0.5)
	sb.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -470.0
	panel.offset_top = -305.0
	panel.offset_right = 470.0
	panel.offset_bottom = 305.0
	add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	# سربرگ
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	vbox.add_child(header)

	var title := Label.new()
	title.text = "فروشگاه بقالی کوچیک"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.35, 0.24, 0.14))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(title)

	var close := Button.new()
	close.text = "بستن"
	close.custom_minimum_size = Vector2(96, 40)
	_style_btn(close, Color(0.75, 0.35, 0.28), 16)
	close.pressed.connect(_close)
	header.add_child(close)

	# تب‌ها
	_tabs = TabContainer.new()
	_tabs.custom_minimum_size = Vector2(880, 430)
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_tabs)

	_build_shop_tab()
	_build_upgrade_tab()

	# پایین پنل: دکمه‌های تبلیغ (نمونه/آماده مانیتایزیشن)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	vbox.add_child(footer)

	_ad_cash_btn = Button.new()
	_ad_cash_btn.text = "تبلیغ ببین — ۱۵۰ تومان"
	_ad_cash_btn.custom_minimum_size = Vector2(260, 44)
	_style_btn(_ad_cash_btn, Color(0.9, 0.55, 0.15), 16)
	_ad_cash_btn.pressed.connect(_on_ad_cash_pressed)
	footer.add_child(_ad_cash_btn)

	_ad_refill_btn = Button.new()
	_ad_refill_btn.text = "پر کردن قفسه با تبلیغ"
	_ad_refill_btn.custom_minimum_size = Vector2(260, 44)
	_style_btn(_ad_refill_btn, Color(0.25, 0.5, 0.75), 16)
	_ad_refill_btn.pressed.connect(_on_ad_refill_pressed)
	footer.add_child(_ad_refill_btn)

	var note := Label.new()
	note.text = "نسخه نمونه — تبلیغ واقعی بعداً وصل می‌شه"
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", Color(0.5, 0.45, 0.4))
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	footer.add_child(note)

	# به‌روزرسانی زنده
	GameState.money_changed.connect(_on_state_changed)
	GameState.level_changed.connect(_on_state_changed)
	refresh()


# ───────────────────────── تب فروشگاه ─────────────────────────

func _build_shop_tab() -> void:
	var tab := Control.new()
	tab.name = "خرید جنس"
	_tabs.add_child(tab)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_theme_constant_override("v_separation", 6)
	tab.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)

	for id in GameData.PRODUCT_ORDER:
		var p := GameData.product(id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		list.add_child(row)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(46, 46)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.texture = AssetLoader.load_texture_or_placeholder(p.icon, p.color, Vector2i(46, 46))
		row.add_child(icon)

		var name_l := Label.new()
		name_l.text = str(p.name)
		name_l.add_theme_font_size_override("font_size", 19)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(name_l)

		var price_l := Label.new()
		price_l.custom_minimum_size = Vector2(240, 0)
		price_l.add_theme_font_size_override("font_size", 16)
		price_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		price_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(price_l)

		var buy := Button.new()
		buy.text = "خریدن"
		buy.custom_minimum_size = Vector2(104, 40)
		_style_btn(buy, Color(0.2, 0.62, 0.35), 16)
		buy.pressed.connect(_on_buy_pressed.bind(id))
		row.add_child(buy)

		_rows[id] = {"icon": icon, "name": name_l, "price": price_l, "btn": buy}


# ───────────────────────── تب ارتقا ─────────────────────────

func _build_upgrade_tab() -> void:
	var tab := Control.new()
	tab.name = "ارتقا"
	_tabs.add_child(tab)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 14)
	tab.add_child(vbox)

	_info_now = _info_label(20, Color(0.3, 0.25, 0.18))
	vbox.add_child(_info_now)

	_info_next = _info_label(18, Color(0.45, 0.38, 0.3))
	vbox.add_child(_info_next)

	_info_cost = _info_label(18, Color(0.75, 0.45, 0.1))
	vbox.add_child(_info_cost)

	_info_slots = _info_label(16, Color(0.45, 0.42, 0.38))
	vbox.add_child(_info_slots)

	# نشانگر ۱۰ سطح
	var dots := HBoxContainer.new()
	dots.add_theme_constant_override("separation", 8)
	vbox.add_child(dots)
	for i in range(1, 11):
		var d := Label.new()
		d.text = FaNum.fa(i)
		d.custom_minimum_size = Vector2(44, 34)
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		d.add_theme_font_size_override("font_size", 17)
		dots.add_child(d)
		_dots.append(d)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	_upgrade_btn = Button.new()
	_upgrade_btn.text = "ارتقا"
	_upgrade_btn.custom_minimum_size = Vector2(240, 52)
	_upgrade_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_style_btn(_upgrade_btn, Color(0.25, 0.6, 0.45), 21)
	_upgrade_btn.pressed.connect(_on_upgrade_pressed)
	vbox.add_child(_upgrade_btn)


func _info_label(font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return l


# ───────────────────────── به‌روزرسانی ─────────────────────────

func refresh() -> void:
	# ردیف‌های فروشگاه
	for id in GameData.PRODUCT_ORDER:
		var p := GameData.product(id)
		var r: Dictionary = _rows[id]
		var locked := GameState.level < int(p.unlock)
		var price_l: Label = r.price
		var btn: Button = r.btn
		if locked:
			price_l.text = "فقط از سطح %s" % FaNum.fa(int(p.unlock))
			price_l.add_theme_color_override("font_color", Color(0.6, 0.4, 0.35))
			btn.text = "قفل"
		else:
			var stack_cost: int = int(p.buy) * GameData.STACK_SIZE
			price_l.text = "خرید %s تا: %s تومان" % [FaNum.fa(GameData.STACK_SIZE), FaNum.fa_money(stack_cost)]
			price_l.add_theme_color_override("font_color", Color(0.3, 0.3, 0.28))
			btn.text = "خریدن"
		btn.disabled = false  # قفل بودن را خودِ بازی با پیام اعلام می‌کند

	# تب ارتقا
	_info_now.text = "الان: سطح %s — %s" % [FaNum.fa(GameState.level), GameState.tier_name()]
	var nxt: Dictionary = GameData.next_tier(GameState.level)
	if nxt.is_empty():
		_info_next.text = "به بزرگ‌ترین فروشگاه رسیدی — دیگه ارتقا نداره!"
		_info_cost.text = ""
		_upgrade_btn.text = "تمام شد!"
		_upgrade_btn.disabled = true
	else:
		_info_next.text = "بعدی: سطح %s — %s" % [FaNum.fa(GameState.level + 1), str(nxt.name)]
		_info_cost.text = "قیمت ارتقا: %s تومان" % FaNum.fa_money(int(nxt.cost))
		_upgrade_btn.text = "ارتقا — %s تومان" % FaNum.fa_money(int(nxt.cost))
		_upgrade_btn.disabled = false
	_info_slots.text = "قفسه: %s خانه · صف مشتری: %s نفر" % [
		FaNum.fa(GameState.max_slots()), FaNum.fa(GameState.queue_cap())
	]

	for i in _dots.size():
		var d: Label = _dots[i]
		var lv := i + 1
		if lv == GameState.level:
			d.add_theme_color_override("font_color", Color(0.9, 0.55, 0.1))
			d.add_theme_font_size_override("font_size", 21)
		elif lv < GameState.level:
			d.add_theme_color_override("font_color", Color(0.2, 0.6, 0.4))
			d.add_theme_font_size_override("font_size", 17)
		else:
			d.add_theme_color_override("font_color", Color(0.65, 0.62, 0.58))
			d.add_theme_font_size_override("font_size", 17)


func _on_state_changed(_v = null) -> void:
	if visible:
		refresh()


# ───────────────────────── کنش‌ها ─────────────────────────

func open_tab(tab: int) -> void:
	visible = true
	_tabs.current_tab = clampi(tab, 0, _tabs.get_tab_count() - 1)
	refresh()


func _close() -> void:
	_play("click")
	visible = false


func _on_buy_pressed(id: String) -> void:
	if GameState.buy_stock(id):
		_play("click")
	refresh()


func _on_upgrade_pressed() -> void:
	if GameState.upgrade():
		_play("levelup")
	refresh()


func _on_ad_cash_pressed() -> void:
	_ad_cash_btn.disabled = true
	GameState.toast.emit("تبلیغ نمونه داره پخش می‌شه...")
	var tw := create_tween()
	tw.tween_interval(1.2)
	tw.tween_callback(_grant_ad_cash)


func _grant_ad_cash() -> void:
	_ad_cash_btn.disabled = false
	GameState.grant_reward(150)
	_play("coin")
	refresh()


func _on_ad_refill_pressed() -> void:
	_ad_refill_btn.disabled = true
	GameState.toast.emit("تبلیغ نمونه داره پخش می‌شه...")
	var tw := create_tween()
	tw.tween_interval(1.2)
	tw.tween_callback(_grant_ad_refill)


func _grant_ad_refill() -> void:
	_ad_refill_btn.disabled = false
	var n := GameState.ad_refill_shelf()
	if n > 0:
		GameState.toast.emit("%s خانه قفسه پر شد!" % FaNum.fa(n))
	else:
		GameState.toast.emit("جای خالی تو قفسه نداری!")
	refresh()


func _play(id: String) -> void:
	if not GameState.sound_on:
		return
	_sfx_player.stream = Sfx.get_sound(id)
	_sfx_player.play()


# ───────────────────────── استایل ─────────────────────────

func _style_btn(btn: Button, bg: Color, font_size: int) -> void:
	btn.add_theme_stylebox_override("normal", _sb(bg))
	btn.add_theme_stylebox_override("hover", _sb(bg.lightened(0.12)))
	btn.add_theme_stylebox_override("pressed", _sb(bg.darkened(0.18)))
	btn.add_theme_stylebox_override("disabled", _sb(Color(0.55, 0.53, 0.5)))
	btn.add_theme_color_override("font_color", Color(1, 1, 1))
	btn.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	btn.add_theme_color_override("font_pressed_color", Color(0.95, 0.95, 0.95))
	btn.add_theme_color_override("font_disabled_color", Color(0.85, 0.85, 0.85))
	btn.add_theme_font_size_override("font_size", font_size)


func _sb(bg: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(8)
	sb.border_color = bg.darkened(0.4)
	sb.set_border_width_all(2)
	return sb
