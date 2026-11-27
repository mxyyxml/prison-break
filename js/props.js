// Furniture and set-dressing. Every prop is built from batched primitives.
// o = {x, y, z, r}: origin and rotation (multiples of PI/2 for collidable props).
import * as THREE from 'three';
import { rng, signTexture, posterTexture, graffitiTexture, tallyTexture } from './textures.js';

const rr = (o, lx, lz) => { const c = Math.round(Math.cos(o.r)), s = Math.round(Math.sin(o.r)); return [o.x + lx * c + lz * s, o.z - lx * s + lz * c]; };
export const P = {};
let B, M, scene;
export function initProps(builder, mats, sc) { B = builder; M = mats; scene = sc; }

export function lbox(o, lx0, y0, lz0, lx1, y1, lz1, mat, col = false, cast = true) {
  const [ax, az] = rr(o, lx0, lz0), [bx, bz] = rr(o, lx1, lz1);
  return B.box(ax, o.y + y0, az, bx, o.y + y1, bz, mat, { col, cast });
}
function lcyl(o, lx, y, lz, r, h, mat, seg = 10, r2 = r) { const [x, z] = rr(o, lx, lz); B.cyl(x, o.y + y, z, r, h, mat, seg, 0, 0, 0, r2); }
const O = (x, y, z, r = 0) => ({ x, y, z, r });

