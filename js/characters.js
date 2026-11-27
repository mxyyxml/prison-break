// Procedural humans: sculpted heads, skinned bodies (3 draw calls each), procedural animation.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { clothTexture, SKIN_DETAIL } from './textures.js';

let MATS = null;
function mats() {
  if (MATS) return MATS;
  const sd = SKIN_DETAIL.get(), cloth = clothTexture([255, 255, 255]);
  sd.normalMap.repeat.set(6, 6); cloth.normalMap.repeat.set(6, 6);
  MATS = {
    skin: new THREE.MeshPhysicalMaterial({ vertexColors: true, roughness: 0.5, metalness: 0, normalMap: sd.normalMap, normalScale: new THREE.Vector2(0.35, 0.35), sheen: 0.5, sheenRoughness: 0.5, sheenColor: new THREE.Color(0x6a2a1a), clearcoat: 0.08, clearcoatRoughness: 0.5, specularIntensity: 0.55 }),
    cloth: new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.88, metalness: 0, normalMap: cloth.normalMap, normalScale: new THREE.Vector2(0.7, 0.7) }),
    gloss: new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.08, metalness: 0.15 }),
  };
  return MATS;
}

const g = (x, s) => Math.exp(-(x * x) / (2 * s * s));
const C = h => new THREE.Color(h);

// Bone layout (bind pose, metres, character faces +z, left = +x)
const BONES = [
  ['hips', null, [0, 0.98, 0]], ['spine', 'hips', [0, 0.12, 0]], ['chest', 'spine', [0, 0.18, 0]], ['neck', 'chest', [0, 0.24, 0]], ['head', 'neck', [0, 0.1, 0.01]],
  ['jaw', 'head', [0, 0.06, 0.02]], ['lids', 'head', [0, 0.132, 0.075]],
  ['armL', 'chest', [0.19, 0.18, -0.01]], ['foreL', 'armL', [0, -0.3, 0]], ['handL', 'foreL', [0, -0.27, 0]],
  ['armR', 'chest', [-0.19, 0.18, -0.01]], ['foreR', 'armR', [0, -0.3, 0]], ['handR', 'foreR', [0, -0.27, 0]],
  ['legL', 'hips', [0.095, -0.06, 0]], ['shinL', 'legL', [0, -0.44, 0]], ['footL', 'shinL', [0, -0.43, 0]],
  ['legR', 'hips', [-0.095, -0.06, 0]], ['shinR', 'legR', [0, -0.44, 0]], ['footR', 'shinR', [0, -0.43, 0]],
];
const BI = Object.fromEntries(BONES.map((b, i) => [b[0], i]));
const WORLD = {}; { for (const [n, p, o] of BONES) WORLD[n] = p ? WORLD[p].map((v, i) => v + o[i]) : o; }

// Part helpers: each part = {geo, mat:'skin'|'cloth'|'gloss'}; per-vertex colour & skin weights via callbacks
function finalize(geo, colorFn, weightFn) {
  const p = geo.attributes.position, n = p.count;
  const col = new Float32Array(n * 3), si = new Uint16Array(n * 4), sw = new Float32Array(n * 4);
  const v = new THREE.Vector3();
  for (let i = 0; i < n; i++) {
    v.fromBufferAttribute(p, i);
    const c = colorFn(v); col[i * 3] = c.r; col[i * 3 + 1] = c.g; col[i * 3 + 2] = c.b;
    const w = weightFn(v); // [[bone, weight], ...]
    for (let k = 0; k < 4; k++) { si[i * 4 + k] = w[k] ? BI[w[k][0]] : 0; sw[i * 4 + k] = w[k] ? w[k][1] : 0; }
  }
  geo.setAttribute('color', new THREE.BufferAttribute(col, 3));
  geo.setAttribute('skinIndex', new THREE.Uint16BufferAttribute(si, 4));
  geo.setAttribute('skinWeight', new THREE.BufferAttribute(sw, 4));
  if (!geo.index) geo.setIndex([...Array(n).keys()]);
  for (const k of Object.keys(geo.attributes)) if (!['position', 'normal', 'uv', 'color', 'skinIndex', 'skinWeight'].includes(k)) geo.deleteAttribute(k);
  return geo;
}
const blend = (a, b, t) => t <= 0 ? [[a, 1]] : t >= 1 ? [[b, 1]] : [[a, 1 - t], [b, t]];
const sat = x => Math.max(0, Math.min(1, x));

// Elliptical loft along +y: rings [y, rx, rz, zoff]
function loft(rings, seg = 20, capBottom = true, capTop = false) {
  const pos = [], uv = [], idx = [];
  rings.forEach(([y, rx, rz, zo = 0], r) => {
    for (let s = 0; s <= seg; s++) { const a = s / seg * Math.PI * 2; pos.push(Math.sin(a) * rx, y, Math.cos(a) * rz + zo); uv.push(s / seg, r / (rings.length - 1)); }
  });
  for (let r = 0; r < rings.length - 1; r++) for (let s = 0; s < seg; s++) { const a = r * (seg + 1) + s, b = a + seg + 1; idx.push(a, b, a + 1, b, b + 1, a + 1); }
  const addCap = (r, flip) => { const [y, , , zo = 0] = rings[r], c = pos.length / 3; pos.push(0, y, zo); uv.push(0.5, 0.5); for (let s = 0; s < seg; s++) { const a = r * (seg + 1) + s; flip ? idx.push(c, a + 1, a) : idx.push(c, a, a + 1); } };
  if (capBottom) addCap(0, false); if (capTop) addCap(rings.length - 1, true);
  const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); geo.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2)); geo.setIndex(idx); geo.computeVertexNormals(); return geo;
}
// Tapered limb from a (top) to b (bottom) along -y in bind pose
function limb(top, len, r0, r1, seg = 12, bulge = 0) {
  const rings = []; const N = 7;
  for (let i = 0; i <= N; i++) { const t = i / N, r = (r0 + (r1 - r0) * t) * (1 + bulge * Math.sin(t * Math.PI)); rings.push([-t * len, r, r * 0.92]); }
  rings[0][1] *= 0.9; rings[0][2] *= 0.9;
  const geo = loft(rings.reverse(), seg, true, true); geo.translate(top[0], top[1], top[2]); return geo;
}

