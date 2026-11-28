class_name GameMain
extends Node
## Orchestrates DEADLOCK: boot & loading, menus, the simulation loop, interactions, law & order, escapes, endings.

const START_POS := Vector3(-66.5, 0.05, -34.0)

var world: PrisonWorld
var env: WorldEnv
var pop: Population
var player: Player
var story: Node
var ui: UI
var menu_cam: Camera3D
var menu_t = 0.0
var zone: Dictionary = {}
var zone_name = ""
var cells_open_state = false
var alert_level = 0.0          # 0..1 drives music
var chasers = 0
var cam_check_t = 0.0
var interact_hold = 0.0
var pickpocket_t = 0.0
var truck: Node3D
var truck_here = false
var weather_day = 0
var autosave_t = 0.0
var ending_shown = false
var hold_attack_done = false
var ready_done = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ui = UI.new(); ui.game = self; add_child(ui)
	GS.notify.connect(func(t, k): ui.notify(t, k))
	GS.phase_changed.connect(_on_phase)
	if "--smoke-test" in OS.get_cmdline_user_args(): _smoke_test(); return
	await _boot()

func _boot() -> void:
	ui.show_loading(0.0, "Processing intake")
	await get_tree().process_frame
	world = PrisonWorld.new(); add_child(world); Sound.world = world
	await world.build(func(p, t): ui.show_loading(p, t))
	ui.show_loading(0.8, "Lighting the yard")
	env = WorldEnv.new(); add_child(env); env.setup(world)
	await get_tree().physics_frame; await get_tree().physics_frame
	ui.show_loading(0.85, "Waking the inmates")
	story = load("res://scripts/story.gd").new(); story.game = self; add_child(story)
	player = Player.new(); player.game = self; add_child(player); player.global_position = START_POS
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	pop = Population.new(); add_child(pop); pop.process_mode = Node.PROCESS_MODE_PAUSABLE
	await get_tree().process_frame
	pop.setup(world, self, story)
	_make_truck()
	menu_cam = Camera3D.new(); add_child(menu_cam); menu_cam.far = 700
	ui.show_loading(1.0, "Ready")
	await get_tree().create_timer(0.3).timeout
	ui.hide_loading()
	ready_done = true
	if "--sim" in OS.get_cmdline_user_args():
		var sm = load("res://scripts/dev/shots.gd").new(); add_child(sm); sm.sim(self); return
	if "--shots" in OS.get_cmdline_user_args():
		var sh = load("res://scripts/dev/shots.gd").new(); add_child(sh); sh.run(self); return
	if "--autostart" in OS.get_cmdline_user_args(): new_game(true)
	else: show_menu()

# ======================================================================== flow
func show_menu() -> void:
	GS.mode = "menu"; get_tree().paused = false
	menu_cam.current = true; GS.time = 19 * 60 + 40
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sound.music("menu"); Sound.set_ambience({"wind": 0.6, "night": 0.3})
	ui.main_menu(true)

func new_game(skip_intro := false) -> void:
	GS.reset(); ui.main_menu(false); ending_shown = false; hold_attack_done = false
	for a in world.b.interacts:
		a.enabled = true; a.hidden = a.get("hidden0", a.hidden); a.hidden0 = a.hidden
	_reset_world_state()
	player.global_position = START_POS; player.yaw = PI / 2; player.facing_yaw = PI / 2; player.state = "normal"
	for n in pop.npcs:
		n.mode = "routine"; n.hp = n.def.get("hp", 100.0); n.global_position = pop._spawn_pos(n); n._choose()
	GS.time = 7 * 60 + 40
	player.cam.current = true
	if not skip_intro: await _intro()
	GS.mode = "play"; Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	story.start("m_arrival")
	ui.toast("ASHGROVE MAXIMUM SECURITY PENITENTIARY\nDay 1 · " + GS.weekday())
	Sound.music("explore")
	checkpoint()

func load_game(slot: String) -> void:
	if not GS.load_game(slot): ui.notify("Could not load save.", "bad"); return
	ui.main_menu(false); ui.pause(false); get_tree().paused = false; ending_shown = false
	_reset_world_state(); _apply_world_state()
	player.global_position = GS.player_pos + Vector3(0, 0.1, 0); player.yaw = GS.player_yaw; player.state = "normal"
	pop.load_state(GS.npc_state)
	player.cam.current = true; GS.mode = "play"; Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Sound.music("explore"); ui.notify("Game loaded.", "good")

func save_game(slot: String) -> void:
	GS.npc_state = pop.save_state(); GS.player_pos = player.global_position
	GS.flags["_location"] = zone_name
	if GS.save_game(slot): ui.notify("Game saved (%s)." % slot, "good")

func checkpoint() -> void:
	if GS.mode != "play": return
	GS.npc_state = pop.save_state(); GS.player_pos = player.global_position; GS.flags["_location"] = zone_name
	GS.save_game("checkpoint"); ui.notify("Checkpoint", "save")

func _reset_world_state() -> void:
	if world.named.has("grate_body") and is_instance_valid(world.named.grate_body): world.named.grate_body.get_child(0).disabled = false; world.named.grate_node.visible = true

func _apply_world_state() -> void:
	for a in world.b.interacts:
		if a.has("id") and GS.world_state.get("used_" + str(a.id), false) and a.get("once", false): a.enabled = false
	if GS.world_state.get("grate_cut", false): world.named.grate_body.get_child(0).disabled = true; world.named.grate_node.visible = false
	if GS.f("rug_moved"): world.named.lib_hatch.hidden = false

