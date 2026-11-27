// Fully synthesized audio: SFX, ambience layers, reverb zones and an adaptive score.
let ctx, master, sfxBus, musicBus, ambBus, verb, verbGain, dryGain, noiseBuf, lowpass;
const vol = { master: 0.8, music: 0.55, sfx: 0.9, ambience: 0.8 };
const amb = {}; let musicState = 'none', musicNodes = [], musicTimer = 0, nextChord = 0, chordIdx = 0, pulseT = 0;
let listener = { x: 0, y: 0, z: 0 };

export const Audio = {
  get ready() { return !!ctx; },
  init() {
    if (ctx) return; ctx = new (window.AudioContext || window.webkitAudioContext)();
    master = ctx.createGain(); master.connect(ctx.destination);
    const comp = ctx.createDynamicsCompressor(); comp.threshold.value = -14; comp.ratio.value = 4; comp.connect(master);
    lowpass = ctx.createBiquadFilter(); lowpass.type = 'lowpass'; lowpass.frequency.value = 20000; lowpass.connect(comp);
    sfxBus = ctx.createGain(); musicBus = ctx.createGain(); ambBus = ctx.createGain();
    dryGain = ctx.createGain(); verbGain = ctx.createGain(); verb = ctx.createConvolver(); verb.buffer = impulse(2.8, 2.2);
    sfxBus.connect(dryGain); sfxBus.connect(verb); verb.connect(verbGain); dryGain.connect(lowpass); verbGain.connect(lowpass);
    ambBus.connect(lowpass); musicBus.connect(comp);
    noiseBuf = ctx.createBuffer(1, ctx.sampleRate * 2, ctx.sampleRate); const d = noiseBuf.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
    this.setVolumes(vol); this.setReverb(0.2);
    // ambience layers
    amb.hum = loopLayer(() => { const o = ctx.createOscillator(); o.frequency.value = 60; const o2 = ctx.createOscillator(); o2.type = 'sawtooth'; o2.frequency.value = 120; const f = ctx.createBiquadFilter(); f.frequency.value = 400; const g = ctx.createGain(); g.gain.value = 0.15; o2.connect(f); f.connect(g); o.connect(g); o.start(); o2.start(); return g; });
    amb.room = loopLayer(() => noiseLayer('bandpass', 300, 0.6, 0.5));
    amb.wind = loopLayer(() => { const n = noiseLayer('lowpass', 500, 1, 0.8); const l = ctx.createOscillator(); l.frequency.value = 0.08; const lg = ctx.createGain(); lg.gain.value = 300; l.connect(lg); lg.connect(n.filter.frequency); l.start(); return n; });
    amb.rain = loopLayer(() => { const a = noiseLayer('highpass', 1800, 0.4, 0.6); return a; });
    amb.rainLow = loopLayer(() => noiseLayer('lowpass', 400, 0.7, 0.6));
    amb.crowd = loopLayer(() => babble(7));
    amb.tunnel = loopLayer(() => noiseLayer('lowpass', 160, 1, 1.2));
    amb.night = loopLayer(() => crickets());
    amb.water = loopLayer(() => noiseLayer('bandpass', 900, 0.5, 0.6));
    amb.heart = { gain: ctx.createGain(), level: 0 }; amb.heart.gain.connect(sfxBus);
  },
  resume() { ctx && ctx.state !== 'running' && ctx.resume(); },
  setVolumes(v) { Object.assign(vol, v); if (!ctx) return; master.gain.value = vol.master; sfxBus.gain.value = vol.sfx; musicBus.gain.value = vol.music * 0.5; ambBus.gain.value = vol.ambience; },
  setReverb(w, size) { if (!ctx) return; const t = ctx.currentTime; verbGain.gain.setTargetAtTime(w, t, 0.5); dryGain.gain.setTargetAtTime(1 - w * 0.4, t, 0.5); },
  muffle(on) { if (ctx) lowpass.frequency.setTargetAtTime(on ? 700 : 20000, ctx.currentTime, 0.2); },
  setListener(x, y, z, fx, fz) {
    listener = { x, y, z, fx, fz };
    if (!ctx) return; const L = ctx.listener;
    if (L.positionX) { L.positionX.value = x; L.positionY.value = y; L.positionZ.value = z; L.forwardX.value = fx; L.forwardY.value = 0; L.forwardZ.value = fz; L.upX.value = 0; L.upY.value = 1; L.upZ.value = 0; }
    else { L.setPosition(x, y, z); L.setOrientation(fx, 0, fz, 0, 1, 0); }
  },
  ambience(levels) { if (!ctx) return; for (const k in levels) if (amb[k]) { const t = ctx.currentTime; amb[k].gain.gain.setTargetAtTime(levels[k] * (amb[k].base || 1), t, 1.2); } },
  heartbeat(level) { if (ctx) amb.heart.level = level; },
  tick(dt) {
    if (!ctx) return;
    // heartbeat scheduler
    const h = amb.heart; h.t = (h.t || 0) - dt;
    if (h.level > 0.05 && h.t <= 0) { h.t = 0.9 - h.level * 0.35; thump(48, 0.18 * h.level, 0); thump(42, 0.13 * h.level, 0.16); }
    // random environmental one-shots
    this._env = (this._env || 0) - dt;
    if (this._env <= 0 && this.envMode) { this._env = 2 + Math.random() * 6; envEvent(this.envMode); }
    updateMusic(dt);
  },
  play(name, o = {}) { if (!ctx || vol.master <= 0) return; try { SFX[name] && SFX[name](o); } catch (e) { /* audio must never break the game */ } },
  music(state) { if (state !== musicState) { musicState = state; nextChord = 0; } },
  pa(text, tts) {
    this.play('chime');
    if (tts && 'speechSynthesis' in window) { setTimeout(() => { const u = new SpeechSynthesisUtterance(text); u.rate = 0.92; u.pitch = 0.75; u.volume = vol.master * 0.7; speechSynthesis.speak(u); }, 900); }
  },
  say(text, pitch = 1, rate = 1) { if (!('speechSynthesis' in window)) return; speechSynthesis.cancel(); const u = new SpeechSynthesisUtterance(text); u.pitch = pitch; u.rate = rate; u.volume = vol.master; const vs = speechSynthesis.getVoices().filter(v => v.lang.startsWith('en')); if (vs.length) u.voice = vs[Math.abs(Math.floor(pitch * 97)) % vs.length]; speechSynthesis.speak(u); },
  stopSay() { if ('speechSynthesis' in window) speechSynthesis.cancel(); },
};

