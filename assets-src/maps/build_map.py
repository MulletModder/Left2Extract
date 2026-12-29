#!/usr/bin/env python3
"""Left2Extract map builder v2 (PS1 style, baked lighting).
Coloured triangle soups from the layout generators ->
  * surface kind per triangle (asphalt, slab, brick, siding, shingle, grass, leaves, bark, tile, carpet,
    wood, metal, glass, concrete, plaster, glow, plain) with a small painted 64x64 tiling texture,
  * world-space UVs, long triangles tessellated,
  * per-vertex baked light: ambient + moon/sun + street lamps (night town) or daylight (mall),
  * translucent glass in its own batches (entrance glass flagged so the game can smash it),
  * lamp positions stored for lighting characters at runtime.
Writes <name>.l2w (visual), <name>.l2c (collision grid), tex/*.l2t.
"""
import sys, json, struct, math, os
import numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', '..', 'tools')); from conv import write_tex
sys.path.insert(0, HERE); from tess import split_tris
from declutter import declutter

rng = np.random.default_rng(11)
lin = lambda v: (v / 255 / 12.92) if v / 255 <= 0.04045 else ((v / 255 + 0.055) / 1.055) ** 2.4
GLASS_SHOP = tuple(lin(v) for v in (0x9c, 0xc8, 0xdc))
GLASS_ENT = tuple(lin(v) for v in (0x8f, 0xb8, 0xcc))

GRASS_OUT = tuple(lin(v) for v in (0x7e, 0xa6, 0x50)); PAINTS = [tuple(lin(v) for v in c) for c in ((0xf2, 0xf0, 0xe6), (0xe8, 0xb0, 0x20))]

