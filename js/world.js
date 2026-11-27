// Ashgrove State Penitentiary: the whole compound, its tunnels and the land around it.
import * as THREE from 'three';
import { Builder } from './builder.js';
import { P, initProps, lbox, setTerrainFn } from './props.js';
import { addCollider, holes, terrainHeight, RIVER_Z } from './physics.js';
import { rng, setSeed, signTexture } from './textures.js';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';

export const WALL = { x: 110, z: 90, h: 7 };
export const FENCE = { x: 118, z: 98 };
export const PLAYER_CELL = { name: 'A-105', x: -100, z: -42.5, bedX: -100.9, bedZ: -42.5 };

let B, M, scene;
const cellDoorGeo = {};

// ---------------------------------------------------------------- doors
function makeDoor(x, y, z, axis, width, height, kind, opts = {}) {
  // axis 'x': panel spans along x (wall runs along x). kind: swing|slide|bars|gate
  const mat = opts.mat || (kind === 'bars' || kind === 'gate' ? M.bars : M.metal);
  let geo;
  if (kind === 'bars' || kind === 'gate') {
    const k = `${width}|${height}|${kind}`;
    geo = cellDoorGeo[k];
    if (!geo) {
      const parts = [];
      const add = (g, px, py) => { g.translate(px, py, 0); parts.push(g); };
      for (let t = 0.06; t < width - 0.03; t += kind === 'gate' ? 0.2 : 0.13) add(new THREE.CylinderGeometry(0.016, 0.016, height, 6), t, height / 2);
      for (const hy of [0.05, height * 0.45, height - 0.05]) add(new THREE.BoxGeometry(width, 0.06, 0.05), width / 2, hy);
      add(new THREE.BoxGeometry(0.06, height, 0.06), 0.03, height / 2); add(new THREE.BoxGeometry(0.06, height, 0.06), width - 0.03, height / 2);
      if (kind === 'bars') add(new THREE.BoxGeometry(0.4, 0.25, 0.08), 0.35, height * 0.45);
      const merged = mergeAll(parts); cellDoorGeo[k] = geo = merged;
    }
  } else {
    geo = new THREE.BoxGeometry(width, height, 0.07); geo.translate(width / 2, height / 2, 0);
  }
  const pivot = new THREE.Group(), mesh = new THREE.Mesh(geo, mat);
  mesh.castShadow = true; mesh.receiveShadow = true; pivot.add(mesh);
  if (kind === 'swing') { // handle + window
    const h = new THREE.Mesh(new THREE.BoxGeometry(0.12, 0.03, 0.1), M.steel); h.position.set(width - 0.12, 1.0, 0); mesh.add(h);
    if (opts.window) { const w = new THREE.Mesh(new THREE.PlaneGeometry(0.3, 0.5), M.glassWire); w.position.set(width / 2, 1.5, 0.04); mesh.add(w); }
  }
  const x0 = axis === 'x' ? x - width / 2 : x, z0 = axis === 'x' ? z : z - width / 2;
  pivot.position.set(x0, y, z0); if (axis === 'z') pivot.rotation.y = -Math.PI / 2;
  scene.add(pivot);
  const t = 0.12, col = addCollider(axis === 'x' ? [x - width / 2, y, z - t] : [x - t, y, z - width / 2], axis === 'x' ? [x + width / 2, y + height, z + t] : [x + t, y + height, z + width / 2], { seeThrough: kind !== 'swing', door: true });
  const d = { x, y, z, axis, width, height, kind, pivot, mesh, col, open: false, t: 0, locked: false, ...opts };
  d.nodes = [];
  if (!opts.noNav) for (const s of [-1, 1]) d.nodes.push(B.nav(axis === 'x' ? x : x + s * 1.1, y, axis === 'x' ? z + s * 1.1 : z, 'door'));
  if (d.nodes.length) { d.nodes[0].links.push(d.nodes[1].id); d.nodes[1].links.push(d.nodes[0].id); d.nodes[0].door = d.nodes[1].door = d; }
  B.doors.push(d); return d;
}
function mergeAll(parts) { return mergeGeometries(parts); }

// ---------------------------------------------------------------- building shell
function shell(x0, z0, x1, z1, h, ext, int, floorMat, ops = {}, opt = {}) {
  const t = 0.5, y = opt.y || 0;
  if (floorMat) B.box(x0, y - 0.3, z0, x1, y + 0.02, z1, floorMat, { col: opt.floorCol ? {} : false, cast: false });
  B.wallX(z0, x0 - t / 2, x1 + t / 2, y, y + h, t, [ext, int], ops.n || []);
  B.wallX(z1, x0 - t / 2, x1 + t / 2, y, y + h, t, [int, ext], ops.s || []);
  B.wallZ(x0, z0 + t / 2, z1 - t / 2, y, y + h, t, [ext, int], ops.w || []);
  B.wallZ(x1, z0 + t / 2, z1 - t / 2, y, y + h, t, [int, ext], ops.e || []);
  if (opt.roof !== false) {
    B.box(x0 + t / 2, y + h - 0.1, z0 + t / 2, x1 - t / 2, y + h, z1 - t / 2, opt.ceil || M.white, { col: false, cast: false });
    B.box(x0 - t / 2, y + h, z0 - t / 2, x1 + t / 2, y + h + 0.4, z1 + t / 2, M.roof, { col: { roof: true } });
    const ph = y + h + 0.4; // parapet
    B.box(x0 - t / 2, ph, z0 - t / 2, x1 + t / 2, ph + 0.7, z0 + 0.05, ext, { col: { vault: true } });
    B.box(x0 - t / 2, ph, z1 - 0.05, x1 + t / 2, ph + 0.7, z1 + t / 2, ext, { col: { vault: true } });
    B.box(x0 - t / 2, ph, z0, x0 + 0.05, ph + 0.7, z1, ext, { col: { vault: true } });
    B.box(x1 - 0.05, ph, z0, x1 + t / 2, ph + 0.7, z1, ext, { col: { vault: true } });
    for (let i = 0; i < Math.floor((x1 - x0) * (z1 - z0) / 150); i++) { // rooftop clutter
      const rx = x0 + 3 + rng() * (x1 - x0 - 6), rz = z0 + 3 + rng() * (z1 - z0 - 6);
      if (rng() < 0.5) { B.box(rx - 1, ph, rz - 0.8, rx + 1, ph + 1.3, rz + 0.8, M.metalLight, { col: { vault: false, climb: true } }); B.cyl(rx, ph + 1.35, rz, 0.5, 0.1, M.metal, 14); }
      else { B.cyl(rx, ph + 0.5, rz, 0.25, 1, M.metal, 10); B.cyl(rx, ph + 1.05, rz, 0.4, 0.15, M.metal, 10, 0, 0, 0, 0.3); }
    }
  }
}
function drainpipe(x, z, y0, y1, facing) { // climbable pipe: ladder volume
  P.vpipe(x, y0, y1 + 0.5, z, 0.08, M.metalLight);
  for (let y = y0 + 1; y < y1; y += 1.4) B.box(x - 0.12, y, z - 0.12, x + 0.12, y + 0.05, z + 0.12, M.metalLight, { col: false });
  B.ladders.push({ x, z, y0, y1: y1 + 0.4, facing, kind: 'pipe' });
}
function ladder(x, z, y0, y1, facing, cage = false) {
  const fx = Math.sin(facing), fz = Math.cos(facing), px = -fz, pz = fx;
  for (const s of [-0.25, 0.25]) B.cyl(x + px * s, (y0 + y1) / 2 + 0.4, z + pz * s, 0.025, y1 - y0 + 0.8, M.steel, 6);
  for (let y = y0 + 0.3; y < y1 + 0.5; y += 0.3) B.mesh(new THREE.CylinderGeometry(0.018, 0.018, 0.5, 5), M.steel, x, y, z, facing, 0, Math.PI / 2);
  B.ladders.push({ x, z, y0, y1, facing, kind: 'ladder' });
}

