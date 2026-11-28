class_name Population
extends Node3D
## Spawns and directs everyone in Ashgrove: schedules, spot allocation, doors, fights, gossip, noise.

var npcs: Array[NPC] = []
var by_id = {}
var nav: NavGraph
var world: PrisonWorld
var game: Node
var story: Node
var fight_t = 240.0
var chat_t = 6.0
var tick_i = 0

func setup(w: PrisonWorld, g: Node, s: Node) -> void:
	world = w; game = g; story = s
	nav = NavGraph.new(); nav.build(w.b, w)
	var cells = w.cells.keys(); cells.erase(PrisonWorld.PLAYER_CELL)
	cells.sort(); var ci = 0
	for d in story.cast():
		d = d.duplicate(true)
		if d.get("role", "inmate") == "inmate" and not d.has("cell"):
			while ci < cells.size() and (cells[ci].ends_with("05") and cells[ci].begins_with("A-1")): ci += 1
			d.cell = cells[ci % cells.size()]; ci += 3
		var n = NPC.new(); add_child(n); n.setup(d, self, g)
		npcs.append(n); by_id[n.id] = n
		n.global_position = _spawn_pos(n)
	for n in npcs: n._choose()

func _spawn_pos(n: NPC) -> Vector3:
	var a = choose_activity(n)
	var p: Vector3 = a.spot.p if a.get("spot") != null else a.get("pos", Vector3(0, 0, 0))
	return p + Vector3(randf_range(-0.3, 0.3), 0.05, randf_range(-0.3, 0.3))

func get_npc(id: String) -> NPC: return by_id.get(id)

# ---------------------------------------------------------------- activities
func _free_spots(filter: Callable) -> Array:
	var out = []
	for s in world.b.spots:
		if s.taken == null and filter.call(s): out.append(s)
	return out

func _pick(list: Array):
	return null if list.is_empty() else list[randi() % list.size()]

func choose_activity(n: NPC) -> Dictionary:
	var custom: Dictionary = story.custom_activity(n)
	if not custom.is_empty(): return custom
	var ph = GS.phase(); var m = GS.minute()
	if n.role == "guard": return _guard_activity(n)
	if n.role == "staff": return _staff_activity(n)
	match ph:
		"lockdown", "wake", "count", "lockup":
			var c: Dictionary = world.cells.get(n.cell, {})
			if c.is_empty(): return {"act": "idle", "pos": n.global_position}
			var sleeping = ph == "lockdown" and (m > 1320 or m < 350)
			return {"act": "sleep" if sleeping else "cell", "spot": c.bed if sleeping else null, "pos": c.inside.p, "dur": 120.0}
		"breakfast", "lunch", "dinner":
			var s = _pick(_free_spots(func(s): return s.type == "sit" and s.zone == "Cafeteria"))
			if s != null: return {"act": "eat", "spot": s, "dur": 60.0}
		"work":
			if n.job != "":
				var s = _pick(_free_spots(func(s): return s.type == "work" and s.get("job", "") == n.job))
				if s != null: return {"act": "work", "spot": s, "dur": 90.0}
			return _yard_activity(n)
		"yard": return _yard_activity(n)
		"free":
			var r = randf()
			if r < 0.5:
				var s = _pick(_free_spots(func(s): return s.type == "sit" and s.zone == "Cell Block " + n.home_block))
				if s != null: return {"act": "sit", "spot": s, "dur": 50.0}
			elif r < 0.65:
				var s = _pick(_free_spots(func(s): return s.type == "shower"))
				if s != null: return {"act": "shower", "spot": s, "dur": 15.0}
			var c: Dictionary = world.cells.get(n.cell, {})
			if not c.is_empty(): return {"act": "cell", "pos": c.inside.p, "dur": 40.0}
	return _yard_activity(n)

