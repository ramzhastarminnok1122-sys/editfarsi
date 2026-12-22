#!/usr/bin/env python3
"""
Emdad Battery Iranian - agency-grade Persian Reel compositor.
Frame-by-frame: real footage (100%) + pro grade + camera punches/shakes
+ word-by-word Persian captions (102-word timestamp map from master prompt)
+ glassmorphism hero badges + generated 3D cutouts + CTA.
Modes: --preview <t1,t2,...>   |   --render
"""
import sys, os, re, math, subprocess
import numpy as np
import cv2
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops
import imageio_ffmpeg
import arabic_reshaper
from bidi.algorithm import get_display

FF = imageio_ffmpeg.get_ffmpeg_exe()
W, H = 1080, 1920
FPS = 30
DUR = 64.134
SRC = 'emdad_battery_rough_cut.mp4'

FONT_DIR = 'assets/fonts/fonts'
F_BLACK = os.path.join(FONT_DIR, 'Vazirmatn-Black.ttf')
F_XBOLD = os.path.join(FONT_DIR, 'Vazirmatn-ExtraBold.ttf')
F_BOLD  = os.path.join(FONT_DIR, 'Vazirmatn-Bold.ttf')
F_LALE  = F_BLACK  # hero font: Vazir Black (Lalezar lacks Arabic presentation-form glyphs -> tofu)
F_DEJAVU = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'

GOLD = (255, 200, 0); ORANGE = (255, 149, 0); BLUE = (29, 99, 255)
GREEN = (34, 197, 94); RED = (229, 57, 53); DARK = (11, 14, 24)

_font_cache = {}
def font(path, size):
    k = (path, size)
    if k not in _font_cache:
        _font_cache[k] = ImageFont.truetype(path, size)
    return _font_cache[k]

_reshaper = arabic_reshaper.ArabicReshaper(configuration={
    'delete_harakat': False, 'support_ligatures': True, 'delete_tatweel': False})
ARABIC_RE = re.compile(r'[\u0627-\u064A\u066E-\u06D3\u06FA-\u06FC\u06FF]')

def shape_token(tok):
    if ARABIC_RE.search(tok):
        return get_display(_reshaper.reshape(tok))
    return tok  # digits / punctuation / latin digit strings: draw as-is (LTR visual order)

_dummy = ImageDraw.Draw(Image.new('RGB', (8, 8)))
def text_len(shaped, f):
    return _dummy.textlength(shaped, font=f)

# ---------- gradient token rendering ----------
GRADS = {
    'gold':  [(1.0, 0.89, 0.22), (1.0, 0.78, 0.0), (1.0, 0.58, 0.0)],
    'white': [(1.0, 1.0, 1.0), (0.96, 0.97, 1.0), (0.88, 0.90, 0.97)],
    'red':   [(1.0, 0.62, 0.52), (0.95, 0.30, 0.24), (0.85, 0.16, 0.14)],
    'green': [(0.55, 1.0, 0.72), (0.13, 0.77, 0.37), (0.08, 0.62, 0.30)],
    'blue':  [(0.62, 0.80, 1.0), (0.11, 0.39, 1.0), (0.05, 0.28, 0.63)],
    'orange':[(1.0, 0.85, 0.35), (1.0, 0.62, 0.0), (0.95, 0.45, 0.0)],
}
def _gradient_img(w, h, mode):
    stops = GRADS[mode]
    ys = np.linspace(0, 1, h)
    arr = np.zeros((h, w, 3), dtype=np.uint8)
    for c in range(3):
        vals = np.interp(ys, [0, 0.5, 1.0], [s[c] for s in stops])
        arr[:, :, c] = np.tile((vals * 255).astype(np.uint8)[:, None], (1, w))
    return Image.fromarray(arr, 'RGB')