// ---------------------------------------------------------------- cell block
function cellBlock(letter, zOff, wallMat) {
  const X0 = -104.5, X1 = -61.5, Z0 = -58 + zOff, Z1 = -10 + zOff, H = 8;
  const entZ = -34 + zOff;
  shell(X0, Z0, X1, Z1, H, M.wallRaw, wallMat, M.floor, {
    e: [{ a: entZ - 1.4, b: entZ + 1.4, top: 3 }, { a: Z0 + 4, b: Z0 + 7, bottom: 5, top: 7, kind: 'window' }, { a: Z1 - 7, b: Z1 - 4, bottom: 5, top: 7, kind: 'window' }],
    n: [{ a: -90, b: -86, bottom: 5, top: 7.2, kind: 'window' }, { a: -80, b: -76, bottom: 5, top: 7.2, kind: 'window' }],
    s: [{ a: -90, b: -86, bottom: 5, top: 7.2, kind: 'window' }, { a: -80, b: -76, bottom: 5, top: 7.2, kind: 'window' }],
  }, { ceil: M.concrete });
  B.zone(`Cell Block ${letter}`, X0, Z0, X1, Z1, { access: 'public', indoor: true });
  makeDoor(-61.5, 0, entZ, 'z', 2.6, 3, 'swing', { name: `Block ${letter} Entrance`, auto: true, mat: M.metalLight, window: true, blockDoor: letter });
  P.sign(`CELL BLOCK ${letter}`, -61.15, 3.6, entZ, Math.PI / 2, 3, 0.6, { bg: '#1c2a3a' });
  P.sign(`CELL BLOCK ${letter}`, -61.85, 3.6, entZ, -Math.PI / 2, 3, 0.6, { bg: '#1c2a3a' });
  drainpipe(-61.1, entZ + 6, 0, H, -Math.PI / 2);

  // pipe chase behind west cells
  B.wallZ(-102.25, Z0 + 0.25, Z1 - 0.25, 0, 3.3, 0.3, [M.concrete, wallMat], letter === 'A' ? [{ a: -57.4, b: -56.4, top: 2.4 }] : []);
  B.wallZ(-102.25, Z0 + 0.25, Z1 - 0.25, 3.5, 6.8, 0.3, [M.concrete, wallMat]);
  B.box(-104.25, 3.3, Z0, -102.1, 3.5, Z1, M.concrete, { col: {} });
  B.wallX(Z1 - 1.5, -104.25, -102.4, 0, 3.3, 0.3, M.concrete);
  for (let z = Z0 + 1; z < Z1 - 2; z += 2.5) { P.vpipe(-103.9, 0, 3.3, z, 0.06, M.metal); }
  P.pipe(-103.7, 2.8, Z0 + 0.5, -103.7, Z1 - 2, 0.15, M.metal); P.pipe(-103.3, 3.0, Z0 + 0.5, -103.3, Z1 - 2, 0.08, M.metalRed);
  P.puddle(-103.2, 0.03, Z0 + 12, 1, 3);
  if (letter === 'A') { B.zone('Pipe Chase', -104.25, Z0, -102.25, Z1 - 1.5, { access: 'staff', indoor: true, secret: true }); B.light(-103.2, 2.6, -46, 0xffb070, 2.5, 8); B.light(-103.2, 2.6, -30, 0xffb070, 2.0, 8); }

  // cells
  const cellsByIdx = [];
  for (let tier = 0; tier < 2; tier++) for (const side of [0, 1]) for (let i = 0; i < 14; i++) {
    if (side === 1 && (i === 7 || i === 8)) continue; // entrance gap
    const fy = tier * 3.5, za = Z0 + 2 + i * 3, zb = za + 3;
    const back = side === 0 ? -102.1 : -61.75, front = side === 0 ? -98 : -66;
    const dir = side === 0 ? 1 : -1; // direction from back to front along x
    const name = `${letter}-${tier + 1}${String(side * 14 + i + 1).padStart(2, '0')}`;
    // partition walls
    B.box(Math.min(back, front), fy, za - 0.1, Math.max(back, front), fy + 3.3, za + 0.1, wallMat, { vBase: fy });
    if (i === 13 || (side === 1 && i === 6)) B.box(Math.min(back, front), fy, zb - 0.1, Math.max(back, front), fy + 3.3, zb + 0.1, wallMat, { vBase: fy });
    // bars front: fixed part + door
    const doorW = 1.1, dz0 = za + 0.25;
    for (let z = dz0 + doorW + 0.08; z < zb - 0.1; z += 0.13) B.cyl(front, fy + 1.6, z, 0.016, 3.2, M.bars, 6);
    for (const hy of [0.05, 1.45, 3.15]) B.box(front - 0.03, fy + hy - 0.03, dz0 + doorW, front + 0.03, fy + hy + 0.03, zb - 0.1, M.bars, { col: false });
    B.box(front - 0.04, fy, dz0 + doorW, front + 0.04, fy + 3.3, zb - 0.1, null, { col: { seeThrough: true } });
    B.box(front - 0.04, fy + 3.25, za, front + 0.04, fy + 3.3, zb, null, { col: { seeThrough: true } });
    const d = makeDoor(front, fy, dz0 + doorW / 2, 'z', doorW, 3.2, 'bars', { name: `Cell ${name}`, cell: name, schedule: 'cell', slideDir: 1, noNav: true });
    // furniture
    const cx = (back + front) / 2, messy = rng() < 0.4;
    P.bunk(back + dir * 0.55, fy, (za + zb) / 2 + 0.2, 0, messy);
    P.toilet(front - dir * 0.6, fy, zb - 0.45, Math.PI);
    P.cellDesk(back + dir * 2.1, fy, zb - 0.38, Math.PI);
    P.shelfCell(back + dir * 0.05, fy, za + 0.6, dir > 0 ? Math.PI / 2 : -Math.PI / 2);
    if (rng() < 0.7) P.poster(['boxer', 'beach', 'church', 'car', 'photo'][Math.floor(rng() * 5)], back + dir * 0.02, fy + 1.9, za + 2.2, dir > 0 ? Math.PI / 2 : -Math.PI / 2, 0.45);
    if (rng() < 0.3) P.tally(back + dir * 0.02, fy + 1.1, za + 1.2, dir > 0 ? Math.PI / 2 : -Math.PI / 2, 10 + Math.floor(rng() * 60));
    P.panel(cx, fy + 3.28, (za + zb) / 2, 0.6, 0.3, false, false);
    const inside = B.nav(cx + dir * 0.3, fy, za + 1.6, 'cell'), out = B.nav(front + dir * 1.0, fy, za + 1.6, 'cellout');
    inside.links.push(out.id); out.links.push(inside.id); inside.door = out.door = d;
    const bed = B.spot('bed', back + dir * 0.55, fy, (za + zb) / 2 + 0.2, 0, `Cell ${name}`, { cell: name, inside, door: d });
    B.zone(`Cell ${name}`, Math.min(back, front), za, Math.max(back, front), zb, { y0: fy - 0.5, y1: fy + 3.3, access: 'cell', cell: name, indoor: true, parent: `Cell Block ${letter}` });
    cellsByIdx.push({ name, door: d, bed, inside, out, tier, side, i, za, zb, front, back });
  }
  // upper tier slabs + catwalks
  B.box(-102.1, 3.3, Z0 + 0.25, -96.5, 3.5, Z1 - 0.25, M.floorDark, { col: {} });
  B.box(-67.5, 3.3, Z0 + 0.25, -61.75, 3.5, Z1 - 0.25, M.floorDark, { col: {} });
  B.box(-96.5, 3.3, Z0 + 0.25, -67.5, 3.5, Z0 + 1.75, M.floorDark, { col: {} });
  B.box(-96.5, 3.3, Z1 - 1.75, -67.5, 3.5, Z1 - 0.25, M.floorDark, { col: {} });
  const rail = (x0, z0, x1, z1) => { B.box(x0, 4.45, z0, x1, 4.5, z1, M.metalYellow, { col: false }); B.box(x0, 3.5, z0, x1, 4.5, z1, null, { col: { vault: true, seeThrough: true } }); const len = Math.max(x1 - x0, z1 - z0); for (let t = 0; t <= len; t += 1.2) B.cyl(x0 + (x1 - x0 > z1 - z0 ? t : (x1 - x0) / 2), 4.0, z0 + (x1 - x0 > z1 - z0 ? (z1 - z0) / 2 : t), 0.02, 1, M.metalYellow, 5); };
  rail(-96.56, Z0 + 1.75, -96.44, Z1 - 1.75); rail(-67.56, Z0 + 1.75, -67.44, Z1 - 1.75);
  rail(-96.5, Z0 + 1.69, -84, Z0 + 1.81); rail(-80, Z0 + 1.69, -67.5, Z0 + 1.81); rail(-96.5, Z1 - 1.81, -84, Z1 - 1.69); rail(-80, Z1 - 1.81, -67.5, Z1 - 1.69);
  // safety netting between tiers
  B.box(-96.4, 3.38, Z0 + 1.8, -67.6, 3.4, Z1 - 1.8, M.chainlink, { col: false, cast: false });
  // stairs north & south (inside dayroom)
  const stairs = (zs, dirZ) => {
    for (let k = 0; k < 14; k++) { const za = zs + dirZ * k * 0.75, zb = za + dirZ * 0.75; B.box(-84, 0, za, -80, (k + 1) * 0.25, zb, M.metalLight, { col: {} }); }
    B.box(-84.1, 0, zs, -84, 4.5, zs + dirZ * 10.5, null, { col: { seeThrough: true } }); B.box(-80, 0, zs, -79.9, 4.5, zs + dirZ * 10.5, null, { col: { seeThrough: true } });
    for (const x of [-84.05, -79.95]) { B.mesh(new THREE.CylinderGeometry(0.025, 0.025, Math.hypot(10.5, 3.5), 5), M.metalYellow, x, 2.75, zs + dirZ * 5.25, 0, dirZ * Math.atan2(10.5, 3.5) * -1 + (dirZ > 0 ? Math.PI : 0)); }
    const bot = B.nav(-82, 0, zs + dirZ * -1.2, 'stair'), top = B.nav(-82, 3.5, zs + dirZ * 11.2, 'stair');
    bot.links.push(top.id); top.links.push(bot.id);
  };
  stairs(Z0 + 12.25, -1); stairs(Z1 - 12.25, 1);
  // dayroom
  for (const [tx, tz] of [[-91, -48], [-91, -40], [-91, -28], [-91, -20], [-73, -48], [-73, -40], [-73, -20], [-75, -28]]) P.table4(tx, 0, tz + zOff, `Cell Block ${letter}`, B);
  P.tv(-97.6, 2.5, -34 + zOff, Math.PI / 2); P.tv(-62.3, 2.4, -46 + zOff, -Math.PI / 2);
  for (let i = 0; i < 3; i++) P.payphone(-79 + i * 1, 0, Z1 - 0.35, Math.PI);
  P.vending(-96.8, 0, -36.5 + zOff, Math.PI / 2);
  // control bubble
  const bx = -82, bz = -34 + zOff;
  B.box(bx - 2.5, 0, bz - 2, bx + 2.5, 1.1, bz + 2, M.metalLight, { col: {} });
  for (const s of [-1, 1]) B.box(bx - 2.5, 1.1, bz + s * 2 - 0.03, bx + 2.5, 2.6, bz + s * 2 + 0.03, M.glass, { col: { seeThrough: true } });
  B.box(bx - 2.5, 2.6, bz - 2, bx + 2.5, 2.75, bz + 2, M.metal, { col: false });
  for (let i = 0; i < 4; i++) B.box(bx - 1.6 + i * 0.85, 1.1, bz - 1.2, bx - 0.9 + i * 0.85, 1.6, bz - 1.15, M.screen, { col: false, cast: false });
  B.spot('guardpost', bx + 3.2, 0, bz, -Math.PI / 2, `Cell Block ${letter}`);
  B.spot('guardpost', -82, 3.5, Z0 + 1.0, 0, `Cell Block ${letter}`);
  P.sign('QUIET HOURS\n22:00 - 06:00', -61.85, 2.4, -46 + zOff + 3, -Math.PI / 2, 1.6, 0.8, { bg: '#5a1410' });
  P.sign(`TIER 2`, -82, 5.4, Z0 + 0.3, 0, 1.4, 0.4, { bg: '#2a2a2a' });
  // lighting
  for (let z = Z0 + 6; z < Z1 - 4; z += 9) for (const x of [-90, -74]) P.lamp(x, H - 0.1, z, true, 1.6);
  for (let z = Z0 + 4; z < Z1; z += 12) { B.light(-100, 2.6, z, 0xffd8b0, 2, 7); B.light(-64, 2.6, z, 0xffd8b0, 2, 7); }
  // nav grid in dayroom
  for (let x = -94; x <= -70; x += 6) for (let z = Z0 + 4; z <= Z1 - 4; z += 6) B.nav(x, 0, z);
  for (let z = Z0 + 4; z <= Z1 - 3; z += 6) { B.nav(-97.2, 3.5, z, 'catwalk'); B.nav(-66.8, 3.5, z, 'catwalk'); }
  B.nav(-90, 3.5, Z0 + 1, 'catwalk'); B.nav(-74, 3.5, Z0 + 1, 'catwalk'); B.nav(-90, 3.5, Z1 - 1, 'catwalk'); B.nav(-74, 3.5, Z1 - 1, 'catwalk');
  for (let z = Z0 + 4; z <= Z1 - 3; z += 6) { B.nav(-96.5, 0, z); B.nav(-67.3, 0, z); }
  // graffiti / storytelling
  P.graffiti(['IRON SAINTS', '  run this tier'], -62.0, 1.6, Z0 + 3, -Math.PI / 2, '#a02020');
  if (letter === 'B') P.graffiti(['R.I.P. Lil Dre', '2019'], -97.98, 1.5, Z1 - 5, Math.PI / 2, '#e0e0e0');
  return cellsByIdx;
}

