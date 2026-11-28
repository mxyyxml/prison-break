extends Node
## Multiplayer integration test, run as separate processes (see tools/test_mp.sh):
##   dedicated server  : --server --mp-test=server
##   client A / B      : --join=127.0.0.1 --name=Alice --mp-test=a   /  --name=Bob --mp-test=b
## Every check prints "MPTEST <role> <check> PASS|FAIL <detail>"; the runner collects them.

var game: Node
var role := ""
var results := {}

func _ok(name: String, cond: bool, detail := "") -> void:
	results[name] = cond
	print("MPTEST %s %s %s %s  [nodes=%d mem=%dMB]" % [role, name, "PASS" if cond else "FAIL", detail, Performance.get_monitor(Performance.OBJECT_NODE_COUNT), OS.get_static_memory_usage() / 1048576])

func _wait(sec: float) -> void: await get_tree().create_timer(sec).timeout

func _until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call(): return true
		await get_tree().create_timer(0.2).timeout; t += 0.2
	return false

func start(g: Node, r: String) -> void:
	game = g; role = r
	match role:
		"server": _server()
		"a": _client_a()
		"b": _client_b()

func _finish(code := 0) -> void:
	var fails := results.values().count(false)
	print("MPTEST %s DONE pass=%d fail=%d" % [role, results.size() - fails, fails])
	get_tree().quit(code)

# ---------------------------------------------------------------- server
func _id_named(n: String) -> int:
	for id in Net.peers:
		if Net.peers[id].name == n: return id
	return 0

var bob_was_absent := false
var bob_saved_while_away := false
func _watch_bob() -> void:
	var seen := false
	while true:
		await get_tree().create_timer(0.2).timeout
		if _id_named("Bob") != 0: seen = true
		elif seen:
			bob_was_absent = true
			if game.mp_saved_ctx.has("Bob"): bob_saved_while_away = true

func _server() -> void:
	_watch_bob()
	_ok("dedicated_up", Net.mode == "dedicated" and Net.in_game)
	_ok("two_players_spawned", await _until(func(): return game.players.size() >= 2, 120.0), "players=%d" % game.players.size())
	var a := _id_named("Alice"); var b := _id_named("Bob")
	# seed Bob with something to keep across a reconnect
	game.with_peer(b, func(): GS.give("cigarettes", 7, true); GS.give("bandage", 1, true))
	# NPC AI must be running on the server
	var p0: Vector3 = game.pop.npcs[0].global_position
	await _wait(6.0)
	var moved := 0
	for n in game.pop.npcs: if n.global_position.distance_to(p0) > 0.0: moved += 1
	_ok("server_npc_ai", moved > 0)
	# wait for the clients' cheat phase, then check nothing leaked into server state
	await _wait(20.0)
	var actx: Dictionary = Net.peers[a].ctx if Net.peers.has(a) else {}
	var has_keycard := false
	for s in actx.get("inv", []): if s.id == "keycard": has_keycard = true
	_ok("no_item_injection", not has_keycard)
	_ok("health_server_owned", Net.peers.has(a) and float(actx.get("health", 0)) > 50.0, "health=%s" % actx.get("health"))
	_ok("no_mission_injection", not GS.missions.has("m_endgame") or GS.missions.m_endgame.state != "done")
	# put Alice next to her cell stash (a server-side move) so she can make a legitimate request
	var stash = game.world.named.stash
	if Net.peers.has(a): game.with_peer(a, func(): game._mp_teleport(game.players[a], stash.p + Vector3(0, -1.05, 0.7)))
	# Bob reconnects (client script); his record must survive
	_ok("bob_left", await _until(func(): return bob_was_absent, 90.0))
	_ok("bob_saved_on_leave", bob_saved_while_away)
	_ok("bob_rejoined", await _until(func(): return _id_named("Bob") != 0 and game.players.has(_id_named("Bob")), 90.0), str(Net.roster()))
	b = _id_named("Bob"); a = _id_named("Alice")
	if a == 0 or b == 0: _ok("both_present_for_arrest_and_escape", false, str(Net.roster())); _finish(); return
	# co-op save
	game._mp_save("mp_test")
	var sv := GS.read_save("mp_test")
	_ok("mp_save_written", sv.get("mp", false) and sv.get("players", {}).has("Alice") and sv.get("players", {}).has("Bob"))
	# arrest Bob (server-side guard catch)
	await _wait(2.0)
	var g: NPC = null
	for n in game.pop.npcs: if n.role == "guard": g = n; break
	game.with_peer(b, func(): game.arrest(g))
	await _wait(3.5)
	var shu: Array = game.world.named.shu_cells
	var bp: Vector3 = game.players[b].global_position
	var in_shu := false
	for c in shu: if c.p.distance_to(bp) < 3.0: in_shu = true
	_ok("arrest_moves_player_to_segregation", in_shu, "pos=%s" % bp)
	_ok("arrest_is_per_player", Net.peers[a].jail_until < 0 and Net.peers[b].jail_until > 0)
	# escape: walk Alice out past the wire on the server's authority (as if she had used a route)
	await _wait(1.0)
	for n in game.pop.npcs: if n.mode == "chase": n.mode = "routine"
	game.with_peer(a, func(): GS.flag("route_drain"); game._mp_teleport(game.players[a], Vector3(0, 0.5, 199.0)))
	_ok("escape_ending_for_alice", await _until(func(): return Net.peers.has(a) and Net.peers[a].done != "", 10.0), "done=%s" % Net.peers.get(a, {}).get("done", "?"))
	_ok("bob_still_playing", Net.peers.has(b) and Net.peers[b].done == "")
	await _wait(8.0)
	_finish()

# ---------------------------------------------------------------- client A: sync + anti-cheat
func _in_game() -> bool: return Net.in_game and game.players.has(Net.my_id()) and GS.mode == "play"