func _intro() -> void:
	GS.mode = "cutscene"; Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Sound.music("menu")
	var shots = [
		[Vector3(-160, 40, -260), Vector3(0, 0, 0), "Harlow County. 3:40 a.m.\nThe transport van took the long way, the way they always do."],
		[Vector3(60, 22, -150), Vector3(0, 4, -90), "MALIK CARTER. 34. Mechanic. Former Golden Gloves.\nConvicted of murdering his best friend, Danny Pike."],
		[Vector3(-30, 9, -100), Vector3(0, 3, -88), "Twenty-five years to life.\nHe has never stopped saying he didn't do it."],
		[Vector3(-130, 18, -20), Vector3(-80, 2, -34), "Nobody inside Ashgrove has ever listened.\nSomebody inside Ashgrove made sure of that."],
	]
	GS.time = 6 * 60 + 10; GS.weather = {"rain": 0.7, "storm": 0.2, "fog": 0.35}
	menu_cam.current = true
	for s in shots:
		menu_cam.global_position = s[0]; menu_cam.look_at(s[1])
		var tw = create_tween(); tw.tween_property(menu_cam, "global_position", s[0] + (s[1] - s[0]).normalized() * 18.0, 6.0)
		await ui.cinematic_text(s[2], 5.6)
		if Input.is_action_pressed("pause"): break
	GS.weather = {"rain": 0.15, "storm": 0.0, "fog": 0.2}
	await ui.fade(true, 0.6)
	player.cam.current = true; GS.time = 7 * 60 + 40
	await ui.fade(false, 0.8)

# ======================================================================== main loop
func _process(dt: float) -> void:
	if not ready_done: return
	if GS.mode == "menu":
		menu_t += dt * 0.05
		menu_cam.global_position = Vector3(cos(menu_t) * 150, 45 + sin(menu_t * 0.7) * 10, sin(menu_t) * 130)
		menu_cam.look_at(Vector3(0, 0, 0))
		env.update(dt, menu_cam, false)
		return
	var cam = player.cam if player.cam.current else menu_cam
	var indoors: bool = zone.get("indoor", false) or zone.get("underground", false)
	env.update(dt if not get_tree().paused else 0.0, cam, indoors)
	if get_tree().paused or GS.mode in ["menu", "ending"]: return
	if GS.mode in ["play", "dialogue", "trade"]:
		GS.advance(dt * float(Settings.v.time_scale) * (0.3 if GS.mode != "play" else 1.0))
	pop.update_all(dt)
	_doors_schedule()
	_zone_update()
	_security(dt)
	_truck_update(dt)
	story.check(dt)
	_weather_roll()
	_audio_mix()
	_escape_check()
	autosave_t += dt
	if autosave_t > 300 and GS.mode == "play": autosave_t = 0; save_game("auto")

func _unhandled_input(e: InputEvent) -> void:
	if not ready_done: return
	if e.is_action_pressed("pause"):
		if GS.mode == "play": ui.pause(true)
		elif GS.mode == "paused": ui.pause(false)
		elif GS.mode in ["inventory", "map", "journal", "missions", "trade", "document", "panel"]: ui.close_panel()
		elif GS.mode == "dialogue": close_dialogue()
		return
	if GS.mode != "play":
		if GS.mode in ["inventory", "map", "journal", "missions"]:
			for a in ["inventory", "map", "journal", "missions"]:
				if e.is_action_pressed(a): ui.close_panel(); return
		return
	if e.is_action_pressed("interact") and player.focus != null: interact(player.focus)
	elif e.is_action_pressed("inventory"): ui.open_panel("inventory")
	elif e.is_action_pressed("map"): ui.open_panel("map")
	elif e.is_action_pressed("journal"): ui.open_panel("journal")
	elif e.is_action_pressed("missions"): ui.open_panel("missions")
	elif e.is_action_pressed("quicksave"): save_game("1")
	elif e.is_action_pressed("quickload"): load_game("1")

# ======================================================================== zones, schedule, audio
func zone_at(p: Vector3) -> Dictionary:
	var best: Dictionary = {}; var bp = -99
	for z in world.b.zones:
		if p.x >= z.x0 and p.x <= z.x1 and p.z >= z.z0 and p.z <= z.z1 and p.y >= z.y0 and p.y <= z.y1:
			var pr: int = z.priority + (1 if z.get("indoor", false) else 0)
			if pr > bp: bp = pr; best = z
	return best

func _zone_update() -> void:
	var z = zone_at(player.global_position)
	if z.get("name", "") != zone_name:
		zone = z; zone_name = z.get("name", "")
		if zone_name != "" and not zone_name.begins_with("Cell ") or zone_name.begins_with("Cell Block"):
			if not zone_name in GS.discovered:
				GS.discovered.append(zone_name)
				if z.get("secret", false): GS.notify.emit("Discovered: " + zone_name, "discover")
			ui.location(zone_name, _access_label(z))

func _access_label(z: Dictionary) -> String:
	var a: String = z.get("access", "public")
	if a == "staff": return "RESTRICTED"
	if a == "work": return "WORK DETAIL" if GS.work_time() else "RESTRICTED (after hours)"
	return ""

func _on_phase(p: String) -> void:
	if GS.mode == "menu": return
	var msg = {"wake": "Morning count. Stand at your cell door.", "breakfast": "Chow time. Breakfast in the mess hall.", "work": "Work detail. Report to your assignment.",
		"lunch": "Lunch is served.", "yard": "Yard time.", "count": "Afternoon count. Return to your cell.", "dinner": "Dinner is served.", "free": "Free time.",
		"lockup": "All inmates return to cells. Lockdown in thirty minutes.", "lockdown": "Lockdown. Lights out at twenty-two hundred."}
	if msg.has(p):
		Sound.play("buzzer", null, -4.0); Sound.play("chime", null, -6.0)
		ui.pa(msg[p])
	if p == "lockdown" or p == "wake": GS.stats.days = GS.day()

