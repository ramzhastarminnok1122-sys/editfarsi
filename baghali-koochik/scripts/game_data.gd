extends Node
## کاتالوگ بازی: محصولات (قیمت خرید/فروش، رنگ، مسیر آیکون)
## و ۱۰ سطح ارتقای دکه/فروشگاه.

const STACK_SIZE := 5

## ترتیب نمایش محصولات در فروشگاه (برای UI قطعی)
const PRODUCT_ORDER := ["juice", "soda", "snacks", "milk", "bread", "candy", "tea", "rice"]

const PRODUCTS := {
	"juice": {
		"name": "آبمیوه", "buy": 40, "sell": 90, "unlock": 1,
		"color": Color(1.0, 0.58, 0.2), "icon": "res://assets/products/juice.png",
	},
	"soda": {
		"name": "نوشابه", "buy": 30, "sell": 70, "unlock": 1,
		"color": Color(0.86, 0.22, 0.26), "icon": "res://assets/products/soda.png",
	},
	"snacks": {
		"name": "تنقلات", "buy": 50, "sell": 115, "unlock": 2,
		"color": Color(0.95, 0.8, 0.3), "icon": "res://assets/products/snacks.png",
	},
	"milk": {
		"name": "شیر", "buy": 60, "sell": 130, "unlock": 3,
		"color": Color(0.88, 0.93, 0.97), "icon": "res://assets/products/milk.png",
	},
	"bread": {
		"name": "نان", "buy": 25, "sell": 60, "unlock": 4,
		"color": Color(0.85, 0.65, 0.35), "icon": "res://assets/products/bread.png",
	},
	"candy": {
		"name": "شکلات", "buy": 70, "sell": 155, "unlock": 5,
		"color": Color(0.55, 0.32, 0.18), "icon": "res://assets/products/candy.png",
	},
	"tea": {
		"name": "چای", "buy": 90, "sell": 200, "unlock": 6,
		"color": Color(0.35, 0.55, 0.3), "icon": "res://assets/products/tea.png",
	},
	"rice": {
		"name": "برنج", "buy": 140, "sell": 310, "unlock": 8,
		"color": Color(0.95, 0.92, 0.8), "icon": "res://assets/products/rice.png",
	},
}

## سطوح ۱ تا ۱۰ — نام، هزینه ارتقا، تعداد خانه قفسه، ظرفیت صف و سرعت آمدن مشتری
const TIERS := [
	{"name": "دکه کنار خیابان", "cost": 0, "slots": 6, "queue": 3, "spawn": 6.0},
	{"name": "بقالی کوچیک", "cost": 800, "slots": 8, "queue": 3, "spawn": 5.5},
	{"name": "سوپر مینی", "cost": 2500, "slots": 10, "queue": 4, "spawn": 5.0},
	{"name": "سوپر محله", "cost": 6000, "slots": 12, "queue": 4, "spawn": 4.5},
	{"name": "فروشگاه نقلی", "cost": 14000, "slots": 14, "queue": 5, "spawn": 4.0},
	{"name": "فروشگاه بزرگ‌تر", "cost": 32000, "slots": 16, "queue": 5, "spawn": 3.7},
	{"name": "سوپرمارکت کوچیک", "cost": 70000, "slots": 18, "queue": 6, "spawn": 3.4},
	{"name": "سوپرمارکت محله", "cost": 140000, "slots": 22, "queue": 6, "spawn": 3.1},
	{"name": "هایپر کوچیک", "cost": 280000, "slots": 26, "queue": 7, "spawn": 2.8},
	{"name": "فروشگاه زنجیره‌ای", "cost": 550000, "slots": 30, "queue": 8, "spawn": 2.5},
]


func product(id: String) -> Dictionary:
	return PRODUCTS.get(id, {})


## سطح (۱..۱۰) که در آن این محصول باز می‌شود
func unlock_level(id: String) -> int:
	return int(product(id).get("unlock", 1))


func tier(level: int) -> Dictionary:
	return TIERS[clampi(level, 1, 10) - 1]


func next_tier(level: int) -> Dictionary:
	if level >= 10:
		return {}
	return TIERS[level]


## ارزان‌ترین محصول بازشده برای سطح فعلی
func cheapest_unlocked(level: int) -> String:
	var best := ""
	var best_price := 1 << 30
	for id in PRODUCT_ORDER:
		var p := product(id)
		if level >= int(p.unlock) and int(p.buy) < best_price:
			best_price = int(p.buy)
			best = id
	return best
