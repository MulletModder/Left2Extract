#!/usr/bin/env python3
"""Left2Extract sound effects, synthesised from physical-ish models instead of square waves:
filtered noise bodies, transients, pitch-dropping thumps, modal metal resonances, formant voices,
room / outdoor reverbs. 32 kHz mono 16-bit WAVs."""
import sys, os, wave
import numpy as np
from scipy import signal

SR = 32000
rng = np.random.default_rng(1234)
OUT = sys.argv[1] if len(sys.argv) > 1 else 'sfx_out'
os.makedirs(OUT, exist_ok=True)

def T(d): return np.arange(int(d * SR)) / SR
def noise(d): return rng.standard_normal(int(d * SR))
def bp(x, lo, hi, o=2): return signal.sosfilt(signal.butter(o, [lo, hi], 'bandpass', fs=SR, output='sos'), x)
def lp(x, f, o=2): return signal.sosfilt(signal.butter(o, f, 'lowpass', fs=SR, output='sos'), x)
def hp(x, f, o=2): return signal.sosfilt(signal.butter(o, f, 'highpass', fs=SR, output='sos'), x)
def env(d, a, k):
    t = T(d); return np.minimum(1, t / max(a, 1e-4)) * np.exp(-t / k)
def pad(x, n): return np.pad(x, (0, max(0, n - len(x))))[:n]
def at(base, x, t0, g=1.0):
    i = int(t0 * SR); n = min(len(x), len(base) - i)
    if n > 0: base[i:i + n] += g * x[:n]
    return base
def sweep_sine(d, f0, f1, k):
    t = T(d); f = f1 + (f0 - f1) * np.exp(-t / k)
    return np.sin(2 * np.pi * np.cumsum(f) / SR)
def modal(d, freqs, decays, amps):
    t = T(d); return sum(a * np.sin(2 * np.pi * f * t + rng.random() * 6) * np.exp(-t / k) for f, k, a in zip(freqs, decays, amps))
def reverb(x, d=0.8, k=0.25, mix=0.25, lo=300, hi=6000, pre=0.012):
    ir = bp(noise(d), lo, hi) * np.exp(-T(d) / k)
    ir = np.concatenate([np.zeros(int(pre * SR)), ir]); ir /= np.sqrt((ir ** 2).sum())
    w = signal.fftconvolve(x, ir)[:len(x) + len(ir)]
    y = pad(x, len(w)) + mix * w * 0.35
    return y
def slap(x, delay=0.09, g=0.35, f=2500):
    y = pad(x, len(x) + int(delay * SR) * 2)
    e = lp(np.concatenate([np.zeros(int(delay * SR)), x]), f)
    return y + g * pad(e, len(y))
def mix(*xs):
    n = max(len(x) for x in xs); return sum(pad(x, n) for x in xs)
def shape(x, drive=1.5): return np.tanh(x * drive) / np.tanh(drive)
def fade(x, a=0.002, r=0.02):
    n = len(x); e = np.ones(n)
    na, nr = int(a * SR), int(r * SR)
    if na: e[:na] = np.linspace(0, 1, na)
    if nr: e[-nr:] *= np.linspace(1, 0, nr)
    return x * e
def norm(x, peak=0.9):
    m = np.abs(x).max(); return x * (peak / m) if m > 0 else x
def trim(x, d): return x[:int(d * SR)]
def save(name, x, peak=0.9, d=None, rel=0.03):
    if d: x = pad(x, int(d * SR))
    x = fade(norm(x, peak), r=rel)
    with wave.open(f'{OUT}/{name}.wav', 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype('<i2').tobytes())