func _yard_activity(n: NPC) -> Dictionary:
	var r = randf(); var p = n.pers
	if n.faction == "saints" and r < 0.6:
		var s = _pick(_free_spots(func(s): return s.zone == "Weight Pit"))
		if s != null: return {"act": s.get("act", "bench"), "spot": s, "dur": 45.0}
	if r < 0.2 + p.aggr * 0.2:
		var s = _pick(_free_spots(func(s): return s.type == "workout"))
		if s != null: return {"act": s.get("act", "bench"), "spot": s, "dur": 40.0}
	if r < 0.35:
		var s = _pick(_free_spots(func(s): return s.type == "hoop"))
		if s != null: return {"act": "hoop", "spot": s, "dur": 35.0}
	if r < 0.5 + p.soc * 0.2:
		var s = _pick(_free_spots(func(s): return s.type == "sit" and (s.zone == "Yard" or s.zone == "Bleachers")))
		if s != null: return {"act": "sit", "spot": s, "dur": 50.0}
	if r < 0.62:
		var s = _pick(_free_spots(func(s): return s.type == "stand" and s.get("act", "") == "lean"))
		if s != null: return {"act": "lean", "spot": s, "dur": 40.0}
	if r < 0.7:
		var s = _pick(_free_spots(func(s): return s.zone == "Library" or s.zone == "Chapel"))
		if s != null: return {"act": "sit", "spot": s, "dur": 60.0}
	if r < 0.85:
		var a = randf() * TAU; var t: Dictionary = world.named.track
		return {"act": "walk", "pos": t.c + Vector3(cos(a) * t.rx, 0, sin(a) * t.rz), "dur": 5.0}
	return {"act": "wander", "pos": nav.random_near(Vector3(randf_range(-40, 45), 0, randf_range(-40, 45)), 8.0), "dur": 10.0}

func _guard_activity(n: NPC) -> Dictionary:
	var night = GS.is_night()
	if n.def.get("tower", false):
		var s = _pick(_free_spots(func(s): return s.type == "tower"))
		if s != null: return {"act": "post", "spot": s, "dur": 600.0}
	if n.def.get("patrol", false) or (night and randf() < 0.6) or randf() < 0.35:
		var areas = ["Yard", "Cell Block A", "Cell Block B", "Cafeteria", "Gym", "Workshop", "Industry Zone", "Medical Wing"] if not night else ["Yard", "Cell Block A", "Cell Block B", "Industry Zone"]
		var area: String = n.def.get("area", areas[randi() % areas.size()])
		for z in world.b.zones:
			if z.name == area:
				var p = Vector3(randf_range(z.x0 + 3, z.x1 - 3), 0, randf_range(z.z0 + 3, z.z1 - 3))
				return {"act": "patrol", "pos": nav.random_near(p, 6.0), "dur": 4.0}
	var s = _pick(_free_spots(func(s): return s.type == "guardpost" and (not night or not s.zone in ["Cafeteria", "Gym", "Workshop", "Warehouse", "Visitation"])))
	if s != null: return {"act": "post", "spot": s, "dur": randf_range(60, 160)}
	return {"act": "patrol", "pos": nav.random_near(Vector3(0, 0, 0), 40.0), "dur": 4.0}

func _staff_activity(n: NPC) -> Dictionary:
	var s = _pick(_free_spots(func(s): return s.type == "work" and s.get("job", "") == n.job))
	if s != null: return {"act": "work", "spot": s, "dur": 120.0}
	return {"act": "idle", "pos": n.global_position, "dur": 30.0}

# ---------------------------------------------------------------- rules
func can_open(n: NPC, d: Door) -> bool:
	if d.schedule == "cell": return GS.cells_open() or n.role != "inmate"
	if n.role != "inmate": return true
	match d.locked:
		"": return true
		"worktime": return GS.work_time()
		"kitchen": return n.job == "kitchen"
	return false

func separation(n: NPC) -> Vector3:
	var push = Vector3.ZERO
	for o in npcs:
		if o == n or o.lod_far: continue
		var d = n.global_position - o.global_position; d.y = 0
		var l = d.length()
		if l < 0.8 and l > 0.01: push += d / l * (0.8 - l)
	var pd: Vector3 = n.global_position - game.player.global_position; pd.y = 0
	if pd.length() < 0.9 and pd.length() > 0.01: push += pd.normalized() * (0.9 - pd.length()) * 2.0
	return push

# ---------------------------------------------------------------- events
func on_noise(pos: Vector3, radius: float, kind: String) -> void:
	for n in npcs:
		if n.role == "guard" and n.global_position.distance_to(pos) < radius * (1.4 if n.def.get("sharp", false) else 1.0): n.hear(pos, kind)

