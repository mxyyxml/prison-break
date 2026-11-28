class_name GameMain
extends Node
## Orchestrates DEADLOCK: boot & loading, menus, the simulation loop, interactions, law & order, escapes, endings.

const START_POS := Vector3(-66.5, 0.05, -34.0)

var world: PrisonWorld
var env: WorldEnv
var pop: Population
var player: Player
var story: Node
var ui                         # UI, or a RemoteUI while the server runs logic for a remote player
var ui_local: UI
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
	ui_local = UI.new(); ui_local.game = self; add_child(ui_local); ui = ui_local
	Net.game = self
	Net.session_ended.connect(func(reason): if ready_done: _mp_session_lost(reason))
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
	var args := OS.get_cmdline_user_args()
	var test_role := _arg(args, "--mp-test", "")
	if test_role != "":
		var t = load("res://scripts/dev/mp_test.gd").new(); add_child(t); t.start.call_deferred(self, test_role)
	if "--server" in args: _dedicated(args); return
	if "--host" in args or Array(args).any(func(a): return a.begins_with("--join")): _cli_mp(args); return
	if "--autostart" in args: new_game(true)
	else: show_menu()

# ======================================================================== flow
func show_menu() -> void:
	if Net.is_mp():
		if Net.is_server() and mp(): _mp_save("mp_auto")
		Net.leave(); _mp_cleanup()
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
	if mp():
		if Net.is_server(): _mp_save(slot if slot.begins_with("mp_") else "mp_auto")
		return
	GS.npc_state = pop.save_state(); GS.player_pos = player.global_position
	GS.flags["_location"] = zone_name
	if GS.save_game(slot): ui.notify("Game saved (%s)." % slot, "good")

func checkpoint() -> void:
	if GS.mode != "play" or mp(): return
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
	if mp(): _mp_process(dt); return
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
	elif e.is_action_pressed("quicksave") and not Net.is_mp(): save_game("1")
	elif e.is_action_pressed("quickload") and not Net.is_mp(): load_game("1")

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
			if d.schedule == "cell": d.set_open(open, absf(d.global_position.x - _ref_pos().x) < 40 and absf(d.global_position.z - _ref_pos().z) < 40 and randf() < 0.3)
		if not open:
			# stragglers outside their cells are moved in (off-screen) so the block reads correctly
			for n in pop.npcs:
				if n.role == "inmate" and n.cell != "" and n.global_position.distance_to(_ref_pos()) > 25 and (not mp() or nearest_player(n.global_position) == null or nearest_player(n.global_position).global_position.distance_to(n.global_position) > 25):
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
	if mp() and Net.is_client(): _send_focus(f); return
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
	_mp_teleport(player, to + Vector3(0, 0.05, 0)); Sound.play("scrape", player.global_position)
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
	GS.flag("fence_cut"); _mp_teleport(player, a.to); Sound.play("cut", a.p)

func start_dialogue(n: NPC) -> void:
	var tree: Dictionary = story.dialogue(n)
	n.mode = "talk"; n.talking_to = player; n.path = []
	GS.mode = "dialogue"; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ui.dialogue_open(n, tree)

func close_dialogue() -> void:
	if mp() and Net.is_client():
		Net.send_action("close_dialogue"); ui_local._remote_dialogue_end(); return
	var n = ui.dialogue_npc
	ui.dialogue_close()
	if n and is_instance_valid(n) and n.mode == "talk": n.mode = "routine"; n.think_t = 1.0; n.model.stop_talking()
	if GS.mode == "dialogue": GS.mode = "play"; Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func open_trade(n: NPC) -> void:
	ui.dialogue_close(); GS.mode = "trade"; ui.trade_open(n)

func quick_heal() -> void:
	if mp() and Net.is_client(): Net.send_action("quick_heal"); return
	for it in ["painkillers", "bandage", "snack", "tray", "coffee"]:
		if GS.has(it): use_item(it); return
	ui.notify("Nothing to use.", "info")

func drop_item(id: String) -> void:
	if mp() and Net.is_client(): Net.send_action("drop", id); return
	if GS.has(id) and not GS.ITEMS[id].cat in ["evidence", "quest"]: GS.take(id, GS.count(id))

func use_item(id: String) -> void:
	if mp() and Net.is_client(): Net.send_action("use", id); return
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
	if mp(): _mp_bed(); return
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
	if mp(): _mp_arrest(g); return
	GS.mode = "cutscene"; Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	player.state = "frozen"; player.model.play("surrender"); Sound.play("cuffs", player.global_position)
	g.say("On the ground! Hands behind your back!", 2.0)
	var attempt = _escape_attempt_kind()
	await get_tree().create_timer(1.1).timeout
	g.model.shot("interact"); player.model.play("cuffed", 0.35)
	await get_tree().create_timer(0.9).timeout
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
	if mp(): _mp_down(attacker); return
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
	if mp():
		if GS.f("dock_searched") or (GS.flags.get("told_route", "") == "laundry" and not GS.f("tomas_double")):
			ui.cinematic_text("The truck doors close. Then they open again.\nA flashlight. A baton, prodding the linen.", 4.0)
			var g0 = _nearest_guard()
			if g0: arrest(g0)
		else: ending("laundry")
		return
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
	if mp():
		ui.cinematic_text("The grapple bites the wall cap on the second throw.\nHand over hand across the gap. The wire bites back.", 4.0)
		_mp_teleport(player, Vector3(a.p.x, 0.05, 94.0)); fall_after_wall()
		ui.notify("You're in the sterile zone. Cut through the outer fence — and run.", "good"); return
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
	if GS.mode != "play" or (ending_shown and not mp()): return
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
	if mp(): _mp_ending(kind); return
	if ending_shown: return
	ending_shown = true; GS.mode = "ending"; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sound.music("ending" if kind != "supermax" else "solitary")
	var e: Array = story.ENDINGS[kind]
	GS.flag("ending_" + kind); save_game("auto")
	await ui.fade(true, 1.5)
	ui.ending(e[0], e[1] + story.ending_epilogue(kind), kind)

