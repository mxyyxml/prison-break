extends SceneTree
func _init():
	var inst: Node = (load("res://assets/animations/animations.glb") as PackedScene).instantiate()
	var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
	for n in ap.get_animation_list():
		var a := ap.get_animation(n)
		for t in a.get_track_count():
			if String(a.track_get_path(t)).ends_with(":pelvis") and a.track_get_type(t) == Animation.TYPE_POSITION_3D:
				var mn := Vector3.INF; var mx := -Vector3.INF
				for k in a.track_get_key_count(t): var v: Vector3 = a.track_get_key_value(t, k); mn = mn.min(v); mx = mx.max(v)
				print("%-14s len=%.2f min=%s max=%s" % [n, a.length, mn, mx])
	inst.free(); quit()
