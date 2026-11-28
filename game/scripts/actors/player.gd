class_name Player
extends CharacterBody3D
## Malik Carter: third-person movement, stealth, traversal (vault, mantle, ladders, swim), melee, survival stats.

const WALK := 2.4
const RUN := 6.2
const CROUCH := 1.35
const JUMP_V := 5.6
const STEP := 0.45

var game: Node
var model: CharModel
var yaw_node: Node3D
var pitch_node: Node3D
var arm: SpringArm3D
var cam: Camera3D
var flashlight: SpotLight3D
var col: CollisionShape3D
var capsule: CapsuleShape3D

var yaw = 0.0
var pitch = -0.15
var facing_yaw = 0.0
var crouching = false
var sprinting = false
var first_person = false
var state = "normal"        # normal | climb | traverse | down | frozen | swim | sleep
var ladder: Dictionary = {}
var trav_from = Vector3.ZERO
var trav_to = Vector3.ZERO
var trav_mid = Vector3.ZERO
var trav_t = 0.0
var trav_dur = 0.6
var hp = 100.0
var blocking = false
var dodge_t = 0.0
var attack_t = 0.0
var attack_kind = ""
var attack_hit = false
var combo = 0
var noise_t = 0.0
var step_t = 0.0
var air_t = 0.0
var fall_start = 0.0
var shake = 0.0
var down_t = 0.0
var last_attacker: Node = null
var focus = null              # current interaction target {kind, ...}
var visibility = 0.0         # 0..1 how exposed the player is (for the HUD eye)
var in_water = false
var input_enabled = true
# co-op
var char_id := "malik"
var peer_id := 1
var is_local := true           # false: another player's body (server: client-driven; client: interpolated puppet)
var mp_zone: Dictionary = {}
var mp_zone_name := ""
var net_pos := Vector3.ZERO
var net_face := 0.0
var net_anim := "idle"
var net_speed := 1.0
var net_upper := ""
var net_wearing := ""

func _ready() -> void:
	collision_layer = 2; collision_mask = 1 | 8
	floor_max_angle = deg_to_rad(50); floor_snap_length = 0.35; safe_margin = 0.02
	capsule = CapsuleShape3D.new(); capsule.radius = 0.32; capsule.height = 1.8
	col = CollisionShape3D.new(); col.shape = capsule; col.position.y = 0.9; add_child(col)
	model = CharModel.new(); add_child(model); model.setup(char_id)
	yaw_node = Node3D.new(); yaw_node.top_level = true; add_child(yaw_node)
	pitch_node = Node3D.new(); yaw_node.add_child(pitch_node)
	arm = SpringArm3D.new(); arm.spring_length = 2.5; arm.collision_mask = 1; arm.margin = 0.15; var sph = SphereShape3D.new(); sph.radius = 0.2; arm.shape = sph
	pitch_node.add_child(arm)
	cam = Camera3D.new(); cam.fov = float(Settings.v.fov); cam.near = 0.05; cam.far = 650; arm.add_child(cam); cam.current = is_local
	flashlight = SpotLight3D.new(); flashlight.spot_range = 22; flashlight.spot_angle = 24; flashlight.light_energy = 0.0; flashlight.shadow_enabled = true
	flashlight.light_volumetric_fog_energy = 2.0; flashlight.position = Vector3(0.15, 1.45, -0.25); model.add_child(flashlight); flashlight.rotation.x = -0.12
	Combat.register(self)
	Settings.changed.connect(func(): cam.fov = float(Settings.v.fov))
	if is_local: GS.inventory_changed.connect(_update_outfit)
	else: set_physics_process(false)

## Swap the body (co-op character choice) without rebuilding the controller.
func set_character(id: String) -> void:
	if id == char_id and model: return
	char_id = id
	var old := model
	model = CharModel.new(); add_child(model); model.setup(char_id); model.rotation.y = facing_yaw
	if old:
		flashlight.reparent(model, false); old.queue_free()

## Server-side upkeep for a remote player (runs inside that player's context).
func server_tick(dt: float) -> void:
	dodge_t = maxf(0.0, dodge_t - dt)
	if state == "down":
		down_t -= dt
		if down_t <= 0: state = "normal"; model.shot("getup"); Net.player_state(peer_id, "normal"); Net.fx("getup", peer_id)
		return
	if attack_t > 0:
		attack_t -= dt; _attack_tick()
	_stats(dt)
	hp = GS.health