# ======================================================================== UI bridges
func bubble(n: NPC, text: String, dur: float) -> void:
	ui_local.bubble(n, text, dur)
	if mp() and Net.is_server():          # NPC speech is heard by everyone nearby
		for pid in players:
			if pid != Net.my_id() and players[pid].global_position.distance_to(n.global_position) < 30: Net.ui_call(pid, "bubble_npc", [pop.npcs.find(n), text, dur])
func toast(t: String) -> void: ui.toast(t)
func notify_mission(h: String, t: String) -> void: ui.mission_banner(h, t)
func show_document(title: String, text: String) -> void: ui.document(title, text)

func _smoke_test() -> void:
	# headless boot check used by the build pipeline
	await _boot()
	new_game(true)
	await get_tree().create_timer(3.0).timeout
	# every UI/gameplay script must have compiled (a parse error leaves a script without its methods)
	for scr in ["res://scripts/ui/ui.gd", "res://scripts/story.gd", "res://scripts/actors/npc.gd", "res://scripts/actors/player.gd", "res://scripts/world/world.gd", "res://scripts/main.gd", "res://scripts/net/net.gd", "res://scripts/net/remote_ui.gd", "res://scripts/actors/char_model.gd", "res://scripts/actors/anim_lib.gd", "res://scripts/actors/population.gd"]:
		if not (load(scr) as GDScript).can_instantiate(): print("SMOKE_FAIL compile ", scr); get_tree().quit(1); return
	print("SMOKE_OK npcs=%d draws=%d" % [pop.npcs.size(), world.draws])
	get_tree().quit()

# ======================================================================== multiplayer (co-op)
# The server keeps one GS context per player (inventory, vitals, record) and swaps it in, together with `player`
# and `ui`, whenever it runs game logic on that player's behalf. Shared state (clock, story, world, NPCs) is global.
var players := {}            # peer id -> Player
var mp_saved_ctx := {}       # player name -> {ctx, pos} for players who left (restored on rejoin, saved with the game)
var _ctx_pid := -1
var _resident_ctx := {}
var _story_rr := 0
var _mp_autosave_t := 0.0
var _bed_t := 0.0

func mp() -> bool: return Net.live()
func _cur_pid() -> int: return _ctx_pid if _ctx_pid != -1 else Net.resident

func with_peer(pid: int, fn: Callable):
	if not mp() or not Net.is_server() or pid == _cur_pid(): return fn.call()
	if not players.has(pid) or not Net.peers.has(pid): return null
	var prev := _cur_pid()
	_store_ctx(prev); _load_ctx(pid)
	var r = fn.call()
	_store_ctx(pid); _load_ctx(prev)
	return r

func _store_ctx(pid: int) -> void:
	var c := GS.ctx_capture()
	if Net.peers.has(pid): Net.peers[pid].ctx = c
	else: _resident_ctx = c
	var pl = players.get(pid)
	if pl: pl.mp_zone = zone; pl.mp_zone_name = zone_name

func _load_ctx(pid: int) -> void:
	GS.ctx_apply(Net.peers[pid].ctx if Net.peers.has(pid) else _resident_ctx)
	player = players.get(pid)
	ui = ui_local if (pid == Net.resident or not Net.peers.has(pid) or Net.peers[pid].rui == null) else Net.peers[pid].rui
	if player: zone = player.mp_zone; zone_name = player.mp_zone_name
	_ctx_pid = pid

func _ref_pos() -> Vector3:
	if player: return player.global_position
	for pid in players: return players[pid].global_position
	return START_POS

func nearest_player(p: Vector3):
	var best = null; var bd := INF
	for pid in players:
		var pl = players[pid]
		if not is_instance_valid(pl) or not pl.visible: continue
		var d := p.distance_squared_to(pl.global_position)
		if d < bd: bd = d; best = pl
	return best

func mp_notify_all(text: String, kind: String) -> void:
	if not Net.is_server(): return
	for pid in Net.peers: Net.ui_call(pid, "notify", [text, kind])

# ---------------------------------------------------------------- session start / join / leave
func _spawn_player(pid: int, ch: String, local: bool) -> Player:
	var pl := Player.new(); pl.game = self; pl.char_id = ch; pl.peer_id = pid; pl.is_local = local
	add_child(pl); pl.process_mode = Node.PROCESS_MODE_PAUSABLE
	if not local:
		var tag := Label3D.new(); tag.text = Net.peers.get(pid, {}).get("name", "Player"); tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.position = Vector3(0, 2.15, 0); tag.font_size = 40; tag.outline_size = 10; tag.no_depth_test = false; tag.modulate = Color(1, 0.85, 0.6)
		tag.name = "Tag"; pl.add_child(tag)
	return pl

