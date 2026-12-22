#!/usr/bin/env python3
"""v2 clean sound design (Rule 4): subtle modern layer under the voice.
 - Soft Whoosh on clean transitions (cuts at 7.044 / 29.81 / 55.91 / 60.8)
 - Metallic Click/Pop on icon entrances (exact SRT cue starts that carry icons)
 - One subtle Sub-Hit on the first title (0.5s) and one on the outro (60.8s)
 Voice stays full-clarity; mix normalized + loudnorm I=-15.5 TP=-1.5 LRA=10."""
import wave, numpy as np, subprocess
import imageio_ffmpeg

FF = imageio_ffmpeg.get_ffmpeg_exe()
SR = 48000
DUR = 64.134
rng = np.random.default_rng(11)

# voice from the joined rough cut (same timeline as the SRT)
subprocess.run([FF, '-y', '-hide_banner', '-loglevel', 'error', '-i', 'emdad_battery_rough_cut.mp4',
                '-vn', '-ac', '2', '-ar', str(SR), '-c:a', 'pcm_s16le', 'assets/voice.wav'], check=True)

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

def noise_burst(start, dur, amp, smooth=9):
    n = int(dur * SR); t = np.arange(n) / SR
    raw = rng.standard_normal(n).astype(np.float32)
    if smooth > 1:
        ker = np.ones(smooth, dtype=np.float32) / smooth
        raw = np.convolve(raw, ker, mode='same')
    env = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 1.5
    sig = (raw * env * amp).astype(np.float32)
    _add(start, np.column_stack([sig, sig * 0.92]))

def whoosh(start, amp=0.16):
    # soft, short, band-swept feel via smoothed noise with gentle attack
    noise_burst(start, 0.34, amp, smooth=17)

def sub_hit(start, amp=0.42):
    tone(start, 0.55, 78, 36, amp, decay=7.0)
    noise_burst(start, 0.04, amp * 0.25, smooth=3)

def metallic_click(start, amp=0.16):
    # bright metallic tick: fast high partials with quick decay + tiny body pop
    tone(start, 0.10, 3200, 2100, amp, decay=55.0)
    tone(start, 0.07, 4700, 3900, amp * 0.55, decay=80.0)
    tone(start, 0.12, 640, 900, amp * 0.5, decay=26.0)

# --- timeline (all times from the SRT / locked cut points) ---
sub_hit(0.50, 0.40)                       # first title lands
for c in (7.044, 29.81, 55.91):
    whoosh(c - 0.10, 0.15)                # clean transitions only
whoosh(60.70, 0.17)
sub_hit(60.80, 0.42)                      # outro

# icon entrances = exact SRT cue starts carrying an icon
ICON_CUE_STARTS = [8.980, 10.980, 13.080, 20.000, 23.640, 26.540,
                   32.119, 37.520, 40.280, 48.040, 51.260, 57.920]
for s in ICON_CUE_STARTS:
    metallic_click(s, 0.15)

pk = float(np.abs(sfx).max())
pcm = sfx * (0.85 / pk) if pk > 0.85 else sfx
pcm = np.clip(pcm, -1, 1)
with wave.open('assets/sfx_v2.wav', 'wb') as wf:
    wf.setnchannels(2); wf.setsampwidth(2); wf.setframerate(SR)
    wf.writeframes((pcm * 32767).astype(np.int16).tobytes())
print('sfx_v2 peak(raw)', pk)

subprocess.run([FF, '-y', '-hide_banner', '-loglevel', 'error',
                '-i', 'assets/voice.wav', '-i', 'assets/sfx_v2.wav',
                '-filter_complex',
                '[0:a][1:a]amix=inputs=2:weights=1 0.55:duration=first:dropout_transition=0,'
                'loudnorm=I=-15.5:TP=-1.5:LRA=10[a]',
                '-map', '[a]', '-c:a', 'aac', '-b:a', '160k', '-ar', '48000',
                'assets/final_audio_v2.m4a'], check=True)
print('final_audio_v2.m4a done')
