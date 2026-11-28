class_name CharModel
extends Node3D
## A MakeHuman/MPFB character GLB driven by the shared mocap library (AnimLib) through an AnimationTree:
##   base clip (crossfaded Transition) -> TimeScale -> upper-body layer (Blend2, spine and up) -> OneShot action -> out
## plus blinking, eye-darts, viseme lip-sync, expressions and a procedural head look-at.

signal anim_event(clip: String, event: String)   # timed events from anim_meta.json (punch impact, grab, use)

const UPPER_BONES := ["spine_01", "spine_02", "spine_03", "neck_01", "head", "clavicle_l", "clavicle_r", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "hand_l", "hand_r"]
const FALLBACK := {"fight_idle": "block", "climb": "mantle", "hit": "stagger"}
static var _scenes := {}

var tree: AnimationTree
var skel: Skeleton3D
var cur := ""
var oneshot := ""
var upper := ""
var faces: Array[MeshInstance3D] = []
var blink_t := 2.0
var talk_text := ""
var talk_t := -1.0
var visemes := {"aa": 0.0, "oo": 0.0, "ee": 0.0, "mbp": 0.0, "jaw_open": 0.0}
var expression := ""
var look_target = null          # Vector3 (world) or null
var info := {}
var outfit_mats := {}
var _xfade: AnimationNodeTransition
var _shot_anim: AnimationNodeAnimation
var _upper_anim: AnimationNodeAnimation
var _shot_t := 0.0
var _shot_events := {}
var _upper_w := 0.0
var _look := Quaternion.IDENTITY
var _clips := {}
var _id := ""

