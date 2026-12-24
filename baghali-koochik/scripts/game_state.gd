extends Node
## وضعیت بازی: پول، سطح (۱ تا ۱۰)، خانه‌های قفسه، پول صندوق،
## ذخیره/بازیابی JSON و درآمد آفلاین. همه تغییرات با سیگنال اعلام می‌شوند.

signal money_changed(money: int)
signal level_changed(level: int)
signal shelf_changed
signal pending_changed(pending: int)
signal served_changed(served: int)
signal toast(text: String)
signal saved

const SAVE_PATH := "user://save.json"
const OFFLINE_CAP_SECONDS := 8 * 3600
const MAX_SLOTS := 30
const START_MONEY := 500

var money := START_MONEY
var level := 1
var pending := 0
var served := 0
var auto_customers := true
var sound_on := true
var new_game := false

## هر خانه: {"product": String, "count": int} یا null (خالی)
var shelf: Array = []

var last_seen_unix := 0
## اطلاعات درآمد آفلاین برای نمایش در منو: {"seconds": int, "amount": int}
var offline_info := {}


func _ready() -> void:
	load_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		save_game(false)


# ───────────────────────── اطلاعات سطح ─────────────────────────

func max_slots() -> int:
	return int(GameData.tier(level).slots)


func queue_cap() -> int:
	return int(GameData.tier(level).queue)


func spawn_interval() -> float:
	return float(GameData.tier(level).spawn)


func is_slot_available(i: int) -> bool:
	return i < max_slots()


func tier_name() -> String:
	return str(GameData.tier(level).name)


func upgrade_cost() -> int:
	if level >= 10:
		return -1
	return int(GameData.tier(level + 1).cost)


# ───────────────────────── خرید و فروش ─────────────────────────

## خرید یک چیدمان کامل (STACK_SIZE) برای خانه نیمه‌پر یا خالی قفسه
func buy_stock(product_id: String) -> bool:
	var p := GameData.product(product_id)
	if p.is_empty():
		return false
	if level < int(p.unlock):
		toast.emit("«%s» از سطح %s باز می‌شه" % [p.name, FaNum.fa(int(p.unlock))])
		return false

	# ۱) شارژ خانه‌ای که همین جنس را دارد و نیمه‌پر است
	for i in MAX_SLOTS:
		if i >= max_slots():
			break
		var s = shelf[i]
		if s != null and s.product == product_id and int(s.count) < GameData.STACK_SIZE:
			var need: int = GameData.STACK_SIZE - int(s.count)
			var cost: int = need * int(p.buy)
			if money < cost:
				toast.emit("پولت برای %s نمی‌رسه" % str(p.name))
				return false
			money -= cost
			s.count = GameData.STACK_SIZE
			money_changed.emit(money)
			shelf_changed.emit()
			return true

	# ۲) خانه خالیِ تازه
	for i in MAX_SLOTS:
		if i >= max_slots():
			break
		if shelf[i] == null:
			var cost2: int = GameData.STACK_SIZE * int(p.buy)
			if money < cost2:
				toast.emit("پولت برای %s نمی‌رسه" % str(p.name))
				return false
			money -= cost2
			shelf[i] = {"product": product_id, "count": GameData.STACK_SIZE}
			money_changed.emit(money)
			shelf_changed.emit()
			return true

	toast.emit("قفسه‌ها پر شده! اول ارتقا بده")
	return false


## مشتری از قفسه برمی‌دارد؛ قیمت فروش به صندوق اضافه می‌شود. قیمت یا -1
func take_product(product_id: String) -> int:
	for i in max_slots():
		var s = shelf[i]
		if s != null and s.product == product_id and int(s.count) > 0:
			var left: int = int(s.count) - 1
			if left <= 0:
				shelf[i] = null
			else:
				s.count = left
			var price := int(GameData.product(product_id).sell)
			pending += price
			served += 1
			shelf_changed.emit()
			pending_changed.emit(pending)
			served_changed.emit(served)
			return price
	return -1


func has_any_stock() -> bool:
	for i in max_slots():
		var s = shelf[i]
		if s != null and int(s.count) > 0:
			return true
	return false


## یک محصول تصادفی که مشتری می‌خواهد (اول از بین جنس‌های موجودی)
func random_wanted_product() -> String:
	var in_stock := []
	for i in max_slots():
		var s = shelf[i]
		if s != null and int(s.count) > 0 and not in_stock.has(s.product):
			in_stock.append(s.product)
	if in_stock.size() > 0:
		return in_stock[randi() % in_stock.size()]
	var unlocked := []
	for id in GameData.PRODUCT_ORDER:
		if level >= GameData.unlock_level(id):
			unlocked.append(id)
	if unlocked.is_empty():
		return ""
	return unlocked[randi() % unlocked.size()]


