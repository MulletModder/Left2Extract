// Left2Extract - forward operating base barracks (loadout screen backdrop). Corner room, open toward +x/+z.
const mats = {}; const mat = (c, e) => mats[c + (e ? 'e' : '')] || (mats[c + (e ? 'e' : '')] = new THREE.MeshStandardMaterial({ color: c, roughness: 1, metalness: 0, emissive: e ? c : 0, emissiveIntensity: e ? 1 : 0 }));
function add(p, geo, c, x, y, z, e) { const m = new THREE.Mesh(geo, mat(c, e)); m.position.set(x, y, z); p.add(m); return m; }
const B = (w, h, d) => new THREE.BoxGeometry(w, h, d), C = (a, b, h, s) => new THREE.CylinderGeometry(a, b, h, s || 8);
const R = rootGroup;
const W = -3.2;                       // back walls at x = W and z = W
// floor: plank boards
for (let i = 0; i < 9; i++) add(R, B(0.7, 0.06, 7.2), i % 2 ? 0x5a4632 : 0x624c36, W + 0.35 + i * 0.72, -0.03, 0.4);
// walls: concrete lower band, plywood upper, timber posts
add(R, B(0.2, 1.0, 7.2), 0x5c5e58, W - 0.1, 0.5, 0.4);
add(R, B(7.2, 1.0, 0.2), 0x5c5e58, 0.4, 0.5, W - 0.1);
add(R, B(0.16, 2.0, 7.2), 0x7a6a4e, W - 0.08, 2.0, 0.4);
add(R, B(7.2, 2.0, 0.16), 0x7a6a4e, 0.4, 2.0, W - 0.08);
for (let i = 0; i < 4; i++) {
  add(R, B(0.18, 3.0, 0.18), 0x4a3a28, W + 0.02, 1.5, W + i * 2.2);
  add(R, B(0.18, 3.0, 0.18), 0x4a3a28, W + i * 2.2, 1.5, W + 0.02);
}
add(R, B(0.2, 0.2, 7.2), 0x4a3a28, W + 0.02, 2.98, 0.4);
add(R, B(7.2, 0.2, 0.2), 0x4a3a28, 0.4, 2.98, W + 0.02);

// ---- left wall (x = W): double bunk, footlocker, map board
const bunk = (z) => {
  for (const dz of [-0.95, 0.95]) for (const dx of [0, 0.9]) add(R, B(0.07, 1.9, 0.07), 0x3a3c36, W + 0.2 + dx, 0.95, z + dz);
  for (const y of [0.42, 1.42]) {
    add(R, B(0.92, 0.06, 1.95), 0x3a3c36, W + 0.65, y, z);
    add(R, B(0.84, 0.14, 1.86), 0x4d5a3c, W + 0.65, y + 0.1, z);            // olive drab blanket
    add(R, B(0.6, 0.1, 0.3), 0xd8d4c4, W + 0.65, y + 0.21, z - 0.72);       // pillow
    add(R, B(0.86, 0.04, 0.3), 0xc8c0a8, W + 0.65, y + 0.19, z - 0.42);     // folded sheet
  }
  add(R, B(0.04, 0.9, 0.04), 0x3a3c36, W + 1.12, 1.0, z + 0.6);             // ladder
  for (let k = 0; k < 3; k++) add(R, B(0.04, 0.04, 0.3), 0x3a3c36, W + 1.12, 0.7 + k * 0.25, z + 0.75);
  add(R, B(0.8, 0.4, 0.42), 0x3c4a30, W + 0.6, 0.2, z + 1.35);              // footlocker
  add(R, B(0.82, 0.04, 0.44), 0x2c3624, W + 0.6, 0.41, z + 1.35);
  add(R, B(0.1, 0.06, 0.02), 0xb09040, W + 0.6, 0.32, z + 1.57);
};
bunk(-0.5);
// map board with pins and a route
add(R, B(0.04, 1.0, 1.5), 0xd0c8a8, W + 0.02, 2.2, 2.0);
add(R, B(0.05, 1.06, 1.56), 0x3a2a1a, W + 0.0, 2.2, 2.0);
add(R, B(0.06, 0.5, 0.04), 0x4a7ab0, W + 0.04, 2.25, 1.7);
add(R, B(0.06, 0.04, 0.7), 0x4a7ab0, W + 0.04, 2.0, 2.15);
for (const [y, z, c] of [[2.45, 1.6, 0xe03020], [2.05, 2.3, 0xe03020], [1.9, 1.8, 0x30a040], [2.5, 2.5, 0xe0c020]]) add(R, B(0.08, 0.05, 0.05), c, W + 0.06, y, z, true);
// ammo cans and a crate stack near the left wall
add(R, B(0.6, 0.55, 0.6), 0x6a5434, W + 0.45, 0.28, 1.8);
add(R, B(0.62, 0.04, 0.62), 0x4a3a24, W + 0.45, 0.56, 1.8);
add(R, B(0.5, 0.45, 0.5), 0x6a5434, W + 0.45, 0.8, 1.75);
add(R, B(0.3, 0.2, 0.15), 0x3c4a30, W + 0.4, 1.13, 1.7);
add(R, B(0.3, 0.2, 0.15), 0x3c4a30, W + 1.0, 0.1, 2.3);
add(R, B(0.3, 0.2, 0.15), 0x3c4a30, W + 1.0, 0.3, 2.3);

