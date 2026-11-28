extends Node
## Co-op multiplayer over ENet. The server (host or dedicated) owns the whole simulation: NPC/guard AI, doors, combat,
## inventories, pickups, crafting, trading, dialogue, missions, arrests and escapes. Clients send *requests*; every one
## is type-checked, rate-limited and validated against the server's own copy of the world before it runs.
## Clients render snapshots (interpolated) and predict only their own movement, which the server checks every packet.

signal status(text: String)
signal lobby_changed
signal session_ended(reason: String)

const PORT := 24680
const VERSION := "deadlock-mp-1"
const MAX_PLAYERS := 4
const CHARACTERS := ["malik", "player_1", "player_2", "player_3", "player_4"]
const CHAR_NAMES := {"malik": "Malik Carter", "player_1": "Dre", "player_2": "Mateo", "player_3": "Hollis", "player_4": "Tyrell"}
const SNAP_HZ := 15.0
const MOVE_HZ := 20.0
const ANIMS := ["idle", "walk", "run", "sprint", "walk_back", "strafe", "crouch_idle", "crouch_walk", "crouch_back", "injured_walk", "fall", "block",
	"fight_idle", "climb", "swim", "down", "sleep", "sit", "surrender", "cuffed", "crawl", "push"]
const ATTACKS := ["jab", "cross", "hook", "uppercut"]
const UI_CALLS := ["notify", "toast", "location", "pa", "mission_banner", "document", "cinematic_text", "hit_flash", "fade", "progress_show",
	"open_panel", "close_panel", "ending", "bubble_npc", "dialogue_view", "dialogue_end", "trade_view"]

var mode := "off"            # off | host | client | dedicated
var peers := {}              # id -> {name, char, ready, ctx, rui, rate, tp, ...}; clients hold a mirror without ctx
var my_name := "Inmate"
var my_char := "malik"
var game: Node
var in_game := false
var resident := 1            # peer whose context lives in GS when nobody else is swapped in (0 on a dedicated server)
var last_error := ""
var _snap_t := 0.0
var _priv_t := 0.0
var _world_t := 0.0
var _world_hash := 0
var _move_t := 0.0
var _move_seq := 0
var tp_seq := 0              # client: last teleport counter received from the server
var snap_npcs: Array = []    # client: latest NPC states
var snap_players := {}       # client: id -> state
var snap_time := 0.0
var ui_calls := 0            # client: server-driven UI calls received (diagnostics/tests)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): _fail("Could not reach the host."))
	multiplayer.server_disconnected.connect(func(): _fail("The host closed the session."))

func is_mp() -> bool: return mode != "off"
func is_server() -> bool: return mode == "host" or mode == "dedicated"
func is_client() -> bool: return mode == "client"
func my_id() -> int: return multiplayer.get_unique_id() if is_mp() else 1
func live() -> bool: return is_mp() and in_game

# =================================================================================== session control
func host(port := PORT, dedicated := false) -> bool:
	var p := ENetMultiplayerPeer.new()
	var err := p.create_server(port, MAX_PLAYERS)
	if err != OK: last_error = "Port %d is busy (%s)." % [port, error_string(err)]; status.emit(last_error); return false
	multiplayer.multiplayer_peer = p
	mode = "dedicated" if dedicated else "host"; resident = 0 if dedicated else 1; peers = {}; in_game = false
	if not dedicated: peers[1] = _new_peer(my_name, my_char)
	status.emit("Hosting on port %d" % port); lobby_changed.emit()
	return true

func join(address: String, port := PORT) -> bool:
	var p := ENetMultiplayerPeer.new()
	var err := p.create_client(address.strip_edges(), port)
	if err != OK: last_error = "Bad address (%s)." % error_string(err); status.emit(last_error); return false
	multiplayer.multiplayer_peer = p
	mode = "client"; peers = {}; in_game = false; tp_seq = 0
	status.emit("Connecting to %s:%d ..." % [address, port])
	return true

func leave(reason := "") -> void:
	if multiplayer.multiplayer_peer: multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	var was := mode
	mode = "off"; peers = {}; in_game = false; resident = 1
	if was != "off" and reason != "": session_ended.emit(reason)

func _fail(reason: String) -> void:
	last_error = reason; status.emit(reason)
	leave(reason)

