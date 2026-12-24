class_name FaNum
extends RefCounted
## تبدیل اعداد به ارقام فارسی + جداکننده هزارگان

const DIGITS := "۰۱۲۳۴۵۶۷۸۹"


## «۱۲۳» ← 123
static func fa(value: int) -> String:
	return map_digits(str(value))


## «۱۲٬۵۰۰» ← 12500  (جداکننده هزارگان فارسی)
static func fa_money(value: int) -> String:
	var s := str(absi(value))
	var n := s.length()
	var out := ""
	for i in n:
		out += DIGITS.substr(s.unicode_at(i) - 48, 1)
		if i != n - 1 and (n - i - 1) % 3 == 0:
			out += "٬"
	if value < 0:
		out = "-" + out
	return out


## تبدیل همه ارقام انگلیسی یک رشته به فارسی
static func map_digits(s: String) -> String:
	var out := ""
	for i in s.length():
		var code := s.unicode_at(i)
		if code >= 48 and code <= 57:
			out += DIGITS.substr(code - 48, 1)
		else:
			out += s.substr(i, 1)
	return out
