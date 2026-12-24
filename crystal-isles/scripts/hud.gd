class_name Hud
extends CanvasLayer
## رابط کاربری فارسی بازی — همه المان‌ها با کد ساخته می‌شوند.

const FA_DIGITS := "۰۱۲۳۴۵۶۷۸۹"
const FONT_PATH := "res://assets/fonts/Vazirmatn-Regular.ttf"
const FONT_BOLD_PATH := "res://assets/fonts/Vazirmatn-Bold.ttf"

var root: Control
var crystals_label: Label
var nearest_label: Label
var time_label: Label
var hint_label: Label
var hint_panel: Control
var win_root: Control
var win_title: Label
var win_sub: Label

var _font: Font
var _font_bold: Font


func _ready() -> void:
	layer = 5
	root = Control.new()
	root.name = "HudRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH)
		if ResourceLoader.exists(FONT_BOLD_PATH):
			_font_bold = load(FONT_BOLD_PATH)
		else:
			_font_bold = _font
		var th := Theme.new()
		th.default_font = _font
		th.default_font_size = 20
		root.theme = th

	_build_counter()
	_build_clock_title()
	_build_controls()
	_build_hint()
	_build_win()


# ───────────────────────── ساخت المان‌ها ─────────────────────────

func _build_counter() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crystals_label = _label("کریستال‌ها  ۰ / ۱۲", 24, Color(0.75, 0.97, 1.0), true)
	nearest_label = _label("نزدیک‌ترین: —", 16, Color(0.85, 0.9, 0.95))
	box.add_child(crystals_label)
	box.add_child(nearest_label)

	var p := _panel()
	p.add_child(box)
	root.add_child(p)
	p.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	p.offset_left = -300.0
	p.offset_top = 16.0
	p.offset_right = -20.0
	p.offset_bottom = 98.0


func _build_clock_title() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := _label("جزیره‌های کریستال", 26, Color(1.0, 0.95, 0.8), true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	time_label = _label("صبح — ۰۷:۱۲", 17, Color(0.8, 0.88, 0.95))
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(title)
	box.add_child(time_label)

	var p := _panel()
	p.add_child(box)
	root.add_child(p)
	p.set_anchors_preset(Control.PRESET_TOP_LEFT)
	p.offset_left = 20.0
	p.offset_top = 16.0
	p.offset_right = 320.0
	p.offset_bottom = 98.0


func _build_controls() -> void:
	var text := "W A S D : حرکت\nSpace : پرش\nماوس : نگاه\nESC : آزاد کردن نشانگر\nR : شروع دوباره"
	var l := _label(text, 16, Color(0.9, 0.93, 0.97))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	var p := _panel()
	p.add_child(l)
	root.add_child(p)
	p.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	p.offset_left = 20.0
	p.offset_top = -196.0
	p.offset_right = 300.0
	p.offset_bottom = -20.0


func _build_hint() -> void:
	hint_label = _label("۱۲ کریستال در جزیره پنهان شده — همه را پیدا کن!", 20, Color(1.0, 1.0, 0.85), true)
	var l := hint_label
	var p := _panel()
	p.add_child(l)
	root.add_child(p)
	p.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	p.offset_left = -340.0
	p.offset_top = -80.0
	p.offset_right = 340.0
	p.offset_bottom = -26.0
	hint_panel = p

	var tw := create_tween()
	tw.tween_interval(7.0)
	tw.tween_property(p, "modulate:a", 0.0, 1.2)


func _build_win() -> void:
	win_root = Control.new()
	win_root.name = "WinOverlay"
	win_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	win_root.visible = false
	win_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(win_root)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.05, 0.1, 0.66)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	win_root.add_child(dim)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	win_title = _label("آفرین! همه کریستال‌ها را جمع کردی", 40, Color(0.7, 1.0, 0.9), true)
	win_sub = _label("", 22, Color(0.9, 0.94, 1.0))
	box.add_child(win_title)
	box.add_child(win_sub)

	var p := _panel()
	p.add_child(box)
	win_root.add_child(p)
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.offset_left = -400.0
	p.offset_top = -120.0
	p.offset_right = 400.0
	p.offset_bottom = 120.0


# ───────────────────────── به‌روزرسانی ─────────────────────────

func set_crystals(count: int, total: int) -> void:
	crystals_label.text = "کریستال‌ها  " + fa_num(count) + " / " + fa_num(total)


func set_hint_count(n: int) -> void:
	if hint_label != null:
		hint_label.text = fa_num(n) + " کریستال در جزیره پنهان شده — همه را پیدا کن!"


func set_nearest(d: float) -> void:
	if d > 10000.0:
		nearest_label.text = "نزدیک‌ترین: —"
	else:
		nearest_label.text = "نزدیک‌ترین: " + fa_num(int(round(d))) + " متر"


func set_time(t: float) -> void:
	var hours_f := t * 24.0
	var h := int(hours_f)
	var m := int((hours_f - float(h)) * 60.0)
	var phase := "شب"
	if h >= 5 and h < 11:
		phase = "صبح"
	elif h >= 11 and h < 15:
		phase = "ظهر"
	elif h >= 15 and h < 19:
		phase = "عصر"
	var hs := fa_num(h)
	if h < 10:
		hs = "۰" + hs
	var ms := fa_num(m)
	if m < 10:
		ms = "۰" + ms
	time_label.text = phase + " — " + hs + ":" + ms


func show_win(time_text: String) -> void:
	win_title.text = "آفرین! همه کریستال‌ها را جمع کردی"
	win_sub.text = "زمان: " + fa_num_string(time_text) + "   —   برای شروع دوباره R را بزن"
	win_root.visible = true
	win_root.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(win_root, "modulate:a", 1.0, 0.5)


# ───────────────────────── ابزارها ─────────────────────────

static func fa_num(v: int) -> String:
	return fa_num_string(str(v))


static func fa_num_string(s: String) -> String:
	var out := ""
	for i in s.length():
		var code := s.unicode_at(i)
		if code >= 48 and code <= 57:
			out += FA_DIGITS.substr(code - 48, 1)
		else:
			out += s.substr(i, 1)
	return out


func _label(text: String, size: int, color: Color, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	if bold and _font_bold != null:
		l.add_theme_font_override("font", _font_bold)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.07, 0.11, 0.66)
	sb.corner_radius_top_left = 14
	sb.corner_radius_top_right = 14
	sb.corner_radius_bottom_left = 14
	sb.corner_radius_bottom_right = 14
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p
