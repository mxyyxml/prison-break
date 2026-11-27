// Procedural texture factory: every surface in the game is painted here at load time.
import * as THREE from 'three';

let seed = 1337;
export function rng() { seed = (seed * 16807) % 2147483647; return (seed - 1) / 2147483646; }
export function setSeed(s) { seed = s; }

// Tileable value noise ---------------------------------------------------------
const PERM = new Uint8Array(512);
{ const p = [...Array(256).keys()]; for (let i = 255; i > 0; i--) { const j = Math.floor(rng() * (i + 1)); [p[i], p[j]] = [p[j], p[i]]; } for (let i = 0; i < 512; i++) PERM[i] = p[i & 255]; }
const hash = (x, y) => PERM[(PERM[x & 255] + y) & 255] / 255;
const sm = t => t * t * (3 - 2 * t);
export function noise(x, y, period = 256) {
  const xi = Math.floor(x), yi = Math.floor(y), xf = x - xi, yf = y - yi;
  const x0 = ((xi % period) + period) % period, y0 = ((yi % period) + period) % period;
  const x1 = (x0 + 1) % period, y1 = (y0 + 1) % period;
  const a = hash(x0, y0), b = hash(x1, y0), c = hash(x0, y1), d = hash(x1, y1);
  const u = sm(xf), v = sm(yf);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}
export function fbm(x, y, oct = 5, period = 8) {
  let s = 0, a = 0.5, f = 1, n = 0;
  for (let i = 0; i < oct; i++) { s += a * noise(x * f, y * f, period * f); n += a; a *= 0.5; f *= 2; }
  return s / n;
}

// Helpers --------------------------------------------------------------------
function canvas(w, h = w) { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; }
const clamp = (v, a = 0, b = 255) => v < a ? a : v > b ? b : v;

// Paint per-pixel: fn(u,v) => [r,g,b,height,rough]
function paint(size, fn) {
  const col = canvas(size), hgt = canvas(size), rgh = canvas(size);
  const cc = col.getContext('2d'), hc = hgt.getContext('2d'), rc = rgh.getContext('2d');
  const ci = cc.createImageData(size, size), hi = hc.createImageData(size, size), ri = rc.createImageData(size, size);
  for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
    const o = (y * size + x) * 4;
    const [r, g, b, h = 0.5, ro = 0.8] = fn(x / size, y / size, x, y);
    ci.data[o] = clamp(r); ci.data[o + 1] = clamp(g); ci.data[o + 2] = clamp(b); ci.data[o + 3] = 255;
    const hv = clamp(h * 255); hi.data[o] = hi.data[o + 1] = hi.data[o + 2] = hv; hi.data[o + 3] = 255;
    const rv = clamp(ro * 255); ri.data[o] = 0; ri.data[o + 1] = rv; ri.data[o + 2] = 0; ri.data[o + 3] = 255;
  }
  cc.putImageData(ci, 0, 0); hc.putImageData(hi, 0, 0); rc.putImageData(ri, 0, 0);
  return { col, hgt, rgh, hi: hi.data, size };
}

function normalFromHeight(data, size, strength = 2) {
  const c = canvas(size), ctx = c.getContext('2d'), img = ctx.createImageData(size, size);
  const H = (x, y) => data[((((y + size) % size) * size) + ((x + size) % size)) * 4] / 255;
  for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
    const dx = (H(x + 1, y) - H(x - 1, y)) * strength, dy = (H(x, y + 1) - H(x, y - 1)) * strength;
    const l = Math.hypot(dx, dy, 1), o = (y * size + x) * 4;
    img.data[o] = (-dx / l * 0.5 + 0.5) * 255; img.data[o + 1] = (dy / l * 0.5 + 0.5) * 255; img.data[o + 2] = (1 / l * 0.5 + 0.5) * 255; img.data[o + 3] = 255;
  }
  ctx.putImageData(img, 0, 0); return c;
}