func facing() -> Vector3: return -model.global_transform.basis.z.normalized() if model else Vector3.FORWARD

func _unhandled_input(e: InputEvent) -> void:
	if not is_local: return
	if not input_enabled or GS.mode != "play": return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var s = 0.0025 * float(Settings.v.sens)
		yaw -= e.relative.x * s; pitch += (e.relative.y if Settings.v.invert_y else -e.relative.y) * s
		pitch = clampf(pitch, -1.25, 0.9)
	elif e.is_action_pressed("camera_toggle"):
		first_person = not first_person
	elif e.is_action_pressed("flashlight") and GS.has("flashlight"):
		flashlight.light_energy = 0.0 if flashlight.light_energy > 0 else 6.0; Sound.play("ui_click")
		if Net.is_client(): Net.send_action("flashlight", "1" if flashlight.light_energy > 0 else "0")

func _physics_process(dt: float) -> void:
	if GS.mode == "menu": return
	var playing = GS.mode == "play" and input_enabled
	_camera(dt)
	dodge_t = maxf(0.0, dodge_t - dt)
	match state:
		"climb": _climb(dt, playing); return
		"traverse": _traverse(dt); return
		"down":
			down_t -= dt; model.play("down"); velocity = Vector3.ZERO
			if down_t <= 0: state = "normal"; model.shot("getup")
			return
		"frozen", "sleep":
			velocity.x = 0; velocity.z = 0; velocity.y -= 18 * dt; move_and_slide(); return
	var inp = Vector2.ZERO
	if playing: inp = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var cam_basis = Basis(Vector3.UP, yaw)
	var dir = cam_basis * Vector3(inp.x, 0, inp.y)
	if dir.length() > 1: dir = dir.normalized()
	# stance
	if playing and Input.is_action_just_pressed("crouch"): crouching = not crouching
	if crouching and not _can_stand() and not Input.is_action_pressed("crouch"): pass
	sprinting = playing and Input.is_action_pressed("sprint") and inp.length() > 0.3 and GS.stamina > 3 and not crouching and not blocking
	if sprinting: crouching = false
	capsule.height = lerpf(capsule.height, 1.15 if crouching else 1.8, dt * 10); col.position.y = capsule.height / 2.0
	var injured: bool = GS.injuries.has("sprain")
	var speed = (CROUCH if crouching else RUN if sprinting else WALK) * (0.65 if injured else 1.0) * (0.75 if GS.energy < 15 else 1.0)
	if blocking: speed *= 0.4
	if attack_t > 0: speed *= 0.25
	in_water = global_position.y < PrisonWorld.WATER_Y - 0.9 and absf(global_position.z - PrisonWorld.RIVER_Z) < 23
	if in_water: speed = 1.6
	# horizontal motion with acceleration
	var hv = Vector3(velocity.x, 0, velocity.z)
	var target = dir * speed
	hv = hv.move_toward(target, (22.0 if is_on_floor() else 5.0) * dt)
	velocity.x = hv.x; velocity.z = hv.z
	# gravity / jump / swim
	if in_water:
		velocity.y = move_toward(velocity.y, (PrisonWorld.WATER_Y - 1.25 - global_position.y) * 3.0, 20 * dt)
	elif not is_on_floor(): velocity.y -= 18.0 * dt; air_t += dt
	else:
		if air_t > 0.0: _landed()
		air_t = 0.0; fall_start = global_position.y
	if playing and Input.is_action_just_pressed("jump") and is_on_floor():
		if not _try_traverse(): velocity.y = JUMP_V; model.shot("jump"); GS.stamina -= 6
	# facing
	var face_dir = dir
	if blocking or attack_t > 0: face_dir = cam_basis * Vector3.FORWARD
	if face_dir.length() > 0.1:
		facing_yaw = lerp_angle(facing_yaw, atan2(-face_dir.x, -face_dir.z), minf(1.0, dt * 12.0))
	model.rotation.y = facing_yaw
	_step_up(dt)
	move_and_slide()
	# combat input
	blocking = playing and Input.is_action_pressed("block") and attack_t <= 0 and GS.stamina > 2
	if playing:
		if Input.is_action_just_pressed("attack") and attack_t <= 0 and not blocking and GS.stamina > 5: _attack(["jab", "cross", "hook"][combo % 3]); combo += 1
		elif Input.is_action_just_pressed("heavy") and attack_t <= 0 and GS.stamina > 15: _attack("uppercut")
		if Input.is_action_just_pressed("dodge") and dodge_t <= 0 and GS.stamina > 12:
			if Net.is_client(): Net.send_action("dodge")
			dodge_t = 0.4; GS.stamina -= 12; model.shot("dodge", 1.3); var dd = dir if dir.length() > 0.1 else -facing(); velocity += dd.normalized() * 7.0; Sound.play("whoosh", global_position + Vector3.UP)
		if Input.is_action_just_pressed("use_item"): game.quick_heal()
	if attack_t > 0:
		attack_t -= dt
		if not Net.is_client(): _attack_tick()          # in co-op the server resolves a client's hits
		if attack_t <= 0 and combo > 0: get_tree().create_timer(0.6).timeout.connect(func(): if attack_t <= 0: combo = 0)
	_animate(dir, speed)
	_footsteps(dt, hv.length())
	_stats(dt)
	if playing: _find_focus()
	GS.player_pos = global_position; GS.player_yaw = yaw