func _spawn_point(i: int) -> Vector3:
	return START_POS + [Vector3.ZERO, Vector3(0.7, 0, 0), Vector3(-0.7, 0, 0), Vector3(0, 0, 0.7), Vector3(0, 0, -0.7)][i % 5]

func mp_player_joined(pid: int) -> void:
	if players.has(pid) or not Net.peers.has(pid): return
	var pd: Dictionary = Net.peers[pid]
	var pl: Player
	if pid == Net.my_id() and Net.mode == "host":
		pl = player; pl.peer_id = pid; pl.set_character(pd.char)
	else:
		pd.rui = RemoteUI.new(pid, self)
		pl = _spawn_player(pid, pd.char, false)
	players[pid] = pl
	var saved: Dictionary = mp_saved_ctx.get(pd.name, {})
	var pos := _spawn_point(players.size() - 1)
	if not saved.is_empty():
		pd.ctx = saved.ctx; var a: Array = saved.pos; pos = Vector3(a[0], a[1], a[2]); mp_saved_ctx.erase(pd.name)
	if pid == Net.my_id() and Net.mode == "host": GS.ctx_apply(pd.ctx); GS.mode = "play"
	pl.global_position = pos; pd.last_pos = pos; pd.tp = 1; pd.last_t = Time.get_ticks_msec() / 1000.0; pd.fall_from = pos.y
	with_peer(pid, func(): player.model_outfit())

func mp_player_left(pid: int) -> void:
	var pl = players.get(pid)
	if pl == null: return
	var pd: Dictionary = Net.peers.get(pid, {})
	if not pd.is_empty():
		if pd.rui and pd.rui.dialogue_npc and is_instance_valid(pd.rui.dialogue_npc): pd.rui.dialogue_npc.mode = "routine"
		mp_saved_ctx[pd.name] = {"ctx": GS.ctx_export(pd.ctx), "pos": [pl.global_position.x, pl.global_position.y, pl.global_position.z]}
	players.erase(pid)
	Combat.unregister(pl)
	if pl != player: pl.queue_free()

func mp_world_init() -> Dictionary:
	var spawn := {}
	for pid in players:
		var p: Vector3 = players[pid].global_position
		spawn[pid] = [p.x, p.y, p.z, Net.peers[pid].tp if Net.peers.has(pid) else 1]
	var used := []
	for i in world.b.interacts.size():
		if not world.b.interacts[i].enabled: used.append(i)
	return {"shared": GS.shared_export(), "spawn": spawn, "used": used}

## Server (host or dedicated): reset the prison for a co-op session, or resume a co-op save.
func mp_begin_server(slot: String) -> void:
	GS.reset(); ending_shown = false; hold_attack_done = false; mp_saved_ctx = {}; _ctx_pid = -1
	ui_local.main_menu(false); ui_local.close_panel()
	for a in world.b.interacts:
		a.enabled = true; a.hidden = a.get("hidden0", a.hidden); a.hidden0 = a.hidden
	_reset_world_state()
	for n in pop.npcs:
		n.mode = "routine"; n.hp = n.def.get("hp", 100.0); n.global_position = pop._spawn_pos(n); n._choose()
	GS.time = 7 * 60 + 40
	if slot != "": _mp_load(slot)
	for pid in Net.peers: mp_player_joined(pid)
	if slot == "":
		with_peer(Net.resident if players.has(Net.resident) else (players.keys()[0] if players.size() else 0), func(): story.start("m_arrival"))
	GS.mode = "play"
	if player:
		player.cam.current = true; player.state = "normal"; Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		ui_local.toast("ASHGROVE — CO-OP\nDay %d · %s" % [GS.day(), GS.weekday()])
	if Net.mode == "dedicated":
		for n in pop.npcs: n.model.tree.active = false
	Sound.music("explore")

## Client: the server's world arrives as data; NPCs and other players become interpolated puppets.
func mp_begin_client(init: Dictionary) -> void:
	GS.reset(); ending_shown = false
	ui_local.main_menu(false); ui_local.close_panel(); if ui_local.panel: ui_local.close_panel()
	GS.shared_apply(init.shared)
	for i in world.b.interacts.size():
		var a = world.b.interacts[i]; a.enabled = not (i in init.used); a.hidden = a.get("hidden0", a.hidden)
	_reset_world_state(); _apply_world_state()
	for n in pop.npcs: n.set_physics_process(false); n.path = []
	players = {}
	var me := Net.my_id()
	player.peer_id = me; player.is_local = true
	player.set_character(Net.peers.get(me, {}).get("char", Net.my_char))
	players[me] = player
	var sp = init.spawn.get(me, init.spawn.get(str(me)))
	if sp: player.global_position = Vector3(sp[0], sp[1], sp[2]); Net.tp_seq = int(sp[3])
	player.state = "normal"; player.velocity = Vector3.ZERO
	GS.mode = "play"; player.cam.current = true; Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	ui_local.toast("ASHGROVE — CO-OP\nConnected to %s's prison" % Net.peers.get(1, {}).get("name", "the host"))
	Sound.music("explore")

func mp_leave(reason: String) -> void:
	if Net.is_server() and mp(): _mp_save("mp_auto")
	Net.leave()
	_mp_cleanup()
	show_menu(); ui_local.notify(reason, "info")

