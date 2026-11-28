class_name NPC
extends CharacterBody3D
## Inmates, guards and staff: daily routines, social life, memory, fights, guard perception & pursuit.

var def: Dictionary
var id = ""
var display_name = ""
var role = "inmate"          # inmate | guard | staff
var faction = ""
var pers = {"aggr": 0.3, "soc": 0.5, "brave": 0.5, "loyal": 0.5}
var cell = ""
var job = ""
var home_block = "A"
var model: CharModel
var pop: Node                 # Population manager
var game: Node
var focus_player = null           # co-op: the player this NPC is currently reacting to

var mode = "routine"
var activity = ""
var spot = null
var path: Array = []
var path_i = 0
var dest = Vector3.ZERO
var run = false
var wait_t = 0.0
var act_t = 0.0
var think_t = 0.0
var stuck_t = 0.0
var last_pos = Vector3.ZERO
var yaw = 0.0
var hp = 100.0
var blocking = false
var dodge_t = 0.0
var attack_t = 0.0
var attack_kind = ""
var attack_hit = false
var target: Node3D = null
var down_t = 0.0
var bark_t = 0.0
var suspicion = 0.0
var last_seen = Vector3.ZERO
var lost_t = 0.0
var search_t = 0.0
var sees_player = false
var perceive_t = 0.0
var grudges = {}
var talking_to: Node = null
var flash: SpotLight3D
var asleep = false
var lod_far = false
var speech = ""
var speech_t = 0.0

func setup(d: Dictionary, population: Node, g: Node) -> NPC:
	def = d; pop = population; game = g
	id = d.id; display_name = d.name; role = d.get("role", "inmate"); faction = d.get("faction", ""); cell = d.get("cell", ""); job = d.get("job", "")
	pers.merge(d.get("pers", {}), true)
	if cell != "": home_block = cell.substr(0, 1)
	hp = d.get("hp", 100.0)
	collision_layer = 4; collision_mask = 1 | 8
	var cs = CollisionShape3D.new(); var cap = CapsuleShape3D.new(); cap.radius = 0.3; cap.height = 1.8; cs.shape = cap; cs.position.y = 0.9; add_child(cs)
	model = CharModel.new(); add_child(model); model.setup(d.model, d.get("tint", Color(1, 1, 1)))
	if role == "guard":
		flash = SpotLight3D.new(); flash.spot_range = 18; flash.spot_angle = 20; flash.light_energy = 0; flash.position = Vector3(0.2, 1.4, -0.3); flash.rotation.x = -0.15
		flash.light_volumetric_fog_energy = 1.5; model.add_child(flash)
	Combat.register(self)
	return self

func facing() -> Vector3: return -model.global_transform.basis.z.normalized()

# ================================================================ main update
func tick(dt: float, player: Node3D) -> void:
	var dp = global_position.distance_to(player.global_position)
	lod_far = dp > 70.0
	model.visible = dp < 140.0 and not (absf(global_position.y - player.global_position.y) > 4.0 and dp > 30.0)
	model.tree.active = model.visible                       # animation LOD: hidden NPCs skip pose evaluation
	model.look_target = player.global_position + Vector3.UP * 1.6 if dp < 5.0 and not asleep and mode != "down" else null
	set_physics_process(false)
	dodge_t = maxf(0, dodge_t - dt); bark_t -= dt; speech_t -= dt
	if flash: flash.light_energy = 4.0 if (GS.is_night() and mode != "activity" and not asleep) else 0.0
	match mode:
		"down": _down(dt); return
		"talk": _face_toward(talking_to.global_position if is_instance_valid(talking_to) else global_position + facing(), dt); model.play("talk" if model.talk_t >= 0 else ("guard_idle" if role == "guard" else "idle")); return
		"fight": _fight(dt); return
		"watch": _watch(dt); return
		"frozen": model.play("idle"); return
	if role == "guard" and not asleep: _perceive(dt, player, dp)
	match mode:
		"chase": _chase(dt, player)
		"investigate", "search": _investigate(dt)
		"flee": _move_path(dt, true)
		_: _routine(dt, dp)

