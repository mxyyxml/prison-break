extends Node
## Global game state: clock & schedule, inventory, reputation, relationships, flags, missions, save/load.

signal notify(text: String, kind: String)
signal inventory_changed
signal flag_changed(key: String)
signal phase_changed(phase: String)
signal stats_changed

const ITEMS := {
	"cigarettes": {"name": "Cigarettes", "desc": "The real currency inside. Everyone takes them.", "value": 1, "cat": "currency", "stack": true},
	"coffee": {"name": "Instant Coffee", "desc": "Restores energy. Guards on night shift would kill for it.", "value": 3, "cat": "food", "use": "energy40"},
	"snack": {"name": "Honey Bun", "desc": "Commissary gold. Restores hunger and a little health.", "value": 2, "cat": "food", "use": "food25"},
	"tray": {"name": "Food Tray", "desc": "Grey, warm, technically food.", "value": 1, "cat": "food", "use": "food60"},
	"sugar": {"name": "Sugar Packets", "desc": "Stolen from the kitchen. Half a recipe.", "value": 2, "cat": "material", "contraband": true},
	"yeast": {"name": "Yeast", "desc": "Lou would know what to do with this.", "value": 3, "cat": "material", "contraband": true},
	"hooch": {"name": "Pruno", "desc": "Fermented fruit in a trash bag. Valuable and very illegal.", "value": 12, "cat": "trade", "contraband": true},
	"spoon": {"name": "Sharpened Spoon", "desc": "Pries loose mortar. Slowly.", "value": 2, "cat": "tool", "contraband": true},
	"knife": {"name": "Paring Knife", "desc": "Kitchen blade. Equip as a weapon. Guards will lose their minds.", "value": 10, "cat": "weapon", "contraband": true, "weapon": 18},
	"shiv": {"name": "Shiv", "desc": "Scrap metal and tape. Equip as a weapon.", "value": 8, "cat": "weapon", "contraband": true, "weapon": 14},
	"scrap": {"name": "Metal Scrap", "desc": "A strip of steel. Crafting material.", "value": 1, "cat": "material"},
	"tape": {"name": "Duct Tape", "desc": "Holds the world together.", "value": 2, "cat": "material"},
	"wire": {"name": "Copper Wire", "desc": "Pulled out of a junction box.", "value": 2, "cat": "material"},
	"paperclip": {"name": "Paperclips", "desc": "Small, bendable, useful.", "value": 1, "cat": "material"},
	"lockpick": {"name": "Lockpick Set", "desc": "Opens simple locks. Slow and noisy.", "value": 15, "cat": "tool", "contraband": true},
	"screwdriver": {"name": "Screwdriver", "desc": "Flathead. Fits the vent screws in your cell.", "value": 10, "cat": "tool", "contraband": true},
	"cutters": {"name": "Bolt Cutters", "desc": "Cuts chain, grates and razor wire.", "value": 25, "cat": "tool", "contraband": true},
	"rope": {"name": "Climbing Rope", "desc": "Thirty feet of gym rope knotted to a pipe grapple.", "value": 15, "cat": "tool", "contraband": true},
	"uniform": {"name": "Guard Uniform", "desc": "Locker #14, Ofc. Hendricks, on leave. Equip to wear it.", "value": 30, "cat": "disguise", "contraband": true},
	"keycard": {"name": "Security Keycard", "desc": "Captain Voss's keycard. Opens checkpoints and staff doors.", "value": 40, "cat": "key", "contraband": true},
	"maintkey": {"name": "Maintenance Key", "desc": "Brass key tagged MAINT. Utility doors, tunnel gates, power house.", "value": 20, "cat": "key", "contraband": true},
	"medkey": {"name": "Infirmary Key", "desc": "Dr. Okafor's spare. Pharmacy and basement.", "value": 20, "cat": "key", "contraband": true},
	"flashlight": {"name": "Flashlight", "desc": "Dented, but it works. Toggle with the Light key.", "value": 6, "cat": "tool", "contraband": true},
	"battery": {"name": "Battery", "desc": "D-cell. Crafting material.", "value": 1, "cat": "material"},
	"fuse": {"name": "Insulated Fuse Puller", "desc": "Lets you pull the main breaker without frying.", "value": 8, "cat": "tool", "contraband": true},
	"painkillers": {"name": "Painkillers", "desc": "Restores health and numbs injuries.", "value": 6, "cat": "medical", "use": "painkillers"},
	"bandage": {"name": "Bandage", "desc": "Stops bleeding.", "value": 3, "cat": "medical", "use": "bandage"},
	"sedative": {"name": "Sedatives", "desc": "Strong. Curtis has been begging for these.", "value": 10, "cat": "medical", "contraband": true},
	"heartmeds": {"name": "Heart Medication", "desc": "Nitroglycerin. Could save an old man.", "value": 12, "cat": "medical"},
	"book": {"name": "Paperback", "desc": "\"The Count of Monte Cristo.\" Someone underlined the escape.", "value": 2, "cat": "trade"},
	"lighter": {"name": "Lighter", "desc": "Contraband flame.", "value": 5, "cat": "tool", "contraband": true},
	"phone": {"name": "Burner Phone", "desc": "No signal inside the walls. Worth a fortune in trade.", "value": 35, "cat": "trade", "contraband": true},
	"ledger": {"name": "Voss's Ledger", "desc": "Payments from Harlow Linen Services. \"D. Pike - resolved. G. handled it.\"", "value": 0, "cat": "evidence", "contraband": true},
	"statement": {"name": "Danny's Statement", "desc": "Danny Pike's handwritten statement to police, never filed. It names the trucks.", "value": 0, "cat": "evidence", "contraband": true},
	"confession": {"name": "Curtis's Confession", "desc": "Signed: \"Detective Glenn Voss paid me $2,000 to say I saw Malik Carter.\"", "value": 0, "cat": "evidence"},
	"autopsy": {"name": "Reed Autopsy File", "desc": "Inmate Marcus Reed, \"suicide\" in segregation. Injuries say otherwise.", "value": 0, "cat": "evidence", "contraband": true},
	"package": {"name": "Lou's Package", "desc": "Taped shut. Deliver to Roach in Block B.", "value": 0, "cat": "quest", "contraband": true},
}
const RECIPES := [
	{"out": "shiv", "need": {"scrap": 1, "tape": 1}, "desc": "Wrap a grip around sharpened scrap."},
	{"out": "lockpick", "need": {"paperclip": 1, "wire": 1}, "desc": "Bend a tension wrench and rake from wire and clips."},
	{"out": "hooch", "need": {"sugar": 1, "yeast": 1, "tray": 1}, "desc": "Ferment fruit and sugar in a bag."},
	{"out": "flashlight", "need": {"battery": 1, "wire": 1, "scrap": 1}, "desc": "A crude torch from scrap and a battery."},
]
## [start_minute, id, label]
const SCHEDULE := [[0, "lockdown", "Lights Out"], [360, "wake", "Morning Count"], [390, "breakfast", "Breakfast"], [450, "work", "Work Detail"],
	[690, "lunch", "Lunch"], [750, "yard", "Yard Time"], [990, "count", "Afternoon Count"], [1020, "dinner", "Dinner"],
	[1080, "free", "Free Time"], [1260, "lockup", "Return to Cells"], [1290, "lockdown", "Lockdown"]]