func _mp_session_lost(reason: String) -> void:
	_mp_cleanup()
	if Net.mode == "off" and OS.get_cmdline_user_args().has("--server"): get_tree().quit(); return
	show_menu(); ui_local.notify(reason, "bad")

func _mp_cleanup() -> void:
	_ctx_pid = -1
	for pid in players.keys():
		var pl = players[pid]
		if pl != player and is_instance_valid(pl): Combat.unregister(pl); pl.queue_free()
	players = {}
	ui = ui_local
	if player:
		player.peer_id = 1; player.is_local = true; player.set_character("malik")
	for n in pop.npcs: n.set_physics_process(true)

# ---------------------------------------------------------------- server: requests from clients
func _decode_focus(kind: String, idx: int, top: bool) -> Dictionary:
	match kind:
		"npc":
			if idx >= 0 and idx < pop.npcs.size(): return {"kind": "npc", "ref": pop.npcs[idx], "p": pop.npcs[idx].global_position}
		"door":
			if idx >= 0 and idx < world.b.doors.size() and world.b.doors[idx].schedule != "cell": return {"kind": "door", "ref": world.b.doors[idx], "p": world.b.doors[idx].global_position}
		"ladder":
			if idx >= 0 and idx < world.b.ladders.size(): return {"kind": "ladder", "ref": world.b.ladders[idx], "top": top, "p": world.b.ladders[idx].p}
		"act":
			if idx >= 0 and idx < world.b.interacts.size():
				var a = world.b.interacts[idx]
				if a.enabled and not a.hidden: return {"kind": "act", "ref": a, "p": a.p}
	return {}

func _send_focus(f: Dictionary) -> void:
	match f.kind:
		"npc": Net.send_interact("npc", pop.npcs.find(f.ref))
		"door": Net.send_interact("door", world.b.doors.find(f.ref))
		"ladder":
			Net.send_interact("ladder", world.b.ladders.find(f.ref), f.top)
			player.start_climb(f.ref, f.top)         # predicted; the server validates the same request
		"act": Net.send_interact("act", world.b.interacts.find(f.ref))

func mp_request(pid: int, what: String, args: Array) -> void:
	var pl = players.get(pid)
	if pl == null: return
	with_peer(pid, func(): _mp_handle(pid, pl, what, args))

func _mp_handle(pid: int, pl: Player, what: String, args: Array) -> void:
	var rui: RemoteUI = Net.peers[pid].rui
	var free: bool = pl.state in ["normal", "climb"] and Net.peers[pid].jail_until < 0
	match what:
		"interact":
			if GS.mode != "play" or not free: return
			var f := _decode_focus(args[0], args[1], args[2])
			if f.is_empty(): return
			var reach := 3.2 if f.kind != "ladder" else 2.6
			var fp: Vector3 = f.p if f.kind != "ladder" else Vector3(f.p.x, (f.ref.y1 if f.top else f.ref.y0), f.p.z)
			if Vector2(fp.x - pl.global_position.x, fp.z - pl.global_position.z).length() > reach or absf(fp.y - pl.global_position.y) > 3.0: return
			if f.kind == "ladder": pl.state = "climb"; pl.ladder = f.ref; return
			interact(f)
		"attack":
			var kind: String = args[0]
			var mv: Dictionary = Combat.MOVES[kind]
			if not free or pl.attack_t > 0 or GS.stamina < (15.0 if kind == "uppercut" else 5.0): return
			pl._attack(kind)
		"dodge":
			if free and pl.dodge_t <= 0 and GS.stamina > 12: pl.dodge_t = 0.4; GS.stamina -= 12
		"use":
			if GS.ITEMS.has(args[0]) and GS.has(args[0]) and pl.state != "down": use_item(args[0])
		"quick_heal": if pl.state != "down": quick_heal()
		"drop": if GS.ITEMS.has(args[0]): drop_item(args[0])
		"craft":
			var i := int(args[0]) if String(args[0]).is_valid_int() else -1
			if i >= 0 and i < GS.RECIPES.size() and GS.can_craft(GS.RECIPES[i]): GS.craft(GS.RECIPES[i]); ui.notify("Crafted " + GS.ITEMS[GS.RECIPES[i].out].name, "good")
		"stash_put", "stash_take":
			if rui.panel != "stash" or not GS.ITEMS.has(args[0]): return
			var id: String = args[0]
			if what == "stash_put" and GS.has(id):
				var n := GS.count(id); GS.take(id, n); var found := false
				for st in GS.stash:
					if st.id == id: st.n += n; found = true
				if not found: GS.stash.append({"id": id, "n": n})
			elif what == "stash_take":
				for st in GS.stash.duplicate():
					if st.id == id: GS.give(id, int(st.n), true); GS.stash.erase(st)
			Net.ui_call(pid, "open_panel", ["stash"])
		"flashlight": pl.flashlight.light_energy = 6.0 if GS.has("flashlight") and args[0] == "1" else 0.0
		"close_dialogue": if GS.mode == "dialogue": close_dialogue()
		"close_panel":
			rui.panel = ""; rui.trade_npc = null
			if GS.mode in ["trade", "panel"]: GS.mode = "play"
		"climb_off": if pl.state == "climb": pl.state = "normal"
		"choice": if GS.mode == "dialogue": rui.choose(int(args[0]))
		"trade":
			var n = pop.npcs[args[0]] if args[0] >= 0 and args[0] < pop.npcs.size() else null
			if GS.mode != "trade" or n == null or n != rui.trade_npc or n.global_position.distance_to(pl.global_position) > 4.0: return
			if ui_local.server_trade(n, args[1], args[2]): Sound.play("ui_confirm", pl.global_position); ui.notify("Deal.", "good")
			else: ui.notify("No deal.", "bad")
			rui.trade_open(n)