## Impact frame of the current attack.
func _attack_tick() -> void:
	var mv: Dictionary = Combat.MOVES[attack_kind]
	if not attack_hit and mv.dur - attack_t >= mv.impact:
		attack_hit = true
		var bonus = 0.0
		if GS.equipped != "" and GS.ITEMS[GS.equipped].has("weapon"): bonus = GS.ITEMS[GS.equipped].weapon
		var tgt = Combat.resolve(self, attack_kind, bonus + GS.rep.get("respect", 0) * 0.02)
		game.on_player_attack(tgt, attack_kind)

func _attack(kind: String) -> void:
	if Net.is_client() and is_local: Net.send_attack(kind)
	var mv: Dictionary = Combat.MOVES[kind]
	attack_kind = kind; attack_t = mv.dur; attack_hit = false; GS.stamina -= mv.stam
	model.shot(mv.anim, 1.15); Sound.play("whoosh", global_position + Vector3.UP * 1.4, -8.0)
	game.emit_noise(global_position, 10.0, "fight")

func take_hit(dmg: float, attacker: Node, kind: String) -> void:
	if Net.is_client(): return                              # damage is decided by the server
	if game.mp() and game._cur_pid() != peer_id: game.with_peer(peer_id, take_hit.bind(dmg, attacker, kind)); return
	if state == "down": return
	if game.mp() and kind != "blocked": Net.fx("hit", peer_id)
	var block = kind == "blocked"
	GS.health -= dmg * (0.6 if GS.injuries.has("painkillers") else 1.0)
	GS.stamina -= dmg * (1.5 if block else 0.5)
	last_attacker = attacker; shake = 0.35 if not block else 0.12
	if not block:
		model.shot("hit"); Sound.play("grunt", global_position + Vector3.UP * 1.6, -4.0, 0.9)
		if dmg >= 12 and randf() < 0.2: GS.injuries["ribs"] = 1
		if dmg >= 10 and randf() < 0.12: GS.injuries["sprain"] = 1
		if kind in ["baton", "knife", "shiv"] or (dmg > 14 and randf() < 0.15): GS.injuries["bleeding"] = 1
	game.on_player_hit(attacker, dmg, kind)
	if GS.health <= 0: knock_out()

func knock_out() -> void:
	state = "down"; down_t = 6.0; model.oneshot = ""; model.shot("knockdown"); Sound.play("heavy_hit", global_position)
	if game.mp(): Net.player_state(peer_id, "down", down_t); Net.fx("knockdown", peer_id)
	game.on_player_down(last_attacker)

func _landed() -> void:
	var drop = fall_start - global_position.y
	if drop > 2.2: model.shot("land"); Sound.play("land", global_position)
	if drop > 4.5 and not Net.is_client():
		var dmg = (drop - 4.5) * 12.0; GS.health -= dmg; shake = 0.5
		if drop > 6: GS.injuries["sprain"] = 1
		GS.notify.emit("You landed badly.", "bad")
		if GS.health <= 0: knock_out()
	game.emit_noise(global_position, 6.0 if drop > 2 else 0.0, "land")

func _step_up(dt: float) -> void:
	if not is_on_floor(): return
	var motion = Vector3(velocity.x, 0, velocity.z) * dt
	if motion.length() < 0.001: return
	if not test_move(global_transform, motion): return
	var up = global_transform.translated(Vector3(0, STEP, 0))
	if test_move(global_transform, Vector3(0, STEP, 0)) or test_move(up, motion * 2.0): return
	var res = KinematicCollision3D.new()
	var probe = up.translated(motion * 2.0)
	if test_move(probe, Vector3(0, -STEP - 0.05, 0), res):
		var climb = STEP - res.get_travel().length()
		if climb > 0.02 and res.get_normal().y > 0.7: global_position.y += climb + 0.01

