extends SceneTree
var cm: CharModel
var t := 0.0
var i := 0
var clips := ["walk", "surrender", "sit", "guard_idle", "crouch_walk"]
func _init():
	cm = CharModel.new(); get_root().add_child(cm); cm.setup("malik")
	var lib: AnimationLibrary = cm.tree.get_animation_library("")
	var a := lib.get_animation("walk")
	var pt := -1
	for k in a.get_track_count(): if a.track_get_type(k) == Animation.TYPE_POSITION_3D: pt = k
	print("walk pos track ", a.track_get_path(pt), " key0=", a.track_get_key_value(pt, 0))
	var sk := cm.skel; print("skel pelvis rest ", sk.get_bone_rest(sk.find_bone("pelvis")).origin, " parent ", sk.get_bone_parent(sk.find_bone("pelvis")))
	cm.play(clips[0], 0.0)
func _process(dt):
	t += dt
	if t > 0.5:
		var sk := cm.skel; var p := sk.find_bone("pelvis")
		print(clips[i], " pose_pos=", sk.get_bone_pose_position(p), " ball_l=", sk.get_bone_global_pose(sk.find_bone("ball_l")).origin)
		i += 1; t = 0.0
		if i >= clips.size(): quit(); return false
		cm.play(clips[i], 0.0) if clips[i] != "surrender" else cm.play("surrender", 0.0)
	return false
