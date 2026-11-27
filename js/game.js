// Central game state: clock, schedule, inventory, reputation, flags, events, save/load.
export const ITEMS = {
  cigarettes: { name: 'Cigarettes', desc: 'The real currency inside. Everyone takes them.', value: 1, icon: '🚬', stack: true },
  coffee: { name: 'Instant Coffee', desc: 'A guard would kill for this at 3 a.m. Restores stamina.', value: 3, icon: '☕', use: 'stamina' },
  snack: { name: 'Honey Bun', desc: 'Commissary gold. Restores a little health.', value: 2, icon: '🍯', use: 'heal10' },
  tray: { name: 'Food Tray', desc: 'Grey, warm, technically food. Eat to recover.', value: 1, icon: '🍽️', use: 'heal25' },
  sugar: { name: 'Sugar Packets', desc: 'Stolen from the kitchen. Half of a recipe.', value: 2, icon: '🧂', contraband: true },
  yeast: { name: 'Yeast', desc: 'Lou would know what to do with this.', value: 3, icon: '🍞', contraband: true },
  hooch: { name: 'Pruno', desc: 'Fermented fruit in a trash bag. Valuable, and very illegal.', value: 12, icon: '🫙', contraband: true },
  spoon: { name: 'Bent Spoon', desc: 'Sharpened on one side. Could pry something loose.', value: 2, icon: '🥄', contraband: true },
  knife: { name: 'Paring Knife', desc: 'Kitchen blade. A weapon if equipped. Guards will lose their minds.', value: 10, icon: '🔪', contraband: true, weapon: 18 },
  shiv: { name: 'Shiv', desc: 'Scrap metal and tape. A weapon if equipped.', value: 8, icon: '🗡️', contraband: true, weapon: 14 },
  scrap: { name: 'Metal Scrap', desc: 'A strip of steel. Crafting material.', value: 1, icon: '🔩' },
  tape: { name: 'Duct Tape', desc: 'Holds the world together.', value: 2, icon: '🩹' },
  wire: { name: 'Copper Wire', desc: 'Pulled out of a junction box.', value: 2, icon: '➰' },
  paperclip: { name: 'Paperclips', desc: 'Small, bendable, useful.', value: 1, icon: '📎' },
  lockpick: { name: 'Lockpick Set', desc: 'Opens simple locks. Slow and noisy.', value: 15, icon: '🗝️', contraband: true },
  screwdriver: { name: 'Screwdriver', desc: 'Flathead. Fits the vent screws in your cell.', value: 10, icon: '🪛', contraband: true },
  cutters: { name: 'Bolt Cutters', desc: 'Heavy. Cuts chain, grates and razor wire.', value: 25, icon: '✂️', contraband: true },
  rope: { name: 'Climbing Rope', desc: 'Thirty feet of gym rope with a knotted grapple of pipe.', value: 15, icon: '🪢', contraband: true },
  uniform: { name: 'Guard Uniform', desc: 'Navy shirt, black slacks, badge. Locker #14 — Ofc. Hendricks, on leave.', value: 30, icon: '👔', contraband: true, wear: true },
  keycard: { name: 'Security Keycard', desc: "Captain Voss's keycard. Opens checkpoints and staff doors.", value: 40, icon: '💳', contraband: true },
  maintkey: { name: 'Maintenance Key', desc: 'Brass key tagged MAINT. Utility doors, tunnel gates, power house.', value: 20, icon: '🔑', contraband: true },
  medkey: { name: 'Infirmary Key', desc: "Dr. Okafor's spare. Pharmacy and basement.", value: 20, icon: '🗝️', contraband: true },
  flashlight: { name: 'Flashlight', desc: 'Dented, but it works. Toggle with [L].', value: 6, icon: '🔦', contraband: true },
  battery: { name: 'Battery', desc: 'D-cell. Crafting material.', value: 1, icon: '🔋' },
  fuse: { name: 'Insulated Fuse Puller', desc: 'Lets you pull the main breaker without frying.', value: 8, icon: '🧤', contraband: true },
  painkillers: { name: 'Painkillers', desc: 'Restores health and numbs injuries for a while.', value: 6, icon: '💊', use: 'painkillers' },
  bandage: { name: 'Bandage', desc: 'Stops bleeding.', value: 3, icon: '🩹', use: 'bandage' },
  sedative: { name: 'Sedatives', desc: 'Strong. Twitch has been begging for these.', value: 10, icon: '💉', contraband: true },
  antibiotics: { name: 'Heart Medication', desc: 'Nitroglycerin & antibiotics. Could save an old man.', value: 12, icon: '💊' },
  book: { name: 'Paperback', desc: '"The Count of Monte Cristo." Someone underlined the escape.', value: 2, icon: '📕' },
  pencil: { name: 'Pencil Stub', desc: 'For letters home.', value: 1, icon: '✏️' },
  lighter: { name: 'Lighter', desc: 'Contraband flame.', value: 5, icon: '🔥', contraband: true },
  phone: { name: 'Burner Phone', desc: 'No signal inside the walls. Worth a fortune in trade.', value: 35, icon: '📱', contraband: true },
  ledger: { name: "Voss's Ledger", desc: 'Payments from Harlow Linen Services. "D. Pike — resolved. G. handled it."', value: 0, icon: '📒', evidence: true, contraband: true },
  safedocs: { name: "Danny's Statement", desc: "Danny Pike's handwritten statement to police, never filed. It names the trucks.", value: 0, icon: '📄', evidence: true, contraband: true },
  confession: { name: "Curtis's Confession", desc: 'Signed. "Detective Glenn Voss paid me $2,000 to say I saw Elijah Brooks."', value: 0, icon: '✍️', evidence: true },
  autopsy: { name: 'Reed Autopsy File', desc: 'Inmate Marcus Reed, "suicide" in segregation. Injuries say otherwise.', value: 0, icon: '🗂️', evidence: true, contraband: true },
  package: { name: "Lou's Package", desc: 'Taped shut. Do not open. Deliver to Roach in Block B.', value: 0, icon: '📦', contraband: true, quest: true },
};
export const RECIPES = [
  { out: 'shiv', need: { scrap: 1, tape: 1 }, desc: 'Wrap a grip around sharpened scrap.' },
  { out: 'lockpick', need: { paperclip: 1, wire: 1 }, desc: 'Bend tension wrench and rake from wire and clips.' },
  { out: 'hooch', need: { sugar: 1, yeast: 1, tray: 1 }, desc: 'Ferment fruit and sugar. Takes patience. And a strong stomach.' },
  { out: 'flashlight', need: { battery: 1, wire: 1, scrap: 1 }, desc: 'A crude torch from scrap and a battery.' },
];

