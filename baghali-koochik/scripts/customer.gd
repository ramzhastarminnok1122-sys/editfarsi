class_name Customer
extends Node2D
## مشتری: از در وارد می‌شود، در صف می‌ایستد، جنس می‌خواهد و بعد می‌رود.
## حرکت با move_toward ساده است؛ ظاهر از بافت جایگزین رنگی AssetLoader ساخته می‌شود.

signal wants_to_pay(customer)
signal exited(customer)

enum State { WALK_IN, WAITING, WALK_OUT }

const SPEED := 135.0

var state := State.WALK_IN
var target := Vector2.ZERO
var exit_point := Vector2.ZERO
var wanted_product := ""
var is_front := false

var _sprite: Sprite2D
var _name_label: Label
var _pay_requested := false
var _pay_timer := 0.0
var _bob := 0.0
var _exited := false
var _base_color := Color.WHITE


func _init(wanted: String = "", body_color: Color = Color.WHITE) -> void:
	wanted_product = wanted
	_base_color = body_color


func _ready() -> void:
	_sprite = Sprite2D.new()
	_sprite.texture = AssetLoader.load_texture_or_placeholder(
		"res://assets/characters/customer_walk.png", _base_color, Vector2i(48, 76)
	)
	_sprite.position = Vector2(0, -38)
	add_child(_sprite)

	_name_label = Label.new()
	_name_label.layout_direction = Control.LAYOUT_DIRECTION_RTL
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.position = Vector2(-46, -104)
	_name_label.size = Vector2(92, 22)
	if ThemeDB.fallback_font != null:
		_name_label.add_theme_font_override("font", ThemeDB.fallback_font)
	_name_label.add_theme_font_size_override("font_size", 13)
	_name_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_name_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	_name_label.add_theme_constant_override("shadow_offset_x", 1)
	_name_label.add_theme_constant_override("shadow_offset_y", 2)
	var p := GameData.product(wanted_product)
	_name_label.text = str(p.get("name", ""))
	_name_label.visible = _name_label.text != ""
	add_child(_name_label)


func _process(delta: float) -> void:
	_bob += delta * 10.0
	var dist := global_position.distance_to(target)
	if dist > 3.0:
		var moving := global_position.move_toward(target, SPEED * delta)
		var dx := moving.x - global_position.x
		global_position = moving
		_sprite.position.y = -38.0 + absf(sin(_bob)) * 3.0
		if absf(dx) > 0.01:
			_sprite.flip_h = dx < 0.0
	else:
		global_position = target
		_sprite.position.y = -38.0
		_on_arrived()


func _on_arrived() -> void:
	match state:
		State.WALK_IN:
			state = State.WAITING
			_pay_timer = 0.9
			_pay_requested = false
		State.WAITING:
			if is_front and not _pay_requested:
				_pay_timer -= get_process_delta_time()
				if _pay_timer <= 0.0:
					_pay_requested = true
					wants_to_pay.emit(self)
		State.WALK_OUT:
			if not _exited and global_position.distance_to(exit_point) <= 3.0:
				_exited = true
				exited.emit(self)


## پاسخ نهایی فروشگاه به درخواست پرداخت
func finish_pay(success: bool) -> void:
	state = State.WALK_OUT
	is_front = false
	target = exit_point
	_pay_requested = false
	_name_label.visible = false
	if success:
		_sprite.modulate = Color(1.12, 1.12, 1.0)