func on_fight_started(a: NPC, t: Node3D) -> void:
	# spectators gather, allies join, guards respond
	for n in npcs:
		if n == a or n == t or n.mode in ["down", "fight", "chase", "talk"]: continue
		var d = n.global_position.distance_to(a.global_position)
		if d > 22: continue
		if n.role == "guard":
			if d < 30: n.mode = "search"; n.search_t = 15; n.go(a.global_position, true)
			continue
		if t is NPC and n.faction != "" and n.faction == a.faction and n.faction != t.faction and randf() < n.pers.loyal * 0.5:
			n.start_fight(t)
		elif t is Player and n.faction != "" and n.faction == a.faction and randf() < n.pers.loyal * 0.3 and GS.opinion(n.id) < 0:
			n.start_fight(t)
		elif t is Player and GS.opinion(n.id) > 55 and randf() < n.pers.loyal:
			n.start_fight(a); n.say(story.ally_line(), 2.0)
		elif d < 14 and randf() < 0.7:
			n.mode = "watch"; n.target = a; n.act_t = randf_range(8, 15); n._release(); n.path = []

func on_down(n: NPC, attacker: Node) -> void:
	Sound.play("heavy_hit", n.global_position)
	if attacker is Player:
		GS.stats.fights_won += 1
		GS.add_rep("respect", 4 + int(n.def.get("rank", 0) * 3), "You put " + n.display_name + " on the ground")
		GS.add_opinion(n.id, -20); GS.remember(n.id, "beaten_by_player")
		for o in npcs:
			if o.faction == n.faction and o.faction != "" and o != n: GS.add_opinion(o.id, -6)
			if o.mode == "fight" and o.target == attacker and o.faction == n.faction and randf() < 0.5: o.mode = "routine"; o.think_t = 0
		if n.faction == "saints": GS.add_rep("saints", -6)
		story.on_npc_beaten(n)
	for o in npcs:
		if o.mode == "fight" and o.target == n: o.mode = "routine"; o.think_t = 0

## Director: occasional NPC-vs-NPC fights from grudges and faction tension; ambient conversations.
func director(dt: float) -> void:
	fight_t -= dt
	if fight_t <= 0:
		fight_t = randf_range(160, 420)
		var ph = GS.phase()
		if ph in ["yard", "free", "lunch", "dinner", "work"]:
			var cands = npcs.filter(func(n): return n.role == "inmate" and n.mode == "routine" and n.path.is_empty() and n.def.get("named", false) == false)
			for a in cands:
				for b in cands:
					if a == b or a.global_position.distance_to(b.global_position) > 9: continue
					var rival: bool = (a.faction == "saints") != (b.faction == "saints")
					if (rival and randf() < a.pers.aggr * 0.5) or a.grudges.has(b):
						a.say(story.fight_taunt(), 2.0); a.start_fight(b); b.start_fight(a)
						game.on_npc_fight(a, b); return
	chat_t -= dt
	if chat_t <= 0:
		chat_t = randf_range(3, 7)
		var p: Vector3 = game.player.global_position
		var near = npcs.filter(func(n): return n.role == "inmate" and n.mode == "routine" and n.activity in ["sit", "eat", "lean", "cell", "chat"] and n.global_position.distance_to(p) < 16 and not n.asleep)
		if near.size() >= 1:
			var a: NPC = near[randi() % near.size()]
			a.say(story.chatter(a), 3.2)

func update_all(dt: float) -> void:
	if not game.mp():
		var player = game.player
		for n in npcs: n.tick(dt, player)
		director(dt); return
	# co-op server: each NPC reacts to its nearest player (or keeps the one it is chasing / fighting / talking to),
	# and runs inside that player's context so legality, heat and arrests apply to the right person
	var groups := {}
	for n in npcs:
		var pl = n.focus_player if is_instance_valid(n.focus_player) and n.focus_player.visible and n.mode in ["chase", "fight", "talk", "search"] else game.nearest_player(n.global_position)
		if pl == null: continue
		if not groups.has(pl): groups[pl] = []
		groups[pl].append(n)
	for pl in groups:
		game.with_peer(pl.peer_id, func():
			for n in groups[pl]: n.focus_player = pl; n.tick(dt, pl))
	if game.player: director(dt)

func save_state() -> Dictionary:
	var out = {}
	for n in npcs: out[n.id] = {"p": [n.global_position.x, n.global_position.y, n.global_position.z], "hp": n.hp}
	return out

func load_state(d: Dictionary) -> void:
	for k in d:
		var n = get_npc(k)
		if n: var a: Array = d[k].p; n.global_position = Vector3(a[0], a[1], a[2]); n.hp = d[k].hp; n.path = []; n.mode = "routine"; n.think_t = 0
