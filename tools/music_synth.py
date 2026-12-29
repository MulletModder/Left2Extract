#!/usr/bin/env python3
"""Left2Extract music: original bluegrass-horror pieces built around a plucked banjo
(Karplus-Strong strings with a drum-head body), upright bass, a low bowed drone and room reverb.
Loops are seamless: each piece is an exact number of bars with its reverb tail wrapped to the start.
  title_theme  - lonesome, slow, Dm       storm_theme - Schmitts Creek, driving rolls, Am
  mall_theme   - The Maul, daytime, uneasy Em with a tinny shop-radio feel
22.05 kHz stereo 16-bit WAV."""
import sys, os, wave
import numpy as np
from scipy import signal

SR = 22050
rng = np.random.default_rng(7)
OUT = sys.argv[1] if len(sys.argv) > 1 else 'music_out'
os.makedirs(OUT, exist_ok=True)

NOTE = {'C': 0, 'C#': 1, 'Db': 1, 'D': 2, 'D#': 3, 'Eb': 3, 'E': 4, 'F': 5, 'F#': 6, 'Gb': 6, 'G': 7, 'G#': 8, 'Ab': 8, 'A': 9, 'A#': 10, 'Bb': 10, 'B': 11}
def hz(n):   # 'A4'
    name, octv = n[:-1], int(n[-1])
    return 440.0 * 2 ** ((NOTE[name] + 12 * (octv + 1) - 69) / 12)

def ks(f, dur, bright=0.75, decay=0.996, pick=0.12):
    """Karplus-Strong string with fractional delay; bright = how much high end the pick leaves"""
    n = int(dur * SR)
    D = SR / f - 0.5
    K = int(D); w = D - K
    exc = rng.uniform(-1, 1, n) * (np.arange(n) < K + 1)
    # pick position comb: removes harmonics at multiples of 1/pick
    p = max(1, int(K * pick)); exc[p:] -= exc[:-p] * 0.9 if p < n else 0
    exc = signal.lfilter([bright, 1 - bright], [1], exc)
    a = np.zeros(K + 2); a[0] = 1; a[K] = -decay * (1 - w) * 0.5 - decay * 0.5 * (1 - w); a[K + 1] = -decay * w
    # simple average + fractional tap
    a[K] = -decay * (1 - w); a[K + 1] = -decay * w
    y = signal.lfilter([1], a, exc)
    y = signal.lfilter([0.5, 0.5], [1], y)
    return y

def peak(x, f, q, gain_db):
    A = 10 ** (gain_db / 40); w0 = 2 * np.pi * f / SR; al = np.sin(w0) / (2 * q)
    b = [1 + al * A, -2 * np.cos(w0), 1 - al * A]; a = [1 + al / A, -2 * np.cos(w0), 1 - al / A]
    return signal.lfilter(b, a, x)
def hp(x, f): return signal.sosfilt(signal.butter(2, f, 'highpass', fs=SR, output='sos'), x)
def lp(x, f): return signal.sosfilt(signal.butter(2, f, 'lowpass', fs=SR, output='sos'), x)
def bp(x, a, b): return signal.sosfilt(signal.butter(2, [a, b], 'bandpass', fs=SR, output='sos'), x)

def banjo(note, dur=1.2, vel=1.0, tone=0.8):
    f = hz(note) if isinstance(note, str) else note
    y = ks(f, dur, bright=tone, decay=0.9935, pick=0.13)
    t = np.arange(len(y)) / SR
    y *= np.exp(-t / 0.55)                                   # banjos die fast
    y = hp(y, 140)
    y = peak(y, 520, 1.2, 5)                                 # drum-head boom
    y = peak(y, 2300, 1.5, 7)                                # the twang
    y = peak(y, 4200, 2.0, 3)
    click = bp(rng.standard_normal(int(0.004 * SR)), 2500, 7000) * 0.25   # finger pick
    y[:len(click)] += click
    return y * vel

def bass(note, dur=0.9, vel=1.0):
    f = hz(note)
    y = ks(f, dur, bright=0.35, decay=0.998, pick=0.2)
    t = np.arange(len(y)) / SR
    y = lp(y * np.exp(-t / 0.7), 900) * 1.6
    y += np.sin(2 * np.pi * f * t) * np.exp(-t / 0.5) * 0.5   # body thump
    return y * vel

def drone(notes, dur, vel=0.12, bright=900):
    t = np.arange(int(dur * SR)) / SR
    y = 0
    for n in notes:
        f = hz(n)
        vib = 1 + 0.003 * np.sin(2 * np.pi * 4.8 * t + rng.random() * 6)
        ph = np.cumsum(f * vib) / SR
        y = y + signal.sawtooth(2 * np.pi * ph) + 0.5 * signal.sawtooth(2 * np.pi * ph * 1.003)
    y = lp(y, bright)
    swell = np.minimum(1, t / 1.2) * np.minimum(1, (dur - t) / 1.2)
    return y * swell * vel