const REP_LABELS := {"respect": "Respect", "guards": "Guard Trust", "saints": "Iron Saints", "kitchen": "Kitchen Crew", "lifers": "Lifers"}

var time = 0.0                       # game minutes since Day 1 00:00
var flags = {}
var inv: Array = []                   # [{id, n}]
var stash: Array = []
var rep = {}
var heat = 0.0
var strikes = 0
var missions = {}                    # id -> {state, step, done:[]}
var tracked = ""
var journal: Array = []
var notes_read: Array = []
var discovered: Array = []
var rel = {}                         # npc id -> opinion
var memory = {}                      # npc id -> [what]
var equipped = ""
var wearing = ""
var job = ""
var health = 100.0
var stamina = 100.0
var hunger = 100.0
var energy = 100.0
var injuries = {}                    # name -> severity
var blackout_until = 0.0
var weather = {"rain": 0.0, "storm": 0.0, "fog": 0.15}
var world_state = {}                 # removed pickups, door states etc.
var npc_state = {}
var player_pos = Vector3.ZERO
var player_yaw = 0.0
var stats = {"fights_won": 0, "fights_lost": 0, "items_found": 0, "days": 1, "escape_attempts": 0, "notes": 0, "distance": 0.0}
var mode = "menu"
var paused = false
var last_phase = ""

func _init() -> void:
	# Exported builds ship characters in extra packs (chars_N.pck, each under 100 MB) next to the main pack.
	if OS.has_feature("template"):
		var dir := OS.get_executable_path().get_base_dir()
		for f in DirAccess.get_files_at(dir):
			if f.begins_with("chars_") and f.ends_with(".pck") and not ProjectSettings.load_resource_pack(dir.path_join(f)):
				push_error("could not load " + f)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	reset()

