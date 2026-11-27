// Lightweight collision world: static AABBs in a spatial hash, plus terrain height and holes.
export const CELL = 8;
export const colliders = [];
const grid = new Map();
const key = (i, j) => i * 73856093 ^ j * 19349663;
let stamp = 0;

export function addCollider(min, max, opts = {}) {
  const c = { min: [...min], max: [...max], enabled: true, solid: true, _s: 0, ...opts };
  colliders.push(c); insert(c); return c;
}
function insert(c) {
  for (let i = Math.floor(c.min[0] / CELL); i <= Math.floor(c.max[0] / CELL); i++)
    for (let j = Math.floor(c.min[2] / CELL); j <= Math.floor(c.max[2] / CELL); j++) {
      const k = key(i, j); let l = grid.get(k); if (!l) grid.set(k, l = []); l.push(c);
    }
}
export function moveCollider(c, min, max) {
  for (const l of grid.values()) { const i = l.indexOf(c); if (i >= 0) l.splice(i, 1); }
  c.min = [...min]; c.max = [...max]; insert(c);
}
export function query(x0, z0, x1, z1, out = []) {
  out.length = 0; stamp++;
  for (let i = Math.floor(x0 / CELL); i <= Math.floor(x1 / CELL); i++)
    for (let j = Math.floor(z0 / CELL); j <= Math.floor(z1 / CELL); j++) {
      const l = grid.get(key(i, j)); if (!l) continue;
      for (const c of l) if (c._s !== stamp && c.enabled) { c._s = stamp; out.push(c); }
    }
  return out;
}

// Terrain: flat inside the compound, rolling outside, a river channel to the south.
export const holes = []; // {x0,z0,x1,z1} where terrain is absent (shafts)
export const RIVER_Z = 178;
export function terrainHeight(x, z) {
  const inside = Math.abs(x) < 122 && Math.abs(z) < 102;
  if (inside) return 0;
  const dx = Math.max(0, Math.abs(x) - 122), dz = Math.max(0, Math.abs(z) - 102);
  const d = Math.min(Math.hypot(dx, dz), 40) / 40;
  let h = (Math.sin(x * 0.031) * Math.cos(z * 0.027) * 2.2 + Math.sin(x * 0.011 + 1.3) * 3 + Math.cos(z * 0.017) * 1.5) * d;
  const rd = Math.abs(z - RIVER_Z); // river channel
  if (rd < 22) h = h * (rd / 22) - (1 - rd / 22) * 3.2;
  if (Math.abs(x - 4) < 7 && z < -102) h *= 0.15; // road bed north
  return h;
}
export function inHole(x, z) { for (const h of holes) if (x > h.x0 && x < h.x1 && z > h.z0 && z < h.z1) return true; return false; }

const tmp = [];
// Highest walkable surface below yTop under a circle at (x,z).
export function groundAt(x, z, yTop, r = 0.3) {
  let g = inHole(x, z) ? -100 : terrainHeight(x, z);
  if (g > yTop + 0.01) g = -100;
  query(x - r, z - r, x + r, z + r, tmp);
  for (const c of tmp) {
    if (!c.solid || c.noFloor) continue;
    if (x + r * 0.7 < c.min[0] || x - r * 0.7 > c.max[0] || z + r * 0.7 < c.min[2] || z - r * 0.7 > c.max[2]) continue;
    if (c.max[1] <= yTop + 0.01 && c.max[1] > g) g = c.max[1];
  }
  return g;
}
// Lowest solid underside above y (ceiling) at x,z
export function ceilingAt(x, z, y, r = 0.3) {
  let ce = 1e9; query(x - r, z - r, x + r, z + r, tmp);
  for (const c of tmp) {
    if (!c.solid) continue;
    if (x + r < c.min[0] || x - r > c.max[0] || z + r < c.min[2] || z - r > c.max[2]) continue;
    if (c.min[1] >= y && c.min[1] < ce) ce = c.min[1];
  }
  return ce;
}

// Push a vertical cylinder out of colliders. Returns list of hit colliders.
const hits = [];
export function resolveCylinder(p, r, feet, head, step = 0.45) {
  hits.length = 0;
  query(p.x - r - 0.1, p.z - r - 0.1, p.x + r + 0.1, p.z + r + 0.1, tmp);
  for (let pass = 0; pass < 2; pass++) for (const c of tmp) {
    if (!c.solid) continue;
    if (c.max[1] <= feet + step || c.min[1] >= head) continue;
    const cx = Math.max(c.min[0], Math.min(p.x, c.max[0])), cz = Math.max(c.min[2], Math.min(p.z, c.max[2]));
    let dx = p.x - cx, dz = p.z - cz; const d2 = dx * dx + dz * dz;
    if (d2 >= r * r) continue;
    if (d2 > 1e-8) { const d = Math.sqrt(d2), push = r - d; p.x += dx / d * push; p.z += dz / d * push; }
    else { // centre inside box: push along smallest axis
      const o = [p.x - c.min[0] + r, c.max[0] - p.x + r, p.z - c.min[2] + r, c.max[2] - p.z + r], m = Math.min(...o);
      if (m === o[0]) p.x = c.min[0] - r; else if (m === o[1]) p.x = c.max[0] + r; else if (m === o[2]) p.z = c.min[2] - r; else p.z = c.max[2] + r;
    }
    if (!hits.includes(c)) hits.push(c);
  }
  return hits;
}

// Ray vs AABBs. Returns {t, c, n} or null.
export function raycast(o, d, maxT, filter) {
  const ex = o.x + d.x * maxT, ez = o.z + d.z * maxT;
  query(Math.min(o.x, ex) - 0.1, Math.min(o.z, ez) - 0.1, Math.max(o.x, ex) + 0.1, Math.max(o.z, ez) + 0.1, tmp);
  let best = null;
  const O = [o.x, o.y, o.z], D = [d.x, d.y, d.z];
  for (const c of tmp) {
    if (!c.solid || (filter && !filter(c))) continue;
    let t0 = 0, t1 = maxT, ax = -1;
    let ok = true;
    for (let a = 0; a < 3; a++) {
      if (Math.abs(D[a]) < 1e-9) { if (O[a] < c.min[a] || O[a] > c.max[a]) { ok = false; break; } continue; }
      let ta = (c.min[a] - O[a]) / D[a], tb = (c.max[a] - O[a]) / D[a];
      if (ta > tb) [ta, tb] = [tb, ta];
      if (ta > t0) { t0 = ta; ax = a; }
      if (tb < t1) t1 = tb;
      if (t0 > t1) { ok = false; break; }
    }
    if (ok && (!best || t0 < best.t)) best = { t: t0, c, axis: ax };
  }
  return best;
}
export function lineOfSight(a, b, filter) {
  const d = { x: b.x - a.x, y: b.y - a.y, z: b.z - a.z }, L = Math.hypot(d.x, d.y, d.z);
  if (L < 1e-4) return true; d.x /= L; d.y /= L; d.z /= L;
  const h = raycast(a, d, L, filter || (c => !c.seeThrough));
  return !h || h.t > L - 0.05;
}