func _new_peer(n: String, ch: String) -> Dictionary:
	return {"name": n, "char": ch, "ready": false, "ctx": GS.fresh_ctx(), "rui": null, "rate": {}, "tp": 0, "viol": 0,
		"last_pos": Vector3.ZERO, "last_t": 0.0, "fall_from": 0.0, "airborne": false, "in_bed": false, "jail_until": -1.0, "done": "", "dlg": {}}

func _on_connected() -> void:
	status.emit("Connected. Joining lobby...")
	_c_hello.rpc_id(1, my_name, my_char, VERSION)

func _on_peer_connected(id: int) -> void:
	if is_server(): status.emit("Player connecting (%d)" % id)

func _on_peer_disconnected(id: int) -> void:
	if not is_server() or not peers.has(id): return
	var name: String = peers[id].name
	if in_game and game: game.mp_player_left(id)
	peers.erase(id)
	_broadcast_lobby()
	if game: game.mp_notify_all("%s disconnected." % name, "bad")

func kick(id: int, why: String) -> void:
	push_warning("kicking %d: %s" % [id, why])
	if multiplayer.multiplayer_peer and id != 1: _s_kicked.rpc_id(id, why); multiplayer.multiplayer_peer.disconnect_peer(id)

@rpc("authority", "call_remote", "reliable")
func _s_kicked(why: String) -> void: _fail("Removed by host: " + why)

# =================================================================================== lobby
static func clean_name(s: String) -> String:
	var out := ""
	for ch in s.strip_edges():
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch in " _-.'": out += ch
	out = out.strip_edges().substr(0, 16)
	return out if out != "" else "Inmate"

func _free_char(want: String, me: int) -> String:
	var taken := []
	for id in peers: if id != me: taken.append(peers[id].char)
	if want in CHARACTERS and not want in taken: return want
	for c in CHARACTERS: if not c in taken: return c
	return CHARACTERS[0]

func _unique_name(want: String, me: int) -> String:
	var n := want; var k := 2
	var names := []
	for id in peers: if id != me: names.append(peers[id].name)
	while n in names: n = "%s %d" % [want, k]; k += 1
	return n

@rpc("any_peer", "call_remote", "reliable")
func _c_hello(name, ch, ver) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_server() or peers.has(id): return
	if not (name is String and ch is String and ver is String) or ver != VERSION: kick(id, "version mismatch"); return
	if peers.size() >= MAX_PLAYERS: kick(id, "session full"); return
	var n := _unique_name(clean_name(name), id)
	peers[id] = _new_peer(n, _free_char(ch, id))
	_broadcast_lobby()
	if in_game and game:                  # drop-in co-op
		var saved: Dictionary = game.mp_saved_ctx.get(n, {})
		if not saved.is_empty(): peers[id].ctx = saved
		game.mp_player_joined(id)
		_s_start.rpc_id(id, roster(), game.mp_world_init())
		game.mp_notify_all("%s joined." % n, "good")

@rpc("any_peer", "call_remote", "reliable")
func _c_profile(name, ch, ready) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_server() or not peers.has(id) or not _allow(id, "lobby", 4.0, 6): return
	if not (name is String and ch is String and ready is bool): return
	if not in_game:
		peers[id].name = _unique_name(clean_name(name), id); peers[id].char = _free_char(ch, id)
	peers[id].ready = ready
	_broadcast_lobby()

## Local profile change (host directly, clients via RPC).
func set_profile(name: String, ch: String, ready: bool) -> void:
	my_name = clean_name(name); my_char = ch
	if is_server() and peers.has(1):
		peers[1].name = _unique_name(my_name, 1); peers[1].char = _free_char(ch, 1); peers[1].ready = true; _broadcast_lobby()
	elif is_client(): _c_profile.rpc_id(1, my_name, ch, ready)

func roster() -> Array:
	var out := []
	for id in peers: out.append({"id": id, "name": peers[id].name, "char": peers[id].char, "ready": peers[id].ready or id == 1})
	return out

func _broadcast_lobby() -> void:
	lobby_changed.emit()
	if is_server() and multiplayer.multiplayer_peer: _s_lobby.rpc(roster())

@rpc("authority", "call_remote", "reliable")
func _s_lobby(list: Array) -> void:
	peers = {}
	for e in list: peers[int(e.id)] = {"name": e.name, "char": e.char, "ready": e.ready}
	status.emit("In lobby (%d player%s)" % [peers.size(), "" if peers.size() == 1 else "s"])
	lobby_changed.emit()