# ------------------------------------------------------------------ guns
def gunshot(dur, crack=1.0, body_lo=180, body_hi=2600, body_k=0.05, thump_f=(110, 45), thump_k=0.07, thump=1.0,
            mech=0.3, tail=0.5, slapd=0.11, drive=2.2):
    x = np.zeros(int(dur * SR))
    c = hp(noise(0.006), 2500) * env(0.006, 0.0002, 0.0015) * 2.2 * crack      # supersonic crack / muzzle blast front
    b = bp(noise(dur), body_lo, body_hi) * env(dur, 0.0005, body_k) * 1.4       # muzzle blast body
    th = sweep_sine(dur, thump_f[0], thump_f[1], 0.03) * env(dur, 0.001, thump_k) * thump
    m = modal(0.05, [3100, 4700, 6900], [0.006, 0.004, 0.003], [0.5, 0.35, 0.25]) * mech   # action
    x = at(x, b, 0) + at(np.zeros_like(x), th, 0) + at(np.zeros_like(x), c, 0) + at(np.zeros_like(x), m, 0.002)
    x = shape(x, drive)
    x = slap(x, slapd, 0.32, 2000)                                               # building slapback
    t = lp(bp(noise(dur + 0.6), 120, 1800) * env(dur + 0.6, 0.02, 0.18 + tail * 0.25), 1400) * 0.22 * tail
    n = max(len(x), len(t))
    return pad(x, n) + pad(t, n)

def mech_click(d=0.03, f=(2600, 4100, 6300), k=0.005, g=1.0):
    return (modal(d, f, [k, k * 0.7, k * 0.5], [1, 0.6, 0.4]) + hp(noise(d), 3000) * env(d, 0.0001, k * 0.5) * 0.6) * g

def rifle():
    return gunshot(0.42, crack=1.1, body_k=0.045, thump_f=(120, 50), thump_k=0.06, mech=0.35, tail=0.7)
def smg():
    return gunshot(0.22, crack=0.7, body_lo=300, body_hi=3500, body_k=0.028, thump_f=(150, 70), thump_k=0.035, thump=0.6, mech=0.45, tail=0.35, drive=2.0)
def pistol():
    return gunshot(0.3, crack=0.8, body_lo=250, body_hi=3200, body_k=0.035, thump_f=(140, 60), thump_k=0.045, thump=0.7, mech=0.5, tail=0.45)
def revolver():
    x = gunshot(0.6, crack=1.3, body_lo=150, body_hi=2400, body_k=0.06, thump_f=(105, 42), thump_k=0.08, thump=1.2, mech=0.1, tail=0.9, drive=2.6)
    ring = modal(0.4, [1820, 2930, 4410], [0.06, 0.04, 0.03], [0.12, 0.08, 0.05])          # cylinder ring
    return at(x, ring, 0.003)
def shotgun():
    x = gunshot(0.75, crack=1.0, body_lo=90, body_hi=2200, body_k=0.085, thump_f=(90, 36), thump_k=0.11, thump=1.5, mech=0.2, tail=1.0, drive=2.8)
    # pump: slide back + forward
    p1 = mix(mech_click(0.05, (1500, 2600, 4200), 0.009, 0.35), bp(noise(0.06), 800, 3000) * env(0.06, 0.005, 0.02) * 0.25)
    p2 = mech_click(0.05, (1700, 2900, 4600), 0.008, 0.45)
    x = pad(x, int(0.75 * SR))
    at(x, p1, 0.42); at(x, p2, 0.55)
    return x
def reload():
    x = np.zeros(int(0.45 * SR))
    at(x, mech_click(0.04, (2200, 3600, 5600), 0.006, 0.7), 0.0)                                  # mag release
    at(x, bp(noise(0.08), 600, 2500) * env(0.08, 0.01, 0.03) * 0.25, 0.02)                         # mag slide out
    at(x, mix(mech_click(0.05, (1600, 2800, 4300), 0.008, 1.0), lp(noise(0.03), 600) * env(0.03, 0.0005, 0.008)), 0.2)   # mag seats
    at(x, mech_click(0.04, (2500, 4000, 6100), 0.005, 0.8), 0.33)                                 # bolt back
    at(x, mech_click(0.05, (2000, 3300, 5100), 0.007, 1.0), 0.38)                                 # bolt home
    return reverb(x, 0.3, 0.06, 0.25)

# ------------------------------------------------------------------ melee & impacts
def whoosh(d, f0, f1, g=1.0, width=0.6):
    t = T(d); n = noise(d); y = np.zeros_like(n)
    fc = np.geomspace(f0, f1, 16)
    seg = len(n) // 16
    for i, f in enumerate(fc):
        s = bp(n, f * (1 - width / 2), f * (1 + width / 2))[i * seg:(i + 1) * seg + seg]
        y[i * seg:i * seg + len(s)] += s * np.hanning(len(s)) * 0.6
    bell = np.sin(np.pi * np.clip(t / d, 0, 1)) ** 1.6
    return y * bell * g