// ---------------------------------------------------------------- the world
export function buildWorld(sc, mats) {
  scene = sc; M = mats; setSeed(4242);
  B = new Builder(M); B.ladders = []; B.searchlights = []; B.cameras = []; B.pickups = []; B.notes = [];
  initProps(B, M, scene); setTerrainFn(terrainHeight);
  const W = { B, cells: {}, doors: B.doors };

  // ---------- terrain
  const tg = new THREE.PlaneGeometry(760, 760, 190, 190); tg.rotateX(-Math.PI / 2);
  const tp = tg.attributes.position, tuv = tg.attributes.uv;
  for (let i = 0; i < tp.count; i++) { const x = tp.getX(i), z = tp.getZ(i); tp.setY(i, terrainHeight(x, z) - 0.02); tuv.setXY(i, x, z); }
  tg.computeVertexNormals();
  const terrain = new THREE.Mesh(tg, M.grass); terrain.receiveShadow = true; scene.add(terrain); W.terrain = terrain;
  // yard ground
  B.box(-58, -0.1, -60, 60, 0.0, 60, M.dirt, { col: false, cast: false });
  B.box(-100, -0.1, -60, -58, -0.005, 60, M.dirt, { col: false, cast: false });
  B.box(-110, -0.1, 58, 110, -0.005, 89.5, M.asphalt, { col: false, cast: false });
  B.box(58, -0.1, -89.5, 110, -0.005, 60, M.asphalt, { col: false, cast: false });
  B.box(-110, -0.1, -89.5, 58, -0.005, -60, M.asphalt, { col: false, cast: false });
  B.box(-110, -0.1, -60, -104, -0.005, 58, M.asphalt, { col: false, cast: false });
  // sterile zone between wall and fence: gravel
  for (const [a, b, c, d] of [[-118, -98, 118, -90.5], [-118, 90.5, 118, 98], [-118, -90.5, -110.5, 90.5], [110.5, -90.5, 118, 90.5]]) B.box(a, -0.1, b, c, 0.005, d, M.dirt, { col: false, cast: false });

  // ---------- perimeter wall
  const wallOps = { n: [{ a: -1.6, b: 1.6, top: 3 }], s: [{ a: 22, b: 30, top: 5.5 }] };
  const ww = (axis, f, a0, a1, ops) => axis === 0 ? B.wallX(f, a0, a1, 0, WALL.h, 1, M.wallRaw, ops) : B.wallZ(f, a0, a1, 0, WALL.h, 1, M.wallRaw, ops);
  ww(0, -WALL.z, -WALL.x - 0.5, WALL.x + 0.5, wallOps.n); ww(0, WALL.z, -WALL.x - 0.5, WALL.x + 0.5, wallOps.s);
  ww(1, -WALL.x, -WALL.z + 0.5, WALL.z - 0.5, []); ww(1, WALL.x, -WALL.z + 0.5, WALL.z - 0.5, []);
  for (const [x0, z0, x1, z1] of [[-WALL.x, -WALL.z, WALL.x, -WALL.z], [-WALL.x, WALL.z, WALL.x, WALL.z], [-WALL.x, -WALL.z, -WALL.x, WALL.z], [WALL.x, -WALL.z, WALL.x, WALL.z]]) {
    P.razorCoil(x0, z0, x1, z1, WALL.h);
    if (x0 === x1) addCollider([x0 - 0.5, WALL.h, z0], [x0 + 0.5, WALL.h + 0.8, z1], { razor: true, seeThrough: true }); else addCollider([x0, WALL.h, z0 - 0.5], [x1, WALL.h + 0.8, z0 + 0.5], { razor: true, seeThrough: true });
  }
  B.box(-1.6, 3, -WALL.z - 0.5, 1.6, WALL.h, -WALL.z + 0.5, M.wallRaw, { col: false });
  makeDoor(0, 0, -WALL.z, 'x', 3.2, 3, 'gate', { name: 'Front Gate', locked: 'keycard', mat: M.bars });
  makeDoor(0, 0, -FENCE.z, 'x', 4, 4, 'gate', { name: 'Outer Gate', locked: 'keycard', mat: M.bars });
  W.southGate = makeDoor(26, 0, WALL.z, 'x', 8, 5.5, 'gate', { name: 'Sally Port', locked: 'staff', noNav: true });
  W.southFenceGate = makeDoor(26, 0, FENCE.z, 'x', 8, 4.5, 'gate', { name: 'Sally Port Fence', locked: 'staff', noNav: true });
  // outer fence
  P.fence(-FENCE.x, -FENCE.z, FENCE.x, -FENCE.z, 4.5, 0, true, [[FENCE.x - 2, FENCE.x + 2]]);
  P.fence(-FENCE.x, FENCE.z, FENCE.x, FENCE.z, 4.5, 0, true, [[FENCE.x + 22, FENCE.x + 30]]);
  P.fence(-FENCE.x, -FENCE.z, -FENCE.x, FENCE.z, 4.5); P.fence(FENCE.x, -FENCE.z, FENCE.x, FENCE.z, 4.5);
  B.zone('Sterile Zone', -FENCE.x, -FENCE.z, FENCE.x, FENCE.z, { access: 'staff', outer: true, priority: -1 });
  // wall lights + cameras
  for (let x = -100; x <= 100; x += 25) { P.wallLamp(x, 6.2, -WALL.z + 0.5, 0); P.wallLamp(x, 6.2, WALL.z - 0.5, Math.PI); }
  for (let z = -75; z <= 75; z += 25) { P.wallLamp(-WALL.x + 0.5, 6.2, z, Math.PI / 2); P.wallLamp(WALL.x - 0.5, 6.2, z, -Math.PI / 2); }

  // ---------- watchtowers
  W.towers = [];
  for (const [tx, tz] of [[-106, -86], [106, -86], [-106, 86], [106, 86], [-106, 0], [106, 26]]) {
    const h = 11;
    for (const [dx, dz] of [[-1.6, -1.6], [1.6, -1.6], [-1.6, 1.6], [1.6, 1.6]]) B.box(tx + dx - 0.2, 0, tz + dz - 0.2, tx + dx + 0.2, h, tz + dz + 0.2, M.concrete, { col: {} });
    for (let y = 2.5; y < h; y += 3) for (const s of [-1, 1]) { B.box(tx - 1.6, y, tz + s * 1.6 - 0.05, tx + 1.6, y + 0.12, tz + s * 1.6 + 0.05, M.metal, { col: false }); B.box(tx + s * 1.6 - 0.05, y, tz - 1.6, tx + s * 1.6 + 0.05, y + 0.12, tz + 1.6, M.metal, { col: false }); }
    B.box(tx - 2.6, h, tz - 2.6, tx + 2.6, h + 0.3, tz + 2.6, M.concrete, { col: {} });
    const ls = tz > 0 ? -1 : 1; // ladder side (towards the yard)
    for (const s of [-1, 1]) {
      if (s === ls) { B.box(tx - 2.6, h + 0.3, tz + s * 2.5 - 0.1, tx - 0.5, h + 1.3, tz + s * 2.5 + 0.1, M.concrete, { col: {} }); B.box(tx + 0.5, h + 0.3, tz + s * 2.5 - 0.1, tx + 2.6, h + 1.3, tz + s * 2.5 + 0.1, M.concrete, { col: {} }); }
      else B.box(tx - 2.6, h + 0.3, tz + s * 2.5 - 0.1, tx + 2.6, h + 1.3, tz + s * 2.5 + 0.1, M.concrete, { col: {} });
      B.box(tx + s * 2.5 - 0.1, h + 0.3, tz - 2.5, tx + s * 2.5 + 0.1, h + 1.3, tz + 2.5, M.concrete, { col: {} });
    }
    for (const [dx, dz] of [[-2.5, -2.5], [2.5, -2.5], [-2.5, 2.5], [2.5, 2.5]]) B.box(tx + dx - 0.1, h + 1.3, tz + dz - 0.1, tx + dx + 0.1, h + 3.2, tz + dz + 0.1, M.metal, { col: {} });
    B.box(tx - 2.6, h + 1.3, tz - 2.6, tx + 2.6, h + 3.2, tz + 2.6, M.glass, { col: false, cast: false });
    B.box(tx - 3, h + 3.2, tz - 3, tx + 3, h + 3.5, tz + 3, M.metal, { col: {} });
    ladder(tx, tz + ls * 2.85, 0, h + 0.3, ls > 0 ? Math.PI : 0);
    B.light(tx, h + 2.6, tz, 0xffe0b0, 2, 6);
    const sl = { x: tx, y: h + 3.0, z: tz, phase: rng() * 6.28, speed: 0.25 + rng() * 0.15, aimX: 0, aimZ: 0, on: true };
    B.searchlights.push(sl); W.towers.push({ x: tx, z: tz, y: h + 0.3 });
    B.spot('tower', tx, h + 0.3, tz, Math.atan2(-tx, -tz), 'Watchtower');
    B.zone('Watchtower', tx - 3, tz - 3, tx + 3, tz + 3, { y0: h - 0.5, y1: h + 4, access: 'staff' });
  }

  // ---------- Admin
  const AZ0 = -86, AZ1 = -64, AX0 = -28, AX1 = 28, AH = 4.5;
  shell(AX0, AZ0, AX1, AZ1, AH, M.brick, M.blockCream, M.tilesGreen, {
    n: [{ a: -1.5, b: 1.5, top: 3 }, ...[-24, -18, -12, 10, 16, 22].map(a => ({ a, b: a + 2.5, bottom: 1.2, top: 3, kind: 'window' }))],
    s: [{ a: 11, b: 13, top: 2.6 }, ...[-24, -16, -4, 20].map(a => ({ a, b: a + 2.5, bottom: 1.4, top: 3, kind: 'window' }))],
  });
  B.zone('Administration', AX0, AZ0, AX1, AZ1, { access: 'staff', indoor: true });
  makeDoor(0, 0, AZ0, 'x', 3, 3, 'swing', { name: 'Admin Front Door', mat: M.glass });
  W.adminBack = makeDoor(12, 0, AZ1, 'x', 2, 2.6, 'swing', { name: 'Security Checkpoint', locked: 'keycard', window: true });
  P.sign('ADMINISTRATION', 0, 3.7, AZ0 - 0.3, Math.PI, 4, 0.6, { bg: '#2a2620' });
  P.sign('ASHGROVE STATE PENITENTIARY', 0, 4.8, -WALL.z - 0.55, Math.PI, 8, 0.8, { bg: '#1a1a1a', fg: '#d0c8a8' });
  P.sign('STAFF ONLY\nNO INMATES', 12, 3.2, AZ1 + 0.3, 0, 1.6, 0.7, { bg: '#7a1a10' });
  // corridor walls z=-76 and z=-72
  const cw = (z, doors) => B.wallX(z, AX0 + 0.25, AX1 - 0.25, 0, AH, 0.2, M.blockCream, doors.map(a => ({ a: a - 0.6, b: a + 0.6, top: 2.4 })));
  cw(-76, [-22, -11, 0, 11, 22]); cw(-72, [-20, -2, 12, 22]);
  for (const x of [-16, -6, 6, 16]) B.wallZ(x, AZ0 + 0.25, -76, 0, AH, 0.2, M.blockCream);
  for (const x of [-12, 8, 16]) B.wallZ(x, -72, AZ1 - 0.25, 0, AH, 0.2, M.blockCream);
  const doorsAdmin = [[-22, -76, 'Locker Room', 'staffkey'], [-11, -76, 'Records', 'staffkey'], [11, -76, "Captain's Office", 'voss'], [22, -76, "Warden's Office", 'warden'], [-20, -72, 'Guard Station', false], [-2, -72, 'Visitation', false], [22, -72, 'Break Room', false]];
  for (const [x, z, n, lock] of doorsAdmin) makeDoor(x, 0, z, 'x', 1.2, 2.4, 'swing', { name: n, locked: lock, mat: M.woodDark });
  for (let x = -24; x <= 24; x += 6) { P.panel(x, AH - 0.1, -74, 1.2, 0.6); B.nav(x, 0, -74); }
  // lobby
  B.zone('Lobby', -6, AZ0, 6, -76, { access: 'staff', indoor: true, parent: 'Administration' });
  P.counter(-4, -80, 4, -79.2); P.desk(0, 0, -78.2, Math.PI); P.chair(0, 0, -77.4, Math.PI);
  for (let i = 0; i < 4; i++) P.chair(-5 + i * 0.6, 0, -85, 0);
  P.sign('ALL VISITORS MUST\nSIGN IN', 0, 2.4, -79.15, Math.PI, 1.6, 0.6, { bg: '#20304a' });
  P.panel(0, AH - 0.1, -82); P.panel(-3, AH - 0.1, -82, 1.2, 0.6, true, false); P.panel(3, AH - 0.1, -82, 1.2, 0.6, true, false);
  B.spot('guardpost', 0, 0, -77.6, Math.PI, 'Lobby'); B.nav(0, 0, -82); B.nav(0, 0, -88.5); B.nav(0, 0, -92);
  // locker room
  B.zone('Guard Locker Room', AX0, AZ0, -16, -76, { access: 'staff', indoor: true, parent: 'Administration' });
  P.lockers(-22, 0, -85.4, 0, 12); P.lockers(-27.4, 0, -81, Math.PI / 2, 8); P.bench(-22, 0, -82.5, 0, 6);
  W.uniformLocker = B.act({ x: -20.2, y: 1, z: -84.9, kind: 'pickup', item: 'uniform', label: 'Search locker #14', once: true });
  P.panel(-22, AH - 0.1, -81); B.nav(-22, 0, -80);
  // records
  B.zone('Records Room', -16, AZ0, -6, -76, { access: 'staff', indoor: true, parent: 'Administration' });
  for (let i = 0; i < 5; i++) P.filing(-15.3, 0, -85 + i * 0.65, Math.PI / 2);
  for (let i = 0; i < 4; i++) P.filing(-7, 0, -85 + i * 0.65, -Math.PI / 2);
  P.desk(-11, 0, -80, 0); P.chair(-11, 0, -79.2, Math.PI);
  B.act({ x: -15, y: 1, z: -82.6, kind: 'note', note: 'file_brooks', label: 'Read file: BROOKS, E.' });
  P.panel(-11, AH - 0.1, -81); B.nav(-11, 0, -80);
  // captain's office
  B.zone("Captain's Office", 6, AZ0, 16, -76, { access: 'staff', indoor: true, parent: 'Administration' });
  P.desk(11, 0, -82, 0); P.chair(11, 0, -82.9, 0); P.filing(15.3, 0, -84, -Math.PI / 2); P.bookshelf(11, 0, -85.6, 0, 3);
  P.chair(10.3, 0, -80.6, Math.PI); P.chair(11.7, 0, -80.6, Math.PI);
  W.ledger = B.act({ x: 15.2, y: 1, z: -84, kind: 'evidence', item: 'ledger', label: 'Force cabinet drawer', once: true });
  B.act({ x: 11, y: 1, z: -82, kind: 'note', note: 'voss_memo', label: 'Read memo on desk' });
  P.panel(11, AH - 0.1, -81, 1.2, 0.6, false); P.sign('CAPT. H. VOSS', 11, 2.2, -76.12, Math.PI, 1.2, 0.25, { bg: '#2a2010' });
  // warden's office
  B.zone("Warden's Office", 16, AZ0, AX1, -76, { access: 'staff', indoor: true, parent: 'Administration' });
  P.desk(22, 0, -82, 0, true); P.chair(22, 0, -82.9, 0); P.bookshelf(19, 0, -85.6, 0, 3); P.bookshelf(25, 0, -85.6, 0, 3);
  B.box(26.8, 0, -80, 27.6, 1.0, -79, M.metal, { col: {} }); B.cyl(27.2, 0.6, -78.98, 0.1, 0.04, M.steel, 12, 0, Math.PI / 2);
  W.safe = B.act({ x: 27.2, y: 0.6, z: -79.5, kind: 'safe', label: 'Wall safe', once: true });
  B.act({ x: 22, y: 1, z: -82, kind: 'note', note: 'warden_calendar', label: 'Desk calendar' });
  B.box(17, 0.01, -83, 21, 0.02, -78, M.redPaint, { col: false, cast: false });
  P.panel(22, AH - 0.1, -81, 1.2, 0.6, false); P.sign('WARDEN A. CRANE', 22, 2.2, -76.12, Math.PI, 1.4, 0.25, { bg: '#2a2010' });
  // guard station / armory
  B.zone('Guard Station', AX0, -72, -12, AZ1, { access: 'staff', indoor: true, parent: 'Administration' });
  P.counter(-27, -70, -14, -69.3); for (let i = 0; i < 6; i++) B.box(-26.5 + i * 2.1, 0.92, -70, -24.8 + i * 2.1, 2.0, -69.95, M.screen, { col: false, cast: false });
  P.chair(-24, 0, -68.6, Math.PI); P.chair(-18, 0, -68.6, Math.PI); P.lockers(-20, 0, -64.6, Math.PI, 8, M.metalYellow);
  B.spot('guardpost', -24, 0, -68.5, Math.PI, 'Guard Station'); B.spot('guardpost', -18, 0, -68.5, Math.PI, 'Guard Station');
  W.keycardDesk = B.act({ x: -16, y: 1, z: -69.6, kind: 'pickup', item: 'maintkey', label: 'Key hook: MAINT', once: true });
  P.panel(-20, AH - 0.1, -68); B.nav(-20, 0, -68);
  // visitation
  B.zone('Visitation', -12, -72, 8, AZ1, { access: 'staff', indoor: true, parent: 'Administration' });
  for (let i = 0; i < 6; i++) { const x = -10 + i * 3; B.box(x - 1.2, 0, -68.2, x + 1.2, 0.8, -67.8, M.wood, { col: {} }); B.box(x - 1.2, 0.8, -68.03, x + 1.2, 2.2, -67.97, M.glass, { col: { seeThrough: true } }); P.payphone(x + 1.0, -0.4, -68.2, Math.PI); P.chair(x, 0, -66.6, Math.PI); P.chair(x, 0, -69.4, 0); B.spot('sit', x, 0, -66.6, Math.PI, 'Visitation'); }
  P.panel(-2, AH - 0.1, -66); P.panel(-2, AH - 0.1, -70, 1.2, 0.6, true, false);
  // checkpoint
  B.zone('Security Checkpoint', 8, -72, 16, AZ1, { access: 'staff', indoor: true, parent: 'Administration' });
  P.counter(9, -70, 10, -66); B.box(13, 0, -69, 13.8, 2.2, -68.6, M.metalLight, { col: {} }); P.panel(12, AH - 0.1, -68);
  B.spot('guardpost', 9.5, 0, -67.5, Math.PI / 2, 'Security Checkpoint');
  // break room
  B.zone('Staff Break Room', 16, -72, AX1, AZ1, { access: 'staff', indoor: true, parent: 'Administration' });
  P.table4(22, 0, -68, 'Staff Break Room', B); P.counter(17, -65, 27.5, -64.4); P.vending(27, 0, -70, -Math.PI / 2);
  B.act({ x: 18, y: 1, z: -64.8, kind: 'container', loot: ['coffee', 'cigarettes', 'snack'], label: 'Search cupboard' });
  P.panel(22, AH - 0.1, -68, 1.2, 0.6, false);
  P.cctv(AX1 + 0.5, 4, AZ1 + 0.5, Math.PI * 0.75); B.cameras.push({ x: AX1 + 0.5, y: 4, z: AZ1 + 0.5, dir: Math.PI * 0.75, fov: 0.9, range: 26 });
  // parking lot (outside)
  B.box(-34, terrainHeight(0, -115) - 0.05, -132, 34, terrainHeight(0, -115) + 0.02, -102, M.asphalt, { col: false, cast: false });
  const cols = [0x2a2a30, 0x5a1010, 0xc0c0c0, 0x14304a, 0x30402a, 0x101010, 0x8a7050];
  for (let i = 0; i < 12; i++) if (rng() < 0.75) P.car(-28 + i * 5, -108 - (i % 2) * 0 , 0, cols[i % cols.length]);
  for (let i = 0; i < 12; i++) if (rng() < 0.5) P.car(-28 + i * 5, -125, Math.PI, cols[(i + 3) % cols.length]);
  P.sign('STAFF PARKING', -36, 2, -110, Math.PI / 2, 2, 0.5, { bg: '#1a3a6a' });
  B.zone('Parking Lot', -34, -132, 34, -98, { access: 'staff', outer: true, freedom: false });

  // ---------- cell blocks
  const cA = cellBlock('A', 0, M.blockGreen), cB = cellBlock('B', 66, M.blockBlue);
  for (const c of [...cA, ...cB]) W.cells[c.name] = c;
  // player's cell storytelling
  P.tally(-102.05, 1.4, -43.4, Math.PI / 2, 412);
  W.vent = B.act({ x: -101.9, y: 0.4, z: -41.6, kind: 'vent', label: 'Loose vent grate', r: 1.3, to: { x: -103.3, y: 0, z: -41.6 } });
  W.ventBack = B.act({ x: -102.6, y: 0.4, z: -41.6, kind: 'vent', label: 'Crawl back through vent', r: 1.0, to: { x: -101.2, y: 0, z: -41.8 }, back: true });
  B.box(-102.12, 0.15, -42.0, -102.08, 0.65, -41.2, M.steel, { col: false });
  W.stash = B.act({ x: -101.9, y: 1.1, z: -43.0, kind: 'stash', label: 'Loose block (stash)', r: 1.3 });
  W.bed = B.act({ x: -100.6, y: 0.6, z: -42.3, kind: 'bed', label: 'Sleep', r: 1.4 });
  B.act({ x: -98.6, y: 1.1, z: -41.3, kind: 'mirror', label: 'Look in mirror', r: 1 });
  B.act({ x: -100.0, y: 0.9, z: -41.4, kind: 'note', note: 'letter_nia', label: "Read Nia's letter", r: 1.2 });
  // chase hatch + maintenance door
  W.chaseHatch = B.act({ x: -103.3, y: 0.3, z: -56.8, kind: 'hatch', label: 'Rusted floor hatch', to: { x: -103.3, y: -5, z: -56.8 }, r: 1.2 });
  B.box(-104, 0, -57.5, -102.6, 0.04, -56.1, M.metal, { col: false });
  makeDoor(-102.25, 0, -56.9, 'z', 1, 2.4, 'swing', { name: 'Maintenance Door', locked: 'maintkey', mat: M.metalYellow, noNav: true });
  ladder(-103.3, -56.4, -5, 0, Math.PI);

  // ---------- Solitary
  const SX0 = -46, SX1 = -24, SZ0 = -58, SZ1 = -40;
  shell(SX0, SZ0, SX1, SZ1, 4, M.wallRaw, M.blockGrey, M.floorDark, { e: [{ a: -50, b: -48, top: 2.5 }] });
  B.zone('Solitary Confinement', SX0, SZ0, SX1, SZ1, { access: 'staff', indoor: true });
  W.shuDoor = makeDoor(-24, 0, -49, 'z', 2, 2.5, 'swing', { name: 'Segregation Unit', locked: 'staff' });
  P.sign('SEGREGATION UNIT', -23.6, 3.0, -49, Math.PI / 2, 2.4, 0.5, { bg: '#4a1010' });
  B.wallZ(-36, SZ0 + 0.25, SZ1 - 0.25, 0, 4, 0.3, M.blockGrey, [{ a: -50, b: -48, top: 2.4 }]);
  W.shuCells = [];
  for (let i = 0; i < 6; i++) {
    const za = SZ0 + 0.25 + i * 2.95, zb = za + 2.95;
    B.box(SX0 + 0.25, 0, za - 0.1, -36, 4, za + 0.1, M.blockGrey, { col: {} });
    B.box(SX0 + 0.5, 0, za + 0.4, SX0 + 1.3, 0.45, zb - 0.4, M.concrete, { col: { vault: true } }); B.box(SX0 + 0.55, 0.45, za + 0.5, SX0 + 1.25, 0.52, zb - 0.6, M.mattress, { col: false });
    P.toilet(-37.2, 0, za + 0.6, -Math.PI / 2);
    const d = makeDoor(-36, 0, (za + zb) / 2, 'z', 1.0, 2.3, 'swing', { name: 'Isolation Cell', locked: 'staff', mat: M.metal, noNav: true, window: true });
    W.shuCells.push({ x: -40, z: (za + zb) / 2, door: d });
    P.panel(-40, 3.9, (za + zb) / 2, 0.4, 0.4, false, i % 2 === 0);
    if (i === 2) P.tally(-36.25, 1.4, (za + zb) / 2 + 0.8, -Math.PI / 2, 88);
  }
  P.graffiti(['they hear you', 'when you scream'], -45.7, 1.4, -42, Math.PI / 2, '#b0a090');
  P.desk(-28, 0, -45, -Math.PI / 2); P.chair(-29, 0, -45, Math.PI / 2); B.spot('guardpost', -29, 0, -45, Math.PI / 2, 'Solitary Confinement');
  for (let z = SZ0 + 3; z < SZ1; z += 5) { P.panel(-30, 3.9, z); B.nav(-30, 0, z); }
  B.act({ x: -27.5, y: 1, z: -45, kind: 'note', note: 'shu_log', label: 'Read segregation log' });

  // ---------- Cafeteria + kitchen
  const CX0 = 62, CX1 = 104, CZ0 = -58, CZ1 = -24, CH = 5;
  shell(CX0, CZ0, CX1, CZ1, CH, M.wallRaw, M.blockCream, M.tilesGreen, {
    w: [{ a: -42, b: -38, top: 3 }, { a: -54, b: -48, bottom: 2.2, top: 4.2, kind: 'window' }, { a: -32, b: -26, bottom: 2.2, top: 4.2, kind: 'window' }],
    e: [{ a: -50, b: -47, top: 3 }], n: [{ a: 70, b: 76, bottom: 2.2, top: 4.2, kind: 'window' }],
  });
  B.zone('Cafeteria', CX0, CZ0, 90, CZ1, { access: 'public', indoor: true });
  B.zone('Kitchen', 90, CZ0, CX1, CZ1, { access: 'work', indoor: true, work: 'kitchen' });
  makeDoor(62, 0, -40, 'z', 4, 3, 'swing', { name: 'Cafeteria', auto: true, mat: M.metalLight, window: true });
  W.kitchenBack = makeDoor(104, 0, -48.5, 'z', 3, 3, 'swing', { name: 'Kitchen Delivery Door', locked: 'staff' });
  P.sign('DINING HALL', 61.65, 3.6, -40, -Math.PI / 2, 3, 0.6, { bg: '#2a3a20' });
  for (let r = 0; r < 4; r++) for (let c = 0; c < 3; c++) P.longTable(67 + c * 7.5, 0, -53 + r * 7, 5, 'Cafeteria');
  B.wallZ(90, CZ0 + 0.25, CZ1 - 0.25, 0, CH, 0.25, M.blockCream, [{ a: -56, b: -54, top: 2.4 }, { a: -46, b: -34, bottom: 0.95, top: 2.2 }]);
  P.counter(88, -46, 89.7, -34); for (let z = -45; z < -34; z += 1.4) { B.box(88.2, 0.92, z, 89.5, 1.0, z + 1.1, M.steel, { col: false }); B.box(88.4, 1.0, z + 0.1, 89.3, 1.04, z + 1.0, M.lampOn, { col: false, cast: false }); }
  B.box(88, 1.5, -46, 89.8, 1.55, -34, M.glass, { col: false }); for (let z = -45.5; z < -34; z += 0.6) B.box(86.6, 0.85, z, 87.8, 0.9, z + 0.4, M.metalLight, { col: false });
  B.box(86.5, 0, -46, 87.9, 0.85, -34, null, { col: { vault: true } });
  makeDoor(90, 0, -55, 'z', 2, 2.4, 'swing', { name: 'Kitchen', locked: 'kitchen', mat: M.steel, window: true });
  for (let i = 0; i < 4; i++) P.stove(98, 0, -55 + i * 2.6); P.hood(96.5, -57, 99.5, -45, 3.2);
  P.counter(92, -36, 103.5, -34.8); P.counter(93, -44, 95, -38); for (let i = 0; i < 5; i++) P.barrel(102.8, 0, -41 + i * 0.8, M.metalLight);
  P.shelving(101, 0, -27, 0, 4, 2.4); P.shelving(95, 0, -27, 0, 4, 2.4);
  W.kitchenSpots = []; for (const [x, z] of [[96.8, -54], [96.8, -51], [94, -41], [94, -37], [100, -35.6], [89, -40], [89, -36]]) W.kitchenSpots.push(B.spot('work', x, 0, z, x > 96 ? Math.PI / 2 : x < 90 ? -Math.PI / 2 : Math.PI, 'Kitchen', { job: 'kitchen' }));
  B.act({ x: 101, y: 1, z: -27.5, kind: 'container', loot: ['sugar', 'yeast', 'snack', 'spoon'], label: 'Search pantry shelf', restricted: true });
  B.act({ x: 86.5, y: 1, z: -40, kind: 'food', label: 'Take a tray', r: 2.2 });
  B.act({ x: 94, y: 1, z: -40.5, kind: 'pickup', item: 'knife', label: 'Paring knife', once: true, restricted: true });
  for (let x = 66; x < 88; x += 7) for (let z = -53; z < -26; z += 7) P.panel(x, CH - 0.1, z, 1.2, 0.6, true, (x + z) % 2 === 0);
  for (let z = -52; z <= -28; z += 6) P.lamp(97, CH - 0.1, z, false, 0.8);
  for (let x = 66; x < 88; x += 5) for (let z = -55; z < -26; z += 7) B.nav(x, 0, z);
  B.nav(93, 0, -50); B.nav(93, 0, -40); B.nav(100, 0, -38); B.nav(88.8, 0, -55);
  B.spot('guardpost', 64, 0, -46, Math.PI / 2, 'Cafeteria'); B.spot('guardpost', 85, 0, -28, Math.PI, 'Cafeteria');
  P.sign('NO TALKING IN LINE', 89.85, 2.6, -40, -Math.PI / 2, 2.4, 0.4, { bg: '#5a1410' });
  P.dumpster(106, 0, -42, Math.PI / 2); P.dumpster(106, 0, -36, Math.PI / 2); drainpipe(104.6, -30, 0, CH, -Math.PI / 2);

  // ---------- Gym + showers
  const GX0 = 62, GX1 = 104, GZ0 = -16, GZ1 = 22, GH = 6;
  shell(GX0, GZ0, GX1, GZ1, GH, M.wallRaw, M.blockWhite, M.floorDark, {
    w: [{ a: -2, b: 2, top: 3 }, { a: -12, b: -6, bottom: 3, top: 5, kind: 'window' }, { a: 5, b: 9, bottom: 3, top: 5, kind: 'window' }],
    n: [{ a: 80, b: 86, bottom: 3, top: 5, kind: 'window' }],
  });
  B.zone('Gym', GX0, GZ0, GX1, 8, { access: 'public', indoor: true });
  B.zone('Showers', GX0, 8, GX1, GZ1, { access: 'public', indoor: true });
  makeDoor(62, 0, 0, 'z', 4, 3, 'swing', { name: 'Gym', auto: true, mat: M.metalLight });
  P.sign('GYMNASIUM', 61.65, 3.8, 0, -Math.PI / 2, 3, 0.6, { bg: '#20203a' });
  B.box(66, 0, -14, 100, 0.03, 6, M.mat, { col: false, cast: false });
  for (let i = 0; i < 5; i++) { P.weights(68 + i * 3, 0, -10, 0); B.spot('workout', 68 + i * 3, 0, -10, 0, 'Gym', { act: 'bench' }); }
  P.rack(69, 0, -15.4, 0); P.rack(73, 0, -15.4, 0);
  for (let i = 0; i < 4; i++) { P.heavyBag(86 + i * 3, 0, -12); B.spot('workout', 86 + i * 3, 0, -11.2, Math.PI, 'Gym', { act: 'bag' }); }
  // boxing ring
  B.box(82, 0, -6, 92, 0.7, 4, M.bluePaint, { col: {} }); B.box(82.1, 0.7, -5.9, 91.9, 0.72, 3.9, M.white, { col: false });
  for (const [x, z] of [[82.2, -5.8], [91.8, -5.8], [82.2, 3.8], [91.8, 3.8]]) B.cyl(x, 1.4, z, 0.08, 1.5, M.metalRed, 8);
  for (const h of [1.1, 1.5, 1.9]) { B.box(82.2, h, -5.85, 91.8, h + 0.03, -5.8, M.redPaint, { col: false }); B.box(82.2, h, 3.8, 91.8, h + 0.03, 3.85, M.redPaint, { col: false }); B.box(82.15, h, -5.8, 82.2, h + 0.03, 3.8, M.redPaint, { col: false }); B.box(91.8, h, -5.8, 91.85, h + 0.03, 3.8, M.redPaint, { col: false }); }
  W.ring = { x: 87, z: -1, y: 0.72 };
  B.spot('stand', 81, 0, -1, Math.PI / 2, 'Gym', { act: 'watch' }); B.spot('stand', 87, 0, 5, Math.PI, 'Gym', { act: 'watch' }); B.spot('stand', 87, 0, -7, 0, 'Gym', { act: 'watch' });
  for (let i = 0; i < 6; i++) B.spot('workout', 70 + i * 2, 0, 0, 0, 'Gym', { act: 'pushup' });
  W.rope = B.act({ x: 99, y: 1, z: -14.8, kind: 'pickup', item: 'rope', label: 'Climbing rope (coiled)', once: true });
  B.box(98, 0, -15.5, 100, 2.2, -15, M.metalLight, { col: {} }); B.cyl(99, 1.2, -14.8, 0.3, 0.5, M.cardboard, 12);
  for (let x = 68; x < 102; x += 8) for (let z = -12; z < 8; z += 7) P.lamp(x, GH - 0.1, z, true, 1.2);
  for (let x = 66; x < 102; x += 6) for (let z = -12; z <= 6; z += 6) if (!(x > 80 && x < 94 && z > -7 && z < 5)) B.nav(x, 0, z);
  B.spot('guardpost', 64, 0, -6, Math.PI / 2, 'Gym');
  // showers
  B.wallX(8, GX0 + 0.25, GX1 - 0.25, 0, GH, 0.25, [M.blockWhite, M.tiles], [{ a: 70, b: 72, top: 2.5 }]);
  B.box(GX0 + 0.25, 0.02, 8.2, GX1 - 0.25, 0.04, GZ1 - 0.25, M.tiles, { col: false, cast: false });
  B.box(GX0 + 0.25, 0, GZ1 - 0.4, GX1 - 0.25, 2.4, GZ1 - 0.25, M.tiles, { col: false });
  for (let i = 0; i < 10; i++) { const x = 76 + i * 2.6; P.vpipe(x, 0.5, 2.3, GZ1 - 0.45, 0.025, M.steel); B.cyl(x, 2.2, GZ1 - 0.75, 0.06, 0.05, M.steel, 8); B.spot('shower', x, 0, GZ1 - 1.3, Math.PI, 'Showers'); }
  for (let i = 0; i < 6; i++) P.sink(64.5, 0, 10 + i * 1.8, Math.PI / 2);
  P.bench(70, 0, 15, Math.PI / 2, 4); P.lockers(74, 0, 8.4, 0, 6);
  for (let i = 0; i < 3; i++) P.puddle(80 + i * 7, 0.045, 18, 3, 2);
  for (let x = 68; x < 102; x += 8) P.panel(x, GH - 0.1, 15, 1.2, 0.6, true, x % 16 === 4);
  for (let x = 68; x < 102; x += 6) B.nav(x, 0, 14); B.nav(71, 0, 10);
  B.act({ x: 64.5, y: 1, z: 13.6, kind: 'mirror', label: 'Look in mirror' });
  B.act({ x: 76, y: 1, z: 20.5, kind: 'shower', label: 'Take a shower', r: 2 });
  P.graffiti(['WATCH YOUR BACK', 'in here'], 103.7, 1.6, 15, -Math.PI / 2, '#303030');
  drainpipe(104.6, -8, 0, GH, -Math.PI / 2);

  // ---------- Medical
  const MX0 = 62, MX1 = 104, MZ0 = 30, MZ1 = 58, MH = 4.5;
  holes.push({ x0: 96.6, z0: 40, x1: 99.4, z1: 50 });
  for (const [a, b, c, d] of [[MX0, MZ0, 96.6, MZ1], [99.4, MZ0, MX1, MZ1], [96.6, MZ0, 99.4, 40], [96.6, 50, 99.4, MZ1]]) B.box(a, -0.3, b, c, 0.02, d, M.tiles, { col: false, cast: false });
  shell(MX0, MZ0, MX1, MZ1, MH, M.blockWhite, M.blockWhite, null, {
    w: [{ a: 43, b: 45.5, top: 2.8 }, { a: 34, b: 38, bottom: 1.3, top: 3, kind: 'window' }, { a: 50, b: 54, bottom: 1.3, top: 3, kind: 'window' }],
  }, { ceil: M.white });
  B.zone('Medical Wing', MX0, MZ0, MX1, MZ1, { access: 'public', indoor: true });
  makeDoor(62, 0, 44.25, 'z', 2.5, 2.8, 'swing', { name: 'Infirmary', auto: true, mat: M.white, window: true });
  P.sign('INFIRMARY', 61.65, 3.4, 44.25, -Math.PI / 2, 2.6, 0.55, { bg: '#7a1010' });
  B.wallX(51, 70, MX1 - 0.25, 0, MH, 0.2, M.blockWhite, [{ a: 76, b: 77.2, top: 2.4 }, { a: 86, b: 87.2, top: 2.4 }]);
  B.wallZ(70, MZ0 + 0.25, MZ1 - 0.25, 0, MH, 0.2, M.blockWhite, [{ a: 43.6, b: 45, top: 2.4 }, { a: 33, b: 34.2, top: 2.4 }, { a: 53.5, b: 54.7, top: 2.4 }]);
  B.wallX(40, 70.1, MX1 - 0.25, 0, MH, 0.2, M.blockWhite, [{ a: 80, b: 81.2, top: 2.4 }]);
  B.wallZ(96, 40.1, 50.9, 0, MH, 0.2, M.blockWhite, [{ a: 49, b: 50.4, top: 2.4 }]);
  // reception
  B.zone('Infirmary Reception', MX0, MZ0, 70, MZ1, { access: 'public', indoor: true, parent: 'Medical Wing' });
  P.counter(66, 40, 66.8, 47); for (let i = 0; i < 5; i++) P.chair(63, 0, 49 + i * 0.7, -Math.PI / 2);
  B.spot('guardpost', 68, 0, 42, -Math.PI / 2, 'Infirmary Reception'); P.panel(66, MH - 0.1, 44); P.panel(66, MH - 0.1, 36, 1.2, 0.6, true, false);
  for (let i = 0; i < 4; i++) B.spot('sit', 63, 0, 49 + i * 0.7, -Math.PI / 2, 'Infirmary Reception');
  B.nav(66, 0, 44); B.nav(66, 0, 34); B.nav(66, 0, 54);
  // ward (north part z 30..40)
  B.zone('Infirmary Ward', 70, MZ0, 96, 40, { access: 'public', indoor: true, parent: 'Medical Wing' });
  for (let i = 0; i < 6; i++) { P.medbed(73 + i * 4, 0, 32.4, 0); P.curtain(75 + i * 4, 31, 75.05 + i * 4, 35.5); B.spot('bed', 73 + i * 4, 0.3, 32.4, 0, 'Infirmary Ward', { med: true }); }
  for (let x = 74; x < 96; x += 6) { P.panel(x, MH - 0.1, 35); B.nav(x, 0, 37.5); }
  W.medBed = { x: 73, y: 0.75, z: 32.4 };
  // doctor's office (z 51..58, x 70..86)
  B.zone("Doctor's Office", 70, 51, 86, MZ1, { access: 'staff', indoor: true, parent: 'Medical Wing' });
  P.desk(78, 0, 55, Math.PI); P.chair(78, 0, 55.9, Math.PI); P.bookshelf(73, 0, 57.6, Math.PI, 3); P.filing(85.3, 0, 56, -Math.PI / 2);
  B.act({ x: 78, y: 1, z: 55, kind: 'note', note: 'okafor_notes', label: "Dr. Okafor's notes" });
  P.panel(78, MH - 0.1, 54.5, 1.2, 0.6, false); B.nav(76.6, 0, 52.5); B.spot('work', 78, 0, 55.9, Math.PI, "Doctor's Office", { job: 'doctor' });
  // pharmacy (z 51..58, x 86..104)
  B.zone('Pharmacy', 86, 51, MX1, MZ1, { access: 'staff', indoor: true, parent: 'Medical Wing' });
  W.pharmDoor = makeDoor(86.6, 0, 51, 'x', 1.2, 2.4, 'swing', { name: 'Pharmacy', locked: 'medkey', mat: M.white, window: true });
  P.shelving(95, 0, 57.4, 0, 6, 2.2, 0.95); P.shelving(95, 0, 53.5, 0, 6, 2.2, 0.9);
  B.act({ x: 95, y: 1, z: 56.5, kind: 'container', loot: ['painkillers', 'bandage', 'sedative', 'antibiotics'], label: 'Search medicine shelf', restricted: true });
  P.panel(95, MH - 0.1, 55.5, 1.2, 0.6, true);
  // exam rooms (z 40..51, x 70..96)
  B.zone('Exam Rooms', 70, 40, 96, 51, { access: 'public', indoor: true, parent: 'Medical Wing' });
  for (const x of [74, 84]) { P.medbed(x, 0, 46, Math.PI / 2); P.sink(x + 4, 0, 50.7, Math.PI); P.panel(x + 2, MH - 0.1, 45.5); }
  B.wallZ(81, 40.1, 50.9, 0, MH, 0.2, M.blockWhite, [{ a: 41, b: 42.2, top: 2.4 }]);
  B.act({ x: 74, y: 1, z: 46, kind: 'heal', label: 'Treat injuries (first aid)', r: 1.8 }); B.nav(77, 0, 42); B.nav(88, 0, 45);
  B.act({ x: 89, y: 1, z: 50.6, kind: 'container', loot: ['bandage', 'bandage', 'painkillers'], label: 'Search supply cabinet' });
  // stairwell down
  B.zone('Basement Stairs', 96, 37.5, 104, 51, { access: 'staff', indoor: true, parent: 'Medical Wing' });
  W.basementDoor = makeDoor(96, 0, 49.7, 'z', 1.4, 2.4, 'swing', { name: 'Basement', locked: 'medkey', mat: M.metalYellow });
  for (let k = 0; k < 20; k++) { const zb = 50 - k * 0.5; B.box(96.6, -5.3, zb - 0.5, 99.4, -(k + 1) * 0.25, zb, M.concrete, { col: {} }); }
  B.box(96.6, -5.3, 37.6, 99.4, -5, 40, M.concrete, { col: {} });
  B.wallZ(96.5, 37.5, 50.9, -5, 0, 0.2, M.concrete, [{ a: 37.8, b: 39.8, top: -2.6 }]); B.wallZ(99.5, 37.5, 50.9, -5, 0, 0.2, M.concrete); B.wallX(37.6, 96.5, 99.6, -5, 0, 0.2, M.concrete);
  B.box(99.45, 0, 40, 99.55, 1.0, 50, M.metalYellow, { col: { vault: true } });
  B.nav(98, -5, 39); B.nav(98, 0, 50.4);
  // basement / old morgue
  medicalBasement();

  // ---------- Library & chapel
  const LX0 = -56, LX1 = -34, LZ0 = 64, LZ1 = 84, LH = 5;
  shell(LX0, LZ0, LX1, LZ1, LH, M.brick, M.blockCream, M.wood, { n: [{ a: -46, b: -44, top: 2.8 }, { a: -54, b: -50, bottom: 1.5, top: 3.8, kind: 'window' }, { a: -40, b: -36, bottom: 1.5, top: 3.8, kind: 'window' }], w: [{ a: 70, b: 74, bottom: 1.5, top: 3.8, kind: 'window' }] });
  B.zone('Library', LX0, LZ0, -45, LZ1, { access: 'public', indoor: true });
  B.zone('Chapel', -45, LZ0, LX1, LZ1, { access: 'public', indoor: true });
  makeDoor(-45, 0, LZ0, 'x', 2, 2.8, 'swing', { name: 'Library', auto: true, mat: M.woodDark });
  P.sign('LIBRARY  ·  CHAPEL', -45, 3.4, LZ0 - 0.3, Math.PI, 3.6, 0.55, { bg: '#2a1e14' });
  B.wallZ(-45.5, LZ0 + 6, LZ1 - 0.25, 0, LH, 0.2, M.blockCream, [{ a: 72, b: 74, top: 2.6 }]);
  for (let i = 0; i < 5; i++) P.bookshelf(-51, 0, 70 + i * 2.4, 0, 6);
  P.bookshelf(-55.6, 0, 79, Math.PI / 2, 4); for (let i = 0; i < 2; i++) { P.longTable(-51, 0, 66.8 + i * 0, 4, 'Library'); }
  P.desk(-48, 0, 82.5, Math.PI, false); P.chair(-48, 0, 83.3, Math.PI);
  B.spot('work', -48, 0, 83.3, Math.PI, 'Library', { job: 'library' });
  W.rug = B.act({ x: -54.6, y: 0.2, z: 78.8, kind: 'rug', label: 'Worn rug', r: 1.3 });
  B.box(-55.3, 0.02, 77.9, -53.9, 0.04, 79.7, M.redPaint, { col: false, cast: false });
  W.libHatch = B.act({ x: -54.6, y: 0.3, z: 78.8, kind: 'hatch', label: 'Trapdoor', to: { x: -54.6, y: -5, z: 78.8 }, hidden: true, r: 1.1 });
  ladder(-54.6, 78.4, -5, 0, 0);
  for (let x = -54; x < -46; x += 4) for (let z = 67; z < 84; z += 5) P.lamp(x, LH - 0.1, z, false, 0.9);
  B.nav(-48, 0, 67); B.nav(-48, 0, 75); B.nav(-48, 0, 81); B.nav(-46.5, 0, 73);
  B.act({ x: -51, y: 1, z: 70, kind: 'note', note: 'flood_1974', label: 'Browse: local history' });
  B.act({ x: -51, y: 1, z: 77.2, kind: 'container', loot: ['book', 'pencil', 'paperclip'], label: 'Browse shelves' });
  // chapel
  for (let r = 0; r < 6; r++) for (const s of [-1, 1]) { const x = -39.5 + s * 2.6, z = 68 + r * 2; B.box(x - 1.8, 0.42, z - 0.25, x + 1.8, 0.48, z + 0.25, M.woodDark, { col: false }); B.box(x - 1.8, 0.48, z + 0.25, x + 1.8, 1.0, z + 0.32, M.woodDark, { col: false }); B.box(x - 1.8, 0, z - 0.25, x + 1.8, 0.5, z + 0.32, null, { col: { vault: true } }); for (let k = -1; k <= 1; k++) B.spot('sit', x + k * 1.1, 0, z - 0.05, Math.PI, 'Chapel'); }
  B.box(-42, 0, 80, -37, 0.4, 83.5, M.woodDark, { col: {} }); B.box(-40.2, 0.4, 81, -38.8, 1.4, 81.8, M.wood, { col: {} });
  B.box(-39.6, 2.2, 83.7, -39.4, 4.4, 83.75, M.wood, { col: false }); B.box(-40.4, 3.6, 83.7, -38.6, 3.8, 83.75, M.wood, { col: false });
  B.light(-39.5, 3.8, 82.5, 0xffc080, 6, 10); for (let i = 0; i < 6; i++) B.cyl(-41.5 + i * 0.8, 1.15, 80.4, 0.03, 0.18 + rng() * 0.1, M.white, 6);
  for (let i = 0; i < 6; i++) B.mesh(new THREE.SphereGeometry(0.025, 5, 4), M.lampOn, -41.5 + i * 0.8, 1.3, 80.4, 0, 0, 0, 1, false);
  B.nav(-39.5, 0, 66); B.nav(-39.5, 0, 74); B.nav(-39.5, 0, 79); B.spot('stand', -39.5, 0.4, 81.6, Math.PI, 'Chapel', { act: 'preach' });
  P.poster('church', -34.3, 2.2, 74, -Math.PI / 2, 0.8); P.panel(-39.5, LH - 0.1, 70, 1.2, 0.6, false); P.panel(-39.5, LH - 0.1, 76, 1.2, 0.6, false);
  drainpipe(-34 + 0.4, 78, 0, LH, -Math.PI / 2);

  // ---------- Workshop
  const KX0 = -28, KX1 = 4, KZ0 = 62, KZ1 = 84, KH = 5.5;
  shell(KX0, KZ0, KX1, KZ1, KH, M.wallRaw, M.blockGrey, M.floorDark, { n: [{ a: -14, b: -10, top: 3.2 }, { a: -26, b: -20, bottom: 3, top: 4.8, kind: 'window' }, { a: -4, b: 2, bottom: 3, top: 4.8, kind: 'window' }] });
  B.zone('Workshop', KX0, KZ0, KX1, KZ1, { access: 'work', indoor: true, work: 'workshop' });
  makeDoor(-12, 0, KZ0, 'x', 4, 3.2, 'swing', { name: 'Workshop', locked: 'worktime', mat: M.metalYellow });
  P.sign('INDUSTRIES · PLATE SHOP', -12, 4.0, KZ0 - 0.3, Math.PI, 4, 0.6, { bg: '#3a3010' });
  W.workSpots = [];
  for (let r = 0; r < 3; r++) for (let c = 0; c < 4; c++) {
    const x = -24 + c * 6.5, z = 68 + r * 5;
    B.box(x - 1.4, 0, z - 0.5, x + 1.4, 0.95, z + 0.5, M.metalLight, { col: { vault: true } }); B.box(x - 1.45, 0.95, z - 0.55, x + 1.45, 1.0, z + 0.55, M.woodDark, { col: false });
    B.box(x - 0.4, 1.0, z - 0.3, x + 0.4, 1.6, z + 0.3, c % 2 ? M.metalYellow : M.metalRed, { col: false }); B.cyl(x, 1.7, z, 0.15, 0.2, M.steel, 10);
    for (let k = 0; k < 4; k++) B.box(x + 0.6, 1.0 + k * 0.012, z - 0.2, x + 1.2, 1.008 + k * 0.012, z + 0.1, M.steel, { col: false });
    W.workSpots.push(B.spot('work', x, 0, z - 0.9, 0, 'Workshop', { job: 'workshop' }));
    P.lamp(x, KH - 0.1, z, true, 1.5);
  }
  P.shelving(-26.6, 0, 76, Math.PI / 2, 6); P.shelving(2.6, 0, 76, -Math.PI / 2, 6);
  for (let i = 0; i < 6; i++) P.pallet(-20 + i * 2.2, 0, 82.5, true);
  W.screwdriver = B.act({ x: -17.5, y: 1.05, z: 78, kind: 'pickup', item: 'screwdriver', label: 'Screwdriver', once: true, restricted: true });
  B.cyl(-17.5, 1.03, 78, 0.012, 0.2, M.metalYellow, 6, 0, 0, Math.PI / 2);
  W.fuse = B.act({ x: 2.4, y: 1, z: 70, kind: 'pickup', item: 'fuse', label: 'Spare fuse box', once: true, restricted: true });
  B.act({ x: -26.4, y: 1, z: 73, kind: 'container', loot: ['wire', 'tape', 'scrap', 'battery'], label: 'Search parts bins', restricted: true });
  for (let x = -24; x < 2; x += 6) B.nav(x, 0, 65); for (let x = -24; x < 2; x += 6.5) B.nav(x - 3, 0, 75);
  B.spot('guardpost', -12, 0, 64, Math.PI, 'Workshop');
  P.sign('SAFETY FIRST\n0 DAYS SINCE INCIDENT', 3.65, 3.0, 66, -Math.PI / 2, 2, 0.8, { bg: '#2a6a2a' });
  drainpipe(-28.4, 70, 0, KH, Math.PI / 2);
  // ---------- Warehouse + dock
  const HX0 = 12, HX1 = 44, HZ0 = 62, HZ1 = 84, HH = 6;
  shell(HX0, HZ0, HX1, HZ1, HH, M.wallRaw, M.blockGrey, M.floorDark, { n: [{ a: 18, b: 21, top: 3 }], s: [{ a: 22, b: 30, top: 4.5 }] });
  B.zone('Warehouse', HX0, HZ0, HX1, HZ1, { access: 'work', indoor: true, work: 'warehouse' });
  makeDoor(19.5, 0, HZ0, 'x', 3, 3, 'swing', { name: 'Warehouse', locked: 'worktime', mat: M.metalYellow });
  W.dockDoor = makeDoor(26, 0, HZ1, 'x', 8, 4.5, 'swing', { name: 'Loading Dock', locked: 'staff', noNav: true });
  for (let r = 0; r < 3; r++) for (let c = 0; c < 2; c++) P.shelving(18 + c * 18, 0, 67 + r * 5, 0, 8, 3.4);
  for (let i = 0; i < 8; i++) P.pallet(15 + (i % 4) * 2, 0, 81 - Math.floor(i / 4) * 1.5, rng() < 0.7);
  W.laundryCarts = [];
  for (let i = 0; i < 3; i++) { const x = 34 + i * 2.2, z = 81; B.box(x - 0.6, 0.2, z - 0.4, x + 0.6, 1.1, z + 0.4, M.blanket, { col: { vault: true } }); B.box(x - 0.65, 1.0, z - 0.45, x + 0.65, 1.1, z + 0.45, M.steel, { col: false }); W.laundryCarts.push(B.act({ x, y: 1, z, kind: 'cart', label: 'Laundry cart', r: 1.4 })); }
  W.cutters = B.act({ x: 42.5, y: 1, z: 64, kind: 'pickup', item: 'cutters', label: 'Bolt cutters', once: true, restricted: true });
  B.box(41.6, 0, 63, 43.6, 1, 64.5, M.metalRed, { col: { vault: true } });
  for (let x = 16; x < 44; x += 7) for (let z = 66; z < 84; z += 6) P.lamp(x, HH - 0.1, z, true, 1.4);
  for (let x = 15; x < 44; x += 7) B.nav(x, 0, 64.5); for (let x = 15; x < 44; x += 9) B.nav(x, 0, 79);
  W.dockSpots = [B.spot('work', 20, 0, 79, 0, 'Warehouse', { job: 'warehouse' }), B.spot('work', 24, 0, 75, 0, 'Warehouse', { job: 'warehouse' }), B.spot('work', 38, 0, 70, 0, 'Warehouse', { job: 'warehouse' })];
  B.spot('guardpost', 30, 0, 82, 0, 'Warehouse'); B.spot('guardpost', 20, 0, 64, Math.PI, 'Warehouse');
  B.box(20, -0.3, 84.25, 32, 1.1, 87, M.concrete, { col: {} }); // dock apron
  B.zone('Loading Dock', 20, 84, 32, 90, { access: 'staff' });
  W.truckSpot = { x: 26, z: 88.5 };
  drainpipe(44.4, 70, 0, HH, -Math.PI / 2);
  // ---------- Generator
  shell(54, 68, 70, 84, 4, M.wallRaw, M.blockGrey, M.floorDark, { n: [{ a: 61, b: 63, top: 2.5 }] });
  B.zone('Power House', 54, 68, 70, 84, { access: 'staff', indoor: true });
  makeDoor(62, 0, 68, 'x', 2, 2.5, 'swing', { name: 'Power House', locked: 'maintkey', mat: M.metalYellow });
  P.sign('DANGER  HIGH VOLTAGE', 62, 3.2, 67.7, Math.PI, 2.6, 0.5, { bg: '#c0a010', fg: '#111' });
  B.box(57, 0, 74, 67, 2.4, 79, M.metalYellow, { col: {} }); for (let i = 0; i < 6; i++) B.cyl(58.5 + i * 1.6, 2.7, 76.5, 0.25, 0.6, M.metal, 10);
  P.pipe(57, 3.2, 79, 69, 79, 0.25, M.metal);
  B.box(68.6, 0.8, 70, 69.7, 2.4, 73, M.metalLight, { col: {} }); B.box(68.55, 1.2, 70.4, 68.6, 2.2, 72.6, M.lampGreen, { col: false, cast: false });
  W.breaker = B.act({ x: 68.4, y: 1.5, z: 71.5, kind: 'breaker', label: 'Main breaker panel', r: 1.5 });
  B.light(62, 3.5, 72, 0xffe0a0, 3, 10); B.light(62, 3.5, 81, 0xffe0a0, 3, 10);
  P.dumpster(54 - 1.2, 0, 76, Math.PI / 2); drainpipe(70.4, 76, 0, 4, -Math.PI / 2);
  P.cctv(54, 3.8, 67.6, Math.PI * 1.1); B.cameras.push({ x: 54, y: 3.8, z: 67.6, dir: Math.PI * 1.1, fov: 0.9, range: 22 });

  // ---------- Yard
  yard(W);
  // ---------- Tunnels
  tunnels(W);
  // ---------- Outside world
  outside(W);

  W.nav = B.navNodes; W.spots = B.spots; W.zones = B.zones; W.lights = B.lights; W.interact = B.interact; W.ladders = B.ladders; W.searchlights = B.searchlights; W.cameras = B.cameras;
  W.draws = B.finish(scene);
  return W;
}

