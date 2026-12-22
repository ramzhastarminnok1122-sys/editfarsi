#!/usr/bin/env python3
"""v3 sound design:
- MUTE the stray-sound gap before the final line (61.02-62.76s, measured from
  the audio: engine rev ends ~60.9, final phrase «در خدمت شما هستیم» starts
  ~62.82) and bridge it with a soft Riser + Whoosh into that phrase.
- Sub-Hit on start (0.5), on «۲۲۰ آمپر» (37.52) and on the outro (60.8).
- Air-swish (very subtle) on every subtitle change; metallic Click/Pop on
  key-icon entrances (same proportional keyword times as the renderer).
- Clean whooshes on scene cuts. Voice always dominant; loudnorm -15.5/-1.5."""
import re, wave, subprocess
import numpy as np
import imageio_ffmpeg

FF = imageio_ffmpeg.get_ffmpeg_exe()
SR = 48000
DUR = 67.0   # extended outro hold after the final spoken line
rng = np.random.default_rng(23)

# ---- SRT (cleaned identically to the renderer) for event timing ----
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
        cues.append({'n': int(lines[0]),
                     'start': g[0] * 3600 + g[1] * 60 + g[2] + g[3] / 1000.0,
                     'end': g[4] * 3600 + g[5] * 60 + g[6] + g[7] / 1000.0,
                     'lines': lines[2:]})
    return cues

def clean_line(line):
    line = re.sub(r'\[[^\]]*\]', '', line)
    line = re.sub(r'\([^)]*\)', '', line)
    return re.sub(r'\s+', ' ', line).strip()

CUES = parse_srt('emdad_battery_rough_cut_fas.srt')
for c in CUES:
    c['lines'] = [clean_line(ln) for ln in c['lines'] if clean_line(ln)]
    if c['n'] == 14:
        c['lines'] = ['براتون تعداد بالا شارژ کردیم.', 'در خدمت شما هستیم']

ICON_KEYWORD = {2: ('factory', 'فابریکی'), 3: ('factory', 'کارخونه'),
                4: ('turbine', 'کولر درجا'),
                6: ('turbine', 'کولر درجا'), 7: ('truck', 'اسکانی'),
                9: ('caliper', 'وجه'), 10: ('arc', '220'),
                11: ('turbine', 'کولر درجا'), 12: ('warnx', '225'),
                13: ('warnx', 'جا نمیشن'), 14: ('pallet', 'تعداد بالا')}
_raw = []
for cue in CUES:
    if cue['n'] in ICON_KEYWORD:
        name, kw = ICON_KEYWORD[cue['n']]
        joined = ' '.join(cue['lines'])
        idx = joined.find(kw)
        frac = (idx / max(len(joined), 1)) if idx >= 0 else 0.0
        t0 = cue['start'] + frac * (cue['end'] - cue['start'])
        _raw.append({'name': name, 'start': t0, 'end': t0 + 1.9})
_raw.sort(key=lambda e: e['start'])
ICON_EVENTS = []
for ev in _raw:
    if ICON_EVENTS and ICON_EVENTS[-1]['name'] == ev['name'] and ev['start'] - ICON_EVENTS[-1]['end'] <= 0.8:
        ICON_EVENTS[-1]['end'] = max(ICON_EVENTS[-1]['end'], ev['end'])
    else:
        ICON_EVENTS.append(dict(ev))
for i in range(len(ICON_EVENTS) - 1):
    nxt = ICON_EVENTS[i + 1]
    if nxt['name'] != ICON_EVENTS[i]['name'] and ICON_EVENTS[i]['end'] > nxt['start'] - 0.20:
        ICON_EVENTS[i]['end'] = max(ICON_EVENTS[i]['start'] + 0.9, nxt['start'] - 0.20)
print('[icons]', [(e['name'], round(e['start'], 2)) for e in ICON_EVENTS], flush=True)

SUB_STARTS = [c['start'] for c in CUES] + [62.82]   # incl. final-line display

# ---- voice extract + MUTE the stray-sound gap before the final phrase ----
subprocess.run([FF, '-y', '-hide_banner', '-loglevel', 'error', '-i', 'emdad_battery_rough_cut.mp4',
                '-vn', '-ac', '2', '-ar', str(SR), '-c:a', 'pcm_s16le', 'assets/voice.wav'], check=True)

MUTE_A, MUTE_B, FADE = 61.02, 62.76, 0.06
with wave.open('assets/voice.wav') as wf:
    params = wf.getparams()
    raw = wf.readframes(wf.getnframes())