func _doors_schedule() -> void:
	var open = GS.cells_open()
	if open != cells_open_state:
		cells_open_state = open
		for d in world.b.doors:
			if d.schedule == "cell": d.set_open(open, absf(d.global_position.x - player.global_position.x) < 40 and absf(d.global_position.z - player.global_position.z) < 40 and randf() < 0.3)
		if not open:
			# stragglers outside their cells are moved in (off-screen) so the block reads correctly
			for n in pop.npcs:
				if n.role == "inmate" and n.cell != "" and n.global_position.distance_to(player.global_position) > 25:
					var c = world.cells.get(n.cell)
					if c and zone_at(n.global_position).get("cell", "") != n.cell: n.global_position = c.inside.p; n.path = []; n._choose()

func _audio_mix() -> void:
	var z = zone
	var lv = {}
	var night = GS.is_night()
	if z.get("underground", false): lv = {"tunnel": 1.0}
	elif z.get("name", "") == "Solitary Confinement": lv = {"solitary": 1.0}
	elif z.get("name", "") == "Cafeteria" and GS.phase() in ["breakfast", "lunch", "dinner"]: lv = {"cafeteria": 1.0, "block": 0.2}
	elif z.get("indoor", false):
		lv = {"block": 0.9 if z.get("name", "").begins_with("Cell") or z.get("parent", "").begins_with("Cell") else 0.35, "office": 0.6 if z.get("access", "") == "staff" else 0.0}
	elif z.get("outer", false): lv = {"wind": 0.8, "night": 0.7 if night else 0.0, "river": clampf(1.0 - absf(player.global_position.z - PrisonWorld.RIVER_Z) / 50.0, 0, 1)}
	else: lv = {"yard": 0.0 if night else 0.8, "wind": 0.6, "night": 0.6 if night else 0.0}
	if GS.weather.rain > 0.1: lv["rain"] = GS.weather.rain * (0.35 if z.get("indoor", false) else 1.0) * (0.0 if z.get("underground", false) else 1.0)
	Sound.set_ambience(lv)
	var m = "explore"
	if alert_level > 0.7: m = "chase"
	elif alert_level > 0.25: m = "tension"
	elif z.get("name", "") == "Solitary Confinement": m = "solitary"
	if GS.mode == "play": Sound.music(m)

func _weather_roll() -> void:
	if GS.day() != weather_day:
		weather_day = GS.day()
		var r = randf()
		GS.weather = {"rain": 0.0, "storm": 0.0, "fog": randf_range(0.1, 0.3)}
		if r < 0.35: GS.weather.rain = randf_range(0.4, 1.0)
		if r < 0.15 or GS.day() == 4: GS.weather.rain = 1.0; GS.weather.storm = 1.0; ui.notify("Radio: Severe storm warning for Ashgrove County tonight.", "info")

# ======================================================================== interaction
func find_focus(pos: Vector3, fwd: Vector3, cb: Basis):
	var best = null; var bs = 0.0
	var look = -cb.z
	var consider = func(p: Vector3, r: float, data: Dictionary):
		var d = p - pos; var dist = Vector2(d.x, d.z).length()
		if dist > r or absf(d.y - 0.9) > 1.6: return
		var dirv = Vector3(d.x, 0, d.z).normalized() if dist > 0.05 else fwd
		var align = maxf(fwd.dot(dirv), Vector3(look.x, 0, look.z).normalized().dot(dirv))
		if align < 0.35 and dist > 0.8: return
		var score = align * 2.0 - dist / r
		if score > bs: bs = score; best = data
	for a in world.b.interacts:
		if a.enabled and not a.hidden: consider.call(a.p, a.r, {"kind": "act", "ref": a, "p": a.p})
	for d in world.b.doors:
		if d.schedule == "cell": continue
		consider.call(d.global_position + Vector3(0, 1, 0), 1.9, {"kind": "door", "ref": d, "p": d.global_position})
	for n in pop.npcs:
		if n.mode in ["down"] and not n.role == "guard": continue
		if n.lod_far: continue
		consider.call(n.global_position + Vector3(0, 0.9, 0), 2.2, {"kind": "npc", "ref": n, "p": n.global_position})
	for l in world.b.ladders:
		var lp: Vector3 = l.p
		if absf(player.global_position.y - l.y0) < 0.8: consider.call(Vector3(lp.x, l.y0 + 0.9, lp.z), 1.3, {"kind": "ladder", "ref": l, "top": false, "p": lp})
		elif absf(player.global_position.y - l.y1) < 0.8: consider.call(Vector3(lp.x, l.y1 + 0.9, lp.z), 1.6, {"kind": "ladder", "ref": l, "top": true, "p": lp})
	return best

func prompt_for(f: Dictionary) -> String:
	match f.kind:
		"npc":
			var n: NPC = f.ref
			if n.role == "guard" and n.asleep and _can_pickpocket(n): return "Pickpocket " + n.display_name
			if n.role == "guard" and n.id == "voss" and _can_pickpocket(n): return "Pickpocket " + n.display_name
			return "Talk to " + n.display_name
		"door":
			var d: Door = f.ref
			if d.is_open: return "Close " + d.door_name
			if d.locked != "" and not _has_key(d.locked): return d.door_name + "  [LOCKED" + (" — lockpick" if GS.has("lockpick") and d.locked in ["keycard", "voss", "warden", "kitchen", "medkey", "maintkey"] else "") + "]"
			return "Open " + d.door_name
		"ladder": return "Climb down" if f.top else ("Climb drainpipe" if f.ref.kind == "pipe" else "Climb ladder")
		"act": return f.ref.label
	return ""