# ================================================================ routine
func _routine(dt: float, dp: float) -> void:
	think_t -= dt
	if path.size() > 0:
		if _move_path(dt, run): _arrive()
		return
	if activity != "" and spot != null:
		act_t -= dt
		_hold_spot(dt)
		if act_t <= 0 or think_t <= -30: _choose()
	else:
		model.play("guard_idle" if role == "guard" else "idle")
		if think_t <= 0: _choose()
	if role == "inmate" and dp < 5.0 and bark_t <= 0 and not asleep and GS.mode == "play": _bark_at_player()

func _choose() -> void:
	think_t = randf_range(4, 9)
	var a: Dictionary = pop.choose_activity(self)
	_release()
	activity = a.get("act", "idle"); act_t = a.get("dur", 30.0)
	spot = a.get("spot", null)
	if spot != null: spot.taken = self
	var to: Vector3 = spot.p if spot != null else a.get("pos", global_position)
	go(to, a.get("run", false))

func go(to: Vector3, running := false) -> void:
	dest = to; run = running
	path = pop.nav.path(global_position, to); path_i = 0; stuck_t = 0.0
	asleep = false

func _arrive() -> void:
	path = []
	if spot != null:
		global_position = spot.p if global_position.distance_to(spot.p) < 1.2 else global_position
		yaw = spot.rot
	model.rotation.y = yaw

func _release() -> void:
	if spot != null and spot.taken == self: spot.taken = null
	spot = null

func _hold_spot(dt: float) -> void:
	model.rotation.y = lerp_angle(model.rotation.y, yaw, minf(1.0, dt * 6))
	asleep = false
	match activity:
		"sleep":
			asleep = true; model.play("sleep")
		"eat": model.play("sit_eat")
		"sit": model.play("sit")
		"work": model.play("work")
		"bench": model.play("bench")
		"pushup": model.play("pushup")
		"bag": model.play("bag")
		"hoop": model.play("idle")
		"shower": model.play("shower")
		"lean": model.play("lean")
		"watch": model.play("idle")
		"preach": model.play("talk")
		"post": model.play("guard_idle")
		"nap":
			asleep = true; model.play("sit")
		"cell": model.play("idle")
		"chat": model.play("talk" if model.talk_t >= 0 else "idle")
		"radio": model.play("radio")
		_: model.play("idle")

## Follow the current path. Returns true on arrival.
func _move_path(dt: float, running: bool) -> bool:
	if path_i >= path.size(): return true
	var wp: Dictionary = path[path_i]
	var to: Vector3 = wp.p
	# doors on the way
	var d: Door = wp.get("door")
	if d != null and not d.is_open and global_position.distance_to(to) < 2.6:
		if pop.can_open(self, d): d.set_open(true); wait_t = 0.6
		else:
			path = []; act_t = 0; think_t = 2.0; return false
	if wait_t > 0: wait_t -= dt; model.play("idle"); return false
	var flat = Vector3(to.x - global_position.x, 0, to.z - global_position.z)
	var dist = flat.length()
	var spd = (4.8 if running else (1.35 if role == "inmate" else 1.5)) * def.get("speed", 1.0)
	if dist < 0.35 or (dist < 0.8 and path_i < path.size() - 1):
		path_i += 1
		return path_i >= path.size()
	var dirv = flat / dist
	yaw = atan2(-dirv.x, -dirv.z)
	model.rotation.y = lerp_angle(model.rotation.y, yaw, minf(1.0, dt * 8))
	if lod_far:
		global_position += dirv * minf(spd * dt, dist); global_position.y = lerpf(global_position.y, to.y, minf(1.0, dt * 3))
	else:
		var sep = pop.separation(self)
		velocity = (dirv + sep * 0.6).normalized() * spd
		velocity.y = -6.0 if not is_on_floor() else -0.5
		var before = global_position
		move_and_slide()
		if absf(to.y - global_position.y) > 0.6 and global_position.distance_to(before) < spd * dt * 0.3: global_position.y = move_toward(global_position.y, to.y, dt * 2.0)
		if global_position.distance_to(last_pos) < 0.02: stuck_t += dt
		else: stuck_t = 0.0
		last_pos = global_position
		if stuck_t > 1.5:
			stuck_t = 0.0; global_position = Vector3(to.x, to.y + 0.05, to.z) if dist < 3.0 else global_position + dirv * 0.6 + Vector3(0, 0.3, 0)
	model.move("run" if running else "walk", spd, 0.2)
	return false