func _can_stand() -> bool:
	return not test_move(global_transform, Vector3(0, 0.7, 0))

func _ray(from: Vector3, to: Vector3, mask := 1 | 8) -> Dictionary:
	var q = PhysicsRayQueryParameters3D.create(from, to, mask, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q)

## Vault low obstacles, mantle onto ledges up to 2.6 m.
func _try_traverse() -> bool:
	var f = facing(); var p = global_position
	var knee = _ray(p + Vector3(0, 0.45, 0), p + Vector3(0, 0.45, 0) + f * 1.0)
	var chest = _ray(p + Vector3(0, 1.4, 0), p + Vector3(0, 1.4, 0) + f * 1.0)
	if knee.is_empty() and chest.is_empty(): return false
	var hitp: Vector3 = (knee if not knee.is_empty() else chest).position
	var dist = Vector2(hitp.x - p.x, hitp.z - p.z).length()
	var top = _ray(Vector3(hitp.x, p.y + 2.9, hitp.z) + f * 0.25, Vector3(hitp.x, p.y + 0.2, hitp.z) + f * 0.25)
	if top.is_empty(): return false
	var h: float = top.position.y - p.y
	if h < 0.3 or h > 2.65: return false
	var over = Vector3(top.position.x, top.position.y + 0.05, top.position.z)
	var stand_xf = Transform3D(Basis(), over + f * 0.35)
	if test_move(stand_xf, Vector3(0, 0.01, 0)): return false
	if h <= 1.3:
		# vault if there is floor beyond within 1.8 m and the obstacle is thin, otherwise step up onto it
		var beyond = over + f * 1.4
		var land = _ray(beyond + Vector3(0, 0.5, 0), beyond + Vector3(0, -3.0, 0))
		var thin = _ray(over + f * 0.9 + Vector3(0, -0.1, 0), over + f * 0.9 + Vector3(0, -0.5, 0)).is_empty()
		if thin and not land.is_empty() and not test_move(Transform3D(Basis(), land.position + Vector3(0, 0.05, 0)), Vector3(0, 0.01, 0)):
			_begin_traverse(land.position + Vector3(0, 0.02, 0), over + Vector3(0, 0.25, 0), 0.55, "vault"); GS.stamina -= 8; return true
		_begin_traverse(over + f * 0.35, over + Vector3(0, 0.2, 0) - f * 0.1, 0.45, "vault"); GS.stamina -= 6; return true
	if GS.stamina < 15 or GS.injuries.has("ribs") and h > 2.0: GS.notify.emit("Too exhausted to climb.", "bad"); return false
	_begin_traverse(over + f * 0.4, Vector3(p.x, over.y + 0.1, p.z) + f * (dist - 0.2), 1.0, "mantle"); GS.stamina -= 15
	game.emit_noise(p, 4.0, "climb"); game.flag_climb()
	return true

func _begin_traverse(to: Vector3, mid: Vector3, dur: float, anim: String) -> void:
	state = "traverse"; trav_from = global_position; trav_to = to; trav_mid = mid; trav_t = 0.0; trav_dur = dur
	model.shot(anim, 0.75 / dur if anim == "mantle" else 1.0); velocity = Vector3.ZERO

func _traverse(dt: float) -> void:
	trav_t += dt / trav_dur
	var t = minf(trav_t, 1.0)
	var a = trav_from.lerp(trav_mid, t); var c = trav_mid.lerp(trav_to, t)
	global_position = a.lerp(c, t)
	if trav_t >= 1.0: state = "normal"; velocity = Vector3.ZERO; fall_start = global_position.y

# ---------------------------------------------------------------- ladders & drainpipes
func start_climb(l: Dictionary, from_top := false) -> void:
	ladder = l; state = "climb"; velocity = Vector3.ZERO
	var fdir = Vector3(sin(l.facing), 0, cos(l.facing))      # direction the climber faces (towards the wall)
	var p: Vector3 = l.p - fdir * 0.42
	global_position = Vector3(p.x, l.y1 - 1.7 if from_top else maxf(global_position.y, l.y0), p.z)
	facing_yaw = atan2(-fdir.x, -fdir.z) + PI; model.rotation.y = atan2(fdir.x, fdir.z) + PI
	model.play("climb")