func setup(char_id: String, tint := Color(1, 1, 1)) -> CharModel:
	if not ResourceLoader.exists("res://assets/models/characters/%s.glb" % char_id): push_warning("missing model " + char_id); char_id = "malik"
	if not _scenes.has(char_id): _scenes[char_id] = load("res://assets/models/characters/%s.glb" % char_id)
	var jp := "res://assets/models/characters/%s.json" % char_id
	if FileAccess.file_exists(jp): info = JSON.parse_string(FileAccess.get_file_as_string(jp))
	_id = char_id
	var inst: Node3D = _scenes[char_id].instantiate()
	inst.rotation.y = PI            # model faces +Z; actors face -Z
	add_child(inst)
	skel = inst.find_child("Skeleton3D", true, false)
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		_setup_materials(mi, tint)
		if mi.mesh.get_blend_shape_count() > 0: faces.append(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if mi.name in ["Body", "Clothes", "Hair", "Shoes", "Belt"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build_tree()
	return self

func _setup_materials(mi: MeshInstance3D, tint: Color) -> void:
	for i in mi.mesh.get_surface_count():
		var om := mi.mesh.surface_get_material(i) as StandardMaterial3D
		if om == null: continue
		var m := om.duplicate() as StandardMaterial3D
		var n := om.resource_name.get_slice(".", 0)
		match n:
			"Skin":
				m.subsurf_scatter_enabled = true; m.subsurf_scatter_skin_mode = true; m.subsurf_scatter_strength = 0.45
				m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX; m.rim_enabled = true; m.rim = 0.08; m.rim_tint = 0.7
			"Brow", "Lash", "Hair":
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR; m.alpha_scissor_threshold = 0.35 if n == "Hair" else 0.25
				m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
				m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
			"Shell0", "Shell1", "Shell2", "Shell3":   # short-hair shells: each layer keeps only longer strands
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR; m.alpha_scissor_threshold = 0.15 + 0.2 * int(n.right(1))
				m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE; m.roughness = 0.7; m.metallic_specular = 0.3
			"Eye":
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS; m.roughness = 0.05; m.clearcoat_enabled = true; m.clearcoat = 1.0
			"Teeth", "Tongue":
				m.subsurf_scatter_enabled = true; m.subsurf_scatter_strength = 0.2; m.albedo_color = Color(0.78, 0.74, 0.68) if n == "Teeth" else m.albedo_color
			"Top", "Bottom", "Suit":
				m.albedo_color = m.albedo_color * tint; m.cull_mode = BaseMaterial3D.CULL_DISABLED
				if not outfit_mats.has(n): outfit_mats[n] = []
				outfit_mats[n].append(m)
		mi.set_surface_override_material(i, m)

## Re-dye the uniform. Colours are sRGB; textures already carry the baked dye from mh_characters.py,
## so the material multiplier is new/old per channel (gamma commutes with the per-channel ratio).
func set_outfit(top: Color, bottom: Color) -> void:
	for k in outfit_mats:
		var want := top if k == "Top" else bottom
		var base = info.get("top" if k == "Top" else "bottom")
		var mul := want
		if base is Array: mul = Color(want.r / maxf(base[0], 0.02), want.g / maxf(base[1], 0.02), want.b / maxf(base[2], 0.02))
		for m in outfit_mats[k]: (m as StandardMaterial3D).albedo_color = mul

func _build_tree() -> void:
	tree = AnimationTree.new(); tree.name = "AnimTree"
	add_child(tree)
	tree.root_node = tree.get_path_to(self)
	tree.add_animation_library("", AnimLib.library_for(skel, String(get_path_to(skel)), _id))
	for n in AnimLib.names(): _clips[n] = true
	var bt := AnimationNodeBlendTree.new()
	_xfade = AnimationNodeTransition.new(); _xfade.xfade_time = 0.2
	var i := 0
	for n in AnimLib.names():
		if not AnimLib.meta.get("loops", []).has(n): continue
		var a := AnimationNodeAnimation.new(); a.animation = n
		_xfade.add_input(n); bt.add_node("c_" + n, a); i += 1
	bt.add_node("base", _xfade)
	i = 0
	for n in AnimLib.names():
		if AnimLib.meta.get("loops", []).has(n): bt.connect_node("base", i, "c_" + n); i += 1
	var ts := AnimationNodeTimeScale.new(); bt.add_node("speed", ts); bt.connect_node("speed", 0, "base")
	_upper_anim = AnimationNodeAnimation.new(); _upper_anim.animation = "radio"; bt.add_node("upper_clip", _upper_anim)
	var b2 := AnimationNodeBlend2.new(); b2.filter_enabled = true
	for b in UPPER_BONES: b2.set_filter_path(NodePath(String(get_path_to(skel)) + ":" + b), true)
	bt.add_node("upper", b2); bt.connect_node("upper", 0, "speed"); bt.connect_node("upper", 1, "upper_clip")
	_shot_anim = AnimationNodeAnimation.new(); _shot_anim.animation = "jab"; bt.add_node("shot_clip", _shot_anim)
	var shot_ts := AnimationNodeTimeScale.new(); bt.add_node("shot_speed", shot_ts); bt.connect_node("shot_speed", 0, "shot_clip")
	var os := AnimationNodeOneShot.new(); os.fadein_time = 0.08; os.fadeout_time = 0.18
	bt.add_node("shot", os); bt.connect_node("shot", 0, "upper"); bt.connect_node("shot", 1, "shot_speed")
	bt.connect_node("output", 0, "shot")
	tree.tree_root = bt
	tree.active = true
	tree.mixer_applied.connect(func(): _head_look(get_process_delta_time()))   # after the pose is written
	tree.set("parameters/speed/scale", 1.0); tree.set("parameters/shot_speed/scale", 1.0)
	cur = ""; play("idle", 0.0)

func _clip(n: String) -> String:
	if _clips.has(n): return n
	return FALLBACK.get(n, "")

## Switch the looping base clip (crossfade `blend` s). `speed` scales playback; use move_speed() for locomotion.
func play(n: String, blend := 0.2, speed := 1.0) -> void:
	if tree == null: return
	tree.set("parameters/speed/scale", speed)
	var c := _clip(n)
	if c == "" or c == cur: return
	if not AnimLib.meta.get("loops", []).has(c): shot(c, speed, blend); return
	cur = c; _xfade.xfade_time = blend
	tree.set("parameters/base/transition_request", c)

## Locomotion helper: plays `n` at the rate that makes its feet match `ground_speed` m/s (no foot sliding).
func move(n: String, ground_speed: float, blend := 0.2) -> void:
	var c := _clip(n)
	play(c, blend, clampf(ground_speed / AnimLib.speed_of(c, ground_speed if ground_speed > 0.01 else 1.0), 0.4, 1.8))

## Play a non-looping action over the base clip; it fades back into the base clip when done.
func shot(n: String, speed := 1.0, blend := 0.08) -> void:
	var c := _clip(n)
	if tree == null or c == "": return
	_shot_anim.animation = c
	(tree.tree_root as AnimationNodeBlendTree).get_node("shot").fadein_time = blend
	tree.set("parameters/shot_speed/scale", speed)
	tree.set("parameters/shot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	oneshot = c; _shot_t = 0.0; _shot_events = AnimLib.meta.get("events", {}).get(c, {}).duplicate()

## Layer a clip on the upper body only (radio while walking, cuffed while escorted, carrying). "" clears it.
func set_upper(n: String) -> void: upper = _clip(n) if n != "" else ""

func busy() -> bool: return oneshot != ""

func say(text: String) -> void: talk_text = text.to_lower(); talk_t = 0.0
func stop_talking() -> void: talk_t = -1.0

func _process(dt: float) -> void:
	if tree == null: return
	# one-shot bookkeeping + timed events
	if oneshot != "":
		_shot_t += dt * float(tree.get("parameters/shot_speed/scale"))
		var length: float = tree.get_animation(oneshot).length
		for ev in _shot_events.keys():
			if _shot_t >= float(_shot_events[ev]) * length: anim_event.emit(oneshot, ev); _shot_events.erase(ev)
		if not tree.get("parameters/shot/active") and _shot_t > 0.05: oneshot = ""
	# upper-body layer
	if upper != "" and _upper_anim.animation != upper: _upper_anim.animation = upper
	_upper_w = move_toward(_upper_w, 1.0 if upper != "" else 0.0, dt * 4.0)
	tree.set("parameters/upper/blend_amount", _upper_w)
	_face(dt)

func _face(dt: float) -> void:
	blink_t -= dt
	var lid := 0.0
	if blink_t < 0.13: lid = sin(clampf(blink_t / 0.13, 0.0, 1.0) * PI)
	if blink_t < 0.0: blink_t = randf_range(2.0, 5.5) if randf() > 0.15 else 0.25   # occasional double blink
	if cur in ["sleep", "down"]: lid = 1.0
	var target := {"aa": 0.0, "oo": 0.0, "ee": 0.0, "mbp": 0.0, "jaw_open": 0.0}
	if talk_t >= 0.0:
		talk_t += dt
		var i := int(talk_t * 14.0)
		if i >= talk_text.length(): talk_t = -1.0
		else:
			var ch := talk_text[i]
			if ch in "a": target.aa = 0.9
			elif ch in "ou": target.oo = 0.9
			elif ch in "eiy": target.ee = 0.8
			elif ch in "mbp": target.mbp = 1.0
			elif ch in " .,!?": pass
			else: target.jaw_open = 0.35
	for k in visemes: visemes[k] = lerpf(visemes[k], target[k], minf(1.0, dt * 18.0))
	var ex := {"smile": 0.6 if expression == "smile" else 0.0, "frown": 0.7 if expression in ["frown", "angry"] else 0.0,
		"brow_up": 0.6 if expression == "surprise" else 0.0, "squint": 0.5 if expression == "angry" or oneshot in ["jab", "cross", "hook", "uppercut"] else 0.0}
	for f in faces:
		f.set("blend_shapes/blink", lid)
		for k in visemes: f.set("blend_shapes/" + k, visemes[k])
		for k in ex: f.set("blend_shapes/" + k, ex[k])

## Procedural look-at layered after the animation: turn neck+head toward look_target within human limits.
func _head_look(dt: float) -> void:
	var want := Quaternion.IDENTITY
	var hb := skel.find_bone("head")
	if look_target is Vector3 and hb >= 0 and oneshot == "":
		var head_xf := skel.global_transform * skel.get_bone_global_pose(hb)
		var to: Vector3 = (look_target - head_xf.origin)
		var local := global_transform.basis.inverse() * to
		var yaw := clampf(atan2(-local.x, -local.z), -1.1, 1.1)
		var pitch := clampf(atan2(local.y, Vector2(local.x, local.z).length()), -0.5, 0.45)
		want = Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.RIGHT, pitch)
	_look = _look.slerp(want, minf(1.0, dt * 6.0))
	if _look.is_equal_approx(Quaternion.IDENTITY) or hb < 0: return
	# split between neck and head; apply in model space so bone axes don't matter
	for pair in [["neck_01", 0.4], ["head", 0.6]]:
		var b := skel.find_bone(pair[0])
		var q := Quaternion.IDENTITY.slerp(_look, pair[1])
		var parent_g := skel.get_bone_global_pose(skel.get_bone_parent(b))
		var g := skel.get_bone_global_pose(b)
		var model_rot := Basis(Quaternion(Vector3.UP, PI)) * Basis(q) * Basis(Quaternion(Vector3.UP, PI))   # model faces +Z
		var ng := Transform3D(model_rot * g.basis, g.origin)
		skel.set_bone_pose_rotation(b, (parent_g.basis.inverse() * ng.basis).get_rotation_quaternion())