voice = np.frombuffer(raw, dtype=np.int16).astype(np.float32).reshape(-1, 2) / 32768.0
gain = np.ones(len(voice), dtype=np.float32)
ia, ib, ifd = int(MUTE_A * SR), int(MUTE_B * SR), int(FADE * SR)
gain[ia:ib] = 0.0
ramp = 0.5 * (1 + np.cos(np.linspace(0, np.pi, ifd)))          # 1 -> 0
gain[ia - ifd:ia] *= ramp.astype(np.float32)
gain[ib:ib + ifd] *= (1 - ramp).astype(np.float32)
voice *= gain[:, None]
# extend past the source end for the outro hold: loop the quiet post-speech
# room-tone tail (63.78s+) under the end card, softly crossfaded
target = int(DUR * SR)
if len(voice) < target:
    tail = voice[int(63.78 * SR):int(64.13 * SR)].copy()
    pad_len = target - len(voice)
    room = np.zeros((pad_len, 2), dtype=np.float32)
    pos = 0; fade = int(0.03 * SR); first = True
    ramp = np.linspace(0, 1, fade)[:, None]
    while pos < pad_len:
        seg = tail.copy()
        if not first and fade > 0:
            seg[:fade] = room[pos - fade:pos] * (1 - ramp) + seg[:fade] * ramp
        n = min(len(seg), pad_len - pos)
        room[pos:pos + n] = seg[:n]
        pos += n; first = False
    room *= 0.55
    voice = np.vstack([voice, room])
with wave.open('assets/voice_v4_muted.wav', 'wb') as wf:
    wf.setnchannels(2); wf.setsampwidth(2); wf.setframerate(SR)
    wf.writeframes((np.clip(voice, -1, 1) * 32767).astype(np.int16).tobytes())
print(f'[mute] {MUTE_A}-{MUTE_B}s muted with {FADE}s fades', flush=True)

# ---- SFX synthesis ----
sfx = np.zeros((int(DUR * SR), 2), dtype=np.float32)

def _add(start, sig):
    i0 = int(start * SR)
    n = min(len(sig), len(sfx) - i0)
    if n <= 0: return
    sfx[i0:i0 + n] += sig[:n]

def tone(start, dur, f0, f1, amp, decay=30.0):
    n = int(dur * SR); t = np.arange(n) / SR
    freq = np.linspace(f0, f1, n)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    env = np.exp(-decay * t) * np.minimum(1.0, t / 0.003)
    sig = (np.sin(phase) * env * amp).astype(np.float32)
    _add(start, np.column_stack([sig, sig]))

def noise_burst(start, dur, amp, smooth=9, env_pow=1.5):
    n = int(dur * SR); t = np.arange(n) / SR
    r = rng.standard_normal(n).astype(np.float32)
    if smooth > 1:
        ker = np.ones(smooth, dtype=np.float32) / smooth
        r = np.convolve(r, ker, mode='same')
    env = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** env_pow
    sig = (r * env * amp).astype(np.float32)
    _add(start, np.column_stack([sig, sig * 0.92]))

def whoosh(start, amp=0.14, dur=0.34):
    noise_burst(start, dur, amp, smooth=17)

def sub_hit(start, amp=0.40):
    tone(start, 0.55, 78, 36, amp, decay=7.0)
    noise_burst(start, 0.04, amp * 0.22, smooth=3)

def metallic_click(start, amp=0.15):
    tone(start, 0.10, 3200, 2100, amp, decay=55.0)
    tone(start, 0.07, 4700, 3900, amp * 0.55, decay=80.0)
    tone(start, 0.12, 640, 900, amp * 0.5, decay=26.0)

def air_swish(start, amp=0.045):
    noise_burst(start, 0.16, amp, smooth=5, env_pow=2.0)

def riser(start, dur, amp=0.10):
    n = int(dur * SR); t = np.arange(n) / SR
    freq = np.linspace(180, 900, n)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    env = np.clip(t / dur, 0, 1) ** 1.6
    sig = (np.sin(phase) * env * amp).astype(np.float32)
    _add(start, np.column_stack([sig, sig]))

# timeline
sub_hit(0.50)                                # opening title
sub_hit(37.52)                               # «۲۲۰ آمپر»
sub_hit(63.75)                               # outro card (after final line)
for c in (7.044, 29.81, 55.91):
    whoosh(c - 0.10, 0.13)
whoosh(63.65, 0.15)
riser(61.15, 1.67, 0.10)                     # bridge across the muted gap
whoosh(62.35, 0.15, dur=0.50)                # whoosh into «در خدمت شما هستیم»
for s in SUB_STARTS:
    air_swish(s + 0.01)
for e in ICON_EVENTS:
    metallic_click(e['start'], 0.15)

pk = float(np.abs(sfx).max())
pcm = sfx * (0.85 / pk) if pk > 0.85 else sfx
pcm = np.clip(pcm, -1, 1)
with wave.open('assets/sfx_v4.wav', 'wb') as wf:
    wf.setnchannels(2); wf.setsampwidth(2); wf.setframerate(SR)
    wf.writeframes((pcm * 32767).astype(np.int16).tobytes())
print('sfx_v3 peak(raw)', pk)

subprocess.run([FF, '-y', '-hide_banner', '-loglevel', 'error',
                '-i', 'assets/voice_v4_muted.wav', '-i', 'assets/sfx_v4.wav',
                '-filter_complex',
                '[0:a][1:a]amix=inputs=2:weights=1 0.55:duration=first:dropout_transition=0,'
                'loudnorm=I=-15.5:TP=-1.5:LRA=10[a]',
                '-map', '[a]', '-c:a', 'aac', '-b:a', '160k', '-ar', '48000',
                'assets/final_audio_v4.m4a'], check=True)
print('final_audio_v4.m4a done')