function yard(W) {
  B.zone('Yard', -58, -60, 60, 58, { access: 'public', outdoor: true, priority: -2 });
  // track
  const tg = new THREE.RingGeometry(18, 21, 64, 1); tg.rotateX(-Math.PI / 2); tg.scale(1.45, 1, 1); tg.translate(6, 0.01, 12);
  B.geo(tg, M.court, false);
  const ig = new THREE.CircleGeometry(18, 48); ig.rotateX(-Math.PI / 2); ig.scale(1.45, 1, 1); ig.translate(6, 0.008, 12); B.geo(ig, M.grass, false);
  for (let a = 0; a < Math.PI * 2; a += Math.PI / 6) B.nav(6 + Math.cos(a) * 19.5 * 1.45, 0, 12 + Math.sin(a) * 19.5, 'track');
  W.track = { cx: 6, cz: 12, rx: 19.5 * 1.45, rz: 19.5 };
  // basketball
  B.box(-52, 0, -36, -28, 0.02, -18, M.court, { col: false, cast: false });
  for (const [x0, z0, x1, z1] of [[-51.8, -35.8, -28.2, -35.7], [-51.8, -18.3, -28.2, -18.2], [-51.8, -35.8, -51.7, -18.2], [-28.3, -35.8, -28.2, -18.2], [-40.05, -35.8, -39.95, -18.2]]) B.box(x0, 0.02, z0, x1, 0.025, z1, M.white, { col: false, cast: false });
  P.hoop(-53.2, -27, Math.PI / 2); P.hoop(-26.8, -27, -Math.PI / 2);
  for (let i = 0; i < 8; i++) B.spot('hoop', -48 + (i % 4) * 5, 0, -32 + Math.floor(i / 4) * 9, 0, 'Basketball Court', { act: 'hoop' });
  B.zone('Basketball Court', -52, -36, -28, -18, { access: 'public', outdoor: true, parent: 'Yard' });
  P.fence(-54, -38, -26, -38, 3.5, 0, false, [[12, 16]]); P.fence(-54, -38, -54, -16, 3.5, 0, false); P.fence(-26, -38, -26, -16, 3.5, 0, false, [[8, 14]]);
  // weight pit
  B.box(34, 0, -42, 54, 0.15, -26, M.concrete, { col: false });
  for (let i = 0; i < 6; i++) { P.weights(37 + (i % 3) * 6, 0.15, -38 + Math.floor(i / 3) * 7, 0); B.spot('workout', 37 + (i % 3) * 6, 0.15, -38 + Math.floor(i / 3) * 7, 0, 'Weight Pit', { act: 'bench' }); }
  P.rack(44, 0.15, -27, Math.PI); for (let i = 0; i < 4; i++) B.spot('workout', 38 + i * 4, 0.15, -30, 0, 'Weight Pit', { act: 'pushup' });
  B.zone('Weight Pit', 34, -42, 54, -26, { access: 'public', outdoor: true, parent: 'Yard', faction: 'saints' });
  B.spot('stand', 33, 0, -34, Math.PI / 2, 'Weight Pit', { act: 'watch' });
  // bleachers
  P.bleachers(-26, 0, -22, 26, 5, false);
  B.zone('Bleachers', -26, 0, -22, 26, { access: 'public', outdoor: true, parent: 'Yard' });
  // picnic tables
  for (const [x, z, r] of [[34, -12, 0], [34, -4, 0], [44, -12, 0], [44, -4, 0], [-40, 6, Math.PI / 2], [-40, 16, Math.PI / 2], [-40, 26, Math.PI / 2], [38, 40, 0], [46, 46, 0]]) P.picnic(x, z, r);
  // handball wall
  B.box(14, 0, 44, 30, 4.5, 44.6, M.concrete, { col: { climb: true } });
  P.graffiti(['ASHGROVE', 'NEVER FORGET'], 22, 2.6, 44.65, 0, '#c0c0a0');
  for (let i = 0; i < 4; i++) B.spot('stand', 16 + i * 4, 0, 42.5, 0, 'Yard', { act: 'lean' });
  // guard shack
  B.box(-6, 0, -50, 0, 3, -45, M.wallRaw, { col: { climb: true } }); B.box(-6.3, 3, -50.3, 0.3, 3.3, -44.7, M.roof, { col: {} });
  B.box(-6.02, 1.2, -49, -5.98, 2.4, -46, M.glass, { col: false }); B.box(0.02, 1.2, -49, -0.02, 2.4, -46, M.glass, { col: false });
  B.spot('guardpost', 1.2, 0, -47.5, Math.PI / 2, 'Yard'); B.spot('guardpost', 10, 0, 30, 0, 'Yard'); B.spot('guardpost', -20, 0, 50, Math.PI, 'Yard'); B.spot('guardpost', 52, 0, 10, -Math.PI / 2, 'Yard');
  // poles + cams
  for (const [x, z] of [[-45, -45], [-15, -55], [20, -50], [50, -45], [-50, 0], [-20, 35], [30, 25], [55, 0], [-50, 50], [0, 52], [40, 52], [-10, 10], [55, 30]]) P.pole(x, z);
  for (const [x, z, d] of [[-15, -55, 0.4], [50, -45, -0.8], [-50, 50, 2.4], [55, 30, -2]]) { P.cctv(x + 0.3, 7.5, z, d); B.cameras.push({ x, y: 7.5, z, dir: d, fov: 0.8, range: 32 }); }
  // industrial fence
  P.fence(-58, 58, 50, 58, 4, 0, true, [[44, 52]]);
  W.industryGate = makeDoor(-10, 0, 58, 'x', 8, 4, 'gate', { name: 'Industry Gate', locked: 'worktime', mat: M.bars });
  P.sign('INDUSTRY ZONE\nWORK DETAIL ONLY', -15, 3.2, 57.8, Math.PI, 2.4, 0.8, { bg: '#3a3010' });
  P.fence(50, 58, 50, 62, 4); P.fence(50, 62, 58, 62, 4); P.fence(58, 58, 58, 62, 4, 0, true);
  B.zone('Industry Zone', -58, 58, 110, 90, { access: 'work', outdoor: true, priority: -1 });
  // clutter
  for (const [x, z] of [[-30, -10], [30, -20], [0, 40], [50, 20], [-45, 40], [10, -40]]) P.trash(x, 0, z);
  for (let i = 0; i < 6; i++) P.bench(-12 + i * 4, 0, -56, 0, 2);
  for (let i = 0; i < 6; i++) B.spot('sit', -12 + i * 4, 0, -56.1, 0, 'Yard');
  P.puddle(10, 0.012, -20, 4, 3); P.puddle(-30, 0.012, 40, 3, 2); P.puddle(44, 0.012, 15, 2, 5);
  for (let x = -54; x <= 56; x += 8) for (let z = -54; z <= 54; z += 8) {
    if (x > -48 && x < -22 && z < -38) continue; // solitary
    if (x < -24 && x > -50 && z > -38 && z < -16) { B.nav(x, 0, z); continue; }
    B.nav(x, 0, z);
  }
  for (let x = -54; x <= 104; x += 8) for (let z = 60; z <= 88; z += 6) B.nav(x, 0, z);
  for (let z = -86; z <= 88; z += 8) { B.nav(-106.5, 0, z); B.nav(56, 0, z); B.nav(107, 0, z); }
  for (let x = -100; x <= 100; x += 8) { B.nav(x, 0, -88); B.nav(x, 0, -61.5); }
  for (let z = -56; z <= 56; z += 6) B.nav(-59.5, 0, z);
  for (let z = -56; z <= 60; z += 6) B.nav(59, 0, z);
  B.nav(-12, 0, 56); B.nav(-12, 0, 60); B.nav(19.5, 0, 60);
  // a few loose items in the yard
  B.act({ x: -40, y: 0.3, z: 27, kind: 'pickup', item: 'cigarettes', label: 'Dropped cigarettes', once: true });
  B.act({ x: 23, y: 0.3, z: 43.5, kind: 'note', note: 'kite_wall', label: 'Note tucked in a crack' });
  B.act({ x: -57, y: 0.3, z: -14, kind: 'pickup', item: 'scrap', label: 'Rusted metal strip', once: true });
}