// --- head sculpt -------------------------------------------------------------
function sculpt(d, F) { // d: unit direction. returns radial multiplier and extra z
  const { x, y, z } = d; let r = 1, dz = 0, dx = 0;
  if (y > 0.1 && z < 0.2) r += 0.06 * y * (0.2 - z);                                     // cranium
  if (y < -0.15) { const k = sat((-y - 0.15) / 0.8); dx -= x * k * (0.34 - F.jaw * 0.22); }  // jaw taper
  if (y < -0.55 && z > 0.2) dz += 0.1 * F.chin * sat((-y - 0.55) / 0.3) * z;                // chin
  if (z > 0.45) dz -= 0.08 * (z - 0.45);                                                    // flatter face
  if (z > 0.55) {
    for (const s of [-1, 1]) { const e = g(x - s * 0.4, 0.15) * g(y - 0.18, 0.11); dz -= 0.13 * e * F.eyeDepth; }
    dz += 0.07 * F.brow * g(y - 0.36, 0.07) * g(Math.abs(x) - 0.35, 0.25);
    const ny = y; // nose: bridge y 0.25 -> tip -0.12
    const tt = sat((0.28 - ny) / 0.42), prof = (0.05 + 0.22 * Math.pow(tt, 1.6)) * F.noseLen * (ny < -0.16 ? g(ny + 0.16, 0.05) : 1);
    const w = (0.07 + 0.14 * tt) * F.noseWidth;
    if (ny < 0.3 && ny > -0.3) dz += prof * g(x, w * 0.65);
    if (ny < -0.05 && ny > -0.26) dz += 0.06 * F.noseWidth * g(Math.abs(x) - w * 0.9, 0.05) * g(ny + 0.15, 0.05); // nostril wings
    const lip = F.lips;
    dz += 0.075 * lip * g(y + 0.33, 0.045) * g(x, 0.24); dz += 0.085 * lip * g(y + 0.47, 0.05) * g(x, 0.22);
    dz -= 0.04 * g(y + 0.4, 0.016) * g(x, 0.26);
    dz -= 0.03 * g(y + 0.56, 0.04) * g(x, 0.2);
  }
  if (z > 0.2) { const ck = g(Math.abs(x) - 0.62, 0.16) * g(y - 0.02, 0.14); dx += Math.sign(x) * 0.06 * F.cheek * ck; dz += 0.03 * F.cheek * ck; }
  return { r, dx, dz };
}
const HEAD_S = [0.079, 0.112, 0.099];
function sculptedSphere(F, wSeg, hSeg, scaleMul = 1, filter = null) {
  const geo = new THREE.SphereGeometry(1, wSeg, hSeg), p = geo.attributes.position, d = new THREE.Vector3();
  for (let i = 0; i < p.count; i++) {
    d.fromBufferAttribute(p, i).normalize();
    const s = sculpt(d, F); let m = scaleMul;
    if (filter) m = filter(d, m);
    p.setXYZ(i, (d.x * s.r + s.dx) * HEAD_S[0] * F.width * m, d.y * s.r * HEAD_S[1] * m, (d.z * s.r + s.dz) * HEAD_S[2] * m);
  }
  geo.computeVertexNormals(); return geo;
}

// --- outfits -----------------------------------------------------------------
const OUTFITS = {
  inmate: { top: '#c8571c', bottom: '#c8571c', shoes: '#c9c6bd', sleeve: 'short' },
  inmateTee: { top: '#d8d6cf', bottom: '#c8571c', shoes: '#c9c6bd', sleeve: 'short' },
  inmateKhaki: { top: '#8d7b55', bottom: '#8d7b55', shoes: '#c9c6bd', sleeve: 'short' },
  guard: { top: '#1d2838', bottom: '#15171b', shoes: '#0d0d0d', sleeve: 'short', belt: true, badge: true },
  captain: { top: '#e8e4da', bottom: '#15171b', shoes: '#0d0d0d', sleeve: 'long', belt: true, badge: true },
  doctor: { top: '#eeeeea', bottom: '#3a4a5a', shoes: '#202020', sleeve: 'long', coat: true },
  suit: { top: '#26262c', bottom: '#26262c', shoes: '#101010', sleeve: 'long', tie: true },
  civilian: { top: '#4a5a3a', bottom: '#2a3040', shoes: '#3a2a1a', sleeve: 'long' },
};