let ANISO = 8;
export function setAniso(a) { ANISO = a; }
function tex(c, srgb = true, rep = [1, 1]) {
  const t = new THREE.CanvasTexture(c);
  t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(rep[0], rep[1]);
  t.anisotropy = ANISO; if (srgb) t.colorSpace = THREE.SRGBColorSpace;
  return t;
}
function pbr(p, nStrength, opts = {}) {
  return {
    map: tex(p.col), normalMap: tex(normalFromHeight(p.hi, p.size, nStrength), false),
    roughnessMap: tex(p.rgh, false), ...opts,
  };
}

// Surface painters --------------------------------------------------------------
const lerp = (a, b, t) => a + (b - a) * t;
const mix3 = (a, b, t) => [lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t)];

function concrete(base = [128, 126, 120], opts = {}) {
  const { joints = 0, stains = 0.5, polish = 0.6, size = 512 } = opts;
  return paint(size, (u, v) => {
    const n = fbm(u * 8, v * 8, 5, 8), d = fbm(u * 3 + 9, v * 3, 4, 3), sp = noise(u * 180, v * 180, 180);
    let k = 0.82 + n * 0.25 - (d > 0.6 ? (d - 0.6) * stains * 1.6 : 0) + (sp > 0.93 ? -0.12 : sp < 0.05 ? 0.08 : 0);
    let h = 0.5 + n * 0.25 + sp * 0.05;
    if (joints) { const ju = Math.abs((u * joints) % 1 - 0.5), jv = Math.abs((v * joints) % 1 - 0.5); if (ju > 0.493 || jv > 0.493) { k *= 0.55; h = 0.2; } }
    const crack = Math.abs(fbm(u * 5 + 3, v * 5, 4, 5) - 0.5) < 0.0025 ? 0.82 : 1;
    k *= crack;
    return [base[0] * k, base[1] * k, base[2] * k, h * crack, clamp(1 - polish + (d - 0.5) * 0.6 + n * 0.2, 0.05, 1)];
  });
}

function cinderblock(top = [196, 192, 176], bottom = [60, 84, 72], band = 0.42) {
  return paint(512, (u, v) => {
    const row = Math.floor(v * 8), bu = (u * 2 + (row % 2) * 0.5) % 1, bv = (v * 8) % 1;
    const mortar = bu < 0.025 || bu > 0.975 || bv < 0.05 || bv > 0.95;
    const n = fbm(u * 16, v * 16, 4, 16), g = fbm(u * 4, v * 4 + 7, 4, 4);
    const base = (1 - v) < band ? bottom : top; // v=0 top of texture
    let k = 0.9 + n * 0.15;
    const grime = Math.pow(Math.max(0, v - 0.55) / 0.45, 2) * 0.35 + (g > 0.62 ? 0.12 : 0);
    k -= grime; if (mortar) k *= 0.78;
    const stripe = Math.abs((1 - v) - band) < 0.008 ? 0.6 : 1;
    return [base[0] * k * stripe, base[1] * k * stripe, base[2] * k * stripe, mortar ? 0.25 : 0.55 + n * 0.2, mortar ? 0.95 : 0.55 + n * 0.2];
  });
}

function paintedMetal(color = [70, 80, 88], rust = 0.35) {
  return paint(512, (u, v) => {
    const n = fbm(u * 10, v * 10, 5, 10), r = fbm(u * 6 + 4, v * 6, 5, 6), br = noise(u * 2, v * 260, 260);
    const chip = r > 1 - rust * 0.5;
    const rc = [120 + n * 50, 62 + n * 30, 30 + n * 15];
    let c = chip ? rc : color.map(x => x * (0.88 + n * 0.2 + br * 0.05));
    const streak = fbm(u * 30, v * 2, 3, 30) > 0.7 && v > 0.4 ? 0.85 : 1;
    c = c.map(x => x * streak);
    return [...c, chip ? 0.35 + n * 0.2 : 0.6 + br * 0.04, chip ? 0.9 : 0.42 + n * 0.25];
  });
}

