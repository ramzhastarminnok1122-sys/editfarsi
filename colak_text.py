"""Proper HarfBuzz shaping + FreeType rendering for ColakFAnum.ttf.
Colak has logical Arabic codepoints in cmap and relies on GSUB for
initial/medial/final forms, so reshaped presentation forms (arabic_reshaper)
render blank in PIL/ffmpeg. This module shapes with HarfBuzz (uharfbuzz)
and rasterizes glyphs with FreeType, giving correctly connected Persian.
"""
import re
import numpy as np
import freetype
import uharfbuzz as hb
from PIL import Image, ImageFilter

FONT_PATH = 'assets/fonts/ColakFAnum.ttf'
_hb_blob = hb.Blob.from_file_path(FONT_PATH)
_hb_face = hb.Face(_hb_blob)
UPM = _hb_face.upem
_hb_font = hb.Font(_hb_face)
_hb_font.scale = (UPM, UPM)

_face_cache = {}
def _face(size):
    if size not in _face_cache:
        f = freetype.Face(FONT_PATH)
        f.set_pixel_sizes(0, size)
        _face_cache[size] = f
    return _face_cache[size]

def metrics(size):
    f = _face(size)
    return f.size.ascender // 64, (-f.size.descender) // 64

_DIGIT_RUN = re.compile(r'[0-9\u0660-\u0669\u06F0-\u06F9]+')

def _has_arabic_letters(text):
    return any(('\u0621' <= ch <= '\u06ff' and not ('\u0660' <= ch <= '\u06f9')) for ch in text)

def shape(text, direction=None, script=None):
    # HarfBuzz only shapes; it does NOT perform bidi reordering. Laying an
    # RTL paragraph out monotonically would reverse embedded digit runs
    # (220 -> visual 022). For RTL paragraphs, reverse each digit run in
    # logical order first, so the run reads LTR (220 / 225) on screen.
    # LTR contexts (phone number, digit-only tokens) are left untouched.
    if direction != 'LTR':
        stripped = text.strip()
        digit_only = bool(stripped) and all(ch.isdigit() for ch in stripped.replace(' ', ''))
        if digit_only:
            direction = 'LTR'
            if script is None:
                script = 'Latn'
        elif direction == 'RTL' or _has_arabic_letters(text):
            text = _DIGIT_RUN.sub(lambda m: m.group(0)[::-1], text)
    buf = hb.Buffer()
    buf.add_str(text)
    if direction:
        buf.direction = direction
    if script:
        buf.script = script
    if not direction:
        buf.guess_segment_properties()
    hb.shape(_hb_font, buf)
    return buf.glyph_infos, buf.glyph_positions

def text_width(text, size, direction=None, script=None):
    _, poss = shape(text, direction, script)
    return sum(p.x_advance for p in poss) * (size / UPM)

def text_mask(text, size, direction=None, script=None):
    """Returns (mask L image, ink_width_px, baseline_y_in_mask). Mask is
    tightly sized to advances with padding; ink starts at x=PAD."""
    PAD = 24
    face = _face(size)
    asc, desc = metrics(size)
    infos, poss = shape(text, direction, script)
    scale = size / UPM
    adv_total = sum(p.x_advance for p in poss) * scale
    W = int(np.ceil(adv_total)) + 2 * PAD
    H = asc + desc + 2 * PAD
    mask = Image.new('L', (max(W, 1), max(H, 1)), 0)
    baseline = PAD + asc
    x = float(PAD)
    for info, pos in zip(infos, poss):
        gid = info.codepoint
        face.load_glyph(gid, freetype.FT_LOAD_RENDER)
        bmp = face.glyph.bitmap
        bw, bh = bmp.width, bmp.rows
        if bw > 0 and bh > 0:
            gimg = Image.frombytes('L', (bw, bh), bytes(bmp.buffer))
            gx = int(round(x + pos.x_offset * scale + face.glyph.bitmap_left))
            gy = int(round(baseline - pos.y_offset * scale - face.glyph.bitmap_top))
            mask.paste(gimg, (gx, gy), gimg)
        x += pos.x_advance * scale
    return mask, adv_total, baseline