export function buildCharacter(def) {
  const F = { jaw: 1, chin: 0.5, eyeDepth: 1, brow: 1, noseLen: 1, noseWidth: 1, lips: 1, cheek: 1, width: 1, ...def.face };
  const O = { ...OUTFITS[def.outfit || 'inmate'], ...(def.colors || {}) };
  const skin = C(def.skin || '#5b3a26'), lipC = skin.clone().multiplyScalar(0.72).lerp(C('#5a2020'), 0.18);
  const top = C(O.top), bottom = C(O.bottom), shoes = C(O.shoes), hairC = C(def.hairColor || '#0e0b09');
  const build = def.build || 1, mus = def.muscle || 1;
  const parts = { skin: [], cloth: [], gloss: [] };
  const add = (k, geo, colorFn, wFn) => parts[k].push(finalize(geo, typeof colorFn === 'function' ? colorFn : () => colorFn, typeof wFn === 'function' ? wFn : () => [[wFn, 1]]));

  // torso
  const b = build, m = mus;
  const rings = [[0.83, 0.13 * b, 0.1 * b], [0.88, 0.165 * b, 0.115 * b], [0.96, 0.17 * b, 0.12 * b, 0.005], [1.04, 0.158 * b, 0.112 * b, 0.01], [1.12, 0.15 * b * (0.9 + 0.1 * b), 0.11 * b, 0.012], [1.2, 0.158 * m, 0.117 * Math.max(b, m), 0.015], [1.28, 0.175 * m, 0.128 * m, 0.02], [1.36, 0.188 * m, 0.126 * m, 0.012], [1.42, 0.2 * m, 0.115 * m, 0.004], [1.46, 0.198 * m, 0.1, -0.004], [1.495, 0.17 * m, 0.088, -0.006], [1.525, 0.12 * m, 0.075, -0.002], [1.55, 0.068 * m, 0.064, 0.004]];
  const torso = loft(rings, 24, true, false);
  const waistY = 1.0;
  add('cloth', torso, v => {
    if (v.y > 1.44 && v.z > 0.02 && Math.abs(v.x) < 0.06 + (v.y - 1.44) * 0.5 && !O.tie) return skin; // collar V
    if (O.coat) return top;
    if (O.belt && v.y > 0.955 && v.y < 1.005) return C('#0a0a0a');
    return v.y < waistY ? bottom : top;
  }, v => v.y < 1.02 ? [['hips', 1]] : v.y < 1.2 ? blend('hips', 'spine', (v.y - 1.02) / 0.18) : v.y < 1.36 ? blend('spine', 'chest', (v.y - 1.2) / 0.16) : [['chest', 1]]);
  // neck
  const neck = limb([0, 1.67, 0.008], 0.16, 0.058, 0.066 * m, 14); add('skin', neck, skin, v => v.y < 1.56 ? blend('chest', 'neck', (v.y - 1.5) / 0.06) : v.y > 1.64 ? blend('neck', 'head', (v.y - 1.64) / 0.04) : [['neck', 1]]);

  // head
  const hc = [0, WORLD.head[1] + 0.105, WORLD.head[2] + 0.005];
  const hgeo = sculptedSphere(F, 44, 34); hgeo.translate(...hc);
  const beardZone = (d) => d.y < -0.08 && d.z > -0.35 && !(d.z > 0.6 && d.y > -0.55 && d.y < -0.22 && Math.abs(d.x) < 0.3);
  const jawW = v => { const ly = (v.y - hc[1]) / HEAD_S[1]; return ly < -0.42 && (v.z - hc[2]) > -0.02 ? blend('head', 'jaw', sat((-0.42 - ly) / 0.12)) : [['head', 1]]; };
  add('skin', hgeo, v => {
    const d = new THREE.Vector3(v.x - hc[0], (v.y - hc[1]) / HEAD_S[1] * HEAD_S[0], v.z - hc[2]).normalize();
    const ly = (v.y - hc[1]) / HEAD_S[1], lx = (v.x - hc[0]) / (HEAD_S[0] * F.width), lz = (v.z - hc[2]) / HEAD_S[2];
    let c = skin.clone();
    if (lz > 0.6 && ly < -0.28 && ly > -0.56 && Math.abs(lx) < 0.3 - Math.abs(ly + 0.4) * 0.6) c = lipC.clone();
    if (lz > 0.6 && Math.abs(ly + 0.4) < 0.018 && Math.abs(lx) < 0.25) c.multiplyScalar(0.35);
    for (const s of [-1, 1]) { const e = g(lx - s * 0.4, 0.15) * g(ly - 0.14, 0.1); c.multiplyScalar(1 - 0.25 * e); }
    if (def.beard === 'stubble' || def.beard === 'full' || def.beard === 'goatee') { if (ly < -0.12 && lz > -0.3 && !(c.equals(lipC))) c.lerp(hairC, def.beard === 'stubble' ? 0.35 : 0.5); }
    if (def.scar && lz > 0.4 && Math.abs(lx - 0.45) < 0.03 && ly > -0.2 && ly < 0.3) c.lerp(C('#d09080'), 0.5);
    if (def.hair !== 'bald' && def.hair !== 'shaved' && ly > 0.25 && !(lz > 0.55 && ly < 0.62)) c.lerp(hairC, 0.55);
    return c;
  }, jawW);
  // eyelids (skin, on lids bone)
  for (const s of [-1, 1]) {
    const lid = new THREE.SphereGeometry(0.0135, 12, 8, 0, Math.PI * 2, 0, Math.PI * 0.42);
    lid.rotateX(0.15); lid.translate(s * 0.4 * HEAD_S[0] * F.width, hc[1] + 0.2 * HEAD_S[1], hc[2] + 0.071);
    add('skin', lid, skin.clone().multiplyScalar(0.9), 'lids');
  }
  // eyes
  const iris = C(def.eyeColor || '#2a160c');
  for (const s of [-1, 1]) {
    const eg = new THREE.SphereGeometry(0.0125, 14, 10); eg.translate(s * 0.4 * HEAD_S[0] * F.width, hc[1] + 0.2 * HEAD_S[1], hc[2] + 0.07);
    const ec = new THREE.Vector3(s * 0.4 * HEAD_S[0] * F.width, hc[1] + 0.2 * HEAD_S[1], hc[2] + 0.07);
    add('gloss', eg, v => { const dz = (v.z - ec.z) / 0.0125; return dz > 0.94 ? C('#040404') : dz > 0.74 ? iris : C('#b8aca0'); }, 'head');
    // brow
    const br = new THREE.BoxGeometry(0.03, 0.006, 0.01); br.rotateZ(s * -0.18 * F.browAngle || 0); br.translate(s * 0.4 * HEAD_S[0] * F.width, hc[1] + 0.36 * HEAD_S[1], hc[2] + 0.088 + 0.004 * F.brow);
    add('cloth', br, hairC, 'head');
    const ear = new THREE.SphereGeometry(1, 10, 8); ear.scale(0.009, 0.029, 0.018); ear.translate(s * HEAD_S[0] * F.width * 0.98, hc[1] + 0.0, hc[2] - 0.01);
    add('skin', ear, skin.clone().multiplyScalar(0.92), 'head');
  }
  // hair
  const hair = def.hair || 'fade';
  if (hair !== 'bald') {
    const thick = { fade: 1.03, buzz: 1.02, shaved: 1.01, afro: 1.22, cornrows: 1.03, dreads: 1.04, slick: 1.05, curly: 1.1, grey: 1.04 }[hair] || 1.03;
    const hg = sculptedSphere(F, 36, 26, 1, (d, mm) => {
      const hairline = d.y > 0.28 - (d.z < 0 ? 0.65 * -d.z : 0) && !(d.z > 0.55 && d.y < 0.62);
      if (!hairline) return 0.85;
      let t = thick; if (hair === 'fade') t = 1.012 + 0.03 * sat((d.y - 0.5) / 0.4); if (hair === 'afro' || hair === 'curly') t = 1 + (thick - 1) * sat((d.y + 0.2) / 0.8);
      if (hair === 'cornrows') t += 0.012 * Math.max(0, Math.sin(d.x * 40));
      return t;
    }); hg.translate(...hc);
    add('cloth', hg, hairC, 'head');
    if (hair === 'dreads') for (let i = 0; i < 16; i++) { const a = Math.PI * 0.35 + i / 16 * Math.PI * 1.3; const dg = new THREE.CylinderGeometry(0.008, 0.006, 0.16 + (i % 3) * 0.03, 5); dg.translate(Math.cos(a) * 0.07, hc[1] - 0.05, -Math.sin(a) * 0.08 - 0.01); add('cloth', dg, hairC, 'head'); }
  }
  if (def.beard === 'full' || def.beard === 'goatee' || def.beard === 'mustache') {
    const bz = def.beard;
    const bg = sculptedSphere(F, 36, 26, 1, (d, mm) => {
      let inZone = bz === 'full' ? beardZone(d) && d.y > -0.98 : bz === 'goatee' ? d.z > 0.45 && d.y < -0.25 && Math.abs(d.x) < 0.3 && !(d.y > -0.55 && d.y < -0.25 && Math.abs(d.x) < 0.22 && d.y < -0.36) : d.z > 0.6 && d.y < -0.24 && d.y > -0.34 && Math.abs(d.x) < 0.3;
      if (bz === 'full' && d.z > 0.55 && d.y > -0.52 && d.y < -0.28 && Math.abs(d.x) < 0.22) inZone = false;
      return inZone ? (bz === 'full' ? 1.035 + 0.02 * sat((-d.y - 0.5) / 0.4) : 1.025) : 0.85;
    }); bg.translate(...hc);
    add('cloth', bg, hairC, jawW);
  }
  if (def.glasses) for (const s of [-1, 1]) { const ring = new THREE.TorusGeometry(0.017, 0.0022, 5, 14); ring.translate(s * 0.4 * HEAD_S[0] * F.width, hc[1] + 0.2 * HEAD_S[1], hc[2] + 0.096); add('gloss', ring, C('#111111'), 'head'); }
  if (def.cap) { const cg = new THREE.SphereGeometry(0.1, 16, 8, 0, Math.PI * 2, 0, Math.PI * 0.5); cg.scale(0.98 * F.width, 0.8, 1.05); cg.translate(hc[0], hc[1] + 0.03, hc[2] - 0.005); add('cloth', cg, top.clone().multiplyScalar(0.8), 'head'); const brim = new THREE.CylinderGeometry(0.075, 0.075, 0.008, 16, 1, false, -Math.PI / 2, Math.PI); brim.scale(1, 1, 1.1); brim.translate(hc[0], hc[1] + 0.035, hc[2] + 0.07); add('cloth', brim, top.clone().multiplyScalar(0.6), 'head'); }

  // arms
  for (const s of [-1, 1]) {
    const L = s > 0 ? 'L' : 'R', sh = WORLD['arm' + L], el = WORLD['fore' + L], wr = WORLD['hand' + L];
    const delt = new THREE.SphereGeometry(0.058 * m, 14, 10); delt.scale(0.95, 1.15, 1); delt.translate(sh[0] - s * 0.012, sh[1] - 0.045, sh[2]);
    add('cloth', delt, top, v => blend('chest', 'arm' + L, sat((sh[1] - v.y) / 0.08 + 0.3)));
    const ua = limb([sh[0], sh[1] - 0.02, sh[2]], 0.31, 0.058 * m, 0.044 * (0.8 + 0.2 * m), 12, 0.12 * m);
    const sleeveEnd = O.sleeve === 'short' ? sh[1] - 0.15 : -9;
    add(O.sleeve === 'short' ? 'skin' : 'cloth', ua, v => (v.y > sleeveEnd || O.sleeve !== 'short') ? top : (def.tattoo && s > 0 && v.y < sh[1] - 0.18 ? skin.clone().lerp(C('#1a2028'), 0.45) : skin),
      v => v.y > sh[1] - 0.06 ? blend('chest', 'arm' + L, sat((sh[1] - v.y) / 0.06)) : v.y < el[1] + 0.03 ? blend('arm' + L, 'fore' + L, sat((el[1] + 0.03 - v.y) / 0.06)) : [['arm' + L, 1]]);
    if (O.sleeve === 'short') { const cuff = limb([sh[0], sh[1] - 0.02, sh[2]], 0.14, 0.063 * m, 0.054 * m, 12); add('cloth', cuff, top, v => v.y > sh[1] - 0.06 ? blend('chest', 'arm' + L, 0.7) : [['arm' + L, 1]]); }
    const fa = limb([el[0], el[1] + 0.01, el[2]], 0.27, 0.044 * (0.8 + 0.2 * m), 0.032, 12, 0.08 * m);
    add(O.sleeve === 'long' ? 'cloth' : 'skin', fa, O.sleeve === 'long' ? top : skin, v => v.y > el[1] - 0.03 ? blend('arm' + L, 'fore' + L, sat((el[1] + 0.03 - v.y) / 0.06)) : v.y < wr[1] + 0.02 ? blend('fore' + L, 'hand' + L, sat((wr[1] + 0.02 - v.y) / 0.04)) : [['fore' + L, 1]]);
    if (O.sleeve === 'long') { const wrist = limb([wr[0], wr[1] + 0.03, wr[2]], 0.04, 0.03, 0.028, 10); add('skin', wrist, skin, 'hand' + L); }
    const hand = new THREE.SphereGeometry(1, 12, 10); hand.scale(0.026, 0.06, 0.045); hand.translate(wr[0], wr[1] - 0.055, wr[2] + 0.005);
    add('skin', hand, skin, 'hand' + L);
    const fing = new THREE.BoxGeometry(0.045, 0.07, 0.022); fing.translate(wr[0], wr[1] - 0.115, wr[2] + 0.005); add('skin', fing, skin, 'hand' + L);
    const thumb = new THREE.CylinderGeometry(0.01, 0.009, 0.055, 6); thumb.rotateX(0.5); thumb.translate(wr[0] - s * 0.005, wr[1] - 0.07, wr[2] + 0.04); add('skin', thumb, skin, 'hand' + L);
  }
  // legs
  for (const s of [-1, 1]) {
    const L = s > 0 ? 'L' : 'R', hp = WORLD['leg' + L], kn = WORLD['shin' + L], an = WORLD['foot' + L];
    const th = limb([hp[0] * 0.95, hp[1] + 0.08, hp[2]], 0.52, 0.1 * b, 0.06, 16, 0.05);
    add('cloth', th, bottom, v => v.y > hp[1] - 0.04 ? blend('hips', 'leg' + L, sat((hp[1] + 0.06 - v.y) / 0.1)) : v.y < kn[1] + 0.04 ? blend('leg' + L, 'shin' + L, sat((kn[1] + 0.04 - v.y) / 0.08)) : [['leg' + L, 1]]);
    const sn = limb([kn[0], kn[1] + 0.02, kn[2]], 0.42, 0.058, 0.044, 12, 0.1);
    add('cloth', sn, v => v.y < an[1] + 0.05 && O.shoes ? shoes.clone().lerp(bottom, 0.3) : bottom, v => v.y > kn[1] - 0.03 ? blend('leg' + L, 'shin' + L, sat((kn[1] + 0.03 - v.y) / 0.06)) : v.y < an[1] + 0.03 ? blend('shin' + L, 'foot' + L, 0.5) : [['shin' + L, 1]]);
    const foot = new THREE.BoxGeometry(0.1, 0.08, 0.26, 2, 1, 3); const fp = foot.attributes.position;
    for (let i = 0; i < fp.count; i++) { const z = fp.getZ(i), y = fp.getY(i); if (z > 0.06) { fp.setY(i, y * 0.75 - 0.01); fp.setX(i, fp.getX(i) * 0.9); } }
    foot.computeVertexNormals(); foot.translate(an[0], an[1] - 0.02, an[2] + 0.06);
    add('cloth', foot, shoes, 'foot' + L);
  }
  // outfit extras
  if (O.belt) {
    const belt = loft([[0.955, 0.175 * b, 0.125 * b, 0.005], [1.005, 0.172 * b, 0.122 * b, 0.007]], 24, false, false); add('cloth', belt, C('#0a0a0a'), 'hips');
    const radio = new THREE.BoxGeometry(0.05, 0.09, 0.03); radio.translate(0.08, 1.36, 0.125 * m + 0.01); add('gloss', radio, C('#151515'), 'chest');
    const baton = new THREE.CylinderGeometry(0.016, 0.016, 0.5, 6); baton.translate(-0.19 * b, 0.82, 0.02); add('gloss', baton, C('#111111'), 'hips');
    const holster = new THREE.BoxGeometry(0.04, 0.12, 0.07); holster.translate(0.18 * b, 0.93, 0.0); add('cloth', holster, C('#111111'), 'hips');
    for (const s of [-1, 1]) { const patch = new THREE.BoxGeometry(0.004, 0.05, 0.04); patch.translate(s * (0.245 * m), 1.47, 0); add('cloth', patch, C('#8a7020'), s > 0 ? 'armL' : 'armR'); }
  }
  if (O.badge) { const bd = new THREE.CylinderGeometry(0.018, 0.018, 0.004, 6); bd.rotateX(Math.PI / 2); bd.translate(-0.08, 1.36, 0.125 * m + 0.004); add('gloss', bd, C('#c8a040'), 'chest'); }
  if (O.tie) { const tie = new THREE.BoxGeometry(0.035, 0.32, 0.01); tie.translate(0, 1.36, 0.125 * m + 0.006); add('cloth', tie, C('#5a1010'), v => v.y > 1.28 ? [['chest', 1]] : [['spine', 1]]); }
  if (O.coat) { const coat = loft([[0.55, 0.19 * b, 0.15 * b], [0.8, 0.19 * b, 0.14 * b], [1.0, 0.18 * b, 0.13 * b, 0.01]], 22, false, false); add('cloth', coat, top, v => v.y > 0.9 ? [['hips', 1]] : [['hips', 1]]); }
  if (def.outfit && def.outfit.startsWith('inmate')) { const num = new THREE.BoxGeometry(0.08, 0.02, 0.003); num.translate(0.09, 1.34, 0.128 * m); add('cloth', num, C('#e8e8e0'), 'chest'); }

  // assemble
  const M = mats(), groups = [];
  const merged = [];
  for (const k of ['skin', 'cloth', 'gloss']) if (parts[k].length) { merged.push(mergeGeometries(parts[k], false)); groups.push(M[k]); }
  const geo = mergeGeometries(merged, true);
  merged.forEach(x => x.dispose()); Object.values(parts).flat().forEach(x => x.dispose());
  const bones = {}, boneList = [];
  for (const [n, p, o] of BONES) { const bn = new THREE.Bone(); bn.name = n; bn.position.set(...o); bones[n] = bn; boneList.push(bn); if (p) bones[p].add(bn); }
  bones.lids.rotation.x = -0.0;
  const mesh = new THREE.SkinnedMesh(geo, groups);
  mesh.add(bones.hips); mesh.bind(new THREE.Skeleton(boneList));
  mesh.castShadow = true; mesh.receiveShadow = true; mesh.frustumCulled = false;
  const root = new THREE.Group(); root.add(mesh);
  const sc = (def.height || 1.8) / 1.8; mesh.scale.setScalar(sc);
  return { root, mesh, bones, scale: sc, anim: new Animator(bones, mesh), def };
}