func _face_toward(p: Vector3, dt: float) -> void:
	var v = p - global_position
	if Vector2(v.x, v.z).length() > 0.05: yaw = atan2(-v.x, -v.z)
	model.rotation.y = lerp_angle(model.rotation.y, yaw, minf(1.0, dt * 6))

# ================================================================ social
func say(text: String, dur := 3.5) -> void:
	speech = text; speech_t = dur; model.say(text)
	Sound.play("talk", global_position + Vector3(0, 1.6, 0), -10.0, def.get("pitch", 1.0), 2.5, "Voice")
	game.bubble(self, text, dur)

func _bark_at_player() -> void:
	bark_t = randf_range(18, 40)
	var line: String = pop.story.bark(self)
	if line != "": say(line, 3.0)

# ================================================================ combat
func take_hit(dmg: float, attacker: Node, kind: String) -> void:
	if mode == "down": return
	hp -= dmg
	if kind != "blocked": model.shot("hit"); Sound.play("grunt", global_position + Vector3(0, 1.6, 0), -6.0, def.get("pitch", 1.0))
	if attacker != null and attacker != self:
		grudges[attacker] = grudges.get(attacker, 0.0) + dmg
		if attacker is Player:
			GS.add_opinion(id, -dmg * 1.5); GS.remember(id, "hit_by_player")
	if hp <= 0:
		mode = "down"; down_t = randf_range(18, 28); model.oneshot = ""; model.shot("knockdown"); _release(); path = []
		pop.on_down(self, attacker)
		return
	if mode != "fight" and attacker != null and attacker != self:
		if role == "inmate" and pers.brave < 0.25 and hp < 60: _flee_from(attacker)
		else: start_fight(attacker)

func start_fight(t: Node3D) -> void:
	if mode == "down": return
	target = t; mode = "fight"; _release(); path = []; attack_t = randf_range(0.3, 0.8)
	pop.on_fight_started(self, t)

func _flee_from(t: Node3D) -> void:
	mode = "flee"; var away = (global_position - t.global_position).normalized()
	go(pop.nav.random_near(global_position + away * 15.0, 6.0), true)
	get_tree().create_timer(6.0).timeout.connect(func(): if mode == "flee": mode = "routine"; think_t = 0)

func _fight(dt: float) -> void:
	if not is_instance_valid(target) or target.hp <= 0 or (target is NPC and target.mode == "down"):
		mode = "routine"; target = null; think_t = 1.0; model.play("idle"); return
	var to = target.global_position - global_position; to.y = 0
	var d = to.length()
	_face_toward(target.global_position, dt * 2.0)
	blocking = false
	if d > 1.15:
		velocity = to.normalized() * (3.6 if d > 3 else 1.6); velocity.y = -1.0; move_and_slide()
		model.move("run" if d > 3 else "walk", 3.6 if d > 3 else 1.6, 0.15)
	else:
		model.play("fight_idle", 0.15)
		# defend against incoming attacks
		var incoming: bool = target.get("attack_t") != null and target.attack_t > 0.05
		if incoming and randf() < 0.04 + def.get("skill", 0.4) * 0.05: blocking = true; model.play("block", 0.08)
	attack_t -= dt
	if attack_t <= 0 and d < 1.5 and not blocking:
		var kinds = ["jab", "cross", "hook"] if role != "guard" else ["baton", "jab"]
		attack_kind = kinds[randi() % kinds.size()]
		var mv: Dictionary = Combat.MOVES[attack_kind]
		model.shot(mv.anim, 1.1); attack_hit = false
		attack_t = mv.dur + randf_range(0.6, 1.4) * (1.4 - def.get("skill", 0.4))
		get_tree().create_timer(mv.impact).timeout.connect(func(): if mode == "fight" and is_instance_valid(self): Combat.resolve(self, attack_kind, def.get("power", 0.0)))
		game.emit_noise(global_position, 18.0, "fight")

func _down(dt: float) -> void:
	model.play("down"); down_t -= dt
	if down_t <= 0:
		mode = "routine"; hp = 55.0; model.oneshot = ""; model.shot("getup"); think_t = 2.0; activity = ""

func _watch(dt: float) -> void:
	if not is_instance_valid(target): mode = "routine"; think_t = 0; return
	_face_toward(target.global_position, dt)
	model.play("idle")
	act_t -= dt
	if act_t <= 0: mode = "routine"; think_t = 0
	if randf() < dt * 0.3: Sound.play("shout", global_position + Vector3(0, 1.7, 0), -8.0, def.get("pitch", 1.0))

