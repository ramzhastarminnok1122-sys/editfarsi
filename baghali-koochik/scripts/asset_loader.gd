extends Node
## بارگذاری امن تصاویر: اگر فایل هنری وجود نداشت،
## یک بافت رنگی تمیز (جایگزین) ساخته می‌شود — بدون هیچ خطای منبع.

var _cache: Dictionary = {}


## بارگذاری تصویر از مسیر داده‌شده؛ در نبود فایل، بافت جایگزین رنگی برمی‌گردد.
func load_texture_or_placeholder(path: String, fallback_color: Color, size: Vector2i = Vector2i(64, 64)) -> Texture2D:
	var key := "%s|%s|%d,%d" % [path, fallback_color.to_html(), size.x, size.y]
	if _cache.has(key):
		return _cache[key]
	var tex: Texture2D = null
	if path != "" and ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			tex = res
	if tex == null:
		tex = _make_placeholder(fallback_color, size)
	_cache[key] = tex
	return tex


## فقط وقتی فایل واقعاً وجود داشته باشد تصویر برمی‌گردد (وگرنه null) — برای المان‌های اختیاری.
func load_texture_if_exists(path: String) -> Texture2D:
	if path != "" and ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res
	return null


## ساخت بافت جایگزین تمیز: رنگ یکدست + حاشیه تیره + هایلایت بالا
func _make_placeholder(color: Color, size: Vector2i) -> ImageTexture:
	var w := maxi(size.x, 4)
	var h := maxi(size.y, 4)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(color)

	var t: int = maxi(1, mini(w, h) / 16)
	var border := color.darkened(0.38)
	for x in w:
		for i in t:
			img.set_pixel(x, i, border)
			img.set_pixel(x, h - 1 - i, border)
	for y in h:
		for i in t:
			img.set_pixel(i, y, border)
			img.set_pixel(w - 1 - i, y, border)

	var hi := color.lightened(0.2)
	for x in range(t, w - t):
		for i in range(t, mini(t * 2, h - t)):
			img.set_pixel(x, i, hi)
	return ImageTexture.create_from_image(img)