## Validated client movement. Rejected packets snap the client back to the last good position.
func mp_client_move(pid: int, pos: Vector3, face: float, anim: String, spd: float, upper: String, flags: int) -> void:
	var pl: Player = players.get(pid)
	if pl == null: return
	var pd: Dictionary = Net.peers[pid]
	var now := Time.get_ticks_msec() / 1000.0
	var dt := clampf(now - pd.last_t, 0.02, 1.0); pd.last_t = now
	var from := pl.global_position
	if pl.state in ["frozen", "down", "sleep"] or pd.jail_until > 0 and pl.state == "frozen":
		if pos.distance_to(from) > 0.6: _mp_reject(pid, from)
		return
	var d := pos - from
	var trav := flags & 16 != 0
	var max_h := (5.0 if trav else 9.5) * dt + 0.6
	var max_up := 7.5 * dt + 0.4
	if Vector2(d.x, d.z).length() > max_h or d.y > max_up or (pl.state == "climb" and Vector2(d.x, d.z).length() > 1.0):
		_mp_reject(pid, from); return
	if not trav and d.length() > 0.05:
		var q := PhysicsRayQueryParameters3D.create(from + Vector3(0, 1.2, 0), pos + Vector3(0, 1.2, 0), 1, [pl.get_rid()])
		var hit := pl.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty(): _mp_reject(pid, from); return
	pl.global_position = pos; pd.last_pos = pos
	pl.facing_yaw = face; pl.model.rotation.y = face
	pl.crouching = flags & 1 != 0; pl.sprinting = flags & 2 != 0
	pl.blocking = upper == "block" and GS.stamina > 2
	if flags & 8 != 0: pl.state = "climb"
	elif pl.state == "climb": pl.state = "normal"
	if not pl.model.busy(): pl.model.play(anim, 0.2, spd)
	pl.model.set_upper(upper)
	# fall damage is judged here, from validated positions
	var on_floor := flags & 4 != 0
	if on_floor:
		if pd.airborne:
			var drop: float = pd.fall_from - pos.y
			if drop > 4.5: with_peer(pid, func():
				GS.health -= (drop - 4.5) * 12.0
				if drop > 6: GS.injuries["sprain"] = 1
				ui.notify("You landed badly.", "bad")
				if GS.health <= 0: pl.knock_out())
		pd.airborne = false; pd.fall_from = pos.y
	else:
		if not pd.airborne: pd.airborne = true; pd.fall_from = maxf(from.y, pos.y)
		else: pd.fall_from = maxf(pd.fall_from, pos.y)
	if pl.sprinting and Vector2(d.x, d.z).length() > 0.1 and randf() < 0.1: emit_noise(pos, 9.0, "steps")

func _mp_reject(pid: int, at: Vector3) -> void:
	var pd: Dictionary = Net.peers[pid]
	var now := Time.get_ticks_msec()
	if now - int(pd.get("last_reject", 0)) < 300: return
	pd.last_reject = now
	Net.correct(pid, at)

func _mp_teleport(pl: Player, pos: Vector3, state := "") -> void:
	pl.global_position = pos; pl.velocity = Vector3.ZERO
	if state != "": pl.state = state
	if mp() and Net.is_server() and pl.peer_id != Net.my_id(): Net.correct(pl.peer_id, pos, state)
	elif Net.peers.has(pl.peer_id): Net.peers[pl.peer_id].last_pos = pos

# ---------------------------------------------------------------- server: per-player versions of timed sequences
func _mp_arrest(g: NPC) -> void:
	var pid := _cur_pid(); var pl: Player = player
	var pd: Dictionary = Net.peers.get(pid, {})
	if pl == null or pd.is_empty() or pd.jail_until > 0 or pl.state == "frozen": return
	pl.state = "frozen"; Net.player_state(pid, "frozen"); pl.model.play("surrender"); Net.fx("surrender", pid)
	Sound.play("cuffs", pl.global_position)
	g.say("On the ground! Hands behind your back!", 2.0)
	var attempt := _escape_attempt_kind()
	var lost := []
	for s in GS.contraband(): lost.append(GS.ITEMS[s.id].name)
	for s in GS.contraband().duplicate():
		if s.id != "package": GS.take(s.id, s.n)
	GS.wearing = ""; GS.equipped = ""; pl.model_outfit()
	GS.add_heat(25); GS.add_rep("guards", -10)
	if attempt != "": GS.strikes += 1; GS.stats.escape_attempts += 1; _patch_route(attempt)
	for n in pop.npcs:
		if n.role == "guard" and n.focus_player == pl: n.mode = "routine"; n.suspicion = 0; n.path = []; n._choose()
	if GS.strikes >= 3: ending("supermax"); return
	var shu: Array = world.named.shu_cells
	var minutes := 180.0 if attempt == "" else 420.0
	var text := "SEGREGATION\n%s in isolation.%s%s" % ["Seven hours" if attempt != "" else "Three hours", "\nConfiscated: " + ", ".join(lost) if lost.size() else "", "\nEscape attempt logged. Strike %d of 3." % GS.strikes if attempt != "" else ""]
	get_tree().create_timer(1.2).timeout.connect(func():
		g.model.shot("interact"); Net.npc_fx(pop.npcs.find(g), "interact"); Net.fx("cuffed", pid); pl.model.play("cuffed", 0.35))
	get_tree().create_timer(2.2).timeout.connect(func():
		if not players.has(pid): return
		with_peer(pid, func():
			ui.fade(true, 0.6)
			_mp_teleport(pl, shu[(players.keys().find(pid) + 1) % shu.size()].p + Vector3(0, 0.05, 0), "normal")
			Net.peers[pid].jail_until = GS.time + minutes
			ui.fade(false, 1.0); ui.cinematic_text(text, 5.0)))