def noise(s=64, amt=0.08, grain=1):
    n = rng.normal(0, amt, (s // grain, s // grain))
    return np.kron(n, np.ones((grain, grain)))

def pat(kind):
    s = 64; a = np.ones((s, s)) * 0.9
    if kind == 'asphalt':
        a = 0.85 + noise(amt=0.1) + noise(amt=0.05, grain=4)
        for _ in range(40): x, y = rng.integers(0, s, 2); a[y, x] *= 0.6
    elif kind == 'slab':
        a = 0.9 + noise(amt=0.05) + noise(amt=0.04, grain=8)
        a[0, :] *= 0.6; a[:, 0] *= 0.6; a[32, :] *= 0.75; a[:, 32] *= 0.75
    elif kind == 'brick':
        a = 0.9 + noise(amt=0.05)
        for r in range(0, s, 8):
            off = 0 if (r // 8) % 2 == 0 else 8
            for c in range(off - 16, s, 16):
                a[r + 1:r + 8, max(0, c + 1):max(0, c + 16)] *= 1 + rng.normal(0, 0.07)
            a[r, :] = 0.55
            for c in range(off, s, 16): a[r:r + 8, c] = 0.55
    elif kind == 'siding':
        a = 0.92 + noise(amt=0.04)
        for r in range(0, s, 8): a[r, :] *= 0.55; a[r + 1, :] *= 0.8; a[r + 7, :] *= 1.08
    elif kind == 'shingle':
        a = 0.9 + noise(amt=0.08)
        for r in range(0, s, 8):
            a[r, :] *= 0.5
            off = (r // 8) % 2 * 4
            for c in range(off, s, 8): a[r:r + 8, c] *= 0.65
            a[r + 1:r + 4, :] *= 1.06
    elif kind == 'grass':
        a = 0.85 + noise(amt=0.14) + noise(amt=0.06, grain=4)
    elif kind == 'leaves':
        base = noise(amt=0.22, grain=4) + noise(amt=0.12, grain=2) + noise(amt=0.08)
        a = 0.85 + base
        for _ in range(60):
            x, y = rng.integers(0, s - 3, 2); a[y:y + 2, x:x + 3] *= 1.3     # lit leaf clumps
        for _ in range(50):
            x, y = rng.integers(0, s - 3, 2); a[y:y + 3, x:x + 2] *= 0.55    # gaps
    elif kind == 'bark':
        a = 0.85 + noise(amt=0.05)
        for c in range(s):
            a[:, c] *= 1 + 0.18 * math.sin(c * 0.9 + rng.random() * 2) + rng.normal(0, 0.05)
        for _ in range(10):
            x, y = rng.integers(0, s - 6, 2); a[y:y + 6, x] *= 0.6
    elif kind == 'tile':
        a = 0.95 + noise(amt=0.03)
        for k in range(0, s, 16): a[k, :] *= 0.7; a[:, k] *= 0.7
        a[1:16, 1:16] *= 1.03; a[17:32, 17:32] *= 1.03; a[33:48, 1:16] *= 1.03; a[49:64, 17:32] *= 1.03
    elif kind == 'carpet':
        a = 0.85 + noise(amt=0.1) + noise(amt=0.05, grain=2)
        for k in range(0, s, 16): a[k:k + 2, :] *= 0.9
    elif kind == 'wood':
        a = 0.9 + noise(amt=0.04)
        for r in range(0, s, 8): a[r, :] *= 0.6
        for r in range(s): a[r, :] *= 1 + 0.06 * np.sin(np.arange(s) * 0.4 + r * 0.7 + rng.random())
    elif kind == 'metal':
        a = 0.95 + noise(amt=0.03); a[:, ::16] *= 0.75
    elif kind in ('glass', 'glass_e'):
        a = np.ones((s, s)) * 0.9 + noise(amt=0.02)
        for k in range(s):
            a[k, max(0, k - 22):max(0, k - 14)] = 1.35        # reflection streak
            a[k, max(0, k - 34):max(0, k - 31)] = 1.2
    elif kind == 'concrete':
        a = 0.88 + noise(amt=0.06) + noise(amt=0.05, grain=8)
        for _ in range(12): x, y = rng.integers(0, s - 3, 2); a[y:y + 2, x:x + 3] *= 0.8
    elif kind == 'plaster':
        a = 0.95 + noise(amt=0.03) + noise(amt=0.03, grain=4)
    elif kind == 'glow':
        a = np.ones((s, s))
    else:
        a = 0.92 + noise(amt=0.05)
    return np.clip(a, 0.3, 1.35)

TILE = {'asphalt': 4.0, 'slab': 2.0, 'brick': 1.5, 'siding': 2.0, 'shingle': 2.0, 'grass': 3.0, 'leaves': 1.5, 'bark': 1.0, 'tile': 2.0,
        'carpet': 3.0, 'wood': 1.5, 'metal': 1.5, 'glass': 3.0, 'glass_e': 4.0, 'concrete': 3.0, 'plaster': 3.0, 'glow': 1.0, 'plain': 1.0}

def tri_area(P): return 0.5 * np.linalg.norm(np.cross(P[1] - P[0], P[2] - P[0]))

def classify(c, n, y, e, kind_map, area):
    r, g, b = c
    if np.allclose(c, GLASS_SHOP, atol=0.02): return 'glass'
    if np.allclose(c, GLASS_ENT, atol=0.02): return 'glass_e'
    if n[1] > 0.7 and np.allclose(c, GRASS_OUT, atol=0.005): return 'grass'
    if n[1] > 0.7 and any(np.allclose(c, k, atol=0.005) for k in PAINTS): return 'plain'      # road markings
    lum = 0.3 * r + 0.59 * g + 0.11 * b
    mx, mn = max(c), min(c); sat = (mx - mn) / (mx + 1e-4)
    if e: return 'glow'
    up = n[1] > 0.7; down = n[1] < -0.7
    greenish = g > r * 1.1 and g >= b * 0.95
    if kind_map == 'town':
        if greenish and (y > 0.35 or not up): return 'leaves'
        if not up and not down and area < 1.2 and r >= g >= b and sat > 0.12 and lum < 0.35: return 'bark'
        if down: return 'plain'
        if up:
            if y > 2.2: return 'shingle'
            if greenish: return 'grass'
            if lum < 0.22 and sat < 0.2: return 'asphalt'
            if sat < 0.15: return 'slab'
            return 'plain'
        if y > 2.6 and abs(n[1]) > 0.25: return 'shingle'
        if r > g * 1.25 and sat > 0.3: return 'brick'
        if r >= g and g >= b and sat > 0.15: return 'siding'
        if sat < 0.12 and lum < 0.4: return 'concrete'
        if lum > 0.6: return 'plaster'
        return 'plain'
    if greenish and not up: return 'leaves'
    if down: return 'plain'
    if up:
        if y < 0.2 and lum < 0.3 and sat < 0.15: return 'asphalt'
        if lum > 0.55 and sat < 0.2: return 'tile'
        if sat > 0.25: return 'carpet'
        return 'tile' if lum > 0.35 else 'plain'
    if b > r * 1.1 and lum < 0.3: return 'glass' if False else 'metal'
    if sat < 0.1 and 0.25 < lum < 0.7: return 'metal' if lum > 0.45 else 'concrete'
    if lum > 0.6: return 'plaster'
    if r > g and g > b and sat > 0.25 and lum < 0.45: return 'wood'
    return 'plain'

def quant(c, k=14.0): return tuple(round(v * k) / k for v in c)

# ------------------------------------------------------------------ street lamps (town)
def box_tris(x0, x1, y0, y1, z0, z1):
    P = [np.array(p, float) for p in [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1), (x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)]]
    T = []
    for a, b, c, d in [(0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0), (4, 7, 6, 5), (0, 1, 2, 3)]:
        T += [np.array([P[a], P[b], P[c]]), np.array([P[a], P[c], P[d]])]
    return T

def sample_tris(cands, areas, n):
    areas = np.array(areas); idx = rng.choice(len(cands), n, p=areas / areas.sum()); pts = []
    for i in idx:
        a, b = rng.random(2)
        if a + b > 1: a, b = 1 - a, 1 - b
        P = cands[i]; pts.append(P[0] + a * (P[1] - P[0]) + b * (P[2] - P[0]))
    return pts

def place_lamps(tris, roads, spacing=11.0):
    """street lamps: first kerbside along the roads, then fill lamps over lots, yards and the park"""
    walk, wa, ground, ga = [], [], [], []
    for t in tris:
        P = np.array(t['p']); n = np.cross(P[1] - P[0], P[2] - P[0]); ln = np.linalg.norm(n)
        if ln < 1e-9 or n[1] / ln < 0.9: continue
        c = t['c']; lum = 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]; sat = (max(c) - min(c)) / (max(c) + 1e-4)
        y = P[:, 1].mean()
        if y > 0.4 or y < -0.1: continue
        if lum < 0.22 and sat < 0.2: continue                       # road surface
        ground.append(P); ga.append(ln / 2)
        if y > 0.02 and sat < 0.15: walk.append(P); wa.append(ln / 2)
    lamps = []
    for p in sample_tris(walk, wa, 3000):
        if ((roads - p[[0, 2]]) ** 2).sum(1).min() > 3.5 ** 2: continue      # kerbside only
        if all(np.hypot(p[0] - q[0], p[2] - q[2]) > spacing for q in lamps): lamps.append(p)
    for p in sample_tris(ground, ga, 4000):
        if abs(p[0]) > 39 or abs(p[2]) > 39: continue
        if ((roads - p[[0, 2]]) ** 2).sum(1).min() < 2.5 ** 2: continue
        if all(np.hypot(p[0] - q[0], p[2] - q[2]) > 14.0 for q in lamps): lamps.append(p)
    return lamps

def lamp_geometry(lamps, roads):
    vis, col, lights = [], [], []
    POST, HEAD, GLOW = (0.16, 0.17, 0.18), (0.22, 0.22, 0.2), (1.0, 0.86, 0.55)
    for p in lamps:
        x, y, z = p
        # arm points toward the nearest road
        d = roads - np.array([x, z]); k = np.argmin((d ** 2).sum(1)); dx, dz = d[k] / (np.linalg.norm(d[k]) + 1e-6)
        ax, az = x + dx * 1.1, z + dz * 1.1
        for T in box_tris(x - 0.09, x + 0.09, y, y + 4.6, z - 0.09, z + 0.09):
            vis.append({'p': T.tolist(), 'c': POST, 'e': False}); col.append({'p': T.tolist(), 'c': POST})
        for T in box_tris(x - 0.29, x + 0.29, y, y + 0.35, z - 0.29, z + 0.29):
            vis.append({'p': T.tolist(), 'c': POST, 'e': False}); col.append({'p': T.tolist(), 'c': POST})
        for T in box_tris(min(x, ax) - 0.05, max(x, ax) + 0.05, y + 4.5, y + 4.6, min(z, az) - 0.05, max(z, az) + 0.05):
            vis.append({'p': T.tolist(), 'c': POST, 'e': False})
        for T in box_tris(ax - 0.25, ax + 0.25, y + 4.32, y + 4.52, az - 0.18, az + 0.18):
            vis.append({'p': T.tolist(), 'c': HEAD, 'e': False})
        for T in box_tris(ax - 0.2, ax + 0.2, y + 4.27, y + 4.33, az - 0.13, az + 0.13):
            vis.append({'p': T.tolist(), 'c': GLOW, 'e': True})
        lights.append((ax, y + 4.2, az, 1.0, 0.72, 0.42, 8.5))
    return vis, col, lights

# ------------------------------------------------------------------ baked lighting
def bake_vertex(p, n, kind, lights, mode):
    if mode == 'town':
        amb = np.array([0.17, 0.2, 0.32])
        moon = np.array([0.22, 0.25, 0.4]) * max(0.0, np.dot(n, np.array([-0.35, 0.85, -0.4])))
        col = amb + moon
        for (lx, ly, lz, r, g, b, rad) in lights:
            L = np.array([lx - p[0], ly - p[1], lz - p[2]]); d = np.linalg.norm(L)
            if d > rad: continue
            ndl = max(0.0, np.dot(n, L / (d + 1e-6)))
            att = (1 - d / rad) ** 1.6
            col = col + np.array([r, g, b]) * 2.2 * att * (0.35 + 0.65 * ndl)
    elif mode == 'mall':
        out = p[2] > 26.3
        if out:
            col = np.array([0.62, 0.62, 0.6]) + np.array([0.42, 0.4, 0.34]) * max(0.0, np.dot(n, np.array([0.3, 0.85, 0.42])))
        else:
            col = np.array([0.86, 0.85, 0.8]) + 0.3 * max(0.0, n[1]) + 0.1 * max(0.0, -n[2])
            # daylight spilling in through the entrance glass
            if p[2] > 14: col = col + np.array([0.18, 0.17, 0.14]) * (p[2] - 14) / 12
    else:
        col = np.array([0.5, 0.48, 0.45]) + 0.25 * max(0.0, np.dot(n, np.array([0.2, 0.9, 0.3])))
        for (lx, ly, lz, r, g, b, rad) in lights:
            L = np.array([lx - p[0], ly - p[1], lz - p[2]]); d = np.linalg.norm(L)
            if d < rad: col = col + np.array([r, g, b]) * (1 - d / rad) ** 1.5 * 0.9
    if kind in ('glow',): col = np.array([1.0, 1.0, 1.0])
    return np.clip(col, 0, 2.0)

def build(name, layers, outdir, kind_map, chunk=16.0, max_edge=4.0, col_src=None, lights=None, light_mode=None, mat_src=None):
    os.makedirs(f'{outdir}/tex', exist_ok=True); os.makedirs(f'{outdir}/png', exist_ok=True)
    lights = lights or []
    mats = {}; chunks = {}
    for lid, tris in mat_src or []:      # name the materials from the untrimmed map, so trimming never shifts a colour
        for t in tris:
            P = np.array(t['p'], np.float64)
            nrm = np.cross(P[1] - P[0], P[2] - P[0]); ln = np.linalg.norm(nrm)
            if ln < 1e-9: continue
            kind = classify(t['c'], nrm / ln, P[:, 1].mean(), t.get('e', False), kind_map, tri_area(P))
            mats.setdefault((kind, quant(t['c'])), len(mats))
    for lid, tris in layers:
        for t in tris:
            P = np.array(t['p'], np.float64)
            nrm = np.cross(P[1] - P[0], P[2] - P[0]); ln = np.linalg.norm(nrm)
            if ln < 1e-9: continue
            nrm /= ln
            kind = classify(t['c'], nrm, P[:, 1].mean(), t.get('e', False), kind_map, tri_area(P))
            key = (kind, quant(t['c']))
            if key not in mats: mats[key] = len(mats)
            mi = mats[key]
            me = max(np.linalg.norm(P[0] - P[1]), np.linalg.norm(P[1] - P[2]), np.linalg.norm(P[2] - P[0]))
            edge = max_edge if light_mode != 'town' or P[:, 1].max() > 0.5 else min(max_edge, 1.8)   # finer ground for lamp pools
            parts = split_tris(P[None], edge) if me > edge else P[None]
            ts = TILE[kind]
            for q in parts:
                ctr = q.mean(0)
                ck = (lid, int(math.floor(ctr[0] / chunk)), int(math.floor(ctr[2] / chunk)))
                ax = np.argmax(np.abs(nrm))
                if ax == 1: uv = q[:, [0, 2]] / ts
                elif ax == 0: uv = np.stack([q[:, 2], -q[:, 1]], 1) / ts
                else: uv = np.stack([q[:, 0], -q[:, 1]], 1) / ts
                uv = uv - np.floor(uv.min(0))
                chunks.setdefault(ck, {}).setdefault(mi, []).append((q, uv, nrm))
    # merge near-identical tints per kind
    bykind = {}
    for (kind, col), mi in mats.items(): bykind.setdefault(kind, []).append((mi, np.array(col)))
    remap = {}
    for kind, lst in bykind.items():
        reps = []
        for mi, c in lst:
            best = next((r_mi for r_mi, rc in reps if np.abs(rc - c).max() < 0.09), None)
            if best is None: reps.append((mi, c)); remap[mi] = mi
            else: remap[mi] = best
    used = sorted(set(remap.values())); newid = {m: i for i, m in enumerate(used)}
    inv = {mi: key for key, mi in mats.items()}
    mats = {inv[m]: newid[m] for m in used}
    kinds = {i: inv[m][0] for m, i in newid.items()}
    nch = {}
    for ck, subs in chunks.items():
        d = {}
        for mi, lst in subs.items(): d.setdefault(newid[remap[mi]], []).extend(lst)
        nch[ck] = d
    chunks = nch
    names = []
    for (kind, col), mi in sorted(mats.items(), key=lambda kv: kv[1]):
        p = pat(kind); c = np.array(col)
        if kind_map == 'town': c = np.clip(c ** 0.8 * 1.15, 0, 1)
        if kind == 'glow': c = np.minimum(1, c * 1.2 + 0.15)
        img = np.clip(p[..., None] * c[None, None, :], 0, 1)
        tn = f'{name}_{mi:02d}'
        if kind in ('glass', 'glass_e'):
            alpha = np.clip(70 + (p - 0.9) * 300, 50, 200).astype(np.uint8)
            im = Image.fromarray(np.dstack([(img * 255).astype(np.uint8), alpha]), 'RGBA')
            write_tex(im, f'{outdir}/tex/{tn}.l2t', rgba8=True)
        else:
            im = Image.fromarray((img * 255).astype(np.uint8))
            im = im.quantize(colors=16, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.FLOYDSTEINBERG).convert('RGB')
            write_tex(im, f'{outdir}/tex/{tn}.l2t')
        im.save(f'{outdir}/png/{tn}.png'); names.append(tn)
    out = bytearray(b'L2W2' + struct.pack('<I', len(names)))
    for n in names: out += n.encode().ljust(32, b'\0')
    out += struct.pack('<I', len(chunks))
    tri_total = 0
    for (lid, cx, cz), subs in sorted(chunks.items()):
        allp = np.concatenate([np.array([t[0] for t in v]).reshape(-1, 3) for v in subs.values()])
        out += struct.pack('<i6f', lid, *allp.min(0), *allp.max(0)) + struct.pack('<I', len(subs))
        for mi, lst in subs.items():
            kind = kinds[mi]
            flags = (1 if kind in ('glass', 'glass_e') else 0) | (2 if kind == 'glass_e' else 0)
            V = []; C = []; I = []; idx = {}
            for q, uv, nrm in lst:
                tri = []
                for k in range(3):
                    key = (tuple(np.round(q[k], 3)), tuple(np.round(uv[k], 3)), tuple(np.round(nrm, 2)))
                    if key not in idx:
                        idx[key] = len(V); V.append([*q[k], *uv[k], *nrm])
                        lc = bake_vertex(q[k], nrm, kind, lights, light_mode or kind_map)
                        C.append(np.clip(lc / 2 * 255, 0, 255))
                    tri.append(idx[key])
                I += tri
            V = np.array(V, np.float32); C = np.array(C, np.uint8); I = np.array(I, np.uint16)
            assert len(V) < 65536
            Cf = np.hstack([C, np.full((len(C), 1), 255, np.uint8)])
            vb = np.zeros(len(V), dtype=[('v', '<f4', 8), ('c', 'u1', 4)]); vb['v'] = V; vb['c'] = Cf
            out += struct.pack('<HHII', mi, flags, len(V), len(I)) + vb.tobytes() + I.astype('<u2').tobytes()
            if len(I) % 2: out += b'\0\0'
            tri_total += len(I) // 3
    out += struct.pack('<I', len(lights))
    for L in lights: out += struct.pack('<7f', *L)
    open(f'{outdir}/{name}.l2w', 'wb').write(out)
    with open(f'{outdir}/{name}.obj', 'w') as fo, open(f'{outdir}/{name}.mtl', 'w') as fm:
        fo.write(f'mtllib {name}.mtl\n'); vi = 1
        for n in names: fm.write(f'newmtl {n}\nKd 1 1 1\nmap_Kd png/{n}.png\n')
        for (lid, cx, cz), subs in sorted(chunks.items()):
            for mi, lst in subs.items():
                fo.write(f'usemtl {names[mi]}\n')
                for q, uv, nrm in lst:
                    for k in range(3): fo.write('v %.3f %.3f %.3f\nvt %.4f %.4f\n' % (q[k][0], q[k][1], q[k][2], uv[k][0], 1 - uv[k][1]))
                    fo.write(f'f {vi}/{vi} {vi+1}/{vi+1} {vi+2}/{vi+2}\n'); vi += 3
    # collision
    src = col_src if col_src is not None else [t for _, ts in layers for t in ts]
    CT = []
    for t in src:
        P = np.array(t['p'], np.float64)
        nrm = np.cross(P[1] - P[0], P[2] - P[0]); ln = np.linalg.norm(nrm)
        if ln < 1e-9: continue
        CT.append(np.concatenate([P.ravel(), nrm / ln]))
    CT = np.array(CT, np.float32)
    pts = CT[:, :9].reshape(-1, 3, 3)
    x0, z0 = pts[:, :, 0].min() - 1, pts[:, :, 2].min() - 1
    x1, z1 = pts[:, :, 0].max() + 1, pts[:, :, 2].max() + 1
    cell = 2.0
    nx, nz = int(math.ceil((x1 - x0) / cell)), int(math.ceil((z1 - z0) / cell))
    grid = [[] for _ in range(nx * nz)]
    for i, p in enumerate(pts):
        a0 = int((p[:, 0].min() - x0) // cell); a1 = int((p[:, 0].max() - x0) // cell)
        b0 = int((p[:, 2].min() - z0) // cell); b1 = int((p[:, 2].max() - z0) // cell)
        for a in range(max(0, a0), min(nx - 1, a1) + 1):
            for b in range(max(0, b0), min(nz - 1, b1) + 1): grid[b * nx + a].append(i)
    co = bytearray(b'L2C1' + struct.pack('<3fII I', x0, z0, cell, nx, nz, len(CT)))
    co += CT.astype('<f4').tobytes()
    flat = []; offs = []
    for g in grid: offs.append((len(flat), len(g))); flat += g
    co += struct.pack('<I', len(flat))
    co += np.array(offs, np.uint32).astype('<u4').tobytes() + np.array(flat, np.uint32).astype('<u4').tobytes()
    open(f'{outdir}/{name}.l2c', 'wb').write(co)
    print(f'{name}: {len(names)} textures, {len(chunks)} chunks, {tri_total} visual tris, {len(CT)} collision tris, {len(lights)} lights')

if __name__ == '__main__':
    od = sys.argv[1]
    S = os.path.join(HERE, 'src')
    L = lambda f: json.load(open(f'{S}/{f}.json'))
    town = L('town_vis')
    roads = []
    for t in town:
        P = np.array(t['p']); c = t['c']; lum = 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]
        if P[:, 1].mean() < 0.05 and lum < 0.22 and abs(np.cross(P[1] - P[0], P[2] - P[0])[1]) > 1e-6:
            for k in range(200 if np.linalg.norm(np.cross(P[1] - P[0], P[2] - P[0])) > 20 else 20):
                a, b = rng.random(2)
                if a + b > 1: a, b = 1 - a, 1 - b
                roads.append((P[0] + a * (P[1] - P[0]) + b * (P[2] - P[0]))[[0, 2]])
    roads = np.array(roads)
    lamps = place_lamps(town, roads)
    lv, lc, lights = lamp_geometry(lamps, roads)
    build('town', [(0, town + lv)], od, 'town', col_src=town + lc, lights=lights, light_mode='town')
    layers = [(f, L(f'maul_s{f}') + L(f'maul_i{f}')) for f in range(3)]
    layers[0] = (0, layers[0][1] + L('maul_lot'))      # car park and road, last so the mall's own colours stay put
    raw = layers
    layers = declutter(raw, lambda c: np.allclose(c, GLASS_SHOP, atol=0.02) or np.allclose(c, GLASS_ENT, atol=0.02), storey_h=4.5)
    build('maul', layers, od, 'mall', col_src=L('maul_col'), light_mode='mall', mat_src=raw)
    build('barracks', [(0, L('barracks'))], od, 'mall', chunk=32.0, max_edge=3.0, lights=[(0.2, 2.2, -0.4, 1.0, 0.8, 0.5, 5.0)], light_mode='barracks')