func all_ready() -> bool:
	for id in peers:
		if id != 1 and not peers[id].ready: return false
	return peers.size() >= 1

## Host: begin (or resume from `slot`) for everyone in the lobby.
func start_game(slot := "") -> void:
	if not is_server(): return
	in_game = true
	game.mp_begin_server(slot)
	_s_start.rpc(roster(), game.mp_world_init())

@rpc("authority", "call_remote", "reliable")
func _s_start(list: Array, init: Dictionary) -> void:
	_s_lobby(list)
	in_game = true
	game.mp_begin_client(init)

# =================================================================================== rate limiting
## Token bucket per peer and request kind. Persistent abuse gets the peer kicked.
func _allow(id: int, key: String, per_sec: float, burst: int) -> bool:
	if not peers.has(id): return false
	var now := Time.get_ticks_msec() / 1000.0
	var b: Array = peers[id].rate.get(key, [float(burst), now])
	b[0] = minf(float(burst), b[0] + (now - b[1]) * per_sec); b[1] = now
	var ok: bool = b[0] >= 1.0
	if ok: b[0] -= 1.0
	else:
		peers[id].viol += 1
		if peers[id].viol > 200: kick(id, "request flood")
	peers[id].rate[key] = b
	return ok

func _sender_ok(key: String, per_sec: float, burst: int) -> int:
	var id := multiplayer.get_remote_sender_id()
	if not is_server() or not in_game or not peers.has(id) or not game or not game.players.has(id): return 0
	if peers[id].done != "": return 0
	return id if _allow(id, key, per_sec, burst) else 0

# =================================================================================== client -> server requests
## Movement: the client predicts, the server checks speed, walls and teleports and corrects when it disagrees.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _c_move(tp, pos, yaw, face, anim, spd, upper, flags) -> void:
	var id := _sender_ok("move", MOVE_HZ * 1.6, 40)
	if id == 0: return
	if not (tp is int and pos is Vector3 and yaw is float and face is float and anim is String and spd is float and upper is String and flags is int): return
	if tp != peers[id].tp: return                 # stale packet from before a server teleport
	if not pos.is_finite() or not (upper == "" or upper == "block"): return
	if not anim in ANIMS: anim = "idle"
	game.mp_client_move(id, pos, face, anim, clampf(spd, -3.0, 3.0), upper, flags)

@rpc("any_peer", "call_remote", "reliable")
func _c_interact(kind, idx, top) -> void:
	var id := _sender_ok("act", 4.0, 4)
	if id == 0 or not (kind is String and idx is int and top is bool): return
	game.mp_request(id, "interact", [kind, idx, top])

@rpc("any_peer", "call_remote", "reliable")
func _c_attack(kind) -> void:
	var id := _sender_ok("attack", 3.0, 3)
	if id == 0 or not (kind is String) or not kind in ATTACKS: return
	game.mp_request(id, "attack", [kind])

@rpc("any_peer", "call_remote", "reliable")
func _c_action(what, arg) -> void:
	var id := _sender_ok("action", 5.0, 6)
	if id == 0 or not (what is String and arg is String) or arg.length() > 32: return
	if not what in ["use", "drop", "stash_put", "stash_take", "craft", "quick_heal", "flashlight", "dodge", "close_dialogue", "close_panel", "climb_off"]: return
	game.mp_request(id, what, [arg])

@rpc("any_peer", "call_remote", "reliable")
func _c_choice(i) -> void:
	var id := _sender_ok("dialogue", 4.0, 4)
	if id == 0 or not (i is int): return
	game.mp_request(id, "choice", [i])

@rpc("any_peer", "call_remote", "reliable")
func _c_trade(npc_idx, mine, theirs) -> void:
	var id := _sender_ok("trade", 2.0, 2)
	if id == 0 or not (npc_idx is int and mine is Dictionary and theirs is Dictionary) or mine.size() > 12 or theirs.size() > 12: return
	game.mp_request(id, "trade", [npc_idx, mine, theirs])

# client-side senders
func send_move(pos: Vector3, yaw: float, face: float, anim: String, spd: float, upper: String, flags: int) -> void:
	_c_move.rpc_id(1, tp_seq, pos, yaw, face, anim, spd, upper, flags)