function tiles(color = [222, 224, 220], n = 8, grout = [90, 92, 88]) {
  return paint(512, (u, v) => {
    const tu = (u * n) % 1, tv = (v * n) % 1, gx = tu < 0.04 || tu > 0.96 || tv < 0.04 || tv > 0.96;
    const t = noise(Math.floor(u * n) * 7.3, Math.floor(v * n) * 3.1, 64), dirt = fbm(u * 4, v * 4, 4, 4);
    const k = 0.92 + t * 0.08 - Math.max(0, dirt - 0.55) * 0.6;
    const c = gx ? grout.map(x => x * (0.8 + dirt * 0.3)) : color.map(x => x * k);
    return [...c, gx ? 0.3 : 0.62, gx ? 0.9 : 0.12 + dirt * 0.25];
  });
}

function brick() {
  return paint(512, (u, v) => {
    const row = Math.floor(v * 16), bu = (u * 4 + (row % 2) * 0.5) % 1, bv = (v * 16) % 1;
    const m = bu < 0.04 || bu > 0.96 || bv < 0.1 || bv > 0.9;
    const id = noise(Math.floor(u * 4 + (row % 2) * 0.5) * 13.1, row * 5.7, 64), n = fbm(u * 20, v * 20, 4, 20);
    const soot = Math.pow(1 - v, 3) * 0.3;
    const c = m ? [120, 115, 105] : [120 + id * 50, 52 + id * 20, 38 + id * 12];
    const k = (0.82 + n * 0.25) * (1 - soot);
    return [c[0] * k, c[1] * k, c[2] * k, m ? 0.2 : 0.6 + n * 0.2, 0.85];
  });
}

function asphalt(lines = false) {
  return paint(512, (u, v) => {
    const n = fbm(u * 24, v * 24, 4, 24), g = noise(u * 300, v * 300, 300), p = fbm(u * 3, v * 3, 3, 3);
    let k = 52 + n * 30 + (g > 0.85 ? 35 : 0) - (p > 0.6 ? 14 : 0);
    let c = [k, k, k * 1.02];
    if (lines && Math.abs(u - 0.5) < 0.012 && (v * 4) % 1 < 0.6) c = [200 * (0.8 + n * 0.2), 180 * (0.8 + n * 0.2), 80];
    return [...c, 0.4 + n * 0.3 + g * 0.1, p > 0.6 ? 0.35 : 0.9];
  });
}

function grass() {
  return paint(512, (u, v) => {
    const n = fbm(u * 6, v * 6, 5, 6), b = noise(u * 220, v * 220, 220), d = fbm(u * 3 + 5, v * 3, 4, 3);
    const g = [52 + n * 40 + b * 25, 72 + n * 45 + b * 35, 34 + n * 20];
    const dirt = [86 + n * 30, 70 + n * 25, 50 + n * 15];
    const c = mix3(g, dirt, clamp((d - 0.55) * 4, 0, 1));
    return [...c, 0.4 + b * 0.4, 0.95];
  });
}

function dirt() {
  return paint(512, (u, v) => {
    const n = fbm(u * 8, v * 8, 5, 8), s = noise(u * 160, v * 160, 160);
    const k = 0.8 + n * 0.35;
    return [118 * k + s * 18, 96 * k + s * 14, 72 * k, n * 0.6 + s * 0.3, 0.95];
  });
}

function wood(c = [120, 84, 52]) {
  return paint(512, (u, v) => {
    const g = Math.sin((u * 40 + fbm(u * 2, v * 8, 4, 2) * 12) * Math.PI) * 0.5 + 0.5, n = fbm(u * 4, v * 30, 3, 4);
    const k = 0.75 + g * 0.2 + n * 0.15;
    const plank = (u * 4) % 1 < 0.015 ? 0.5 : 1;
    return [c[0] * k * plank, c[1] * k * plank, c[2] * k * plank, g * 0.4 + 0.3, 0.6 + n * 0.2];
  });
}