def thud(d=0.2, f=(95, 45), k=0.05, g=1.0, click=0.3):
    return mix(sweep_sine(d, f[0], f[1], 0.02) * env(d, 0.001, k) + lp(noise(d), 900) * env(d, 0.0005, k * 0.4) * 0.8,
               hp(noise(0.004), 2000) * click) * g
def flesh(d=0.25, g=1.0):
    wet = bp(noise(d), 400, 2400) * env(d, 0.001, 0.035) * (0.6 + 0.4 * np.sin(2 * np.pi * 37 * T(d)))
    return mix(thud(d, (110, 55), 0.04, 0.9, 0.15), wet * 0.8) * g
def swoosh(): return reverb(whoosh(0.24, 500, 2600, 1.0), 0.3, 0.06, 0.15)
def slash():
    x = pad(whoosh(0.16, 700, 3500, 0.7), int(0.32 * SR)); at(x, flesh(0.2, 1.0), 0.11)
    at(x, bp(noise(0.12), 2500, 7000) * env(0.12, 0.001, 0.025) * 0.5, 0.11)   # blade edge
    return reverb(x, 0.3, 0.06, 0.18)
def chop():
    x = pad(whoosh(0.18, 300, 1800, 0.6), int(0.4 * SR)); at(x, flesh(0.25, 1.2), 0.13)
    at(x, thud(0.25, (70, 35), 0.07, 0.9, 0.4), 0.13)
    return reverb(x, 0.3, 0.07, 0.18)
def punch():
    x = pad(whoosh(0.08, 600, 1500, 0.3), int(0.22 * SR)); at(x, thud(0.18, (120, 55), 0.035, 1.0, 0.6), 0.05)
    at(x, bp(noise(0.05), 800, 3000) * env(0.05, 0.0005, 0.01) * 0.5, 0.05)
    return x
def clang():
    hit = modal(0.6, [612, 1453, 2380, 3517, 5020], [0.18, 0.12, 0.08, 0.05, 0.03], [0.6, 0.8, 0.5, 0.35, 0.2])
    x = pad(whoosh(0.1, 400, 1400, 0.3), int(0.6 * SR)); at(x, mix(hit, thud(0.2, (140, 70), 0.03, 0.7, 0.8)), 0.07)
    return reverb(x, 0.4, 0.08, 0.2)
def shove():
    x = pad(whoosh(0.14, 250, 900, 0.6, 1.0), int(0.3 * SR)); at(x, thud(0.2, (85, 40), 0.05, 1.0, 0.2), 0.1)
    at(x, bp(noise(0.12), 300, 1500) * env(0.12, 0.002, 0.03) * 0.5, 0.1)       # clothing / body
    return x
def throw():
    return whoosh(0.25, 350, 1400, 1.0, 0.8)

# ------------------------------------------------------------------ explosions & weather
def explosion(d=1.6, size=1.0):
    x = np.zeros(int(d * SR))
    at(x, hp(noise(0.01), 1500) * env(0.01, 0.0002, 0.003) * 2.5, 0)
    low = lp(noise(d), 180, 4) * env(d, 0.004, 0.35 * size) * 3.5
    mid = bp(noise(d), 200, 2200) * env(d, 0.002, 0.12 * size) * 1.6
    th = sweep_sine(d, 70, 28, 0.08) * env(d, 0.003, 0.25 * size) * 1.6
    x += low + mid + th
    for _ in range(int(40 * size)):                                         # debris
        t0 = 0.08 + rng.random() ** 1.5 * (d - 0.3)
        at(x, bp(noise(0.02), 1500, 6000) * env(0.02, 0.0002, 0.004) * rng.random() * 0.25 * np.exp(-t0 * 2), t0)
    x = shape(x, 1.8)
    return reverb(x, 1.2, 0.45, 0.4, 100, 3000)