function tunnels(W) {
  const F = -5, H = 2.6;
  // straight tunnel. gapsNeg/gapsPos: [a,b] openings in the side walls (running coordinate)
  const seg = (x0, z0, x1, z1, opts = {}) => {
    const alongX = Math.abs(x1 - x0) > Math.abs(z1 - z0), w = opts.w || 2.4, f = opts.floor ?? F, h = opts.h || H;
    const [a0, a1] = alongX ? [Math.min(x0, x1), Math.max(x0, x1)] : [Math.min(z0, z1), Math.max(z0, z1)], c = alongX ? z0 : x0;
    const bx = (a, b, p0, p1, y0, y1, mat) => alongX ? B.box(a, y0, p0, b, y1, p1, mat, { col: {} }) : B.box(p0, y0, a, p1, y1, b, mat, { col: {} });
    bx(a0, a1, c - w / 2, c + w / 2, f - 0.3, f, M.tunnel);
    bx(a0, a1, c - w / 2 - 0.3, c + w / 2 + 0.3, f + h, f + h + 0.3, M.tunnel);
    const side = (p0, p1, gaps = []) => { let cur = a0; for (const [g0, g1] of [...gaps].sort((p, q) => p[0] - q[0])) { if (g0 > cur) bx(cur, g0, p0, p1, f, f + h, M.tunnel); cur = g1; } if (a1 > cur) bx(cur, a1, p0, p1, f, f + h, M.tunnel); };
    side(c - w / 2 - 0.3, c - w / 2, opts.gapsNeg); side(c + w / 2, c + w / 2 + 0.3, opts.gapsPos);
    if (alongX) { P.pipe(a0, f + h - 0.3, c - w / 2 + 0.25, a1, c - w / 2 + 0.25, 0.12, M.metal); P.pipe(a0, f + h - 0.55, c - w / 2 + 0.2, a1, c - w / 2 + 0.2, 0.06, M.metalRed); }
    else P.pipe(c - w / 2 + 0.25, f + h - 0.3, a0, c - w / 2 + 0.25, a1, 0.12, M.metal);
    if (!opts.dark) for (let t = a0 + 6; t < a1; t += 14) {
      const lx = alongX ? t : c, lz = alongX ? c : t;
      B.light(lx, f + h - 0.4, lz, 0xffaa60, 1.8, 9, 'tunnel'); B.box(lx - 0.12, f + h - 0.15, lz - 0.12, lx + 0.12, f + h, lz + 0.12, M.lampOn, { col: false, cast: false });
    }
    for (let t = a0 + 4; t < a1; t += 11 + rng() * 6) alongX ? P.puddle(t, f + 0.01, c, 1.5 + rng(), 1.5) : P.puddle(c, f + 0.01, t, 1.5, 1.5 + rng());
    for (let t = a0 + 2; t < a1; t += 8) B.nav(alongX ? t : c, f, alongX ? c : t, 'tunnel');
  };
  // T1: from the shaft under Block A's pipe chase, east to the junction
  seg(-104.5, -59, -45.8, -59, { gapsPos: [[-104.2, -102.4], [-48.3, -45.9]] });
  B.box(-104.8, F, -60.5, -104.5, F + H, -57.5, M.tunnel, { col: {} }); B.box(-45.8, F, -60.5, -45.5, F + H, -57.5, M.tunnel, { col: {} });
  B.box(-104.2, F - 0.3, -57.8, -102.4, F, -55.8, M.tunnel, { col: {} });
  B.box(-104.5, F, -55.8, -102.1, F + 5, -55.5, M.tunnel, { col: {} });
  B.box(-104.5, F, -57.8, -104.2, F + 5, -55.5, M.tunnel, { col: {} }); B.box(-102.4, F, -57.8, -102.1, F + 5, -55.5, M.tunnel, { col: {} });
  B.box(-104.5, F + H, -57.8, -102.1, F + 5, -57.5, M.tunnel, { col: false });
  B.zone('Utility Tunnels', -105, -61, -44, -55, { y0: -6, y1: -1, access: 'staff', underground: true, secret: true });
  // T2: long service tunnel south to the boiler room
  seg(-47.1, -57.8, -47.1, 66, { dark: false });
  B.zone('Old Service Tunnel', -49, -58, -45, 66, { y0: -6, y1: -1, access: 'staff', underground: true, secret: true });
  B.act({ x: -47.1, y: F + 0.4, z: 10, kind: 'note', note: 'tunnel_carving', label: 'Words scratched into the brick' });
  B.box(-46.4, F, 30, -45.95, F + 0.25, 31.6, M.cloth, { col: false }); B.mesh(new THREE.SphereGeometry(0.11, 8, 6), M.white, -46.15, F + 0.15, 31.75);
  B.act({ x: -46.2, y: F + 0.3, z: 31, kind: 'pickup', item: 'flashlight', label: 'Remains (search)', once: true });
  // boiler room under the library
  const RX0 = -55.6, RX1 = -30, RZ0 = 66, RZ1 = 80;
  B.box(RX0, F - 0.3, RZ0, RX1, F, RZ1, M.floorDark, { col: {} }); B.box(RX0, F + 4, RZ0, RX1, F + 4.3, RZ1, M.concrete, { col: {} });
  B.wallX(RZ0, RX0, RX1, F, F + 4, 0.4, M.tunnel, [{ a: -48.3, b: -45.9, top: F + H }]);
  B.wallX(RZ1, RX0, RX1, F, F + 4, 0.4, M.tunnel, [{ a: -42.2, b: -39.8, top: F + H }]);
  B.wallZ(RX0, RZ0, RZ1, F, F + 4, 0.4, M.tunnel); B.wallZ(RX1, RZ0, RZ1, F, F + 4, 0.4, M.tunnel, [{ a: 72.8, b: 75.2, top: F + H }]);
  B.zone('Boiler Room', RX0, RZ0, RX1, RZ1, { y0: -6, y1: -0.5, access: 'staff', underground: true, secret: true });
  B.cyl(-44, F + 1.8, 72, 1.4, 3.6, M.metalRed, 18); B.cyl(-36, F + 1.4, 72, 1.0, 2.8, M.metal, 16);
  B.box(-45.4, F, 70.6, -42.6, F + 3.6, 73.4, null, { col: {} }); B.box(-37, F, 71, -35, F + 2.8, 73, null, { col: {} });
  P.pipe(-44, F + 3.5, 66.5, -44, 79.5, 0.2, M.metal); P.pipe(-55.1, F + 3.2, 75.5, -30.5, 75.5, 0.15, M.metal);
  B.light(-40, F + 3.4, 69, 0xff8040, 4, 14, 'tunnel'); B.light(-50, F + 3.4, 77, 0xff8040, 3, 12, 'tunnel');
  for (const [x, z] of [[-50, 68], [-32, 78], [-50, 77], [-40, 69], [-40, 78.5], [-34, 74]]) B.nav(x, F, z, 'tunnel');
  B.act({ x: -33, y: F + 1, z: 68, kind: 'container', loot: ['tape', 'wire', 'battery', 'scrap'], label: 'Old toolbox' });
  B.act({ x: -54.8, y: F + 1, z: 72, kind: 'note', note: 'ray_1974', label: 'Faded work order (1974)' });
  P.crate(-53.5, F, 68, 1); P.crate(-53.5, F + 1, 68, 0.8); P.barrel(-32, F, 79, M.metal);
  // the storm drain: south under the wall and fence to the river
  seg(-41, 80, -41, 128, { dark: true });
  W.grate = B.act({ x: -41, y: F + 1, z: 94.4, kind: 'grate', label: 'Rusted iron grate', r: 1.8 });
  W.grateCol = addCollider([-42.2, F, 94.9], [-39.8, F + H, 95.1], { seeThrough: true });
  W.grateBars = []; for (let x = -42.1; x < -39.8; x += 0.16) W.grateBars.push(x);
  B.zone('Storm Drain', -43, 80, -39, 167, { y0: -6, y1: 2, access: 'staff', underground: true, secret: true, drain: true });
  seg(-41, 128, -41, 136, { h: 1.25, dark: true });
  B.box(-42.5, F + 1.55, 128, -39.5, F + H + 0.3, 136, M.tunnel, { col: false });
  for (let i = 0; i < 5; i++) B.mesh(new THREE.DodecahedronGeometry(0.3 + rng() * 0.25, 0), M.rock, -41.8 + rng() * 1.6, F + 0.2, 128.5 + i * 1.5, rng() * 3, rng() * 3);
  seg(-41, 136, -41, 150, { dark: true });
  B.light(-41, F + 2, 140, 0x406080, 1.2, 10, 'tunnel');
  const outF = -1.0, N = 16;
  for (let k = 0; k < N; k++) {
    const z0 = 150 + k, top = F + (outF - F) * (k + 1) / N;
    B.box(-42.2, F - 0.3, z0, -39.8, top, z0 + 1, M.tunnel, { col: {} });
    B.box(-42.5, F, z0, -42.2, top + H, z0 + 1, M.tunnel, { col: {} }); B.box(-39.8, F, z0, -39.5, top + H, z0 + 1, M.tunnel, { col: {} });
    B.box(-42.5, top + H, z0, -39.5, top + H + 0.3, z0 + 1, M.tunnel, { col: {} });
    if (k % 3 === 0) B.nav(-41, top, z0 + 0.5, 'tunnel');
  }
  B.mesh(new THREE.TorusGeometry(1.5, 0.3, 8, 18, Math.PI), M.concrete, -41, outF + 0.6, 166, 0, 0, 0);
  W.outfall = { x: -41, y: outF, z: 167 };
  W.terrainCuts = [[96.6, 40, 99.4, 50, 9, 9, 40, 50], [-42.6, 140, -39.4, 166.3, F + H + 0.3, outF + H + 0.3, 150, 166]];
  // T4: boiler room east to the medical basement
  seg(-30, 74, 86.2, 74);
  seg(87.4, 75.2, 87.4, 52, { gapsNeg: [[72.8, 75.2]] }); B.box(86.2, F, 75.2, 88.6, F + H, 75.5, M.tunnel, { col: {} });
  B.zone('East Utility Tunnel', -30, 72, 89, 76, { y0: -6, y1: -1, access: 'staff', underground: true, secret: true });
  B.zone('East Utility Tunnel', 86, 52, 89, 76, { y0: -6, y1: -1, access: 'staff', underground: true, secret: true });
  W.tunnelGate = makeDoor(87.4, F, 60, 'x', 2.4, 2.6, 'gate', { name: 'Tunnel Gate', locked: 'maintkey', mat: M.bars });
  B.act({ x: 20, y: F + 0.5, z: 73.3, kind: 'container', loot: ['cigarettes', 'lighter', 'phone'], label: 'Hidden smuggler stash' });
  P.graffiti(['L.M. CREW', 'NO SNITCHES'], 30, F + 1.2, 72.85, 0, '#e0c040');
}