function fabric(color) {
  return paint(256, (u, v, x, y) => {
    const w = ((x + y) % 4 < 2 ? 1 : 0.9) * (x % 2 ? 1 : 0.96), n = fbm(u * 6, v * 6, 4, 6);
    const k = w * (0.85 + n * 0.25);
    return [color[0] * k, color[1] * k, color[2] * k, w * 0.6, 0.85];
  });
}

function roofTar() {
  return paint(512, (u, v) => {
    const n = fbm(u * 10, v * 10, 4, 10), g = noise(u * 260, v * 260, 260), puddle = fbm(u * 2, v * 2, 3, 2) > 0.62;
    const k = 48 + n * 24 + g * 30;
    return [k, k * 0.98, k * 0.95, 0.3 + g * 0.5, puddle ? 0.08 : 0.92];
  });
}

function tunnelStone() {
  return paint(512, (u, v) => {
    const row = Math.floor(v * 10), bu = (u * 5 + (row % 2) * 0.5) % 1, bv = (v * 10) % 1;
    const m = bu < 0.05 || bu > 0.95 || bv < 0.08 || bv > 0.92;
    const n = fbm(u * 12, v * 12, 5, 12), moss = fbm(u * 4 + 2, v * 4, 4, 4), wet = Math.pow(v, 2);
    let c = m ? [40, 38, 34] : [92 + n * 30, 86 + n * 26, 76 + n * 20];
    if (moss > 0.58) c = mix3(c, [48, 70, 36], clamp((moss - 0.58) * 5, 0, 0.8));
    const k = 1 - wet * 0.35;
    return [c[0] * k, c[1] * k, c[2] * k, m ? 0.15 : 0.55 + n * 0.3, m ? 0.6 : 0.35 - wet * 0.25 + n * 0.2];
  });
}

function mattress() {
  return paint(256, (u, v) => {
    const s = Math.abs(((u * 6) % 1) - 0.5) < 0.04 ? 0.8 : 1, n = fbm(u * 5, v * 5, 4, 5), st = fbm(u * 2 + 1, v * 2, 3, 2) > 0.62 ? 0.82 : 1;
    const k = s * st * (0.85 + n * 0.2);
    return [176 * k, 170 * k, 150 * k, s * 0.5 + n * 0.3, 0.95];
  });
}

function skinDetail() {
  return paint(256, (u, v) => {
    const p = noise(u * 120, v * 120, 120), n = fbm(u * 8, v * 8, 4, 8);
    const k = 0.94 + n * 0.1 - (p > 0.82 ? 0.05 : 0);
    return [255 * k, 255 * k, 255 * k, 0.5 + n * 0.2 - (p > 0.82 ? 0.25 : 0), 0.5 + n * 0.2];
  });
}

function chainlink() {
  const c = canvas(128), x = c.getContext('2d');
  x.clearRect(0, 0, 128, 128); x.strokeStyle = '#c8ccd0'; x.lineWidth = 3.5;
  for (let i = -128; i < 256; i += 32) { x.beginPath(); x.moveTo(i, 0); x.lineTo(i + 128, 128); x.stroke(); x.beginPath(); x.moveTo(i + 128, 0); x.lineTo(i, 128); x.stroke(); }
  const t = tex(c); return t;
}

function waterNormal() {
  const p = paint(256, (u, v) => { const n = fbm(u * 6, v * 6, 5, 6); return [0, 0, 0, n, 0.05]; });
  return tex(normalFromHeight(p.hi, 256, 4), false);
}

