# Left2Extract - PS1-style asset kit.
# Realistic proportions at PlayStation-era budgets: segmented rigid parts (RE1 / MGS style),
# each part a lofted low-poly shell (6-8 sides), cylindrical UVs into one small hand-painted
# atlas (128x128, nearest filtering). Detail lives in the painted texture, not the geometry.
import bpy, bmesh, math, os
import numpy as np
from mathutils import Vector, Matrix
from PIL import Image

import os as _os
OUT = _os.path.join(_os.path.dirname(_os.path.abspath(__file__)), '..', 'models')
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)

# ------------------------------------------------------------------ texture canvas
class Canvas:
    def __init__(self, w=128, h=128):
        self.w, self.h = w, h
        self.a = np.zeros((h, w, 3), np.float32)
        self.R = {}
    def region(self, name, x, y, w, h):
        self.R[name] = (x, y, w, h)
    def _px(self, r, u, v):
        x, y, w, h = self.R[r]
        return x + u * w, y + v * h
    def _box(self, r, u0, u1, v0, v1):
        x, y, w, h = self.R[r]
        X0 = int(round(x + min(u0, u1) * w)); X1 = int(round(x + max(u0, u1) * w))
        Y0 = int(round(y + min(v0, v1) * h)); Y1 = int(round(y + max(v0, v1) * h))
        return max(X0, x), min(max(X1, X0 + 1), x + w), max(Y0, y), min(max(Y1, Y0 + 1), y + h)
    def fill(self, r, c, noise=0.06, grain=1):
        X0, X1, Y0, Y1 = self._box(r, 0, 1, 0, 1)
        c = np.array(hexf(c), np.float32)
        n = rng.normal(0, noise, (Y1 - Y0, X1 - X0, 1)).astype(np.float32)
        if grain > 1:
            n = np.kron(n[::grain, ::grain], np.ones((grain, grain, 1)))[:Y1 - Y0, :X1 - X0]
        self.a[Y0:Y1, X0:X1] = np.clip(c * (1 + n), 0, 1)
    def rect(self, r, u0, u1, v0, v1, c, noise=0.04, a=1.0):
        X0, X1, Y0, Y1 = self._box(r, u0, u1, v0, v1)
        c = np.array(hexf(c), np.float32)
        n = rng.normal(0, noise, (Y1 - Y0, X1 - X0, 1)).astype(np.float32)
        self.a[Y0:Y1, X0:X1] = self.a[Y0:Y1, X0:X1] * (1 - a) + np.clip(c * (1 + n), 0, 1) * a
    def sym(self, r, u0, u1, v0, v1, c, **k):
        """mirror around the front (u=0.5): u0,u1 are offsets from the front centre"""
        self.rect(r, 0.5 + u0, 0.5 + u1, v0, v1, c, **k)
        self.rect(r, 0.5 - u1, 0.5 - u0, v0, v1, c, **k)
    def shade(self, r, top=1.05, bot=0.75, sides=0.82):
        """bake soft Gouraud-ish shading into the paint: darker toward the bottom and the back"""
        X0, X1, Y0, Y1 = self._box(r, 0, 1, 0, 1)
        h, w = Y1 - Y0, X1 - X0
        vy = np.linspace(top, bot, h)[:, None]
        ux = np.linspace(0, 1, w)[None, :]
        fr = sides + (1 - sides) * np.cos((ux - 0.5) * 2 * np.pi) * 0.5 + (1 - sides) * 0.5
        self.a[Y0:Y1, X0:X1] *= (vy * fr)[..., None]
    def dirt(self, r, c, amount=0.15, size=2, a=0.6):
        X0, X1, Y0, Y1 = self._box(r, 0, 1, 0, 1)
        c = np.array(hexf(c), np.float32)
        h, w = Y1 - Y0, X1 - X0
        m = rng.random(((h + size - 1) // size, (w + size - 1) // size)) < amount
        m = np.kron(m, np.ones((size, size)))[:h, :w][..., None]
        self.a[Y0:Y1, X0:X1] = self.a[Y0:Y1, X0:X1] * (1 - m * a) + c * m * a
    def hline(self, r, v, c, u0=0, u1=1, t=1):
        X0, X1, Y0, Y1 = self._box(r, u0, u1, v, v)
        self.a[Y0:Y0 + t, X0:X1] = np.array(hexf(c), np.float32)
    def vline(self, r, u, c, v0=0, v1=1, t=1):
        X0, X1, Y0, Y1 = self._box(r, u, u, v0, v1)
        self.a[Y0:Y1, X0:X0 + t] = np.array(hexf(c), np.float32)
    def px(self, r, u, v, c):
        x, y = self._px(r, u, v)
        xi, yi = int(x), int(y)
        if 0 <= xi < self.w and 0 <= yi < self.h: self.a[yi, xi] = hexf(c)
    def camo(self, r, c1, c2, c3, blot=4):
        X0, X1, Y0, Y1 = self._box(r, 0, 1, 0, 1)
        h, w = Y1 - Y0, X1 - X0
        small = (rng.random((max(2, h // blot), max(2, w // blot))) * 255).astype(np.uint8)
        n1 = np.asarray(Image.fromarray(small).resize((w, h), Image.BICUBIC), np.float32) / 255
        out = np.where(n1[..., None] < 0.38, hexf(c2), np.where(n1[..., None] > 0.66, hexf(c3), hexf(c1)))
        self.a[Y0:Y1, X0:X1] = out * (1 + rng.normal(0, 0.05, (h, w, 1)))
    def save(self, path, colors=48):
        im = Image.fromarray((np.clip(self.a, 0, 1) * 255).astype(np.uint8))
        # quantise like a 4/8-bit CLUT texture, then keep it RGB
        im = im.quantize(colors=colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.FLOYDSTEINBERG).convert('RGB')
        im.save(path)
        return path

def hexf(c):
    if isinstance(c, (tuple, list, np.ndarray)): return np.array(c, np.float32)
    return np.array([((c >> 16) & 255) / 255, ((c >> 8) & 255) / 255, (c & 255) / 255], np.float32)

# ------------------------------------------------------------------ geometry
PARTS = {}
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    PARTS.clear()

def part(name, joint=(0, 0, 0), parent=None):
    PARTS[name] = {'joint': Vector(joint), 'parent': parent, 'v': [], 'f': [], 'uv': []}

def loft(pname, region, canvas, rings, sides=8, axis='z', cap0=True, cap1=True, u_span=1.0, flat=None):
    """rings: list of (t, rx, ry, cx, cy) along the axis, ordered top->bottom for 'z' (head first),
       heel->toe for 'y'. rx = side half-width, ry = front/back half-depth.
       UV: u wraps the circumference with the front at u=0.5, v runs along the ring list."""
    P = PARTS[pname]
    x, y, w, h = canvas.R[region]
    W, H = canvas.w, canvas.h
    base = len(P['v'])
    n = len(rings)
    for i, (t, rx, ry, cx, cy) in enumerate(rings):
        vv = i / (n - 1)
        for k in range(sides + 1):
            th = -math.pi + 2 * math.pi * k / sides
            sx, sy = math.sin(th), -math.cos(th)
            if flat:   # squarer cross-section (boots, vests): push toward the bounding box
                m = max(abs(sx), abs(sy)); sx = sx * (1 - flat) + flat * sx / m; sy = sy * (1 - flat) + flat * sy / m
            if axis == 'z':
                p = (cx + rx * sx, cy + ry * sy, t)
            elif axis == 'y':    # along -Y: rx = side, ry = height; cx = x, cy = z
                p = (cx + rx * sx, t, cy - ry * sy)
            else:                # along x
                p = (t, cy + ry * sy, cx + rx * sx)
            P['v'].append(p)
            P['uv'].append(((x + (k / sides) * w * u_span) / W, 1 - (y + vv * h) / H))
    for i in range(n - 1):
        for k in range(sides):
            a = base + i * (sides + 1) + k
            b = a + 1; c = a + sides + 1; d = c + 1
            P['f'].append((a, c, d, b))
    def cap(i, top):
        t, rx, ry, cx, cy = rings[i]
        if axis == 'z': ctr = (cx, cy, t)
        elif axis == 'y': ctr = (cx, t, cy)
        else: ctr = (t, cy, cx)
        ci = len(P['v']); P['v'].append(ctr)
        vv = i / (n - 1)
        P['uv'].append(((x + 0.5 * w) / W, 1 - (y + vv * h) / H))
        r0 = base + i * (sides + 1)
        for k in range(sides):
            if top: P['f'].append((ci, r0 + k + 1, r0 + k))
            else: P['f'].append((ci, r0 + k, r0 + k + 1))
    if cap0: cap(0, True)
    if cap1: cap(n - 1, False)

def quadbox(pname, region, canvas, c, s, rot=0.0):
    """a plain box (8 verts, 12 tris) mapped to one region; c = centre, s = half sizes"""
    P = PARTS[pname]; x, y, w, h = canvas.R[region]; W, H = canvas.w, canvas.h
    cs, sn = math.cos(rot), math.sin(rot)
    def V(dx, dy, dz):
        return (c[0] + dx * cs - dy * sn, c[1] + dx * sn + dy * cs, c[2] + dz)
    faces = [((-1, -1, 1), (1, -1, 1), (1, -1, -1), (-1, -1, -1)),   # front
             ((1, 1, 1), (-1, 1, 1), (-1, 1, -1), (1, 1, -1)),       # back
             ((1, -1, 1), (1, 1, 1), (1, 1, -1), (1, -1, -1)),
             ((-1, 1, 1), (-1, -1, 1), (-1, -1, -1), (-1, 1, -1)),
             ((-1, 1, 1), (1, 1, 1), (1, -1, 1), (-1, -1, 1)),       # top
             ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1))]
    uvq = [(0, 0), (1, 0), (1, 1), (0, 1)]
    for f in faces:
        idx = []
        for j, (a, b, cc) in enumerate(f):
            idx.append(len(P['v']))
            P['v'].append(V(a * s[0], b * s[1], cc * s[2]))
            u, v = uvq[j]
            P['uv'].append(((x + u * w) / W, 1 - (y + v * h) / H))
        P['f'].append(tuple(idx))

def wedge(pname, region, canvas, pts, uvs):
    """free triangles/quads with explicit region-relative uvs"""
    P = PARTS[pname]; x, y, w, h = canvas.R[region]; W, H = canvas.w, canvas.h
    idx = []
    for p, (u, v) in zip(pts, uvs):
        idx.append(len(P['v'])); P['v'].append(p); P['uv'].append(((x + u * w) / W, 1 - (y + v * h) / H))
    P['f'].append(tuple(idx))

def finish(name, canvas, smooth=True):
    tex = canvas.save(f'{OUT}/{name}.png')
    img = bpy.data.images.load(tex)
    m = bpy.data.materials.new(name); m.use_nodes = True
    t = m.node_tree.nodes.new('ShaderNodeTexImage'); t.image = img; t.interpolation = 'Closest'
    b = m.node_tree.nodes['Principled BSDF']
    m.node_tree.links.new(t.outputs['Color'], b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = 1.0
    b.inputs['Specular IOR Level'].default_value = 0.0
    objs = {}
    tris = 0
    for pn, P in PARTS.items():
        me = bpy.data.meshes.new(pn)
        J = P['joint']
        me.from_pydata([tuple(Vector(v) - J) for v in P['v']], [], P['f'])
        uvl = me.uv_layers.new(name='UV')
        for poly in me.polygons:
            for li in poly.loop_indices:
                uvl.data[li].uv = P['uv'][me.loops[li].vertex_index]
        me.materials.append(m)
        bm = bmesh.new(); bm.from_mesh(me)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bm.to_mesh(me); bm.free()
        for poly in me.polygons: poly.use_smooth = smooth
        tris += len(me.polygons)
        ob = bpy.data.objects.new(pn, me); bpy.context.scene.collection.objects.link(ob)
        ob.location = J
        objs[pn] = ob
    for pn, ob in objs.items():
        par = PARTS[pn]['parent']
        if par:
            ob.parent = objs[par]
            ob.location = PARTS[pn]['joint'] - PARTS[par]['joint']
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs.values(): o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f'{OUT}/{name}.glb', export_format='GLB', use_selection=True, export_yup=True)
    print(f'@@ {name}: {tris} tris')
    return tris