function impulse(sec, decay) { const n = ctx.sampleRate * sec, b = ctx.createBuffer(2, n, ctx.sampleRate); for (let c = 0; c < 2; c++) { const d = b.getChannelData(c); for (let i = 0; i < n; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / n, decay); } return b; }
function noiseSrc() { const s = ctx.createBufferSource(); s.buffer = noiseBuf; s.loop = true; s.loopStart = Math.random(); return s; }
function noiseLayer(type, f, q, g) { const s = noiseSrc(), fl = ctx.createBiquadFilter(); fl.type = type; fl.frequency.value = f; fl.Q.value = q; const gn = ctx.createGain(); gn.gain.value = g; s.connect(fl); fl.connect(gn); s.start(0, Math.random()); gn.filter = fl; return gn; }
function loopLayer(make) { const node = make(); const gain = ctx.createGain(); gain.gain.value = 0; node.connect(gain); gain.connect(ambBus); return { gain, node }; }
function babble(n) {
  const out = ctx.createGain(); out.gain.value = 0.35;
  for (let i = 0; i < n; i++) {
    const o = ctx.createOscillator(); o.type = 'sawtooth'; o.frequency.value = 90 + Math.random() * 90;
    const f1 = ctx.createBiquadFilter(); f1.type = 'bandpass'; f1.Q.value = 4; f1.frequency.value = 600;
    const am = ctx.createGain(); am.gain.value = 0;
    const lfo = ctx.createOscillator(); lfo.type = 'square'; lfo.frequency.value = 2 + Math.random() * 4; const lg = ctx.createGain(); lg.gain.value = 0.05; lfo.connect(lg); lg.connect(am.gain);
    const fl = ctx.createOscillator(); fl.frequency.value = 0.7 + Math.random() * 2; const flg = ctx.createGain(); flg.gain.value = 400; fl.connect(flg); flg.connect(f1.frequency);
    const pl = ctx.createOscillator(); pl.frequency.value = 0.3 + Math.random(); const plg = ctx.createGain(); plg.gain.value = 25; pl.connect(plg); plg.connect(o.frequency);
    o.connect(f1); f1.connect(am); am.connect(out); [o, lfo, fl, pl].forEach(x => x.start());
  }
  const lp = ctx.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 1400; out.connect(lp); return lp;
}
function crickets() { const o = ctx.createOscillator(); o.frequency.value = 4400; const am = ctx.createGain(); am.gain.value = 0; const l = ctx.createOscillator(); l.type = 'square'; l.frequency.value = 18; const lg = ctx.createGain(); lg.gain.value = 0.02; const l2 = ctx.createOscillator(); l2.frequency.value = 0.6; const l2g = ctx.createGain(); l2g.gain.value = 0.02; l.connect(lg); lg.connect(am.gain); l2.connect(l2g); l2g.connect(am.gain); o.connect(am); [o, l, l2].forEach(x => x.start()); return am; }