// Text & decal textures -------------------------------------------------------
export function signTexture(text, opts = {}) {
  const { w = 512, h = 128, bg = '#1d2a22', fg = '#e8e4d0', font = 'bold 64px "Arial Narrow", Arial', border = true, wear = true } = opts;
  const c = canvas(w, h), x = c.getContext('2d');
  x.fillStyle = bg; x.fillRect(0, 0, w, h);
  if (border) { x.strokeStyle = fg; x.lineWidth = 6; x.strokeRect(10, 10, w - 20, h - 20); }
  x.fillStyle = fg; x.font = font; x.textAlign = 'center'; x.textBaseline = 'middle';
  const lines = text.split('\n'); lines.forEach((l, i) => x.fillText(l, w / 2, h / 2 + (i - (lines.length - 1) / 2) * parseInt(font.match(/\d+/)[0]) * 1.1));
  if (wear) { for (let i = 0; i < 400; i++) { x.fillStyle = `rgba(0,0,0,${rng() * 0.25})`; x.fillRect(rng() * w, rng() * h, rng() * 6, rng() * 3); } }
  return tex(c);
}

export function graffitiTexture(lines, color = '#d8d0c0') {
  const c = canvas(512, 256), x = c.getContext('2d');
  x.clearRect(0, 0, 512, 256); x.fillStyle = color; x.globalAlpha = 0.85;
  x.font = 'italic bold 40px "Comic Sans MS", cursive';
  lines.forEach((l, i) => { x.save(); x.translate(30 + rng() * 40, 60 + i * 60); x.rotate((rng() - 0.5) * 0.12); x.fillText(l, 0, 0); x.restore(); });
  const t = tex(c); return t;
}

export function tallyTexture(count = 37) {
  const c = canvas(256, 256), x = c.getContext('2d'); x.clearRect(0, 0, 256, 256);
  x.strokeStyle = 'rgba(30,26,22,0.8)'; x.lineWidth = 3;
  for (let i = 0; i < count; i++) {
    const g = Math.floor(i / 5), k = i % 5, gx = 20 + (g % 6) * 38, gy = 20 + Math.floor(g / 6) * 50;
    x.beginPath(); if (k < 4) { x.moveTo(gx + k * 7, gy); x.lineTo(gx + k * 7 + rng() * 2, gy + 34); } else { x.moveTo(gx - 4, gy + 4); x.lineTo(gx + 28, gy + 30); } x.stroke();
  }
  return tex(c);
}

export function posterTexture(kind) {
  const c = canvas(256, 360), x = c.getContext('2d');
  const pal = { boxer: ['#7a1c14', '#f0d9a0'], beach: ['#1b5f7a', '#f7e2b0'], church: ['#2a2a40', '#e0d8c0'], car: ['#202020', '#d84020'], map: ['#d8d0b8', '#403830'], photo: ['#e8e0d0', '#302820'] }[kind] || ['#333', '#ccc'];
  x.fillStyle = pal[0]; x.fillRect(0, 0, 256, 360);
  x.fillStyle = pal[1];
  if (kind === 'boxer') { x.font = 'bold 38px Impact, Arial'; x.fillText('FIGHT', 60, 60); x.fillText('NIGHT', 60, 100); x.beginPath(); x.arc(128, 220, 70, 0, 7); x.fill(); x.fillStyle = pal[0]; x.fillRect(90, 200, 76, 14); }
  else if (kind === 'beach') { x.fillRect(0, 250, 256, 110); x.beginPath(); x.arc(190, 90, 40, 0, 7); x.fill(); x.font = 'bold 30px Georgia'; x.fillText('SOMEDAY', 50, 330); }
  else if (kind === 'church') { x.fillRect(110, 60, 36, 240); x.fillRect(60, 120, 136, 30); x.font = 'italic 22px Georgia'; x.fillText('He sets the captive free', 18, 340); }
  else if (kind === 'car') { x.fillRect(30, 200, 196, 60); x.fillRect(70, 160, 110, 50); x.fillStyle = '#111'; x.beginPath(); x.arc(75, 265, 22, 0, 7); x.arc(185, 265, 22, 0, 7); x.fill(); x.fillStyle = pal[1]; x.font = 'bold 30px Impact'; x.fillText('V8 MUSCLE', 50, 60); }
  else if (kind === 'photo') { x.fillStyle = '#7a5a40'; x.beginPath(); x.arc(100, 160, 40, 0, 7); x.arc(170, 190, 28, 0, 7); x.fill(); x.fillRect(60, 200, 80, 120); x.fillRect(148, 220, 46, 100); x.fillStyle = '#302820'; x.font = 'italic 20px Georgia'; x.fillText('Daddy + Nia', 70, 345); }
  for (let i = 0; i < 600; i++) { x.fillStyle = `rgba(${rng() > 0.5 ? 255 : 0},${rng() > 0.5 ? 240 : 0},200,${rng() * 0.08})`; x.fillRect(rng() * 256, rng() * 360, 3, 3); }
  const t = tex(c); return t;
}