func _climb(dt: float, playing: bool) -> void:
	var v = 0.0
	if playing: v = -Input.get_axis("move_back", "move_forward") * -1.0
	if playing and Input.is_action_just_pressed("crouch"):
		v = 0; state = "normal"
		if Net.is_client(): Net.send_action("climb_off")
		return
	global_position.y += v * 1.8 * dt
	model.play("climb", 0.15, absf(v) + 0.05)
	if absf(v) > 0.1: step_t -= dt
	if step_t <= 0 and absf(v) > 0.1: step_t = 0.45; Sound.play("step_metal", global_position + Vector3.UP, -10.0)
	var fdir = Vector3(sin(ladder.facing), 0, cos(ladder.facing))
	if global_position.y >= ladder.y1 - 0.15:
		# climb off at the top: find floor ahead
		for d in [0.9, 1.3, 1.8, 0.4]:
			var probe: Vector3 = Vector3(ladder.p.x, ladder.y1 + 1.2, ladder.p.z) + fdir * d
			var hit = _ray(probe, probe + Vector3(0, -2.0, 0))
			if not hit.is_empty() and not test_move(Transform3D(Basis(), hit.position + Vector3(0, 0.05, 0)), Vector3(0, 0.01, 0)):
				_begin_traverse(hit.position + Vector3(0, 0.03, 0), Vector3(global_position.x, hit.position.y + 0.6, global_position.z) + fdir * 0.2, 0.7, "mantle"); return
		global_position.y = ladder.y1 - 0.15
	if global_position.y <= ladder.y0 + 0.02 and v < 0: global_position.y = ladder.y0; state = "normal"

# ---------------------------------------------------------------- camera, animation, sound, stats
func _camera(dt: float) -> void:
	if GS.mode == "play" and input_enabled:
		var look = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down") * 0.0
		var rx = Input.get_joy_axis(0, JOY_AXIS_RIGHT_X); var ry = Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
		if absf(rx) > 0.15: yaw -= rx * dt * 2.6 * float(Settings.v.pad_sens)
		if absf(ry) > 0.15: pitch = clampf(pitch - ry * dt * 1.8 * float(Settings.v.pad_sens) * (-1.0 if Settings.v.invert_y else 1.0), -1.25, 0.9)
	var head_h = 1.0 if crouching else 1.6
	if state == "down": head_h = 0.6
	yaw_node.global_position = yaw_node.global_position.lerp(global_position + Vector3(0, head_h, 0), minf(1.0, dt * 14.0))
	yaw_node.rotation.y = yaw; pitch_node.rotation.x = pitch
	var fp = first_person and state == "normal"
	arm.spring_length = lerpf(arm.spring_length, 0.0 if fp else (1.8 if crouching else (3.2 if sprinting else 2.5)), dt * 6)
	arm.position = Vector3(0.0 if fp else 0.45, 0.05 if fp else 0.15, 0)
	model.visible = not (fp and arm.spring_length < 0.4)
	cam.fov = lerpf(cam.fov, float(Settings.v.fov) + (6.0 if sprinting else 0.0), dt * 4)
	shake = maxf(0.0, shake - dt)
	if Settings.v.shake and shake > 0: cam.h_offset = randf_range(-1, 1) * shake * 0.1; cam.v_offset = randf_range(-1, 1) * shake * 0.1
	else: cam.h_offset = 0; cam.v_offset = 0

func _animate(dir: Vector3, speed: float) -> void:
	var hs = Vector2(velocity.x, velocity.z).length()
	model.set_upper("block" if blocking and hs > 0.15 else "")
	if in_water: model.move("swim", hs, 0.3) if hs > 0.2 else model.play("swim", 0.3, 0.4); return
	if not is_on_floor() and air_t > 0.25: model.play("fall", 0.25); return
	# body-relative direction: facing the camera while blocking/attacking gives backpedal and sidesteps
	var local: Vector3 = model.global_transform.basis.inverse() * Vector3(velocity.x, 0, velocity.z)
	var backwards := local.z > 0.15 and absf(local.z) > absf(local.x)
	var sideways := absf(local.x) > 0.15 and absf(local.x) > absf(local.z)
	if crouching:
		if hs < 0.2: model.play("crouch_idle", 0.2)
		else: model.move("crouch_back" if backwards else "crouch_walk", hs, 0.2)
		return
	if hs < 0.15:
		model.play("block" if blocking else ("fight_idle" if game.in_combat() else "idle"), 0.25)
	elif sideways:
		# the strafe capture steps to the character's left; played in reverse it steps right
		model.move("strafe", hs, 0.2)
		if local.x > 0: model.play("strafe", 0.2, -float(model.tree.get("parameters/speed/scale")))
	elif backwards: model.move("walk_back", hs, 0.2)
	elif hs > 4.5: model.move("sprint" if hs > 5.6 else "run", hs, 0.2)
	else: model.move("injured_walk" if GS.injuries.has("sprain") or GS.health < 25 else "walk", hs, 0.2)