func _mp_jail_check() -> void:
	for pid in players:
		var pd: Dictionary = Net.peers.get(pid, {})
		if pd.is_empty() or pd.jail_until < 0 or GS.time < pd.jail_until: continue
		pd.jail_until = -1.0
		with_peer(pid, func(): _mp_teleport(player, START_POS + Vector3(0, 0.05, 0), "normal"); ui.toast("Released to general population."))

func _mp_down(attacker) -> void:
	var pid := _cur_pid(); var pl: Player = player
	GS.stats.fights_lost += 1
	get_tree().create_timer(2.5).timeout.connect(func():
		if not players.has(pid): return
		with_peer(pid, func():
			GS.health = 45; GS.injuries["ribs"] = 1
			var lost := ""
			if attacker is NPC and attacker.role == "inmate" and GS.count("cigarettes") > 0: lost = "\nYour cigarettes are gone."; GS.take("cigarettes", GS.count("cigarettes"))
			_mp_teleport(pl, world.named.med_bed + Vector3(1.2, -0.7, 0), "normal")
			GS.add_rep("respect", -5)
			ui.fade(true, 0.3); ui.fade(false, 1.2); ui.toast("You wake up in the infirmary." + lost)))

func _mp_bed() -> void:
	var pid := _cur_pid()
	Net.peers[pid].in_bed = true; _bed_t = 0.0
	player.state = "sleep"; Net.player_state(pid, "sleep")
	ui.notify("You lie down. The night passes once everyone is in their bunk.", "info")

func _mp_sleep_check(dt: float) -> void:
	var any := false; var all := players.size() > 0
	for pid in players:
		var pd: Dictionary = Net.peers.get(pid, {})
		if pd.is_empty() or pd.done != "": continue
		if pd.in_bed: any = true
		else: all = false
	if not any: return
	_bed_t += dt
	if not all and _bed_t < 45.0: return
	var sleepers := []
	for pid in players:
		if Net.peers.has(pid) and Net.peers[pid].in_bed: sleepers.append(pid); Net.peers[pid].in_bed = false
	_bed_t = 0.0
	if not all:     # someone stayed up: release the sleepers
		for pid in sleepers: with_peer(pid, func(): player.state = "normal"; Net.player_state(pid, "normal"); ui.notify("You can't sleep with someone still wandering the block.", "info"))
		return
	var mins := fmod(6 * 60 + 1440 - GS.minute(), 1440.0)
	GS.advance(mins)
	for pid in players:
		with_peer(pid, func():
			GS.energy = 100; GS.health = minf(100, GS.health + 25); GS.hunger = maxf(10, GS.hunger - 20); GS.stamina = 100; GS.injuries.erase("ribs")
			player.state = "normal"; Net.player_state(pid, "normal")
			ui.fade(true, 0.2); ui.fade(false, 1.5); ui.toast("Day %d · %s" % [GS.day(), GS.weekday()]))
	for n in pop.npcs:
		n.path = []; n._choose()
		if n.role == "inmate" and world.cells.has(n.cell): n.global_position = world.cells[n.cell].inside.p
	_doors_schedule()

func _mp_ending(kind: String) -> void:
	var pid := _cur_pid(); var pl: Player = player
	var pd: Dictionary = Net.peers.get(pid, {})
	if pd.is_empty() or pd.done != "": return
	pd.done = kind
	var e: Array = story.ENDINGS[kind]
	ui.ending(e[0], e[1] + story.ending_epilogue(kind), kind)
	pl.visible = false; pl.state = "frozen"; Combat.unregister(pl); pl.col.disabled = true
	Net.player_state(pid, "frozen")
	mp_notify_all("%s: %s" % [pd.name, "escaped Ashgrove!" if kind != "supermax" else "was transferred to supermax."], "good" if kind != "supermax" else "bad")
	if pid == Net.my_id(): ending_shown = true; GS.mode = "ending"; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func mp_local_ending(title: String, text: String, kind: String) -> void:
	ending_shown = true; GS.mode = "ending"; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sound.music("ending" if kind != "supermax" else "solitary")
	ui_local.ending(title, text, kind)