def boom(): return trim(explosion(1.4), 2.2)
def thunder():
    d = 2.6; t = T(d)
    rum = lp(noise(d), 160, 4)
    swell = np.zeros_like(t)
    for _ in range(9):
        c = rng.random() * 1.6 + 0.05; w = 0.05 + rng.random() * 0.3
        swell += np.exp(-((t - c) / w) ** 2) * (0.4 + rng.random())
    swell = swell * np.exp(-t / 1.1)
    crack = bp(noise(d), 300, 2500) * np.exp(-t / 0.18) * 0.6 * (t > 0.02)
    x = rum * swell * 3 + crack + lp(noise(d), 60) * np.exp(-t / 1.0) * 2
    return reverb(shape(x, 1.5), 1.5, 0.6, 0.5, 80, 2000)
def ignite():
    d = 0.75; t = T(d)
    whomp = lp(noise(d), 500) * (np.minimum(1, t / 0.08) * np.exp(-t / 0.35)) * 2.5
    roar = bp(noise(d), 300, 3000) * np.exp(-t / 0.3) * 0.7
    x = whomp + roar
    for _ in range(25):
        at(x, hp(noise(0.006), 2000) * env(0.006, 0.0001, 0.0015) * rng.random() * 0.6, rng.random() * d * 0.9)
    return x
def glass_shatter(d=1.6, n=70, big=1.0):
    x = np.zeros(int(d * SR))
    at(x, mix(hp(noise(0.03), 1500) * env(0.03, 0.0003, 0.008) * 2.0, thud(0.15, (90, 45), 0.04, 1.2 * big, 0.5)), 0)
    for _ in range(n):
        t0 = rng.random() ** 2 * (d - 0.25)
        f = rng.uniform(2500, 9000)
        sh = modal(0.15, [f, f * 1.47, f * 2.13], [0.03, 0.02, 0.012], [1, 0.6, 0.4]) * rng.uniform(0.1, 0.5) * np.exp(-t0 * 1.5)
        at(x, sh, t0)
    at(x, hp(noise(d), 3000) * np.exp(-T(d) / 0.3) * 0.3, 0)
    return reverb(x, 0.8, 0.25, 0.3, 1000, 9000)
def crash(): return glass_shatter(1.6, 90, 1.4)
def jar():
    x = glass_shatter(0.6, 30, 0.5)
    t = T(0.6); sp = bp(noise(0.6), 300, 1800) * np.exp(-t / 0.15) * (0.6 + 0.4 * np.sin(2 * np.pi * 23 * t)) * 0.9
    n = max(len(x), len(sp)); return pad(x, n) + pad(sp, n)
def burst():   # a bloater pops: wet, heavy
    d = 0.7; t = T(d)
    pop = thud(d, (75, 30), 0.08, 1.6, 0.4)
    wet = bp(noise(d), 200, 1600) * np.exp(-t / 0.12) * (0.5 + 0.5 * np.abs(np.sin(2 * np.pi * 17 * t))) * 1.2
    sp = 0
    x = mix(pop, wet)
    for _ in range(18):
        at(x, bp(noise(0.04), 500, 2500) * env(0.04, 0.001, 0.01) * rng.random() * 0.5, 0.08 + rng.random() * 0.5)
    return reverb(x, 0.5, 0.15, 0.25)
def slam():
    x = mix(thud(0.8, (60, 25), 0.18, 2.0, 0.6), lp(noise(0.8), 300) * env(0.8, 0.002, 0.12) * 1.5)
    for _ in range(25):
        at(x, bp(noise(0.03), 800, 4000) * env(0.03, 0.0005, 0.008) * rng.random() * 0.35, 0.03 + rng.random() * 0.5)
    return reverb(shape(x, 1.6), 0.9, 0.3, 0.35, 80, 3000)

# ------------------------------------------------------------------ voices (formant synthesis)
FORM = {'uh': ([600, 1000, 2450], [80, 90, 120]), 'ah': ([750, 1200, 2600], [90, 100, 130]),
        'oh': ([500, 850, 2500], [80, 90, 120]), 'eh': ([550, 1750, 2500], [80, 100, 130]), 'aa': ([850, 1400, 2700], [110, 120, 150])}
def glottal(d, f0, jitter=0.03, vib=(0, 0), drift=None):
    t = T(d)
    f = np.full_like(t, f0) if drift is None else drift(t)
    f = f * (1 + jitter * lp(rng.standard_normal(len(t)), 30) * 6) * (1 + vib[1] * np.sin(2 * np.pi * vib[0] * t))
    ph = np.cumsum(f) / SR
    saw = 2 * (ph % 1) - 1
    return saw - lp(saw, 60)