export function eyeTexture(iris = '#3a2414') {
  const c = canvas(128), x = c.getContext('2d');
  x.fillStyle = '#efe8e0'; x.fillRect(0, 0, 128, 128);
  for (let i = 0; i < 12; i++) { x.strokeStyle = 'rgba(180,40,40,0.25)'; x.beginPath(); x.moveTo(0, rng() * 128); x.quadraticCurveTo(30, rng() * 128, 50, 64); x.stroke(); }
  const g = x.createRadialGradient(64, 64, 4, 64, 64, 26); g.addColorStop(0, '#050302'); g.addColorStop(0.32, '#050302'); g.addColorStop(0.36, iris); g.addColorStop(0.9, iris); g.addColorStop(1, '#100804');
  x.fillStyle = g; x.beginPath(); x.arc(64, 64, 26, 0, 7); x.fill();
  x.fillStyle = 'rgba(255,255,255,0.8)'; x.beginPath(); x.arc(56, 56, 5, 0, 7); x.fill();
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; return t;
}

export function noteTexture() {
  const c = canvas(256, 320), x = c.getContext('2d');
  x.fillStyle = '#e6dcc0'; x.fillRect(0, 0, 256, 320); x.strokeStyle = 'rgba(40,60,120,0.35)';
  for (let y = 40; y < 320; y += 18) { x.beginPath(); x.moveTo(10, y); x.lineTo(246, y); x.stroke(); }
  x.fillStyle = 'rgba(30,30,60,0.7)'; for (let y = 36; y < 300; y += 18) { let px = 16; while (px < 230) { const w = 8 + rng() * 30; x.fillRect(px, y - 6, w, 3); px += w + 6; } }
  return tex(c);
}