def reverb(d=2.2, k=0.7, seed=0):
    r = np.random.default_rng(seed)
    n = int(d * SR); t = np.arange(n) / SR
    ir = r.standard_normal(n) * np.exp(-t / k)
    ir = signal.sosfilt(signal.butter(2, [200, 5000], 'bandpass', fs=SR, output='sos'), ir)
    ir[:int(0.02 * SR)] = 0
    return ir / np.sqrt((ir ** 2).sum())

class Track:
    def __init__(self, bpm, bars, beats=4):
        self.beat = 60 / bpm
        self.len = int(round(bars * beats * self.beat * SR))
        self.L = np.zeros(self.len + SR * 4); self.R = np.zeros(self.len + SR * 4)
    def add(self, x, t, pan=0.0, g=1.0):
        i = int(t * SR)
        n = min(len(x), len(self.L) - i)
        if n <= 0: return
        self.L[i:i + n] += x[:n] * g * np.sqrt(0.5 * (1 - pan))
        self.R[i:i + n] += x[:n] * g * np.sqrt(0.5 * (1 + pan))
    def render(self, wet=0.3, name='x', peak_=0.85):
        out = []
        for ch, seed in ((self.L, 1), (self.R, 2)):
            w = signal.fftconvolve(ch, reverb(seed=seed))[:len(ch)]
            y = ch + w * wet * 3
            # wrap everything past the loop point back to the start
            body = y[:self.len].copy()
            tail = y[self.len:]
            body[:len(tail)] += tail[:len(body)]
            out.append(body)
        st = np.stack(out, 1)
        st = np.tanh(st / np.abs(st).max() * 1.3) / np.tanh(1.3) * peak_
        with wave.open(f'{OUT}/{name}.wav', 'wb') as f:
            f.setnchannels(2); f.setsampwidth(2); f.setframerate(SR)
            f.writeframes((st * 32767).astype('<i2').tobytes())
        print(name, round(self.len / SR, 1), 's')

# banjo roll patterns: indices into (thumb, index, middle) chord voicing + 'd' = 5th-string drone
FORWARD = [0, 1, 2, 0, 1, 2, 0, 2]
ALT = [0, 1, 0, 2, 0, 1, 0, 2]
BACK = [2, 1, 0, 2, 1, 0, 2, 1]
FWD_DRONE = [0, 1, 'd', 0, 2, 'd', 1, 2]

def roll(tr, t0, voicing, pattern, step, drone_note, vel=0.8, swing=0.0, humanize=0.006, pan=0.15):
    for k, p in enumerate(pattern):
        n = drone_note if p == 'd' else voicing[p]
        t = t0 + k * step + (swing * step if k % 2 else 0) + rng.normal(0, humanize)
        accent = 1.0 if k % 4 == 0 else 0.78
        tr.add(banjo(n, 0.9, vel * accent * rng.uniform(0.9, 1.05), tone=0.82), max(0, t), pan + rng.uniform(-0.05, 0.05))

# ------------------------------------------------------------------ title: lonesome, Dm, slow
def title():
    bpm = 72; tr = Track(bpm, 16); b = tr.beat
    prog = [('D3', ['D4', 'F4', 'A4'], 'A4'), ('Bb2', ['D4', 'F4', 'Bb4'], 'A4'), ('F3', ['C4', 'F4', 'A4'], 'A4'), ('A2', ['C#4', 'E4', 'A4'], 'A4')]
    melody = [('A4', 0, 2), ('F4', 2, 1), ('E4', 3, 1), ('D4', 4, 3), ('C4', 7, 1), ('Bb3', 8, 2), ('D4', 10, 1), ('F4', 11, 1), ('E4', 12, 4),
              ('A4', 16, 2), ('C5', 18, 1), ('Bb4', 19, 1), ('A4', 20, 2), ('F4', 22, 2), ('G4', 24, 2), ('F4', 26, 1), ('E4', 27, 1), ('D4', 28, 4)]
    for bar in range(16):
        root, voice, dr = prog[bar % 4]
        t0 = bar * 4 * b
        tr.add(bass(root, 2.0, 0.9), t0, -0.2)
        tr.add(bass(root, 1.5, 0.5), t0 + 2 * b, -0.2)
        # slow arpeggio, quarter notes, with the open drone ringing on beat 4
        pat = [0, 1, 2, 'd'] if bar % 2 == 0 else [0, 2, 1, 'd']
        roll(tr, t0, voice, pat, b, dr, vel=0.55, humanize=0.01, pan=0.2)
        tr.add(drone([root, voice[1].replace('4', '3')], 4 * b + 0.6, 0.05, 700), t0, -0.35)
    # the tune, an octave up, comes in on the second half
    up = lambda n: n[:-1] + str(int(n[-1]) + 1)
    for n, st, ln in melody:
        t = (st + 32) * b
        if t < 16 * 4 * b:
            tr.add(banjo(up(n), 1.4, 0.85, 0.9), t, -0.1)
            if ln >= 2:   # banjo notes die fast, so long notes get re-picked
                tr.add(banjo(up(n), 1.0, 0.45, 0.85), t + b, -0.1)
    tr.render(0.38, 'title_theme', 0.8)

