class_name ProcTex
extends RefCounted
## تولید بافت‌ها با کد — بدون هیچ فایل تصویری.
## هر بافت به‌صورت پیکسل‌به‌پیکسل با نویز FastNoiseLite ساخته می‌شود.


## بافت چمن با رگه‌های عمودی شبیه ساقه
static func grass(size := 256) -> ImageTexture:
	var n1 := FastNoiseLite.new()
	n1.seed = 11
	n1.frequency = 0.045
	n1.fractal_octaves = 4
	var n2 := FastNoiseLite.new()
	n2.seed = 77
	n2.frequency = 0.14

	var img := _blank(size)
	for y in size:
		for x in size:
			var a := n1.get_noise_2d(x, y) * 0.5 + 0.5
			var b := n2.get_noise_2d(x * 2.0, y * 0.35) * 0.5 + 0.5
			var c := Color(0.27, 0.5, 0.19).lerp(Color(0.47, 0.69, 0.27), a)
			if b > 0.64:
				c = c.darkened(0.15)
			elif b < 0.3:
				c = c.lightened(0.07)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


## بافت سنگ با لایه‌بندی افقی (رسوبی)
static func rock(size := 256) -> ImageTexture:
	var n1 := FastNoiseLite.new()
	n1.seed = 404
	n1.frequency = 0.06
	n1.fractal_octaves = 5
	var n2 := FastNoiseLite.new()
	n2.seed = 5
	n2.frequency = 0.25

	var img := _blank(size)
	for y in size:
		for x in size:
			var a := n1.get_noise_2d(x, y) * 0.5 + 0.5
			var strata := sin(y * 0.22 + n2.get_noise_2d(x, y) * 4.0) * 0.5 + 0.5
			var c := Color(0.42, 0.33, 0.25).lerp(Color(0.6, 0.51, 0.39), a * 0.6 + strata * 0.4)
			if n2.get_noise_2d(x * 3.0, y * 3.0) > 0.55:
				c = c.darkened(0.13)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


## بافت ساقه‌های چمن با کانال شفافیت (برای علف‌ها)
static func blades(size := 128) -> ImageTexture:
	var img := _blank(size)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for b in 12:
		var x0 := rng.randf_range(0.1, 0.9) * size
		var h := rng.randf_range(0.5, 0.97) * size
		var lean := rng.randf_range(-0.3, 0.3) * size
		var w0 := rng.randf_range(2.5, 4.5)
		var c_top := Color(0.45, 0.76, 0.28)
		var c_bot := Color(0.14, 0.34, 0.12)
		var steps := int(h)
		for s in steps:
			var t := float(s) / maxf(h, 1.0)
			var px := x0 + lean * t * t
			var w := w0 * (1.0 - t * 0.85) + 0.4
			var col := c_bot.lerp(c_top, t)
			var y := int(size - 1 - s)
			for dx in range(int(-w), int(w) + 1):
				var xx := int(px) + dx
				if xx >= 0 and xx < size and y >= 0 and y < size:
					img.set_pixel(xx, y, col)
	return ImageTexture.create_from_image(img)


static func _blank(size: int) -> Image:
	return Image.create(size, size, false, Image.FORMAT_RGBA8)
