class_name NavGraph
extends RefCounted
## Waypoint navigation: the world's hand-placed nodes are auto-linked where physics line of sight allows.

var astar = AStar3D.new()
var nodes: Array = []
var space: PhysicsDirectSpaceState3D

func build(b: LevelBuilder, world: Node3D) -> void:
	space = world.get_world_3d().direct_space_state
	var raw: Array = b.nav_nodes
	# drop nodes that ended up inside geometry (except explicit door/cell/stair nodes)
	var keep = {}
	for n in raw:
		if n.tag in ["door", "cell", "cellout", "stair"] or not _blocked_point(n.p): keep[n.id] = true
	for n in raw:
		if keep.has(n.id): astar.add_point(n.id, n.p); nodes.append(n)
	for n in nodes:
		for l in n.links:
			if keep.has(l): astar.connect_points(n.id, l)
	# auto-link by line of sight using a spatial bucket
	var buckets = {}
	for n in nodes:
		var k = Vector2i(floori(n.p.x / 16.0), floori(n.p.z / 16.0))
		if not buckets.has(k): buckets[k] = []
		buckets[k].append(n)
	for a in nodes:
		if a.tag == "cell": continue
		var k = Vector2i(floori(a.p.x / 16.0), floori(a.p.z / 16.0))
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for c in buckets.get(k + Vector2i(dx, dz), []):
					if c.id <= a.id or c.tag == "cell" or absf(a.p.y - c.p.y) > 0.3: continue
					var d: float = a.p.distance_to(c.p)
					if d > 14.5 or d < 0.3 or astar.are_points_connected(a.id, c.id): continue
					if _clear(a.p, c.p): astar.connect_points(a.id, c.id)

func _blocked_point(p: Vector3) -> bool:
	var q = PhysicsShapeQueryParameters3D.new(); var s = SphereShape3D.new(); s.radius = 0.28; q.shape = s
	q.transform = Transform3D(Basis(), p + Vector3(0, 0.9, 0)); q.collision_mask = 1 | 8
	return not space.intersect_shape(q, 1).is_empty()

func _clear(a: Vector3, c: Vector3) -> bool:
	var dir = (c - a); dir.y = 0; var side = Vector3(-dir.z, 0, dir.x).normalized() * 0.3
	for h in [0.5, 1.4]:
		for off in [-1.0, 0.0, 1.0]:
			var q = PhysicsRayQueryParameters3D.create(a + Vector3(0, h, 0) + side * off, c + Vector3(0, h, 0) + side * off, 1 | 8)
			var hit = space.intersect_ray(q)
			if not hit.is_empty() and not (hit.collider is StaticBody3D and hit.collider.has_meta("door")): return false
	return true

func nearest(p: Vector3) -> int:
	var id = astar.get_closest_point(p)
	return id

func path(from: Vector3, to: Vector3) -> Array:
	var a = astar.get_closest_point(from); var c = astar.get_closest_point(to)
	if a < 0 or c < 0: return [to]
	var ids = astar.get_id_path(a, c)
	var out = []
	for id in ids: out.append(nodes_by_id(id))
	out.append({"p": to, "door": null, "tag": "end"})
	return out

var _by_id = {}
func nodes_by_id(id: int) -> Dictionary:
	if _by_id.is_empty():
		for n in nodes: _by_id[n.id] = n
	return _by_id.get(id, {"p": astar.get_point_position(id), "door": null, "tag": ""})

func random_near(p: Vector3, r: float) -> Vector3:
	var best = p
	for i in 12:
		var cand = p + Vector3(randf_range(-r, r), 0, randf_range(-r, r))
		var id = astar.get_closest_point(cand)
		if id >= 0:
			var np = astar.get_point_position(id)
			if absf(np.y - p.y) < 1.0: return np
	return best