# ---------------------------------------------------------------- main loop
func _mp_process(dt: float) -> void:
	if player and Net.mode != "dedicated":
		var cam = player.cam if player.cam.current else menu_cam
		env.update(dt, cam, zone.get("indoor", false) or zone.get("underground", false))
	if GS.mode == "menu": return
	if Net.is_client(): _mp_client_tick(dt); return
	GS.advance(dt * float(Settings.v.time_scale))
	for pid in players.keys():
		if players.has(pid) and players[pid] != player or (Net.mode == "dedicated" and players.has(pid)):
			with_peer(pid, players[pid].server_tick.bind(dt))
	pop.update_all(dt)
	_doors_schedule()
	_truck_update(dt)
	for pid in players.keys():
		if players.has(pid) and Net.peers.has(pid) and Net.peers[pid].done == "":
			with_peer(pid, func(): _zone_update(); _security(dt); _escape_check())
	if players.size() > 0:
		var ids := players.keys(); _story_rr = (_story_rr + 1) % ids.size()
		with_peer(ids[_story_rr], func(): story.check(dt))
	_weather_roll()
	if player and Net.mode != "dedicated": _audio_mix()
	_mp_sleep_check(dt)
	_mp_jail_check()
	_mp_autosave_t += dt
	if _mp_autosave_t > 300.0: _mp_autosave_t = 0.0; _mp_save("mp_auto")

## Client: everything but our own body follows the server, smoothed.
func _mp_client_tick(dt: float) -> void:
	var k := minf(1.0, dt * 12.0)
	for pid in players:
		var pl: Player = players[pid]
		if pl == player: continue
		pl.global_position = pl.global_position.lerp(pl.net_pos, k) if pl.global_position.distance_to(pl.net_pos) < 6.0 else pl.net_pos
		pl.model.rotation.y = lerp_angle(pl.model.rotation.y, pl.net_face, k)
		if not pl.model.busy(): pl.model.play(pl.net_anim, 0.2, pl.net_speed)
		pl.model.set_upper(pl.net_upper)
	var me := player.global_position
	for i in mini(pop.npcs.size(), Net.snap_npcs.size()):
		var n: NPC = pop.npcs[i]; var e: Array = Net.snap_npcs[i]
		var tp: Vector3 = e[0]
		n.global_position = n.global_position.lerp(tp, k) if n.global_position.distance_to(tp) < 6.0 else tp
		n.model.rotation.y = lerp_angle(n.model.rotation.y, e[1], k)
		var dp := n.global_position.distance_to(me)
		n.model.visible = dp < 140.0; n.model.tree.active = n.model.visible; n.lod_far = dp > 70.0
		n.model.look_target = me + Vector3.UP * 1.6 if dp < 5.0 and e[5] != "down" else null
		if not n.model.busy(): n.model.play(e[2], 0.2, e[3])
		n.mode = e[5]
	_zone_update()
	_truck_update(dt)
	_audio_mix()

# ---------------------------------------------------------------- replication payloads
func mp_snapshot() -> Dictionary:
	var ps := []
	for pid in players:
		var pl: Player = players[pid]
		ps.append([pid, pl.global_position, pl.facing_yaw, pl.model.cur, float(pl.model.tree.get("parameters/speed/scale")), pl.model.upper, pl.state,
			pl.flashlight.light_energy > 0, Net.peers.get(pid, {}).get("ctx", {}).get("wearing", "") if pid != Net.resident else GS.wearing, pl.visible])
	var ns := []
	for n in pop.npcs:
		ns.append([n.global_position, n.model.rotation.y, n.model.cur, float(n.model.tree.get("parameters/speed/scale")), n.model.oneshot, n.mode])
	var ds := PackedByteArray()
	for d in world.b.doors: ds.append(1 if d.is_open else 0)
	return {"t": GS.time, "bo": GS.blackout_until, "p": ps, "n": ns, "d": ds}

func mp_apply_snapshot(d: Dictionary) -> void:
	if not mp(): return
	GS.time = d.t; GS.blackout_until = d.bo; GS.advance(0.0)
	var seen := {}
	for e in d.p:
		var pid: int = e[0]; seen[pid] = true
		if pid == Net.my_id(): continue
		var pl: Player = players.get(pid)
		if pl == null:
			pl = _spawn_player(pid, Net.peers.get(pid, {}).get("char", "player_1"), false); players[pid] = pl; pl.global_position = e[1]
		pl.net_pos = e[1]; pl.net_face = e[2]; pl.net_anim = e[3]; pl.net_speed = e[4]; pl.net_upper = e[5]; pl.state = e[6]
		pl.flashlight.light_energy = 6.0 if e[7] else 0.0
		if pl.net_wearing != e[8]: pl.net_wearing = e[8]; pl.model.set_outfit(Color(0.2, 0.25, 0.32), Color(0.13, 0.13, 0.14)) if e[8] == "uniform" else pl.model.set_outfit(Color(0.77, 0.4, 0.15), Color(0.77, 0.4, 0.15))
		pl.visible = e[9]
	for pid in players.keys():
		if not seen.has(pid) and players[pid] != player: Combat.unregister(players[pid]); players[pid].queue_free(); players.erase(pid)
	var prev: Array = Net.snap_npcs
	Net.snap_npcs = d.n
	for i in mini(pop.npcs.size(), d.n.size()):
		var os: String = d.n[i][4]
		if os != "" and (i >= prev.size() or prev[i][4] != os): pop.npcs[i].model.shot(os)
	var doors: PackedByteArray = d.d
	for i in mini(doors.size(), world.b.doors.size()):
		var o := doors[i] == 1
		if world.b.doors[i].is_open != o: world.b.doors[i].set_open(o)