// Daily schedule (minutes from midnight)
export const SCHEDULE = [
  [0, 'lockdown', 'Lights Out'], [360, 'wake', 'Morning Count'], [390, 'breakfast', 'Breakfast'], [450, 'work', 'Work Detail'],
  [690, 'lunch', 'Lunch'], [750, 'yard', 'Yard Time'], [990, 'count', 'Afternoon Count'], [1020, 'dinner', 'Dinner'],
  [1080, 'free', 'Free Time'], [1260, 'lockup', 'Return to Cells'], [1290, 'lockdown', 'Lockdown'],
];

const listeners = {};
export const G = {
  time: 0, flags: {}, inv: [], stash: [], rep: { respect: 0, guards: 0, saints: -10, kitchen: 0, lifers: 0 }, heat: 0, strikes: 0,
  missions: {}, journal: [], notesRead: [], discovered: [], rel: {}, memory: {}, equipped: null, wearing: null,
  job: null, health: 100, stamina: 100, injuries: {}, blackoutUntil: 0, weather: { rain: 0, storm: 0, fog: 0.2 }, lastWeatherDay: 0,
  settings: { quality: 'high', fov: 70, sens: 1, invertY: false, master: 0.8, music: 0.55, sfx: 0.9, ambience: 0.8, subtitles: true, tts: false, timeScale: 1, camera: 'third', bloom: true, ao: true, grain: true, motion: true, hints: true },
  mode: 'menu',
  on(ev, fn) { (listeners[ev] || (listeners[ev] = [])).push(fn); },
  emit(ev, data) { (listeners[ev] || []).forEach(f => f(data)); },
  get day() { return Math.floor(this.time / 1440) + 1; },
  get minute() { return this.time % 1440; },
  get hour() { return Math.floor(this.minute / 60); },
  get weekday() { return ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][(this.day - 1) % 7]; },
  clock() { const m = this.minute; return `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(Math.floor(m % 60)).padStart(2, '0')}`; },
  get phase() { const m = this.minute; let p = SCHEDULE[0]; for (const s of SCHEDULE) if (m >= s[0]) p = s; return p[1]; },
  get phaseName() { const m = this.minute; let p = SCHEDULE[0]; for (const s of SCHEDULE) if (m >= s[0]) p = s; return p[2]; },
  get night() { const m = this.minute; return m < 360 || m > 1230; },
  get cellsOpen() { const m = this.minute; return (m >= 390 && m < 990) || (m >= 1020 && m < 1290); },
  get workTime() { const m = this.minute; return m >= 440 && m < 1000; },
  get blackout() { return this.time < this.blackoutUntil; },
  isWeekday() { return (this.day - 1) % 7 < 5; },

  has(id, n = 1) { const s = this.inv.find(i => i.id === id); return !!s && s.n >= n; },
  count(id) { const s = this.inv.find(i => i.id === id); return s ? s.n : 0; },
  give(id, n = 1, quiet = false) {
    const s = this.inv.find(i => i.id === id); if (s) s.n += n; else this.inv.push({ id, n });
    if (!quiet) this.emit('notify', { text: `+${n > 1 ? n + ' ' : ''}${ITEMS[id].name}`, icon: ITEMS[id].icon, kind: 'item' });
    this.emit('inv'); this.emit('item', id);
  },
  take(id, n = 1) { const s = this.inv.find(i => i.id === id); if (!s || s.n < n) return false; s.n -= n; if (s.n <= 0) { this.inv.splice(this.inv.indexOf(s), 1); if (this.equipped === id) this.equipped = null; if (this.wearing === id) this.setWearing(null); } this.emit('inv'); return true; },
  contrabandCarried() { return this.inv.filter(i => ITEMS[i.id].contraband); },
  setWearing(id) { this.wearing = id; this.emit('wear', id); },
  addRep(k, v, why) {
    this.rep[k] = Math.max(-100, Math.min(100, (this.rep[k] || 0) + v));
    if (why && Math.abs(v) >= 3) this.emit('notify', { text: `${labelRep(k)} ${v > 0 ? '▲' : '▼'} ${why}`, kind: v > 0 ? 'good' : 'bad' });
  },
  addHeat(v, why) { const o = this.heat; this.heat = Math.max(0, Math.min(100, this.heat + v)); if (why && v > 0) this.emit('notify', { text: `Guard heat ▲ ${why}`, kind: 'bad' }); if (Math.floor(o / 25) !== Math.floor(this.heat / 25)) this.emit('heat', this.heat); },
  opinion(id) { return this.rel[id] ?? 0; },
  addOpinion(id, v) { this.rel[id] = Math.max(-100, Math.min(100, (this.rel[id] ?? 0) + v)); },
  remember(id, what) { (this.memory[id] || (this.memory[id] = [])).push({ what, t: this.time }); },
  remembers(id, what) { return (this.memory[id] || []).some(m => m.what === what); },
  flag(k, v = true) { const was = this.flags[k]; this.flags[k] = v; if (was !== v) this.emit('flag', k); },
  journalAdd(title, text, kind = 'story') { if (this.journal.some(j => j.title === title)) return; this.journal.unshift({ title, text, kind, day: this.day, time: this.clock() }); this.emit('notify', { text: `Journal updated: ${title}`, kind: 'journal' }); },
  save(slot = 'auto') {
    const data = { v: 3, time: this.time, flags: this.flags, inv: this.inv, stash: this.stash, rep: this.rep, heat: this.heat, strikes: this.strikes, missions: this.missions, journal: this.journal, notesRead: this.notesRead, discovered: this.discovered, rel: this.rel, memory: this.memory, equipped: this.equipped, wearing: this.wearing, job: this.job, health: this.health, injuries: this.injuries, blackoutUntil: this.blackoutUntil, weather: this.weather, lastWeatherDay: this.lastWeatherDay, extra: this.saveExtra ? this.saveExtra() : null, at: Date.now() };
    try { localStorage.setItem('ashgrove_save_' + slot, JSON.stringify(data)); } catch (e) { return false; }
    return true;
  },
  loadData(slot = 'auto') { try { const s = localStorage.getItem('ashgrove_save_' + slot); return s ? JSON.parse(s) : null; } catch (e) { return null; } },
  apply(d) { for (const k of ['time', 'flags', 'inv', 'stash', 'rep', 'heat', 'strikes', 'missions', 'journal', 'notesRead', 'discovered', 'rel', 'memory', 'equipped', 'wearing', 'job', 'health', 'injuries', 'blackoutUntil', 'weather', 'lastWeatherDay']) if (d[k] !== undefined) this[k] = d[k]; },
  saveSlots() { const out = []; for (const s of ['auto', '1', '2', '3']) { const d = this.loadData(s); out.push({ slot: s, d }); } return out; },
  loadSettings() { try { const s = JSON.parse(localStorage.getItem('ashgrove_settings') || 'null'); if (s) Object.assign(this.settings, s); } catch (e) { } },
  saveSettings() { try { localStorage.setItem('ashgrove_settings', JSON.stringify(this.settings)); } catch (e) { } },
  reset() {
    Object.assign(this, { time: 0, flags: {}, inv: [], stash: [], rep: { respect: 0, guards: 0, saints: -10, kitchen: 0, lifers: 0 }, heat: 0, strikes: 0, missions: {}, journal: [], notesRead: [], discovered: [], rel: {}, memory: {}, equipped: null, wearing: null, job: null, health: 100, stamina: 100, injuries: {}, blackoutUntil: 0, weather: { rain: 0, storm: 0, fog: 0.2 }, lastWeatherDay: 0 });
  },
};
export function labelRep(k) { return { respect: 'Respect', guards: 'Guard trust', saints: 'Iron Saints', kitchen: 'Kitchen Crew', lifers: 'Lifers' }[k] || k; }