func _has_key(lock: String) -> bool:
	match lock:
		"": return true
		"keycard", "staff", "voss": return GS.has("keycard")
		"warden": return false
		"maintkey": return GS.has("maintkey") or GS.has("keycard")
		"medkey": return GS.has("medkey")
		"kitchen": return GS.rep.kitchen >= 20 or GS.job == "kitchen" or GS.has("keycard")
		"worktime": return GS.work_time() or GS.has("keycard")
	return false

func interact(f: Dictionary) -> void:
	match f.kind:
		"npc": _interact_npc(f.ref)
		"door": _interact_door(f.ref)
		"ladder": player.start_climb(f.ref, f.top)
		"act": _interact_act(f.ref)

func _interact_npc(n: NPC) -> void:
	if n.mode == "fight": return
	if (n.asleep or n.id == "voss") and n.role == "guard" and _can_pickpocket(n): _pickpocket(n); return
	if n.mode == "down": return
	start_dialogue(n)

func _can_pickpocket(n: NPC) -> bool:
	var behind = n.facing().dot((player.global_position - n.global_position).normalized()) < -0.3
	return (n.asleep or (behind and player.crouching)) and n.global_position.distance_to(player.global_position) < 1.8

func _pickpocket(n: NPC) -> void:
	player.model.shot("pickup")
	var chance = 0.92 if n.asleep else (0.75 if player.crouching else 0.35)
	if randf() < chance:
		var loot = "keycard" if n.id == "voss" else ("maintkey" if n.id == "doyle" else (["cigarettes", "coffee", "lighter"][randi() % 3]))
		if GS.has(loot) and loot != "cigarettes": loot = "cigarettes"
		GS.give(loot, 5 if loot == "cigarettes" else 1); Sound.play("pickup")
		if loot == "keycard": GS.notify.emit("You lifted Voss's keycard. He'll notice eventually.", "good"); GS.flag("has_keycard")
	else:
		n.asleep = false; n.alert(player, "pickpocket"); GS.add_heat(15, "Caught pickpocketing")

func _interact_door(d: Door) -> void:
	if d.is_open: d.set_open(false); return
	if d.locked == "" or _has_key(d.locked):
		d.set_open(true)
		if d.locked != "" and d.locked != "worktime": _flag_trespass(d)
		return
	if GS.has("lockpick") and d.locked in ["voss", "warden", "kitchen", "medkey", "maintkey", "keycard"]:
		ui.progress("Picking the lock...", 3.0 if d.locked != "warden" else 5.0, _pick_done.bind(d))
		return
	Sound.play("door_slam", d.global_position + Vector3.UP, -14.0)
	ui.notify("Locked. " + {"keycard": "Needs a security keycard.", "staff": "Staff only.", "voss": "The captain's office.", "warden": "A heavy deadbolt. A lockpick might work.", "maintkey": "Needs the maintenance key.", "medkey": "Needs an infirmary key.", "kitchen": "Kitchen crew only.", "worktime": "Opens for work detail (07:20–16:40)."}.get(d.locked, ""), "info")

func _pick_done(d: Door) -> void:
	d.set_open(true); emit_noise(d.global_position, 7.0, "lockpick")
	if randf() < 0.12:
		GS.take("lockpick"); GS.notify.emit("Your lockpick snapped.", "bad")

func _flag_trespass(d: Door) -> void:
	if d.door_name in ["Front Gate", "Outer Gate"]: GS.flag("route_uniform_gate"); GS.stats.escape_attempts += 0

func _interact_act(a: Dictionary) -> void:
	if a.get("restricted", false) and not GS.work_time(): emit_noise(a.p, 4.0, "search")
	match a.kind:
		"pickup":
			player.model.shot("pickup"); GS.give(a.item); Sound.play("pickup")
			if a.get("once", false): a.enabled = false; GS.world_state["used_" + str(a.id)] = true
			if a.item == "flashlight": ui.notify("Press [%s] to toggle the flashlight." % Settings.bind_label("flashlight"), "info")
		"container":
			player.model.shot("interact"); Sound.play("zip", a.p)
			var key = "loot_" + str(a.get("id", a.p)) + "_" + str(GS.day())
			if GS.world_state.get(key, false): ui.notify("Nothing else of use.", "info"); return
			GS.world_state[key] = true
			var loot: Array = a.loot
			var n = 1 + randi() % 2
			for i in n: GS.give(loot[randi() % loot.size()])
		"evidence":
			player.model.shot("interact"); GS.give(a.item); a.enabled = false; GS.world_state["used_" + str(a.id)] = true
			Sound.play("zip", a.p); ui.notify("Evidence secured.", "good")
			if a.item == "autopsy": story.read_note("okafor_notes"); GS.flag("read_okafor")
		"note": story.read_note(a.note); Sound.play("zip")
		"bed": _sleep()
		"stash": ui.open_panel("stash")
		"mirror": ui.toast("Malik Carter. Thirty-four. Tired eyes.\nDay %d inside." % GS.day())
		"food":
			if not GS.phase() in ["breakfast", "lunch", "dinner"]: ui.notify("The serving line is closed between meals.", "info"); return
			var k = "_tray_%d_%s" % [GS.day(), GS.phase()]
			if GS.f(k): ui.notify("One tray per meal.", "info"); return
			GS.flag(k); GS.give("tray"); Sound.play("eat")
		"shower": ui.fade_skip(_shower_done)
		"heal":
			if GS.injuries.is_empty() and GS.health > 90: ui.notify("Nothing to treat.", "info"); return
			ui.progress("Treating injuries...", 3.0, _heal_done)
		"vent":
			if a.get("back", false) or GS.f("vent_open"):
				ui.fade_skip(_crawl.bind(a.to))
				if not a.get("back", false): GS.flag("route_drain")
			elif GS.has("screwdriver"): ui.progress("Unscrewing the vent...", 4.0, _vent_done.bind(a))
			else: ui.notify("Four rusted screws. You'd need a screwdriver.", "info")
		"hatch":
			Sound.play("door_open", a.p)
			for l in world.b.ladders:
				if Vector2(l.p.x, l.p.z).distance_to(Vector2(a.p.x, a.p.z)) < 1.2:
					player.start_climb(l, true); return
		"rug":
			GS.flag("rug_moved"); world.named.lib_hatch.hidden = false; a.enabled = false; Sound.play("zip", a.p)
			ui.notify("Under the rug: a wooden trapdoor.", "discover")
		"grate":
			if GS.world_state.get("grate_cut", false): return
			if GS.has("cutters"): ui.progress("Cutting the grate...", 6.0, _grate_done.bind(a))
			else: ui.notify("Rusted iron bars. Bolt cutters would do it.", "info")
		"cart": _laundry_attempt()
		"breaker":
			if GS.blackout(): ui.notify("The power's already dead.", "info"); return
			if not GS.has("fuse"):
				GS.health -= 35; Sound.play("breaker", a.p); player.shake = 0.6; ui.notify("The panel bites back. You need insulated pullers.", "bad")
				if GS.health <= 0: player.knock_out()
				return
			ui.progress("Pulling the main fuses...", 4.0, _breaker_done.bind(a))
		"rope": _wall_attempt(a)
		"fence":
			if GS.has("cutters"): ui.progress("Cutting the fence...", 5.0, _fence_done.bind(a))
			else: ui.notify("Chain-link and razor wire. You need cutters.", "info")
		"safe": _open_safe(a)