func mp_private(pid: int) -> Dictionary:
	var c: Dictionary = Net.peers[pid].ctx if _cur_pid() != pid else GS.ctx_capture()
	var out := GS.ctx_export(c)
	out["_jail"] = Net.peers[pid].jail_until
	return out

func mp_apply_private(d: Dictionary) -> void:
	var before := hash([GS.inv, GS.wearing, GS.equipped])
	for k in d:
		if k in GS.PER_PLAYER and k != "mode": GS.set(k, d[k])
	for s in GS.inv: s.n = int(s.n)
	for s in GS.stash: s.n = int(s.n)
	GS.strikes = int(GS.strikes)
	if hash([GS.inv, GS.wearing, GS.equipped]) != before: GS.inventory_changed.emit()

func mp_send_move() -> void:
	if player == null or GS.mode == "menu": return
	var flags := (1 if player.crouching else 0) | (2 if player.sprinting else 0) | (4 if player.is_on_floor() or player.in_water else 0) \
		| (8 if player.state == "climb" else 0) | (16 if player.state == "traverse" else 0)
	Net.send_move(player.global_position, player.yaw, player.facing_yaw, player.model.cur, float(player.model.tree.get("parameters/speed/scale")), player.model.upper, flags)

func mp_apply_correction(pos: Vector3, state: String) -> void:
	if player == null: return
	player.global_position = pos; player.velocity = Vector3.ZERO
	if player.state == "traverse": player.state = "normal"
	if state != "": player.state = state

func mp_apply_pstate(state: String, arg: float) -> void:
	if player == null: return
	player.state = state
	if state == "down": player.down_t = arg; player.model.oneshot = ""; player.model.shot("knockdown")

func mp_apply_fx(who: int, anim: String) -> void:
	var pl: Player = players.get(who)
	if pl == null: return
	if AnimLib.meta.get("loops", []).has(anim): pl.model.play(anim, 0.3)
	else: pl.model.shot(anim)

func mp_apply_npc_fx(idx: int, anim: String) -> void:
	if idx >= 0 and idx < pop.npcs.size(): pop.npcs[idx].model.shot(anim)

# ---------------------------------------------------------------- co-op saves (host): shared world + every player's record by name
func _mp_save(slot: String) -> void:
	if not Net.is_server(): return
	_store_ctx(_cur_pid())
	var d := GS.shared_export()
	d["v"] = 1; d["mp"] = true; d["npc_state"] = JSON.parse_string(JSON.stringify(pop.save_state()))
	var ps := mp_saved_ctx.duplicate(true)
	for pid in players:
		var p: Vector3 = players[pid].global_position
		ps[Net.peers[pid].name] = {"ctx": GS.ctx_export(Net.peers[pid].ctx), "pos": [p.x, p.y, p.z]}
	d["players"] = ps
	d["saved_at"] = Time.get_datetime_string_from_system(false, true); d["location"] = "Co-op · %d players" % ps.size()
	DirAccess.make_dir_recursive_absolute(GS.SAVE_DIR)
	var fa := FileAccess.open(GS.SAVE_DIR + slot + ".json", FileAccess.WRITE)
	if fa: fa.store_string(JSON.stringify(d)); fa.close(); ui_local.notify("Co-op game saved (%s)." % slot, "good")

func _mp_load(slot: String) -> void:
	var d := GS.read_save(slot)
	if d.is_empty(): return
	GS.shared_apply(d)
	_apply_world_state()
	pop.load_state(d.get("npc_state", {}))
	mp_saved_ctx = d.get("players", {})
	for k in mp_saved_ctx:
		for s in mp_saved_ctx[k].ctx.get("inv", []): s.n = int(s.n)
		for s in mp_saved_ctx[k].ctx.get("stash", []): s.n = int(s.n)

# ---------------------------------------------------------------- command-line sessions (dedicated server, tests)
func _arg(args: PackedStringArray, key: String, def := "") -> String:
	for a in args:
		if a.begins_with(key + "="): return a.get_slice("=", 1)
	return def

func _dedicated(args: PackedStringArray) -> void:
	Net.my_name = "Server"
	var port := int(_arg(args, "--port", str(Net.PORT)))
	if not Net.host(port, true): printerr("DEDICATED: ", Net.last_error); get_tree().quit(1); return
	if player: Combat.unregister(player); player.set_physics_process(false); player.set_process_unhandled_input(false); player.queue_free(); player = null
	Net.in_game = true
	mp_begin_server(_arg(args, "--load", ""))
	print("DEDICATED SERVER READY on port %d" % port)

func _cli_mp(args: PackedStringArray) -> void:
	Net.my_name = Net.clean_name(_arg(args, "--name", "Host" if "--host" in args else "Player"))
	Net.my_char = _arg(args, "--char", "malik" if "--host" in args else "player_1")
	if "--host" in args:
		if not Net.host(int(_arg(args, "--port", str(Net.PORT)))): printerr(Net.last_error); get_tree().quit(1); return
		Net.start_game(_arg(args, "--load", ""))
	else:
		var a := _arg(args, "--join", "127.0.0.1")
		Net.join(a if a != "" else "127.0.0.1", int(_arg(args, "--port", str(Net.PORT))))