P.bunk = (x, y, z, r, messy = false) => {
  const o = O(x, y, z, r);
  for (const [lx, lz] of [[-0.42, -0.95], [0.42, -0.95], [-0.42, 0.95], [0.42, 0.95]]) lbox(o, lx - 0.03, 0, lz - 0.03, lx + 0.03, 1.75, lz + 0.03, M.metalLight);
  for (const h of [0.42, 1.38]) {
    lbox(o, -0.45, h - 0.06, -1, 0.45, h, 1, M.metalLight);
    lbox(o, -0.42, h, -0.97, 0.42, h + 0.13, 0.97, M.mattress);
    lbox(o, -0.3, h + 0.13, -0.92, 0.3, h + 0.22, -0.62, M.linen);
    if (rng() < 0.8) lbox(o, -0.43, h + 0.13, -0.3 + (messy ? rng() * 0.3 : 0), 0.43, h + 0.17, 0.95, M.blanket);
  }
  lbox(o, 0.4, 0.5, 0.95, 0.46, 1.4, 1, M.metalLight); // ladder rails
  for (let i = 0; i < 3; i++) lbox(o, 0.4, 0.7 + i * 0.25, 0.9, 0.46, 0.73 + i * 0.25, 1, M.metalLight);
  return lbox(o, -0.46, 0, -1, 0.46, 0.6, 1, null, { vault: true });
};
P.toilet = (x, y, z, r) => {
  const o = O(x, y, z, r);
  lbox(o, -0.25, 0, -0.32, 0.25, 0.42, 0.3, M.steel, {});
  lbox(o, -0.22, 0.42, -0.28, 0.22, 0.45, 0.26, M.steel);
  lbox(o, -0.3, 0, -0.42, 0.3, 1.05, -0.32, M.steel, {}); // back w/ sink
  lbox(o, -0.28, 0.82, -0.32, 0.28, 0.9, -0.05, M.steel);
  lcyl(o, 0, 0.95, -0.25, 0.02, 0.1, M.steel, 6);
};
P.cellDesk = (x, y, z, r) => {
  const o = O(x, y, z, r);
  lbox(o, -0.5, 0.74, -0.25, 0.5, 0.78, 0.25, M.metalLight, {});
  lbox(o, -0.04, 0, -0.04, 0.04, 0.74, 0.04, M.metalLight);
  lcyl(o, 0, 0.45, 0.45, 0.18, 0.05, M.metalLight, 12); lcyl(o, 0, 0.22, 0.45, 0.03, 0.45, M.metalLight, 6);
  if (rng() < 0.7) for (let i = 0; i < 1 + rng() * 4; i++) lbox(o, -0.4 + i * 0.07, 0.78, -0.2, -0.35 + i * 0.07, 0.95 + rng() * 0.05, 0.0, [M.redPaint, M.bluePaint, M.white, M.cardboard][i % 4]);
  if (rng() < 0.6) lbox(o, 0.1, 0.78, -0.1, 0.32, 0.79, 0.18, M.paper);
};
P.shelfCell = (x, y, z, r) => { const o = O(x, y, z, r); lbox(o, -0.4, 1.6, -0.12, 0.4, 1.63, 0.12, M.metalLight); for (let i = 0; i < 4; i++) if (rng() < 0.7) lbox(o, -0.35 + i * 0.2, 1.63, -0.08, -0.22 + i * 0.2, 1.63 + 0.08 + rng() * 0.14, 0.08, [M.white, M.cardboard, M.redPaint, M.bluePaint][i]); };
P.table4 = (x, y, z, zone, B2 = B) => {
  B.cyl(x, y + 0.74, z, 0.6, 0.05, M.steel, 18); B.cyl(x, y + 0.37, z, 0.08, 0.72, M.steel, 8);
  B.box(x - 0.6, y, z - 0.6, x + 0.6, y + 0.76, z + 0.6, null, { col: { vault: true } });
  for (let i = 0; i < 4; i++) {
    const a = i * Math.PI / 2 + Math.PI / 4, sx = x + Math.sin(a) * 0.95, sz = z + Math.cos(a) * 0.95;
    B.cyl(sx, y + 0.45, sz, 0.18, 0.05, M.steel, 12); B.cyl(sx, y + 0.22, sz, 0.04, 0.45, M.steel, 6);
    B2.spot('sit', sx, y, sz, a + Math.PI, zone, { table: [x, z] });
  }
};
P.longTable = (x, y, z, len, zone, alongX = true) => {
  const hx = alongX ? len / 2 : 0.45, hz = alongX ? 0.45 : len / 2;
  B.box(x - hx, y + 0.72, z - hz, x + hx, y + 0.77, z + hz, M.steel, { col: false });
  B.box(x - hx + 0.1, y, z - hz + 0.1, x + hx - 0.1, y + 0.72, z + hz - 0.1, null, { col: { vault: true } });
  for (const s of [-1, 1]) {
    const bx0 = alongX ? x - hx : x + s * 0.75 - 0.15, bz0 = alongX ? z + s * 0.75 - 0.15 : z - hz;
    B.box(bx0, y + 0.42, bz0, alongX ? x + hx : bx0 + 0.3, y + 0.47, alongX ? bz0 + 0.3 : z + hz, M.steel, { col: false });
    for (let t = -len / 2 + 0.3; t <= len / 2 - 0.3; t += 0.75) {
      const sx = alongX ? x + t : x + s * 0.75, sz = alongX ? z + s * 0.75 : z + t;
      B.spot('sit', sx, y, sz, alongX ? (s > 0 ? Math.PI : 0) : (s > 0 ? -Math.PI / 2 : Math.PI / 2), zone, { table: [x, z], eat: true });
    }
    for (let t = -len / 2 + 0.2; t <= len / 2; t += len / 2 - 0.2) alongX ? B.box(x + t - 0.03, y, z + s * 0.75 - 0.03, x + t + 0.03, y + 0.45, z + s * 0.75 + 0.03, M.steel, { col: false }) : B.box(x + s * 0.75 - 0.03, y, z + t - 0.03, x + s * 0.75 + 0.03, y + 0.45, z + t + 0.03, M.steel, { col: false });
  }
};
P.desk = (x, y, z, r, computer = true) => {
  const o = O(x, y, z, r);
  lbox(o, -0.8, 0.72, -0.4, 0.8, 0.76, 0.4, M.woodDark, {});
  lbox(o, -0.78, 0, -0.38, -0.3, 0.72, 0.38, M.metal); lbox(o, 0.72, 0, -0.38, 0.78, 0.72, 0.38, M.metal);
  if (computer) {
    lbox(o, -0.25, 0.76, -0.3, 0.25, 0.78, -0.1, M.black); lbox(o, -0.03, 0.78, -0.25, 0.03, 0.95, -0.2, M.black);
    lbox(o, -0.28, 0.95, -0.27, 0.28, 1.28, -0.22, M.black); lbox(o, -0.26, 0.97, -0.22, 0.26, 1.26, -0.215, M.screen, false, false);
    lbox(o, -0.22, 0.76, 0.0, 0.22, 0.785, 0.16, M.black);
  }
  for (let i = 0; i < 3; i++) if (rng() < 0.7) lbox(o, 0.3 + rng() * 0.2, 0.76, -0.2 + i * 0.15, 0.55 + rng() * 0.15, 0.77 + rng() * 0.05, -0.08 + i * 0.15, M.paper);
  lcyl(o, 0.5, 0.82, -0.25, 0.04, 0.12, M.white, 8);
};
P.chair = (x, y, z, r) => {
  const o = O(x, y, z, r);
  lbox(o, -0.24, 0.44, -0.24, 0.24, 0.5, 0.24, M.cloth); lbox(o, -0.24, 0.5, 0.2, 0.24, 1.0, 0.26, M.cloth);
  lcyl(o, 0, 0.22, 0, 0.03, 0.44, M.steel, 6); lbox(o, -0.25, 0.02, -0.03, 0.25, 0.05, 0.03, M.steel); lbox(o, -0.03, 0.02, -0.25, 0.03, 0.05, 0.25, M.steel);
};
P.filing = (x, y, z, r) => { const o = O(x, y, z, r); lbox(o, -0.25, 0, -0.3, 0.25, 1.35, 0.3, M.metalLight, {}); for (let i = 0; i < 4; i++) lbox(o, -0.08, 0.2 + i * 0.32, 0.3, 0.08, 0.24 + i * 0.32, 0.32, M.steel); };
P.lockers = (x, y, z, r, n = 6, mat) => {
  const o = O(x, y, z, r); mat = mat || M.metal;
  lbox(o, -n * 0.21, 0, -0.25, n * 0.21, 1.9, 0.25, mat, {});
  for (let i = 0; i < n; i++) { const lx = -n * 0.21 + i * 0.42; lbox(o, lx + 0.005, 0.05, 0.25, lx + 0.415, 1.85, 0.26, mat); for (let k = 0; k < 4; k++) lbox(o, lx + 0.12, 1.5 + k * 0.05, 0.26, lx + 0.3, 1.52 + k * 0.05, 0.265, M.black); lbox(o, lx + 0.35, 0.95, 0.26, lx + 0.37, 1.1, 0.28, M.steel); }
};
P.shelving = (x, y, z, r, len = 3, h = 2.4, fill = 0.8) => {
  const o = O(x, y, z, r);
  for (const lx of [-len / 2, len / 2]) for (const lz of [-0.45, 0.45]) lbox(o, lx - 0.04, 0, lz - 0.04, lx + 0.04, h, lz + 0.04, M.metalYellow);
  for (let s = 0; s < 4; s++) {
    const sy = 0.15 + s * (h - 0.2) / 3.4; lbox(o, -len / 2, sy, -0.45, len / 2, sy + 0.04, 0.45, M.metalLight);
    for (let t = -len / 2 + 0.1; t < len / 2 - 0.4; t += 0.45 + rng() * 0.2) if (rng() < fill) { const bh = 0.2 + rng() * 0.35; lbox(o, t, sy + 0.04, -0.38, t + 0.35 + rng() * 0.15, sy + 0.04 + Math.min(bh, (h - 0.2) / 3.4 - 0.08), 0.38, rng() < 0.7 ? M.cardboard : M.white); }
  }
  lbox(o, -len / 2, 0, -0.45, len / 2, h, 0.45, null, {});
};
P.bookshelf = (x, y, z, r, len = 2.4) => {
  const o = O(x, y, z, r), cols = [M.redPaint, M.bluePaint, M.woodDark, M.white, M.cardboard, M.metalYellow, M.blanket];
  lbox(o, -len / 2, 0, -0.18, len / 2, 2.2, -0.15, M.wood); for (const lx of [-len / 2, len / 2 - 0.03]) lbox(o, lx, 0, -0.18, lx + 0.03, 2.2, 0.18, M.wood);
  for (let s = 0; s < 5; s++) {
    const sy = 0.05 + s * 0.43; lbox(o, -len / 2, sy, -0.18, len / 2, sy + 0.03, 0.18, M.wood);
    let t = -len / 2 + 0.04; while (t < len / 2 - 0.1) { const w = 0.03 + rng() * 0.05; if (rng() < 0.92) lbox(o, t, sy + 0.03, -0.14, t + w, sy + 0.25 + rng() * 0.1, 0.14, cols[Math.floor(rng() * cols.length)]); t += w + 0.003; }
  }
  lbox(o, -len / 2, 0, -0.18, len / 2, 2.2, 0.18, null, {});
};
P.crate = (x, y, z, s = 1, col = true) => { B.box(x - 0.5 * s, y, z - 0.5 * s, x + 0.5 * s, y + s, z + 0.5 * s, M.wood, { col: col ? { vault: s < 1.25, climb: true } : false }); B.box(x - 0.52 * s, y + s * 0.45, z - 0.52 * s, x + 0.52 * s, y + s * 0.55, z + 0.52 * s, M.woodDark, { col: false }); };
P.barrel = (x, y, z, mat) => { B.cyl(x, y + 0.45, z, 0.3, 0.9, mat || M.metalRed, 14); B.cyl(x, y + 0.3, z, 0.31, 0.04, M.steel, 14); B.cyl(x, y + 0.65, z, 0.31, 0.04, M.steel, 14); B.box(x - 0.3, y, z - 0.3, x + 0.3, y + 0.9, z + 0.3, null, { col: { vault: true } }); };
P.trash = (x, y, z) => { B.cyl(x, y + 0.45, z, 0.28, 0.9, M.metal, 12, 0, 0, 0, 0.24); B.box(x - 0.28, y, z - 0.28, x + 0.28, y + 0.9, z + 0.28, null, { col: { vault: true } }); };
P.pallet = (x, y, z, load = true) => { B.box(x - 0.6, y, z - 0.5, x + 0.6, y + 0.15, z + 0.5, M.wood, { col: false }); if (load) { const h = 0.4 + rng() * 1.0; B.box(x - 0.55, y + 0.15, z - 0.45, x + 0.55, y + 0.15 + h, z + 0.45, rng() < 0.5 ? M.cardboard : M.white, { col: { vault: h < 1, climb: true } }); } else B.box(x - 0.6, y, z - 0.5, x + 0.6, y + 0.15, z + 0.5, null, {}); };
P.bench = (x, y, z, r, len = 2) => { const o = O(x, y, z, r); lbox(o, -len / 2, 0.42, -0.2, len / 2, 0.47, 0.2, M.wood); for (const lx of [-len / 2 + 0.15, len / 2 - 0.15]) lbox(o, lx - 0.04, 0, -0.18, lx + 0.04, 0.42, 0.18, M.steel); lbox(o, -len / 2, 0, -0.2, len / 2, 0.47, 0.2, null, { vault: true }); };
P.lamp = (x, y, z, cold = false, cord = 1) => {
  B.cyl(x, y - cord / 2, z, 0.01, cord, M.black, 4);
  B.mesh(new THREE.CylinderGeometry(0.12, 0.35, 0.22, 14, 1, true), M.metal, x, y - cord - 0.1, z);
  B.mesh(new THREE.SphereGeometry(0.1, 10, 6), cold ? M.lampCold : M.lampOn, x, y - cord - 0.15, z, 0, 0, 0, 1, false);
  return B.light(x, y - cord - 0.4, z, cold ? 0xdcecff : 0xffe6c0, 7, 15);
};
P.panel = (x, y, z, w = 1.2, d = 0.6, cold = true, light = true) => {
  B.box(x - w / 2, y - 0.05, z - d / 2, x + w / 2, y, z + d / 2, cold ? M.lampCold : M.lampOn, { col: false, cast: false });
  B.box(x - w / 2 - 0.04, y - 0.02, z - d / 2 - 0.04, x + w / 2 + 0.04, y + 0.02, z + d / 2 + 0.04, M.metalLight, { col: false });
  if (light) return B.light(x, y - 0.5, z, cold ? 0xe0f0ff : 0xffeedd, 6, 13);
};
P.wallLamp = (x, y, z, r) => { const o = O(x, y, z, r); lbox(o, -0.15, -0.1, 0, 0.15, 0.1, 0.2, M.metal); lbox(o, -0.12, -0.12, 0.05, 0.12, -0.1, 0.18, M.lampOn, false, false); const [lx, lz] = rr(o, 0, 0.8); return B.light(lx, y - 0.5, lz, 0xffd8a0, 5, 12, 'outdoor'); };
P.pole = (x, z, h = 9, y = 0) => {
  B.cyl(x, y + h / 2, z, 0.12, h, M.metal, 8, 0, 0, 0, 0.08);
  B.box(x - 0.9, y + h - 0.1, z - 0.06, x + 0.9, y + h, z + 0.06, M.metal, { col: false });
  for (const s of [-1, 1]) { B.box(x + s * 0.8 - 0.25, y + h - 0.35, z - 0.18, x + s * 0.8 + 0.25, y + h - 0.1, z + 0.18, M.metal, { col: false }); B.box(x + s * 0.8 - 0.22, y + h - 0.37, z - 0.15, x + s * 0.8 + 0.22, y + h - 0.35, z + 0.15, M.lampOn, { col: false, cast: false }); }
  B.box(x - 0.12, y, z - 0.12, x + 0.12, y + h, z + 0.12, null, { col: { pole: true } });
  return B.light(x, y + h - 1, z, 0xffd090, 18, 30, 'pole');
};
P.sign = (text, x, y, z, ry, w = 2, h = 0.5, opts = {}) => {
  const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshStandardMaterial({ map: signTexture(text, { w: 512, h: Math.round(512 * h / w), font: `bold ${Math.round(512 * h / w * 0.42)}px "Arial Narrow", Arial`, ...opts }), roughness: 0.6 }));
  m.position.set(x, y, z); m.rotation.y = ry; scene.add(m); return m;
};
const posterMats = {};
P.poster = (kind, x, y, z, ry, s = 0.5) => {
  const mat = posterMats[kind] || (posterMats[kind] = new THREE.MeshStandardMaterial({ map: posterTexture(kind), roughness: 0.85 }));
  B.mesh(new THREE.PlaneGeometry(s, s * 1.4), mat, x, y, z, ry, 0, (rng() - 0.5) * 0.08, 1, false);
};
P.decal = (tex, x, y, z, ry, w, h) => { const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshStandardMaterial({ map: tex, transparent: true, depthWrite: false, roughness: 0.9, polygonOffset: true, polygonOffsetFactor: -2 })); m.position.set(x, y, z); m.rotation.y = ry; scene.add(m); return m; };
P.graffiti = (lines, x, y, z, ry, color) => P.decal(graffitiTexture(lines, color), x, y, z, ry, 2, 1);
P.tally = (x, y, z, ry, n) => P.decal(tallyTexture(n), x, y, z, ry, 0.6, 0.6);
P.puddle = (x, y, z, w, d) => B.box(x - w / 2, y, z - d / 2, x + w / 2, y + 0.005, z + d / 2, M.water, { col: false, cast: false });
P.pipe = (x0, y, z0, x1, z1, r = 0.12, mat) => { const len = Math.hypot(x1 - x0, z1 - z0); B.mesh(new THREE.CylinderGeometry(r, r, len, 10), mat || M.metal, (x0 + x1) / 2, y, (z0 + z1) / 2, Math.atan2(x1 - x0, z1 - z0), Math.PI / 2, 0, 1, true); };
P.vpipe = (x, y0, y1, z, r = 0.1, mat) => B.cyl(x, (y0 + y1) / 2, z, r, y1 - y0, mat || M.metal, 8);
P.tv = (x, y, z, r) => { const o = O(x, y, z, r); lbox(o, -0.6, 0, 0, 0.6, 0.7, 0.12, M.black); lbox(o, -0.55, 0.05, 0.12, 0.55, 0.65, 0.125, M.screen, false, false); lbox(o, -0.1, 0.2, -0.4, 0.1, 0.4, 0, M.metal); };
P.payphone = (x, y, z, r) => { const o = O(x, y, z, r); lbox(o, -0.2, 1.0, 0, 0.2, 1.7, 0.18, M.steel); lbox(o, -0.12, 1.25, 0.18, 0.12, 1.5, 0.2, M.black); lbox(o, 0.12, 1.3, 0.18, 0.2, 1.55, 0.28, M.black); };
P.vending = (x, y, z, r) => { const o = O(x, y, z, r); lbox(o, -0.5, 0, -0.4, 0.5, 1.9, 0.4, M.metalRed, {}); lbox(o, -0.4, 0.6, 0.4, 0.2, 1.75, 0.42, M.lampCold, false, false); };
P.counter = (x0, z0, x1, z1, y = 0, top) => { B.box(x0, y, z0, x1, y + 0.88, z1, M.steel, { col: { vault: true } }); B.box(x0 - 0.02, y + 0.88, z0 - 0.02, x1 + 0.02, y + 0.92, z1 + 0.02, top || M.steel, { col: false }); };
P.stove = (x, y, z) => { B.box(x - 0.6, y, z - 0.4, x + 0.6, y + 0.9, z + 0.4, M.steel, {}); for (const dx of [-0.3, 0.3]) for (const dz of [-0.18, 0.18]) B.cyl(x + dx, y + 0.92, z + dz, 0.13, 0.03, M.black, 12); B.cyl(x - 0.3, y + 1.05, z - 0.18, 0.2, 0.28, M.steel, 14); };
P.hood = (x0, z0, x1, z1, y) => { B.box(x0, y, z0, x1, y + 0.6, z1, M.steel, { col: false }); };
P.sink = (x, y, z, r) => { const o = O(x, y, z, r); lbox(o, -0.3, 0.75, 0, 0.3, 0.9, 0.45, M.porcelain); lcyl(o, 0, 0.4, 0.2, 0.06, 0.75, M.porcelain, 8); lcyl(o, 0, 1.0, 0.05, 0.015, 0.2, M.steel, 6); lbox(o, -0.25, 1.15, -0.01, 0.25, 1.75, 0.0, M.glass); };
P.medbed = (x, y, z, r) => {
  const o = O(x, y, z, r);
  lbox(o, -0.48, 0.55, -1, 0.48, 0.62, 1, M.steel); lbox(o, -0.45, 0.62, -0.97, 0.45, 0.75, 0.97, M.linen); lbox(o, -0.3, 0.75, -0.95, 0.3, 0.85, -0.65, M.linen);
  for (const [lx, lz] of [[-0.44, -0.95], [0.44, -0.95], [-0.44, 0.95], [0.44, 0.95]]) lcyl(o, lx, 0.27, lz, 0.025, 0.55, M.steel, 6);
  lbox(o, -0.5, 0.55, -1.02, 0.5, 1.1, -0.98, M.steel); lcyl(o, 0.6, 0.9, -0.9, 0.015, 1.8, M.steel, 6); lbox(o, 0.55, 1.6, -0.95, 0.65, 1.8, -0.85, M.glass);
  lbox(o, -0.5, 0, -1, 0.5, 0.75, 1, null, {});
};
P.curtain = (x0, z0, x1, z1, y = 0) => B.box(x0, y + 0.3, z0, x1, y + 2.2, z1, M.blanket, { col: false });
P.weights = (x, y, z, r) => {
  const o = O(x, y, z, r);
  lbox(o, -0.22, 0.38, -0.8, 0.22, 0.48, 0.5, M.rubber); lbox(o, -0.05, 0, -0.7, 0.05, 0.38, 0.4, M.steel);
  for (const lx of [-0.5, 0.5]) lbox(o, lx - 0.03, 0, -0.85, lx + 0.03, 1.2, -0.75, M.steel);
  const [bx, bz] = rr(o, 0, -0.8); B.mesh(new THREE.CylinderGeometry(0.02, 0.02, 1.8, 6), M.steel, bx, o.y + 1.15, bz, o.r, 0, Math.PI / 2);
  for (const s of [-0.75, 0.75]) { const [px, pz] = rr(o, s, -0.8); B.mesh(new THREE.CylinderGeometry(0.22, 0.22, 0.06, 16), M.rubber, px, o.y + 1.15, pz, o.r, 0, Math.PI / 2); }
  lbox(o, -0.6, 0, -0.9, 0.6, 0.48, 0.5, null, { vault: true });
};
P.heavyBag = (x, y, z) => { B.cyl(x, y + 2.6, z, 0.01, 1, M.black, 4); B.cyl(x, y + 1.55, z, 0.2, 1.1, M.redPaint, 14); B.box(x - 0.2, y + 1, z - 0.2, x + 0.2, y + 2.1, z + 0.2, null, {}); };
P.rack = (x, y, z, r) => { const o = O(x, y, z, r); lbox(o, -0.9, 0, -0.2, 0.9, 0.06, 0.2, M.steel); lbox(o, -0.9, 0.5, -0.2, 0.9, 0.55, 0.2, M.steel); for (const lx of [-0.88, 0.88]) lbox(o, lx - 0.02, 0, -0.2, lx + 0.02, 0.9, 0.2, M.steel); for (let i = 0; i < 8; i++) { const [px, pz] = rr(o, -0.75 + i * 0.21, 0); B.mesh(new THREE.CylinderGeometry(0.07, 0.07, 0.3, 8), M.black, px, o.y + 0.66, pz, o.r, 0, Math.PI / 2); } lbox(o, -0.9, 0, -0.2, 0.9, 0.9, 0.2, null, { vault: true }); };
P.hoop = (x, z, r) => { const o = O(x, 0, z, r); lcyl(o, 0, 1.6, 0, 0.08, 3.2, M.metal, 8); lbox(o, -0.04, 3.0, 0, 0.04, 3.1, 0.9, M.metal); lbox(o, -0.9, 2.9, 0.9, 0.9, 3.95, 0.95, M.white); { const [hx, hz] = rr(o, 0, 1.2); B.mesh(new THREE.TorusGeometry(0.23, 0.015, 6, 16), M.metalRed, hx, 3.05, hz, 0, Math.PI / 2); } lbox(o, -0.1, 0, -0.1, 0.1, 3.2, 0.1, null, {}); };
P.bleachers = (x0, z0, x1, z1, rows = 5, faceNegX = false) => {
  for (let i = 0; i < rows; i++) {
    const d = (x1 - x0) / rows, a = faceNegX ? x0 + i * d : x1 - (i + 1) * d;
    B.box(a, 0, z0, a + d, 0.45 * (i + 1), z1, M.metalLight, { col: { climb: true } });
    B.box(a, 0.45 * (i + 1), z0, a + d, 0.45 * (i + 1) + 0.04, z1, M.wood, { col: false });
    for (let z = z0 + 0.5; z < z1 - 0.3; z += 0.8) B.spot('sit', a + d / 2, 0.45 * (i + 1) - 0.45, z, faceNegX ? -Math.PI / 2 : Math.PI / 2, 'Yard');
  }
};
P.picnic = (x, z, r = 0, y = 0) => {
  const o = O(x, y, z, r);
  lbox(o, -1, 0.74, -0.4, 1, 0.8, 0.4, M.wood); for (const s of [-1, 1]) { lbox(o, -1, 0.42, s * 0.65 - 0.15, 1, 0.47, s * 0.65 + 0.15, M.wood); for (const lx of [-0.8, 0.8]) lbox(o, lx - 0.04, 0, s * 0.3 - 0.04, lx + 0.04, 0.74, s * 0.3 + 0.04, M.steel); }
  lbox(o, -1, 0, -0.8, 1, 0.8, 0.8, null, { vault: true });
  for (const s of [-1, 1]) for (const t of [-0.5, 0.5]) { const [sx, sz] = rr(o, t, s * 0.65); B.spot('sit', sx, y, sz, o.r + (s > 0 ? Math.PI : 0), 'Yard', { table: [x, z] }); }
};
P.dumpster = (x, y, z, r) => { const o = O(x, y, z, r); lbox(o, -1, 0.15, -0.8, 1, 1.55, 0.8, M.bluePaint, { climb: true }); lbox(o, -1.05, 1.5, -0.85, 1.05, 1.6, 0.85, M.black); };
P.car = (x, z, r, color) => {
  const o = O(x, terr(x, z), z, r), mat = new THREE.MeshPhysicalMaterial({ color, metalness: 0.6, roughness: 0.3, clearcoat: 1, clearcoatRoughness: 0.15 });
  lbox(o, -0.9, 0.35, -2.2, 0.9, 1.0, 2.2, mat, { vault: true }); lbox(o, -0.82, 1.0, -1.1, 0.82, 1.45, 0.9, M.glass); lbox(o, -0.8, 1.45, -1.0, 0.8, 1.5, 0.8, mat);
  for (const [lx, lz] of [[-0.85, -1.4], [0.85, -1.4], [-0.85, 1.4], [0.85, 1.4]]) { const [wx, wz] = rr(o, lx, lz); B.mesh(new THREE.CylinderGeometry(0.34, 0.34, 0.22, 14), M.rubber, wx, o.y + 0.34, wz, o.r, 0, Math.PI / 2); }
  lbox(o, -0.7, 0.7, 2.2, -0.4, 0.85, 2.22, M.lampOn, false, false); lbox(o, 0.4, 0.7, 2.2, 0.7, 0.85, 2.22, M.lampOn, false, false);
  lbox(o, -0.7, 0.7, -2.22, -0.4, 0.85, -2.2, M.lampRed, false, false); lbox(o, 0.4, 0.7, -2.22, 0.7, 0.85, -2.2, M.lampRed, false, false);
};
let terr = () => 0; export function setTerrainFn(f) { terr = f; }
P.cctv = (x, y, z, ry) => { B.box(x - 0.08, y - 0.08, z - 0.08, x + 0.08, y + 0.08, z + 0.08, M.white, { col: false }); B.mesh(new THREE.BoxGeometry(0.16, 0.16, 0.38), M.white, x + Math.sin(ry) * 0.2, y - 0.1, z + Math.cos(ry) * 0.2, ry, 0.3); B.mesh(new THREE.SphereGeometry(0.03, 6, 4), M.lampRed, x + Math.sin(ry) * 0.4, y - 0.14, z + Math.cos(ry) * 0.4, 0, 0, 0, 1, false); };
P.razorCoil = (x0, z0, x1, z1, y) => { const len = Math.hypot(x1 - x0, z1 - z0), n = Math.floor(len / 0.5), a = Math.atan2(x1 - x0, z1 - z0); for (let i = 0; i < n; i++) { const t = (i + 0.5) / n; B.mesh(new THREE.TorusGeometry(0.4, 0.012, 3, 10), M.razor, x0 + (x1 - x0) * t, y + 0.38, z0 + (z1 - z0) * t, a + (i % 2) * 0.3, 0, 0.3, 1, false); } };
P.fence = (x0, z0, x1, z1, h = 4, y = 0, razor = true, gaps = []) => {
  const len = Math.hypot(x1 - x0, z1 - z0), a = Math.atan2(x1 - x0, z1 - z0), ux = (x1 - x0) / len, uz = (z1 - z0) / len;
  const segs = []; let cur = 0; for (const g of [...gaps].sort((p, q) => p[0] - q[0])) { segs.push([cur, g[0]]); cur = g[1]; } segs.push([cur, len]);
  for (const [s0, s1] of segs) {
    if (s1 - s0 < 0.1) continue;
    const mx = x0 + ux * (s0 + s1) / 2, mz = z0 + uz * (s0 + s1) / 2, yy = y;
    B.mesh(new THREE.PlaneGeometry(s1 - s0, h), M.chainlink, mx, yy + h / 2, mz, a + Math.PI / 2, 0, 0, 1, false);
    for (let t = s0; t <= s1 + 0.01; t += 3) B.cyl(x0 + ux * t, yy + h / 2 + 0.3, z0 + uz * t, 0.05, h + 0.6, M.steel, 6);
    B.mesh(new THREE.CylinderGeometry(0.03, 0.03, s1 - s0, 5), M.steel, mx, yy + h, mz, a, Math.PI / 2);
    if (razor) P.razorCoil(x0 + ux * s0, z0 + uz * s0, x0 + ux * s1, z0 + uz * s1, yy + h);
    const ax = x0 + ux * s0, az = z0 + uz * s0, bx = x0 + ux * s1, bz = z0 + uz * s1;
    B.box(Math.min(ax, bx) - 0.06, yy - 2, Math.min(az, bz) - 0.06, Math.max(ax, bx) + 0.06, yy + h + (razor ? 0.8 : 0), Math.max(az, bz) + 0.06, null, { col: { seeThrough: true, fence: true } });
  }
};
P.tree = null; // trees are instanced in world.js
