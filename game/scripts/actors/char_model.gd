class_name CharModel
extends Node3D
## Wraps a Blender character GLB: skin/fabric materials, animation blending, blinking and viseme lip-sync.

const LOOPS := ["idle", "walk", "run", "sprint", "injured_walk", "crouch_idle", "crouch_walk", "fight_idle", "block", "down", "fall", "climb", "sit", "sit_eat",
	"sleep", "lean", "guard_idle", "talk", "pushup", "bench", "bag", "work", "shower", "surrender", "cuffed", "radio"]
static var _scenes = {}

var anim: AnimationPlayer
var cur = ""
var oneshot = ""
var heads: Array[MeshInstance3D] = []
var lids: Array[MeshInstance3D] = []
var blink_t = 2.0
var talk_text = ""
var talk_t = -1.0
var visemes = {"aa": 0.0, "oo": 0.0, "ee": 0.0, "mbp": 0.0, "jaw_open": 0.0}
var expression = ""

func setup(char_id: String, tint := Color(1, 1, 1)) -> CharModel:
	if not _scenes.has(char_id): _scenes[char_id] = load("res://assets/models/characters/%s.glb" % char_id)
	var inst: Node3D = _scenes[char_id].instantiate()
	inst.rotation.y = PI            # model faces +Z; actors face -Z
	add_child(inst)
	anim = _find(inst, "AnimationPlayer")
	for mi in _all_meshes(inst):
		for i in mi.mesh.get_surface_count():
			var om = mi.mesh.surface_get_material(i)
			var nm = MatLib.character_material(om, tint)
			mi.set_surface_override_material(i, nm)
			var sn: String = om.resource_name.get_slice(".", 0) if om else ""
			if sn in ["Top", "Bottom"]:
				if not outfit_mats.has(sn): outfit_mats[sn] = []
				outfit_mats[sn].append(nm)
		if mi.name.begins_with("Head"): heads.append(mi)
		if mi.name.begins_with("Lid"): lids.append(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if anim:
		for n in anim.get_animation_list():
			if n in LOOPS: anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		anim.animation_finished.connect(_on_finished)
		play("idle", 0.0)
	return self

func _find(n: Node, cls: String) -> Node:
	if n.get_class() == cls: return n
	for c in n.get_children():
		var r = _find(c, cls)
		if r: return r
	return null

func _all_meshes(n: Node) -> Array:
	var out = []
	if n is MeshInstance3D: out.append(n)
	for c in n.get_children(): out.append_array(_all_meshes(c))
	return out

var outfit_mats = {}
func set_outfit(top: Color, bottom: Color) -> void:
	for k in outfit_mats:
		for m in outfit_mats[k]: (m as StandardMaterial3D).albedo_color = top if k == "Top" else bottom

func play(n: String, blend := 0.2, speed := 1.0) -> void:
	if not anim or oneshot != "": return
	if n == cur: anim.speed_scale = speed; return
	if not anim.has_animation(n): return
	cur = n; anim.play(n, blend, 1.0); anim.speed_scale = speed

## Play a non-looping clip on top of locomotion; returns to `cur` afterwards.
func shot(n: String, speed := 1.0, blend := 0.08) -> void:
	if not anim or not anim.has_animation(n): return
	oneshot = n; anim.play(n, blend, 1.0); anim.speed_scale = speed

func busy() -> bool: return oneshot != ""

func _on_finished(n: StringName) -> void:
	if String(n) == oneshot:
		oneshot = ""
		var back = cur; cur = ""; play(back if back != "" else "idle", 0.15)

func say(text: String) -> void: talk_text = text.to_lower(); talk_t = 0.0
func stop_talking() -> void: talk_t = -1.0

func _process(dt: float) -> void:
	# blink
	blink_t -= dt
	var lid = 0.0
	if blink_t < 0.12: lid = 1.0
	if blink_t < 0.0: blink_t = randf_range(2.0, 5.5)
	if cur == "sleep" or cur == "down": lid = 1.0
	for l in lids: l.set("blend_shapes/blink", lid)
	# lip sync: map the current character of the line to a viseme
	var target = {"aa": 0.0, "oo": 0.0, "ee": 0.0, "mbp": 0.0, "jaw_open": 0.0}
	if talk_t >= 0.0:
		talk_t += dt
		var i = int(talk_t * 14.0)
		if i >= talk_text.length(): talk_t = -1.0
		else:
			var ch = talk_text[i]
			if ch in "a": target.aa = 0.9
			elif ch in "ou": target.oo = 0.9
			elif ch in "eiy": target.ee = 0.8
			elif ch in "mbp": target.mbp = 1.0
			elif ch in " .,!?": pass
			else: target.jaw_open = 0.35
	for k in visemes:
		visemes[k] = lerpf(visemes[k], target[k], minf(1.0, dt * 18.0))
	for h in heads:
		for k in visemes: h.set("blend_shapes/" + k, visemes[k])
		h.set("blend_shapes/smile", 0.6 if expression == "smile" else 0.0)
		h.set("blend_shapes/frown", 0.7 if expression == "frown" else 0.0)
		h.set("blend_shapes/brow_up", 0.6 if expression == "surprise" else 0.0)