# ================================================================ guard perception
func _perceive(dt: float, player: Node3D, dp: float) -> void:
	perceive_t -= dt
	if perceive_t > 0: return
	perceive_t = 0.15
	var step = 0.15
	sees_player = false
	if dp > 40.0 or GS.mode != "play": suspicion = maxf(0, suspicion - step * 0.1); return
	var night = GS.is_night()
	var rng = 26.0 if not night else (11.0 if flash == null or flash.light_energy <= 0 else 17.0)
	if GS.blackout(): rng *= 0.6
	if player.crouching: rng *= 0.6
	if player.flashlight.light_energy > 0: rng = maxf(rng, 30.0)
	var to: Vector3 = player.global_position - global_position
	var ang = facing().angle_to(Vector3(to.x, 0, to.z).normalized()) if to.length() > 0.1 else 0.0
	if dp < rng and (ang < 1.0 or dp < 2.2):
		var eye = global_position + Vector3(0, 1.65, 0)
		var q = PhysicsRayQueryParameters3D.create(eye, player.global_position + Vector3(0, 1.1 if not player.crouching else 0.7, 0), 1, [get_rid()])
		var hit = get_world_3d().direct_space_state.intersect_ray(q)
		sees_player = hit.is_empty() or (hit.collider != null and hit.collider.has_meta("door") and hit.collider.get_meta("door").kind != "swing")
	var ill: Dictionary = game.player_illegality(self)
	if sees_player:
		last_seen = player.global_position; lost_t = 0.0
		var closeness = 1.6 - dp / rng
		if ill.level > 0:
			suspicion += step * ill.level * closeness * (1.6 if def.get("sharp", false) else 1.0) * (1.4 if GS.heat > 50 else 1.0)
		else:
			suspicion = maxf(0.0, suspicion - step * 0.15)
	else:
		suspicion = maxf(0.0, suspicion - step * (0.05 if mode == "chase" else 0.08))
		lost_t += step
	if mode == "chase":
		if lost_t > 6.0: mode = "search"; search_t = 25.0; go(last_seen, true); game.on_guard_lost(self)
		return
	if suspicion >= 1.0 and ill.level > 0:
		alert(player, ill.get("reason", ""))
	elif suspicion >= 0.55 and mode == "routine" and sees_player:
		mode = "investigate"; search_t = 8.0; go(last_seen, false); _release()
		say(pop.story.guard_line("suspicious"), 2.5)

func alert(player: Node3D, reason: String) -> void:
	if mode == "chase": return
	mode = "chase"; suspicion = 1.0; _release(); path = []
	Sound.play("whistle", global_position + Vector3(0, 1.7, 0), 0.0)
	say(pop.story.guard_line("chase"), 2.5)
	game.on_guard_alert(self, reason)

func _chase(dt: float, player: Node3D) -> void:
	think_t -= dt
	if think_t <= 0 or path.is_empty():
		think_t = 0.6; go(player.global_position if sees_player or lost_t < 2.0 else last_seen, true)
	var dpl = global_position.distance_to(player.global_position)
	if dpl < 1.4 and sees_player:
		game.on_caught(self); mode = "routine"; suspicion = 0.3; path = []; return
	if _move_path(dt, true): path = []

func _investigate(dt: float) -> void:
	search_t -= dt
	if path.size() > 0:
		if _move_path(dt, mode == "search"): path = []; wait_t = randf_range(1.5, 3.0)
		return
	model.play("guard_idle")
	wait_t -= dt
	if wait_t <= 0:
		if search_t <= 0 or mode == "investigate":
			mode = "routine"; think_t = 0; suspicion = minf(suspicion, 0.4)
		else: go(pop.nav.random_near(last_seen, 10.0), false); wait_t = 2.0

func hear(pos: Vector3, kind: String) -> void:
	if role != "guard" or asleep or mode in ["chase", "fight", "down", "talk"]: return
	last_seen = pos
	if kind == "fight" or kind == "alarm": mode = "search"; search_t = 20.0; go(pos, true); _release()
	elif mode == "routine": mode = "investigate"; search_t = 6.0; go(pos, false); _release()
