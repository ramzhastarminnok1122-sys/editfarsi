#!/usr/bin/env python3
"""Synthesize layered studio SFX timeline (whoosh/thump/zap/slam/chime)
matched to the beat map, to mix under the loudnormed voice."""
import wave, numpy as np, subprocess, os
import imageio_ffmpeg

FF = imageio_ffmpeg.get_ffmpeg_exe()
SR = 48000
DUR = 64.14
rng = np.random.default_rng(7)

# extract voice
subprocess.run([FF, '-y', '-hide_banner', '-loglevel', 'error', '-i', 'emdad_battery_rough_cut.mp4',
                '-vn', '-ac', '2', '-ar', str(SR), '-c:a', 'pcm_s16le', 'assets/voice.wav'], check=True)

sfx = np.zeros((int(DUR * SR), 2), dtype=np.float32)

def _add(start, sig):
    i0 = int(start * SR)
    n = min(len(sig), len(sfx) - i0)
    if n <= 0: return
    sfx[i0:i0 + n] += sig[:n]

def tone(start, dur, f0, f1, amp, wave='sine', decay=4.0):
    n = int(dur * SR); t = np.arange(n) / SR
    freq = np.linspace(f0, f1, n)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    if wave == 'sine':
        sig = np.sin(phase)
    elif wave == 'saw':
        sig = 2 * ((phase / (2 * np.pi)) % 1.0) - 1
    else:
        sig = np.sign(np.sin(phase)) * 0.6
    env = np.exp(-decay * t) * np.minimum(1.0, t / 0.004)
    sig = (sig * env * amp).astype(np.float32)
    _add(start, np.column_stack([sig, sig]))

def noise_burst(start, dur, amp, smooth=9, env_pow=1.0):
    n = int(dur * SR); t = np.arange(n) / SR
    raw = rng.standard_normal(n).astype(np.float32)
    if smooth > 1:
        ker = np.ones(smooth, dtype=np.float32) / smooth
        raw = np.convolve(raw, ker, mode='same')
    env = (np.sin(np.pi * np.clip(t / dur, 0, 1)) ** env_pow)
    sig = (raw * env * amp).astype(np.float32)
    _add(start, np.column_stack([sig, sig * 0.92]))

def thump(start, amp=0.5, f0=60, f1=34):
    tone(start, 0.42, f0, f1, amp, 'sine', decay=7.0)
    noise_burst(start, 0.05, amp * 0.5, smooth=3)

def slam(start):
    thump(start, 0.95, 95, 36)
    tone(start, 0.65, 150, 40, 0.45, 'sine', decay=6.0)
    noise_burst(start, 0.30, 0.35, smooth=5)

def zap(start, amp=0.30):
    tone(start, 0.30, 1500, 160, amp, 'saw', decay=9.0)

def click(start, amp=0.20):
    tone(start, 0.09, 2400, 1500, amp, 'sine', decay=35.0)

def pop_blip(start, f=520, amp=0.20):
    tone(start, 0.16, f, f * 1.7, amp, 'sine', decay=14.0)

def whoosh(start, amp=0.30):
    noise_burst(start, 0.55, amp, smooth=13, env_pow=1.5)

def riser(start, dur, amp=0.22):
    n = int(dur * SR); t = np.arange(n) / SR
    freq = np.linspace(170, 950, n)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    env = (t / dur) ** 2
    sig = (np.sin(phase) * env * amp).astype(np.float32)
    _add(start, np.column_stack([sig, sig]))

def chime(start, f, amp=0.22):
    for harm, ha in [(1, 1.0), (2, 0.45), (3.01, 0.18)]:
        tone(start, 1.3, f * harm, f * harm, amp * ha * 0.6, 'sine', decay=3.2)

# --- timeline ---
whoosh(0.45, 0.30); pop_blip(0.50, 500)
click(1.32, 0.22); thump(1.32, 0.28, 80, 45)          # emblem landing
thump(4.92, 0.55)                                       # ۲۲۰
whoosh(6.20, 0.18)                                      # آذر باتری mention
whoosh(7.03, 0.32)                                      # cut to batteries
click(8.93, 0.22); pop_blip(8.93, 640, 0.20)            # factory tag
whoosh(11.19, 0.16); pop_blip(13.98, 420, 0.16)         # کولر درجا
whoosh(17.54, 0.34); pop_blip(17.54, 560, 0.22)         # truck badge
thump(24.80, 0.40)                                      # اسکانیا punch
whoosh(31.95, 0.32)
click(34.06, 0.20)                                      # caliper
thump(35.43, 0.48)                                      # یک وجب
thump(37.47, 0.52); zap(37.78, 0.30)                    # ۲۲۰ آمپر + arc
whoosh(40.19, 0.32); pop_blip(40.19, 600, 0.20)         # Foton / green pill
thump(48.03, 0.48)                                      # ۲۲۵ punch
riser(50.35, 0.86, 0.24)
slam(51.21)                                             # جا نمیشن
whoosh(51.56, 0.28)
for ft in np.arange(52.0, 54.9, 0.48):                  # footsteps into shop
    thump(float(ft), 0.10, 75, 50)
whoosh(55.04, 0.30); pop_blip(55.04, 700, 0.18)         # wall text / shop
thump(58.42, 0.34)                                      # تعداد بالا pallet
whoosh(60.20, 0.28)
chime(60.35, 880); chime(61.15, 1108, 0.20); chime(62.05, 1318, 0.20); chime(63.0, 880, 0.18)

pk=float(np.abs(sfx).max())
pcm = sfx * (0.9/pk) if pk>0.9 else sfx
pcm = np.clip(pcm, -1, 1)
pcm16 = (pcm * 32767).astype(np.int16)
with wave.open('assets/sfx.wav', 'wb') as wf:
    wf.setnchannels(2); wf.setsampwidth(2); wf.setframerate(SR)
    wf.writeframes(pcm16.tobytes())
print('sfx peak', float(np.abs(sfx).max()))

# final mix: voice full, sfx under it, then loudnorm per master prompt
subprocess.run([FF, '-y', '-hide_banner', '-loglevel', 'error',
                '-i', 'assets/voice.wav', '-i', 'assets/sfx.wav',
                '-filter_complex',
                '[0:a][1:a]amix=inputs=2:weights=1 0.85:duration=first:dropout_transition=0,'
                'loudnorm=I=-15.5:TP=-1.5:LRA=10[a]',
                '-map', '[a]', '-c:a', 'aac', '-b:a', '160k', '-ar', '48000',
                'assets/final_audio.m4a'], check=True)
print('final audio done')