func _open_safe(a: Dictionary) -> void:
	if not GS.f("safe_hint"): ui.notify("A combination safe. The warden must have the code written somewhere.", "info"); return
	ui.progress("Dialing 04-19...", 3.0, _safe_done.bind(a))

func _safe_done(a: Dictionary) -> void:
	a.enabled = false; GS.world_state["used_" + str(a.id)] = true; GS.give("statement"); GS.give("cigarettes", 20); Sound.play("door_open", a.p)
	ui.notify("Inside: cash envelopes, and a handwritten statement signed Daniel Pike.", "good")
	GS.journal_add("Danny's Statement", "In the warden's safe: Danny's own words. 'Harlow Linen trucks serviced at Carter & Pike carry narcotics in the door panels. I reported this to Det. Glenn Voss on March 9th.' Crane kept it. Insurance, or guilt.")

func _shower_done() -> void:
	GS.advance(15); GS.health = minf(100, GS.health + 5); GS.energy = minf(100, GS.energy + 5); ui.notify("You feel human again.", "good")
func _heal_done() -> void:
	GS.injuries.erase("bleeding"); GS.injuries.erase("sprain"); GS.health = minf(100, GS.health + 30); ui.notify("Wounds dressed.", "good")
func _crawl(to: Vector3) -> void:
	player.global_position = to + Vector3(0, 0.05, 0); Sound.play("scrape", player.global_position)
func _vent_done(a: Dictionary) -> void:
	GS.flag("vent_open"); Sound.play("scrape", a.p); ui.notify("The grate comes loose. Behind it: the pipe chase.", "good")
	GS.journal_add("The Vent", "The screws came out. Behind my bunk there's a crawlspace full of pipes. Ray said it leads down.")
func _grate_done(a: Dictionary) -> void:
	GS.world_state["grate_cut"] = true; world.named.grate_body.get_child(0).disabled = true; world.named.grate_node.visible = false
	Sound.play("cut", a.p); emit_noise(a.p, 12.0, "cut"); a.enabled = false; ui.notify("The bars fall into the water. The drain runs on, toward the river.", "good")
func _breaker_done(a: Dictionary) -> void:
	Sound.play("breaker", a.p); GS.blackout_until = GS.time + 50; emit_noise(a.p, 60.0, "alarm")
	ui.toast("BLACKOUT"); GS.flag("blackout_caused"); GS.add_heat(10)
func _fence_done(a: Dictionary) -> void:
	GS.flag("fence_cut"); player.global_position = a.to; Sound.play("cut", a.p)

func start_dialogue(n: NPC) -> void:
	var tree: Dictionary = story.dialogue(n)
	n.mode = "talk"; n.talking_to = player; n.path = []
	GS.mode = "dialogue"; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ui.dialogue_open(n, tree)

func close_dialogue() -> void:
	var n = ui.dialogue_npc
	ui.dialogue_close()
	if n and is_instance_valid(n) and n.mode == "talk": n.mode = "routine"; n.think_t = 1.0; n.model.stop_talking()
	if GS.mode == "dialogue": GS.mode = "play"; Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func open_trade(n: NPC) -> void:
	ui.dialogue_close(); GS.mode = "trade"; ui.trade_open(n)

func quick_heal() -> void:
	for it in ["painkillers", "bandage", "snack", "tray", "coffee"]:
		if GS.has(it): use_item(it); return
	ui.notify("Nothing to use.", "info")

func use_item(id: String) -> void:
	var u: String = GS.ITEMS[id].get("use", "")
	match u:
		"food60": GS.hunger = minf(100, GS.hunger + 60); GS.health = minf(100, GS.health + 8)
		"food25": GS.hunger = minf(100, GS.hunger + 25); GS.health = minf(100, GS.health + 10)
		"energy40": GS.energy = minf(100, GS.energy + 40); GS.stamina = 100
		"painkillers": GS.health = minf(100, GS.health + 35); GS.injuries["painkillers"] = 240.0
		"bandage": GS.injuries.erase("bleeding"); GS.health = minf(100, GS.health + 10)
		_:
			if GS.ITEMS[id].cat == "weapon": GS.equipped = "" if GS.equipped == id else id; ui.notify(("Equipped " if GS.equipped == id else "Unequipped ") + GS.ITEMS[id].name, "info"); return
			if id == "uniform": GS.wearing = "" if GS.wearing == "uniform" else "uniform"; player.model_outfit(); ui.notify("You change clothes." if GS.wearing == "uniform" else "Back in orange.", "info"); return
			return
	GS.take(id); Sound.play("eat" if u.begins_with("food") else "zip")

