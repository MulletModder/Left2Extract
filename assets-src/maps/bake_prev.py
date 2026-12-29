import struct, numpy as np, sys
from PIL import Image, ImageDraw
name, out = sys.argv[1], sys.argv[2]
OUT = sys.argv[3] if len(sys.argv) > 3 else 'out'
b = open(f'{OUT}/{name}.l2w', 'rb').read(); q = 4
nt = struct.unpack_from('<I', b, q)[0]; q += 4
texn = [b[q + i * 32:q + i * 32 + 32].rstrip(b'\0').decode() for i in range(nt)]; q += 32 * nt
avg = [np.array(Image.open(f'{OUT}/png/{t}.png').convert('RGB')).reshape(-1, 3).mean(0) / 255 for t in texn]
nc = struct.unpack_from('<I', b, q)[0]; q += 4
tris = []
for c in range(nc):
    lid = struct.unpack_from('<i', b, q)[0]; q += 28; ns = struct.unpack_from('<I', b, q)[0]; q += 4
    for s in range(ns):
        mi, fl, nv, ni = struct.unpack_from('<HHII', b, q); q += 12
        vb = np.frombuffer(b, dtype=[('v', '<f4', 8), ('c', 'u1', 4)], count=nv, offset=q); q += nv * 36
        I = np.frombuffer(b, '<u2', ni, q); q += ni * 2 + (2 if ni % 2 else 0)
        for k in range(0, ni, 3):
            v = vb[I[k:k + 3]]
            col = v['c'][:, :3].mean(0) / 255 * 2 * avg[mi]
            tris.append((v['v'][:, 1].mean(), v['v'][:, [0, 2]], col))
tris.sort(key=lambda t: t[0])
S = 10; im = Image.new('RGB', (88 * S, 88 * S)); d = ImageDraw.Draw(im)
for y, p, c in tris:
    d.polygon([((x + 44) * S, (z + 44) * S) for x, z in p], fill=tuple(int(min(1, v) * 255) for v in c))
im.save(out)