def formant(src, vowel, shift=1.0, extra_noise=0.0):
    fs, bws = FORM[vowel]
    y = 0
    for i, (f, bw) in enumerate(zip(fs, bws)):
        f *= shift
        b, a = signal.iirpeak(f, f / (bw * 1.4), fs=SR)
        y = y + signal.lfilter(b, a, src) * [1.0, 0.7, 0.35][i]
    return y
def voice(d, f0, vowel, shift=1.0, breath=0.3, rough=0.3, drive=2.0, vib=(5, 0.02), drift=None, a=0.05, r=0.25):
    t = T(d)
    src = glottal(d, f0, 0.02 + rough * 0.05, vib, drift)
    src = src * (1 + rough * lp(rng.standard_normal(len(t)), 80) * 4)          # growl / subharmonic roughness
    n = bp(noise(d), 500, 5000) * breath
    y = formant(src + n, vowel, shift)
    e = np.minimum(1, t / a) * np.minimum(1, (d - t) / r)
    return shape(y * e, drive)
def groan1():
    v = voice(0.95, 82, 'uh', 0.95, 0.45, 0.6, 2.5, (3.5, 0.04), lambda t: 92 - 16 * t)
    return reverb(v, 0.5, 0.15, 0.25)
def groan2():
    v = voice(1.15, 70, 'oh', 0.9, 0.55, 0.7, 2.8, (2.5, 0.05), lambda t: 75 + 12 * np.sin(t * 5) - 10 * t)
    return reverb(v, 0.5, 0.15, 0.25)
def hurt():
    v = voice(0.28, 135, 'uh', 1.0, 0.4, 0.25, 2.2, (0, 0), lambda t: 150 - 70 * t, a=0.01, r=0.12)
    return pad(v, int(0.3 * SR)) + pad(thud(0.15, (100, 50), 0.03, 0.4, 0.2), int(0.3 * SR))
def roar():
    d = 1.5
    v = voice(d, 58, 'aa', 0.8, 0.9, 1.2, 4.0, (7, 0.05), lambda t: 50 + 25 * np.exp(-((t - 0.45) / 0.35) ** 2), a=0.08, r=0.4)
    v = mix(v, lp(noise(d), 250) * np.minimum(1, T(d) / 0.1) * np.exp(-T(d) / 0.8) * 0.8)
    return reverb(v, 1.0, 0.35, 0.35, 100, 4000)
def scream():
    d = 1.6
    v = voice(d, 420, 'aa', 1.25, 0.8, 0.6, 3.2, (6.5, 0.04), lambda t: 380 + 180 * np.exp(-((t - 0.4) / 0.4) ** 2) - 60 * t, a=0.06, r=0.45)
    v = mix(v, voice(d, 627, 'eh', 1.3, 0.3, 0.6, 3.0, (7, 0.05), lambda t: 560 + 200 * np.exp(-((t - 0.45) / 0.4) ** 2), a=0.08, r=0.45) * 0.5)
    return reverb(v, 1.0, 0.35, 0.4, 300, 6000)
def leaper():   # hiss + snarling screech as it pounces
    d = 0.5; t = T(d)
    hiss = bp(noise(d), 2500, 8000) * np.minimum(1, t / 0.05) * np.exp(-t / 0.2) * 0.8
    v = voice(d, 310, 'eh', 1.35, 0.9, 0.9, 3.5, (12, 0.06), lambda t: 260 + 200 * t, a=0.04, r=0.15)
    return reverb(mix(hiss, v * 0.9), 0.4, 0.12, 0.25)

# ------------------------------------------------------------------ items & world
def bandage():   # tape rip + cloth
    d = 0.6; t = T(d)
    am = (np.abs(np.sin(2 * np.pi * 70 * t)) > 0.3) * (0.6 + 0.4 * rng.random(len(t)))
    rip = bp(noise(d), 1500, 7000) * lp(am.astype(float), 400) * np.sin(np.pi * np.clip(t / 0.45, 0, 1)) * 1.2
    return mix(rip, bp(noise(0.2), 300, 1500) * env(0.2, 0.01, 0.06) * 0.4)