// Material library ---------------------------------------------------------------
export function buildMaterials() {
  const M = {};
  const std = (p, n, o = {}) => new THREE.MeshStandardMaterial({ ...pbr(p, n), ...o });
  const rep = (m, r) => { ['map', 'normalMap', 'roughnessMap'].forEach(k => m[k] && m[k].repeat.set(r[0], r[1])); return m; };

  M.floor = std(concrete([150, 146, 138], { joints: 2, polish: 0.75 }), 1.5, { metalness: 0 });
  M.floorDark = std(concrete([96, 94, 90], { joints: 2, polish: 0.5 }), 1.5);
  M.concrete = std(concrete([138, 134, 126], { stains: 0.9, polish: 0.15 }), 3);
  M.wallRaw = std(concrete([150, 146, 136], { stains: 1, polish: 0.05, joints: 1 }), 3);
  M.blockGreen = std(cinderblock([200, 196, 178], [58, 82, 70]), 2.5);
  M.blockBlue = std(cinderblock([196, 198, 196], [52, 66, 92]), 2.5);
  M.blockCream = std(cinderblock([210, 204, 186], [150, 120, 80]), 2.5);
  M.blockWhite = std(cinderblock([214, 216, 212], [180, 182, 178], 0.1), 2.5);
  M.blockGrey = std(cinderblock([150, 150, 146], [70, 70, 70]), 2.5);
  M.metal = std(paintedMetal([66, 76, 84], 0.35), 2, { metalness: 0.55 });
  M.metalLight = std(paintedMetal([150, 154, 150], 0.25), 2, { metalness: 0.5 });
  M.metalYellow = std(paintedMetal([190, 150, 40], 0.4), 2, { metalness: 0.4 });
  M.metalRed = std(paintedMetal([120, 30, 26], 0.35), 2, { metalness: 0.4 });
  M.steel = new THREE.MeshStandardMaterial({ color: 0x9aa0a6, metalness: 0.92, roughness: 0.32, normalMap: M.metal.normalMap });
  M.bars = new THREE.MeshStandardMaterial({ color: 0x3b4146, metalness: 0.85, roughness: 0.45 });
  M.tiles = std(tiles(), 1.5);
  M.tilesBlue = std(tiles([120, 150, 168], 10, [70, 74, 76]), 1.5);
  M.tilesGreen = std(tiles([180, 200, 186], 6, [80, 86, 80]), 1.5);
  M.brick = std(brick(), 3);
  M.asphalt = std(asphalt(), 2.5);
  M.road = std(asphalt(true), 2.5);
  M.grass = std(grass(), 2);
  M.dirt = std(dirt(), 2.5);
  M.wood = std(wood(), 2);
  M.woodDark = std(wood([70, 48, 32]), 2);
  M.roof = std(roofTar(), 2);
  M.tunnel = std(tunnelStone(), 4);
  M.mattress = std(mattress(), 1.5);
  M.chainlink = new THREE.MeshStandardMaterial({ map: chainlink(), transparent: true, alphaTest: 0.4, side: THREE.DoubleSide, metalness: 0.7, roughness: 0.5 });
  M.razor = new THREE.MeshStandardMaterial({ color: 0xb0b4b8, metalness: 0.95, roughness: 0.25 });
  M.glass = new THREE.MeshPhysicalMaterial({ color: 0x9fb4bc, metalness: 0, roughness: 0.08, transmission: 0, transparent: true, opacity: 0.32 });
  M.glassWire = new THREE.MeshStandardMaterial({ color: 0x8aa0a8, metalness: 0.2, roughness: 0.15, transparent: true, opacity: 0.45 });
  M.water = new THREE.MeshStandardMaterial({ color: 0x1d2a28, metalness: 0.1, roughness: 0.06, normalMap: waterNormal(), transparent: true, opacity: 0.9 });
  M.water.normalMap.repeat.set(30, 30);
  M.porcelain = new THREE.MeshStandardMaterial({ color: 0xe8e8e2, roughness: 0.12, metalness: 0.05 });
  M.lampOn = new THREE.MeshStandardMaterial({ color: 0xfff2d6, emissive: 0xfff0d0, emissiveIntensity: 3.2 });
  M.lampCold = new THREE.MeshStandardMaterial({ color: 0xe6f4ff, emissive: 0xd8ecff, emissiveIntensity: 3 });
  M.lampRed = new THREE.MeshStandardMaterial({ color: 0xff3020, emissive: 0xff2010, emissiveIntensity: 4 });
  M.lampGreen = new THREE.MeshStandardMaterial({ color: 0x30ff60, emissive: 0x20ff50, emissiveIntensity: 3 });
  M.screen = new THREE.MeshStandardMaterial({ color: 0x0a2018, emissive: 0x2a8a5a, emissiveIntensity: 1.2 });
  M.rubber = new THREE.MeshStandardMaterial({ color: 0x1a1a1a, roughness: 0.9 });
  M.cloth = std(fabric([90, 96, 104]), 1.5);
  M.linen = std(fabric([200, 198, 186]), 1.5);
  M.blanket = std(fabric([70, 78, 64]), 1.5);
  M.paper = new THREE.MeshStandardMaterial({ map: noteTexture(), roughness: 0.9 });
  M.cardboard = new THREE.MeshStandardMaterial({ color: 0x9a7a52, roughness: 0.95, normalMap: M.concrete.normalMap });
  M.foliage = new THREE.MeshStandardMaterial({ color: 0x2c3e22, roughness: 0.95, flatShading: true });
  M.foliage2 = new THREE.MeshStandardMaterial({ color: 0x3a4a26, roughness: 0.95, flatShading: true });
  M.bark = new THREE.MeshStandardMaterial({ color: 0x3a2e24, roughness: 1, normalMap: M.wood.normalMap });
  M.rock = std(concrete([96, 92, 86], { stains: 1, polish: 0 }), 4, { flatShading: true });
  M.black = new THREE.MeshStandardMaterial({ color: 0x101010, roughness: 0.6 });
  M.white = new THREE.MeshStandardMaterial({ color: 0xdedbd2, roughness: 0.7 });
  M.mat = new THREE.MeshStandardMaterial({ color: 0x223322, roughness: 0.95 });
  M.redPaint = new THREE.MeshStandardMaterial({ color: 0x8a1e1a, roughness: 0.6 });
  M.bluePaint = new THREE.MeshStandardMaterial({ color: 0x1e3a6a, roughness: 0.55 });
  M.court = new THREE.MeshStandardMaterial({ ...pbr(asphalt(), 2), color: 0x6a5a48 });

  // repeats tuned for meter-scale UVs (world-space UVs are 1 unit = 1 m)
  for (const k of ['floor', 'floorDark']) rep(M[k], [0.25, 0.25]);
  for (const k of ['concrete', 'wallRaw', 'roof', 'asphalt', 'road', 'dirt', 'court']) rep(M[k], [0.2, 0.2]);
  for (const k of ['blockGreen', 'blockBlue', 'blockCream', 'blockWhite', 'blockGrey']) rep(M[k], [0.5, 1 / 3.2]);
  for (const k of ['tiles', 'tilesBlue', 'tilesGreen']) rep(M[k], [0.5, 0.5]);
  rep(M.brick, [0.33, 0.33]); rep(M.grass, [0.08, 0.08]); rep(M.tunnel, [0.33, 0.33]);
  rep(M.wood, [0.5, 0.5]); rep(M.woodDark, [0.5, 0.5]); rep(M.metal, [0.5, 0.5]); rep(M.metalLight, [0.5, 0.5]);
  rep(M.metalYellow, [0.5, 0.5]); rep(M.metalRed, [0.5, 0.5]); rep(M.mattress, [0.8, 0.8]);
  return M;
}

// Character textures -----------------------------------------------------------
export function clothTexture(color, opts = {}) {
  const p = paint(256, (u, v, x, y) => {
    const w = ((x + y) % 4 < 2 ? 1 : 0.92) * (x % 2 ? 1 : 0.97), n = fbm(u * 5, v * 5, 4, 5), dirt = fbm(u * 2 + 3, v * 2, 3, 2);
    let k = w * (0.86 + n * 0.22) - Math.max(0, dirt - 0.6) * 0.5;
    if (opts.stencil && v > 0.08 && v < 0.2 && u > 0.55 && u < 0.95) k *= 0.35;
    return [color[0] * k, color[1] * k, color[2] * k, w * 0.6 + n * 0.2, 0.88];
  });
  return { map: tex(p.col), normalMap: tex(normalFromHeight(p.hi, 256, 2.5), false) };
}
export const SKIN_DETAIL = { get: (() => { let c; return () => c || (c = (() => { const p = skinDetail(); return { normalMap: tex(normalFromHeight(p.hi, 256, 1.2), false), roughnessMap: tex(p.rgh, false) }; })()); })() };