function medicalBasement() {
  const F = -5, X0 = 76, X1 = 96.5, Z0 = 34, Z1 = 52;
  B.box(X0, F - 0.3, Z0, X1, F, Z1, M.floorDark, { col: {} });
  B.wallX(Z0, X0, 99.6, F, 0, 0.4, M.blockWhite);
  B.wallX(Z1, X0, 99.6, F, 0, 0.4, M.blockWhite, [{ a: 86.2, b: 88.6, top: F + 2.6 }]);
  B.wallZ(X0, Z0, Z1, F, 0, 0.4, M.blockWhite);
  B.wallZ(X1, Z0, Z1, F, -0.1, 0.2, M.blockWhite, [{ a: 37.8, b: 39.8, top: F + 2.4 }]);
  B.box(X0, -0.4, Z0, X1, -0.3, Z1, M.white, { col: false });
  B.zone('Medical Basement', X0, Z0, 99.6, Z1, { y0: -6, y1: -0.5, access: 'staff', underground: true, indoor: true });
  for (let i = 0; i < 6; i++) { B.box(77 + i * 1.1, F, 34.3, 78 + i * 1.1, F + 2, 35, M.steel, { col: {} }); }
  B.box(82, F, 41, 84.5, F + 0.9, 42.2, M.steel, { col: { vault: true } }); B.box(82.2, F + 0.9, 41.1, 84.3, F + 1.15, 42.1, M.linen, { col: false });
  for (let i = 0; i < 6; i++) P.filing(90 + (i % 3) * 0.6, F, 48.5 + Math.floor(i / 3) * 0, 0);
  P.shelving(80, F, 50.5, 0, 5, 2.2); P.desk(88, F, 44, Math.PI / 2, false);
  B.act({ x: 88, y: F + 1, z: 44, kind: 'evidence', item: 'autopsy', label: 'Archived autopsy files', once: true });
  B.light(86, -0.8, 43, 0xd8ffe8, 3, 14, 'tunnel'); B.box(85.5, -0.42, 42.8, 86.5, -0.4, 43.2, M.lampCold, { col: false, cast: false });
  B.light(80, -0.8, 48, 0xd8ffe8, 1.5, 10, 'tunnel');
  for (const [x, z] of [[80, 38], [88, 38], [92, 46], [80, 46], [87.4, 50.5], [98, 38.5]]) B.nav(x, F, z, 'basement');
  P.puddle(85, F + 0.01, 38, 2, 1.5);
}

