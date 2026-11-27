// Geometry batching + primitive helpers shared by the world builder.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { addCollider } from './physics.js';

const CHUNK = 40;
export class Builder {
  constructor(M) { this.M = M; this.batches = new Map(); this.navNodes = []; this.spots = []; this.lights = []; this.zones = []; this.interact = []; this.doors = []; this.footprints = []; this.labels = []; }

  geo(g, mat, cast = true) {
    for (const k of Object.keys(g.attributes)) if (!['position', 'normal', 'uv'].includes(k)) g.deleteAttribute(k);
    if (!g.attributes.uv) g.setAttribute('uv', new THREE.Float32BufferAttribute(new Float32Array(g.attributes.position.count * 2), 2));
    if (!g.index) g.setIndex([...Array(g.attributes.position.count).keys()]);
    g.computeBoundingBox(); const c = g.boundingBox.getCenter(new THREE.Vector3());
    const k = `${mat.uuid}|${Math.floor(c.x / CHUNK)}|${Math.floor(c.z / CHUNK)}|${Math.floor(c.y / 6)}|${cast}`;
    let b = this.batches.get(k); if (!b) this.batches.set(k, b = { mat, cast, list: [] }); b.list.push(g);
  }
  // Axis-aligned box with world-space UVs (1 unit = 1 m). opts: col (collider opts or false), vBase, cast
  box(x0, y0, z0, x1, y1, z1, mat, opts = {}) {
    if (x1 < x0) [x0, x1] = [x1, x0]; if (y1 < y0) [y0, y1] = [y1, y0]; if (z1 < z0) [z0, z1] = [z1, z0];
    if (mat) {
      const g = new THREE.BoxGeometry(x1 - x0, y1 - y0, z1 - z0); g.translate((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2);
      const p = g.attributes.position, n = g.attributes.normal, uv = g.attributes.uv, vb = opts.vBase || 0;
      for (let i = 0; i < p.count; i++) {
        const nx = n.getX(i), ny = n.getY(i), x = p.getX(i), y = p.getY(i) - vb, z = p.getZ(i);
        if (Math.abs(nx) > 0.5) uv.setXY(i, z * nx, y); else if (Math.abs(ny) > 0.5) uv.setXY(i, x, z); else uv.setXY(i, -x * n.getZ(i), y);
      }
      this.geo(g, mat, opts.cast !== false);
    }
    if (opts.col !== false) return addCollider([x0, y0, z0], [x1, y1, z1], typeof opts.col === 'object' ? opts.col : {});
  }
  // Generic transformed mesh into batch
  mesh(g, mat, x, y, z, ry = 0, rx = 0, rz = 0, s = 1, cast = true) {
    const m = new THREE.Matrix4().compose(new THREE.Vector3(x, y, z), new THREE.Quaternion().setFromEuler(new THREE.Euler(rx, ry, rz)), new THREE.Vector3(s, s, s));
    g.applyMatrix4(m); this.geo(g, mat, cast);
  }
  cyl(x, y, z, r, h, mat, seg = 10, ry = 0, rx = 0, rz = 0, r2 = r) { this.mesh(new THREE.CylinderGeometry(r2, r, h, seg), mat, x, y, z, ry, rx, rz); }
  // Wall running along X at fixed z (thickness t centered at z). mats [negZ side, posZ side]. openings [{a,b,bottom,top,kind}]
  wallX(z, x0, x1, y0, y1, t, mats, openings = [], colOpts = {}) { this._wall(0, z, x0, x1, y0, y1, t, mats, openings, colOpts); }
  wallZ(x, z0, z1, y0, y1, t, mats, openings = [], colOpts = {}) { this._wall(1, x, z0, z1, y0, y1, t, mats, openings, colOpts); }
  _wall(axis, f, a0, a1, y0, y1, t, mats, ops, colOpts) {
    if (!Array.isArray(mats)) mats = [mats, mats];
    const seg = (a, b, ya, yb) => {
      if (b - a < 0.01 || yb - ya < 0.01) return;
      for (let s = 0; s < 2; s++) {
        const f0 = s === 0 ? f - t / 2 : f, f1 = s === 0 ? f : f + t / 2;
        if (axis === 0) this.box(a, ya, f0, b, yb, f1, mats[s], { col: false }); else this.box(f0, ya, a, f1, yb, b, mats[s], { col: false });
      }
      if (axis === 0) addCollider([a, ya, f - t / 2], [b, yb, f + t / 2], colOpts); else addCollider([f - t / 2, ya, a], [f + t / 2, yb, b], colOpts);
    };
    ops = [...ops].sort((p, q) => p.a - q.a); let cur = a0;
    for (const o of ops) {
      seg(cur, o.a, y0, y1);
      seg(o.a, o.b, y0, o.bottom ?? y0); // sill
      seg(o.a, o.b, o.top ?? y1, y1);     // lintel
      if (o.kind === 'window') {
        const g = axis === 0 ? [o.a, (o.bottom), f - 0.02, o.b, o.top, f + 0.02] : [f - 0.02, o.bottom, o.a, f + 0.02, o.top, o.b];
        this.box(...g, this.M.glassWire, { col: { seeThrough: true }, cast: false });
        for (let i = o.a + 0.15; i < o.b; i += 0.18) axis === 0 ? this.box(i - 0.015, o.bottom, f - 0.08, i + 0.015, o.top, f - 0.05, this.M.bars, { col: false }) : this.box(f + 0.05, o.bottom, i - 0.015, f + 0.08, o.top, i + 0.015, this.M.bars, { col: false });
        axis === 0 ? this.box(o.a - 0.05, o.bottom - 0.06, f - 0.2, o.b + 0.05, o.bottom, f + 0.2, this.M.concrete, { col: false }) : this.box(f - 0.2, o.bottom - 0.06, o.a - 0.05, f + 0.2, o.bottom, o.b + 0.05, this.M.concrete, { col: false });
      }
      cur = o.b;
    }
    seg(cur, a1, y0, y1);
  }
  nav(x, y, z, tag) { const n = { id: this.navNodes.length, x, y, z, tag, links: [] }; this.navNodes.push(n); return n; }
  spot(type, x, y, z, rot = 0, zone = '', extra = {}) { const s = { type, x, y, z, rot, zone, taken: null, ...extra }; this.spots.push(s); return s; }
  light(x, y, z, color = 0xfff0d8, intensity = 6, range = 14, kind = 'indoor') { const l = { x, y, z, color, intensity, range, kind }; this.lights.push(l); return l; }
  zone(name, x0, z0, x1, z1, opts = {}) { const zn = { name, x0, z0, x1, z1, y0: opts.y0 ?? -1, y1: opts.y1 ?? 20, ...opts }; this.zones.push(zn); return zn; }
  act(o) { this.interact.push({ r: 1.6, enabled: true, ...o }); return o; }
  finish(scene) {
    let draws = 0;
    for (const b of this.batches.values()) {
      const g = mergeGeometries(b.list, false); if (!g) continue;
      const m = new THREE.Mesh(g, b.mat); m.castShadow = b.cast; m.receiveShadow = true; m.matrixAutoUpdate = false; m.updateMatrix(); scene.add(m); draws++;
      b.list.forEach(x => x.dispose());
    }
    this.batches.clear(); return draws;
  }
}