func _trace() -> void:
	while true:
		await get_tree().create_timer(1.0).timeout
		print("MPTEST-DBG t players=%d peers=%d mode=%s state=%s" % [game.players.size(), Net.peers.size(), GS.mode, game.player.state if game.player else "-"])

func _client_a() -> void:
	_trace()
	_ok("connected", await _until(_in_game, 150.0))
	_ok("sees_other_player", await _until(func(): return game.players.size() >= 2, 90.0), "players=%d" % game.players.size())
	_ok("npc_snapshots", await _until(func(): return Net.snap_npcs.size() == game.pop.npcs.size(), 10.0))
	var n0: Vector3 = game.pop.npcs[0].global_position
	await _wait(4.0)
	var moved := 0
	for n in game.pop.npcs: if n.global_position.distance_to(n0) > 0.0: moved += 1
	_ok("npc_interpolation", moved > 0)
	# legit movement: walk 1.5 s, trying other headings if a wall is in the way
	var start: Vector3 = game.player.global_position
	for y in [0.0, PI / 2, PI, -PI / 2]:
		game.player.yaw = y
		Input.action_press("move_forward"); await _wait(1.5); Input.action_release("move_forward")
		if game.player.global_position.distance_to(start) > 0.8: break
	await _wait(0.8)
	var walked: Vector3 = game.player.global_position
	_ok("moved_locally", walked.distance_to(start) > 0.8, "d=%.2f" % walked.distance_to(start))
	_ok("legit_move_not_corrected", game.player.global_position.distance_to(walked) < 0.3)
	# teleport cheat
	game.player.global_position = walked + Vector3(40, 0, 0)
	await _wait(1.5)
	_ok("teleport_rejected", game.player.global_position.distance_to(walked) < 2.0, "pos=%s" % game.player.global_position)
	# inventory / health cheats are overwritten by the server's record
	GS.give("keycard", 1, true); GS.health = 3.0
	Net.send_action("use", "keycard")
	await _wait(1.2)
	_ok("local_item_injection_reverted", not GS.has("keycard"))
	_ok("local_health_edit_reverted", GS.health > 50.0, "health=%.0f" % GS.health)
	# forged requests: craft without parts, far interaction, dialogue choice with no dialogue, bogus trade
	var inv_before := JSON.stringify(GS.inv)
	Net.send_action("craft", "0"); Net.send_action("craft", "999")
	var far := -1
	for i in game.world.b.interacts.size():
		var a = game.world.b.interacts[i]
		if a.kind == "pickup" and a.p.distance_to(game.player.global_position) > 30: far = i; break
	if far >= 0: Net.send_interact("act", far)
	Net.send_choice(0)
	Net.send_trade(0, {}, {"keycard": 1})
	Net._c_action.rpc_id(1, "give", "keycard")          # not an accepted request kind
	await _wait(1.5)
	_ok("forged_requests_ignored", JSON.stringify(GS.inv) == inv_before)
	# moderate flood: dropped by the rate limiter, not fatal
	for i in 60: Net.send_action("quick_heal")
	await _wait(1.0)
	_ok("survives_rate_limit", Net.is_mp() and Net.in_game)
	# a valid interaction: the server moves us beside the cell stash; use it and expect the stash panel
	var si := -1
	for i in game.world.b.interacts.size(): if game.world.b.interacts[i].kind == "stash": si = i
	var near := await _until(func(): return si >= 0 and game.player.global_position.distance_to(game.world.b.interacts[si].p) < 2.5, 40.0)
	if near:
		Net.send_interact("act", si)
		_ok("valid_interaction_served", await _until(func(): return game.ui_local.panel_kind == "stash", 5.0))
		if game.ui_local.panel: game.ui_local.close_panel()
	else: _ok("valid_interaction_served", false, "server did not place us by the stash")
	# escape progression is decided by the server; wait for our ending
	_ok("server_ending_received", await _until(func(): return GS.mode == "ending", 120.0))
	await _wait(2.0)
	_finish()

# ---------------------------------------------------------------- client B: other view + reconnect + arrest
func _client_b() -> void:
	_ok("connected", await _until(_in_game, 150.0))
	var holder := []          # lambdas capture locals by value, so collect through an array
	await _until(func():
		for id in game.players: if game.players[id] != game.player and holder.is_empty(): holder.append(game.players[id])
		return not holder.is_empty(), 90.0)
	var alice: Player = holder[0] if holder.size() else null
	_ok("sees_alice", alice != null)
	if alice:
		var p0 := alice.global_position
		_ok("alice_movement_replicated", await _until(func(): return alice.global_position.distance_to(p0) > 0.6, 60.0), "d=%.2f" % alice.global_position.distance_to(p0))
	_ok("received_server_items", await _until(func(): return GS.count("cigarettes") >= 7, 15.0))
	var cigs := GS.count("cigarettes")
	await _wait(10.0)
	# disconnect and come back with the same name
	game.mp_leave("test reconnect")
	await _wait(3.0)
	_ok("left_cleanly", not Net.is_mp() and GS.mode == "menu")
	Net.my_name = "Bob"; Net.my_char = "player_2"
	Net.join("127.0.0.1")
	_ok("reconnected", await _until(_in_game, 120.0))
	_ok("state_restored_after_reconnect", await _until(func(): return GS.count("cigarettes") == cigs, 10.0), "cigs=%d want=%d" % [GS.count("cigarettes"), cigs])
	# arrest: frozen, then moved to segregation by the server
	_ok("arrested_and_moved", await _until(func(): return game.player.global_position.distance_to(game.world.named.shu_cells[0].p) < 25.0, 150.0), "pos=%s" % game.player.global_position)
	await _wait(12.0)
	_finish()
