extends SceneTree
func _init():
	var n: Node = (load("res://assets/models/characters/malik.glb") as PackedScene).instantiate()
	var sk: Skeleton3D = n.find_child("Skeleton3D", true, false)
	for b in ["root", "pelvis", "head", "foot_l", "hand_r"]:
		var i = sk.find_bone(b); print(b, " rest=", sk.get_bone_rest(i).origin, " grest=", sk.get_bone_global_rest(i).origin)
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		print(mi.name, " skin=", mi.skin != null, " skel=", mi.skeleton, " aabb=", mi.get_aabb(), " xf=", mi.transform.origin)
	n.free(); quit()