## ریختن پول صندوق به حساب بازیکن؛ مبلغ جمع‌شده یا ۰
func collect_cash() -> int:
	if pending <= 0:
		toast.emit("هنوز پولی تو صندوق نیست!")
		return 0
	var got := pending
	pending = 0
	money += got
	money_changed.emit(money)
	pending_changed.emit(pending)
	return got


# ───────────────────────── ارتقا ─────────────────────────

func upgrade() -> bool:
	if level >= 10:
		toast.emit("دیگه به بزرگ‌ترین فروشگاه رسیدی!")
		return false
	var cost := upgrade_cost()
	if money < cost:
		toast.emit("برای ارتقا پول کافی نیست!")
		return false
	money -= cost
	level += 1
	money_changed.emit(money)
	level_changed.emit(level)
	toast.emit("ارتقا دادی! حالا «%s» هستی" % tier_name())
	return true


# ───────────────────────── پاداش تبلیغ (هوک مانیتایزیشن) ─────────────────────────

func grant_reward(amount: int) -> void:
	money += amount
	money_changed.emit(money)
	toast.emit("%s تومان گرفتی!" % FaNum.fa_money(amount))


## پر کردن خانه‌های خالی با ارزان‌ترین جنس باز (پاداش تبلیغ)؛ تعداد خانه‌ها
func ad_refill_shelf() -> int:
	var id := GameData.cheapest_unlocked(level)
	if id == "":
		return 0
	var filled := 0
	for i in max_slots():
		if shelf[i] == null:
			shelf[i] = {"product": id, "count": GameData.STACK_SIZE}
			filled += 1
	if filled > 0:
		shelf_changed.emit()
	return filled


# ───────────────────────── سیگنال‌های ساده ─────────────────────────

func toggle_sound() -> bool:
	sound_on = not sound_on
	return sound_on


func toggle_auto() -> bool:
	auto_customers = not auto_customers
	return auto_customers


# ───────────────────────── ذخیره / بازیابی ─────────────────────────

func save_game(show_toast := true) -> void:
	last_seen_unix = int(Time.get_unix_time_from_system())
	var shelf_data := []
	for i in MAX_SLOTS:
		if shelf[i] == null:
			shelf_data.append(null)
		else:
			shelf_data.append({"product": shelf[i].product, "count": shelf[i].count})
	var data := {
		"version": 1,
		"money": money,
		"level": level,
		"pending": pending,
		"served": served,
		"auto": auto_customers,
		"sound": sound_on,
		"last_seen": last_seen_unix,
		"shelf": shelf_data,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))
		if show_toast:
			toast.emit("ذخیره شد")
		saved.emit()
	elif show_toast:
		toast.emit("ذخیره انجام نشد!")


func load_game() -> void:
	shelf = []
	shelf.resize(MAX_SLOTS)
	if not FileAccess.file_exists(SAVE_PATH):
		new_game = true
		last_seen_unix = 0
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		return
	var d: Dictionary = parsed
	money = int(d.get("money", START_MONEY))
	level = clampi(int(d.get("level", 1)), 1, 10)
	pending = int(d.get("pending", 0))
	served = int(d.get("served", 0))
	auto_customers = bool(d.get("auto", true))
	sound_on = bool(d.get("sound", true))
	last_seen_unix = int(d.get("last_seen", 0))
	var sd = d.get("shelf", [])
	if sd is Array:
		for i in mini(sd.size(), MAX_SLOTS):
			var entry = sd[i]
			if entry is Dictionary and entry.has("product"):
				shelf[i] = {"product": str(entry.get("product", "")), "count": int(entry.get("count", 0))}
	_apply_offline()


## درآمدی که در غیاب بازیکن جمع شده (سقف ۸ ساعت)
func _apply_offline() -> void:
	offline_info = {}
	if last_seen_unix <= 0:
		return
	var now := int(Time.get_unix_time_from_system())
	var away := clampi(now - last_seen_unix, 0, OFFLINE_CAP_SECONDS)
	if away < 60:
		return
	var per_min := 10 + level * 8
	var amount := int(float(away) / 60.0 * float(per_min))
	if amount <= 0:
		return
	money += amount
	offline_info = {"seconds": away, "amount": amount}
	money_changed.emit(money)
