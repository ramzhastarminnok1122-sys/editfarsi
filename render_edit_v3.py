#!/usr/bin/env python3
"""
Emdad Battery Iranian — Reel v2 (strict-rule edition)
Rules implemented:
 1) Subtitles ONLY from emdad_battery_rough_cut_fas.srt (exact cue text/timing,
    no guessed timestamps, no rewritten old word-map).
 2) Luxury uploaded backgrounds: subtitle carbon plate, graphite top plates,
    full-screen vertical outro background. ColakFAnum font (HarfBuzz-shaped).
 3) Key icons ONE at a time, only on the SRT cue containing the keyword,
    bottom beside the subtitle box, ~60deg tilted entry along a 60deg diagonal,
    glint + smooth float + micro-tilt, soft fade/scale exit before next icon.
 4) Clean modern transitions (short whip blur, micro-zoom 1.00->1.04 per shot,
    subtle flash dip) — no busy effects.
Modes: --preview t1,t2,... | --render
"""
import sys, os, re, math, subprocess
import numpy as np
import cv2
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import imageio_ffmpeg
from colak_text import make_text, text_width, metrics

FF = imageio_ffmpeg.get_ffmpeg_exe()
W, H = 1080, 1920
FPS = 30
SRC = 'emdad_battery_rough_cut.mp4'
SRT_PATH = 'emdad_battery_rough_cut_fas.srt'
DUR = 64.134

# Set this to the shop's exact website address to render it on the outro.
# None (left unset) -> outro shows the verified service line instead.
# (No website address exists in the repo/footage; never invent one.)
WEBSITE_TEXT = None

COLAK = 'assets/fonts/ColakFAnum.ttf'
F_DEJAVU = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
GOLD = (255, 200, 0); GREEN = (34, 197, 94); RED = (229, 57, 53)

# ---------- SRT (authoritative) ----------
def parse_srt(path):
    txt = open(path, encoding='utf-8').read().strip()
    cues = []
    for block in re.split(r'\n\s*\n', txt):
        lines = block.strip().splitlines()
        if len(lines) < 2:
            continue
        m = re.match(r'(\d+):(\d+):(\d+)[,.](\d+)\s*-->\s*(\d+):(\d+):(\d+)[,.](\d+)', lines[1])
        if not m:
            continue
        g = [int(x) for x in m.groups()]
        start = g[0] * 3600 + g[1] * 60 + g[2] + g[3] / 1000.0
        end = g[4] * 3600 + g[5] * 60 + g[6] + g[7] / 1000.0
        cues.append({'n': int(lines[0]), 'start': start, 'end': end, 'lines': lines[2:]})
    return cues

CUES = parse_srt(SRT_PATH)
print(f'[srt] {len(CUES)} cues loaded', flush=True)

# ---------- SRT cleanup (Rule: no non-speech tags in subtitles) ----------
def clean_line(line):
    line = re.sub(r'\[[^\]]*\]', '', line)          # [صدای محیط] / [صدای موتور] / [مکث]
    line = re.sub(r'\([^)]*\)', '', line)
    line = re.sub(r'\s+', ' ', line).strip()
    return line

for _cue in CUES:
    _cue['lines'] = [clean_line(ln) for ln in _cue['lines'] if clean_line(ln)]
# User-corrected final sentence (overrides the ASR garble in the SRT):
for _cue in CUES:
    if _cue['n'] == 14:
        _cue['lines'] = ['براتون تعداد بالا شارژ کردیم.', 'در خدمت شما هستیم']

# ---------- background plates ----------
def load_bg(path):
    return Image.open(path).convert('RGB')

BG_SUB = load_bg('assets/backgrounds/subtitle_carbon_gold_blue.jpg')
BG_TOP = load_bg('assets/backgrounds/top_graphite_gold.jpg')
BG_OUTRO = load_bg('assets/backgrounds/outro_vertical_luxury.jpg').resize((W, H), Image.LANCZOS).convert('RGBA')