// --- procedural animation ------------------------------------------------------
const ZERO = ['hips', 'spine', 'chest', 'neck', 'head', 'jaw', 'lids', 'armL', 'foreL', 'handL', 'armR', 'foreR', 'handR', 'legL', 'shinL', 'footL', 'legR', 'shinR', 'footR'];
export class Animator {
  constructor(bones, mesh) {
    this.b = bones; this.mesh = mesh; this.phase = Math.random() * 6; this.t = Math.random() * 100;
    this.speed = 0; this.crouch = 0; this.action = null; this.actT = 0; this.actDur = 0; this.overlay = null; this.ovT = 0; this.ovDur = 0;
    this.blockW = 0; this.hitT = 9; this.hitDir = 1; this.talk = 0; this.lookYaw = 0; this.lookPitch = 0; this.blink = 3; this.state = 'stand'; this.stateW = {}; this.limp = 0; this.air = 0; this.hipsY = 0;
    this.pose = Object.fromEntries(ZERO.map(n => [n, [0, 0, 0]]));
  }
  play(action, dur) { this.action = action; this.actT = 0; this.actDur = dur; }
  overlayPlay(o, dur) { this.overlay = o; this.ovT = 0; this.ovDur = dur; }
  hit(dir = 1) { this.hitT = 0; this.hitDir = dir; }
  update(dt) {
    const P = this.pose, b = this.b; this.t += dt;
    for (const n of ZERO) { P[n][0] = 0; P[n][1] = 0; P[n][2] = 0; }
    let hy = 0; this.lie = null;
    const sp = this.speed, run = sat((sp - 3) / 2.5), walk = sat(sp / 1.4), cr = this.crouch;
    this.phase += dt * (sp < 0.05 ? 0 : (2.2 + sp * 1.55) * (1 - cr * 0.25));
    const p = this.phase;
    const st = this.state;
    if (st === 'stand' || st === 'walk') {
      // idle breathing
      const br = Math.sin(this.t * 1.6);
      P.chest[0] += br * 0.015; P.armL[2] += 0.07 + br * 0.01; P.armR[2] -= 0.07 + br * 0.01; P.foreL[0] -= 0.12; P.foreR[0] -= 0.12; P.head[1] += Math.sin(this.t * 0.37) * 0.08 * (1 - walk);
      // locomotion
      const A = (0.42 + 0.25 * run) * walk, lean = 0.05 * walk + 0.18 * run;
      const limpL = this.limp;
      P.legL[0] += -Math.sin(p) * A * (1 - limpL * 0.4); P.legR[0] += Math.sin(p) * A;
      P.shinL[0] += (0.05 + Math.max(0, Math.sin(p + 1.4)) * (0.7 + 0.8 * run)) * walk; P.shinR[0] += (0.05 + Math.max(0, Math.sin(p + 1.4 + Math.PI)) * (0.7 + 0.8 * run)) * walk;
      P.footL[0] += Math.sin(p) * 0.25 * walk; P.footR[0] -= Math.sin(p) * 0.25 * walk;
      P.armL[0] += Math.sin(p) * (0.3 + 0.35 * run) * walk; P.armR[0] -= Math.sin(p) * (0.3 + 0.35 * run) * walk;
      P.foreL[0] -= (0.15 + 1.0 * run) * walk; P.foreR[0] -= (0.15 + 1.0 * run) * walk;
      P.spine[0] += lean; P.hips[1] += Math.sin(p) * 0.08 * walk; P.chest[1] -= Math.sin(p) * 0.12 * walk;
      hy += -Math.abs(Math.cos(p)) * (0.025 + 0.035 * run) * walk - limpL * Math.max(0, Math.sin(p)) * 0.04;
      // crouch
      if (cr > 0) {
        hy -= 0.36 * cr; P.legL[0] -= 1.05 * cr; P.legR[0] -= 1.05 * cr; P.shinL[0] += 1.6 * cr; P.shinR[0] += 1.6 * cr; P.footL[0] -= 0.55 * cr; P.footR[0] -= 0.55 * cr;
        P.spine[0] += 0.35 * cr; P.head[0] -= 0.25 * cr; P.armL[0] -= 0.3 * cr; P.armR[0] -= 0.3 * cr; P.foreL[0] -= 0.5 * cr; P.foreR[0] -= 0.5 * cr;
      }
      if (this.air > 0) { const a = Math.min(1, this.air * 4); P.legL[0] -= 0.5 * a; P.shinL[0] += 0.9 * a; P.legR[0] -= 0.1 * a; P.shinR[0] += 0.4 * a; P.armL[2] += 0.4 * a; P.armR[2] -= 0.4 * a; P.armL[0] -= 0.4 * a; P.armR[0] -= 0.4 * a; }
    } else this.statePose(st, P, (h) => hy += h);
    // block
    if (this.blockW > 0.01) { const w = this.blockW; P.armL[0] -= 1.25 * w; P.armR[0] -= 1.25 * w; P.armL[2] -= 0.15 * w; P.armR[2] += 0.15 * w; P.foreL[0] -= 2.0 * w; P.foreR[0] -= 2.0 * w; P.head[0] += 0.2 * w; P.spine[0] += 0.12 * w; P.handL[1] -= 0.3 * w; P.handR[1] += 0.3 * w; }
    // overlay one-shots (punch etc.)
    if (this.overlay) {
      this.ovT += dt; const k = this.ovT / this.ovDur; if (k >= 1) this.overlay = null; else this.overlayPose(this.overlay, k, P);
    }
    // full-body actions
    if (this.action) { this.actT += dt; const k = this.actT / this.actDur; if (k >= 1) this.action = null; else hy += this.actionPose(this.action, k, P); }
    // hit react
    if (this.hitT < 0.5) { this.hitT += dt; const k = Math.sin(Math.min(1, this.hitT / 0.5) * Math.PI) * (1 - this.hitT / 0.5); P.spine[0] -= 0.35 * k; P.chest[1] += 0.3 * k * this.hitDir; P.head[0] -= 0.4 * k; P.head[2] += 0.3 * k * this.hitDir; }
    // look + talk + blink
    P.head[1] += this.lookYaw * 0.7; P.neck[1] += this.lookYaw * 0.3; P.head[0] += this.lookPitch;
    if (this.talk > 0) { P.jaw[0] += (0.06 + 0.06 * Math.sin(this.t * 17) * Math.sin(this.t * 5.3)) * this.talk; P.foreR[0] -= (0.4 + Math.sin(this.t * 2.1) * 0.25) * this.talk * (st === 'stand' ? 1 : 0); P.armR[2] -= 0.1 * this.talk; P.handR[2] += Math.sin(this.t * 3) * 0.3 * this.talk; }
    this.blink -= dt; let lid = 0; if (this.blink < 0.12) lid = 1; if (this.blink < 0) this.blink = 2 + Math.random() * 4; if (st === 'sleep' || st === 'down') lid = 1;
    P.lids[0] += lid * 0.9;
    for (const n of ZERO) b[n].rotation.set(P[n][0], P[n][1], P[n][2]);
    this.hipsY += (hy - this.hipsY) * Math.min(1, dt * 14);
    b.hips.position.y = 0.98 + this.hipsY;
    const L = this.lie || [0, 0, 0], r = Math.min(1, dt * 8), m = this.mesh;
    m.rotation.x += (L[0] - m.rotation.x) * r; m.position.y += (L[1] - m.position.y) * r; m.position.z += (L[2] - m.position.z) * r;
  }
  statePose(st, P, H) {
    const t = this.t;
    switch (st) {
      case 'sit': case 'eat': H(-0.47); P.legL[0] -= 1.5; P.legR[0] -= 1.5; P.shinL[0] += 1.5; P.shinR[0] += 1.5; P.legL[2] += 0.08; P.legR[2] -= 0.08; P.armL[0] -= 0.5; P.armR[0] -= 0.5; P.foreL[0] -= 0.9; P.foreR[0] -= 0.9; P.spine[0] += 0.12;
        if (st === 'eat') { const k = Math.max(0, Math.sin(t * 1.4)); P.armR[0] -= 0.4 * k; P.foreR[0] -= 1.0 * k; P.head[0] += 0.15; } break;
      case 'lean': P.armL[0] -= 0.5; P.armR[0] -= 0.5; P.armL[2] -= 0.35; P.armR[2] += 0.35; P.foreL[0] -= 1.75; P.foreR[0] -= 1.75; P.foreL[1] -= 0.4; P.foreR[1] += 0.4; P.legL[2] += 0.05; P.legR[0] -= 0.15; P.shinR[0] += 0.3; P.spine[0] -= 0.06; break;
      case 'guard': P.armL[2] += 0.25; P.armR[2] -= 0.25; P.foreL[0] -= 1.0; P.foreR[0] -= 1.0; P.foreL[1] += 0.9; P.foreR[1] -= 0.9; P.legL[2] += 0.06; P.legR[2] -= 0.06; P.chest[0] -= 0.04; break;
      case 'radio': P.armR[0] -= 0.6; P.armR[2] += 0.5; P.foreR[0] -= 2.2; P.head[2] -= 0.25; P.head[1] -= 0.3; break;
      case 'sleep': this.lie = [-Math.PI / 2, 0.14 + (this.bedH || 0), 0.95]; P.armL[2] += 0.1; P.armR[2] -= 0.1; P.head[1] += 0.4; P.legL[0] -= 0.2; P.shinL[0] += 0.4; break;
      case 'down': this.lie = [-Math.PI / 2, 0.14, 0.95]; P.armL[2] += 1.2; P.armR[2] -= 0.6; P.legL[2] += 0.2; P.shinR[0] += 0.8; P.head[1] -= 0.6; break;
      case 'pushup': { const k = (Math.sin(t * 2.6) + 1) / 2; this.lie = [Math.PI / 2 - 0.18 - 0.08 * k, 0.16 + 0.12 * k, -0.9]; P.armL[0] -= 1.45; P.armR[0] -= 1.45; P.foreL[0] -= 0.9 * (1 - k); P.foreR[0] -= 0.9 * (1 - k); P.head[0] -= 0.4; break; }
      case 'bench': { const k = (Math.sin(t * 2) + 1) / 2; this.lie = [-Math.PI / 2, 0.62, 0.7]; P.armL[0] -= 1.57; P.armR[0] -= 1.57; P.foreL[0] -= 1.3 * (1 - k); P.foreR[0] -= 1.3 * (1 - k); P.armL[2] += 0.3; P.armR[2] -= 0.3; P.legL[0] -= 1.3; P.legR[0] -= 1.3; P.shinL[0] += 1.5; P.shinR[0] += 1.5; break; }
      case 'bag': { const k = t * 6 % (Math.PI * 2), s = Math.floor(t * 6 / (Math.PI * 2)) % 2; P.armL[0] -= 1.1; P.armR[0] -= 1.1; P.foreL[0] -= 1.8; P.foreR[0] -= 1.8; const e = Math.max(0, Math.sin(k)); if (s) { P.armR[0] -= 0.4 * e; P.foreR[0] += 1.6 * e; P.chest[1] += 0.3 * e; } else { P.armL[0] -= 0.4 * e; P.foreL[0] += 1.6 * e; P.chest[1] -= 0.3 * e; } P.legL[0] -= 0.25; P.shinL[0] += 0.3; P.legR[0] += 0.15; H(-0.04 + Math.sin(t * 8) * 0.01); break; }
      case 'hoop': { const k = (t * 0.8) % 1, up = k < 0.25 ? k / 0.25 : k < 0.4 ? 1 : Math.max(0, 1 - (k - 0.4) / 0.2); P.armL[0] -= 2.6 * up; P.armR[0] -= 2.8 * up; P.foreL[0] -= 1.0 * up; P.foreR[0] -= 1.2 * up; H(k > 0.2 && k < 0.42 ? Math.sin((k - 0.2) / 0.22 * Math.PI) * 0.25 : -0.08 * up); P.shinL[0] += 0.4 * up; P.shinR[0] += 0.4 * up; P.legL[0] -= 0.2 * up; P.legR[0] -= 0.2 * up; break; }
      case 'shower': P.armL[0] -= 2.4; P.armR[0] -= 2.4; P.foreL[0] -= 1.5 + Math.sin(t * 5) * 0.3; P.foreR[0] -= 1.5 + Math.sin(t * 5 + 1) * 0.3; P.head[0] += 0.3; break;
      case 'work': P.armL[0] -= 0.7; P.armR[0] -= 0.7 + Math.sin(t * 4) * 0.15; P.foreL[0] -= 0.8; P.foreR[0] -= 0.8 + Math.sin(t * 4) * 0.3; P.spine[0] += 0.3; P.head[0] += 0.35; break;
      case 'climb': { const k = Math.sin(t * 7); P.armL[0] -= 2.6 + k * 0.4; P.armR[0] -= 2.6 - k * 0.4; P.foreL[0] -= 0.6; P.foreR[0] -= 0.6; P.legL[0] -= 0.8 + k * 0.5; P.legR[0] -= 0.8 - k * 0.5; P.shinL[0] += 1.2; P.shinR[0] += 1.2; P.head[0] -= 0.3; break; }
      case 'surrender': P.armL[0] -= 0.2; P.armR[0] -= 0.2; P.armL[2] += 1.9; P.armR[2] -= 1.9; P.foreL[2] += 1.0; P.foreR[2] -= 1.0; P.head[0] += 0.3; H(-0.03); break;
      case 'kneel': H(-0.5); P.legL[0] -= 1.4; P.shinL[0] += 1.6; P.legR[0] += 0.1; P.shinR[0] += 1.6; P.footR[0] += 0.6; P.armL[0] += 0.3; P.armR[0] += 0.3; P.foreL[0] -= 0.3; P.foreR[0] -= 0.3; P.spine[0] += 0.3; P.head[0] += 0.4; break;
      case 'swim': { const k = t * 3; this.lie = [Math.PI / 2 - 0.3, -0.5, -0.9]; P.armL[0] -= 2.6 + Math.sin(k) * 0.7; P.armR[0] -= 2.6 - Math.sin(k) * 0.7; P.legL[0] -= Math.sin(k * 2) * 0.3; P.legR[0] += Math.sin(k * 2) * 0.3; P.head[0] -= 1.1; break; }
      case 'fight': { const k = Math.sin(t * 5); P.armL[0] -= 1.1; P.armR[0] -= 0.9; P.foreL[0] -= 1.9; P.foreR[0] -= 2.0; P.legL[0] -= 0.25; P.shinL[0] += 0.35; P.legR[0] += 0.2; P.shinR[0] += 0.2; P.spine[0] += 0.12; P.chest[1] += 0.25; H(-0.06 + k * 0.012); P.head[0] += 0.15; break; }
      case 'preach': P.armL[0] -= 0.8 + Math.sin(t * 1.3) * 0.4; P.armL[2] += 0.4; P.foreL[0] -= 0.5; P.armR[0] -= 0.5; P.foreR[0] -= 1.3; break;
      default: break;
    }
  }
  overlayPose(o, k, P) {
    const e = k < 0.3 ? k / 0.3 : 1 - (k - 0.3) / 0.7, ext = Math.sin(Math.min(1, k / 0.45) * Math.PI);
    if (o === 'jab' || o === 'cross') {
      const R = o === 'cross'; const A = R ? 'R' : 'L', s = R ? -1 : 1;
      P['arm' + A][0] = -1.0 - 0.55 * ext; P['fore' + A][0] = -2.0 + 1.9 * ext; P['arm' + A][2] = s * 0.1;
      const O = R ? 'L' : 'R'; P['arm' + O][0] = -1.1; P['fore' + O][0] = -2.0;
      P.chest[1] += s * -0.45 * ext; P.spine[1] += s * -0.15 * ext; P.legL[0] -= 0.2; P.shinL[0] += 0.25;
    } else if (o === 'hook') {
      P.armR[0] = -1.3; P.armR[2] = -1.0 * ext; P.foreR[0] = -1.6; P.foreR[1] = 0.6 * ext; P.chest[1] += 0.7 * ext; P.spine[1] += 0.25 * ext; P.armL[0] = -1.1; P.foreL[0] = -2.0;
    } else if (o === 'uppercut') {
      P.armR[0] = -0.4 - 1.4 * ext; P.foreR[0] = -1.8; P.chest[0] -= 0.2 * ext; P.legR[0] -= 0.2; P.chest[1] += 0.3 * ext;
    } else if (o === 'baton') {
      P.armR[0] = -2.6 + 2.3 * ext; P.armR[2] = -0.3; P.foreR[0] = -0.5; P.chest[1] += 0.35 * ext; P.spine[0] += 0.2 * ext;
    } else if (o === 'grab') { P.armL[0] = -1.4 * e; P.armR[0] = -1.4 * e; P.foreL[0] = -0.3; P.foreR[0] = -0.3; }
    else if (o === 'wave') { P.armR[2] = -2.6 * e; P.foreR[2] = -0.5 + Math.sin(k * 20) * 0.4; }
    else if (o === 'point') { P.armR[0] = -1.5 * e; P.foreR[0] = -0.1; }
    else if (o === 'shrug') { P.armL[2] += 0.2 * e; P.armR[2] -= 0.2 * e; P.foreL[0] -= 1.2 * e; P.foreR[0] -= 1.2 * e; P.foreL[1] -= 0.8 * e; P.foreR[1] += 0.8 * e; P.chest[0] -= 0.05 * e; }
    else if (o === 'use') { P.armR[0] = -1.2 * e; P.foreR[0] = -0.6 * e; P.spine[0] += 0.25 * e; P.head[0] += 0.3 * e; }
    else if (o === 'pickup') { P.spine[0] += 0.8 * e; P.armR[0] = -0.9 * e; P.legL[0] -= 0.6 * e; P.shinL[0] += 1.0 * e; P.legR[0] -= 0.6 * e; P.shinR[0] += 1.0 * e; }
  }
  actionPose(a, k, P) {
    if (a === 'vault') { const e = Math.sin(k * Math.PI); P.armL[0] = -1.4 * e; P.armR[0] = -1.4 * e; P.foreL[0] = -0.2; P.legL[0] = -1.2 * e; P.legR[0] = -1.4 * e; P.shinL[0] = 1.4 * e; P.shinR[0] = 1.6 * e; P.spine[0] = 0.3 * e; return -0.1 * e; }
    if (a === 'mantle') { const e = k < 0.5 ? 1 : 1 - (k - 0.5) * 2; P.armL[0] = -2.4 * e; P.armR[0] = -2.4 * e; P.foreL[0] = -0.6 * e; P.foreR[0] = -0.6 * e; P.legL[0] = -1.2 * Math.sin(k * Math.PI); P.shinL[0] = 1.5 * Math.sin(k * Math.PI); P.legR[0] = -0.4; P.shinR[0] = 0.8 * e; P.spine[0] = 0.3; return 0; }
    if (a === 'dodge') { const e = Math.sin(k * Math.PI); P.spine[0] += 0.4 * e; P.legL[0] -= 0.7 * e; P.shinL[0] += 1.0 * e; P.legR[0] -= 0.4 * e; P.shinR[0] += 1.0 * e; P.armL[0] -= 1.0; P.foreL[0] -= 1.8; P.armR[0] -= 1.0; P.foreR[0] -= 1.8; return -0.3 * e; }
    if (a === 'stagger') { const e = Math.sin(k * Math.PI); P.spine[0] -= 0.5 * e; P.armL[2] += 0.8 * e; P.armR[2] -= 0.8 * e; P.legR[0] -= 0.5 * e; return -0.05 * e; }
    if (a === 'land') { const e = Math.sin(k * Math.PI); P.legL[0] -= 0.8 * e; P.legR[0] -= 0.8 * e; P.shinL[0] += 1.3 * e; P.shinR[0] += 1.3 * e; P.spine[0] += 0.4 * e; return -0.3 * e; }
    if (a === 'cuffed') { P.armL[0] = 0.4; P.armR[0] = 0.4; P.armL[2] = -0.25; P.armR[2] = 0.25; P.foreL[0] = -0.3; P.foreR[0] = -0.3; P.head[0] += 0.35; return 0; }
    return 0;
  }
}