def inject():
    x = np.zeros(int(0.9 * SR))
    at(x, mech_click(0.03, (3000, 4800, 7000), 0.004, 0.8), 0)                        # cap off
    at(x, thud(0.1, (180, 90), 0.02, 0.5, 0.3), 0.18)                                 # into the thigh
    at(x, bp(noise(0.45), 3000, 8000) * env(0.45, 0.02, 0.25) * 0.35, 0.2)           # pressure hiss
    at(x, voice(0.3, 120, 'uh', 1.0, 0.6, 0.3, 2, (0, 0), lambda t: 125 - 30 * t, a=0.02, r=0.15) * 0.35, 0.22)
    return x
def pickup():
    x = np.zeros(int(0.25 * SR))
    at(x, bp(noise(0.1), 400, 2500) * env(0.1, 0.005, 0.03) * 0.6, 0)                # grab
    at(x, mech_click(0.05, (1800, 2900, 4500), 0.01, 0.6), 0.05)
    at(x, mech_click(0.05, (2200, 3500, 5200), 0.008, 0.4), 0.11)
    return x
def relay():
    d = 0.85; t = T(d)
    clunk = thud(0.3, (140, 70), 0.04, 1.0, 0.5) + modal(0.3, [890, 1720, 2610], [0.05, 0.03, 0.02], [0.5, 0.3, 0.2])
    hum = sum(np.sin(2 * np.pi * 60 * k * t) / k for k in range(1, 9)) * 0.18 * np.minimum(1, np.maximum(0, (t - 0.08)) / 0.1) * np.exp(-np.maximum(0, t - 0.5) / 0.1)
    x = mix(clunk, hum)
    for _ in range(14):
        at(x, hp(noise(0.004), 3000) * env(0.004, 0.0001, 0.001) * rng.random() * 0.7, 0.05 + rng.random() * 0.3)
    return reverb(x, 0.5, 0.12, 0.25)
def radio():
    d = 0.95; t = T(d)
    x = np.zeros(len(t))
    at(x, mech_click(0.03, (1800, 3200, 4700), 0.006, 0.6), 0)
    stat = bp(noise(d), 500, 4000) * 0.25
    sq = np.sin(2 * np.pi * 2400 * t) * np.exp(-t / 0.05) * 0.25                         # squelch tone
    # garbled distant voice
    syl = (np.sin(2 * np.pi * 4.5 * t) > -0.2).astype(float); syl = lp(syl, 20)
    v = formant(glottal(d, 135, 0.05, (4, 0.08)), 'ah') * syl * 0.5
    v = bp(v, 350, 2800, 4)
    x += (stat + shape(v, 3)) * np.minimum(1, t / 0.05) * np.minimum(1, (d - t) / 0.12) + sq
    at(x, hp(noise(0.06), 2000) * env(0.06, 0.001, 0.02) * 0.5, d - 0.08)            # squelch tail
    return x
def alarm():   # car alarm: whooping siren + horn
    d = 1.2; t = T(d)
    f = 900 + 500 * (0.5 + 0.5 * signal.sawtooth(2 * np.pi * 2.5 * t, 1))
    ph = np.cumsum(f) / SR
    s = signal.square(2 * np.pi * ph, 0.5) * 0.5 + np.sin(2 * np.pi * ph) * 0.5
    s = bp(s, 600, 4500)
    return reverb(shape(s, 2) * 0.8, 0.6, 0.2, 0.4, 400, 5000)
def engine():  # humvee diesel idle/rev, loop-friendly 0.5 s
    d = 0.5; t = T(d)
    fire = 36.0
    pulses = np.zeros(len(t))
    for k in range(int(d * fire)):
        at(pulses, lp(noise(0.03), 400) * env(0.03, 0.001, 0.008) * (0.7 + 0.3 * rng.random()), k / fire)
    body = sum(np.sin(2 * np.pi * fire * h * t + h) / h for h in (1, 2, 3, 4, 6)) * 0.35
    x = lp(pulses * 2 + body, 900) + bp(noise(d), 1500, 4000) * 0.04
    return shape(x, 1.5)