def _vgrad(w, h, stops):
    ys = np.linspace(0, 1, h)
    arr = np.zeros((h, w, 3), dtype=np.uint8)
    xs = [s[0] for s in stops]
    for c in range(3):
        vals = np.interp(ys, xs, [s[1][c] for s in stops])
        arr[:, :, c] = np.tile((vals * 255).astype(np.uint8)[:, None], (1, w))
    return Image.fromarray(arr, 'RGB')

GRADS = {
    # metallic gold built on brand accent #FFD036
    'gold':  [(0, (1.0, 0.95, 0.62)), (0.45, (1.0, 0.82, 0.21)), (0.75, (1.0, 0.72, 0.08)), (1, (0.92, 0.58, 0.04))],
    # chrome white for normal words
    'white': [(0, (1.0, 1.0, 1.0)), (0.55, (0.96, 0.97, 1.0)), (1, (0.84, 0.88, 0.98))],
    'soft':  [(0, (1.0, 0.97, 0.88)), (1, (0.92, 0.94, 1.0))],
    # electric blue #2D7DFF family
    'blue':  [(0, (0.55, 0.80, 1.0)), (0.5, (0.18, 0.49, 1.0)), (1, (0.06, 0.30, 0.82))],
    # bright green (new-stock / verified accent)
    'green': [(0, (0.62, 1.0, 0.72)), (0.5, (0.20, 0.85, 0.42)), (1, (0.08, 0.62, 0.30))],
    # Azar official red #E5242B metallic
    'red':   [(0, (1.0, 0.52, 0.48)), (0.5, (0.90, 0.14, 0.17)), (1, (0.64, 0.07, 0.11))],
}

def make_text(text, size, mode='white', direction=None, script=None,
              stroke=0, shadow_alpha=110, glow_alpha=0):
    """Render text to RGBA element. Returns (img, baseline_y, ink_width, ink_left)."""
    mask, tw, baseline = text_mask(text, size, direction, script)
    pad = 26
    W = mask.width + 2 * pad
    H = mask.height + 2 * pad
    pmask = Image.new('L', (W, H), 0)
    pmask.paste(mask, (pad, pad))
    if stroke > 0:
        omask = pmask.filter(ImageFilter.MaxFilter(stroke * 2 + 1))
    else:
        omask = pmask
    img = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    if glow_alpha > 0:
        ga = pmask.filter(ImageFilter.GaussianBlur(10)).point(lambda v: int(v * glow_alpha / 255))
        gold_img = Image.new('RGBA', (W, H), (255, 190, 40, 255))
        gold_img.putalpha(ga)
        img.alpha_composite(gold_img, (0, 0))
    # multi-layer soft shadow (wide ambient + tighter contact shadow)
    if shadow_alpha > 0:
        sh = Image.new('RGBA', (W, H), (0, 0, 0, 0))
        sha = pmask.filter(ImageFilter.GaussianBlur(13)).point(lambda v: int(v * shadow_alpha * 0.38 / 255))
        sh.putalpha(sha)
        img.alpha_composite(sh, (0, 9))
        sh = Image.new('RGBA', (W, H), (0, 0, 0, 0))
        sha = pmask.filter(ImageFilter.GaussianBlur(5)).point(lambda v: int(v * shadow_alpha / 255))
        sh.putalpha(sha)
        img.alpha_composite(sh, (0, 5))
    if stroke > 0:
        ol = Image.new('RGBA', (W, H), (10, 10, 16, 255))
        ol.putalpha(omask)
        img.alpha_composite(ol, (0, 0))
    # subtle top rim-light edge (1px upward-shifted bright mask under the fill)
    shifted = Image.new('L', (W, H), 0)
    shifted.paste(pmask.crop((0, 1, W, H)), (0, 0))
    rim = Image.new('RGBA', (W, H), (255, 255, 255, 0))
    rim.putalpha(shifted.point(lambda v: int(v * 0.55)))
    img.alpha_composite(rim, (0, 0))
    grad = _vgrad(W, H, GRADS[mode]).convert('RGBA')
    grad.putalpha(pmask)
    img.alpha_composite(grad, (0, 0))
    return img, baseline + pad, tw, pad