// spatial output node for a one-shot
function out(o, gain = 1) {
  const g = ctx.createGain(); g.gain.value = gain * (o.vol ?? 1);
  if (o.pos) {
    const p = ctx.createPanner(); p.panningModel = 'HRTF'; p.distanceModel = 'inverse'; p.refDistance = o.ref || 2.5; p.maxDistance = 200; p.rolloffFactor = o.roll || 1.2;
    if (p.positionX) { p.positionX.value = o.pos.x; p.positionY.value = o.pos.y; p.positionZ.value = o.pos.z; } else p.setPosition(o.pos.x, o.pos.y, o.pos.z);
    g.connect(p); p.connect(o.bus || sfxBus);
  } else g.connect(o.bus || sfxBus);
  return g;
}
function env(g, t, a, d, peak = 1) { g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(peak, t + a); g.gain.exponentialRampToValueAtTime(0.0001, t + a + d); }
function burst(o, { type = 'bandpass', f = 1000, q = 1, a = 0.002, d = 0.1, g = 1, f2 = null, delay = 0 }) {
  const t = ctx.currentTime + delay, s = noiseSrc(), fl = ctx.createBiquadFilter(), gn = ctx.createGain();
  fl.type = type; fl.frequency.setValueAtTime(f, t); if (f2) fl.frequency.exponentialRampToValueAtTime(f2, t + a + d); fl.Q.value = q;
  s.connect(fl); fl.connect(gn); gn.connect(out(o, g)); env(gn, t, a, d); s.start(t, Math.random() * 1.5); s.stop(t + a + d + 0.05);
}
function tone(o, { f = 440, f2 = null, type = 'sine', a = 0.005, d = 0.3, g = 0.5, delay = 0 }) {
  const t = ctx.currentTime + delay, osc = ctx.createOscillator(), gn = ctx.createGain();
  osc.type = type; osc.frequency.setValueAtTime(f, t); if (f2) osc.frequency.exponentialRampToValueAtTime(f2, t + a + d);
  osc.connect(gn); gn.connect(out(o, g)); env(gn, t, a, d); osc.start(t); osc.stop(t + a + d + 0.05);
}
function thump(f, g, delay) { tone({ bus: amb.heart.gain }, { f, f2: f * 0.6, a: 0.01, d: 0.12, g, delay }); }
function metal(o, base = 180, d = 1.2, g = 0.3, delay = 0) { for (const r of [1, 2.76, 5.4, 8.93, 13.3]) tone(o, { f: base * r * (0.98 + Math.random() * 0.04), d: d / Math.sqrt(r), g: g / r, delay }); }
function voiceBlip(o, pitch = 1, dur = 0.12, delay = 0, g = 0.15) {
  const t = ctx.currentTime + delay, osc = ctx.createOscillator(); osc.type = 'sawtooth'; osc.frequency.setValueAtTime(110 * pitch * (0.9 + Math.random() * 0.25), t); osc.frequency.linearRampToValueAtTime(110 * pitch * (0.8 + Math.random() * 0.4), t + dur);
  const f1 = ctx.createBiquadFilter(); f1.type = 'bandpass'; f1.Q.value = 5; f1.frequency.setValueAtTime(500 + Math.random() * 600, t); f1.frequency.linearRampToValueAtTime(700 + Math.random() * 900, t + dur);
  const f2 = ctx.createBiquadFilter(); f2.type = 'bandpass'; f2.Q.value = 6; f2.frequency.value = 1800 + Math.random() * 800;
  const gn = ctx.createGain(); osc.connect(f1); osc.connect(f2); f1.connect(gn); f2.connect(gn); gn.connect(out(o, g)); env(gn, t, 0.02, dur); osc.start(t); osc.stop(t + dur + 0.05);
}