def rotor():   # helicopter: blade slap + turbine whine
    d = 0.5; t = T(d)
    x = np.zeros(len(t))
    for k in range(6):
        at(x, (lp(noise(0.06), 500) + bp(noise(0.06), 200, 1200) * 0.5) * env(0.06, 0.004, 0.018) * 1.5, k / 12)
    whine = np.sin(2 * np.pi * 2900 * t + 2 * np.sin(2 * np.pi * 3 * t)) * 0.05 + bp(noise(d), 2500, 4000) * 0.05
    return shape(x + whine + lp(noise(d), 120) * 0.4, 1.4)
def skid():
    d = 1.1; t = T(d)
    f = 1350 + 120 * np.sin(2 * np.pi * 3.1 * t) + 80 * lp(rng.standard_normal(len(t)), 8) * 8
    tone = np.sin(2 * np.pi * np.cumsum(f) / SR) + 0.4 * np.sin(2 * np.pi * np.cumsum(f * 2.02) / SR)
    sq = tone * (0.6 + 0.4 * lp(rng.standard_normal(len(t)), 30) * 5)
    gr = bp(noise(d), 300, 2500) * 0.5
    e = np.minimum(1, t / 0.05) * np.minimum(1, (d - t) / 0.3)
    return reverb(shape((sq * 0.5 + gr) * e, 2), 0.6, 0.2, 0.3)

# ------------------------------------------------------------------ UI (clean, soft, not chiptune)
def bell(d, f, k=0.2, partials=((1, 1), (2.0, 0.4), (3.01, 0.2), (4.2, 0.08))):
    t = T(d); return sum(a * np.sin(2 * np.pi * f * m * t) * np.exp(-t / (k / m ** 0.5)) for m, a in partials) * np.minimum(1, t / 0.002)
def menu(): return reverb(mix(bell(0.07, 1760, 0.02) * 0.6, hp(noise(0.004), 4000) * 0.15), 0.2, 0.05, 0.2)
def back(): return reverb(mix(bell(0.16, 880, 0.04) * 0.5, bell(0.08, 660, 0.03) * 0.4), 0.2, 0.05, 0.2)
def beep(): return bell(0.1, 1320, 0.035, ((1, 1), (2, 0.15)))
def objective():
    x = np.zeros(int(0.9 * SR))
    at(x, bell(0.8, 784, 0.35), 0); at(x, bell(0.7, 1175, 0.3) * 0.8, 0.14)
    return reverb(x, 0.8, 0.3, 0.35, 400, 7000)

SFX = {k: v for k, v in dict(
    rifle=rifle, smg=smg, pistol=pistol, revolver=revolver, shotgun=shotgun, reload=reload,
    swoosh=swoosh, slash=slash, chop=chop, punch=punch, clang=clang, shove=shove, throw=throw,
    boom=boom, thunder=thunder, ignite=ignite, crash=crash, jar=jar, burst=burst, slam=slam,
    groan1=groan1, groan2=groan2, hurt=hurt, roar=roar, scream=scream, leaper=leaper,
    bandage=bandage, inject=inject, pickup=pickup, relay=relay, radio=radio, alarm=alarm,
    engine=engine, rotor=rotor, skid=skid, menu=menu, back=back, beep=beep, objective=objective).items()}
LEN = dict(engine=0.5, rotor=0.5, alarm=1.2, menu=0.08, beep=0.1, back=0.18, smg=0.45, rifle=0.7, pistol=0.6, revolver=0.9, thunder=3.2, crash=1.8, relay=1.0, objective=1.3)
COMP = dict(crash=3, jar=3, relay=2.5, reload=2.5, inject=2.5, pickup=2, slash=2, chop=2, clang=2, burst=2.5, radio=1.8)
PEAK = dict(menu=0.5, back=0.5, beep=0.5, objective=0.7, pickup=0.7, engine=0.8, rotor=0.8, alarm=0.6, groan1=0.75, groan2=0.75, radio=0.7)
REL = dict(engine=0.004, rotor=0.004)
for name, fn in SFX.items():
    x = fn()
    if name in COMP: x = shape(norm(x, 1.0), COMP[name])
    rel = REL.get(name, min(0.12, LEN[name] * 0.4) if name in LEN else 0.03)
    save(name, x, PEAK.get(name, 0.92), LEN.get(name), rel)
print(len(SFX), 'sounds ->', OUT)
