// Navigation graph: auto-linked waypoints with line-of-sight, A* pathfinding.
import { colliders, raycast, query } from './physics.js';

let nodes = [];
const inside = (x, y, z) => colliders.some(c => c.enabled && c.solid && !c.door && x > c.min[0] - 0.25 && x < c.max[0] + 0.25 && z > c.min[2] - 0.25 && z < c.max[2] + 0.25 && y + 0.5 > c.min[1] && y + 0.3 < c.max[1]);
const blockFilter = c => !c.door && !c.razor;
function clear(a, b) {
  for (const h of [0.5, 1.4]) {
    const o = { x: a.x, y: a.y + h, z: a.z }, d = { x: b.x - a.x, y: 0, z: b.z - a.z }, L = Math.hypot(d.x, d.z);
    d.x /= L; d.z /= L;
    // swept width check: three parallel rays
    for (const off of [-0.3, 0, 0.3]) {
      const oo = { x: o.x - d.z * off, y: o.y, z: o.z + d.x * off };
      const hit = raycast(oo, d, L, blockFilter); if (hit && hit.t < L - 0.05) return false;
    }
  }
  return true;
}
export function buildNav(list) {
  nodes = list.filter(n => n.tag === 'door' || n.tag === 'cell' || n.tag === 'cellout' || n.tag === 'stair' || !inside(n.x, n.y, n.z));
  const idMap = new Map(); nodes.forEach((n, i) => { idMap.set(n.id, i); });
  nodes.forEach(n => { n.links = n.links.map(l => idMap.get(l)).filter(l => l !== undefined); });
  nodes.forEach((n, i) => { n.id = i; });
  // spatial bucket
  const B = new Map(), K = 16, key = (x, z) => `${Math.floor(x / K)},${Math.floor(z / K)}`;
  nodes.forEach(n => { const k = key(n.x, n.z); (B.get(k) || B.set(k, []).get(k)).push(n); });
  for (const a of nodes) {
    if (a.tag === 'cell') continue;
    const ix = Math.floor(a.x / K), iz = Math.floor(a.z / K);
    for (let i = ix - 1; i <= ix + 1; i++) for (let j = iz - 1; j <= iz + 1; j++) for (const b of (B.get(`${i},${j}`) || [])) {
      if (b.id <= a.id || b.tag === 'cell' || Math.abs(a.y - b.y) > 0.3) continue;
      const d = Math.hypot(a.x - b.x, a.z - b.z); if (d > 14.5 || d < 0.3) continue;
      if (a.links.includes(b.id)) continue;
      if (clear(a, b)) { a.links.push(b.id); b.links.push(a.id); }
    }
  }
  return nodes;
}
export function nearestNode(x, y, z, needLOS = true) {
  let best = null, bd = 1e9;
  for (const n of nodes) {
    if (Math.abs(n.y - y) > 1.2) continue;
    const d = (n.x - x) ** 2 + (n.z - z) ** 2; if (d >= bd || d > 900) continue;
    if (n.tag === 'cell' && d > 9) continue;
    if (needLOS && d > 1 && !clear({ x, y, z }, n)) continue;
    bd = d; best = n;
  }
  return best;
}
export function findPath(sx, sy, sz, tx, ty, tz, opts = {}) {
  const s = nearestNode(sx, sy, sz), t = nearestNode(tx, ty, tz);
  if (!s || !t) return null;
  if (s === t) return [{ x: tx, y: ty, z: tz }];
  const open = [s.id], g = new Map([[s.id, 0]]), f = new Map([[s.id, h(s, t)]]), came = new Map(), closed = new Set();
  let iter = 0;
  while (open.length && iter++ < 4000) {
    let bi = 0; for (let i = 1; i < open.length; i++) if (f.get(open[i]) < f.get(open[bi])) bi = i;
    const cur = open.splice(bi, 1)[0];
    if (cur === t.id) {
      const path = [{ x: tx, y: ty, z: tz }]; let c = cur;
      while (c !== undefined) { const n = nodes[c]; path.unshift({ x: n.x, y: n.y, z: n.z, door: n.door, node: n }); c = came.get(c); }
      return path;
    }
    closed.add(cur);
    const cn = nodes[cur];
    for (const l of cn.links) {
      if (closed.has(l)) continue; const n = nodes[l];
      if (n.door && cn.door === n.door && n.door.locked && !opts.keys) continue;
      if (opts.avoidCells && n.tag === 'cell' && n !== t) continue;
      const ng = g.get(cur) + Math.hypot(n.x - cn.x, n.y - cn.y, n.z - cn.z);
      if (ng < (g.get(l) ?? 1e9)) { came.set(l, cur); g.set(l, ng); f.set(l, ng + h(n, t)); if (!open.includes(l)) open.push(l); }
    }
  }
  return null;
}
const h = (a, b) => Math.hypot(a.x - b.x, a.y - b.y, a.z - b.z);
export function randomNodeNear(x, z, r, y = 0) { const c = nodes.filter(n => Math.abs(n.y - y) < 0.5 && n.tag !== 'cell' && (n.x - x) ** 2 + (n.z - z) ** 2 < r * r && n.links.length); return c.length ? c[Math.floor(Math.random() * c.length)] : null; }
export const navNodes = () => nodes;
