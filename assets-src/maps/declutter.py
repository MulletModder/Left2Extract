"""Removes z-fighting from a box-built map before it is textured.

The layouts are made of boxes, so floors, wall tops, rugs, signs and counters often leave two
surfaces in the same plane (or millimetres apart). The 3DS depth buffer cannot separate those and
they flicker. For every pair of axis-aligned rectangles that face the same way and are closer than
GAP, the one underneath is cut away where the other one covers it, so each spot has one surface.
"""
import numpy as np
from collections import defaultdict

GAP = 0.045      # surfaces nearer than this (metres) count as fighting
EPS = 1e-4

def _rects(tris):
    """pair up the two triangles of each box face -> rect dicts; everything else is returned as is"""
    rects, rest, i = [], [], 0
    while i < len(tris):
        t = tris[i]; P = np.array(t['p'], float)
        n = np.cross(P[1] - P[0], P[2] - P[0]); ln = np.linalg.norm(n)
        if ln < 1e-9: i += 1; continue
        n /= ln; ax = int(np.argmax(np.abs(n)))
        if abs(n[ax]) > 0.9999 and i + 1 < len(tris) and tris[i + 1]['c'] == t['c']:
            Q = np.array(tris[i + 1]['p'], float)
            m = np.cross(Q[1] - Q[0], Q[2] - Q[0]); lm = np.linalg.norm(m)
            A = np.vstack([P, Q]); lo, hi = A.min(0), A.max(0); o = [k for k in range(3) if k != ax]
            area = (hi[o[0]] - lo[o[0]]) * (hi[o[1]] - lo[o[1]])
            if lm > 1e-9 and np.dot(n, m / lm) > 0.9999 and hi[ax] - lo[ax] < 1e-6 and abs(area - (ln + lm) / 2) < 1e-6 * max(1, area):
                rects.append(dict(ax=ax, s=1 if n[ax] > 0 else -1, pos=i, d=float(lo[ax]), o=o,
                                  r=(lo[o[0]], hi[o[0]], lo[o[1]], hi[o[1]]), area=area, t=t))
                i += 2; continue
        rest.append((i, t)); i += 1
    return rects, rest

def _cut(r, h):
    a0, a1, b0, b1 = r; c0, c1 = max(a0, h[0]), min(a1, h[1]); d0, d1 = max(b0, h[2]), min(b1, h[3])
    if c1 - c0 < EPS or d1 - d0 < EPS: return [r]
    out = []
    if c0 - a0 > EPS: out.append((a0, c0, b0, b1))
    if a1 - c1 > EPS: out.append((c1, a1, b0, b1))
    if d0 - b0 > EPS: out.append((c0, c1, b0, d0))
    if b1 - d1 > EPS: out.append((c0, c1, d1, b1))
    return out

def _emit(R, r):
    ax, (u, v) = R['ax'], R['o']
    def pt(a, b): p = [0.0] * 3; p[ax] = R['d']; p[u] = float(a); p[v] = float(b); return p
    q = [pt(r[0], r[2]), pt(r[1], r[2]), pt(r[1], r[3]), pt(r[0], r[3])]
    n = np.cross(np.subtract(q[1], q[0]), np.subtract(q[2], q[0]))
    if n[ax] * R['s'] < 0: q.reverse()
    t = R['t']
    return [dict(t, p=[q[0], q[1], q[2]]), dict(t, p=[q[0], q[2], q[3]])]

def declutter(layers, is_glass, storey_h=None):
    """layers: [(storey, tris)]; storey n is only drawn together with every storey below it"""
    allr, out = [], {}
    for lid, tris in layers:
        rects, rest = _rects(tris); out[lid] = rest
        if storey_h is not None:      # undersides of things standing on the floor can never be seen
            rects = [R for R in rects if not (R['ax'] == 1 and R['s'] < 0 and abs(R['d'] - lid * storey_h) < 0.03)]
        for k, R in enumerate(rects): R.update(layer=lid, order=k, glass=is_glass(R['t']['c'])); allr.append(R)
    groups = defaultdict(list)
    for R in allr: groups[(R['ax'], R['s'])].append(R)
    ncut = 0
    for g in groups.values():
        g.sort(key=lambda R: R['d'])
        ds = np.array([R['d'] for R in g]); box = np.array([R['r'] for R in g])
        for i, A in enumerate(g):
            pieces = [A['r']]
            if not A['glass']:
                lo, hi = np.searchsorted(ds, A['d'] - GAP), np.searchsorted(ds, A['d'] + GAP, 'right')
                a = A['r']; c = box[lo:hi]
                hit = np.nonzero((c[:, 0] < a[1] - EPS) & (c[:, 1] > a[0] + EPS) & (c[:, 2] < a[3] - EPS) & (c[:, 3] > a[2] + EPS))[0] + lo
                hit = sorted(hit, key=lambda j: -g[j]['area'])   # big covers first leaves fewer slivers
                for j in hit:
                    B = g[j]
                    if j == i or B['glass'] or B['layer'] > A['layer']: continue
                    front = (B['d'] - A['d']) * A['s']          # > 0: B lies in front of A
                    if front < -1e-6:
                        if B['layer'] == A['layer']: continue   # A covers B; B is the one that is cut
                        continue
                    if front <= 1e-6:                           # same plane: one winner, always the same one
                        if B['layer'] == A['layer'] and (-B['area'], B['order'], j) < (-A['area'], A['order'], i): continue
                    pieces = [p for q in pieces for p in _cut(q, B['r'])]
                    if not pieces: break
            if pieces != [A['r']]: ncut += 1
            for p in pieces: out[A['layer']] += [(A['pos'], t) for t in _emit(A, p)]
    print(f'declutter: {len(allr)} faces, {ncut} trimmed')
    # keep the original order: the texture builder names and merges materials in the order it meets them
    return [(lid, [t for _, t in sorted(out[lid], key=lambda e: e[0])]) for lid, _ in layers]
