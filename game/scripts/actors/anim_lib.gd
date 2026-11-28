class_name AnimLib
## Shared mocap animation library (assets/animations/animations.glb, built by tools/blender/mocap.py).
## Every character uses the same 'game_engine' skeleton, so one library serves all of them. Per-bone
## translation tracks are dropped (each character keeps its own bone lengths) and the pelvis track is
## rescaled to the character's hip height, so different heights and builds share the same motion.

const LIB_PATH := "res://assets/animations/animations.glb"
const META_PATH := "res://assets/animations/anim_meta.json"
static var _base: Dictionary = {}      # name -> Animation (bone-relative tracks)
static var meta: Dictionary = {}
static var _per_height: Dictionary = {}

static func _load_base() -> void:
	if not _base.is_empty(): return
	meta = JSON.parse_string(FileAccess.get_file_as_string(META_PATH)) if FileAccess.file_exists(META_PATH) else {}
	var inst: Node = (load(LIB_PATH) as PackedScene).instantiate()
	var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
	var sk: Skeleton3D = inst.find_child("Skeleton3D", true, false)
	meta["_pelvis_rest"] = sk.get_bone_rest(sk.find_bone("pelvis")).origin
	for n in ap.get_animation_list():
		var src: Animation = ap.get_animation(n)
		var a := Animation.new(); a.length = src.length
		a.loop_mode = Animation.LOOP_LINEAR if String(n) in meta.get("loops", []) else Animation.LOOP_NONE
		for t in src.get_track_count():
			var p := String(src.track_get_path(t)); var bone := p.get_slice(":", 1)
			var ty := src.track_get_type(t)
			if bone == "" or ty == Animation.TYPE_SCALE_3D: continue
			if ty == Animation.TYPE_POSITION_3D and bone != "pelvis": continue
			var nt := a.add_track(ty); a.track_set_path(nt, NodePath("%SKEL:" + bone))
			a.track_set_interpolation_type(nt, Animation.INTERPOLATION_LINEAR)
			for k in src.track_get_key_count(t): a.track_insert_key(nt, src.track_get_key_time(t, k), src.track_get_key_value(t, k))
		_base[String(n)] = a
	inst.free()

const AIRBORNE := ["jump", "fall", "swim", "vault", "mantle", "bench", "sleep"]   # not foot-grounded (airborne, or lying on furniture)
const CHAIN := ["pelvis", "thigh_l", "calf_l", "foot_l", "ball_l", "thigh_r", "calf_r", "foot_r", "ball_r"]

## Library for `skel` (at `skel_path` relative to the mixer root). Cached per character id.
## Pelvis translation keeps the character's own rest offset (only the motion is scaled by hip height), then
## every grounded clip is shifted so its lowest foot contact sits exactly on the floor for THIS skeleton.
static func library_for(skel: Skeleton3D, skel_path: String, key: String) -> AnimationLibrary:
	_load_base()
	if _per_height.has(key): return _per_height[key]
	var pel := skel.find_bone("pelvis")
	var rest_c: Vector3 = skel.get_bone_rest(pel).origin
	var rest_s: Vector3 = meta.get("_pelvis_rest", rest_c)
	var ratio: float = skel.get_bone_global_rest(pel).origin.y / float(meta.get("hip_height", 1.0))
	var floor_y := minf(skel.get_bone_global_rest(skel.find_bone("ball_l")).origin.y, skel.get_bone_global_rest(skel.find_bone("ball_r")).origin.y)
	var pp := skel.get_bone_parent(pel)
	var up_local: Vector3 = skel.get_bone_global_rest(pp).basis.inverse() * Vector3.UP if pp >= 0 else Vector3.UP
	var lib := AnimationLibrary.new()
	for n in _base:
		var a: Animation = _base[n].duplicate(true)
		var pt := -1
		for t in a.get_track_count():
			var bone := String(a.track_get_path(t)).get_slice(":", 1)
			a.track_set_path(t, NodePath(skel_path + ":" + bone))
			if a.track_get_type(t) == Animation.TYPE_POSITION_3D:
				pt = t
				for k in a.track_get_key_count(t): a.track_set_key_value(t, k, rest_c + ((a.track_get_key_value(t, k) as Vector3) - rest_s) * ratio)
		if pt >= 0 and not n in AIRBORNE:
			var lift := _lowest_foot(skel, a, skel_path) - floor_y
			if OS.has_feature("editor") and OS.get_environment("ANIM_DEBUG") != "": print("ground ", n, " lift=", lift)
			for k in a.track_get_key_count(pt): a.track_set_key_value(pt, k, (a.track_get_key_value(pt, k) as Vector3) - up_local * lift)
		lib.add_animation(n, a)
	_per_height[key] = lib
	return lib

## Lowest ball-of-foot height over the clip (manual FK of the leg chain; skeleton-space Y).
static func _lowest_foot(skel: Skeleton3D, a: Animation, skel_path: String) -> float:
	var lo := INF
	var steps := clampi(int(a.length * 15.0), 2, 60)
	for i in steps + 1:
		var tm := a.length * i / steps
		var g := {}
		for b in CHAIN:
			var bi := skel.find_bone(b)
			var local := skel.get_bone_rest(bi)
			var rt := a.find_track(NodePath(skel_path + ":" + b), Animation.TYPE_ROTATION_3D)
			if rt >= 0: local.basis = Basis(a.rotation_track_interpolate(rt, tm))
			var ptk := a.find_track(NodePath(skel_path + ":" + b), Animation.TYPE_POSITION_3D)
			if ptk >= 0: local.origin = a.position_track_interpolate(ptk, tm)
			var par := skel.get_bone_name(skel.get_bone_parent(bi)) if skel.get_bone_parent(bi) >= 0 else ""
			g[b] = (g[par] * local) if g.has(par) else (skel.get_bone_global_rest(skel.get_bone_parent(bi)) * local if par != "" else local)
		lo = minf(lo, minf((g["ball_l"] as Transform3D).origin.y, (g["ball_r"] as Transform3D).origin.y))
	return lo

static func speed_of(clip: String, fallback: float) -> float:
	_load_base()
	return float(meta.get("speeds", {}).get(clip, fallback))

static func names() -> Array:
	_load_base(); return _base.keys()