function outside(W) {
  // road north from gate
  const rg = new THREE.PlaneGeometry(9, 300, 1, 60); rg.rotateX(-Math.PI / 2);
  const rp = rg.attributes.position, ruv = rg.attributes.uv; for (let i = 0; i < rp.count; i++) { const x = rp.getX(i) + 4, z = rp.getZ(i) - 250; rp.setX(i, x); rp.setZ(i, z); rp.setY(i, terrainHeight(x, z) + 0.03); ruv.setXY(i, x, z); }
  rg.computeVertexNormals(); B.geo(rg, M.road, false);
  for (let z = -140; z > -390; z -= 30) P.pole(9.5, z, 8, terrainHeight(9.5, z));
  // perimeter road around the fence
  for (const [x0, z0, x1, z1] of [[-128, -108, 128, -101], [-128, 101, 128, 108], [-128, -108, -121, 108], [121, -108, 128, 108]]) B.box(x0, -0.05, z0, x1, 0.03, z1, M.asphalt, { col: false, cast: false });
  P.sign('ASHGROVE STATE PENITENTIARY\nDEPARTMENT OF CORRECTIONS', 12, 2.2 + terrainHeight(12, -150), -150, Math.PI, 4, 1.2, { bg: '#13301e', fg: '#e8e8d8' });
  B.box(11.9, terrainHeight(12, -150), -150.2, 12.1, terrainHeight(12, -150) + 1.6, -150.1, M.metal, { col: {} });
  // river
  const wg = new THREE.PlaneGeometry(800, 44, 1, 1); wg.rotateX(-Math.PI / 2);
  W.water = new THREE.Mesh(wg, M.water); W.water.position.set(0, -1.7, RIVER_Z); W.water.receiveShadow = true; scene.add(W.water);
  W.waterLevel = -1.7;
  // bridge over the river on the east
  B.box(150, 0.6, RIVER_Z - 26, 158, 1.0, RIVER_Z + 26, M.concrete, { col: {} });
  for (const s of [150, 158]) B.box(s - 0.15, 1.0, RIVER_Z - 26, s + 0.15, 1.9, RIVER_Z + 26, M.concrete, { col: { vault: true } });
  for (const z of [RIVER_Z - 10, RIVER_Z + 10]) B.box(152, -4, z - 1, 156, 0.6, z + 1, M.concrete, { col: {} });
  // storm outfall rocks
  for (let i = 0; i < 18; i++) { const x = -41 + (rng() - 0.5) * 14, z = 164 + rng() * 8; B.mesh(new THREE.DodecahedronGeometry(0.4 + rng() * 0.8, 0), M.rock, x, terrainHeight(x, z), z, rng() * 3, rng() * 3); }
  // trees (instanced)
  const trunks = [], crowns = [];
  setSeed(99);
  for (let i = 0; i < 1400; i++) {
    const x = (rng() - 0.5) * 740, z = (rng() - 0.5) * 740;
    if (Math.abs(x) < 136 && Math.abs(z) < 116) continue;
    if (Math.abs(x - 4) < 14 && z < -100) continue;
    if (Math.abs(z - RIVER_Z) < 16) continue;
    if (x > -40 && x < 40 && z < -100 && z > -136) continue;
    if (Math.abs(x - 154) < 10 && Math.abs(z - RIVER_Z) < 40) continue;
    const s = 0.7 + rng() * 0.8, y = terrainHeight(x, z);
    trunks.push([x, y, z, s]); crowns.push([x, y, z, s, rng()]);
    if (rng() < 0.15) addCollider([x - 0.3, y, z - 0.3], [x + 0.3, y + 6, z + 0.3], { tree: true });
  }
  const tGeo = new THREE.CylinderGeometry(0.15, 0.3, 6, 6); tGeo.translate(0, 3, 0);
  const cGeo = new THREE.ConeGeometry(2.2, 5.5, 7); cGeo.translate(0, 6.5, 0);
  const cGeo2 = new THREE.ConeGeometry(1.7, 4.5, 7); cGeo2.translate(0, 9, 0);
  const cGeoM = mergeGeometries([cGeo, cGeo2]);
  const ti = new THREE.InstancedMesh(tGeo, M.bark, trunks.length), ci = new THREE.InstancedMesh(cGeoM, M.foliage, crowns.length);
  const m4 = new THREE.Matrix4(), q = new THREE.Quaternion();
  trunks.forEach(([x, y, z, s], i) => { m4.compose(new THREE.Vector3(x, y, z), q.setFromEuler(new THREE.Euler(0, i, 0)), new THREE.Vector3(s, s, s)); ti.setMatrixAt(i, m4); ci.setMatrixAt(i, m4); ci.setColorAt(i, new THREE.Color().setHSL(0.24 + crowns[i][4] * 0.06, 0.35, 0.16 + crowns[i][4] * 0.08)); });
  ti.castShadow = ci.castShadow = true; ti.receiveShadow = ci.receiveShadow = true; scene.add(ti, ci);
  // rocks & shrubs
  for (let i = 0; i < 160; i++) { const x = (rng() - 0.5) * 600, z = (rng() - 0.5) * 600; if (Math.abs(x) < 130 && Math.abs(z) < 112) continue; B.mesh(new THREE.DodecahedronGeometry(0.4 + rng() * 1.2, 0), M.rock, x, terrainHeight(x, z), z, rng() * 3, rng() * 3); }
  // gas station / diner landmark to the north-east
  const gx = 40, gz = -230, gy = terrainHeight(gx, gz);
  B.box(gx - 12, gy - 0.1, gz - 10, gx + 12, gy + 0.05, gz + 10, M.asphalt, { col: false, cast: false });
  B.box(gx + 2, gy, gz - 6, gx + 12, gy + 4, gz + 4, M.brick, { col: {} }); B.box(gx + 1.8, gy + 4, gz - 6.2, gx + 12.2, gy + 4.4, gz + 4.2, M.roof, { col: {} });
  B.box(gx + 1.98, gy + 1, gz - 4, gx + 2.0, gy + 2.6, gz + 2, M.lampOn, { col: false, cast: false });
  B.box(gx - 10, gy + 4.5, gz - 4, gx - 2, gy + 5, gz + 4, M.white, { col: false }); for (const [dx, dz] of [[-9, -3], [-3, -3], [-9, 3], [-3, 3]]) B.box(gx + dx - 0.2, gy, gz + dz - 0.2, gx + dx + 0.2, gy + 4.5, gz + dz + 0.2, M.white, { col: {} });
  B.light(gx - 6, gy + 4.2, gz, 0xfff0d0, 12, 20, 'pole'); B.light(gx + 6, gy + 3, gz - 7, 0xff4040, 3, 8, 'pole');
  P.sign("MAE'S DINER · GAS", gx + 2, gy + 5.4, gz - 1, -Math.PI / 2, 5, 1, { bg: '#7a1010', fg: '#fff0c0' });
  P.car(gx - 6, gz, 0, 0x6a2a10);
  B.zone("Mae's Diner", gx - 14, gz - 12, gx + 14, gz + 12, { outer: true, freedom: true });
  // decayed farmhouse west
  const fx = -220, fz = -40, fy = terrainHeight(fx, fz);
  B.box(fx - 6, fy, fz - 5, fx + 6, fy + 4, fz - 4.7, M.woodDark, { col: {} }); B.box(fx - 6, fy, fz + 4.7, fx + 6, fy + 4, fz + 5, M.woodDark, { col: {} });
  B.box(fx - 6, fy, fz - 5, fx - 5.7, fy + 4, fz + 5, M.woodDark, { col: {} }); B.box(fx + 5.7, fy, fz - 5, fx + 6, fy + 4, fz + 1, M.woodDark, { col: {} });
  B.mesh(new THREE.ConeGeometry(9, 3, 4), M.roof, fx, fy + 5.5, fz, Math.PI / 4);
  B.zone('Abandoned Farmhouse', fx - 8, fz - 8, fx + 8, fz + 8, { outer: true, freedom: true });
  B.zone('Outside the Walls', -400, -400, 400, 400, { outer: true, priority: -5 });
  B.zone('Big Muddy River', -400, RIVER_Z - 20, 400, RIVER_Z + 20, { outer: true, priority: -4 });
  B.zone('Pine Forest', -400, -400, 400, 400, { outer: true, priority: -6 });
}