def make_plate(bg, w, h, radius=38, shadow_pad=28):
    """Whole bg image squeezed into plate (keeps its frame/border), rounded
    corners + soft shadow. Returns RGBA with shadow padding included."""
    plate = bg.resize((w, h), Image.LANCZOS).convert('RGBA')
    mask = Image.new('L', (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle([2, 2, w - 3, h - 3], radius=radius, fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(2))
    plate.putalpha(mask)
    canvas = Image.new('RGBA', (w + 2 * shadow_pad, h + 2 * shadow_pad), (0, 0, 0, 0))
    sh = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    sh.putalpha(mask.filter(ImageFilter.GaussianBlur(9)).point(lambda v: int(v * 0.55)))
    black = Image.new('RGBA', (w, h), (0, 0, 0, 255)); black.putalpha(sh.split()[3])
    canvas.alpha_composite(black, (shadow_pad, shadow_pad + 7))
    canvas.alpha_composite(plate, (shadow_pad, shadow_pad))
    return canvas, shadow_pad

def paste_centered(canvas, elem, cx, baseline_y):
    """elem = (img, baseline_in_img, ink_w, ink_left) from make_text."""
    img, boff, tw, ileft = elem
    x = int(round(cx - tw / 2 - ileft)); y = int(round(baseline_y - boff))
    canvas.alpha_composite(img, (x, y))

# ---------- full-width subtitle sidebar (92% width, exactly centred text) ----------
SUB_PLATE_W = 994          # 92% of 1080 -> 43px margins each side
SUB_PAD_V = 40             # equal top/bottom padding
SUB_Y_BOTTOM = 1690        # bottom of the plate canvas (incl. shadow pad)

def build_subtitle_display(lines):
    size = 60
    while size > 50 and max(text_width(ln, size) for ln in lines) > 872:
        size -= 2
    asc, desc = metrics(size)
    line_h = int(size * 1.5)
    visual_h = (len(lines) - 1) * line_h + asc + desc
    plate_h = visual_h + 2 * SUB_PAD_V
    plate, pad = make_plate(BG_SUB, SUB_PLATE_W, plate_h, radius=36)
    text_layer = Image.new('RGBA', plate.size, (0, 0, 0, 0))
    top_offset = (plate_h - visual_h) / 2.0
    baseline = pad + top_offset + asc
    for ln in lines:
        el = make_text(ln, size, 'white', stroke=2, shadow_alpha=100)
        paste_centered(text_layer, el, text_layer.width // 2, baseline)
        baseline += line_h
    return {'plate': plate, 'text': text_layer, 'plate_h': plate_h, 'pad': pad, 'size': size,
            'bg_top': SUB_Y_BOTTOM - plate.height + pad}

# Display events: one per SRT cue, except cue 14 which is split so the final
# line «در خدمت شما هستیم» appears at its measured speech onset (~62.82s,
# after the muted stray-sound gap) instead of from the cue start.
DISPLAYS = []
for cue in CUES:
    if cue['n'] == 14:
        dA = build_subtitle_display([cue['lines'][0]]); dA.update(start=cue['start'], end=60.90, cue=14)
        dB = build_subtitle_display([cue['lines'][1]]); dB.update(start=62.82, end=cue['end'], cue=14)
        DISPLAYS.extend([dA, dB])
    else:
        d = build_subtitle_display(cue['lines']); d.update(start=cue['start'], end=cue['end'], cue=cue['n'])
        DISPLAYS.append(d)
print('[init] subtitle sidebars built', flush=True)

# ---------- key-icon events (one at a time, at the spoken keyword) ----------
# The SRT is cue-level, so the keyword instant inside a cue is derived
# proportionally from its character position (text/timings untouched).
ICON_KEYWORD = {2: ('factory', 'فابریکی'), 3: ('factory', 'کارخونه'),
                4: ('turbine', 'کولر درجا'), 5: ('azar', 'آذر'),
                6: ('turbine', 'کولر درجا'), 7: ('truck', 'اسکانی'),
                9: ('caliper', 'وجه'), 10: ('arc', '220'),
                11: ('turbine', 'کولر درجا'), 12: ('warnx', '225'),
                13: ('warnx', 'جا نمیشن'), 14: ('pallet', 'تعداد بالا')}
ICON_DUR = 1.9
ICON_CORNER = {'factory': 'right', 'azar': 'left', 'turbine': 'left', 'truck': 'right',
               'caliper': 'left', 'arc': 'right', 'warnx': 'left', 'pallet': 'right'}

def _cue_bg_top(n):
    for d in DISPLAYS:
        if d['cue'] == n:
            return d['bg_top']
    return DISPLAYS[0]['bg_top']

_raw_events = []
for cue in CUES:
    if cue['n'] in ICON_KEYWORD:
        name, kw = ICON_KEYWORD[cue['n']]
        joined = ' '.join(cue['lines'])
        idx = joined.find(kw)
        frac = (idx / max(len(joined), 1)) if idx >= 0 else 0.0
        t0 = cue['start'] + frac * (cue['end'] - cue['start'])
        _raw_events.append({'name': name, 'start': t0, 'end': t0 + ICON_DUR, 'top_y': _cue_bg_top(cue['n'])})
_raw_events.sort(key=lambda e: e['start'])
ICON_EVENTS = []
for ev in _raw_events:
    if ICON_EVENTS and ICON_EVENTS[-1]['name'] == ev['name'] and ev['start'] - ICON_EVENTS[-1]['end'] <= 0.8:
        ICON_EVENTS[-1]['end'] = max(ICON_EVENTS[-1]['end'], ev['end'])  # same icon continues
    else:
        ICON_EVENTS.append(dict(ev))
for i in range(len(ICON_EVENTS) - 1):
    nxt = ICON_EVENTS[i + 1]
    if nxt['name'] != ICON_EVENTS[i]['name'] and ICON_EVENTS[i]['end'] > nxt['start'] - 0.20:
        ICON_EVENTS[i]['end'] = max(ICON_EVENTS[i]['start'] + 0.9, nxt['start'] - 0.20)
print('[icons]', [(e['name'], round(e['start'], 2), round(e['end'], 2)) for e in ICON_EVENTS], flush=True)

# ---------- top plates (graphite) ----------
def tokens_row_width(specs, spacing):
    tot = 0
    for (txt, sz, mode) in specs:
        tot += text_width(txt, sz)
    return tot + spacing * (len(specs) - 1)

def draw_tokens(canvas, specs, cx, baseline_y, spacing=18):
    """specs logical order (first = rightmost). Returns total width."""
    tot = tokens_row_width(specs, spacing)
    right_ink = cx + tot / 2
    for (txt, sz, mode) in specs:
        el = make_text(txt, sz, mode, stroke=2, shadow_alpha=90, glow_alpha=32 if mode != 'white' else 0)
        img, boff, tw, ileft = el
        x = int(round(right_ink - tw - ileft)); y = int(round(baseline_y - boff))
        canvas.alpha_composite(img, (x, y))
        right_ink -= tw + spacing
    return tot

def build_brand_bar():
    pw, ph = 990, 148
    plate, pad = make_plate(BG_TOP, pw, ph, radius=30)
    specs = [('امداد', 56, 'white'), ('باتری', 56, 'white'), ('ایرانیان', 56, 'gold'), ('چابهار', 56, 'blue')]
    # bolt icon at visual left of the text group
    tot = tokens_row_width(specs, 16)
    cx = plate.width // 2 + 26
    draw_tokens(plate, specs, cx, pad + ph // 2 + 20, spacing=16)
    d = ImageDraw.Draw(plate)
    bx = int(cx - tot / 2 - 52); by = pad + ph // 2
    bolt = [(bx + 20, by - 27), (bx + 2, by + 4), (bx + 15, by + 4), (bx + 7, by + 28), (bx + 28, by - 4), (bx + 16, by - 4)]
    d.polygon(bolt, fill=GOLD + (255,), outline=(40, 24, 0, 255))
    return plate

def build_hook_headline():
    pw, ph = 1010, 300
    plate, pad = make_plate(BG_TOP, pw, ph, radius=34)
    specs = [('220', 96, 'gold'), ('آمپر', 96, 'gold'), ('فشرده', 88, 'white'), ('آذر', 96, 'red')]
    # fit to plate width
    while tokens_row_width(specs, 20) > pw - 90:
        specs = [(t, max(40, int(s * 0.94)), m) for (t, s, m) in specs]
    draw_tokens(plate, specs, plate.width // 2, pad + 128, spacing=20)
    el = make_text('موجود شد', 54, 'green', stroke=2, shadow_alpha=90, glow_alpha=30)
    paste_centered(plate, el, plate.width // 2, pad + 225)
    return plate

def build_disc(size, border, draw_fn):
    img = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    sh = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(sh); d.ellipse([10, 18, size - 10, size - 2], fill=(0, 0, 0, 150))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(10)), (0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([6, 6, size - 6, size - 6], fill=(11, 14, 24, 238), outline=border + (255,), width=6)
    draw_fn(img, d, size)
    return img

def build_factory_disc():
    def fn(img, d, s):
        cx = cy = s // 2; r = int(s * 0.30)
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=GREEN + (255,), outline=(255, 255, 255, 255), width=6)
        d.line([(cx - int(r * 0.55), cy + 2), (cx - int(r * 0.16), cy + int(r * 0.45)),
                (cx + int(r * 0.58), cy - int(r * 0.5))], fill=(255, 255, 255, 255), width=15, joint='curve')
    return build_disc(230, GREEN, fn)

def build_azar_disc():
    def fn(img, d, s):
        cx = s // 2
        bolt = [(cx + 13, 30), (cx - 20, 92), (cx - 2, 92), (cx - 11, 132), (cx + 22, 68), (cx + 3, 68)]
        d.polygon(bolt, fill=GOLD + (255,), outline=(40, 24, 0, 255))
        e1 = make_text('آذر', 66, 'gold', stroke=2, shadow_alpha=70)
        paste_centered(img, e1, cx, 182)
        e2 = make_text('باتری', 42, 'white', stroke=2, shadow_alpha=70)
        paste_centered(img, e2, cx, 228)
    return build_disc(260, GOLD, fn)

def build_warnx_disc():
    def fn(img, d, s):
        cx = cy = s // 2; a = int(s * 0.24)
        for (x1, y1, x2, y2) in [(cx - a, cy - a, cx + a, cy + a), (cx + a, cy - a, cx - a, cy + a)]:
            d.line([(x1, y1), (x2, y2)], fill=(50, 5, 5, 255), width=52)
            d.line([(x1, y1), (x2, y2)], fill=RED + (255,), width=36)
            d.line([(x1 - 6, y1 - 6), (x2 - 6, y2 - 6)], fill=(255, 150, 140, 120), width=10)
    return build_disc(230, RED, fn)

def build_outro_block():
    """Centered block over the outro background (1080 wide canvas):
    real Azar logo, multicolour brand line, official-red accent rule,
    charcoal Azar sponsor pill (red #E5242B), headline, phone."""
    img = Image.new('RGBA', (W, 1150), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    AZAR_RED = (229, 36, 43)
    # real Azar logo (uploaded file, transparent circle)
    logo = Image.open('assets/logos/azar_logo.png').convert('RGBA').resize((185, 185), Image.LANCZOS)
    img.alpha_composite(logo, ((W - 185) // 2, 6))
    # brand line: chrome white / metallic gold / electric blue
    specs = [('امداد', 54, 'white'), ('باتری', 54, 'white'), ('ایرانیان', 54, 'gold'), ('چابهار', 54, 'blue')]
    draw_tokens(img, specs, W // 2, 300, spacing=16)
    # official Azar-red accent rule
    d.rounded_rectangle([W // 2 - 130, 322, W // 2 + 130, 334], radius=6, fill=AZAR_RED + (255,))
    e = make_text('بار جدید رسید', 90, 'gold', stroke=2, shadow_alpha=100, glow_alpha=44)
    paste_centered(img, e, W // 2, 452)
    # Azar sponsor pill: dark charcoal with red accents
    pill_y0, pill_y1, pill_hw = 492, 558, 290
    d.rounded_rectangle([W // 2 - pill_hw, pill_y0, W // 2 + pill_hw, pill_y1], radius=33,
                        fill=(16, 18, 24, 215), outline=(70, 76, 92, 255), width=2)
    d.rounded_rectangle([W // 2 + pill_hw - 26, pill_y0 + 10, W // 2 + pill_hw - 18, pill_y1 - 10], radius=4, fill=AZAR_RED + (255,))
    d.rounded_rectangle([W // 2 - pill_hw + 18, pill_y0 + 10, W // 2 - pill_hw + 26, pill_y1 - 10], radius=4, fill=AZAR_RED + (255,))
    e = make_text('آذر باتری', 44, 'red', stroke=2, shadow_alpha=80, glow_alpha=24)
    paste_centered(img, e, W // 2, pill_y0 + 52)
    e = make_text('ارسال شبانه‌روزی', 54, 'white', stroke=2, shadow_alpha=100)
    paste_centered(img, e, W // 2, 652)
    # phone row (LTR digit order, Persian glyphs from ColakFA)
    phone = '09378330096'
    pel = make_text(phone, 98, 'gold', direction='LTR', script='Latn', stroke=2, shadow_alpha=100, glow_alpha=36)
    pimg, pboff, ptw, pileft = pel
    row_w = ptw + 96
    start_ink = (W - row_w) / 2
    baseline = 800
    img.alpha_composite(pimg, (int(round(start_ink - pileft)), int(round(baseline - pboff))))
    icx, icy, r = int(start_ink - 48), baseline - 38, 36
    d.ellipse([icx - r, icy - r, icx + r, icy + r], fill=GOLD + (255,), outline=(40, 24, 0, 255), width=4)
    try:
        fp = ImageFont.truetype(F_DEJAVU, 40)
        d.text((icx, icy), '☎', font=fp, fill=(30, 18, 0, 255), anchor='mm')
    except Exception:
        pass
    if WEBSITE_TEXT:
        try:
            fp = ImageFont.truetype(F_DEJAVU, 46)
            tw = d.textlength(WEBSITE_TEXT, font=fp)
            d.text(((W - tw) / 2, 895), WEBSITE_TEXT, font=fp, fill=(255, 255, 255, 255),
                   stroke_width=2, stroke_fill=(10, 10, 16, 255))
        except Exception:
            pass
    else:
        e = make_text('نصب و ارسال رایگان در محل', 48, 'soft', stroke=2, shadow_alpha=90)
        paste_centered(img, e, W // 2, 915)
    return img

def load_cutout(name, disp_w):
    im = Image.open(f'assets/cutouts/{name}.png').convert('RGBA')
    r = disp_w / im.width
    return im.resize((disp_w, int(im.height * r)), Image.LANCZOS)

def load_logo(disp_w=235):
    im = Image.open('assets/logos/azar_logo.png').convert('RGBA')
    return im.resize((disp_w, disp_w), Image.LANCZOS)

def load_arc(disp_w=460):
    im = Image.open('assets/cutouts_raw/arc.jpg').convert('RGB')
    arr = np.array(im); lum = arr.max(axis=2)
    ys, xs = np.where(lum > 28)
    x0, x1 = max(xs.min() - 30, 0), min(xs.max() + 30, arr.shape[1])
    y0, y1 = max(ys.min() - 30, 0), min(ys.max() + 30, arr.shape[0])
    im = im.crop((x0, y0, x1, y1))
    r = disp_w / im.width
    return im.resize((disp_w, int(im.height * r)), Image.LANCZOS)

ELEMENTS = {
    'brand': build_brand_bar(),
    'hook': build_hook_headline(),
    'factory': build_factory_disc(),
    'azar': load_logo(235),
    'warnx': build_warnx_disc(),
    'outro_text': build_outro_block(),
    'truck': load_cutout('truck', 235),
    'turbine': load_cutout('turbine', 195),
    'caliper': load_cutout('caliper', 260),
    'pallet': load_cutout('pallet', 235),
    'arc': load_arc(460),
}
print('[init] elements built', flush=True)

# ---------- camera / transitions (clean, modern) ----------
CUTS = [7.044, 29.81, 55.91]
SHOT_BOUNDS = [(0.0, 7.044), (7.044, 29.81), (29.81, 55.91), (55.91, 60.8), (60.8, DUR)]
TRANSITIONS = CUTS + [60.8]
KEY_FLASH_TIMES = [0.5] + [e['start'] for e in ICON_EVENTS]

def shot_zoom(t):
    for (a, b) in SHOT_BOUNDS:
        if a <= t < b:
            u = (t - a) / max(b - a, 1e-6)
            z = 1.0 + 0.045 * u
            dt = t - a
            if dt < 0.35:  # speed-ramp pulse at shot head (peaks ~1.06)
                z += 0.015 * math.sin(math.pi * dt / 0.35)
            return z
    return 1.045

def trans_env(t):
    """Triangular whip/dip envelope centred on each cut (0 outside)."""
    for c in TRANSITIONS:
        dt = abs(t - c)
        if dt < 0.11:
            return 1.0 - dt / 0.11
    return 0.0

_xs = np.arange(256, dtype=np.float32) / 255.0
_tone = np.clip((np.power(_xs, 0.95) - 0.5) * 1.09 + 0.505, 0, 1)
TONE_LUT = (_tone * 255).astype(np.uint8).reshape(256, 1)
_yy, _xx = np.mgrid[0:H, 0:W].astype(np.float32)
_dist = np.sqrt(((_xx - W / 2) / (W / 2)) ** 2 + ((_yy - H / 2) / (H / 2)) ** 2) / math.sqrt(2)
VIG3 = np.repeat((np.clip(1.0 - 0.14 * np.power(_dist, 2.2), 0, 1) * 255).astype(np.uint8)[:, :, None], 3, axis=2)

def grade_and_move(src_rgb, t):
    sh, sw = src_rgb.shape[:2]
    z = shot_zoom(t)
    cx = 360 + 8 * math.sin(t * 0.3); cy = 640 + 8 * math.sin(t * 0.23 + 1.0)
    cw, ch = sw / z, sh / z
    x0 = int(np.clip(cx - cw / 2, 0, sw - cw)); y0 = int(np.clip(cy - ch / 2, 0, sh - ch))
    crop = src_rgb[y0:int(y0 + ch), x0:int(x0 + cw)].copy()
    f = crop.astype(np.float32)
    gray = (0.299 * f[:, :, 0] + 0.587 * f[:, :, 1] + 0.114 * f[:, :, 2])[:, :, None]
    f = f + (f - gray) * 0.12
    f = np.clip(f, 0, 255).astype(np.uint8)
    f = cv2.LUT(f, TONE_LUT).astype(np.float32)
    f[:, :, 0] *= 1.025; f[:, :, 1] *= 1.005; f[:, :, 2] *= 0.965
    f = np.clip(f, 0, 255).astype(np.uint8)
    img = cv2.resize(f, (W, H), interpolation=cv2.INTER_LANCZOS4)
    blur = cv2.GaussianBlur(img, (0, 0), 0.9)
    img = cv2.addWeighted(img, 1.35, blur, -0.35, 0)
    img = cv2.multiply(img, VIG3, scale=1.0 / 255.0)
    # RGB chromatic micro-split (very short, main hits only: start / 220 / outro)
    for hit in (0.5, 37.52, 60.8):
        dt = abs(t - hit)
        if dt < 0.05:
            off = int(round(2.0 * (1.0 - dt / 0.05)))
            if off >= 1:
                ch = list(cv2.split(img))
                m_r = np.float32([[1, 0, off], [0, 1, 0]]); m_b = np.float32([[1, 0, -off], [0, 1, 0]])
                ch[0] = cv2.warpAffine(ch[0], m_r, (W, H), borderMode=cv2.BORDER_REPLICATE)
                ch[2] = cv2.warpAffine(ch[2], m_b, (W, H), borderMode=cv2.BORDER_REPLICATE)
                img = cv2.merge(ch)
            break
    env = trans_env(t)
    if env > 0.01:
        # short whip blur (horizontal, 4-6 frames) + subtle flash dip
        whip = cv2.GaussianBlur(img, (0, 0), sigmaX=1.0 + 13.0 * env, sigmaY=0.7)
        img = cv2.addWeighted(img, 1.0 - 0.85 * env, whip, 0.85 * env, 0)
        img = np.clip(img.astype(np.float32) * (1.0 - 0.16 * env), 0, 255).astype(np.uint8)
    # warm flash-dip (2 frames) on key words: icon entrances + title land
    for key in KEY_FLASH_TIMES:
        dt = abs(t - key)
        if dt < 0.04:
            st = (1.0 - dt / 0.04) * 0.05
            f = img.astype(np.float32)
            f[:, :, 0] *= (1.0 + st); f[:, :, 1] *= (1.0 + st * 0.4); f[:, :, 2] *= (1.0 - st * 0.6)
            img = np.clip(f, 0, 255).astype(np.uint8)
            break
    return img

# ---------- compositing helpers ----------
def paste_el(base, elem, x, y, alpha=1.0):
    if alpha <= 0.01: return
    e = elem
    if alpha < 0.99:
        e = e.copy(); e.putalpha(e.split()[3].point(lambda v: int(v * alpha)))
    base.paste(e, (int(x), int(y)), e)

def paste_icon(base, elem, center, rotation, scale=1.0, alpha=1.0, glint_u=None, screen=False):
    """Paste icon rotated (expand), with silhouette shadow. Optional glint sweep:
    glint_u in [0,1] drives a diagonal shine across the icon silhouette.
    screen=True (arc): screen-blend over base instead of alpha paste."""
    if alpha <= 0.01 or scale <= 0: return
    e = elem
    if abs(scale - 1.0) > 0.002:
        e = e.resize((max(1, int(e.width * scale)), max(1, int(e.height * scale))), Image.LANCZOS)
    if screen:
        er = e.rotate(rotation, resample=Image.BICUBIC, expand=True)
        arr = np.array(base.convert('RGB')).astype(np.float32)
        aw, ah = er.size
        x0 = int(center[0] - aw / 2); y0 = int(center[1] - ah / 2)
        x0c, y0c = max(x0, 0), max(y0, 0)
        x1c, y1c = min(x0 + aw, W), min(y0 + ah, H)
        if x1c <= x0c or y1c <= y0c: return
        sub = er.crop((x0c - x0, y0c - y0, x1c - x0, y1c - y0))
        av = np.array(sub).astype(np.float32) * alpha
        region = arr[y0c:y1c, x0c:x1c]
        arr[y0c:y1c, x0c:x1c] = 255 - (255 - region) * (255 - av) / 255.0
        base.paste(Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), 'RGB').convert('RGBA'), (0, 0))
        return
    # shadowed element (silhouette blurred, offset), then rotate together
    pad = 34
    canvas = Image.new('RGBA', (e.width + 2 * pad, e.height + 2 * pad), (0, 0, 0, 0))
    sha = e.split()[3].filter(ImageFilter.GaussianBlur(7)).point(lambda v: int(v * 0.45 * alpha))
    shadow = Image.new('RGBA', e.size, (0, 0, 0, 0)); shadow.putalpha(sha)
    canvas.alpha_composite(shadow, (pad + 9, pad + 12))
    ea = e.copy()
    if alpha < 0.99:
        ea.putalpha(ea.split()[3].point(lambda v: int(v * alpha)))
    canvas.alpha_composite(ea, (pad, pad))
    # glint: diagonal shine clipped to icon silhouette
    if glint_u is not None and 0.0 <= glint_u <= 1.0:
        gw, gh = canvas.size
        band_alpha = np.zeros((gh, gw), dtype=np.uint8)
        gx = glint_u * (gw + 160) - 80
        xs = np.arange(gw)[None, :] - gx + (np.arange(gh)[:, None] - gh / 2) * 0.45
        band = np.clip(1.0 - np.abs(xs) / 55.0, 0, 1)
        band_alpha = (band * 150).astype(np.uint8)
        band_img = Image.fromarray(band_alpha, 'L')
        icon_a = canvas.split()[3]
        clip_a = ImageChops_multiply(band_img, icon_a)
        shine = Image.new('RGBA', (gw, gh), (255, 255, 255, 255)); shine.putalpha(clip_a)
        canvas.alpha_composite(shine, (0, 0))
    er = canvas.rotate(rotation, resample=Image.BICUBIC, expand=True)
    base.paste(er, (int(center[0] - er.width / 2), int(center[1] - er.height / 2)), er)

def ImageChops_multiply(a, b):
    from PIL import ImageChops
    return ImageChops.multiply(a, b)

def ease_out_cubic(u):
    u = max(0.0, min(1.0, u))
    return 1 - (1 - u) ** 3

def ease_out_back(u):
    u = max(0.0, min(1.0, u)); c1 = 1.70158; c3 = c1 + 1
    return 1 + c3 * (u - 1) ** 3 + c1 * (u - 1) ** 2

def display_at(t):
    for d in DISPLAYS:
        if d['start'] <= t < d['end']:
            return d
    return None

def hblur_rgba(img, sigma):
    """Horizontal motion blur on an RGBA layer (premultiplied, no dark fringe)."""
    if sigma < 0.4:
        return img
    arr = np.array(img).astype(np.float32)
    a = arr[:, :, 3:4] / 255.0
    prem = cv2.GaussianBlur(arr[:, :, :3] * a, (0, 0), sigmaX=sigma, sigmaY=0.6)
    ab = cv2.GaussianBlur(arr[:, :, 3], (0, 0), sigmaX=sigma, sigmaY=0.6)
    aa = np.clip(ab / 255.0, 0, 1)[:, :, None]
    rgb = np.where(aa > 0.003, prem / np.maximum(aa, 0.003), 0)
    out = np.dstack([np.clip(rgb, 0, 255), np.clip(ab, 0, 255)]).astype(np.uint8)
    return Image.fromarray(out, 'RGBA')

# Settle tilt per icon: badges (factory check / real Azar logo / warn-X) stay
# near-upright so they read clearly; cutouts keep a dynamic skew. Every icon
# ENTERS from a +/-60deg pose along a diagonal from above its sidebar corner,
# then eases to settle tilt + gentle float/micro-tilt.
ICON_SETTLE = {'factory': 0.0, 'azar': 0.0, 'warnx': 0.0, 'truck': -12.0,
               'caliper': -18.0, 'pallet': -10.0, 'arc': -55.0, 'turbine': 0.0}

def draw_icon(base, t):
    ev = None
    for e in ICON_EVENTS:
        if e['start'] <= t < e['end']:
            ev = e; break
    if ev is None:
        return
    name = ev['name']; start, end = ev['start'], ev['end']
    side = 1 if ICON_CORNER.get(name, 'right') == 'right' else -1
    disp = display_at(t)
    top_y = disp['bg_top'] if disp is not None else ev['top_y']
    anchor_x = 935 if side > 0 else 148
    anchor_y = top_y - 102
    p = ease_out_cubic((t - start) / 0.45) if t < start + 0.45 else 1.0
    off = 1 - p
    cx = anchor_x + side * 115 * off + 5 * math.sin(t * 1.9)
    cy = anchor_y - 150 * off + 7 * math.sin(t * 2.3 + 1.0)
    settle = ICON_SETTLE.get(name, 0.0)
    rot = settle - side * 60 * off + 4 * math.sin(t * 1.9) * p
    if name == 'turbine':
        rot = ((t - start) * 110) % 360
    scale = 0.78 + 0.22 * ease_out_back((t - start) / 0.45) if t < start + 0.45 else 1.0
    alpha = min(1.0, (t - start) / 0.12)
    if end - t < 0.35:
        alpha *= max(0.0, (end - t) / 0.35)
        scale *= 0.92 + 0.08 * ((end - t) / 0.35)
    glint_u = (t - start) / 0.6 if t < start + 0.6 else None
    paste_icon(base, ELEMENTS[name], (cx, cy), rot, scale=scale, alpha=alpha,
               glint_u=glint_u, screen=(name == 'arc'))

def compose(src_rgb, t):
    frame = grade_and_move(src_rgb, t)
    base = Image.fromarray(frame, 'RGB').convert('RGBA')

    # outro full-screen luxury background + text (from 60.8)
    if t >= 60.8:
        a = ease_out_cubic((t - 60.8) / 0.5)
        bg = BG_OUTRO.copy()
        bg.putalpha(bg.split()[3].point(lambda v: int(v * a)))
        base.alpha_composite(bg, (0, 0))
        # outro text: gentle pop on its own sub-hit
        u = min(1.0, (t - 60.8) / 0.5)
        s = 0.96 + 0.04 * ease_out_back(u)
        et = ELEMENTS['outro_text']
        if abs(s - 1.0) > 0.002:
            et2 = et.resize((int(et.width * s), int(et.height * s)), Image.LANCZOS)
        else:
            et2 = et
        paste_el(base, et2, int((W - et2.width) / 2), int(430 - (et2.height - et.height) / 2), alpha=a)

    # graphite brand bar: intro (cue1) and shop section (cue13..outro)
    show_brand = (0.3 <= t < 7.0) or (51.26 <= t < 60.8)
    if show_brand:
        e = ELEMENTS['brand']
        a = 1.0
        if t < 0.75: a = (t - 0.3) / 0.45
        if 51.26 <= t < 51.71: a = (t - 51.26) / 0.45
        if t > 60.3: a = max(0.0, (60.8 - t) / 0.5)
        if t > 6.55 and t < 7.0: a = min(a, (7.0 - t) / 0.45)
        paste_el(base, e, (W - e.width) // 2, 34, alpha=max(0.0, min(1.0, a)))

    # graphite hook headline (cue1 only)
    if 0.5 <= t < 7.0:
        e = ELEMENTS['hook']
        a = min(1.0, (t - 0.5) / 0.4)
        if t > 6.55: a = min(a, (7.0 - t) / 0.45)
        u = min(1.0, (t - 0.5) / 0.45)
        s = 0.94 + 0.06 * ease_out_back(u)
        er = e if abs(s - 1.0) < 0.002 else e.resize((int(e.width * s), int(e.height * s)), Image.LANCZOS)
        paste_el(base, er, int((W - er.width) / 2), int(200 + (1 - s) * 40), alpha=max(0.0, min(1.0, a)))

    # full-width SRT sidebar: bg stays sharp/constant, ONLY the text layer
    # gets the 3-frame horizontal motion-blur + settle transition.
    disp = display_at(t)
    if disp is not None:
        plate = disp['plate']
        px = (W - plate.width) // 2; py = SUB_Y_BOTTOM - plate.height
        # sidebar background stays present and sharp for the whole display;
        # only the text layer animates (motion blur in/out + settling).
        paste_el(base, plate, px, py, alpha=1.0)
        text = disp['text']; talpha = 1.0; sigma = 0.0; scale_t = 1.0
        if t - disp['start'] < 0.10:
            u = (t - disp['start']) / 0.10
            sigma = 9.0 * (1 - u); talpha = 0.45 + 0.55 * u
            su = min(1.0, (t - disp['start']) / 0.12)
            scale_t = 1.035 - 0.035 * ease_out_cubic(su)
        elif disp['end'] - t < 0.10:
            u = (disp['end'] - t) / 0.10
            sigma = 9.0 * (1 - u); talpha = max(0.0, u ** 0.7)
        if sigma > 0.4:
            text = hblur_rgba(text, sigma)
        if abs(scale_t - 1.0) > 0.002:
            nw, nh = int(text.width * scale_t), int(text.height * scale_t)
            canvas_t = Image.new('RGBA', text.size, (0, 0, 0, 0))
            canvas_t.alpha_composite(text.resize((nw, nh), Image.LANCZOS),
                                     ((text.width - nw) // 2, (text.height - nh) // 2))
            text = canvas_t
        paste_el(base, text, px, py, alpha=talpha)
    draw_icon(base, t)

    return np.array(base.convert('RGB'))

# ---------- preview / render ----------
def get_frame_at(t):
    cmd = [FF, '-hide_banner', '-loglevel', 'error', '-ss', str(t), '-i', SRC,
           '-frames:v', '1', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-']
    out = subprocess.run(cmd, capture_output=True).stdout
    arr = np.frombuffer(out, dtype=np.uint8)
    if arr.size < 720 * 1280 * 3:
        arr = np.pad(arr, (0, 720 * 1280 * 3 - arr.size))
    return arr.reshape(1280, 720, 3)

def do_preview(times):
    os.makedirs('preview_v3', exist_ok=True)
    for t in times:
        fr = get_frame_at(t)
        comp = compose(fr, t)
        cv2.imwrite(f'preview_v3/frame_{t:05.2f}.jpg', cv2.cvtColor(comp, cv2.COLOR_RGB2BGR))
        print(f'preview {t}', flush=True)

def do_render():
    out = 'emdad_battery_iranian_reel_v3.mp4'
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
        do_preview([float(x) for x in sys.argv[2].split(',')])
    elif len(sys.argv) > 1 and sys.argv[1] == '--render':
        do_render()
    else:
        print('usage: --preview t1,t2 | --render')
