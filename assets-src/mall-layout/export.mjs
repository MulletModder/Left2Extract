import * as THREE from 'three';
import fs from 'fs';
const [,, file, mode, out] = process.argv;
let src = fs.readFileSync(file, 'utf8').replace('__MODE__', mode);
const rootGroup = new THREE.Group(); const scene = new THREE.Scene(); scene.add(rootGroup);
new Function('THREE', 'rootGroup', 'scene', src)(THREE, rootGroup, scene);
scene.updateMatrixWorld(true);
const tris = [];
rootGroup.traverse(o => {
  if (!o.isMesh) return;
  let g = o.geometry.index ? o.geometry.toNonIndexed() : o.geometry.clone();
  const pos = g.attributes.position; const c = o.material.color; const e = o.material.emissiveIntensity > 0;
  const v = new THREE.Vector3();
  for (let i = 0; i < pos.count; i += 3) {
    const t = [];
    for (let k = 0; k < 3; k++) { v.fromBufferAttribute(pos, i + k).applyMatrix4(o.matrixWorld); t.push([v.x, v.y, v.z]); }
    tris.push({ p: t, c: [c.r, c.g, c.b], e });
  }
});
fs.writeFileSync(out, JSON.stringify(tris));
console.log(mode, tris.length, 'triangles');
