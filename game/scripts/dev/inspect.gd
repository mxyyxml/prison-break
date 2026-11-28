extends SceneTree
func _init():
	for p in ["res://assets/models/characters/malik.glb", "res://assets/animations/animations.glb"]:
		var n: Node = (load(p) as PackedScene).instantiate()
		_dump(n, 0)
		n.free()
	quit()
func _dump(n: Node, d: int):
	var s = "  ".repeat(d) + n.name + " <" + n.get_class() + ">"
	if n is MeshInstance3D:
		var m: Mesh = n.mesh
		s += " surf=%d bs=%d" % [m.get_surface_count(), m.get_blend_shape_count()]
		for i in m.get_surface_count():
			var mat = m.surface_get_material(i); s += " [%s %s]" % [mat.resource_name if mat else "-", mat.get_class() if mat else ""]
		if m.get_blend_shape_count() > 0: s += " " + str(range(m.get_blend_shape_count()).map(func(i): return m.get_blend_shape_name(i)))
	if n is Skeleton3D:
		var sk: Skeleton3D = n
		var pi = sk.find_bone("pelvis")
		s += " bones=%d pelvis_rest=%s" % [sk.get_bone_count(), sk.get_bone_global_rest(pi).origin]
	if n is AnimationPlayer:
		var ap: AnimationPlayer = n
		var a = ap.get_animation(ap.get_animation_list()[0])
		s += " anims=%d first=%s tracks=%d path0=%s" % [ap.get_animation_list().size(), ap.get_animation_list()[0], a.get_track_count(), a.track_get_path(0)]
	if n is Node3D: s += " scale=" + str(n.scale)
	print(s)
	if d < 4:
		for c in n.get_children(): _dump(c, d + 1)
