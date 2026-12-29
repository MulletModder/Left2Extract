// The Maul - three-storey shopping centre (original design), regular season.
// MODE: 'col' = collision map (everything solid, full-height walls)
//       'f0' / 'f1' / 'f2' = visual shell of one storey (low cut-away walls for the iso camera)
const MODE = '__MODE__';
const FH = 4.5, SL = 0.3, XH = 22, ZH = 26;
const COL = MODE === 'col', FL = COL ? -1 : +MODE[1];
let PART = 's';   // 's' = storey shell, 'i' = shop interiors
const mats = {};
const mat = (c, e) => mats[c + (e ? 'e' : '')] || (mats[c + (e ? 'e' : '')] = new THREE.MeshStandardMaterial({ color: c, roughness: 1, metalness: 0, emissive: e ? c : 0, emissiveIntensity: e ? 1 : 0 }));
const R = rootGroup;
// a box between two corners. f = storey it belongs to; c = colour; o: {col:false} visual only, {vis:false} collision only, e emissive
function bx(f, x0, x1, y0, y1, z0, z1, c, o) {
  o = o || {};
  if (COL ? o.col === false : (o.vis === false || f !== FL || PART !== MODE[0])) return null;
  const m = new THREE.Mesh(new THREE.BoxGeometry(Math.abs(x1 - x0), Math.abs(y1 - y0), Math.abs(z1 - z0)), mat(c, o.e));
  m.position.set((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2); R.add(m); return m;
}
function vis(f) { return !COL && f === FL && PART === MODE[0]; }
function addMesh(f, geo, c, x, y, z, e) { if (!vis(f)) return null; const m = new THREE.Mesh(geo, mat(c, e)); m.position.set(x, y, z); R.add(m); return m; }
// solid wedge (escalator): width along x, rising from (zLow, yLow) to (zHigh, yHigh)
function wedge(f, x0, x1, zLow, zHigh, yLow, yHigh, c, colOnly) {
  if (COL ? false : (colOnly || f !== FL || PART !== MODE[0])) return;
  const g = new THREE.BufferGeometry();
  const v = [x0, yLow, zLow, x1, yLow, zLow, x0, yLow, zHigh, x1, yLow, zHigh, x0, yHigh, zHigh, x1, yHigh, zHigh];
  const idx = [0, 2, 1, 1, 2, 3, 0, 1, 4, 1, 5, 4, 2, 4, 3, 3, 4, 5, 0, 4, 2, 1, 3, 5];
  // climbing toward +z mirrors the wedge, which would turn every face inside out: the ramp would face
  // down and nothing could stand on it (the 2F -> 3F escalator). Flip the winding back.
  if (zHigh > zLow) for (let i = 0; i < idx.length; i += 3) { const t = idx[i + 1]; idx[i + 1] = idx[i + 2]; idx[i + 2] = t; }
  g.setAttribute('position', new THREE.Float32BufferAttribute(v, 3)); g.setIndex(idx); g.computeVertexNormals();
  const m = new THREE.Mesh(g, mat(c)); m.material.side = THREE.DoubleSide; R.add(m);
}
// wall with optional door gaps [[a0,a1],...] along its length; axis 'x' (runs along x at z=k) or 'z'
function wall(f, axis, k, a0, a1, gaps, c, visH, t) {
  t = t || 0.3;
  const y0 = f * FH, yTop = f * FH + FH - SL;
  const segs = []; let s = a0;
  (gaps || []).slice().sort((p, q) => p[0] - q[0]).forEach(g => { if (g[0] > s) segs.push([s, g[0]]); s = Math.max(s, g[1]); });
  if (a1 > s) segs.push([s, a1]);
  for (const [p, q] of segs) {
    if (axis === 'x') { bx(f, p, q, y0, yTop, k - t / 2, k + t / 2, c, { vis: false }); bx(f, p, q, y0, y0 + visH, k - t / 2, k + t / 2, c, { col: false }); }
    else { bx(f, k - t / 2, k + t / 2, y0, yTop, p, q, c, { vis: false }); bx(f, k - t / 2, k + t / 2, y0, y0 + visH, p, q, c, { col: false }); }
  }
}
// floor slab with rectangular holes, decomposed into a grid of rectangles
function slab(f, holes, c1, c2) {
  const y1 = f * FH, y0 = y1 - (f === 0 ? 0.4 : SL);
  const xs = new Set([-XH, XH]), zs = new Set([-ZH, ZH]);
  holes.forEach(h => { xs.add(h[0]); xs.add(h[1]); zs.add(h[2]); zs.add(h[3]); });
  const X = [...xs].sort((a, b) => a - b), Z = [...zs].sort((a, b) => a - b);
  for (let i = 0; i < X.length - 1; i++) for (let j = 0; j < Z.length - 1; j++) {
    const cx = (X[i] + X[i + 1]) / 2, cz = (Z[j] + Z[j + 1]) / 2;
    if (holes.some(h => cx > h[0] && cx < h[1] && cz > h[2] && cz < h[3])) continue;
    bx(f, X[i], X[i + 1], y0, y1, Z[j], Z[j + 1], ((i + j) % 2) ? c1 : c2);
  }
}
const ATR = [-7, 7, -10, 10];
const ESC_A = { x0: -11, x1: -9, zl: 6, zh: -3, f: 0 };    // F0 -> F1, climbs toward -z
const ESC_B = { x0: 9, x1: 11, zl: -6, zh: 3, f: 1 };      // F1 -> F2, climbs toward +z
const TILE1 = 0xb9b4a8, TILE2 = 0xa8a397, CARPET1 = 0x6a4f48, CARPET2 = 0x5f463f;
const WALL_EXT = 0x8c8a84, WALL_SHOP = 0xd8d0c0, RAIL = 0x9aa2a8, RAIL_TOP = 0x3a3f44;

// ------------------------------------------------------------------ slabs
slab(0, [], TILE1, TILE2);
slab(1, [ATR, [ESC_A.x0, ESC_A.x1, Math.min(ESC_A.zl, ESC_A.zh), Math.max(ESC_A.zl, ESC_A.zh)]], CARPET1, CARPET2);
slab(2, [ATR, [ESC_B.x0, ESC_B.x1, Math.min(ESC_B.zl, ESC_B.zh), Math.max(ESC_B.zl, ESC_B.zh)]], CARPET1, CARPET2);

// ------------------------------------------------------------------ exterior walls (north/west tall, south/east low so the iso camera can see in)
for (let f = 0; f < 3; f++) {
  wall(f, 'x', -ZH, -XH, XH, [], WALL_EXT, FH - SL, 0.5);
  wall(f, 'z', -XH, -ZH, ZH, [], WALL_EXT, FH - SL, 0.5);
  wall(f, 'z', XH, -ZH, ZH, [], WALL_EXT, 1.0, 0.5);
  if (f === 0) wall(f, 'x', ZH, -XH, XH, [[-6, 6]], WALL_EXT, 1.0, 0.5);   // glass entrance x -6..6 (separate model)
  else wall(f, 'x', ZH, -XH, XH, [], WALL_EXT, 1.0, 0.5);
}
// the entrance glass is solid for collision (the humvee is scripted)
bx(0, -6, 6, 0, FH - SL, ZH - 0.15, ZH + 0.15, 0x88aabb, { vis: false });
// visible entrance glass (two panes + frame), translucent; hidden in game once the humvee smashes it
if (vis(0)) { const eg = new THREE.MeshStandardMaterial({ color: 0x8fb8cc, transparent: true, opacity: 0.3 });
  for (const [a,b] of [[-6,-0.06],[0.06,6]]) { const m = new THREE.Mesh(new THREE.BoxGeometry(b-a, FH - SL - 0.1, 0.06), eg); m.position.set((a+b)/2, (FH-SL-0.1)/2, ZH); R.add(m); } }

// ------------------------------------------------------------------ shop fronts & partitions
const SHOP_VH = 1.5;
for (let f = 0; f < 3; f++) {
  // west front x=-13 / east front x=13, units split at z=-12,0,12
  const sideGaps = [[-15.5, -12.5], [-8, -4], [4, 8], [12.5, 15.5]];
  wall(f, 'z', -13, -ZH, f === 0 ? 16 : ZH, sideGaps, WALL_SHOP, SHOP_VH);
  wall(f, 'z', 13, -ZH, f === 0 ? 16 : ZH, sideGaps, WALL_SHOP, SHOP_VH);
  for (const z of [-12, 0, 12]) { wall(f, 'x', z, -XH, -13, [], WALL_SHOP, SHOP_VH); wall(f, 'x', z, 13, XH, [], WALL_SHOP, SHOP_VH); }
  if (f === 0) { wall(f, 'x', 16, -XH, -13, [], WALL_SHOP, SHOP_VH); wall(f, 'x', 16, 13, XH, [], WALL_SHOP, SHOP_VH); }
  // north front z=-16, units split at x=-4.3, 4.3
  const nGaps = [[-10.5, -6.5], [-2, 2], [6.5, 10.5]];
  wall(f, 'x', -16, -13, 13, nGaps, WALL_SHOP, SHOP_VH);
  wall(f, 'z', -4.3, -ZH, -16, [], WALL_SHOP, SHOP_VH); wall(f, 'z', 4.3, -ZH, -16, [], WALL_SHOP, SHOP_VH);
  if (f > 0) {   // south shops upstairs (on the ground floor this is the entrance lobby)
    wall(f, 'x', 16, -13, 13, nGaps, WALL_SHOP, SHOP_VH);
    wall(f, 'z', -4.3, 16, ZH, [], WALL_SHOP, SHOP_VH); wall(f, 'z', 4.3, 16, ZH, [], WALL_SHOP, SHOP_VH);
  }
}

// ------------------------------------------------------------------ atrium railings, columns
function railBox(f, x0, x1, z0, z1) {
  const y = f * FH;
  bx(f, x0, x1, y, y + 1.1, z0, z1, RAIL);
  bx(f, x0 - 0.04, x1 + 0.04, y + 1.05, y + 1.18, z0 - 0.04, z1 + 0.04, RAIL_TOP, { col: false });
}
for (let f = 1; f < 3; f++) {
  railBox(f, -7.1, 7.1, -10.1, -9.9); railBox(f, -7.1, 7.1, 9.9, 10.1);
  railBox(f, -7.1, -6.9, -10, 10); railBox(f, 6.9, 7.1, -10, 10);
}
// ------------------------------------------------------------------ escalators
function escalator(E) {
  const f = E.f, y0 = f * FH, y1 = y0 + FH;
  wedge(f, E.x0, E.x1, E.zl, E.zh, y0, y1, 0x3c3f42);
  if (vis(f)) {   // step stripes
    const n = 12;
    for (let i = 1; i < n; i++) { const t = i / n, z = E.zl + (E.zh - E.zl) * t, y = y0 + FH * t; bx(f, E.x0 + 0.1, E.x1 - 0.1, y - 0.02, y + 0.04, z - 0.06, z + 0.06, 0x8a8f94, { col: false }); }
  }
  // balustrades: thin side walls following the slope (collision as a stack of short boxes)
  const steps = 9;
  for (let i = 0; i < steps; i++) {
    const t0 = i / steps, t1 = (i + 1) / steps;
    const za = E.zl + (E.zh - E.zl) * t0, zb = E.zl + (E.zh - E.zl) * t1, yb = y0 + FH * t1;
    for (const x of [E.x0 - 0.1, E.x1 + 0.1]) bx(f, x - 0.08, x + 0.08, y0, yb + 1.0, Math.min(za, zb), Math.max(za, zb), 0x6a7480);
  }
  // railing round the hole on the floor above (open at the top end)
  const fa = f + 1, ya = fa * FH, zl = E.zl, dz = Math.sign(E.zl - E.zh);
  bx(fa, E.x0 - 0.2, E.x0, ya, ya + 1.1, Math.min(E.zl, E.zh), Math.max(E.zl, E.zh), RAIL);
  bx(fa, E.x1, E.x1 + 0.2, ya, ya + 1.1, Math.min(E.zl, E.zh), Math.max(E.zl, E.zh), RAIL);
  bx(fa, E.x0 - 0.2, E.x1 + 0.2, ya, ya + 1.1, zl + 0.1 * dz - 0.1, zl + 0.1 * dz + 0.1, RAIL);
}
escalator(ESC_A); escalator(ESC_B);

// ------------------------------------------------------------------ shop interiors (counters/shelves are solid; infected climb them)
const SIGN = [0xd03a2a, 0x2a8a4a, 0x2a5ad0, 0xd0a02a, 0x9a3ad0, 0x2ab0b0];
function sign(f, axis, k, a0, a1, c) {   // glowing sign band on top of a shop front
  if (axis === 'z') bx(f, k - 0.2, k + 0.2, f * FH + SHOP_VH, f * FH + SHOP_VH + 0.35, a0, a1, c, { col: false, e: true });
  else bx(f, a0, a1, f * FH + SHOP_VH, f * FH + SHOP_VH + 0.35, k - 0.2, k + 0.2, c, { col: false, e: true });
}
function wreath(f, axis, k, a) {
  return;
  const m = addMesh(f, new THREE.TorusGeometry(0.4, 0.14, 3, 6), 0x1f6b2e, axis === 'z' ? k : a, f * FH + 1.0, axis === 'z' ? a : k);
  if (axis === 'z') m.rotation.y = Math.PI / 2;
  addMesh(f, new THREE.BoxGeometry(0.2, 0.2, 0.2), 0xd02020, axis === 'z' ? k : a, f * FH + 0.6, axis === 'z' ? a : k);
}
function counter(f, x0, x1, z0, z1, h, c) { bx(f, x0, x1, f * FH, f * FH + h, z0, z1, c); }
function presents(f, x, z, n, seed) {
  return;
  const pc = [0xc82828, 0x2a8a3a, 0x2a5ad0, 0xe0c040, 0xe8e8e8];
  for (let i = 0; i < n; i++) {
    const a = (i * 2.4 + seed), r = 0.6 + (i % 3) * 0.45, s = 0.35 + ((i * 7 + seed) % 4) * 0.12;
    const px = x + Math.cos(a) * r, pz = z + Math.sin(a) * r;
    bx(f, px - s / 2, px + s / 2, f * FH, f * FH + s, pz - s / 2, pz + s / 2, pc[(i + seed) % 5], { col: false });
    bx(f, px - s / 2 - 0.01, px + s / 2 + 0.01, f * FH + s * 0.4, f * FH + s * 0.55, pz - 0.04, pz + 0.04, 0xf0e0a0, { col: false });
  }
}
// (shop interiors: see FURNISH below)

// ------------------------------------------------------------------ atrium: the big tree, presents, benches
// collision: a ring of present piles round the tree base (climbable)
bx(0, -2.2, 2.2, 0, 0.9, -2.2, 2.2, 0x5a3a24, { vis: false });
if (vis(0)) {
  // fountain: stone basin, water, a column with a bowl
  addMesh(0, new THREE.CylinderGeometry(2.4, 2.5, 0.9, 12), 0x8a8478, 0, 0.45, 0);
  addMesh(0, new THREE.CylinderGeometry(2.15, 2.15, 0.06, 12), 0x3a6a8a, 0, 0.82, 0);
  addMesh(0, new THREE.CylinderGeometry(0.35, 0.45, 2.2, 8), 0x9a9488, 0, 1.6, 0);
  addMesh(0, new THREE.CylinderGeometry(1.0, 0.5, 0.35, 10), 0x8a8478, 0, 2.7, 0);
  addMesh(0, new THREE.CylinderGeometry(0.85, 0.85, 0.05, 10), 0x3a6a8a, 0, 2.86, 0);
}
// benches round the atrium
for (const [x, z] of [[-5, -7], [5, 7], [-5, 7], [5, -7]]) counter(0, x - 1.2, x + 1.2, z - 0.35, z + 0.35, 0.5, 0x4a3a2e);

// ------------------------------------------------------------------ entrance lobby (ground floor, z 16..26)
// Santa's workshop hut (west of the lobby) and a sleigh display (east)
counter(0, -12, -8, 19, 23, 2.2, 0x7a2a1e);
if (vis(0)) {
  bx(0, -12.2, -7.8, 2.2, 2.45, 18.8, 23.2, 0x2a2c30, { col: false });          // kiosk canopy
  bx(0, -11.5, -8.5, 2.45, 3.0, 20.9, 21.1, 0x2a7ad0, { col: false, e: true }); // INFO sign
  bx(0, -11.0, -9.0, 1.0, 1.6, 23.0, 23.1, 0xd8e8f0, { col: false, e: true });  // mall directory screen
}
counter(0, 8.5, 12, 19.5, 21.5, 1.0, 0x2a5ad0);   // new-car display (raffle)
if (vis(0)) {
  bx(0, 8.7, 11.8, 1.0, 1.55, 19.8, 21.2, 0x2a5ad0, { col: false });            // car cabin
  bx(0, 8.75, 11.75, 1.1, 1.45, 19.78, 21.22, 0x2a3a44, { col: false });        // windows
  bx(0, 8.2, 12.3, 0, 0.15, 19.3, 21.7, 0x8a8f94, { col: false });              // turntable
}
// planters along the lobby
for (const x of [-4, 4]) {
  counter(0, x - 0.7, x + 0.7, 17.5, 18.9, 0.7, 0x5a5048);
  if (vis(0)) addMesh(0, new THREE.ConeGeometry(0.8, 1.8, 7), 0x236b35, x, 1.6, 18.2);
}

// ------------------------------------------------------------------ outside: car park and the road out (visual only)
// exported on its own (mode 'l0'). Everything lies side by side in one plane, never stacked, so nothing flickers.
// The outro drives from the doors to about z = 160, so the road has to reach past that.
PART = 'l';
if (vis(0)) {
  const V = { col: false }, ASPH = 0x74787e, ROAD = 0x5c6066, PAINT = 0xf2f0e6, LINE = 0xe8b020, PAVE = 0xb4b2aa, KERB = 0xcac6ba, GRASS = 0x7ea650;
  const RW = 4, LOT0 = ZH + 4, LOT1 = 60, END = 188, EDGE = 44;
  const flat = (x0, x1, z0, z1, c) => { if (x1 - x0 < 0.01 || z1 - z0 < 0.01) return;
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute([x0, -0.02, z0, x0, -0.02, z1, x1, -0.02, z1, x1, -0.02, z0], 3)); g.setIndex([0, 1, 2, 0, 2, 3]); g.computeVertexNormals(); R.add(new THREE.Mesh(g, mat(c))); };
  bx(0, -EDGE, EDGE, -0.6, 0.06, ZH + 0.25, LOT0, PAVE, V);                      // pavement along the front
  // the road: edge lines, two lanes, dashed yellow centre line
  // every strip is cut at the same z (and every car park row at the same x), so edges meet corner to corner without pinholes
  const ROWS = [LOT0, 35, 40.5, 48, 53.5, LOT1], cuts = new Set(ROWS);
  for (let z = LOT0; z < END; z += 4) { cuts.add(z); cuts.add(Math.min(z + 2.4, END)); } cuts.add(END);
  const Z = [...cuts].sort((p, q) => p - q);
  for (let i = 0; i < Z.length - 1; i++) {
    const z = Z[i], z1 = Z[i + 1];
    for (const s of [-1, 1]) {
      const q = (a, b, c) => flat(Math.min(s * a, s * b), Math.max(s * a, s * b), z, z1, c);
      q(0.12, RW - 0.4, ROAD); q(RW - 0.4, RW - 0.2, z < LOT1 ? ROAD : PAINT); q(RW - 0.2, RW, ROAD);
    }
    flat(-0.12, 0.12, z, z1, ((z + z1) / 2 - LOT0) % 4 < 2.4 ? LINE : ROAD);
  }
  // car park either side of it: two rows of marked bays with a lane between
  const BAY = 3.2, X0 = 10, N = 9, car = (x, z, c) => { bx(0, x - 0.95, x + 0.95, 0.05, 0.95, z - 2.1, z + 2.1, c, V); bx(0, x - 0.82, x + 0.82, 0.95, 1.5, z - 1.0, z + 1.2, 0x3a4650, V); bx(0, x - 0.8, x + 0.8, 1.5, 1.56, z - 0.9, z + 1.1, c, V); };
  for (const s of [-1, 1]) {
    const q = (a, b, z0, z1, c) => flat(Math.min(s * a, s * b), Math.max(s * a, s * b), z0, z1, c);
    const X = [RW, 7]; for (let k = 0; k <= N; k++) X.push(X0 + k * BAY, X0 + k * BAY + 0.14); X.push(41.5, EDGE);
    for (let j = 0; j < ROWS.length - 1; j++) for (let i = 0; i < X.length - 1; i++) q(X[i], X[i + 1], ROWS[j], ROWS[j + 1], j % 2 && Math.abs(X[i + 1] - X[i] - 0.14) < 1e-6 ? PAINT : ASPH);
    // past the car park: kerb, pavement and grass along the road
    for (let z = LOT1; z < END; z += 32) {
      const z1 = Math.min(z + 32, END), B = (a, b, y1, c) => bx(0, Math.min(s * a, s * b), Math.max(s * a, s * b), -0.6, y1, z, z1, c, V);
      B(RW, RW + 0.25, 0.12, KERB); B(RW + 0.25, RW + 2.2, 0.10, PAVE); B(RW + 2.2, EDGE, 0.04, GRASS);
    }
  }
  for (const [s, r, k, c] of [[-1, 0, 1, 0xb04038], [-1, 0, 4, 0xc4c6ca], [-1, 1, 2, 0x5c8060], [-1, 1, 6, 0x4870b0], [1, 0, 0, 0x4870b0], [1, 0, 3, 0xe4e0d4], [1, 1, 1, 0x94949c], [1, 1, 5, 0xb04038]])
    car(s * (X0 + 0.07 + (k + 0.5) * BAY), r ? 50.7 : 37.8, c);
  const lamp = (x, z) => { bx(0, x - 0.1, x + 0.1, 0, 4.8, z - 0.1, z + 0.1, 0x2a2c30, V); bx(0, x - 0.6, x + 0.6, 4.8, 5.0, z - 0.3, z + 0.3, 0xfff0c0, { col: false, e: true }); };
  const tree = (x, z, h) => { bx(0, x - 0.16, x + 0.16, 0, h * 0.4, z - 0.16, z + 0.16, 0x8a6a4c, V); addMesh(0, new THREE.ConeGeometry(h * 0.34, h * 0.75, 6), 0x5a9a48, x, h * 0.7, z); };
  for (const x of [-9, 9]) lamp(x, 31.1);
  for (let z = 66, k = 0; z < END; z += 11, k++) for (const s of [-1, 1]) {
    if ((k + (s > 0)) % 2) lamp(s * 6.9, z);
    tree(s * (10 + (k * 7 % 5)), z + 4 + s, 3.2 + (k * 3 % 4) * 0.3); tree(s * (19 + (k * 5 % 9)), z + s * 3, 3.6 + (k * 5 % 3) * 0.4); tree(s * (33 + (k * 3 % 7)), z + 5, 4);
  }
}
PART = 's';

