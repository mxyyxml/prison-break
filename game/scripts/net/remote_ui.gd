class_name RemoteUI
extends RefCounted
## Stands in for `game.ui` while the server runs game logic in a remote player's context: every call that would
## touch the host's screen is forwarded to that player's client instead. Timed actions (progress bars, fades) run
## on the server, so the client cannot shorten them, and the callback only fires if the player is still in place.

var pid: int
var game: Node
var dialogue_npc = null          # NPC this player is talking to (server-side dialogue session)
var dlg_tree: Dictionary = {}
var dlg_node := ""
var trade_npc = null
var panel := ""

func _init(p: int, g: Node) -> void: pid = p; game = g

func _send(m: String, args: Array) -> void: Net.ui_call(pid, m, args)

func notify(t: String, kind := "info") -> void: _send("notify", [t, kind])
func toast(t: String) -> void: _send("toast", [t])
func location(n: String, access: String) -> void: _send("location", [n, access])
func pa(t: String) -> void: _send("pa", [t])
func mission_banner(h: String, t: String) -> void: _send("mission_banner", [h, t])
func document(title: String, text: String) -> void: _send("document", [title, text])
func hit_flash() -> void: _send("hit_flash", [])
func cinematic_text(t: String, dur: float) -> void: _send("cinematic_text", [t, dur])
func fade(to_black: bool, t: float) -> void: _send("fade", [to_black, t])
func ending(title: String, text: String, kind: String) -> void: _send("ending", [title, text, kind])
func bubble(n, text: String, dur: float) -> void: game.bubble(n, text, dur)
func pause(_on: bool) -> void: pass
func main_menu(_on: bool) -> void: pass
func close_panel() -> void: panel = ""; _send("close_panel", [])

func open_panel(kind: String) -> void:
	if not kind in ["inventory", "stash"]: return
	panel = kind; GS.mode = "panel"
	_send("open_panel", [kind])

## Server-timed action. The player is frozen on their client for the duration.
func progress(text: String, dur: float, cb: Callable) -> void:
	var pl = game.player
	var at: Vector3 = pl.global_position
	pl.state = "frozen"; Net.player_state(pid, "frozen"); Net.fx("work", pid)
	_send("progress_show", [text, dur])
	game.get_tree().create_timer(dur).timeout.connect(func():
		if not game.players.has(pid) or not is_instance_valid(pl): return
		game.with_peer(pid, func():
			pl.state = "normal"; Net.player_state(pid, "normal")
			if pl.global_position.distance_to(at) < 1.5: cb.call()))

func fade_skip(cb: Callable) -> void:
	_send("fade", [true, 0.4])
	game.get_tree().create_timer(0.45).timeout.connect(func():
		if not game.players.has(pid): return
		game.with_peer(pid, cb)
		_send("fade", [false, 0.5]))

# ---------------------------------------------------------------- dialogue: the tree lives here, the client only sees text + choices
func dialogue_open(n, tree: Dictionary) -> void:
	dialogue_npc = n; dlg_tree = tree
	show_node(tree.start)

func show_node(id: String) -> void:
	if id == "" or not dlg_tree.nodes.has(id): game.close_dialogue(); return
	dlg_node = id
	var node: Dictionary = dlg_tree.nodes[id]
	dialogue_npc.model.say(node.t)
	var labels := []
	for ch in visible_choices(): labels.append(ch[0])
	_send("dialogue_view", [game.pop.npcs.find(dialogue_npc), dialogue_npc.display_name, node.t, labels])

func visible_choices() -> Array:
	if not dlg_tree.nodes.has(dlg_node): return []
	return dlg_tree.nodes[dlg_node].ch.filter(func(ch): return game.story.cond(ch[2]))

## Validated choice from the client: index into the choices the server itself offered.
func choose(i: int) -> void:
	if dialogue_npc == null or not is_instance_valid(dialogue_npc): return
	if dialogue_npc.global_position.distance_to(game.player.global_position) > 4.0: game.close_dialogue(); return
	var chs := visible_choices()
	if chs.is_empty(): game.close_dialogue(); return
	if i < 0 or i >= chs.size(): return
	var ch: Array = chs[i]
	game.story.effect(ch[3], dialogue_npc)
	if GS.mode == "dialogue" and dialogue_npc != null: show_node(ch[1])

func dialogue_close() -> void:
	dialogue_npc = null; dlg_tree = {}; dlg_node = ""
	_send("dialogue_end", [])

# ---------------------------------------------------------------- trading
func trade_open(n) -> void:
	dialogue_close(); trade_npc = n; GS.mode = "trade"
	var goods: Dictionary = game.ui_local.goods_for(n)
	_send("trade_view", [game.pop.npcs.find(n), n.display_name, goods, game.ui_local.trade_mult(n)])
