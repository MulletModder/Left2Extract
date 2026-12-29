#!/usr/bin/env python3
"""Left2Extract asset converter.
GLB (rigid part hierarchy, one texture) -> .l2m model + .l2t texture (PICA200 tiled RGB565).

.l2m  'L2M1' u32 nparts, char tex[32]
      per part: char name[24], i16 parent, u16 nverts, u32 nidx, f32 joint[3], f32 bmin[3], f32 bmax[3]
                then nverts * {f32 pos[3], f32 uv[2], f32 nrm[3]} and nidx * u16 (padded to 4 bytes)
.l2t  'L2T1' u16 w, u16 h, u16 fmt(0=RGB565,1=RGBA5551), u16 pad, then tiled texels
"""
import sys, json, struct, os, io
import numpy as np
from PIL import Image

def read_glb(path):
    b = open(path, 'rb').read()
    assert b[:4] == b'glTF'
    off = 12; js = None; bin_ = None
    while off < len(b):
        ln, typ = struct.unpack_from('<I4s', b, off); off += 8
        if typ == b'JSON': js = json.loads(b[off:off + ln])
        elif typ == b'BIN\x00': bin_ = b[off:off + ln]
        off += ln
    return js, bin_

CT = {5126: ('f', 4), 5123: ('H', 2), 5125: ('I', 4), 5121: ('B', 1)}
NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}
def accessor(js, bin_, i):
    a = js['accessors'][i]; bv = js['bufferViews'][a['bufferView']]
    fmt, sz = CT[a['componentType']]; n = NC[a['type']]
    start = bv.get('byteOffset', 0) + a.get('byteOffset', 0)
    stride = bv.get('byteStride', sz * n)
    out = np.zeros((a['count'], n), np.float64 if fmt == 'f' else np.int64)
    for k in range(a['count']):
        out[k] = struct.unpack_from('<' + fmt * n, bin_, start + k * stride)
    return out

def tile(img):
    """RGB(A) uint8 image (H,W,C) -> PICA tiled order, origin bottom-left"""
    h, w = img.shape[:2]
    f = img           # PICA texel rows: first tile row = top (t = 1) once uploaded with C3D_TexUpload
    out = np.zeros((h * w, img.shape[2]), np.uint8)
    idx = 0
    mx = np.array([((i & 1) | ((i >> 1) & 2) | ((i >> 2) & 4)) for i in range(64)])
    my = np.array([(((i >> 1) & 1) | ((i >> 2) & 2) | ((i >> 3) & 4)) for i in range(64)])
    for ty in range(h // 8):
        for tx in range(w // 8):
            out[idx:idx + 64] = f[ty * 8 + my, tx * 8 + mx]
            idx += 64
    return out

def write_tex(img, path, alpha=False, rgba8=False, pad=False):
    """pad=True keeps the image at its size inside a power-of-two canvas (sprites); otherwise it is stretched"""
    w, h = img.size
    W = 1 << max(3, (w - 1).bit_length()); H = 1 << max(3, (h - 1).bit_length())
    img = img.convert('RGBA')
    if (W, H) != (w, h):
        if pad:
            c = Image.new('RGBA', (W, H), (0, 0, 0, 0)); c.paste(img, (0, 0)); img = c
        else:
            img = img.resize((W, H), Image.NEAREST)
    a = np.asarray(img)
    t = tile(a).astype(np.uint16)
    if rgba8:
        v = (t[:, 3].astype(np.uint32)) | (t[:, 2].astype(np.uint32) << 8) | (t[:, 1].astype(np.uint32) << 16) | (t[:, 0].astype(np.uint32) << 24)
        with open(path, 'wb') as f:
            f.write(b'L2T1' + struct.pack('<HHHHHH', W, H, 2, w, h, 0)); f.write(v.astype('<u4').tobytes())
        return
    if alpha:
        v = ((t[:, 0] >> 3) << 11) | ((t[:, 1] >> 3) << 6) | ((t[:, 2] >> 3) << 1) | (t[:, 3] > 127)
        fmt = 1
    else:
        v = ((t[:, 0] >> 3) << 11) | ((t[:, 1] >> 2) << 5) | (t[:, 2] >> 3)
        fmt = 0
    with open(path, 'wb') as f:
        f.write(b'L2T1' + struct.pack('<HHHHHH', W, H, fmt, w, h, 0)); f.write(v.astype('<u2').tobytes())

def convert(glb, outdir, name=None, tex_alpha=False):
    js, bin_ = read_glb(glb)
    name = name or os.path.splitext(os.path.basename(glb))[0]
    nodes = js['nodes']
    parent = {}
    for i, n in enumerate(nodes):
        for c in n.get('children', []): parent[c] = i
    order = [i for i, n in enumerate(nodes) if 'mesh' in n or n.get('children')]
    # keep parents before children
    def depth(i): return 0 if i not in parent else 1 + depth(parent[i])
    order.sort(key=depth)
    remap = {o: k for k, o in enumerate(order)}
    tex = ''
    if js.get('images'):
        im = js['images'][0]; bv = js['bufferViews'][im['bufferView']]
        data = bin_[bv.get('byteOffset', 0): bv.get('byteOffset', 0) + bv['byteLength']]
        tex = name
        write_tex(Image.open(io.BytesIO(data)), f'{outdir}/{name}.l2t', tex_alpha)
    out = bytearray(b'L2M1' + struct.pack('<I', len(order)) + tex.encode().ljust(32, b'\0'))
    for i in order:
        n = nodes[i]
        t = n.get('translation', [0, 0, 0])
        V = np.zeros((0, 8), np.float32); I = np.zeros(0, np.uint16)
        if 'mesh' in n:
            for pr in js['meshes'][n['mesh']]['primitives']:
                at = pr['attributes']
                P = accessor(js, bin_, at['POSITION']); N = accessor(js, bin_, at['NORMAL'])
                T = accessor(js, bin_, at['TEXCOORD_0']) if 'TEXCOORD_0' in at else np.zeros((len(P), 2))
                T = T.copy(); T[:, 1] = 1 - T[:, 1]
                ix = accessor(js, bin_, pr['indices'])[:, 0] + len(V)
                V = np.vstack([V, np.hstack([P, T, N]).astype(np.float32)])
                I = np.concatenate([I, ix.astype(np.uint16)])
        bmin = V[:, :3].min(0) if len(V) else np.zeros(3); bmax = V[:, :3].max(0) if len(V) else np.zeros(3)
        out += n.get('name', 'p%d' % i).encode()[:23].ljust(24, b'\0')
        out += struct.pack('<hHI', remap.get(parent.get(i, -1), -1) if i in parent else -1, len(V), len(I))
        out += struct.pack('<9f', *t, *bmin, *bmax)
        out += V.astype('<f4').tobytes() + I.astype('<u2').tobytes()
        if len(I) % 2: out += b'\0\0'
    open(f'{outdir}/{name}.l2m', 'wb').write(out)
    return len(order)

if __name__ == '__main__':
    od = sys.argv[1]
    for g in sys.argv[2:]:
        print(g, convert(g, od), 'parts')
