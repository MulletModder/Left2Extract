import cv2, numpy as np
from PIL import Image
src = np.array(Image.open('../art/banner_source.png').convert('RGB')).astype(np.float32) / 255
x0, y0, x1, y1 = 360, 20, 1090, 385
c = src[y0:y1, x0:x1]
lum = c @ np.array([0.3, 0.59, 0.11], np.float32)
red = (c[..., 0] > 0.35) & (c[..., 0] > c[..., 1] * 1.6)
m0 = ((lum > 0.27) | red).astype(np.uint8)
m0 = cv2.dilate(m0, np.ones((9, 9), np.uint8))
bg = cv2.inpaint((c * 255).astype(np.uint8), m0 * 255, 9, cv2.INPAINT_TELEA).astype(np.float32) / 255
bg = cv2.GaussianBlur(bg, (0, 0), 6)
d = np.linalg.norm(c - bg, axis=2)
a = np.clip((d - 0.06) / 0.10, 0, 1)
redish = (c[..., 0] > c[..., 1] * 1.3) & (c[..., 0] > 0.25)
keep = ((a > 0.35) & ~redish).astype(np.uint8)
n, lab, st, _ = cv2.connectedComponentsWithStats(keep, 8)
big = np.isin(lab, [i for i in range(1, n) if st[i, cv2.CC_STAT_AREA] > 500])
big = cv2.dilate(big.astype(np.uint8), np.ones((5, 5), np.uint8)).astype(bool)
a = np.where(redish | big, a, 0)
a = np.maximum(a, red.astype(np.float32))
a = cv2.GaussianBlur(a, (0, 0), 0.6)
a[a < 0.06] = 0
fg = np.clip((c - (1 - a[..., None]) * bg) / np.maximum(a[..., None], 0.05), 0, 1)
out = np.dstack([fg, a])
ys, xs = np.where(a > 0.2)
out = out[max(0, ys.min() - 4):ys.max() + 5, max(0, xs.min() - 4):xs.max() + 5]
Image.fromarray((out * 255).astype(np.uint8), 'RGBA').save('logo_full.png')
print(out.shape)