const SFX = {
  step(o) {
    const s = o.surface || 'concrete', k = o.run ? 1.4 : o.crouch ? 0.4 : 1;
    if (s === 'metal') { burst(o, { f: 2500, q: 2, d: 0.05, g: 0.35 * k }); metal(o, 320 + Math.random() * 80, 0.25, 0.05 * k); }
    else if (s === 'dirt' || s === 'grass') burst(o, { type: 'lowpass', f: 900, d: 0.09, g: 0.4 * k });
    else if (s === 'water') { burst(o, { f: 1200, q: 0.7, d: 0.18, g: 0.45 * k, f2: 500 }); }
    else if (s === 'wood') { burst(o, { f: 700, q: 1.5, d: 0.06, g: 0.4 * k }); tone(o, { f: 160, d: 0.05, g: 0.1 * k }); }
    else { burst(o, { f: 1400 + Math.random() * 500, q: 1.2, d: 0.05, g: 0.35 * k }); burst(o, { type: 'lowpass', f: 300, d: 0.06, g: 0.25 * k }); }
  },
  land(o) { burst(o, { type: 'lowpass', f: 400, d: 0.2, g: 0.8 }); },
  door(o) { burst(o, { type: 'lowpass', f: 250, d: 0.25, g: 0.9 }); metal(o, 140, 0.6, 0.12); },
  doorOpen(o) { burst(o, { f: 900, q: 3, d: 0.5, g: 0.12, f2: 1400 }); tone(o, { f: 300, f2: 340, d: 0.4, g: 0.05, type: 'triangle' }); },
  cellDoor(o) { burst(o, { type: 'lowpass', f: 300, a: 0.05, d: 0.9, g: 0.5 }); metal(o, 95, 1.6, 0.35, 0.85); burst(o, { type: 'lowpass', f: 200, d: 0.3, g: 1, delay: 0.85 }); },
  buzzer(o) { for (let i = 0; i < 3; i++) tone(o, { f: 110, type: 'square', a: 0.01, d: 0.45, g: 0.18, delay: i * 0.6 }); },
  alarm(o) { const t = ctx.currentTime, osc = ctx.createOscillator(), gn = ctx.createGain(); osc.type = 'sawtooth'; for (let i = 0; i < 6; i++) { osc.frequency.setValueAtTime(500, t + i * 1); osc.frequency.linearRampToValueAtTime(900, t + i * 1 + 0.5); osc.frequency.linearRampToValueAtTime(500, t + i * 1 + 1); } const f = ctx.createBiquadFilter(); f.frequency.value = 1800; osc.connect(f); f.connect(gn); gn.connect(out(o, 0.12)); gn.gain.setValueAtTime(1, t); gn.gain.setValueAtTime(1, t + 5.8); gn.gain.linearRampToValueAtTime(0, t + 6); osc.start(t); osc.stop(t + 6.1); },
  chime(o) { tone(o, { f: 784, d: 0.9, g: 0.15 }); tone(o, { f: 622, d: 0.9, g: 0.15, delay: 0.35 }); tone(o, { f: 523, d: 1.2, g: 0.15, delay: 0.7 }); },
  punch(o) { tone(o, { f: 110, f2: 45, d: 0.15, g: 0.9 }); burst(o, { f: 1800, q: 0.8, d: 0.04, g: 0.6 }); burst(o, { type: 'lowpass', f: 600, d: 0.08, g: 0.6 }); },
  heavyHit(o) { tone(o, { f: 80, f2: 35, d: 0.25, g: 1 }); burst(o, { type: 'lowpass', f: 900, d: 0.15, g: 0.9 }); },
  block(o) { tone(o, { f: 140, f2: 90, d: 0.08, g: 0.5 }); burst(o, { type: 'lowpass', f: 1200, d: 0.05, g: 0.4 }); },
  whoosh(o) { burst(o, { f: 600, q: 1.5, a: 0.03, d: 0.15, g: 0.25, f2: 2200 }); },
  baton(o) { tone(o, { f: 160, f2: 60, d: 0.12, g: 0.9 }); burst(o, { f: 2400, q: 2, d: 0.05, g: 0.5 }); },
  grunt(o) { voiceBlip(o, o.pitch || 0.8, 0.18, 0, 0.35); },
  pickup(o) { tone(o, { f: 900, d: 0.06, g: 0.15 }); tone(o, { f: 1300, d: 0.08, g: 0.12, delay: 0.05 }); burst(o, { f: 3000, d: 0.03, g: 0.1 }); },
  zip(o) { burst(o, { f: 3000, q: 2, a: 0.01, d: 0.25, g: 0.15, f2: 5000 }); },
  ui(o) { tone(o, { f: o.f || 620, d: 0.05, g: 0.08, type: 'triangle' }); },
  uiOpen(o) { tone(o, { f: 300, f2: 600, d: 0.15, g: 0.1, type: 'triangle' }); burst(o, { f: 2000, q: 1, d: 0.1, g: 0.05, f2: 4000 }); },
  uiClose(o) { tone(o, { f: 600, f2: 300, d: 0.12, g: 0.1, type: 'triangle' }); },
  uiConfirm(o) { tone(o, { f: 520, d: 0.08, g: 0.1, type: 'triangle' }); tone(o, { f: 780, d: 0.15, g: 0.1, type: 'triangle', delay: 0.07 }); },
  notify(o) { tone(o, { f: 440, d: 0.2, g: 0.08 }); tone(o, { f: 660, d: 0.3, g: 0.08, delay: 0.1 }); },
  mission(o) { [392, 523, 659, 784].forEach((f, i) => tone(o, { f, d: 0.8, g: 0.08, type: 'triangle', delay: i * 0.12 })); },
  fail(o) { [330, 262, 196].forEach((f, i) => tone(o, { f, d: 0.6, g: 0.1, type: 'sawtooth', delay: i * 0.18 })); },
  radio(o) { burst(o, { f: 2000, q: 3, d: 0.08, g: 0.3 }); for (let i = 0; i < 6; i++) voiceBlip(o, 1.1, 0.09, 0.1 + i * 0.11, 0.2); burst(o, { f: 2500, q: 2, d: 0.15, g: 0.25, delay: 0.8 }); },
  whistle(o) { tone(o, { f: 2800, f2: 3000, type: 'square', a: 0.02, d: 0.5, g: 0.06 }); tone(o, { f: 2900, type: 'square', a: 0.02, d: 0.25, g: 0.06, delay: 0.6 }); },
  shout(o) { const p = o.pitch || 1; for (let i = 0; i < 3; i++) voiceBlip(o, p * 1.6, 0.25, i * 0.27, 0.35); },
  talk(o) { const n = o.n || 4; for (let i = 0; i < n; i++) voiceBlip(o, o.pitch || 1, 0.08 + Math.random() * 0.08, i * 0.14, 0.12); },
  laugh(o) { for (let i = 0; i < 5; i++) voiceBlip(o, (o.pitch || 1) * 1.4, 0.07, i * 0.12, 0.15); },
  scream(o) { voiceBlip(o, 2.4, 0.8, 0, 0.3); },
  thunder(o) { burst({ ...o, bus: ambBus }, { type: 'lowpass', f: 300, a: 0.05 + (o.dist || 0) * 0.2, d: 3.5, g: 1.2, f2: 60 }); burst({ ...o, bus: ambBus }, { type: 'lowpass', f: 1200, a: 0.01, d: 0.4, g: (o.dist ? 0.2 : 0.8) }); },
  drip(o) { tone(o, { f: 1800 + Math.random() * 1200, f2: 600, d: 0.08, g: 0.08 }); },
  dog(o) { for (let i = 0; i < 2; i++) { tone(o, { f: 380, f2: 220, type: 'sawtooth', d: 0.12, g: 0.15, delay: i * 0.3 }); burst(o, { f: 900, d: 0.1, g: 0.2, delay: i * 0.3 }); } },
  splash(o) { burst(o, { f: 900, q: 0.5, a: 0.01, d: 0.6, g: 0.8, f2: 300 }); },
  scrape(o) { burst(o, { f: 3500, q: 6, a: 0.05, d: 0.6, g: 0.25, f2: 2500 }); metal(o, 600, 0.3, 0.05); },
  cut(o) { metal(o, 900, 0.2, 0.2); burst(o, { f: 4000, q: 3, d: 0.05, g: 0.4 }); },
  breaker(o) { burst(o, { type: 'lowpass', f: 500, d: 0.4, g: 1 }); tone(o, { f: 60, d: 1.5, g: 0.4, type: 'sawtooth' }); burst(o, { f: 5000, q: 1, d: 0.6, g: 0.3 }); },
  eat(o) { for (let i = 0; i < 3; i++) burst(o, { f: 1500, q: 2, d: 0.05, g: 0.15, delay: i * 0.2 }); },
  water(o) { burst(o, { f: 1500, q: 0.4, a: 0.2, d: 2.5, g: 0.3 }); },
  engine(o) { tone(o, { f: 45, f2: 70, type: 'sawtooth', a: 0.3, d: 4, g: 0.35 }); burst(o, { type: 'lowpass', f: 200, a: 0.3, d: 4, g: 0.5 }); },
  heartbeat() { },
};