// ---- right wall (z = W): weapon rack (guns are drawn by the game), lockers, window
add(R, B(2.9, 1.0, 0.06), 0x3a2e20, -0.05, 1.45, W + 0.05);                 // rack backboard
add(R, B(3.0, 0.08, 0.14), 0x2a2018, -0.05, 0.92, W + 0.1);
add(R, B(3.0, 0.08, 0.14), 0x2a2018, -0.05, 1.98, W + 0.1);
for (let i = 0; i < 5; i++) for (const dx of [-0.22, 0.22]) add(R, B(0.04, 0.04, 0.12), 0x8a8a80, -1.3 + i * 0.62 + dx, 1.38, W + 0.13);
add(R, B(1.4, 0.14, 0.02), 0xd8c060, -0.05, 2.15, W + 0.09);               // ARMORY label plate
// lockers
for (let i = 0; i < 3; i++) {
  const x = 1.75 + i * 0.52;
  add(R, B(0.5, 1.9, 0.5), 0x4e5a48, x, 0.95, W + 0.3);
  add(R, B(0.44, 1.8, 0.02), 0x58644f, x, 0.95, W + 0.56);
  for (let k = 0; k < 3; k++) add(R, B(0.3, 0.02, 0.01), 0x2a2e28, x, 1.6 + k * 0.06, W + 0.575);
  add(R, B(0.03, 0.12, 0.03), 0xb0b0a0, x + 0.17, 1.0, W + 0.58);
}
// window with night sky and rain streaks
add(R, B(1.4, 0.9, 0.04), 0x0c1420, -2.3 + 0.0, 2.2, W + 0.02);
add(R, B(1.5, 0.08, 0.1), 0x4a3a28, -2.3, 2.67, W + 0.06);
add(R, B(1.5, 0.08, 0.1), 0x4a3a28, -2.3, 1.73, W + 0.06);
add(R, B(0.06, 0.9, 0.1), 0x4a3a28, -2.3, 2.2, W + 0.06);
for (let i = 0; i < 6; i++) add(R, B(0.012, 0.3, 0.01), 0x6a8aa8, -2.9 + i * 0.22, 2.1 + (i % 3) * 0.12, W + 0.05, true);
add(R, B(1.0, 0.5, 0.5), 0x7a6a48, -2.1, 0.25, W + 0.45);                    // sandbags under the window
add(R, B(0.9, 0.45, 0.5), 0x857456, -2.1, 0.7, W + 0.45);

// ---- centre: field table with radio, lamp, papers
add(R, B(1.2, 0.05, 0.7), 0x5a5440, 1.6, 0.78, -1.3);
for (const [dx, dz] of [[-0.55, -0.3], [0.55, -0.3], [-0.55, 0.3], [0.55, 0.3]]) add(R, B(0.05, 0.78, 0.05), 0x3a3c36, 1.6 + dx, 0.39, -1.3 + dz);
add(R, B(0.4, 0.25, 0.25), 0x3c4630, 1.35, 0.93, -1.4);
add(R, B(0.12, 0.06, 0.02), 0x40ff70, 1.35, 0.98, -1.27, true);
add(R, C(0.008, 0.008, 0.5, 4), 0x222222, 1.48, 1.28, -1.45);
add(R, B(0.3, 0.01, 0.22), 0xe8e0c8, 1.85, 0.81, -1.2);
add(R, B(0.24, 0.01, 0.3), 0xd8d0b8, 1.95, 0.815, -1.35);
add(R, C(0.05, 0.06, 0.12, 8), 0x5a3a20, 1.95, 0.87, -1.5);                // coffee mug
// hanging work lamp
add(R, C(0.01, 0.01, 0.9, 4), 0x222222, 0.2, 2.55, -0.4);
add(R, C(0.06, 0.22, 0.16, 10), 0x2e3a2a, 0.2, 2.05, -0.4);
add(R, B(0.1, 0.06, 0.1), 0xfff0c0, 0.2, 1.96, -0.4, true);
// rug where the operator stands
add(R, B(1.8, 0.02, 1.2), 0x4a3a2a, 0.0, 0.01, 0.0);
add(R, B(1.6, 0.025, 1.0), 0x5a2a20, 0.0, 0.012, 0.0);