func surface() -> String:
	if in_water: return "water"
	var z: Dictionary = game.zone_at(global_position)
	if z.get("underground", false): return "water" if z.get("drain", false) else "concrete"
	if z.get("outer", false) or z.get("outdoor", false):
		var hit = _ray(global_position + Vector3.UP * 0.3, global_position + Vector3.DOWN * 0.4)
		return "concrete" if not hit.is_empty() and z.name != "Outside the Walls" and z.name != "Pine Forest" else "dirt"
	if global_position.y > 3.2 and z.get("name", "").begins_with("Cell Block"): return "metal"
	return "concrete"

func _footsteps(dt: float, hs: float) -> void:
	if not is_on_floor() and not in_water: return
	if hs < 0.4: return
	step_t -= dt * hs / (1.15 if not sprinting else 1.6)
	if step_t <= 0:
		step_t = 0.62
		var loud = -14.0 if crouching else (-2.0 if sprinting else -8.0)
		Sound.play("step_" + surface(), global_position + Vector3(0, 0.1, 0), loud, 1.0, 3.0)
		if sprinting: game.emit_noise(global_position, 9.0, "steps")
		elif not crouching: game.emit_noise(global_position, 3.0, "steps")
		GS.stats.distance += 1.0

func _stats(dt: float) -> void:
	if Net.is_client():                                       # vitals are simulated by the server; predict stamina only
		var r := 18.0 if not sprinting and attack_t <= 0 and not blocking else 0.0
		if sprinting: GS.stamina -= 14.0 * dt
		GS.stamina = clampf(GS.stamina + r * dt, 0, 100); hp = GS.health; return
	var gm = dt * float(Settings.v.time_scale)   # game minutes this frame (1 real second = 1 game minute)
	var regen = 18.0 if not sprinting and attack_t <= 0 and not blocking else 0.0
	if GS.injuries.has("ribs"): regen *= 0.5
	if GS.hunger < 15: regen *= 0.4
	if sprinting: GS.stamina -= 14.0 * dt
	GS.stamina = clampf(GS.stamina + regen * dt, 0, 100)
	GS.hunger = clampf(GS.hunger - gm * 0.055 * (1.6 if sprinting else 1.0), 0, 100)
	GS.energy = clampf(GS.energy - gm * 0.045 * (1.5 if sprinting else 1.0), 0, 100)
	if GS.injuries.has("bleeding"): GS.health -= dt * 0.35
	if GS.hunger <= 0: GS.health -= dt * 0.15
	elif GS.hunger > 40 and GS.health < 100 and not GS.injuries.has("bleeding"): GS.health = minf(100, GS.health + dt * 0.12)
	if GS.energy <= 0 and state == "normal":
		GS.notify.emit("You collapse from exhaustion.", "bad"); GS.energy = 15; knock_out()
	if GS.health <= 0 and state != "down": knock_out()
	hp = GS.health
	if GS.injuries.has("painkillers"):
		GS.injuries.painkillers = float(GS.injuries.painkillers) - gm
		if GS.injuries.painkillers <= 0: GS.injuries.erase("painkillers")

func _update_outfit() -> void:
	if GS.wearing == "uniform" and not GS.has("uniform"): GS.wearing = ""
	model_outfit()

func model_outfit() -> void:
	if GS.wearing == "uniform": model.set_outfit(Color(0.2, 0.25, 0.32), Color(0.13, 0.13, 0.14))  # sRGB of the Blender linear colours
	else: model.set_outfit(Color(0.77, 0.4, 0.15), Color(0.77, 0.4, 0.15))

## Pick the best interaction target in front of the player.
func _find_focus() -> void:
	focus = game.find_focus(global_position, facing(), cam.global_transform.basis)