function envEvent(mode) {
  const L = listener, rnd = (r) => ({ x: L.x + (Math.random() - 0.5) * r, y: L.y + 2, z: L.z + (Math.random() - 0.5) * r });
  if (mode === 'block') { const r = Math.random(); if (r < 0.3) SFX.shout({ pos: rnd(50), vol: 0.5, pitch: 0.8 + Math.random() * 0.5 }); else if (r < 0.45) SFX.cellDoor({ pos: rnd(60), vol: 0.4 }); else if (r < 0.6) SFX.laugh({ pos: rnd(30), vol: 0.4, pitch: 0.9 }); else if (r < 0.7) SFX.radio({ pos: rnd(30), vol: 0.35 }); else SFX.talk({ pos: rnd(20), n: 6, vol: 0.5, pitch: 0.8 + Math.random() * 0.4 }); }
  else if (mode === 'tunnel') { SFX.drip({ pos: rnd(20), vol: 0.8 }); if (Math.random() < 0.15) SFX.scrape({ pos: rnd(60), vol: 0.2 }); }
  else if (mode === 'yard') { const r = Math.random(); if (r < 0.3) SFX.shout({ pos: rnd(80), vol: 0.35 }); else if (r < 0.45) SFX.whistle({ pos: rnd(80), vol: 0.4 }); else if (r < 0.6) SFX.radio({ pos: rnd(40), vol: 0.25 }); else if (r < 0.7) SFX.dog({ pos: rnd(200), vol: 0.3 }); }
  else if (mode === 'night') { if (Math.random() < 0.3) SFX.dog({ pos: rnd(300), vol: 0.25 }); else if (Math.random() < 0.3) SFX.radio({ pos: rnd(60), vol: 0.2 }); }
  else if (mode === 'outside') { if (Math.random() < 0.25) SFX.dog({ pos: rnd(300), vol: 0.2 }); }
  else if (mode === 'solitary') { if (Math.random() < 0.4) SFX.scream({ pos: rnd(15), vol: 0.15 }); else SFX.drip({ pos: rnd(5), vol: 0.5 }); }
}