func _sleep() -> void:
	if not GS.is_night() and GS.minute() < 1260: GS.notify.emit("Too early to sleep. (You can sleep after 21:00)", "info"); return
	await ui.fade(true, 0.8)
	var mins = fmod(6 * 60 + 1440 - GS.minute(), 1440.0)
	GS.advance(mins); GS.energy = 100; GS.health = minf(100, GS.health + 25); GS.hunger = maxf(10, GS.hunger - 20); GS.stamina = 100
	GS.injuries.erase("ribs")
	for n in pop.npcs:
		n.path = []; n._choose()
		if n.role == "inmate" and world.cells.has(n.cell): n.global_position = world.cells[n.cell].inside.p
	_doors_schedule()
	await get_tree().create_timer(0.4).timeout
	await ui.fade(false, 1.0)
	ui.toast("Day %d · %s" % [GS.day(), GS.weekday()]); save_game("auto")

# ======================================================================== law & order
## How illegal the player's current situation is, as seen by `guard`.
func player_illegality(guard: NPC) -> Dictionary:
	var lvl = 0.0; var why = ""
	var z = zone
	var acc: String = z.get("access", "public")
	var disguised = GS.wearing == "uniform"
	if disguised:
		var d = guard.global_position.distance_to(player.global_position)
		var recog = 9.0 if guard.def.get("sharp", false) else 3.5
		if d < recog: return {"level": 0.6 if guard.def.get("sharp", false) else 0.25, "reason": "recognised you"}
		if player.sprinting: return {"level": 0.3, "reason": "running in uniform"}
		return {"level": 0.0}
	if not GS.cells_open() and z.get("cell", "") != PrisonWorld.PLAYER_CELL: lvl = maxf(lvl, 0.9); why = "out of your cell after lockdown"
	if acc == "staff": lvl = maxf(lvl, 0.9); why = "in a restricted area"
	elif acc == "work" and not GS.work_time(): lvl = maxf(lvl, 0.8); why = "in the work zone after hours"
	elif acc == "cell" and z.get("cell", "") != PrisonWorld.PLAYER_CELL: lvl = maxf(lvl, 0.4); why = "in someone else's cell"
	if player.global_position.y > 4.2 and not z.get("indoor", false): lvl = maxf(lvl, 1.0); why = "on the rooftops"
	if player.state == "climb": lvl = maxf(lvl, 0.9); why = "climbing"
	if player.attack_t > 0 or player.blocking and in_combat(): lvl = maxf(lvl, 0.8); why = "fighting"
	if GS.equipped != "": lvl = maxf(lvl, 0.7); why = "carrying a weapon"
	if GS.phase() in ["count", "wake"] and z.get("cell", "") != PrisonWorld.PLAYER_CELL and z.get("name", "").begins_with("Cell") == false: lvl = maxf(lvl, 0.5); why = "missing count"
	if player.sprinting and lvl == 0: lvl = 0.12; why = "running"
	if GS.heat > 60 and lvl > 0: lvl *= 1.3
	return {"level": lvl, "reason": why}

func emit_noise(pos: Vector3, radius: float, kind: String) -> void:
	if radius <= 0 or not pop: return
	pop.on_noise(pos, radius, kind)

func _security(dt: float) -> void:
	chasers = 0; var max_s = 0.0
	for n in pop.npcs:
		if n.role != "guard": continue
		if n.mode == "chase": chasers += 1
		max_s = maxf(max_s, n.suspicion)
	alert_level = lerpf(alert_level, 1.0 if chasers > 0 else max_s * 0.6, minf(1.0, dt * 2.0))
	if chasers == 0: GS.heat = maxf(0, GS.heat - dt * 0.02)
	# searchlights & cameras
	cam_check_t -= dt
	if cam_check_t > 0: return
	cam_check_t = 0.3
	var p = player.global_position
	var ill = player_illegality(pop.npcs[0])
	if GS.is_night() and not GS.blackout() and not zone.get("indoor", false) and not zone.get("underground", false):
		for s in world.searchlights:
			var aim: Vector3 = s.aim
			if Vector2(p.x - aim.x, p.z - aim.z).length() < 7.0 and ill.level > 0:
				_raise_alarm("Searchlight", p); break
	if not GS.blackout():
		for c in world.cameras:
			var d: Vector3 = p - c.p
			if d.length() > c.range or ill.level < 0.5: continue
			var fwd = Vector3(sin(c.dir), 0, cos(c.dir))
			if fwd.angle_to(Vector3(d.x, 0, d.z).normalized()) < c.fov:
				var q = PhysicsRayQueryParameters3D.create(c.p, p + Vector3(0, 1, 0), 1)
				if world.get_world_3d().direct_space_state.intersect_ray(q).is_empty(): _raise_alarm("CCTV", p); break

func _raise_alarm(src: String, p: Vector3) -> void:
	if GS.f("_alarm_cool") : return
	GS.flag("_alarm_cool"); get_tree().create_timer(20.0).timeout.connect(func(): GS.flag("_alarm_cool", false))
	ui.notify(src + " spotted you!", "bad"); GS.add_heat(8); Sound.play("alarm", null, -10.0)
	for n in pop.npcs:
		if n.role == "guard" and n.global_position.distance_to(p) < 70 and not n.def.get("tower", false): n.last_seen = p; n.alert(player, src)