func reset() -> void:
	time = 6 * 60 + 50; flags = {}; inv = []; stash = []; heat = 0.0; strikes = 0; missions = {}; tracked = ""; journal = []
	notes_read = []; discovered = []; rel = {}; memory = {}; equipped = ""; wearing = ""; job = ""
	health = 100.0; stamina = 100.0; hunger = 80.0; energy = 85.0; injuries = {}; blackout_until = 0.0
	weather = {"rain": 0.0, "storm": 0.0, "fog": 0.15}; world_state = {}; npc_state = {}
	rep = {"respect": 0, "guards": 0, "saints": -10, "kitchen": 0, "lifers": 0}
	stats = {"fights_won": 0, "fights_lost": 0, "items_found": 0, "days": 1, "escape_attempts": 0, "notes": 0, "distance": 0.0}
	last_phase = ""

# ---------------------------------------------------------------- clock
func day() -> int: return int(time / 1440.0) + 1
func minute() -> float: return fmod(time, 1440.0)
func hour() -> int: return int(minute() / 60.0)
func weekday() -> String: return ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][(day() - 1) % 7]
func is_weekday() -> bool: return (day() - 1) % 7 < 5
func clock() -> String:
	var m = minute(); return "%02d:%02d" % [int(m / 60.0), int(fmod(m, 60.0))]
func _sched() -> Array:
	var m = minute(); var p: Array = SCHEDULE[0]
	for s in SCHEDULE:
		if m >= s[0]: p = s
	return p
func phase() -> String: return _sched()[1]
func phase_name() -> String: return _sched()[2]
func is_night() -> bool:
	var m = minute(); return m < 360 or m > 1230
func cells_open() -> bool:
	var m = minute(); return (m >= 390 and m < 990) or (m >= 1020 and m < 1290)
func work_time() -> bool:
	var m = minute(); return m >= 440 and m < 1000
func blackout() -> bool: return time < blackout_until
func daylight() -> float:
	## 0 at night, 1 at noon
	var h = minute() / 60.0
	return clampf(sin((h - 6.0) / 13.5 * PI), 0.0, 1.0) if h > 5.5 and h < 20.5 else 0.0

func advance(minutes: float) -> void:
	time += minutes
	var p = phase()
	if p != last_phase:
		last_phase = p; phase_changed.emit(p)

# ---------------------------------------------------------------- inventory
func has(id: String, n := 1) -> bool: return count(id) >= n
func count(id: String) -> int:
	for s in inv:
		if s.id == id: return s.n
	return 0
func give(id: String, n := 1, quiet := false) -> void:
	var found = false
	for s in inv:
		if s.id == id: s.n += n; found = true
	if not found: inv.append({"id": id, "n": n})
	stats.items_found += n
	if not quiet: notify.emit("+%s%s" % [("%d " % n) if n > 1 else "", ITEMS[id].name], "item")
	inventory_changed.emit()
func take(id: String, n := 1) -> bool:
	for s in inv:
		if s.id == id:
			if s.n < n: return false
			s.n -= n
			if s.n <= 0:
				inv.erase(s)
				if equipped == id: equipped = ""
				if wearing == id: wearing = ""
			inventory_changed.emit(); return true
	return false
func contraband() -> Array:
	var out = []
	for s in inv:
		if ITEMS[s.id].get("contraband", false): out.append(s)
	return out
func can_craft(r: Dictionary) -> bool:
	for k in r.need:
		if not has(k, r.need[k]): return false
	return true
func craft(r: Dictionary) -> bool:
	if not can_craft(r): return false
	for k in r.need: take(k, r.need[k])
	give(r.out); return true

# ---------------------------------------------------------------- reputation & memory
func add_rep(k: String, v: int, why := "") -> void:
	rep[k] = clampi(rep.get(k, 0) + v, -100, 100)
	if why != "" and absi(v) >= 3: notify.emit("%s %s  %s" % [REP_LABELS.get(k, k), "▲" if v > 0 else "▼", why], "good" if v > 0 else "bad")
func add_heat(v: float, why := "") -> void:
	heat = clampf(heat + v, 0, 100)
	if why != "" and v > 0: notify.emit("Guard heat ▲  " + why, "bad")
func opinion(id: String) -> float: return rel.get(id, 0.0)
func add_opinion(id: String, v: float) -> void: rel[id] = clampf(rel.get(id, 0.0) + v, -100, 100)
func remember(id: String, what: String) -> void:
	if not memory.has(id): memory[id] = []
	if not memory[id].has(what): memory[id].append(what)
func remembers(id: String, what: String) -> bool: return memory.has(id) and memory[id].has(what)
func flag(k: String, v = true) -> void:
	var was = flags.get(k)
	flags[k] = v
	if was != v: flag_changed.emit(k)
func f(k: String) -> bool: return bool(flags.get(k, false))
func journal_add(title: String, text: String, kind := "story") -> void:
	for j in journal:
		if j.title == title: return
	journal.push_front({"title": title, "text": text, "kind": kind, "day": day(), "time": clock()})
	notify.emit("Journal updated: " + title, "journal")