# ------------------------------------------------------------------ Schmitts Creek: driving minor bluegrass, Am
def storm():
    bpm = 96; tr = Track(bpm, 24); b = tr.beat
    prog = [('A2', ['A3', 'C4', 'E4']), ('A2', ['A3', 'C4', 'E4']), ('F2', ['A3', 'C4', 'F4']), ('G2', ['B3', 'D4', 'G4']),
            ('A2', ['A3', 'C4', 'E4']), ('E2', ['G#3', 'B3', 'E4']), ('F2', ['A3', 'C4', 'F4']), ('E2', ['G#3', 'B3', 'E4'])]
    for bar in range(24):
        root, voice = prog[bar % 8]
        t0 = bar * 4 * b
        section = bar // 8
        # bass on 1 and 3 (root, fifth), walking up into the turnaround
        fifth = {'A2': 'E2', 'F2': 'C3', 'G2': 'D2', 'E2': 'B2'}[root]
        tr.add(bass(root, 0.9, 1.0), t0, -0.25)
        tr.add(bass(fifth, 0.9, 0.8), t0 + 2 * b, -0.25)
        if section == 0 and bar < 4:
            # intro: sparse picking
            roll(tr, t0, voice, [0, 2, 'd', 1], b, 'E5', vel=0.6, pan=0.2)
        else:
            pat = FWD_DRONE if (bar % 2 == 0) else (FORWARD if section == 1 else BACK)
            roll(tr, t0, voice, pat, b / 2, 'E5', vel=0.75, swing=0.08, pan=0.2)
        # a low, sawing drone under the second and third sections
        if section >= 1:
            tr.add(drone([root.replace('2', '3'), voice[2].replace('4', '3')], 4 * b + 0.5, 0.045, 600), t0, -0.4)
        # a lone high answer every other bar in the last section
        if section == 2 and bar % 2 == 1:
            for k, n in enumerate([voice[2].replace('4', '5'), voice[1].replace('4', '5'), voice[2].replace('4', '5')]):
                tr.add(banjo(n, 1.1, 0.6, 0.9), t0 + (2.5 + k * 0.5) * b, -0.3)
        # foot stomp on 2 and 4 (soft)
        for s in (1, 3):
            st = lp(rng.standard_normal(int(0.08 * SR)), 180) * np.exp(-np.arange(int(0.08 * SR)) / SR / 0.02) * 0.6
            tr.add(st, t0 + s * b, 0)
    tr.render(0.28, 'storm_theme', 0.82)

# ------------------------------------------------------------------ The Maul: daytime, uneasy Em, shop-radio banjo
def mall():
    bpm = 88; tr = Track(bpm, 24); b = tr.beat
    prog = [('E2', ['E3', 'G3', 'B3']), ('C2', ['E3', 'G3', 'C4']), ('A2', ['E3', 'A3', 'C4']), ('B2', ['D#3', 'F#3', 'B3'])]
    for bar in range(24):
        root, voice = prog[bar % 4]
        t0 = bar * 4 * b
        tr.add(bass(root, 1.2, 0.9), t0, 0.1)
        tr.add(bass(root, 0.6, 0.55), t0 + 2.5 * b, 0.1)
        v = [n.replace('3', '4') for n in voice]
        pat = ALT if bar % 4 < 2 else FORWARD
        roll(tr, t0, v, pat, b / 2, 'B4', vel=0.6, swing=0.12, pan=-0.15)
        # a second banjo, far away, plays the chord tones high every other bar (like a store PA)
        if bar >= 8 and bar % 2 == 0:
            for k, n in enumerate(v[::-1]):
                x = banjo(n.replace('4', '5'), 1.0, 0.5, 0.95)
                x = bp(x, 700, 3800)          # tinny speaker
                tr.add(x, t0 + (1 + k) * b, 0.45, 0.7)
        if bar >= 16:
            tr.add(drone([root.replace('2', '3')], 4 * b + 0.5, 0.05, 500), t0, 0.3)
    tr.render(0.32, 'mall_theme', 0.8)

title(); storm(); mall()