func send_interact(kind: String, idx: int, top := false) -> void: _c_interact.rpc_id(1, kind, idx, top)
func send_attack(kind: String) -> void: _c_attack.rpc_id(1, kind)
func send_action(what: String, arg := "") -> void: _c_action.rpc_id(1, what, arg)
func send_choice(i: int) -> void: _c_choice.rpc_id(1, i)
func send_trade(npc_idx: int, mine: Dictionary, theirs: Dictionary) -> void: _c_trade.rpc_id(1, npc_idx, mine, theirs)

# =================================================================================== server -> client
## UI call for one player's screen (host: local UI directly).
func ui_call(id: int, method: String, args: Array) -> void:
	if not method in UI_CALLS: return
	if id == my_id() and mode == "host": game.ui_local.net_ui(method, args); return
	if peers.has(id) and multiplayer.multiplayer_peer: _s_ui.rpc_id(id, method, args)

@rpc("authority", "call_remote", "reliable")
func _s_ui(method: String, args: Array) -> void:
	ui_calls += 1
	if method in UI_CALLS and game: game.ui_local.net_ui(method, args)

func correct(id: int, pos: Vector3, state := "") -> void:
	if not peers.has(id): return
	peers[id].tp += 1; peers[id].last_pos = pos
	if id == my_id() and mode == "host": return
	_s_correct.rpc_id(id, peers[id].tp, pos, state)

@rpc("authority", "call_remote", "reliable")
func _s_correct(tp: int, pos: Vector3, state: String) -> void:
	tp_seq = tp
	if game: game.mp_apply_correction(pos, state)

func player_state(id: int, state: String, arg := 0.0) -> void:
	if id == my_id() and mode == "host": return
	if peers.has(id): _s_pstate.rpc_id(id, state, arg)

@rpc("authority", "call_remote", "reliable")
func _s_pstate(state: String, arg: float) -> void:
	if game: game.mp_apply_pstate(state, arg)

func fx(anim: String, who: int) -> void:          # one-shot on a player's model, for everyone
	if multiplayer.multiplayer_peer and is_server(): _s_fx.rpc(who, anim)

@rpc("authority", "call_remote", "reliable")
func _s_fx(who: int, anim: String) -> void:
	if game: game.mp_apply_fx(who, anim)

func npc_fx(idx: int, anim: String) -> void:
	if multiplayer.multiplayer_peer and is_server(): _s_npc_fx.rpc(idx, anim)

@rpc("authority", "call_remote", "reliable")
func _s_npc_fx(idx: int, anim: String) -> void:
	if game: game.mp_apply_npc_fx(idx, anim)

func sound(name: String, pos: Vector3, db := 0.0) -> void:
	if multiplayer.multiplayer_peer and is_server(): _s_sound.rpc(name, pos, db)

@rpc("authority", "call_remote", "unreliable")
func _s_sound(name: String, pos: Vector3, db: float) -> void:
	Sound.play(name, pos, db)

# =================================================================================== replication loop
func _process(dt: float) -> void:
	if not live() or game == null: return
	if is_server():
		_snap_t += dt; _priv_t += dt; _world_t += dt
		if _snap_t >= 1.0 / SNAP_HZ:
			_snap_t = 0.0
			_s_snap.rpc(game.mp_snapshot())
		if _priv_t >= 0.2:
			_priv_t = 0.0
			for id in peers:
				if id != my_id() and game.players.has(id): _s_private.rpc_id(id, game.mp_private(id))
		if _world_t >= 0.5:
			_world_t = 0.0
			var w: Dictionary = GS.shared_export(); var h := hash(w)
			if h != _world_hash: _world_hash = h; _s_world.rpc(w)
	elif is_client():
		_move_t += dt
		if _move_t >= 1.0 / MOVE_HZ:
			_move_t = 0.0
			game.mp_send_move()

@rpc("authority", "call_remote", "unreliable_ordered")
func _s_snap(d: Dictionary) -> void:
	if game: game.mp_apply_snapshot(d)

@rpc("authority", "call_remote", "reliable")
func _s_private(d: Dictionary) -> void:
	if game: game.mp_apply_private(d)

@rpc("authority", "call_remote", "reliable")
func _s_world(d: Dictionary) -> void:
	GS.shared_apply(d)