func on_guard_alert(g: NPC, reason: String) -> void:
	ui.notify("%s: %s" % [g.display_name, reason.capitalize() if reason != "" else "Spotted!"], "bad")
	GS.add_heat(6)
	Sound.play("radio", g.global_position + Vector3(0, 1.6, 0), -2.0)
	for n in pop.npcs:
		if n != g and n.role == "guard" and n.global_position.distance_to(g.global_position) < 45 and n.mode != "chase" and not n.def.get("tower", false):
			n.last_seen = player.global_position; n.mode = "search"; n.search_t = 30; n.go(player.global_position, true); n._release()

func on_guard_lost(g: NPC) -> void:
	g.say(story.guard_line("lost"), 2.5)

func on_caught(g: NPC) -> void:
	if GS.mode != "play": return
	arrest(g)

func arrest(g: NPC) -> void:
	GS.mode = "cutscene"; Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	player.state = "frozen"; player.model.play("surrender"); Sound.play("cuffs", player.global_position)
	g.say("On the ground! Hands behind your back!", 2.0)
	var attempt = _escape_attempt_kind()
	await get_tree().create_timer(2.0).timeout
	await ui.fade(true, 1.0)
	# consequences
	var lost = []
	for s in GS.contraband(): lost.append(GS.ITEMS[s.id].name)
	for s in GS.contraband().duplicate():
		if s.id != "package": GS.take(s.id, s.n)
	GS.wearing = ""; GS.equipped = ""
	GS.add_heat(25); GS.add_rep("guards", -10)
	if attempt != "":
		GS.strikes += 1; GS.stats.escape_attempts += 1
		_patch_route(attempt)
	for n in pop.npcs:
		if n.role == "guard": n.mode = "routine"; n.suspicion = 0; n.path = []; n._choose()
	if GS.strikes >= 3: ending("supermax"); return
	var shu: Array = world.named.shu_cells
	player.global_position = shu[1].p + Vector3(0, 0.05, 0); player.state = "normal"
	var days = 1 if attempt == "" else 2
	GS.advance(fmod(7 * 60 + 1440 * days - GS.minute(), 1440.0 * days) if true else 0)
	await get_tree().create_timer(0.5).timeout
	await ui.fade(false, 1.0)
	Sound.music("solitary")
	await ui.cinematic_text("SEGREGATION\n%s in isolation.%s%s" % ["Two days" if days > 1 else "One night", "\nConfiscated: " + ", ".join(lost) if lost.size() else "", "\nEscape attempt logged. Strike %d of 3." % GS.strikes if attempt != "" else ""], 5.0)
	await ui.fade(true, 0.8)
	player.global_position = START_POS; GS.time = floorf(GS.time / 1440.0) * 1440.0 + 7 * 60 + 30
	await ui.fade(false, 0.8)
	GS.mode = "play"; Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	ui.toast("Released to general population.")
	checkpoint()

func _escape_attempt_kind() -> String:
	var z = zone
	if z.get("drain", false) or z.get("underground", false): return "drain"
	if GS.wearing == "uniform" and (z.get("access", "") == "staff" or z.get("outer", false)): return "uniform"
	if z.get("name", "") == "Sterile Zone" or player.global_position.y > 6.5: return "wall"
	if z.get("name", "") in ["Loading Dock", "Warehouse"] and GS.f("in_cart"): return "laundry"
	return ""

func _patch_route(r: String) -> void:
	match r:
		"drain": GS.flag("vent_open", false); GS.world_state["grate_cut"] = false; _reset_world_state(); ui.notify("They welded the vent and rebuilt the grate.", "bad")
		"uniform": ui.notify("Uniforms are now logged out at the armory.", "bad"); GS.flag("uniform_burned")
		"wall": ui.notify("A backup generator now feeds the searchlights.", "bad"); GS.flag("backup_generator")
		"laundry": ui.notify("The dock is now searched before the truck leaves.", "bad"); GS.flag("dock_searched")

func on_player_attack(target, kind: String) -> void:
	if target is NPC:
		GS.remember(target.id, "attacked")
		if target.role == "guard": GS.add_heat(30, "Assaulting an officer"); target.alert(player, "assault")
		elif target.mode != "fight": target.start_fight(player)
		for n in pop.npcs:
			if n.role == "guard" and n.sees_player and n.global_position.distance_to(player.global_position) < 25: n.suspicion = maxf(n.suspicion, 0.8)

func on_player_hit(attacker, dmg: float, kind: String) -> void:
	ui.hit_flash()

func on_player_down(attacker) -> void:
	GS.stats.fights_lost += 1
	await get_tree().create_timer(2.5).timeout
	await ui.fade(true, 1.0)
	GS.health = 45; GS.injuries["ribs"] = 1; GS.advance(180)
	var lost = ""
	if attacker is NPC and attacker.role == "inmate" and GS.count("cigarettes") > 0: lost = "\nYour cigarettes are gone."; GS.take("cigarettes", GS.count("cigarettes"))
	player.global_position = world.named.med_bed + Vector3(1.2, -0.7, 0); player.state = "normal"
	GS.add_rep("respect", -5)
	await ui.fade(false, 1.0)
	ui.toast("You wake up in the infirmary." + lost)

func on_npc_fight(a: NPC, b: NPC) -> void:
	pass

func in_combat() -> bool:
	for n in pop.npcs:
		if n.mode == "fight" and n.target == player: return true
	return false

func flag_climb() -> void:
	pass

# ======================================================================== escape routes
func _make_truck() -> void:
	truck = Node3D.new(); add_child(truck)
	world.b.prop_node("laundry_truck", Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO), truck)
	truck.global_position = Vector3(26, 0, 140); truck.visible = false

func _truck_update(dt: float) -> void:
	var m = GS.minute()
	var here = GS.is_weekday() and m >= 540 and m < 630
	if here != truck_here:
		truck_here = here; truck.visible = here
		truck.global_position = world.named.truck_spot + Vector3(0, 0, 3.5)
		if here: Sound.play("engine", truck.global_position, -4.0); world.named.dock_door.set_open(true, true); world.named.sally.set_open(false)
		else: world.named.dock_door.set_open(false, true)