// --- adaptive score -------------------------------------------------------------
const CHORDS = { explore: [[45, 52, 57, 60], [41, 48, 53, 57], [43, 50, 55, 58], [40, 47, 52, 55]], menu: [[38, 45, 50, 53], [34, 41, 46, 50], [36, 43, 48, 51], [33, 40, 45, 48]], tension: [[40, 46, 52, 55], [41, 47, 53, 56]], chase: [[40, 47, 52, 55], [38, 45, 50, 54], [41, 48, 53, 57]], solitary: [[36, 42, 48]], end: [[45, 52, 57, 61, 64], [50, 57, 62, 66], [47, 54, 59, 62, 66], [52, 59, 64, 68]] };
const mtof = m => 440 * Math.pow(2, (m - 69) / 12);
function updateMusic(dt) {
  musicTimer -= dt; pulseT -= dt;
  if (musicState === 'none') { if (musicNodes.length) fadeMusic(); return; }
  const set = CHORDS[musicState] || CHORDS.explore;
  const len = musicState === 'chase' ? 3.2 : musicState === 'tension' ? 5 : 9;
  if (musicTimer <= 0) {
    musicTimer = len; fadeMusic(len * 0.5);
    const ch = set[chordIdx++ % set.length], t = ctx.currentTime;
    for (const n of ch) {
      for (const det of [-6, 6]) {
        const o = ctx.createOscillator(); o.type = musicState === 'chase' ? 'sawtooth' : 'triangle'; o.frequency.value = mtof(n); o.detune.value = det;
        const f = ctx.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = musicState === 'chase' ? 1400 : 700; f.Q.value = 2;
        const g = ctx.createGain(); g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(0.05, t + len * 0.35); g.gain.setValueAtTime(0.05, t + len * 0.8); g.gain.linearRampToValueAtTime(0, t + len * 1.3);
        o.connect(f); f.connect(g); g.connect(musicBus); o.start(t); o.stop(t + len * 1.35); musicNodes.push({ g, o });
      }
    }
    // sparse piano-like notes over the pad
    if (musicState === 'explore' || musicState === 'menu' || musicState === 'end') for (let i = 0; i < 3; i++) if (Math.random() < 0.7) { const n = ch[Math.floor(Math.random() * ch.length)] + 12 + (Math.random() < 0.3 ? 12 : 0); tone({ bus: musicBus }, { f: mtof(n), type: 'sine', a: 0.01, d: 2.5, g: 0.06, delay: i * len / 3 + Math.random() }); }
  }
  if ((musicState === 'chase' || musicState === 'tension') && pulseT <= 0) {
    pulseT = musicState === 'chase' ? 0.4 : 0.8;
    tone({ bus: musicBus }, { f: musicState === 'chase' ? 55 : 41, f2: 30, a: 0.005, d: 0.25, g: 0.5 });
    if (musicState === 'chase') burst({ bus: musicBus }, { f: 6000, q: 1, d: 0.04, g: 0.1, delay: 0.2 });
  }
}
function fadeMusic(time = 1) { const t = ctx.currentTime; for (const m of musicNodes) { try { m.g.gain.cancelScheduledValues(t); m.g.gain.setTargetAtTime(0, t, time / 3); m.o.stop(t + time + 0.5); } catch (e) { } } musicNodes = []; }