_token_cache = {}
def make_token(tok, fpath, fsize, mode):
    """Returns (img, baseline_off, ink_width, ink_right) ink coords inside img."""
    key = (tok, fpath, fsize, mode)
    if key in _token_cache:
        return _token_cache[key]
    f = font(fpath, fsize)
    shaped = shape_token(tok)
    stroke = max(2, fsize // 18)
    tw = sum(text_len(ch, f) for ch in shaped) if False else _dummy.textlength(shaped, font=f)
    pad = 16
    asc, desc = f.getmetrics()
    img_w = int(math.ceil(tw)) + 2 * pad + 2 * stroke
    img_h = asc + desc + 2 * pad + 2 * stroke
    baseline_off = pad + stroke + asc
    ink_left = pad + stroke
    ink_right = ink_left + tw
    # shadow
    sh = Image.new('RGBA', (img_w, img_h), (0, 0, 0, 0))
    d = ImageDraw.Draw(sh)
    d.text((ink_left, pad + stroke + 5), shaped, font=f, fill=(0, 0, 0, 140),
           stroke_width=stroke + 2, stroke_fill=(0, 0, 0, 140))
    sh = sh.filter(ImageFilter.GaussianBlur(4))
    img = Image.new('RGBA', (img_w, img_h), (0, 0, 0, 0))
    img = Image.alpha_composite(img, sh)
    d = ImageDraw.Draw(img)
    outline = (22, 10, 0, 255) if mode in ('gold', 'orange') else (8, 10, 18, 255)
    d.text((ink_left, pad + stroke), shaped, font=f, fill=outline,
           stroke_width=stroke + 2, stroke_fill=outline)
    mask = Image.new('L', (img_w, img_h), 0)
    dm = ImageDraw.Draw(mask)
    dm.text((ink_left, pad + stroke), shaped, font=f, fill=255,
            stroke_width=stroke, stroke_fill=255)
    grad = _gradient_img(img_w, img_h, mode)
    grad_rgba = grad.convert('RGBA'); grad_rgba.putalpha(mask)
    img = Image.alpha_composite(img, grad_rgba)
    res = (img, baseline_off, tw, ink_right)
    _token_cache[key] = res
    return res

def paste_token(canvas, tok, fpath, fsize, mode, right_x, baseline_y):
    img, boff, tw, ink_right = make_token(tok, fpath, fsize, mode)
    x = int(round(right_x - ink_right)); y = int(round(baseline_y - boff))
    canvas.alpha_composite(img, (x, y))
    return tw

def phrase_width(tokens, spacing):
    tot = 0
    for (tok, fp, fs, mode) in tokens:
        _, _, tw, _ = make_token(tok, fp, fs, mode)
        tot += tw
    return tot + spacing * (len(tokens) - 1)

def fit_tokens(tokens, max_w, spacing):
    tot = phrase_width(tokens, spacing)
    if tot <= max_w:
        return tokens
    sc = max_w / tot
    return [(tok, fp, max(20, int(fs * sc)), mode) for (tok, fp, fs, mode) in tokens]

def draw_phrase(canvas, tokens, cx, baseline_y, spacing=20):
    tot = phrase_width(tokens, spacing)
    right = cx + tot / 2
    for (tok, fp, fs, mode) in tokens:
        tw = paste_token(canvas, tok, fp, fs, mode, right, baseline_y)
        right -= tw + spacing
    return tot

# ---------- glass pill ----------
_rng = np.random.default_rng(42)
def make_pill(w, h, border, radius=44, fill_alpha=198):
    img = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    sh = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(sh)
    d.rounded_rectangle([4, 12, w - 4, h - 4], radius=radius, fill=(0, 0, 0, 130))
    sh = sh.filter(ImageFilter.GaussianBlur(10))
    img = Image.alpha_composite(img, sh)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([3, 3, w - 3, h - 3], radius=radius,
                        fill=DARK + (fill_alpha,), outline=border + (255,), width=4)
    # film grain inside
    arr = np.array(img).astype(np.int16)
    noise = _rng.integers(-9, 10, size=(h, w, 1)).astype(np.int16)
    region = arr[3:h-3, 3:w-3, :3] + noise[3:h-3, 3:w-3, :]
    arr[3:h-3, 3:w-3, :3] = np.clip(region, 0, 255)
    img = Image.fromarray(arr.astype(np.uint8), 'RGBA')
    # rounded mask for sheen clip
    mask = Image.new('L', (w, h), 0)
    dm = ImageDraw.Draw(mask)
    dm.rounded_rectangle([3, 3, w - 3, h - 3], radius=radius, fill=255)
    # top sheen gradient
    sheen_alpha = np.zeros((h, w), dtype=np.uint8)
    grad = np.clip(46 * (1 - np.arange(h) / (h * 0.55)), 0, 46).astype(np.uint8)
    sheen_alpha[:, :] = grad[:, None]
    sheen = Image.new('RGBA', (w, h), (255, 255, 255, 0))
    sheen.putalpha(ImageChops.multiply(Image.fromarray(sheen_alpha, 'L'), mask))
    img = Image.alpha_composite(img, sheen)
    # diagonal sweep (static part of sheen)
    sweep = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    ds = ImageDraw.Draw(sweep)
    ds.polygon([(w * 0.08, 0), (w * 0.34, 0), (w * 0.16, h), (0, h)], fill=(255, 255, 255, 22))
    sweep.putalpha(ImageChops.multiply(sweep.split()[3], mask))
    img = Image.alpha_composite(img, sweep)
    return img

def text_pill(w, h, border, tokens, base_fpath, base_size, spacing=18, radius=44):
    img = make_pill(w, h, border, radius=radius)
    baseline = h // 2 + int(base_size * 0.36)
    draw_phrase(img, tokens, w // 2, baseline, spacing=spacing)
    return img

# ---------- specific elements ----------
def build_brand_bar():
    w, h = 800, 104
    img = make_pill(w, h, GOLD, radius=52)
    # gold bolt icon left of text group
    tokens = [('امداد', F_BLACK, 46, 'white'), ('باتری', F_BLACK, 46, 'white'),
              ('ایرانیان', F_BLACK, 46, 'gold'), ('چابهار', F_BLACK, 46, 'white')]
    tot = phrase_width(tokens, 16)
    group_w = tot + 66
    cx = w // 2 + 24
    baseline = h // 2 + 17
    draw_phrase(img, tokens, cx, baseline, spacing=16)
    # bolt polygon at left end of group
    bx = int(w // 2 - group_w / 2) + 16; by = h // 2
    bolt = [(bx + 22, by - 26), (bx + 2, by + 4), (bx + 16, by + 4), (bx + 8, by + 28), (bx + 30, by - 4), (bx + 17, by - 4)]
    d = ImageDraw.Draw(img)
    d.polygon(bolt, fill=GOLD + (255,), outline=(40, 24, 0, 255))
    return img

def build_emblem(size=260):
    w = h = size
    img = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    sh = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(sh); d.ellipse([8, 16, w - 8, h], fill=(0, 0, 0, 150))
    img = Image.alpha_composite(img, sh.filter(ImageFilter.GaussianBlur(10)))
    d = ImageDraw.Draw(img)
    d.ellipse([6, 6, w - 6, h - 6], fill=DARK + (228,), outline=GOLD + (255,), width=7)
    d.ellipse([24, 24, w - 24, h - 24], outline=BLUE + (200,), width=3)
    cx = w // 2
    bolt = [(cx + 14, 30), (cx - 22, 100), (cx - 2, 100), (cx - 12, 140), (cx + 24, 74), (cx + 3, 74)]
    d.polygon(bolt, fill=GOLD + (255,), outline=(40, 24, 0, 255))
    # texts
    for (tok, fp, fs, mode, base) in [('آذر', F_LALE, 58, 'gold', 182), ('باتری', F_BLACK, 34, 'white', 226)]:
        timg, boff, tw, ink_right = make_token(tok, fp, fs, mode)
        ink_left = ink_right - tw
        x = int(cx - (ink_left + tw / 2)); y = int(base - boff)
        img.alpha_composite(timg, (x, y))
    return img

def build_hero_hook():
    w, h = 1040, 410
    img = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    tokens = [('۲۲۰', F_LALE, 158, 'gold'), ('آمپر', F_LALE, 118, 'gold'),
              ('فشرده', F_LALE, 104, 'white'), ('آذر', F_LALE, 128, 'orange')]
    tokens = fit_tokens(tokens, 990, 22)
    draw_phrase(img, tokens, w // 2, 168, spacing=22)
    # red tag pill
    pill = text_pill(520, 118, RED, [('موجود', F_BLACK, 62, 'gold'), ('شد', F_BLACK, 62, 'white')],
                     F_BLACK, 62, spacing=18, radius=59)
    img.alpha_composite(pill, ((w - 520) // 2, 218))
    return img

def build_factory_tag():
    w, h = 700, 168
    img = make_pill(w, h, GREEN, radius=84)
    d = ImageDraw.Draw(img)
    # seal icon left
    cx, cy, r = 92, h // 2, 54
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=GREEN + (255,), outline=(255, 255, 255, 255), width=5)
    d.line([(cx - 28, cy + 2), (cx - 8, cy + 24), (cx + 30, cy - 26)], fill=(255, 255, 255, 255), width=11, joint='curve')
    tokens = [('فابریک', F_BLACK, 66, 'gold'), ('کارخانه‌ای', F_BLACK, 66, 'white')]
    tot = phrase_width(tokens, 18)
    draw_phrase(img, tokens, (w + 150) // 2 + 30, h // 2 + 24, spacing=18)
    return img

def build_truck_badge():
    w, h = 960, 252
    img = make_pill(w, h, BLUE, radius=52)
    d = ImageDraw.Draw(img)
    # divider
    d.line([(90, 140), (w - 90, 140)], fill=BLUE + (160,), width=3)
    draw_phrase(img, [('اسکانیا', F_LALE, 104, 'gold'), ('،', F_LALE, 90, 'white'), ('دیما', F_LALE, 104, 'white')],
                w // 2, 102, spacing=16)
    # snowflake icon left of line2
    tot2 = phrase_width([('کولر', F_BLACK, 56, 'blue'), ('درجا', F_BLACK, 56, 'white')], 16)
    sx = w // 2 - tot2 // 2 - 58; sy = 184
    for ang in (0, 60, 120):
        a = math.radians(ang)
        dx, dy = 26 * math.cos(a), 26 * math.sin(a)
        d.line([(sx - dx, sy - dy), (sx + dx, sy + dy)], fill=(150, 200, 255, 255), width=5)
    draw_phrase(img, [('کولر', F_BLACK, 56, 'blue'), ('درجا', F_BLACK, 56, 'white')],
                w // 2 + 24, 208, spacing=16)
    return img

def build_span_hero():
    w, h = 1040, 390
    img = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    # glow bracket on top
    glow = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    dg = ImageDraw.Draw(glow)
    x0, x1, y = w // 2 - 270, w // 2 + 270, 42
    dg.line([(x0, y), (x1, y)], fill=GOLD + (255,), width=9)
    dg.line([(x0, y - 20), (x0, y + 22)], fill=GOLD + (255,), width=9)
    dg.line([(x1, y - 20), (x1, y + 22)], fill=GOLD + (255,), width=9)
    dg.polygon([(x0 + 4, y), (x0 + 30, y - 12), (x0 + 30, y + 12)], fill=GOLD + (255,))
    dg.polygon([(x1 - 4, y), (x1 - 30, y - 12), (x1 - 30, y + 12)], fill=GOLD + (255,))
    img = Image.alpha_composite(img, glow.filter(ImageFilter.GaussianBlur(6)))
    img.alpha_composite(glow, (0, 0))
    _sp = fit_tokens([('یک', F_LALE, 168, 'gold'), ('وجب', F_LALE, 168, 'gold'),
                      ('قالب', F_LALE, 108, 'white'), ('باتری', F_LALE, 108, 'white')], 930, 24)
    draw_phrase(img, _sp, w // 2, 222, spacing=24)
    draw_phrase(img, [('۲۲۰', F_BLACK, 92, 'gold'), ('آمپر', F_BLACK, 84, 'gold'), ('توان', F_BLACK, 84, 'white')],
                w // 2, 338, spacing=20)
    return img

def build_compare_green():
    tokens = [('۲۲۰', F_BLACK, 60, 'gold'), ('فشرده', F_BLACK, 60, 'white'),
              ('آذر', F_BLACK, 60, 'gold'), (':', F_BLACK, 60, 'white'),
              ('فیت', F_BLACK, 60, 'green'), ('و', F_BLACK, 60, 'white'),
              ('استاندارد', F_BLACK, 60, 'white')]
    return text_pill(1000, 136, GREEN, tokens, F_BLACK, 60, spacing=15, radius=68)

def build_compare_red():
    tokens = [('۲۲۵', F_BLACK, 60, 'red'), ('معمولی', F_BLACK, 60, 'white'),
              (':', F_BLACK, 60, 'white'), ('جا', F_BLACK, 60, 'white'),
              ('نمی‌شود', F_BLACK, 60, 'red')]
    return text_pill(1000, 136, RED, tokens, F_BLACK, 60, spacing=15, radius=68)

def shear(img, amount):
    w, h = img.size
    nw, nh = w + int(abs(amount) * h) + 30, h + 30
    canvas = Image.new('RGBA', (nw, nh), (0, 0, 0, 0))
    canvas.alpha_composite(img, (15, 15))
    # x' = x + amount*y  via AFFINE (inverse mapping handled by PIL data params)
    return canvas.transform((nw, nh), Image.AFFINE, (1, -amount, amount * h * 0.5, 0, 1, 0),
                            resample=Image.BICUBIC)

def build_wall_220():
    img = Image.new('RGBA', (900, 300), (0, 0, 0, 0))
    draw_phrase(img, fit_tokens([('۲۲۰', F_LALE, 215, 'gold'), ('آمپر', F_LALE, 155, 'gold')], 880, 26), 450, 225, spacing=26)
    return shear(img, 0.10)

def build_wall_azar():
    img = Image.new('RGBA', (880, 260), (0, 0, 0, 0))
    draw_phrase(img, fit_tokens([('آذر', F_LALE, 175, 'gold'), ('باتری', F_LALE, 150, 'white')], 860, 36), 440, 195, spacing=36)
    return shear(img, 0.10)

def build_warning_x():
    s = 380
    img = Image.new('RGBA', (s, s), (0, 0, 0, 0))
    layer = Image.new('RGBA', (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.ellipse([14, 14, s - 14, s - 14], outline=RED + (255,), width=11)
    for (x1, y1, x2, y2) in [(105, 105, 275, 275), (275, 105, 105, 275)]:
        d.line([(x1, y1), (x2, y2)], fill=(40, 4, 4, 255), width=80)
        d.line([(x1, y1), (x2, y2)], fill=RED + (255,), width=56)
        d.line([(x1 - 9, y1 - 9), (x2 - 9, y2 - 9)], fill=(255, 150, 140, 130), width=15)
        for (ex, ey) in [(x1, y1), (x2, y2)]:
            d.ellipse([ex - 28, ey - 28, ex + 28, ey + 28], fill=RED + (255,))
    img.alpha_composite(layer.filter(ImageFilter.GaussianBlur(7)), (0, 4))
    img.alpha_composite(layer, (0, 0))
    return img

def build_cta():
    w, h = 990, 380
    img = make_pill(w, h, GOLD, radius=44, fill_alpha=215)
    draw_phrase(img, [('امداد', F_BLACK, 58, 'white'), ('باتری', F_BLACK, 58, 'white'),
                      ('ایرانیان', F_BLACK, 58, 'gold'), ('چابهار', F_BLACK, 58, 'white')],
                w // 2, 102, spacing=18)
    # gold underline
    d = ImageDraw.Draw(img)
    draw_phrase(img, [('بار', F_XBOLD, 54, 'white'), ('جدید', F_XBOLD, 54, 'white'),
                      ('رسید', F_XBOLD, 54, 'white'), ('•', F_XBOLD, 54, 'gold'),
                      ('ارسال', F_XBOLD, 54, 'gold'), ('شبانه‌روزی', F_XBOLD, 54, 'gold')],
                w // 2, 204, spacing=16)
    # phone (LTR) gradient
    f = font(F_BLACK, 96)
    text = '09378330096'
    tw = _dummy.textlength(text, font=f)
    pad = 14; asc, desc = f.getmetrics()
    pw, ph = int(tw) + 2 * pad, asc + desc + 2 * pad
    mask = Image.new('L', (pw, ph), 0)
    ImageDraw.Draw(mask).text((pad, pad), text, font=f, fill=255)
    grad = _gradient_img(pw, ph, 'gold').convert('RGBA'); grad.putalpha(mask)
    phone_img = Image.new('RGBA', (pw, ph), (0, 0, 0, 0))
    sh = Image.new('RGBA', (pw, ph), (0, 0, 0, 0))
    ImageDraw.Draw(sh).text((pad, pad + 5), text, font=f, fill=(0, 0, 0, 160))
    phone_img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(4)), (0, 0))
    phone_img.alpha_composite(grad, (0, 0))
    baseline = 322
    px = int(w // 2 - pw / 2 + 46); py = int(baseline - (pad + asc))
    img.alpha_composite(phone_img, (px, py))
    # phone icon circle left of number
    icx, icy, r = px - 52, baseline - 38, 36
    d.ellipse([icx - r, icy - r, icx + r, icy + r], fill=GOLD + (255,), outline=(40, 24, 0, 255), width=4)
    try:
        fp = font(F_DEJAVU, 40)
        d.text((icx, icy), '☎', font=fp, fill=(30, 18, 0, 255), anchor='mm')
    except Exception:
        pass
    return img

def load_cutout(name, disp_w):
    im = Image.open(f'assets/cutouts/{name}.png').convert('RGBA')
    r = disp_w / im.width
    return im.resize((disp_w, int(im.height * r)), Image.LANCZOS)

def load_arc(disp_w=1020):
    im = Image.open('assets/cutouts_raw/arc.jpg').convert('RGB')
    arr = np.array(im)
    lum = arr.max(axis=2)
    ys, xs = np.where(lum > 28)
    x0, x1 = max(xs.min() - 30, 0), min(xs.max() + 30, arr.shape[1])
    y0, y1 = max(ys.min() - 30, 0), min(ys.max() + 30, arr.shape[0])
    im = im.crop((x0, y0, x1, y1))
    r = disp_w / im.width
    return im.resize((disp_w, int(im.height * r)), Image.LANCZOS)

# ---------- words / captions ----------
def load_words():
    txt = open('emdad_battery_master_prompt.txt', encoding='utf-8').read()
    out = []
    for a, b, wd in re.findall(r'(\d+\.\d+)\s*->\s*(\d+\.\d+)\s*\|\s*(\S+)', txt):
        out.append((float(a), float(b), wd))
    return out

WORDS = load_words()

def beat_border(t):
    if 8.9 <= t < 17.5: return GREEN
    if 17.5 <= t < 31.3: return (46, 124, 255)
    if 48.0 <= t < 52.1: return RED
    return GOLD

def build_caption(idx):
    # rolling window up to 3 words, break on pause > 0.45s
    start = idx
    while start > 0 and idx - start < 2:
        gap = WORDS[start][0] - WORDS[start - 1][1]
        if gap > 0.45: break
        start -= 1
    toks = WORDS[start:idx + 1]
    n = len(toks)
    base = 68 if n == 1 else (62 if n == 2 else 56)
    act_size = int(base * 1.30)
    specs = []
    for j, (a, b, wd) in enumerate(toks):
        active = (j == n - 1)
        specs.append((wd, F_BLACK, act_size if active else base, 'gold' if active else 'white'))
    spacing = 26
    tot = phrase_width(specs, spacing)
    has_azar = any(wd == 'آذر' for _, _, wd in toks)
    pad_right = 46; pad_left = 132 if has_azar else 46
    w = int(tot + pad_right + pad_left); h = 184
    img = make_pill(w, h, beat_border(WORDS[idx][0]), radius=40, fill_alpha=196)
    baseline = h // 2 + int(act_size * 0.37)
    right = w - pad_right
    for (wd, fp, fs, mode) in specs:
        tw = paste_token(img, wd, fp, fs, mode, right, baseline)
        if mode == 'gold':
            d = ImageDraw.Draw(img)
            d.rounded_rectangle([right - tw, baseline + 16, right, baseline + 26], radius=5, fill=GOLD + (235,))
        right -= tw + spacing
    return img, has_azar

print(f'[init] {len(WORDS)} words', flush=True)
CAPTIONS = [build_caption(i) for i in range(len(WORDS))]
print('[init] captions built', flush=True)

ELEMENTS = {
    'brand': build_brand_bar(),
    'emblem': build_emblem(),
    'hero_hook': build_hero_hook(),
    'factory': build_factory_tag(),
    'truck_badge': build_truck_badge(),
    'span': build_span_hero(),
    'green_pill': build_compare_green(),
    'red_pill': build_compare_red(),
    'wall220': build_wall_220(),
    'wallazar': build_wall_azar(),
    'warnx': build_warning_x(),
    'cta': build_cta(),
    'truck': load_cutout('truck', 430),
    'turbine': load_cutout('turbine', 280),
    'caliper': load_cutout('caliper', 470),
    'pallet': load_cutout('pallet', 390),
    'arc': load_arc(1020),
}
print('[init] elements built', flush=True)

# ---------- animation helpers ----------
def ease_out_back(u):
    u = max(0.0, min(1.0, u)); c1 = 1.70158; c3 = c1 + 1
    return 1 + c3 * (u - 1) ** 3 + c1 * (u - 1) ** 2

def pop(t, start, dur=0.38):
    if t < start: return 0.0, 0.0
    u = (t - start) / dur
    scale = 0.55 + 0.45 * ease_out_back(u)
    alpha = min(1.0, (t - start) / 0.12)
    return scale, alpha

def fade_out(t, end, dur=0.35):
    if t < end - dur: return 1.0
    return max(0.0, (end - t) / dur)

def paste_el(base, elem, x, y, scale=1.0, alpha=1.0, rotate=0):
    if alpha <= 0.01 or scale <= 0: return
    e = elem
    if rotate:
        e = e.rotate(rotate, resample=Image.BICUBIC, expand=False)
    if abs(scale - 1.0) > 0.002:
        e = e.resize((max(1, int(e.width * scale)), max(1, int(e.height * scale))), Image.LANCZOS)
    if alpha < 0.99:
        e = e.copy()
        a = e.split()[3].point(lambda v: int(v * alpha))
        e.putalpha(a)
    base.paste(e, (int(x), int(y)), e)

def paste_cutout(base, elem, x, y, scale=1.0, alpha=1.0, rotate=0):
    if alpha <= 0.01 or scale <= 0: return
    e = elem
    if rotate:
        e = e.rotate(rotate, resample=Image.BICUBIC, expand=False)
    if abs(scale - 1.0) > 0.002:
        e = e.resize((max(1, int(e.width * scale)), max(1, int(e.height * scale))), Image.LANCZOS)
    sh_a = e.split()[3].filter(ImageFilter.GaussianBlur(7)).point(lambda v: int(v * 0.42 * alpha))
    shadow = Image.new('RGBA', e.size, (0, 0, 0, 0)); shadow.putalpha(sh_a)
    base.paste(shadow, (int(x) + 12, int(y) + 16), shadow)
    paste_el(base, elem, x, y, scale, alpha, rotate)

def punch_scale(t, at, amp=0.10):
    dt = t - at
    if dt < 0 or dt > 0.7: return 1.0
    return 1.0 + amp * math.exp(-dt / 0.18) * (1 if dt < 0.05 else math.exp(-0.0)) * (1.0 if dt < 0.05 else 1.0) if dt >= 0 else 1.0

# ---------- camera ----------
ZOOM_KEYS = [(0, 1.02), (7, 1.13), (7.1, 1.06), (17, 1.12), (31, 1.22), (32, 1.16),
             (40, 1.10), (52, 1.12), (55, 1.04), (64.14, 1.16)]
PUNCHES = [(4.92, 0.07, 11), (8.93, 0.04, 7), (13.98, 0.04, 7), (24.80, 0.08, 13),
           (35.43, 0.09, 15), (37.47, 0.10, 15), (48.03, 0.09, 15), (51.21, 0.15, 24), (55.04, 0.05, 9)]
LEAKS = [(7.03, (255, 180, 60)), (17.54, (70, 140, 255)), (31.95, (255, 180, 60)),
         (40.19, (70, 140, 255)), (51.56, (255, 90, 60)), (55.04, (255, 180, 60)), (60.20, (255, 200, 80))]

def base_zoom(t):
    if t <= ZOOM_KEYS[0][0]: return ZOOM_KEYS[0][1]
    for i in range(len(ZOOM_KEYS) - 1):
        t0, z0 = ZOOM_KEYS[i]; t1, z1 = ZOOM_KEYS[i + 1]
        if t0 <= t <= t1:
            return z0 + (z1 - z0) * (t - t0) / max(t1 - t0, 1e-6)
    return ZOOM_KEYS[-1][1]

def punch_env(dt):
    if dt < 0: return 0.0
    if dt < 0.06: return dt / 0.06
    return math.exp(-(dt - 0.06) / 0.16)

def camera(t):
    z = base_zoom(t)
    shx = shy = 0.0; flash = 0.0
    for (at, amp, px) in PUNCHES:
        dt = t - at
        if 0 <= dt < 0.9:
            z += amp * punch_env(dt)
            shx += px * math.exp(-dt / 0.14) * math.sin(dt * 85)
            shy += px * 0.7 * math.exp(-dt / 0.14) * math.cos(dt * 78)
            flash += amp * 1.6 * math.exp(-dt / 0.07)
    flash = min(flash, 0.30)
    cx = 360 + 16 * math.sin(t * 0.35) + shx
    cy = 640 + 20 * math.sin(t * 0.27 + 1.0) + shy
    return z, cx, cy, flash

# tone LUT: gamma 0.94 + contrast
_xs = np.arange(256, dtype=np.float32) / 255.0
_tone = np.clip((np.power(_xs, 0.94) - 0.5) * 1.09 + 0.515, 0, 1)
TONE_LUT = (_tone * 255).astype(np.uint8).reshape(256, 1)

# vignette (uint8 3ch for cv2.multiply)
_yy, _xx = np.mgrid[0:H, 0:W].astype(np.float32)
_cx, _cy = W / 2, H / 2
_dist = np.sqrt(((_xx - _cx) / _cx) ** 2 + ((_yy - _cy) / _cy) ** 2) / math.sqrt(2)
VIG = np.clip(1.0 - 0.24 * np.power(_dist, 2.2), 0, 1)
VIG3 = np.repeat((VIG * 255).astype(np.uint8)[:, :, None], 3, axis=2)
DIAG = ((_xx / W) + (_yy / H)) / 2.0

def grade_and_move(src_rgb, t):
    sh, sw = src_rgb.shape[:2]  # 1280, 720
    z, cx, cy, flash = camera(t)
    cw, ch = sw / z, sh / z
    x0 = int(np.clip(cx - cw / 2, 0, sw - cw)); y0 = int(np.clip(cy - ch / 2, 0, sh - ch))
    x1, y1 = int(x0 + cw), int(y0 + ch)
    crop = src_rgb[y0:y1, x0:x1].copy()
    # --- pro grade on crop ---
    f = crop.astype(np.float32)
    gray = (0.299 * f[:, :, 0] + 0.587 * f[:, :, 1] + 0.114 * f[:, :, 2])[:, :, None]
    f = f + (f - gray) * 0.19  # saturation 1.19
    f[:, :, 2] += (1 - gray[:, :, 0] / 255.0) * 7.0   # cool shadows
    f[:, :, 0] += (1 - gray[:, :, 0] / 255.0) * 2.0
    f = np.clip(f, 0, 255).astype(np.uint8)
    f = cv2.LUT(f, TONE_LUT)
    f = f.astype(np.float32)
    f[:, :, 0] *= 1.035; f[:, :, 1] *= 1.01; f[:, :, 2] *= 0.95  # warm / gold separation
    f = np.clip(f, 0, 255).astype(np.uint8)
    # upscale
    img = cv2.resize(f, (W, H), interpolation=cv2.INTER_LANCZOS4)
    # chromatic edge pop right after punch
    for (at, amp, px) in PUNCHES:
        dt = t - at
        if 0 <= dt < 0.13:
            img[:, :, 0] = np.roll(img[:, :, 0], 3, axis=1)
            img[:, :, 2] = np.roll(img[:, :, 2], -3, axis=1)
            break
    # unsharp clarity
    blur = cv2.GaussianBlur(img, (0, 0), 1.1)
    img = cv2.addWeighted(img, 1.45, blur, -0.45, 0)
    # vignette
    img = cv2.multiply(img, VIG3, scale=1.0/255.0)
    # flash
    if flash > 0.012:
        add = (np.array([255, 214, 120], dtype=np.float32) * flash)
        img = np.clip(img.astype(np.float32) + add, 0, 255).astype(np.uint8)
    # light leaks
    for (at, col) in LEAKS:
        dt = t - at
        if 0 <= dt <= 0.7:
            u = dt / 0.7
            centre = u * 1.25 - 0.12
            inten = math.sin(math.pi * u) * 0.34 * np.exp(-(((DIAG - centre) / 0.17) ** 2))
            add = inten[:, :, None] * np.array(col, dtype=np.float32)[None, None, :]
            img = np.clip(img.astype(np.float32) + add, 0, 255).astype(np.uint8)
            break
    return img

def current_word_idx(t):
    idx = -1
    for i, (a, b, wd) in enumerate(WORDS):
        if a <= t: idx = i
        else: break
    return idx

def compose(src_rgb, t):
    frame = grade_and_move(src_rgb, t)
    base = Image.fromarray(frame, 'RGB').convert('RGBA')

    # --- wall tracked texts (55-64) ---
    if t >= 55.0:
        s, a = pop(t, 55.04, 0.5)
        a *= fade_out(t, 64.2, 0.4)
        drift = (t - 55.0) * 5
        e1 = ELEMENTS['wall220']; e2 = ELEMENTS['wallazar']
        paste_el(base, e1, 540 - e1.width // 2 - drift, 172, s, a)
        paste_el(base, e2, 540 - e2.width // 2 - drift, 462, s, a)

    # --- brand bar (hook + factory) ---
    if 0.5 <= t < 15.2:
        e = ELEMENTS['brand']
        u = min(1.0, (t - 0.5) / 0.35)
        y = int(42 - (1 - u) * 30)
        paste_el(base, e, 540 - e.width // 2, y, 1.0, u * fade_out(t, 15.2, 0.3))

    # --- emblem top-to-bottom drop (0.55-7.3) ---
    if 0.55 <= t < 7.3:
        e = ELEMENTS['emblem']
        disp_w = 208
        land_t = 1.32; y_land = 150
        if t < land_t:
            p = (t - 0.55) / (land_t - 0.55)
            y = -290 + (y_land + 290) * p * p
            sc = 1.0
        else:
            dt = t - land_t
            y = y_land - 13 * math.exp(-dt * 4.5) * math.sin(dt * 15) if dt < 1.2 else y_land
            sc = 1.0 + 0.16 * math.exp(-dt * 3.5) * math.cos(dt * 10)
        paste_el(base, e, 1080 - disp_w - 18, int(y) - 26,
                 sc * (disp_w / e.width), fade_out(t, 7.3, 0.35))

    # --- hero hook ---
    if t >= 0.45:
        s, a = pop(t, 0.45, 0.45)
        a *= fade_out(t, 7.2, 0.35)
        if a > 0.02:
            e = ELEMENTS['hero_hook']
            paste_el(base, e, (W - e.width * s) // 2 if s != 1 else (W - e.width) // 2,
                     int(262 + (1 - s) * 60), s * (1 + 0.05 * punch_env(t - 4.92) if t >= 4.92 else 1.0), a)

    # --- factory tag ---
    if t >= 8.85:
        s, a = pop(t, 8.93, 0.4)
        a *= fade_out(t, 15.6, 0.35)
        if a > 0.02:
            e = ELEMENTS['factory']
            paste_el(base, e, (W - e.width) // 2, 208, s, a)

    # --- truck badge + cutouts ---
    if t >= 17.3:
        s, a = pop(t, 17.54, 0.42)
        a *= fade_out(t, 31.3, 0.35)
        if a > 0.02:
            e = ELEMENTS['truck_badge']
            paste_el(base, e, (W - e.width) // 2, 198, s, a)
    if t >= 17.54:
        a = fade_out(t, 31.3, 0.4)
        s, ap = pop(t, 17.54, 0.45)
        a *= ap
        if a > 0.02:
            bob = 7 * math.sin(t * 2.1)
            ew = int(ELEMENTS['truck'].width * s)
            paste_cutout(base, ELEMENTS['truck'], 1080 - ew - 28, int(452 + bob), s * punch_scale(t, 24.80, 0.09), a)
            # turbine (spinning)
            ang = ((t - 17.54) * 100) % 360
            paste_cutout(base, ELEMENTS['turbine'], 36, int(470 + bob * 0.7), s, a, rotate=ang)

    # --- hand-span hero + caliper + arc ---
    if t >= 34.0:
        a = fade_out(t, 39.3, 0.35)
        s, ap = pop(t, 34.06, 0.4)
        if a * ap > 0.02:
            ew = int(ELEMENTS['caliper'].width * s)
            paste_cutout(base, ELEMENTS['caliper'], 42, int(640 + 6 * math.sin(t * 2.0)), s, a * ap)
    if t >= 34.7:
        s, a = pop(t, 35.0, 0.42)
        a *= fade_out(t, 39.3, 0.35)
        if a > 0.02:
            e = ELEMENTS['span']
            paste_el(base, e, (W - e.width) // 2, 178, s * punch_scale(t, 35.43, 0.07), a)
    if 37.47 <= t < 39.2:
        # golden arc, screen blend with electric flicker
        arr = np.array(base.convert('RGB')).astype(np.float32)
        arc = ELEMENTS['arc']
        flick = 0.82 + 0.18 * math.sin(t * 47) * math.sin(t * 31)
        sc_, _a = pop(t, 37.47, 0.25)
        aw = max(1, int(arc.width * sc_)); ah = max(1, int(arc.height * sc_))
        arc_r = arc.resize((aw, ah), Image.LANCZOS) if sc_ != 1.0 else arc
        x0, y0 = (W - aw) // 2, 800
        region = arr[y0:y0 + ah, x0:x0 + aw]
        av = np.array(arc_r).astype(np.float32) * flick
        blended = 255 - (255 - region) * (255 - av) / 255.0
        arr[y0:y0 + ah, x0:x0 + aw] = blended
        base = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), 'RGB').convert('RGBA')

    # --- comparison pills ---
    if t >= 40.1:
        s, a = pop(t, 40.19, 0.4)
        a *= fade_out(t, 52.1, 0.3)
        if a > 0.02:
            e = ELEMENTS['green_pill']
            paste_el(base, e, (W - e.width) // 2, 178, s, a)
    if t >= 47.9:
        s, a = pop(t, 48.03, 0.38)
        a *= fade_out(t, 52.1, 0.3)
        if a > 0.02:
            e = ELEMENTS['red_pill']
            paste_el(base, e, (W - e.width) // 2, 328, s * punch_scale(t, 48.03, 0.08), a)
    if t >= 51.15:
        s, a = pop(t, 51.21, 0.3)
        a *= fade_out(t, 52.1, 0.25)
        if a > 0.02:
            e = ELEMENTS['warnx']
            paste_el(base, e, 1080 - int(e.width * s * 0.82) - 36, 468, s * 0.82, a)

    # --- pallet cutout (تعداد بالا) ---
    if t >= 58.3:
        s, ap = pop(t, 58.42, 0.42)
        a = ap * fade_out(t, 60.15, 0.3)
        if a > 0.02:
            ew = int(ELEMENTS['pallet'].width * s)
            paste_cutout(base, ELEMENTS['pallet'], 1080 - ew - 30, int(640 + 6 * math.sin(t * 1.8)), s, a)

    # --- word-by-word captions (until CTA) ---
    idx = current_word_idx(t)
    if idx >= 0 and t < 60.15:
        cap, has_azar = CAPTIONS[idx]
        # pop-in right at word start
        wstart = WORDS[idx][0]
        s, a = pop(t, wstart, 0.22)
        a = min(1.0, (t - wstart) / 0.07) if t >= wstart else 0.0
        s = 0.92 + 0.08 * s if s else 0.92
        # dim during long pauses after the word ends
        wend = WORDS[idx][1]
        if t > wend + 0.55:
            a *= max(0.0, 1.0 - (t - wend - 0.55) / 0.7)  # fade out through long pauses, never rush ahead
        a *= fade_out(t, 60.15, 0.3)
        if a > 0.03:
            cx0 = (W - cap.width) // 2; cy0 = 1492
            paste_el(base, cap, cx0, cy0, s, a)
            if has_azar and a > 0.3:
                emb = ELEMENTS['emblem'].resize((104, 104), Image.LANCZOS)
                paste_el(base, emb, cx0 + 16, cy0 + 40, 1.0, a)

    # --- CTA card ---
    if t >= 60.15:
        e = ELEMENTS['cta']
        u = min(1.0, (t - 60.15) / 0.65)
        eu = 1 - (1 - u) ** 3
        s = 0.92 + 0.08 * ease_out_back(u)
        y = int(1920 - (1920 - 1325) * eu)
        paste_el(base, e, int((W - e.width * s) / 2) if s != 1 else (W - e.width) // 2, y, s, min(1.0, u * 2))

        # moving light sweep across the card
        if u > 0.5:
            sw = int(((t - 60.8) * 260) % 1400) 
            band = Image.new('RGBA', (260, 380), (0, 0, 0, 0))
            bd = ImageDraw.Draw(band)
            bd.polygon([(60, 0), (150, 0), (70, 380), (0, 380)], fill=(255, 255, 255, 34))
            bx = int((W - e.width) // 2) + sw - 260
            paste_el(base, band, bx, y, 1.0, 0.9)

    return np.array(base.convert('RGB'))

# ---------- preview ----------
def get_frame_at(t):
    cmd = [FF, '-hide_banner', '-loglevel', 'error', '-ss', str(t), '-i', SRC,
           '-frames:v', '1', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-']
    out = subprocess.run(cmd, capture_output=True).stdout
    arr = np.frombuffer(out, dtype=np.uint8)
    if arr.size < 720 * 1280 * 3:
        arr = np.pad(arr, (0, 720 * 1280 * 3 - arr.size))
    return arr.reshape(1280, 720, 3)

def do_preview(times):
    os.makedirs('preview', exist_ok=True)
    for t in times:
        fr = get_frame_at(t)
        comp = compose(fr, t)
        cv2.imwrite(f'preview/frame_{t:05.2f}.jpg', cv2.cvtColor(comp, cv2.COLOR_RGB2BGR))
        print(f'preview {t}', flush=True)

def do_render():
    out = 'emdad_battery_final_video.mp4'
    cmd = [FF, '-y', '-hide_banner', '-loglevel', 'error',
           '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{W}x{H}', '-r', str(FPS), '-i', '-',
           '-an', '-c:v', 'libx264', '-preset', 'medium', '-crf', '20',
           '-maxrate', '2700k', '-bufsize', '5400k', '-pix_fmt', 'yuv420p', out]
    enc = subprocess.Popen(cmd, stdin=subprocess.PIPE)
    dec_cmd = [FF, '-hide_banner', '-loglevel', 'error', '-i', SRC,
               '-vf', f'fps={FPS}', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-']
    dec = subprocess.Popen(dec_cmd, stdout=subprocess.PIPE)
    frame_bytes = 720 * 1280 * 3
    i = 0
    try:
        while True:
            raw = dec.stdout.read(frame_bytes)
            if len(raw) < frame_bytes:
                break
            t = i / FPS
            fr = np.frombuffer(raw, dtype=np.uint8).reshape(1280, 720, 3)
            comp = compose(fr, t)
            enc.stdin.write(comp.tobytes())
            i += 1
            if i % 150 == 0:
                print(f'[render] frame {i} t={t:.1f}s', flush=True)
    finally:
        dec.stdout.close(); dec.wait()
        enc.stdin.close(); enc.wait()
    print(f'[render] done {i} frames -> {out}', flush=True)

if __name__ == '__main__':
    if len(sys.argv) > 1 and sys.argv[1] == '--preview':
        times = [float(x) for x in sys.argv[2].split(',')]
        do_preview(times)
    elif len(sys.argv) > 1 and sys.argv[1] == '--render':
        do_render()
    else:
        print('usage: --preview t1,t2 | --render')