// ================================================================== FURNISH
// hooked candy cane: striped shaft + hook arc. dirA = direction the hook curls toward (radians, 0 = +x)
function cane(f, x, z, h, r, dirA) {
  if (!vis(f)) return;
  const y0 = f * FH, n = Math.max(4, Math.round(h / 0.45));
  for (let k = 0; k < n; k++) { const m = addMesh(f, new THREE.CylinderGeometry(r, r, h / n + 0.01, 5), k % 2 ? 0xc81e1e : 0xf4f0e8, x, y0 + (k + 0.5) * h / n, z); }
  const R = h * 0.16, g = new THREE.Group(); g.position.set(x + Math.cos(dirA) * R, y0 + h, z - Math.sin(dirA) * R); g.rotation.y = dirA; rootGroup.add(g);
  const seg = 4;
  for (let k = 0; k < seg; k++) {
    const a0 = Math.PI - k * (Math.PI * 1.15 / seg);
    const t = new THREE.Mesh(new THREE.TorusGeometry(R, r, 4, 1, Math.PI * 1.15 / seg + 0.02), mat(k % 2 ? 0xf4f0e8 : 0xc81e1e));
    t.rotation.z = a0 - Math.PI * 1.15 / seg; g.add(t);
  }
}
// shop unit frame: u runs along the shop front, v is depth into the shop
function U(f, side, a0, a1) {
  const D = (side === 'W' || side === 'E') ? 9 : 10, W = a1 - a0;
  const P = (u, v) => side === 'W' ? [-13 - v, a0 + u] : side === 'E' ? [13 + v, a0 + u] : side === 'N' ? [a0 + u, -16 - v] : [a0 + u, 16 + v];
  const box = (u0, u1, v0, v1, y0, y1, c, o) => { const p = P(u0, v0), q = P(u1, v1); return bx(f, Math.min(p[0], q[0]), Math.max(p[0], q[0]), f * FH + y0, f * FH + y1, Math.min(p[1], q[1]), Math.max(p[1], q[1]), c, o); };
  const V = { col: false }, E = { col: false, e: true };
  return { f, W, D, P, box, V, E, side };
}
const PALETTE = [0xc83a3a, 0x3a7ac8, 0xe0c040, 0x3aa05a, 0xe8e8e8, 0x9a4ac8, 0xe07a30, 0x2ab0b0];
// a run of small coloured items standing on a shelf
function stock(s, u0, u1, v0, v1, y, h, seed, step) {
  step = Math.max(step || 1.2, 1.2);
  let k = seed;
  for (let u = u0; u < u1 - 0.1; u += step) { s.box(u, u + step * 0.8, v0, v1, y, y + h * (0.7 + ((k * 37) % 5) * 0.08), PALETTE[k % PALETTE.length], s.V); k++; }
}
function backShelf(s, h, seed, levels) {
  s.box(0.3, s.W - 0.3, s.D - 0.75, s.D - 0.25, 0, h, 0x5a4a3a);
  for (let l = 0; l < Math.min(levels, 2); l++) stock(s, 0.4, s.W - 0.4, s.D - 0.8, s.D - 0.74, 0.35 + l * (h - 0.3) / levels, 0.28, seed + l * 3);
}
function till(s, u, v) { s.box(u, u + 1.8, v, v + 0.6, 0, 1.0, 0x3a2e26); s.box(u + 1.2, u + 1.6, v + 0.1, v + 0.4, 1.0, 1.3, 0x202428, s.V); s.box(u + 1.25, u + 1.55, v + 0.38, v + 0.41, 1.05, 1.25, 0x60ff90, s.E); }
function mannequin(s, u, v, c) {
  s.box(u - 0.2, u + 0.2, v - 0.2, v + 0.2, 0, 0.08, 0x2a2a2a, s.V);
  s.box(u - 0.05, u + 0.05, v - 0.05, v + 0.05, 0.08, 0.9, 0xd8d0c4, s.V);
  s.box(u - 0.2, u + 0.2, v - 0.12, v + 0.12, 0.9, 1.5, c, s.V);
  s.box(u - 0.1, u + 0.1, v - 0.1, v + 0.1, 1.5, 1.75, 0xd8d0c4, s.V);
  s.box(u - 0.15, u + 0.15, v - 0.15, v + 0.15, 0, 1.8, 0x000000, { vis: false });
}
function rack(s, u0, u1, v, seed) {    // clothes rail with hanging garments
  s.box(u0, u1, v - 0.25, v + 0.25, 0, 1.4, 0x000000, { vis: false });
  s.box(u0, u0 + 0.06, v - 0.03, v + 0.03, 0, 1.45, 0x8a9098, s.V); s.box(u1 - 0.06, u1, v - 0.03, v + 0.03, 0, 1.45, 0x8a9098, s.V);
  s.box(u0, u1, v - 0.03, v + 0.03, 1.4, 1.45, 0x8a9098, s.V);
  let k = seed;
  for (let u = u0 + 0.1; u < u1 - 0.15; u += 0.6) { s.box(u, u + 0.5, v - 0.22, v + 0.22, 0.6, 1.36, PALETTE[k % PALETTE.length], s.V); k++; }
}
function table(s, u, v, c) { s.box(u - 0.4, u + 0.4, v - 0.4, v + 0.4, 0.68, 0.76, c || 0x8a6a4a); s.box(u - 0.06, u + 0.06, v - 0.06, v + 0.06, 0, 0.68, 0x2a2a2a, s.V); s.box(u - 0.4, u + 0.4, v - 0.4, v + 0.4, 0, 0.7, 0, { vis: false }); for (const [du, dv] of [[-0.6, 0], [0.6, 0]]) s.box(u + du - 0.18, u + du + 0.18, v + dv - 0.18, v + dv + 0.18, 0, 0.45, 0x6a3a2a, s.V); }
function floorTint(s, c) { s.box(0.15, s.W - 0.15, 0.15, s.D - 0.15, 0.0, 0.015, c, s.V); }
function glassFront(f, axis, k, a0, a1, gaps) {   // display windows above the low shop-front walls
  if (!vis(f)) return;
  const segs = []; let p = a0;
  gaps.forEach(g => { if (g[0] > p) segs.push([p, g[0]]); p = Math.max(p, g[1]); }); if (a1 > p) segs.push([p, a1]);
  const gm = new THREE.MeshStandardMaterial({ color: 0x9cc8dc, roughness: 0.2, metalness: 0, transparent: true, opacity: 0.3 });
  for (const [q0, q1] of segs) {
    const L = q1 - q0, m = new THREE.Mesh(new THREE.BoxGeometry(axis === 'x' ? L : 0.05, 1.0, axis === 'x' ? 0.05 : L), gm);
    m.position.set(axis === 'x' ? (q0 + q1) / 2 : k, f * FH + SHOP_VH + 0.85, axis === 'x' ? k : (q0 + q1) / 2); rootGroup.add(m);
  }
}
const THEMES = {
  clothing(s, seed) { floorTint(s, 0x7a6a5a); backShelf(s, 2.0, seed, 3); rack(s, 1.0, 3.4, 4.0, seed); rack(s, 1.0, 3.4, 6.2, seed + 3); rack(s, s.W - 3.4, s.W - 1.0, 5.0, seed + 5); mannequin(s, 0.8, 1.0, 0xc83a3a); mannequin(s, s.W - 0.8, 1.0, 0x3a3a3a); till(s, s.W - 2.4, 2.4); },
  electronics(s, seed) {
    floorTint(s, 0x3a4048);
    s.box(0.3, s.W - 0.3, s.D - 0.55, s.D - 0.25, 0, 2.4, 0x202428);
    for (let u = 0.6; u < s.W - 1.4; u += 1.5) for (const y of [0.4, 1.4]) s.box(u, u + 1.2, s.D - 0.6, s.D - 0.56, y, y + 0.75, (u * 7 + y) % 2 > 1 ? 0x6ab0ff : 0x9ad0ff, s.E);
    s.box(4.2, s.W - 1.5, 3.4, 4.6, 0, 0.85, 0x4a4e54);
    for (let u = 4.5; u < s.W - 1.8; u += 1.3) { s.box(u, u + 0.5, 3.7, 4.0, 0.85, 0.88, 0x1a1c20, s.V); s.box(u, u + 0.5, 4.0, 4.03, 0.85, 1.15, 0x5a8ad0, s.E); }
    till(s, s.W - 2.4, 1.0);
    stock(s, 0.5, 3.0, s.D - 1.6, s.D - 1.2, 0, 0.5, seed, 0.5);
  },
  toys(s, seed) {
    floorTint(s, 0x5a6a8a); backShelf(s, 2.2, seed, 4);
    s.box(2.0, s.W - 2.0, 4.0, 5.2, 0, 0.9, 0xd0a040); stock(s, 2.1, s.W - 2.1, 4.1, 5.1, 0.9, 0.35, seed + 2, 0.4);
    // giant teddy bear by the window
    const bu = 1.4, bv = 1.6;
    s.box(bu - 0.55, bu + 0.55, bv - 0.45, bv + 0.45, 0, 1.0, 0x8a5a32); s.box(bu - 0.4, bu + 0.4, bv - 0.35, bv + 0.35, 1.0, 1.6, 0x8a5a32, s.V);
    s.box(bu - 0.45, bu - 0.25, bv - 0.1, bv + 0.1, 1.55, 1.75, 0x8a5a32, s.V); s.box(bu + 0.25, bu + 0.45, bv - 0.1, bv + 0.1, 1.55, 1.75, 0x8a5a32, s.V);
    s.box(bu - 0.15, bu + 0.15, bv - 0.45, bv - 0.35, 1.15, 1.35, 0xd8b890, s.V); s.box(bu - 0.3, bu + 0.3, bv - 0.47, bv - 0.43, 0.9, 1.0, 0xc82828, s.V);
    till(s, s.W - 2.4, 1.2);
  },
  jewelry(s, seed) {
    floorTint(s, 0x2a2430);
    s.box(0.3, s.W - 0.3, s.D - 0.35, s.D - 0.25, 0.3, 2.6, 0xb8c0c8, s.V);
    for (const [u0, u1, v0, v1] of [[1.0, s.W - 1.0, 3.0, 3.7], [1.0, 1.7, 3.7, 6.5], [s.W - 1.7, s.W - 1.0, 3.7, 6.5]]) {
      s.box(u0, u1, v0, v1, 0, 0.75, 0x2a2228); s.box(u0 + 0.05, u1 - 0.05, v0 + 0.05, v1 - 0.05, 0.75, 1.0, 0xa0d0e0, s.V);
      for (let u = u0 + 0.2; u < u1 - 0.2; u += 0.9) s.box(u, u + 0.12, v0 + 0.25, v0 + 0.37, 0.76, 0.84, (u * 3) % 2 > 1 ? 0xffd860 : 0xe8f0ff, s.E);
    }
  },
  books(s, seed) {
    floorTint(s, 0x6a5040);
    for (let u = 1.0; u < s.W - 1.0; u += 3.0) { s.box(u, u + 0.5, 2.5, s.D - 1.2, 0, 1.8, 0x5a3a24); for (let l = 0; l < 2; l++) for (let v = 2.6; v < s.D - 1.4; v += 1.3) s.box(u - 0.03, u + 0.53, v, v + 1.15, 0.15 + l * 0.55, 0.5 + l * 0.55, PALETTE[(Math.floor(v * 3) + l + seed) % 8], s.V); }
    s.box(s.W - 2.2, s.W - 0.4, 0.8, 1.4, 0, 1.0, 0x3a2e26);
  },
  cafe(s, seed) {
    floorTint(s, 0x8a6a4a);
    s.box(0.4, s.W - 0.4, s.D - 1.6, s.D - 0.9, 0, 1.05, 0x6a3a24); s.box(0.4, s.W - 0.4, s.D - 1.6, s.D - 0.9, 1.05, 1.12, 0xd8d0c0, s.V);
    s.box(1.0, 1.6, s.D - 1.5, s.D - 1.0, 1.12, 1.6, 0x2a2a2a, s.V); s.box(s.W - 2.0, s.W - 1.0, s.D - 1.5, s.D - 1.0, 1.12, 1.4, 0xd8a040, s.E);
    s.box(0.4, s.W - 0.4, s.D - 0.35, s.D - 0.25, 1.8, 2.5, 0x2a1a10, s.V); for (let u = 0.8; u < s.W - 1; u += 1.6) s.box(u, u + 1.1, s.D - 0.37, s.D - 0.35, 1.9, 2.4, 0xfff0c0, s.E);
    for (let u = 1.6; u < s.W - 1.0; u += 2.4) for (const v of [2.2, 4.6]) table(s, u, v);
  },
  sports(s, seed) {
    floorTint(s, 0x3a6a4a); backShelf(s, 2.0, seed, 3);
    for (let u = 1.0; u < 4.6; u += 1.2) { s.box(u, u + 0.08, 3.0, 4.6, 0.1, 1.0, 0x2a2a2a, s.V); s.box(u - 0.05, u + 0.13, 3.0, 3.1, 0, 0.6, 0x1a1a1a, s.V); s.box(u - 0.05, u + 0.13, 4.5, 4.6, 0, 0.6, 0x1a1a1a, s.V); }
    s.box(0.9, 4.6, 2.9, 4.7, 0, 1.0, 0, { vis: false });
    s.box(s.W - 3.0, s.W - 1.2, 3.0, 4.6, 0, 0.6, 0x3a3a3a); stock(s, s.W - 2.9, s.W - 1.3, 3.2, 4.4, 0.6, 0.3, seed, 0.3);
    till(s, s.W - 2.4, 1.0);
  },
  office(s, seed) {
    floorTint(s, 0x4a5058);
    s.box(0.4, 2.4, 1.0, 1.7, 0, 1.05, 0x5a4a3a);
    for (const v of [4.0, 6.6]) { s.box(0.6, 3.2, v, v + 0.8, 0, 0.75, 0x6a5a48); s.box(1.4, 1.9, v + 0.2, v + 0.3, 0.75, 1.15, 0x202428, s.V); s.box(1.42, 1.88, v + 0.17, v + 0.2, 0.8, 1.1, 0x6ab0ff, s.E); s.box(1.3, 2.0, v + 1.0, v + 1.5, 0, 0.5, 0x2a2a30, s.V); }
    s.box(0.4, 4.0, s.D - 0.8, s.D - 0.25, 0, 1.4, 0x7a7e84);
    s.box(4.6, 7.8, s.D - 0.35, s.D - 0.25, 1.0, 2.0, 0xe8e8e0, s.V);    // whiteboard
    s.box(s.W - 1.2, s.W - 0.4, 2.0, 2.8, 0, 1.8, 0x2a3a2a);               // plant / locker
  },
  maint(s, seed) {
    floorTint(s, 0x4a4a44);
    s.box(6.0, 9.0, 5.0, 7.4, 0, 1.4, 0x5a6a3a); s.box(6.3, 8.7, 5.3, 7.1, 1.4, 1.6, 0x3a4228, s.V); s.box(6.5, 7.0, 4.95, 5.0, 0.6, 1.0, 0xffc040, s.E);
    for (const [u, v, h] of [[9.3, 1.0, 1.0], [10.2, 1.0, 0.7], [9.3, 2.0, 0.6]]) s.box(u, u + 0.85, v, v + 0.85, 0, h, 0x7a5a32);
    for (let y = 0.4; y < 3.4; y += 0.4) s.box(3.6, 4.4, s.D - 0.45, s.D - 0.35, y, y + 0.06, 0x9aa0a8, s.V);
    s.box(3.6, 3.66, s.D - 0.45, s.D - 0.35, 0, 3.6, 0x9aa0a8, s.V); s.box(4.34, 4.4, s.D - 0.45, s.D - 0.35, 0, 3.6, 0x9aa0a8, s.V);
    s.box(0.3, s.W - 0.3, s.D - 0.5, s.D - 0.3, 3.0, 3.25, 0x6a7078, s.V); s.box(0.3, s.W - 0.3, s.D - 0.5, s.D - 0.3, 3.4, 3.6, 0xb04020, s.V);
    s.box(0.4, 0.9, s.D - 0.35, s.D - 0.25, 1.0, 1.8, 0x3a3a3a, s.V); s.box(0.5, 0.8, s.D - 0.37, s.D - 0.35, 1.5, 1.7, 0xff4030, s.E);
  },
  pharmacy(s, seed) {
    floorTint(s, 0xc8ccd0);
    s.box(0.3, s.W - 0.3, s.D - 0.75, s.D - 0.25, 0, 2.0, 0xe8e8e8);
    for (let l = 0; l < 3; l++) for (let u = 0.4; u < s.W - 0.6; u += 1.0) s.box(u, u + 0.85, s.D - 0.8, s.D - 0.74, 0.35 + l * 0.55, 0.6 + l * 0.55, (u * 10 + l) % 3 > 1.5 ? 0x3a7ac8 : 0xf4f4f4, s.V);
    s.box(1.5, s.W - 1.5, 3.5, 4.3, 0, 1.3, 0xe8e8e8); stock(s, 1.6, s.W - 1.6, 3.6, 4.2, 1.3, 0.25, seed, 0.3);
    s.box(0.5, 2.5, 1.0, 1.6, 0, 1.0, 0x2a8a4a);
    s.box(s.W / 2 - 0.4, s.W / 2 + 0.4, s.D - 0.3, s.D - 0.26, 2.3, 2.5, 0x30d060, s.E); s.box(s.W / 2 - 0.1, s.W / 2 + 0.1, s.D - 0.3, s.D - 0.26, 2.0, 2.8, 0x30d060, s.E);
  },
  guns(s, seed) {
    // ARMOURY: rifle racks along the side partition (facing the camera), glass pistol counter, ammo shelves
    floorTint(s, 0x4a3e32);
    s.box(0.25, 0.6, 1.0, 8.3, 0, 2.6, 0x3a2e24);
    for (let v = 1.3; v < 8.0; v += 0.75) { const gc = 0x16181a; s.box(0.6, 0.66, v, v + 0.09, 0.5, 1.75, gc, s.V); s.box(0.6, 0.68, v - 0.04, v + 0.13, 0.5, 0.8, 0x5a4030, s.V); s.box(0.6, 0.66, v + 0.02, v + 0.07, 1.75, 2.25, gc, s.V); }
    s.box(0.6, 0.62, 1.0, 8.3, 2.35, 2.5, 0xd8b040, s.V);
    s.box(9.4, 10.3, 2.0, 7.0, 0, 0.8, 0x2a2420); s.box(9.45, 10.25, 2.05, 6.95, 0.8, 1.02, 0xa0d0e0, s.V);
    for (let v = 2.4; v < 6.6; v += 1.2) s.box(9.7, 9.95, v, v + 0.35, 0.82, 0.86, 0x2a2c30, s.V);
    s.box(1.5, s.W - 1.0, s.D - 0.7, s.D - 0.25, 0, 1.1, 0x5a4a3a);
    for (let u = 1.6; u < s.W - 1.2; u += 1.0) s.box(u, u + 0.85, s.D - 0.72, s.D - 0.3, 1.1, 1.35, (u * 3) % 2 > 1 ? 0x6a7a3a : 0xb88a30, s.V);
    for (const v of [2.5, 5.0, 7.5]) { s.box(s.W - 0.27, s.W - 0.26, v - 0.45, v + 0.45, 1.6, 2.4, 0xf0f0f0, s.V); s.box(s.W - 0.28, s.W - 0.27, v - 0.2, v + 0.2, 1.8, 2.2, 0xc82828, s.V); }
    s.box(11.0, 11.6, 0.6, 1.8, 0, 1.0, 0x3a2e26);
  },
  arcade(s, seed) {
    floorTint(s, 0x2a1a3a);
    let k = seed;
    for (let u = 0.8; u < s.W - 1.0; u += 1.8) for (const v of [s.D - 1.2, 4.5]) { s.box(u, u + 0.8, v, v + 0.7, 0, 1.8, PALETTE[k++ % 8]); s.box(u + 0.1, u + 0.7, v - 0.02, v, 1.0, 1.5, 0x80ffff, s.E); s.box(u + 0.05, u + 0.75, v - 0.25, v, 0.8, 0.9, 0x1a1a1a, s.V); }
  },
  department(s, seed) {
    floorTint(s, 0x8a7a6a); backShelf(s, 2.0, seed, 3);
    rack(s, 1.0, 3.0, 5.0, seed + 1); rack(s, s.W - 3.0, s.W - 1.0, 5.0, seed + 4);
    s.box(s.W / 2 - 1.0, s.W / 2 + 1.0, 3.0, 4.0, 0, 1.0, 0xe8e0d0); for (let u = s.W / 2 - 0.8; u < s.W / 2 + 0.8; u += 0.6) s.box(u, u + 0.2, 3.3, 3.42, 1.0, 1.2, 0xffd0e0, s.E);
    mannequin(s, 1.2, 1.4, 0x9a3ad0); mannequin(s, s.W - 1.2, 1.4, 0x2a5ad0);
  },
  salon(s, seed) {
    floorTint(s, 0xd8d0d8);
    for (let u = 1.0; u < s.W - 1.0; u += 1.6) { s.box(u, u + 0.9, s.D - 0.35, s.D - 0.25, 0.9, 2.0, 0xc8e0f0, s.V); s.box(u + 0.1, u + 0.8, s.D - 1.6, s.D - 0.9, 0, 0.9, 0x2a2a2a); }
    till(s, 0.6, 1.0);
  },
};
// galleria directory: theme per unit and storey
PART = 'i';
const LAYOUT = [
  { W: ['clothing', 'electronics', 'toys', 'cafe'], E: ['jewelry', 'books', 'guns', 'pharmacy'], N: ['cafe', 'department', 'sports'], S: [] },
  { W: ['department', 'arcade', 'jewelry', 'cafe'], E: ['clothing', 'electronics', 'toys', 'books'], N: ['sports', 'office', 'department'], S: ['salon', 'clothing', 'pharmacy'] },
  { W: ['books', 'arcade', 'clothing', 'cafe'], E: ['toys', 'maint', 'electronics', 'department'], N: ['cafe', 'cafe', 'cafe'], S: ['arcade', 'sports', 'jewelry'] },
];
const SIGNC = { clothing: 0xd03a6a, electronics: 0x2a7ad0, toys: 0xe0a020, jewelry: 0xd8c060, books: 0x8a5a2a, cafe: 0xc86a2a, guns: 0xd02020, pharmacy: 0x30c060, department: 0x9a3ad0, sports: 0x2aa050, office: 0x6a7480, maint: 0xe0a020, arcade: 0xff40c0, salon: 0xff80b0 };
for (let f = 0; f < 3; f++) {
  const L = LAYOUT[f];
  for (const side of ['W', 'E']) {
    const units = [[-ZH, -12], [-12, 0], [0, 12], [12, f === 0 ? 16 : ZH]];
    units.forEach((u, i) => {
      const th = L[side][i], s = U(f, side, u[0], u[1]), xi = side === 'W' ? -13 : 13;
      sign(f, 'z', xi, Math.max(u[0], -16) + 0.4, Math.min(u[1], 16) - 0.4, SIGNC[th]);
      wreath(f, 'z', xi + (side === 'W' ? -0.25 : 0.25), Math.max(Math.min((u[0] + u[1]) / 2, 14), -14));
      THEMES[th](s, i + f * 3);
    });
    glassFront(f, 'z', side === 'W' ? -13 : 13, -16, f === 0 ? 16 : 16, [[-15.5, -12.5], [-12.1, -11.9], [-8, -4], [-0.1, 0.1], [4, 8], [11.9, 12.1], [12.5, 15.5]]);
  }
  for (const side of (f === 0 ? ['N'] : ['N', 'S'])) {
    const zi = side === 'N' ? -16 : 16;
    [[-13, -4.3], [-4.3, 4.3], [4.3, 13]].forEach((u, i) => {
      const th = L[side][i], s = U(f, side, u[0], u[1]);
      sign(f, 'x', zi, u[0] + 0.4, u[1] - 0.4, SIGNC[th]);
      wreath(f, 'x', zi + (side === 'N' ? -0.25 : 0.25), (u[0] + u[1]) / 2 + 3);
      THEMES[th](s, i + f * 5 + 1);
    });
    glassFront(f, 'x', zi, -13, 13, [[-10.5, -6.5], [-4.4, -4.2], [-2, 2], [4.2, 4.4], [6.5, 10.5]]);
  }
}
PART = 's';
PART = 'i';
// first aid stations: wall cabinets (medkits are game pickups placed in front of them)
function aidStation(f, x, z, face) {   // face: direction the cabinet faces (0 +x, 1 -x, 2 +z, 3 -z)
  if (!vis(f)) return;
  const y = f * FH, w = 0.9, d = 0.22;
  const ax = face < 2, sgn = (face === 0 || face === 2) ? 1 : -1;
  const bxw = (a0, a1, b0, b1, y0, y1, c, e) => ax ? bx(f, x + sgn * b0 - (sgn < 0 ? 0 : 0), x + sgn * b1, y + y0, y + y1, z + a0, z + a1, c, { col: false, e }) : bx(f, x + a0, x + a1, y + y0, y + y1, z + sgn * b0, z + sgn * b1, c, { col: false, e });
  const fix = (p, q) => [Math.min(p, q), Math.max(p, q)];
  const B = (a0, a1, b0, b1, y0, y1, c, e) => { const [p, q] = fix(b0 * sgn, b1 * sgn); if (ax) bx(f, x + p, x + q, y + y0, y + y1, z + a0, z + a1, c, { col: false, e }); else bx(f, x + a0, x + a1, y + y0, y + y1, z + p, z + q, c, { col: false, e }); };
  B(-w / 2, w / 2, 0, d, 0.9, 2.1, 0xf0f0f0);
  B(-0.08, 0.08, d, d + 0.02, 1.3, 1.8, 0xd02020, true); B(-0.25, 0.25, d, d + 0.02, 1.47, 1.63, 0xd02020, true);
  B(-0.55, 0.55, 0, 0.35, 0.7, 0.78, 0x8a8f94);
  B(-0.15, 0.15, d, d + 0.03, 2.15, 2.3, 0x30ff60, true);
}
aidStation(0, -16.0, 25.75, 3); aidStation(0, -12.85, 0.0, 0); aidStation(1, 12.85, 0.0, 1); aidStation(2, 4.4, -15.85, 2);
// (lobby left clear)
