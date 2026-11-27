# DEADLOCK: THE ESCAPE — offline sound design. Synthesizes every SFX, ambience bed and music cue to WAV.
#   python3 tools/audio/synth.py game/assets/audio
import numpy as np, wave, os, sys
OUT = sys.argv[1] if len(sys.argv) > 1 else 'game/assets/audio'
SR = 32000
rng = np.random.default_rng(3)
for d in ('sfx', 'amb', 'music'): os.makedirs(os.path.join(OUT, d), exist_ok=True)

def save(name, x, sub='sfx', stereo=False):
    x = np.asarray(x, np.float64); peak = np.max(np.abs(x)) or 1; x = x / peak * 0.89
    data = (x * 32767).astype('<i2')
    with wave.open(os.path.join(OUT, sub, name + '.wav'), 'wb') as w:
        w.setnchannels(2 if stereo else 1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(data.tobytes())

T = lambda d: np.arange(int(d * SR)) / SR
noise = lambda d: rng.standard_normal(int(d * SR))
def env(n, a, d, curve=4.0):
    t = np.arange(n) / SR; e = np.minimum(t / max(a, 1e-4), 1) * np.exp(-np.maximum(t - a, 0) * curve / max(d, 1e-4)); return e
def lpv(x, f):  # vectorised FFT low/band filters (fast for long signals)
    X = np.fft.rfft(x); fr = np.fft.rfftfreq(len(x), 1 / SR); X *= 1 / (1 + (fr / f) ** 4); return np.fft.irfft(X, len(x))
def hpv(x, f):
    X = np.fft.rfft(x); fr = np.fft.rfftfreq(len(x), 1 / SR); X *= 1 / (1 + (f / np.maximum(fr, 1)) ** 4); return np.fft.irfft(X, len(x))
def bpv(x, f, q=1.0):
    X = np.fft.rfft(x); fr = np.fft.rfftfreq(len(x), 1 / SR); X *= np.exp(-((np.log2(np.maximum(fr, 1) / f)) ** 2) * q * 2); return np.fft.irfft(X, len(x))
def sine(f, d, f2=None):
    t = T(d); fr = f if f2 is None else f * (f2 / f) ** (t / d); return np.sin(2 * np.pi * np.cumsum(fr) / SR)
def metal(base, d, partials=(1, 2.76, 5.4, 8.93, 13.3), decay=3):
    out = np.zeros(int(d * SR))
    for r in partials: out += np.sin(2 * np.pi * base * r * T(d) * (1 + rng.uniform(-0.01, 0.01))) * np.exp(-T(d) * decay * np.sqrt(r)) / r
    return out
def reverb(x, size=1.5, wet=0.3):
    n = int(size * SR); ir = rng.standard_normal(n) * np.exp(-np.arange(n) / SR * 4 / size); ir[0] = 0
    w = np.fft.irfft(np.fft.rfft(x, len(x) + n) * np.fft.rfft(ir, len(x) + n))[:len(x) + n]
    w = w / (np.max(np.abs(w)) or 1) * np.max(np.abs(x)); dry = np.concatenate([x, np.zeros(n)]); return dry * (1 - wet) + w * wet
def pad(x, d): return np.concatenate([x, np.zeros(max(0, int(d * SR) - len(x)))])[:int(d * SR)]
def voice(d, f0=120, vowels=('a', 'o', 'e'), breath=0.15, contour=None):
    F = {'a': (730, 1090, 2440), 'o': (570, 840, 2410), 'e': (530, 1840, 2480), 'i': (390, 1990, 2550), 'u': (440, 1020, 2240)}
    t = T(d); f = f0 * (1 + 0.08 * np.sin(2 * np.pi * 5 * t)) * (contour(t / d) if contour else 1)
    ph = np.cumsum(f) / SR; src = 2 * (ph % 1) - 1 + breath * noise(d)
    seg = len(t) // len(vowels); out = np.zeros(len(t))
    for i, v in enumerate(vowels):
        part = src[i * seg:(i + 1) * seg] if i < len(vowels) - 1 else src[i * seg:]
        y = sum(bpv(part, fm, 6) * g for fm, g in zip(F[v], (1, 0.6, 0.3)))
        out[i * seg:i * seg + len(y)] = y
    return out * env(len(t), 0.03, d, 2)
def loop_xfade(x, fade=1.5):
    n = int(fade * SR); a = x[:n] * np.linspace(0, 1, n); x = x[n:].copy(); x[-n:] = x[-n:] * np.linspace(1, 0, n) + a; return x

# ------------------------------------------------------------------ footsteps
for i in range(4):
    d = 0.18; n = noise(d) * env(int(d * SR), 0.002, 0.05, 6)
    save(f'step_concrete_{i}', bpv(n, 1400 + i * 150, 1.2) * 0.8 + lpv(n, 300) * 0.9)
    save(f'step_metal_{i}', bpv(n, 2600, 2) * 0.5 + pad(metal(300 + i * 40, 0.3, decay=12) * 0.4, d + 0.12)[:int(d * SR)] + lpv(n, 250))
    save(f'step_dirt_{i}', lpv(noise(0.2) * env(int(0.2 * SR), 0.005, 0.08, 5), 900 + i * 100))
    save(f'step_water_{i}', bpv(noise(0.3) * env(int(0.3 * SR), 0.01, 0.15, 4), 900, 0.6))
save('land', lpv(noise(0.35) * env(int(0.35 * SR), 0.003, 0.12, 4), 400))
# ------------------------------------------------------------------ doors & mechanisms
save('door_slam', reverb(lpv(noise(0.4) * env(int(0.4 * SR), 0.002, 0.15, 5), 250) + metal(140, 0.4, decay=6) * 0.3, 1.0, 0.3))
save('door_open', bpv(noise(0.7) * env(int(0.7 * SR), 0.15, 0.5, 2), 1100, 3) * 0.5 + sine(300, 0.7, 340) * env(int(0.7 * SR), 0.2, 0.5, 2) * 0.1)
cd = np.concatenate([lpv(noise(0.9) * (0.4 + 0.1 * np.sin(T(0.9) * 70)), 350) * 0.6, lpv(noise(0.2) * env(int(0.2 * SR), 0.001, 0.08, 5), 220) * 1.5 + metal(95, 0.2, decay=4)[:int(0.2 * SR)] * 0.6, metal(95, 1.6, decay=3) * 0.45])
save('cell_door', reverb(cd, 2.0, 0.35))
save('gate', reverb(np.concatenate([lpv(noise(2.0) * (0.5 + 0.2 * np.sin(T(2.0) * 40)), 400), metal(70, 1.5, decay=2) * 0.8]), 1.5, 0.25))
save('buzzer', np.concatenate([np.concatenate([np.sign(np.sin(2 * np.pi * 110 * T(0.45))) * 0.4, np.zeros(int(0.15 * SR))]) for _ in range(3)]))
al = T(4.0); save('alarm', lpv(np.sign(np.sin(2 * np.pi * np.cumsum(500 + 400 * (0.5 + 0.5 * np.sin(2 * np.pi * al))) / SR)) * 0.5, 2200))
ch = np.zeros(int(2.3 * SR))
for k, f in enumerate((784, 622, 523)): s0 = int(k * 0.38 * SR); seg = (sine(f, 1.5) + 0.3 * sine(f * 2, 1.5)) * env(int(1.5 * SR), 0.01, 1.3, 3); ch[s0:s0 + len(seg)] += seg
save('chime', reverb(ch, 1.5, 0.3))
save('cuffs', metal(1800, 0.25, decay=15) + np.concatenate([np.zeros(int(0.12 * SR)), metal(2100, 0.13, decay=15)]))
save('breaker', lpv(noise(0.5) * env(int(0.5 * SR), 0.001, 0.3, 4), 500) + sine(60, 0.5) * 0.5 * env(int(0.5 * SR), 0.001, 0.5, 2) + hpv(noise(0.5), 4000) * env(int(0.5 * SR), 0.001, 0.2, 6) * 0.4)
save('cut', metal(900, 0.3, decay=10) * 0.6 + bpv(noise(0.3), 4000, 2) * env(int(0.3 * SR), 0.001, 0.06, 6))
save('scrape', bpv(noise(0.8) * env(int(0.8 * SR), 0.1, 0.6, 2), 3200, 4) + metal(600, 0.8, decay=6) * 0.15)
save('pickup', np.concatenate([sine(900, 0.06) * env(int(0.06 * SR), 0.002, 0.05, 4), sine(1300, 0.1) * env(int(0.1 * SR), 0.002, 0.09, 4)]) + pad(hpv(noise(0.04), 3000) * 0.2, 0.16))
save('zip', bpv(noise(0.3) * env(int(0.3 * SR), 0.01, 0.25, 2), 3800, 2))
save('eat', np.concatenate([bpv(noise(0.08), 1500, 1.5) * env(int(0.08 * SR), 0.002, 0.06, 4), np.zeros(int(0.12 * SR))] * 3))
save('splash', lpv(noise(1.0) * env(int(1.0 * SR), 0.01, 0.8, 3), 1200))
save('engine', loop_xfade(lpv(np.sign(np.sin(2 * np.pi * 42 * T(6.5) + 0.3 * np.sin(2 * np.pi * 3 * T(6.5)))) * 0.5 + noise(6.5) * 0.3, 300), 0.5))
save('shower_loop', loop_xfade(bpv(noise(6.5), 2500, 0.4) * 0.6 + lpv(noise(6.5), 500) * 0.3, 0.5))
# ------------------------------------------------------------------ combat
for i in range(3):
    d = 0.3; save(f'punch_{i}', sine(110 - i * 10, d, 45) * env(int(d * SR), 0.001, 0.15, 5) + bpv(noise(d), 1800, 0.8) * env(int(d * SR), 0.001, 0.03, 6) * 0.7 + lpv(noise(d), 600) * env(int(d * SR), 0.001, 0.08, 5))
save('heavy_hit', sine(80, 0.4, 35) * env(int(0.4 * SR), 0.001, 0.25, 4) + lpv(noise(0.4), 900) * env(int(0.4 * SR), 0.001, 0.15, 5))
save('block', sine(140, 0.15, 90) * env(int(0.15 * SR), 0.001, 0.08, 5) + lpv(noise(0.15), 1200) * env(int(0.15 * SR), 0.001, 0.05, 6) * 0.6)
save('whoosh', bpv(noise(0.3), 900, 0.5) * np.sin(np.linspace(0, np.pi, int(0.3 * SR))) ** 2)
save('baton', sine(160, 0.25, 60) * env(int(0.25 * SR), 0.001, 0.12, 5) + bpv(noise(0.25), 2400, 1.5) * env(int(0.25 * SR), 0.001, 0.04, 6))
for i, (f0, v) in enumerate(((95, ('a', 'u')), (110, ('o', 'a')), (85, ('u', 'o')))): save(f'grunt_{i}', voice(0.25, f0, v, 0.4, lambda u: 1.2 - 0.4 * u))
save('heartbeat', np.concatenate([sine(48, 0.18, 30) * env(int(0.18 * SR), 0.005, 0.12, 5), np.zeros(int(0.1 * SR)), sine(42, 0.18, 28) * env(int(0.18 * SR), 0.005, 0.12, 5) * 0.7, np.zeros(int(0.5 * SR))]))
# ------------------------------------------------------------------ voices (formant synthesis, no words)
for i in range(6):
    f0 = [95, 120, 105, 140, 180, 88][i]; vs = [tuple(rng.choice(list('aoeiu'), 3)) for _ in range(3)]
    parts = [np.concatenate([voice(rng.uniform(0.12, 0.25), f0 * rng.uniform(0.9, 1.15), v, 0.1), np.zeros(int(rng.uniform(0.03, 0.12) * SR))]) for v in vs]
    save(f'talk_{i}', np.concatenate(parts))
for i in range(3): save(f'shout_{i}', reverb(voice(0.7, 180 + i * 30, ('a', 'o', 'e'), 0.3, lambda u: 1 + 0.3 * np.sin(u * 3)), 2.5, 0.5))
save('laugh', np.concatenate([np.concatenate([voice(0.09, 150, ('a',), 0.4), np.zeros(int(0.07 * SR))]) for _ in range(6)]))
save('scream', reverb(voice(1.2, 320, ('a', 'e'), 0.3, lambda u: 1 + 0.15 * u), 2.5, 0.5))
save('cheer', reverb(sum(pad(voice(1.5, rng.uniform(110, 220), tuple(rng.choice(list('aoe'), 2)), 0.4), 1.6) for _ in range(10)), 1.5, 0.4))
for i in range(3):
    d = 1.4; chat = np.concatenate([voice(0.1, 130 + i * 20, (rng.choice(list('aoeiu')),), 0.2) for _ in range(9)])
    r = bpv(pad(chat, d), 1800, 1.5) + bpv(noise(d), 2000, 0.8) * 0.15
    sq = bpv(noise(0.12), 2500, 1) * 0.5; save(f'radio_{i}', np.concatenate([sq, r * 0.8, sq]))
wh = np.sign(np.sin(2 * np.pi * 2900 * T(0.9))) * 0.3 * (np.sin(np.linspace(0, 3 * np.pi, int(0.9 * SR))) > -0.2); save('whistle', lpv(wh * env(int(0.9 * SR), 0.02, 0.9, 1), 4000))
save('dog', np.concatenate([np.concatenate([bpv(sine(380, 0.14, 220) * env(int(0.14 * SR), 0.005, 0.12, 4) + noise(0.14) * 0.3, 700, 1), np.zeros(int(0.18 * SR))]) for _ in range(3)]))
# ------------------------------------------------------------------ weather & world
for i in range(2): save(f'thunder_{i}', lpv(noise(5.0) * (env(int(5.0 * SR), 0.05 + i * 0.4, 4.0, 2) + 0.6 * env(int(5.0 * SR), 0.8 + i * 0.3, 2.0, 3)), 180 + i * 100))
for i in range(3): save(f'drip_{i}', reverb(sine(1800 + i * 600, 0.08, 600) * env(int(0.08 * SR), 0.001, 0.06, 5), 1.2, 0.5))
# ------------------------------------------------------------------ UI
save('ui_hover', sine(620, 0.05) * env(int(0.05 * SR), 0.002, 0.04, 4) * 0.4)
save('ui_click', sine(880, 0.06, 660) * env(int(0.06 * SR), 0.001, 0.05, 4) + hpv(noise(0.06), 3000) * env(int(0.06 * SR), 0.001, 0.01, 6) * 0.3)
save('ui_open', sine(300, 0.18, 600) * env(int(0.18 * SR), 0.01, 0.17, 3) * 0.6 + bpv(noise(0.18), 3000, 1) * env(int(0.18 * SR), 0.01, 0.15, 3) * 0.2)
save('ui_close', sine(600, 0.15, 300) * env(int(0.15 * SR), 0.01, 0.14, 3) * 0.6)
save('ui_confirm', np.concatenate([sine(520, 0.08) * env(int(0.08 * SR), 0.002, 0.07, 3), sine(780, 0.18) * env(int(0.18 * SR), 0.002, 0.17, 3)]))
save('notify', reverb(np.concatenate([sine(440, 0.18) * env(int(0.18 * SR), 0.005, 0.17, 3), sine(660, 0.3) * env(int(0.3 * SR), 0.005, 0.28, 3)]) * 0.6, 0.8, 0.3))
ms = np.zeros(int(1.6 * SR))
for k, f in enumerate((392, 523, 659, 784)): s0 = int(k * 0.13 * SR); seg = (sine(f, 1.0) + 0.3 * sine(2 * f, 1.0)) * env(int(1.0 * SR), 0.01, 0.9, 3); ms[s0:s0 + len(seg)] += seg
save('mission', reverb(ms, 1.2, 0.3))
fl = np.zeros(int(1.4 * SR))
for k, f in enumerate((330, 262, 196)): s0 = int(k * 0.2 * SR); seg = lpv(np.sign(sine(f, 0.8)) * env(int(0.8 * SR), 0.01, 0.7, 3), 1500); fl[s0:s0 + len(seg)] += seg
save('fail', reverb(fl, 1.2, 0.3))

# ------------------------------------------------------------------ ambience beds (seamless loops)
D = 24
def babble(n, d, lo=100, hi=200):
    out = np.zeros(int(d * SR))
    for _ in range(n):
        pos = 0
        f0 = rng.uniform(lo, hi)
        while pos < len(out) - SR:
            seg = voice(rng.uniform(0.1, 0.3), f0 * rng.uniform(0.9, 1.1), tuple(rng.choice(list('aoeiu'), 2)), 0.15)
            out[pos:pos + len(seg)] += seg * rng.uniform(0.3, 1); pos += len(seg) + int(rng.uniform(0.05, 0.6) * SR)
    return out
hum = np.sin(2 * np.pi * 60 * T(D + 2)) * 0.2 + lpv(np.sign(np.sin(2 * np.pi * 120 * T(D + 2))), 400) * 0.05
save('amb_block', loop_xfade(reverb(lpv(babble(6, D + 2, 90, 170), 900) * 0.5, 2.5, 0.6)[:int((D + 2) * SR)] + hum + lpv(noise(D + 2), 200) * 0.3), 'amb')
save('amb_cafeteria', loop_xfade(reverb(bpv(babble(18, D + 2), 900, 0.4), 1.5, 0.5)[:int((D + 2) * SR)] + lpv(noise(D + 2), 300) * 0.2), 'amb')
wind = lpv(noise(D + 2), 400) * (0.6 + 0.4 * np.sin(2 * np.pi * T(D + 2) / 8)); save('amb_wind', loop_xfade(wind), 'amb')
save('amb_yard', loop_xfade(wind * 0.5 + reverb(lpv(babble(5, D + 2, 120, 220), 1200) * 0.25, 3, 0.7)[:int((D + 2) * SR)]), 'amb')
rain = hpv(noise(D + 2), 1500) * 0.4 + lpv(noise(D + 2), 500) * 0.6
for _ in range(400): p = int(rng.uniform(0, D + 1.9) * SR); rain[p:p + 200] += rng.uniform(0.3, 1) * np.exp(-np.arange(200) / 30) * rng.standard_normal(200)
save('amb_rain', loop_xfade(rain), 'amb')
tun = lpv(noise(D + 2), 120) * 1.0
for _ in range(30): p = int(rng.uniform(0, D + 1.5) * SR); s = reverb(sine(rng.uniform(1500, 3000), 0.08, 600) * env(int(0.08 * SR), 0.001, 0.06, 5), 1.2, 0.6); tun[p:p + len(s)] += s * 0.4
save('amb_tunnel', loop_xfade(tun), 'amb')
cr = np.zeros(int((D + 2) * SR)); tt = T(D + 2)
for k in range(4): cr += np.sin(2 * np.pi * (4200 + k * 300) * tt) * (np.sin(2 * np.pi * (17 + k) * tt) > 0.3) * (np.sin(2 * np.pi * (0.4 + k * 0.13) * tt) > 0) * 0.15
save('amb_night', loop_xfade(cr + wind * 0.3), 'amb')
save('amb_solitary', loop_xfade(np.sin(2 * np.pi * 50 * T(D + 2)) * 0.25 + lpv(noise(D + 2), 90) * 0.6), 'amb')
save('amb_river', loop_xfade(bpv(noise(D + 2), 700, 0.3) * (0.7 + 0.3 * np.sin(2 * np.pi * T(D + 2) / 5)) + cr * 0.3), 'amb')
save('amb_office', loop_xfade(hum * 0.6 + bpv(noise(D + 2), 3000, 0.5) * 0.04 + lpv(noise(D + 2), 200) * 0.2), 'amb')

# ------------------------------------------------------------------ score
mtof = lambda m: 440 * 2 ** ((m - 69) / 12)
def pad_chord(notes, d, bright=700, saw=False):
    t = T(d); out = np.zeros(len(t))
    for n in notes:
        for det in (-0.004, 0.004):
            ph = np.cumsum(np.full(len(t), mtof(n) * (1 + det))) / SR
            out += (2 * (ph % 1) - 1) if saw else np.sin(2 * np.pi * ph) + 0.3 * np.sin(4 * np.pi * ph)
    out = lpv(out, bright); fade = np.minimum(1, np.minimum(t / (d * 0.3), (d - t) / (d * 0.3))); return out * fade
def piano(m, d=3.0): t = T(d); f = mtof(m); return (np.sin(2 * np.pi * f * t) + 0.4 * np.sin(4 * np.pi * f * t) + 0.15 * np.sin(6 * np.pi * f * t)) * np.exp(-t * 1.6)
def score(name, chords, bar, bars, melody=True, pulse=None, drums=False, bright=700, saw=False):
    out = np.zeros(int((bar * bars + 6) * SR))
    for b in range(bars):
        ch = chords[b % len(chords)]; s0 = int(b * bar * SR); seg = pad_chord(ch, bar * 1.5, bright, saw) * 0.35; out[s0:s0 + len(seg)] += seg[:len(out) - s0]
        if melody:
            for k in range(3):
                if rng.random() < 0.7:
                    n = int(rng.choice(ch)) + 12 + (12 if rng.random() < 0.3 else 0); p = piano(n) * 0.25; q = s0 + int((k * bar / 3 + rng.uniform(0, 0.4)) * SR); out[q:q + len(p)] += p[:len(out) - q]
        if pulse:
            for k in range(int(bar / pulse)):
                q = s0 + int(k * pulse * SR); p = sine(55 if drums else 41, 0.3, 30) * env(int(0.3 * SR), 0.003, 0.25, 5) * 0.8; out[q:q + len(p)] += p[:len(out) - q]
                if drums and k % 2: h = hpv(noise(0.05), 6000) * env(int(0.05 * SR), 0.001, 0.04, 6) * 0.3; out[q + int(pulse / 2 * SR):q + int(pulse / 2 * SR) + len(h)] += h[:max(0, len(out) - q - int(pulse / 2 * SR))]
    out = reverb(out, 3.0, 0.35)[:int(bar * bars * SR) + int(3 * SR)]
    save(name, loop_xfade(out, 3.0), 'music')
score('menu', [[38, 45, 50, 53], [34, 41, 46, 50], [36, 43, 48, 51], [33, 40, 45, 48]], 8, 12)
score('explore', [[45, 52, 57, 60], [41, 48, 53, 57], [43, 50, 55, 58], [40, 47, 52, 55]], 9, 12)
score('tension', [[40, 46, 52, 55], [41, 47, 53, 56]], 6, 8, melody=False, pulse=0.8)
score('chase', [[40, 47, 52, 55], [38, 45, 50, 54], [41, 48, 53, 57]], 3.2, 14, melody=False, pulse=0.4, drums=True, bright=1500, saw=True)
score('solitary', [[36, 42, 48], [35, 41, 47]], 10, 6, melody=False)
score('ending', [[45, 52, 57, 61, 64], [50, 57, 62, 66], [47, 54, 59, 62, 66], [52, 59, 64, 68]], 7, 10)
print('audio done')
