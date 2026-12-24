# جزیره‌های کریستال (Crystal Isles) 🏝️💎

یک بازی سه‌بعدی **کم‌پلی (Low-Poly)** جمع‌آوری کریستال، ساخته‌شده با موتور **Godot 4**.

ویژگی اصلی این پروژه: **همه‌چیز با کد ساخته شده است** —
نه مدل سه‌بعدی، نه بافت، نه صدا، نه رابط کاربری، حتی نقشه کلیدها؛
همه در اسکریپت‌های GDScript تولید می‌شوند.

---

## اجرا

1. نسخه **Godot 4.3 یا جدیدتر** (نوع استاندارد/Standard) را از [godotengine.org](https://godotengine.org) نصب کنید.
2. Godot را باز کنید → `Import` → پوشه `crystal-isles/project.godot` را انتخاب کنید.
   (این مرحله یک‌بار لازم است تا فونت فارسی وارد و کلاس‌ها ثبت شوند.)
3. کلید **F5** را بزنید.

از خط فرمان هم می‌توانید:

```bash
godot --path crystal-isles --headless --import   # یک‌بار برای واردکردن دارایی‌ها
godot --path crystal-isles                        # اجرای بازی
```

## کنترل‌ها

| کلید | عمل |
|---|---|
| `W A S D` / کلیدهای جهت‌دار | حرکت |
| `Space` | پرش |
| ماوس | نگاه (دوربین سوم‌شخص) |
| `ESC` | آزاد کردن نشانگر ماوس |
| کلیک | گرفتن دوباره نشانگر |
| `R` | شروع دوباره |

**هدف:** ۱۲ کریستال آبی پنهان‌شده در جزیره را جمع کنید.
اگر از لبه بیفتید، به نقطه شروع برمی‌گردید.

---

## همه‌چیز کد است 🛠️

| بخش | روش ساخت | فایل |
|---|---|---|
| جزیره شناور (سطح، صخره، کف) | `SurfaceTool` + نویز `FastNoiseLite` | `scripts/island.gd` |
| درختان، سنگ‌ها، علف‌ها، گل‌ها | ادغام اولیه‌ها با `MeshMerger` | `scripts/vegetation.gd` |
| مدل ربات بازیکن | ادغام Capsule/Sphere/Box | `scripts/player.gd` |
| کریستال‌ها (هشت‌وجهی) | مثلث‌بندی دستی | `scripts/gem_field.gd` |
| بافت‌چمن، سنگ، ساقه چمن | تولید پیکسل‌به‌پیکسل روی `Image` | `scripts/procedural_texture.gd` |
| صدای پرش/برداشتن/پیروزی | تولید موج (PCM) با ریاضیات | `scripts/sfx.gd` |
| شیدر آب موج‌دار | ریاضی موج در vertex/fragment | `shaders/water.gdshader` |
| چرخه شب و روز، مه، ستاره‌ها | رنگ‌دهی پویا به `ProceduralSkyMaterial` | `scripts/sky_cycle.gd` |
| رابط کاربری فارسی + اعداد فارسی | ساخت کامل `Label/Panel` با کد | `scripts/hud.gd` |
| نقشه کلیدها | `InputMap` در کد (نه فایل تنظیمات) | `scripts/main.gd` |
| ابرها و ذرات جمع‌آوری | `SphereMesh` ادغام‌شده و `CPUParticles3D` | `scripts/main.gd`, `gem_field.gd` |
| تنها یک صحنه | `main.tscn` فقط یک ریشه با اسکریپت دارد | `scenes/main.tscn` |

## ساختار پروژه

```
crystal-isles/
├── project.godot            # تنظیمات موتور (OpenGL Compatibility)
├── icon.svg                 # آیکون SVG (خودش کد است!)
├── scenes/
│   └── main.tscn            # فقط یک گره ریشه
├── scripts/
│   ├── main.gd              # هماهنگ‌ساز کل بازی
│   ├── island.gd            # مدل‌سازی جزیره
│   ├── vegetation.gd        # گیاهان و سنگ‌ها
│   ├── water.gd             # استخر با شیدر
│   ├── player.gd            # بازیکن، دوربین، انیمیشن
│   ├── gem_field.gd         # کریستال‌ها و ذرات
│   ├── hud.gd               # رابط کاربری فارسی
│   ├── sky_cycle.gd         # شب و روز
│   ├── mesh_merger.gd       # ابزار ادغام مدل
│   ├── procedural_texture.gd# تولید بافت
│   └── sfx.gd               # تولید صدا
├── shaders/
│   └── water.gdshader       # آب موج‌دار
└── assets/fonts/            # فونت وزیرمتن (لایسنس OFL)
```

## تغییرات دلخواه

- **شکل جزیره:** در `island.gd` مقادیر `DEFAULTS` مثل `radius`، `amplitude` و `seed` را عوض کنید.
- **طول روز:** ثابت `DAY_LENGTH` در `sky_cycle.gd` (ثانیه برای یک‌چرخه کامل).
- **سرعت و پرش:** ثابت‌های `SPEED` و `JUMP_VELOCITY` در `player.gd`.
- **تعداد درختان/گل‌ها:** ضرایب داخل `_build` در `vegetation.gd`.

## درباره فونت

از فونت **وزیرمتن (Vazirmatn)** استفاده شده — لایسنس Open Font License (متن کامل در
`assets/fonts/LICENSE-OFL.txt`).

---

ساخته‌شده با ❤️ برای Godot — اگر اجرا نشد، کافی است اول پروژه را یک‌بار در ویرایشگر Godot باز کنید.