func _laundry_attempt() -> void:
	if not truck_here: ui.notify("Dirty linen. The truck isn't here (weekdays 09:00–10:30).", "info"); return
	if GS.rep.kitchen < 30 and not GS.f("dock_job"): ui.notify("Lou's crew blocks the cart. \"Not without Lou's say-so.\"", "bad"); return
	for n in pop.npcs:
		if n.role == "guard" and n.sees_player and n.global_position.distance_to(player.global_position) < 18:
			ui.notify("A guard is watching the carts. Wait for an opening.", "bad"); return
	GS.flag("in_cart"); GS.flag("route_laundry")
	await ui.fade(true, 0.8)
	if GS.f("dock_searched") or (GS.flags.get("told_route", "") == "laundry" and not GS.f("tomas_double")):
		await ui.cinematic_text("The truck doors close. Then they open again.\nA flashlight. A baton, prodding the linen.\n\"Captain said check the carts today. Funny thing.\"", 5.0)
		await ui.fade(false, 0.5); GS.mode = "play"
		var g = _nearest_guard()
		if g: arrest(g)
		return
	GS.mode = "cutscene"; Sound.play("engine", null, 0.0)
	await ui.cinematic_text("Forty minutes under wet linen.\nThe sally port groans open. Voices. A dog, bored.\nThen the highway hum.", 5.5)
	ending("laundry")

func _wall_attempt(a: Dictionary) -> void:
	if not GS.has("rope"): ui.notify("The wall is a rope-throw away. You'd need a rope.", "info"); return
	if not GS.has("cutters"): ui.notify("Razor wire tops the wall. You'd need cutters.", "info"); return
	if not GS.blackout() and not GS.f("doyle_blind"): ui.notify("The searchlights would cut you down. Kill the power first.", "bad"); return
	if GS.f("backup_generator") and GS.weather.storm < 0.5: ui.notify("The backup generator keeps the lights on. Only a storm would blind them now.", "bad"); return
	GS.flag("route_wall")
	await ui.fade(true, 0.6)
	await ui.cinematic_text("The grapple bites the wall cap on the second throw.\nHand over hand across the gap. The wire bites back.\nSnip. Snip. Snip.", 5.0)
	player.global_position = Vector3(a.p.x, 0.05, 94.0); player.state = "normal"; fall_after_wall()
	await ui.fade(false, 0.6)
	ui.notify("You're in the sterile zone. Cut through the outer fence — and run.", "good")

func fall_after_wall() -> void:
	GS.health -= 15; GS.injuries["sprain"] = 1; player.shake = 0.5

func _nearest_guard() -> NPC:
	var best: NPC = null; var bd = 1e9
	for n in pop.npcs:
		if n.role == "guard":
			var d = n.global_position.distance_to(player.global_position)
			if d < bd: bd = d; best = n
	return best

func _escape_check() -> void:
	if GS.mode != "play" or ending_shown: return
	var p = player.global_position
	var outside = absf(p.x) > PrisonWorld.FENCE_X + 2 or absf(p.z) > PrisonWorld.FENCE_Z + 2
	if not outside: return
	if not GS.f("escaped_fence"):
		GS.flag("escaped_fence"); ui.toast("OUTSIDE THE WIRE\nKeep moving. Get to the trees, the river, the road."); Sound.play("alarm", null, -6.0)
		for n in pop.npcs:
			if n.role == "guard" and not n.def.get("tower", false) and randf() < 0.6: n.last_seen = p; n.alert(player, "escape")
	var far = absf(p.x) > 180 or p.z > 196 or p.z < -170 or zone.get("freedom", false)
	if far and chasers == 0:
		var kind = "drain" if GS.f("route_drain") else ("uniform" if GS.wearing == "uniform" else ("wall" if GS.f("route_wall") else "drain"))
		if kind == "drain" and GS.f("ray_coming") and not GS.f("ray_dead"): kind = "drain_ray"
		ending(kind)

func begin_hold_night() -> void:
	ui.toast("Reyes walks away fast, radio to her mouth.\nSurvive until dawn.")
	GS.flag("hold_started")

func _hold_attack() -> void:
	pass

func ending(kind: String) -> void:
	if ending_shown: return
	ending_shown = true; GS.mode = "ending"; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sound.music("ending" if kind != "supermax" else "solitary")
	var e: Array = story.ENDINGS[kind]
	GS.flag("ending_" + kind); save_game("auto")
	await ui.fade(true, 1.5)
	ui.ending(e[0], e[1] + story.ending_epilogue(kind), kind)

# ======================================================================== UI bridges
func bubble(n: NPC, text: String, dur: float) -> void: ui.bubble(n, text, dur)
func toast(t: String) -> void: ui.toast(t)
func notify_mission(h: String, t: String) -> void: ui.mission_banner(h, t)
func show_document(title: String, text: String) -> void: ui.document(title, text)

func _smoke_test() -> void:
	# headless boot check used by the build pipeline
	await _boot()
	new_game(true)
	await get_tree().create_timer(3.0).timeout
	# every UI/gameplay script must have compiled (a parse error leaves a script without its methods)
	for scr in ["res://scripts/ui/ui.gd", "res://scripts/story.gd", "res://scripts/actors/npc.gd", "res://scripts/actors/player.gd", "res://scripts/world/world.gd"]:
		if not (load(scr) as GDScript).can_instantiate(): print("SMOKE_FAIL compile ", scr); get_tree().quit(1); return
	print("SMOKE_OK npcs=%d draws=%d" % [pop.npcs.size(), world.draws])
	get_tree().quit()