# ---------------------------------------------------------------- multiplayer contexts
## Fields that belong to one player. Everything else (clock, story flags, missions, world, NPCs) is shared co-op state.
const PER_PLAYER := ["inv", "stash", "equipped", "wearing", "health", "stamina", "hunger", "energy", "injuries", "heat", "strikes", "stats", "job", "mode", "rel", "memory"]
const SHARED := ["time", "flags", "missions", "tracked", "journal", "notes_read", "discovered", "rep", "blackout_until", "weather", "world_state"]

## Swappable references (no copies): the server swaps a player's context in while running game logic for them.
func ctx_capture() -> Dictionary:
	var d := {}
	for k in PER_PLAYER: d[k] = get(k)
	return d
func ctx_apply(d: Dictionary) -> void:
	for k in d: set(k, d[k])
static func fresh_ctx() -> Dictionary:
	return {"inv": [], "stash": [], "equipped": "", "wearing": "", "health": 100.0, "stamina": 100.0, "hunger": 80.0, "energy": 85.0, "injuries": {},
		"heat": 0.0, "strikes": 0, "stats": {"fights_won": 0, "fights_lost": 0, "items_found": 0, "days": 1, "escape_attempts": 0, "notes": 0, "distance": 0.0},
		"job": "", "mode": "play", "rel": {}, "memory": {}}
## JSON-safe copies for the wire / save files.
func ctx_export(d: Dictionary) -> Dictionary: return JSON.parse_string(JSON.stringify(d))
func shared_export() -> Dictionary:
	var d := {}
	for k in SHARED: d[k] = get(k)
	return JSON.parse_string(JSON.stringify(d))
func shared_apply(d: Dictionary) -> void:
	for k in d:
		if k in SHARED: set(k, d[k])
	for s in inv: s.n = int(s.n)

# ---------------------------------------------------------------- save / load
const SAVE_DIR := "user://saves/"
func save_game(slot: String) -> bool:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var d = {"v": 1, "time": time, "flags": flags, "inv": inv, "stash": stash, "rep": rep, "heat": heat, "strikes": strikes, "missions": missions, "tracked": tracked,
		"journal": journal, "notes_read": notes_read, "discovered": discovered, "rel": rel, "memory": memory, "equipped": equipped, "wearing": wearing, "job": job,
		"health": health, "stamina": stamina, "hunger": hunger, "energy": energy, "injuries": injuries, "blackout_until": blackout_until, "weather": weather,
		"world_state": world_state, "npc_state": npc_state, "player_pos": [player_pos.x, player_pos.y, player_pos.z], "player_yaw": player_yaw, "stats": stats,
		"saved_at": Time.get_datetime_string_from_system(false, true), "location": flags.get("_location", "Ashgrove")}
	var fa = FileAccess.open(SAVE_DIR + slot + ".json", FileAccess.WRITE)
	if fa == null: return false
	fa.store_string(JSON.stringify(d)); fa.close(); return true
func read_save(slot: String) -> Dictionary:
	var p = SAVE_DIR + slot + ".json"
	if not FileAccess.file_exists(p): return {}
	var j = JSON.parse_string(FileAccess.get_file_as_string(p))
	return j if j is Dictionary else {}
func load_game(slot: String) -> bool:
	var d = read_save(slot)
	if d.is_empty(): return false
	for k in ["time", "flags", "inv", "stash", "rep", "heat", "strikes", "missions", "tracked", "journal", "notes_read", "discovered", "rel", "memory", "equipped", "wearing", "job",
			"health", "stamina", "hunger", "energy", "injuries", "blackout_until", "weather", "world_state", "npc_state", "player_yaw", "stats"]:
		if d.has(k): set(k, d[k])
	for s in inv: s.n = int(s.n)
	for s in stash: s.n = int(s.n)
	var pp: Array = d.get("player_pos", [0, 0, 0]); player_pos = Vector3(pp[0], pp[1], pp[2])
	last_phase = ""
	return true
func saves_list() -> Array:
	var out = []
	for s in ["auto", "checkpoint", "1", "2", "3"]: out.append({"slot": s, "d": read_save(s)})
	return out
func has_any_save() -> bool:
	for s in ["auto", "checkpoint", "1", "2", "3"]:
		if FileAccess.file_exists(SAVE_DIR + s + ".json"): return true
	return false
func latest_slot() -> String:
	var best = ""; var bt = 0
	for s in ["auto", "checkpoint", "1", "2", "3"]:
		var p = SAVE_DIR + s + ".json"
		if FileAccess.file_exists(p):
			var t = FileAccess.get_modified_time(p)
			if t > bt: bt = t; best = s
	return best
