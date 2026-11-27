class_name PrisonWorld
extends Node3D
## Ashgrove Maximum Security Penitentiary — compound, interiors, tunnels and surroundings.

const WALL_X := 110.0
const WALL_Z := 90.0
const WALL_H := 7.0
const FENCE_X := 118.0
const FENCE_Z := 98.0
const RIVER_Z := 178.0
const WATER_Y := -1.7
const PLAYER_CELL := "A-105"

var b: LevelBuilder
var cells = {}
var searchlights: Array = []
var cameras: Array = []
var towers: Array = []
var holes: Array = [Rect2(96.6, 40, 2.8, 10)]
var named = {}            # handy references for story scripting
var terrain_mi: MeshInstance3D
var water: MeshInstance3D
var reverb_areas: Array = []
var draws = 0
var rng = RandomNumberGenerator.new()

func V(x: float, y: float, z: float) -> Vector3: return Vector3(x, y, z)

func _exit_tree() -> void:
	if b: b.free_all()

# ---------------------------------------------------------------- terrain
static func terrain_height(x: float, z: float) -> float:
	if absf(x) < 122 and absf(z) < 102: return 0.0
	var dx = maxf(0.0, absf(x) - 122.0); var dz = maxf(0.0, absf(z) - 102.0)
	var d = minf(Vector2(dx, dz).length(), 40.0) / 40.0
	var h = (sin(x * 0.031) * cos(z * 0.027) * 2.2 + sin(x * 0.011 + 1.3) * 3.0 + cos(z * 0.017) * 1.5) * d
	var rd = absf(z - RIVER_Z)
	if rd < 22: h = h * (rd / 22.0) - (1.0 - rd / 22.0) * 3.2
	if absf(x - 4) < 7 and z < -102: h *= 0.15
	# ravine for the storm-drain outfall
	var dd = absf(x + 41.0)
	if z > 140 and z < 182 and dd < 12:
		var floor_y = lerpf(-5.0, -1.2, clampf((z - 150.0) / 16.0, 0, 1)) - 0.25
		if z > 166: floor_y = lerpf(-1.45, -3.0, clampf((z - 166.0) / 12.0, 0, 1))
		var w = smoothstep(3.5, 11.0, dd)
		h = lerpf(minf(h, floor_y), h, w)
	return h

func build(progress: Callable) -> void:
	rng.seed = 4242
	b = LevelBuilder.new(self)
	progress.call(0.05, "Pouring concrete")
	_terrain(); _perimeter(); _towers()
	await get_tree().process_frame
	progress.call(0.15, "Raising the administration block")
	_admin()
	progress.call(0.25, "Building cell blocks")
	await get_tree().process_frame
	_cell_block("A", 0.0, "cinder_green"); _cell_block("B", 66.0, "cinder_blue")
	progress.call(0.4, "Furnishing the facility")
	await get_tree().process_frame
	_solitary(); _cafeteria(); _gym(); _medical(); _library()
	progress.call(0.5, "Industry, power and the yard")
	await get_tree().process_frame
	_workshop(); _warehouse(); _powerhouse(); _yard()
	progress.call(0.6, "Digging the tunnels")
	await get_tree().process_frame
	_tunnels(); _med_basement()
	progress.call(0.68, "Planting the forest")
	await get_tree().process_frame
	_outside()
	progress.call(0.75, "Merging geometry")
	await get_tree().process_frame
	draws = b.finish()

# ---------------------------------------------------------------- generic building pieces
## Wall running along X at z=f (axis 0) or along Z at x=f (axis 1). mats: [negative-side, positive-side]; "a|b" = lower band a, upper b.
func wall(axis: int, f: float, a0: float, a1: float, y0: float, y1: float, t: float, mats: Array, ops := [], see := false) -> void:
	var seg = func(a: float, c: float, ya: float, yb: float) -> void:
		if c - a < 0.01 or yb - ya < 0.01: return
		for s in 2:
			var f0 = f - t / 2.0 if s == 0 else f; var f1 = f if s == 0 else f + t / 2.0
			var parts: PackedStringArray = String(mats[s]).split("|")
			var bands = [[ya, yb, parts[parts.size() - 1]]]
			if parts.size() > 1 and ya < y0 + 1.25 and yb > y0 + 1.25: bands = [[ya, y0 + 1.25, parts[0]], [y0 + 1.25, yb, parts[1]]]
			elif parts.size() > 1 and yb <= y0 + 1.25: bands = [[ya, yb, parts[0]]]
			for bd in bands:
				if axis == 0: b.box(a, bd[0], f0, c, bd[1], f1, bd[2], false)
				else: b.box(f0, bd[0], a, f1, bd[1], c, bd[2], false)
		if axis == 0: b.collider(V(a, ya, f - t / 2.0), V(c, yb, f + t / 2.0), see)
		else: b.collider(V(f - t / 2.0, ya, a), V(f + t / 2.0, yb, c), see)
	var sorted = ops.duplicate(); sorted.sort_custom(func(p, q): return p.a < q.a)
	var cur = a0
	for o in sorted:
		seg.call(cur, o.a, y0, y1)
		seg.call(o.a, o.b, y0, o.get("bottom", y0))
		seg.call(o.a, o.b, o.get("top", y1), y1)
		var w: float = o.b - o.a
		if o.get("kind", "") == "window":
			var bt: float = o.bottom; var tp: float = o.top
			var mid = (o.a + o.b) / 2.0
			var xf = Transform3D(Basis(Vector3.UP, 0.0 if axis == 0 else PI / 2).scaled(Vector3(w / 2.1, (tp - bt) / 2.0, 1)), V(mid, bt, f) if axis == 0 else V(f, bt, mid))
			b.prop_node("window_frame", xf)
			if axis == 0: b.collider(V(o.a, bt, f - 0.05), V(o.b, tp, f + 0.05), true)
			else: b.collider(V(f - 0.05, bt, o.a), V(f + 0.05, tp, o.b), true)
		elif o.get("frame", true) and o.get("top", y1) - y0 < 3.6:
			var mid = (o.a + o.b) / 2.0
			b.prop_node("door_frame", Transform3D(Basis(Vector3.UP, 0.0 if axis == 0 else PI / 2).scaled(Vector3(w / 1.2, (o.get("top", y1) - y0) / 2.4, t / 0.3)), V(mid, y0, f) if axis == 0 else V(f, y0, mid)))
		cur = o.b
	seg.call(cur, a1, y0, y1)

func wall_x(z: float, x0: float, x1: float, y0: float, y1: float, t: float, mats, ops := []) -> void: wall(0, z, x0, x1, y0, y1, t, mats if mats is Array else [mats, mats], ops)
func wall_z(x: float, z0: float, z1: float, y0: float, y1: float, t: float, mats, ops := []) -> void: wall(1, x, z0, z1, y0, y1, t, mats if mats is Array else [mats, mats], ops)
func op(a: float, c: float, top := 2.6, bottom := 0.0, kind := "") -> Dictionary: return {"a": a, "b": c, "top": top, "bottom": bottom, "kind": kind}
func win(a: float, c: float, bottom: float, top: float) -> Dictionary: return {"a": a, "b": c, "top": top, "bottom": bottom, "kind": "window"}

## Rectangular building: floor, 4 walls, ceiling, roof with parapet and rooftop clutter.
func shell(x0: float, z0: float, x1: float, z1: float, h: float, ext: String, inner: String, floor_mat: String, ops := {}, opt := {}) -> void:
	var t = 0.5; var y: float = opt.get("y", 0.0)
	if floor_mat != "": b.box(x0, y - 0.3, z0, x1, y + 0.02, z1, floor_mat, false, false)
	wall(0, z0, x0 - t / 2, x1 + t / 2, y, y + h, t, [ext, inner], ops.get("n", []))
	wall(0, z1, x0 - t / 2, x1 + t / 2, y, y + h, t, [inner, ext], ops.get("s", []))
	wall(1, x0, z0 + t / 2, z1 - t / 2, y, y + h, t, [ext, inner], ops.get("w", []))
	wall(1, x1, z0 + t / 2, z1 - t / 2, y, y + h, t, [inner, ext], ops.get("e", []))
	b.box(x0 + t / 2, y + h - 0.12, z0 + t / 2, x1 - t / 2, y + h, z1 - t / 2, opt.get("ceil", "concrete_floor"), false, false)
	b.box(x0 - t / 2, y + h, z0 - t / 2, x1 + t / 2, y + h + 0.4, z1 + t / 2, "roof")
	var ph = y + h + 0.4
	b.box(x0 - t / 2, ph, z0 - t / 2, x1 + t / 2, ph + 0.7, z0 + 0.05, ext); b.box(x0 - t / 2, ph, z1 - 0.05, x1 + t / 2, ph + 0.7, z1 + t / 2, ext)
	b.box(x0 - t / 2, ph, z0, x0 + 0.05, ph + 0.7, z1, ext); b.box(x1 - 0.05, ph, z0, x1 + t / 2, ph + 0.7, z1, ext)
	b.box(x0 - t / 2 - 0.05, ph + 0.7, z0 - t / 2 - 0.05, x1 + t / 2 + 0.05, ph + 0.78, z0 + 0.1, "concrete_dark", false)
	b.box(x0 - t / 2 - 0.05, ph + 0.7, z1 - 0.1, x1 + t / 2 + 0.05, ph + 0.78, z1 + t / 2 + 0.05, "concrete_dark", false)
	for i in int((x1 - x0) * (z1 - z0) / 160.0):
		var rx = rng.randf_range(x0 + 3, x1 - 3); var rz = rng.randf_range(z0 + 3, z1 - 3)
		if rng.randf() < 0.55:
			b.box(rx - 1, ph, rz - 0.8, rx + 1, ph + 1.3, rz + 0.8, "metal_bare"); b.box(rx - 0.55, ph + 1.3, rz - 0.55, rx + 0.55, ph + 1.4, rz + 0.55, "metal_paint", false)
		else: b.prop("electrical_panel", V(rx, ph, rz), rng.randi_range(0, 3) * PI / 2)
	b.footprints.append({"r": Rect2(x0, z0, x1 - x0, z1 - z0), "name": opt.get("label", ""), "h": h})

func drainpipe(x: float, z: float, y0: float, y1: float, facing: float) -> void:
	var y = y0
	while y < y1 + 0.5:
		b.prop("drainpipe", V(x, y, z), facing + PI, "none"); y += 1.0
	b.ladders.append({"p": V(x, y0, z), "y0": y0, "y1": y1 + 0.4, "facing": facing, "kind": "pipe"})

func ladder(x: float, z: float, y0: float, y1: float, facing: float) -> void:
	var y = y0
	while y < y1:
		b.prop("ladder", V(x, y, z), facing, "none"); y += 1.0
	b.ladders.append({"p": V(x, y0, z), "y0": y0, "y1": y1, "facing": facing, "kind": "ladder"})

func door(x: float, y: float, z: float, axis: String, w: float, h: float, kind: String, opts := {}) -> Door:
	var d = Door.new(); add_child(d); d.setup(b, V(x, y, z), axis, w, h, kind, opts); return d

func lamp_row(x0: float, x1: float, z0: float, z1: float, y: float, step: float, kind := "ceiling", energy := 1.6) -> void:
	var x = x0
	while x <= x1:
		var z = z0
		while z <= z1:
			if kind == "ceiling": b.prop("ceiling_lamp", V(x, y, z), 0.0, "none"); b.light(x, y - 0.6, z, Color(0.92, 0.96, 1.0), energy, 11.0)
			else: b.prop("hanging_lamp", V(x, y, z), 0.0, "none"); b.light(x, y - 1.6, z, Color(1.0, 0.86, 0.66), energy, 12.0)
			z += step
		x += step

# ---------------------------------------------------------------- terrain
func _terrain() -> void:
	var N = 300; var S = 760.0; var step = S / N
	var verts = PackedVector3Array(); var norms = PackedVector3Array(); var idx = PackedInt32Array()
	for j in N + 1:
		for i in N + 1:
			var x = -S / 2 + i * step; var z = -S / 2 + j * step
			verts.append(V(x, terrain_height(x, z) - 0.03, z))
	for j in N + 1:
		for i in N + 1:
			var x = -S / 2 + i * step; var z = -S / 2 + j * step; var e = 0.5
			norms.append(V(terrain_height(x - e, z) - terrain_height(x + e, z), 2 * e, terrain_height(x, z - e) - terrain_height(x, z + e)).normalized())
	for j in N:
		for i in N:
			var x = -S / 2 + (i + 0.5) * step; var z = -S / 2 + (j + 0.5) * step
			if absf(x) < WALL_X - 0.5 and absf(z) < WALL_Z - 0.5: continue   # compound interior has its own ground
			var a = j * (N + 1) + i
			idx.append_array([a, a + 1, a + N + 1, a + 1, a + N + 2, a + N + 1])
	var arr = []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_NORMAL] = norms; arr[Mesh.ARRAY_INDEX] = idx
	var am = ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	terrain_mi = b.mesh_instance(am, "grass", Transform3D(), false)
	# heightmap collision (interior handled by ground boxes)
	var hs = HeightMapShape3D.new(); var M = 381; hs.map_width = M; hs.map_depth = M
	var data = PackedFloat32Array(); data.resize(M * M)
	for j in M:
		for i in M:
			var x = -380.0 + i * 2.0; var z = -380.0 + j * 2.0
			data[j * M + i] = -8.0 if (absf(x) < WALL_X - 0.6 and absf(z) < WALL_Z - 0.6) else terrain_height(x, z)
	hs.map_data = data
	b.shape_xf(hs, Transform3D(Basis().scaled(Vector3(2, 1, 2)), Vector3.ZERO))
	# compound ground: walkable slabs with holes cut out
	_ground(-WALL_X, -WALL_Z, WALL_X, WALL_Z)
	b.box(-58, -0.05, -60, 60, 0.005, 60, "dirt", false, false)
	for r in [[-110, 58, 110, 89.5], [58, -89.5, 110, 60], [-110, -89.5, 58, -60], [-110, -60, -58, 58]]: b.box(r[0], -0.05, r[1], r[2], 0.004, r[3], "asphalt", false, false)
	for r in [[-118, -98, 118, -90.5], [-118, 90.5, 118, 98], [-118, -90.5, -110.5, 90.5], [110.5, -90.5, 118, 90.5]]: b.box(r[0], -0.06, r[1], r[2], 0.01, r[3], "dirt", false, false)

func _ground(x0: float, z0: float, x1: float, z1: float) -> void:
	var rects = [Rect2(x0, z0, x1 - x0, z1 - z0)]
	for h in holes:
		var nr = []
		for r in rects:
			if not r.intersects(h): nr.append(r); continue
			if h.position.x > r.position.x: nr.append(Rect2(r.position.x, r.position.y, h.position.x - r.position.x, r.size.y))
			if h.end.x < r.end.x: nr.append(Rect2(h.end.x, r.position.y, r.end.x - h.end.x, r.size.y))
			var ix0 = maxf(r.position.x, h.position.x); var ix1 = minf(r.end.x, h.end.x)
			if h.position.y > r.position.y: nr.append(Rect2(ix0, r.position.y, ix1 - ix0, h.position.y - r.position.y))
			if h.end.y < r.end.y: nr.append(Rect2(ix0, h.end.y, ix1 - ix0, r.end.y - h.end.y))
		rects = nr
	for r in rects: b.collider(V(r.position.x, -0.5, r.position.y), V(r.end.x, 0.0, r.end.y))

# ---------------------------------------------------------------- perimeter
func _perimeter() -> void:
	var t = 1.0
	wall(0, -WALL_Z, -WALL_X - 0.5, WALL_X + 0.5, 0, WALL_H, t, ["concrete_raw", "concrete_raw"], [{"a": -1.6, "b": 1.6, "top": 3.0, "frame": false}])
	wall(0, WALL_Z, -WALL_X - 0.5, WALL_X + 0.5, 0, WALL_H, t, ["concrete_raw", "concrete_raw"], [{"a": 22.0, "b": 30.0, "top": 5.5, "frame": false}])
	wall(1, -WALL_X, -WALL_Z + 0.5, WALL_Z - 0.5, 0, WALL_H, t, ["concrete_raw", "concrete_raw"])
	wall(1, WALL_X, -WALL_Z + 0.5, WALL_Z - 0.5, 0, WALL_H, t, ["concrete_raw", "concrete_raw"])
	# cap, plinth, buttresses, razor wire, lights
	for s in [-1, 1]:
		b.box(-WALL_X - 0.7, WALL_H, s * WALL_Z - 0.7, WALL_X + 0.7, WALL_H + 0.25, s * WALL_Z + 0.7, "concrete_dark")
		b.box(s * WALL_X - 0.7, WALL_H, -WALL_Z, s * WALL_X + 0.7, WALL_H + 0.25, WALL_Z, "concrete_dark")
		b.collider(V(-WALL_X, WALL_H, s * WALL_Z - 0.5), V(WALL_X, WALL_H + 1.0, s * WALL_Z + 0.5), true)
		b.collider(V(s * WALL_X - 0.5, WALL_H, -WALL_Z), V(s * WALL_X + 0.5, WALL_H + 1.0, WALL_Z), true)
		var x = -WALL_X + 1.5
		while x < WALL_X:
			b.prop("razor_coil", V(x, WALL_H + 0.25, s * WALL_Z), 0.0, "none")
			if int(x) % 12 == 0:
				for side in [-1, 1]: b.box(x - 0.3, 0, s * WALL_Z + side * 0.5, x + 0.3, WALL_H - 0.5, s * WALL_Z + side * 0.85, "concrete_raw", true)
			x += 3.0
		var z = -WALL_Z + 1.5
		while z < WALL_Z:
			b.prop("razor_coil", V(s * WALL_X, WALL_H + 0.25, z), PI / 2, "none"); z += 3.0
	b.box(-1.6, 3, -WALL_Z - 0.5, 1.6, WALL_H, -WALL_Z + 0.5, "concrete_raw", false)
	var x2 = -100.0
	while x2 <= 100:
		b.prop("wall_lamp", V(x2, 6.2, -WALL_Z + 0.55), PI, "none"); b.prop("wall_lamp", V(x2, 6.2, WALL_Z - 0.55), 0.0, "none")
		b.light(x2, 5.4, -WALL_Z + 1.6, Color(1.0, 0.82, 0.55), 2.2, 13, "outdoor"); b.light(x2, 5.4, WALL_Z - 1.6, Color(1.0, 0.82, 0.55), 2.2, 13, "outdoor")
		x2 += 25.0
	named.front_gate = door(0, 0, -WALL_Z, "x", 3.2, 3, "gate", {"name": "Front Gate", "locked": "keycard"})
	named.outer_gate = door(0, 0, -FENCE_Z, "x", 4, 4, "gate", {"name": "Outer Gate", "locked": "keycard"})
	named.sally = door(26, 0, WALL_Z, "x", 8, 5.5, "gate", {"name": "Sally Port", "locked": "staff", "no_nav": true})
	named.sally_fence = door(26, 0, FENCE_Z, "x", 8, 4.5, "gate", {"name": "Sally Port Fence", "locked": "staff", "no_nav": true})
	# outer fence (fence_segment = 3 m)
	for side in [[-FENCE_X, -FENCE_Z, FENCE_X, -FENCE_Z, [-2.0, 2.0]], [-FENCE_X, FENCE_Z, FENCE_X, FENCE_Z, [22.0, 30.0]], [-FENCE_X, -FENCE_Z, -FENCE_X, FENCE_Z, []], [FENCE_X, -FENCE_Z, FENCE_X, FENCE_Z, []]]:
		_fence_line(V(side[0], 0, side[1]), V(side[2], 0, side[3]), side[4])
	b.zone("Sterile Zone", -FENCE_X, -FENCE_Z, FENCE_X, FENCE_Z, {"access": "staff", "outer": true, "priority": -1})
	b.sign("ASHGROVE MAXIMUM SECURITY PENITENTIARY", V(0, 4.8, -WALL_Z - 0.55), PI, 0.55, Color(0.08, 0.08, 0.08), Color(0.82, 0.78, 0.66))

func _fence_line(a: Vector3, c: Vector3, gap: Array) -> void:
	var dir = (c - a); var L = dir.length(); dir /= L
	var rot = atan2(dir.x, dir.z) + PI / 2
	var s = 1.5
	while s < L:
		var along = s - L / 2.0 if gap.size() and absf(dir.x) > 0.5 else 0.0
		var px = a.x + dir.x * s
		var skip = false
		if gap.size() == 2 and absf(dir.x) > 0.5 and px > gap[0] - 1.5 and px < gap[1] + 1.5: skip = true
		if not skip:
			b.prop("fence_segment", a + dir * s, rot, "none")
			var p0 = a + dir * (s - 1.5); var p1 = a + dir * (s + 1.5)
			b.collider(V(minf(p0.x, p1.x) - 0.08, 0, minf(p0.z, p1.z) - 0.08), V(maxf(p0.x, p1.x) + 0.08, 5.2, maxf(p0.z, p1.z) + 0.08), true)
		s += 3.0

func _towers() -> void:
	for tp in [V(-106, 0, -86), V(106, 0, -86), V(-106, 0, 86), V(106, 0, 86), V(-106, 0, 0), V(106, 0, 26)]:
		var h = 11.0; var ls = -1.0 if tp.z > 0 else 1.0
		b.prop("watchtower", tp, 0.0 if ls > 0 else PI, "none")
		for d in [V(-1.6, 0, -1.6), V(1.6, 0, -1.6), V(-1.6, 0, 1.6), V(1.6, 0, 1.6)]: b.collider(tp + d - V(0.2, 0, 0.2), tp + d + V(0.2, h, 0.2))
		b.collider(tp + V(-2.7, h, -2.7), tp + V(2.7, h + 0.3, 2.7))
		for s in [-1, 1]:
			if s == ls:
				b.collider(tp + V(-2.6, h + 0.3, s * 2.6 - 0.1), tp + V(-0.5, h + 1.3, s * 2.6 + 0.1)); b.collider(tp + V(0.5, h + 0.3, s * 2.6 - 0.1), tp + V(2.6, h + 1.3, s * 2.6 + 0.1))
			else: b.collider(tp + V(-2.6, h + 0.3, s * 2.6 - 0.1), tp + V(2.6, h + 1.3, s * 2.6 + 0.1))
			b.collider(tp + V(s * 2.6 - 0.1, h + 0.3, -2.6), tp + V(s * 2.6 + 0.1, h + 1.3, 2.6))
		b.collider(tp + V(-3.1, h + 3.2, -3.1), tp + V(3.1, h + 3.5, 3.1))
		ladder(tp.x, tp.z + ls * 2.85, 0, h + 0.3, PI if ls > 0 else 0.0)
		b.light(tp.x, h + 2.4, tp.z, Color(1.0, 0.85, 0.6), 1.2, 6.0)
		var sl = SpotLight3D.new(); sl.position = tp + V(0, h + 3.0, 0); sl.light_color = Color(1.0, 0.97, 0.9); sl.light_energy = 0.0; sl.spot_range = 90; sl.spot_angle = 7.0
		sl.spot_attenuation = 0.6; sl.light_volumetric_fog_energy = 4.0; sl.shadow_enabled = false; add_child(sl)
		searchlights.append({"light": sl, "base": tp, "phase": rng.randf() * TAU, "speed": rng.randf_range(0.2, 0.35), "aim": Vector3.ZERO})
		towers.append({"p": tp, "y": h + 0.3})
		b.spot("tower", tp.x, h + 0.3, tp.z, atan2(-tp.x, -tp.z), "Watchtower")
		b.zone("Watchtower", tp.x - 3, tp.z - 3, tp.x + 3, tp.z + 3, {"y0": h - 0.5, "y1": h + 4, "access": "staff", "priority": 5})

# ---------------------------------------------------------------- administration
func _admin() -> void:
	var AZ0 = -86.0; var AZ1 = -64.0; var AX0 = -28.0; var AX1 = 28.0; var AH = 4.5
	shell(AX0, AZ0, AX1, AZ1, AH, "brick", "cinder_rust|cinder_cream", "tiles_green", {
		"n": [op(-1.5, 1.5, 3.0)] + [-24, -18, -12, 10, 16, 22].map(func(a): return win(a, a + 2.5, 1.2, 3.0)),
		"s": [op(11, 13, 2.6)] + [-24, -16, -4, 20].map(func(a): return win(a, a + 2.5, 1.4, 3.0))}, {"label": "ADMIN"})
	b.zone("Administration", AX0, AZ0, AX1, AZ1, {"access": "staff", "indoor": true})
	door(0, 0, AZ0, "x", 3, 3, "swing", {"name": "Admin Front Door"})
	named.admin_back = door(12, 0, AZ1, "x", 2, 2.6, "swing", {"name": "Security Checkpoint", "locked": "keycard"})
	b.sign("ADMINISTRATION", V(0, 3.7, AZ0 - 0.3), PI, 0.45, Color(0.16, 0.15, 0.12))
	b.sign("STAFF ONLY\nNO INMATES", V(12, 3.1, AZ1 + 0.3), 0.0, 0.3, Color(0.45, 0.08, 0.05))
	var cw = func(z: float, ds: Array) -> void: wall_x(z, AX0 + 0.25, AX1 - 0.25, 0, AH, 0.2, "cinder_rust|cinder_cream", ds.map(func(a): return op(a - 0.6, a + 0.6, 2.4)))
	cw.call(-76.0, [-22, -11, 0, 11, 22]); cw.call(-72.0, [-20, -2, 12, 22])
	for x in [-16, -6, 6, 16]: wall_z(x, AZ0 + 0.25, -76, 0, AH, 0.2, "cinder_rust|cinder_cream")
	for x in [-12, 8, 16]: wall_z(x, -72, AZ1 - 0.25, 0, AH, 0.2, "cinder_rust|cinder_cream")
	for dd in [[-22, -76, "Guard Locker Room", "keycard"], [-11, -76, "Records", "keycard"], [11, -76, "Captain's Office", "voss"], [22, -76, "Warden's Office", "warden"], [-20, -72, "Guard Station", ""], [-2, -72, "Visitation", ""], [22, -72, "Break Room", ""]]:
		named["door_" + dd[2]] = door(dd[0], 0, dd[1], "x", 1.2, 2.4, "swing", {"name": dd[2], "locked": dd[3]})
	var x = -24.0
	while x <= 24:
		b.prop("ceiling_lamp", V(x, AH - 0.12, -74), 0.0, "none"); b.light(x, AH - 0.8, -74, Color(0.95, 0.97, 1.0), 1.3, 9); b.nav(x, 0, -74); x += 6.0
	# lobby
	b.zone("Lobby", -6, AZ0, 6, -76, {"access": "staff", "indoor": true, "parent": "Administration"})
	b.prop("serving_counter", V(0, 0, -79.6), PI, "box", 1.0); b.prop("office_desk", V(0, 0, -78.2), PI); b.prop("office_chair", V(0, 0, -77.4), PI)
	for i in 4: b.prop("office_chair", V(-5 + i * 0.7, 0, -85.2), 0.0)
	b.sign("ALL VISITORS MUST SIGN IN", V(0, 2.5, -79.05), PI, 0.18, Color(0.12, 0.18, 0.3))
	b.prop("ceiling_lamp", V(0, AH - 0.12, -82), 0.0, "none"); b.light(0, AH - 0.8, -82, Color(0.95, 0.97, 1.0), 1.5, 10)
	b.spot("guardpost", 0, 0, -77.6, PI, "Lobby"); b.nav(0, 0, -82); b.nav(0, 0, -88.5); b.nav(0, 0, -92)
	# guard locker room
	b.zone("Guard Locker Room", AX0, AZ0, -16, -76, {"access": "staff", "indoor": true, "parent": "Administration"})
	for i in 4: b.prop("locker_bank", V(-26.3 + i * 2.55, 0, -85.4), 0.0)
	b.prop("locker_bank", V(-27.4, 0, -81.5), PI / 2)
	b.prop("bench", V(-22, 0, -82.5), 0.0); b.prop("bench", V(-19.5, 0, -82.5), 0.0)
	named.uniform_locker = b.act({"p": V(-20.2, 1, -84.9), "kind": "pickup", "item": "uniform", "label": "Search locker #14", "once": true, "id": "uniform14"})
	b.prop("ceiling_lamp", V(-22, AH - 0.12, -81), 0.0, "none"); b.light(-22, AH - 0.8, -81, Color(0.95, 0.97, 1.0), 1.2, 9); b.nav(-22, 0, -80)
	# records
	b.zone("Records Room", -16, AZ0, -6, -76, {"access": "staff", "indoor": true, "parent": "Administration"})
	for i in 5: b.prop("filing_cabinet", V(-15.4, 0, -85 + i * 0.65), PI / 2)
	for i in 4: b.prop("filing_cabinet", V(-6.6, 0, -85 + i * 0.65), -PI / 2)
	b.prop("office_desk", V(-11, 0, -80), 0.0); b.prop("office_chair", V(-11, 0, -80.8), 0.0)
	b.act({"p": V(-15, 1, -82.6), "kind": "note", "note": "file_carter", "label": "Read file: CARTER, M."})
	b.prop("ceiling_lamp", V(-11, AH - 0.12, -81), 0.0, "none"); b.light(-11, AH - 0.8, -81, Color(1, 0.95, 0.85), 1.0, 8); b.nav(-11, 0, -80)
	# captain's office
	b.zone("Captain's Office", 6, AZ0, 16, -76, {"access": "staff", "indoor": true, "parent": "Administration"})
	b.prop("office_desk", V(11, 0, -82), PI); b.prop("office_chair", V(11, 0, -83), PI); b.prop("filing_cabinet", V(15.4, 0, -84), -PI / 2); b.prop("bookshelf", V(11, 0, -85.6), 0.0)
	b.prop("office_chair", V(10.3, 0, -80.6), 0.0); b.prop("office_chair", V(11.7, 0, -80.6), 0.0)
	named.ledger = b.act({"p": V(15.2, 1, -84), "kind": "evidence", "item": "ledger", "label": "Force the cabinet drawer", "once": true, "id": "ledger"})
	b.act({"p": V(11, 1, -82), "kind": "note", "note": "voss_memo", "label": "Read memo on desk"})
	b.spot("work", 11, 0, -83, 0.0, "Captain's Office", {"job": "voss"})
	b.prop("ceiling_lamp", V(11, AH - 0.12, -81), 0.0, "none"); b.light(11, AH - 0.8, -81, Color(1, 0.9, 0.75), 1.0, 8)
	b.sign("CAPT. H. VOSS", V(11, 2.2, -76.12), PI, 0.12, Color(0.12, 0.1, 0.05))
	# warden's office
	b.zone("Warden's Office", 16, AZ0, AX1, -76, {"access": "staff", "indoor": true, "parent": "Administration"})
	b.prop("office_desk", V(22, 0, -82), PI); b.prop("office_chair", V(22, 0, -83), PI); b.prop("bookshelf", V(19, 0, -85.6), 0.0); b.prop("bookshelf", V(25, 0, -85.6), 0.0)
	b.box(26.8, 0, -80, 27.6, 1.0, -79, "metal_paint"); b.box(27.55, 0.5, -79.7, 27.62, 0.7, -79.5, "steel", false)
	named.safe = b.act({"p": V(27.2, 0.6, -79.5), "kind": "safe", "label": "Wall safe", "once": true, "id": "safe"})
	b.act({"p": V(22, 1, -82), "kind": "note", "note": "warden_calendar", "label": "Desk calendar"})
	b.box(17, 0.02, -83, 21, 0.03, -78, "metal_red", false, false)
	b.spot("work", 22, 0, -83, 0.0, "Warden's Office", {"job": "warden"})
	b.prop("ceiling_lamp", V(22, AH - 0.12, -81), 0.0, "none"); b.light(22, AH - 0.8, -81, Color(1, 0.88, 0.7), 1.1, 8)
	b.sign("WARDEN A. CRANE", V(22, 2.2, -76.12), PI, 0.12, Color(0.12, 0.1, 0.05))
	# guard station
	b.zone("Guard Station", AX0, -72, -12, AZ1, {"access": "staff", "indoor": true, "parent": "Administration"})
	b.box(-27, 0, -70, -14, 0.9, -69.3, "metal_paint")
	for i in 6: b.box(-26.5 + i * 2.1, 0.92, -70, -24.8 + i * 2.1, 2.0, -69.95, "screen", false, false)
	b.prop("office_chair", V(-24, 0, -68.6), PI); b.prop("office_chair", V(-18, 0, -68.6), PI)
	for i in 3: b.prop("locker_bank", V(-25 + i * 2.6, 0, -64.6), PI)
	b.spot("guardpost", -24, 0, -68.5, PI, "Guard Station"); b.spot("guardpost", -18, 0, -68.5, PI, "Guard Station")
	named.key_hook = b.act({"p": V(-16, 1.2, -69.6), "kind": "pickup", "item": "maintkey", "label": "Key hook: MAINT", "once": true, "id": "maintkey_hook"})
	b.prop("ceiling_lamp", V(-20, AH - 0.12, -68), 0.0, "none"); b.light(-20, AH - 0.8, -68, Color(0.9, 0.95, 1), 1.2, 9); b.nav(-20, 0, -68)
	# visitation
	b.zone("Visitation", -12, -72, 8, AZ1, {"access": "staff", "indoor": true, "parent": "Administration"})
	for i in 6:
		var vx = -10 + i * 3.0
		b.box(vx - 1.2, 0, -68.2, vx + 1.2, 0.8, -67.8, "wood"); b.box(vx - 1.2, 0.8, -68.03, vx + 1.2, 2.2, -67.97, "glass", true, false, true)
		b.prop("payphone", V(vx + 1.0, -0.6, -68.25), PI, "none"); b.prop("office_chair", V(vx, 0, -66.6), PI); b.prop("office_chair", V(vx, 0, -69.4), 0.0)
	b.prop("ceiling_lamp", V(-2, AH - 0.12, -66), 0.0, "none"); b.light(-2, AH - 0.8, -66, Color(0.95, 0.97, 1), 1.2, 10)
	# checkpoint & break room
	b.zone("Security Checkpoint", 8, -72, 16, AZ1, {"access": "staff", "indoor": true, "parent": "Administration"})
	b.box(9, 0, -70, 10, 0.9, -66, "metal_paint"); b.box(13, 0, -69, 13.8, 2.2, -68.6, "metal_bare")
	b.spot("guardpost", 9.5, 0, -67.5, PI / 2, "Security Checkpoint"); b.light(12, AH - 0.8, -68, Color(0.9, 0.95, 1), 1.0, 8); b.prop("ceiling_lamp", V(12, AH - 0.12, -68), 0.0, "none")
	b.zone("Staff Break Room", 16, -72, AX1, AZ1, {"access": "staff", "indoor": true, "parent": "Administration"})
	b.prop("table_round", V(22, 0, -68), 0.0); b.prop("vending_machine", V(27.2, 0, -70), -PI / 2); b.box(17, 0, -65, 27.5, 0.9, -64.4, "wood_dark")
	b.act({"p": V(18, 1, -64.8), "kind": "container", "loot": ["coffee", "cigarettes", "snack"], "label": "Search cupboard", "id": "breakroom_cup"})
	b.prop("ceiling_lamp", V(22, AH - 0.12, -68), 0.0, "none"); b.light(22, AH - 0.8, -68, Color(1, 0.9, 0.75), 1.0, 8)
	b.spot("sit", 22, 0, -67, PI, "Staff Break Room"); b.spot("sit", 21, 0, -68.8, 0.0, "Staff Break Room")
	b.prop("cctv", V(AX1 + 0.5, 4, AZ1 + 0.5), PI * 0.75, "none"); cameras.append({"p": V(AX1 + 0.5, 4, AZ1 + 0.5), "dir": PI * 0.75, "fov": 0.9, "range": 26.0})
	# parking
	var py = terrain_height(0, -115)
	b.box(-34, py - 0.06, -132, 34, py + 0.03, -102, "asphalt", false, false)
	var cols = [Color(0.08, 0.08, 0.09), Color(0.4, 0.04, 0.03), Color(0.6, 0.6, 0.6), Color(0.05, 0.12, 0.25)]
	for i in 12:
		if rng.randf() < 0.75: b.prop("car", V(-28 + i * 5, terrain_height(-28 + i * 5, -108), -108), 0.0)
		if rng.randf() < 0.5: b.prop("car", V(-28 + i * 5, terrain_height(-28 + i * 5, -125), -125), PI)
	b.zone("Parking Lot", -34, -132, 34, -98.5, {"access": "staff", "outer": true})

# ---------------------------------------------------------------- cell blocks
func _cell_block(letter: String, zoff: float, wall_mat: String) -> void:
	var X0 = -104.5; var X1 = -61.5; var Z0 = -58.0 + zoff; var Z1 = -10.0 + zoff; var H = 8.0
	var entZ = -34.0 + zoff
	var inner = wall_mat + "|cinder_cream"
	shell(X0, Z0, X1, Z1, H, "concrete_raw", inner, "concrete_floor", {
		"e": [op(entZ - 1.4, entZ + 1.4, 3.0), win(Z0 + 4, Z0 + 7, 5, 7), win(Z1 - 7, Z1 - 4, 5, 7)],
		"n": [win(-90, -86, 5, 7.2), win(-80, -76, 5, 7.2)], "s": [win(-90, -86, 5, 7.2), win(-80, -76, 5, 7.2)]}, {"label": "BLOCK " + letter, "ceil": "concrete_raw"})
	b.zone("Cell Block " + letter, X0, Z0, X1, Z1, {"access": "public", "indoor": true, "block": letter})
	named["block_door_" + letter] = door(-61.5, 0, entZ, "z", 2.6, 3, "swing", {"name": "Block %s Entrance" % letter, "auto": true})
	b.sign("CELL BLOCK " + letter, V(-61.15, 3.6, entZ), PI / 2, 0.5, Color(0.1, 0.15, 0.22))
	b.sign("CELL BLOCK " + letter, V(-61.85, 3.6, entZ), -PI / 2, 0.5, Color(0.1, 0.15, 0.22))
	drainpipe(-61.1, entZ + 6, 0, H, -PI / 2)
	# pipe chase behind the west cells
	wall_z(-102.25, Z0 + 0.25, Z1 - 0.25, 0, 3.3, 0.3, ["concrete_raw", inner], [op(-57.4, -56.4, 2.4)] if letter == "A" else [])
	wall_z(-102.25, Z0 + 0.25, Z1 - 0.25, 3.5, 6.8, 0.3, ["concrete_raw", wall_mat])
	b.box(-104.25, 3.3, Z0, -102.1, 3.5, Z1, "concrete_raw")
	wall_x(Z1 - 1.5, -104.25, -102.4, 0, 3.3, 0.3, "concrete_raw")
	var z = Z0 + 1.0
	while z < Z1 - 2:
		b.box(-103.96, 0, z - 0.06, -103.84, 3.3, z + 0.06, "metal_bare", false); z += 2.5
	b.prop("pipe_run", V(-103.7, 2.8, Z0 + 4), 0.0, "none"); b.prop("pipe_run", V(-103.7, 2.8, Z0 + 8), 0.0, "none")
	if letter == "A":
		b.zone("Pipe Chase", -104.25, Z0, -102.25, Z1 - 1.5, {"access": "staff", "indoor": true, "secret": true, "priority": 3})
		b.light(-103.2, 2.6, -46, Color(1, 0.7, 0.45), 0.7, 7); b.light(-103.2, 2.6, -30, Color(1, 0.7, 0.45), 0.5, 7)
	# cells
	for tier in 2:
		for side in 2:
			for i in 14:
				if side == 1 and (i == 7 or i == 8): continue
				var fy = tier * 3.5; var za = Z0 + 2 + i * 3.0; var zb = za + 3.0
				var back = -102.1 if side == 0 else -61.75; var front = -98.0 if side == 0 else -66.0
				var dir = 1.0 if side == 0 else -1.0
				var cname = "%s-%d%02d" % [letter, tier + 1, side * 14 + i + 1]
				b.box(minf(back, front), fy, za - 0.1, maxf(back, front), fy + 3.3, za + 0.1, wall_mat)
				if i == 13 or (side == 1 and i == 6): b.box(minf(back, front), fy, zb - 0.1, maxf(back, front), fy + 3.3, zb + 0.1, wall_mat)
				var door_w = 1.1; var dz0 = za + 0.25
				b.prop_node("cell_bars", Transform3D(Basis(Vector3.UP, -PI / 2).scaled(Vector3((zb - 0.1 - (dz0 + door_w)) / 1.9, 1, 1)), V(front, fy, dz0 + door_w)))
				b.collider(V(front - 0.04, fy, dz0 + door_w), V(front + 0.04, fy + 3.3, zb - 0.1), true)
				b.collider(V(front - 0.04, fy + 3.22, za), V(front + 0.04, fy + 3.3, zb), true)
				var d = door(front, fy, dz0 + door_w / 2.0, "z", door_w, 3.2, "bars", {"name": "Cell " + cname, "cell": cname, "schedule": "cell", "no_nav": true})
				var cx = (back + front) / 2.0
				b.prop("bunk", V(back + dir * 0.55, fy, (za + zb) / 2.0 + 0.2), 0.0)
				b.prop("toilet_sink", V(front - dir * 0.6, fy, zb - 0.45), PI)
				b.prop("cell_desk", V(back + dir * 2.1, fy, zb - 0.4), PI)
				b.prop("ceiling_lamp", V(cx, fy + 3.28, (za + zb) / 2.0), 0.0, "none", 0.5)
				var inside = b.nav(cx + dir * 0.3, fy, za + 1.6, "cell"); var outside = b.nav(front + dir * 1.0, fy, za + 1.6, "cellout")
				b.link(inside, outside); inside.door = d; outside.door = d
				var bed = b.spot("bed", back + dir * 0.55, fy, (za + zb) / 2.0 + 0.2, 0.0, "Cell " + cname, {"cell": cname, "inside": inside.id, "door": d})
				b.zone("Cell " + cname, minf(back, front), za, maxf(back, front), zb, {"y0": fy - 0.5, "y1": fy + 3.3, "access": "cell", "cell": cname, "indoor": true, "parent": "Cell Block " + letter, "priority": 4})
				cells[cname] = {"door": d, "bed": bed, "inside": inside, "out": outside, "tier": tier, "side": side, "za": za, "zb": zb, "front": front, "back": back, "y": fy}
				if rng.randf() < 0.3: b.graffiti(["|||| ||", "JESUS SAVES", "NIA", "23 YRS", "FREEDOM", "M + J", "13", "SOON"][rng.randi() % 8], V(back + dir * 0.03, fy + 1.6, za + 1.3), PI / 2 * dir, Color(0.15, 0.13, 0.1), 0.18)
	# upper tier slabs + catwalks + bridges
	b.box(-102.1, 3.3, Z0 + 0.25, -96.5, 3.5, Z1 - 0.25, "concrete_dark"); b.box(-67.5, 3.3, Z0 + 0.25, -61.75, 3.5, Z1 - 0.25, "concrete_dark")
	b.box(-96.5, 3.3, Z0 + 0.25, -67.5, 3.5, Z0 + 1.75, "concrete_dark"); b.box(-96.5, 3.3, Z1 - 1.75, -67.5, 3.5, Z1 - 0.25, "concrete_dark")
	var rail = func(x0: float, z0: float, x1: float, z1: float) -> void:
		var along_x = x1 - x0 > z1 - z0; var L = maxf(x1 - x0, z1 - z0); var t = 1.5
		while t < L:
			b.prop("railing", V(x0 + t if along_x else (x0 + x1) / 2, 3.5, (z0 + z1) / 2 if along_x else z0 + t), 0.0 if along_x else PI / 2, "none"); t += 3.0
		b.collider(V(x0, 3.5, z0), V(x1, 4.5, z1), true)
	rail.call(-96.56, Z0 + 1.75, -96.44, Z1 - 1.75); rail.call(-67.56, Z0 + 1.75, -67.44, Z1 - 1.75)
	rail.call(-96.5, Z0 + 1.69, -84, Z0 + 1.81); rail.call(-80, Z0 + 1.69, -67.5, Z0 + 1.81); rail.call(-96.5, Z1 - 1.81, -84, Z1 - 1.69); rail.call(-80, Z1 - 1.81, -67.5, Z1 - 1.69)
	b.box(-96.4, 3.38, Z0 + 1.8, -67.6, 3.4, Z1 - 1.8, "chainlink", false, false)
	# stairs (Blender stair flight is 10.5 m long, rising 3.5 m along +Z)
	for st in [[Z0 + 12.25, -1.0], [Z1 - 12.25, 1.0]]:
		var zs: float = st[0]; var dz: float = st[1]
		b.prop_node("stairs_metal", Transform3D(Basis(Vector3.UP, 0.0 if dz > 0 else PI).scaled(Vector3(2.0, 1, 1)), V(-82, 0, zs + dz * 5.25)))
		for k in 14:
			var za = zs + dz * k * 0.75; b.collider(V(-84, 0, minf(za, za + dz * 0.75)), V(-80, (k + 1) * 0.25, maxf(za, za + dz * 0.75)))
		b.collider(V(-84.1, 0, minf(zs, zs + dz * 10.5)), V(-84, 4.5, maxf(zs, zs + dz * 10.5)), true); b.collider(V(-80, 0, minf(zs, zs + dz * 10.5)), V(-79.9, 4.5, maxf(zs, zs + dz * 10.5)), true)
		b.link(b.nav(-82, 0, zs - dz * 1.2, "stair"), b.nav(-82, 3.5, zs + dz * 11.2, "stair"))
	# dayroom
	for tz in [[-91, -48], [-91, -40], [-91, -28], [-91, -20], [-73, -48], [-73, -40], [-73, -20], [-75, -28]]:
		b.prop("table_round", V(tz[0], 0, tz[1] + zoff), 0.0)
		for k in 4:
			var a = k * PI / 2 + PI / 4; b.spot("sit", tz[0] + sin(a) * 0.95, 0, tz[1] + zoff + cos(a) * 0.95, a + PI, "Cell Block " + letter, {"table": V(tz[0], 0, tz[1] + zoff)})
	b.prop("tv", V(-97.5, 2.6, -34 + zoff), PI / 2, "none"); b.prop("tv", V(-62.2, 2.6, -46 + zoff), -PI / 2, "none")
	for i in 3: b.prop("payphone", V(-79 + i * 1.0, 0, Z1 - 0.4), PI, "none")
	b.prop("vending_machine", V(-96.9, 0, -36.5 + zoff), PI / 2)
	var bx = -82.0; var bz = -34.0 + zoff
	b.box(bx - 2.5, 0, bz - 2, bx + 2.5, 1.1, bz + 2, "metal_paint")
	for s in [-1, 1]: b.box(bx - 2.5, 1.1, bz + s * 2 - 0.03, bx + 2.5, 2.6, bz + s * 2 + 0.03, "glass", true, false, true)
	b.box(bx - 2.6, 2.6, bz - 2.1, bx + 2.6, 2.75, bz + 2.1, "metal_paint")
	for i in 4: b.box(bx - 1.6 + i * 0.85, 1.1, bz - 1.2, bx - 0.9 + i * 0.85, 1.6, bz - 1.15, "screen", false, false)
	b.spot("guardpost", bx + 3.2, 0, bz, -PI / 2, "Cell Block " + letter); b.spot("guardpost", -82, 3.5, Z0 + 1.0, 0.0, "Cell Block " + letter)
	b.sign("QUIET HOURS\n22:00 - 06:00", V(-61.85, 2.4, -43 + zoff), -PI / 2, 0.22, Color(0.4, 0.06, 0.04))
	b.sign("TIER 2", V(-82, 5.4, Z0 + 0.3), 0.0, 0.3, Color(0.15, 0.15, 0.15))
	z = Z0 + 6
	while z < Z1 - 4:
		for lx in [-90.0, -74.0]: b.prop("hanging_lamp", V(lx, H - 0.1, z), 0.0, "none"); b.light(lx, H - 1.8, z, Color(0.85, 0.92, 1.0), 2.6, 16, "indoor", lx == -90.0 and int(z) % 18 == 0)
		z += 9.0
	z = Z0 + 4
	while z < Z1:
		b.light(-100, 2.6, z, Color(1, 0.85, 0.65), 0.6, 7); b.light(-64, 2.6, z, Color(1, 0.85, 0.65), 0.6, 7); z += 12.0
	for nx in [-94, -88, -82, -76, -70]:
		var nz = Z0 + 4
		while nz <= Z1 - 4: b.nav(nx, 0, nz); nz += 6.0
	var cz = Z0 + 4
	while cz <= Z1 - 3:
		b.nav(-97.2, 3.5, cz, "catwalk"); b.nav(-66.8, 3.5, cz, "catwalk"); b.nav(-96.5, 0, cz); b.nav(-67.3, 0, cz); cz += 6.0
	for p in [[-90, Z0 + 1], [-74, Z0 + 1], [-90, Z1 - 1], [-74, Z1 - 1]]: b.nav(p[0], 3.5, p[1], "catwalk")
	b.graffiti("IRON SAINTS\nrun this tier", V(-62.0, 1.6, Z0 + 3), -PI / 2, Color(0.6, 0.08, 0.06))
	if letter == "B": b.graffiti("R.I.P. LIL DRE", V(-97.97, 1.5, Z1 - 5), PI / 2, Color(0.85, 0.85, 0.85))
	var area = Area3D.new(); var cs = CollisionShape3D.new(); var bs = BoxShape3D.new(); bs.size = Vector3(X1 - X0, H, Z1 - Z0); cs.shape = bs
	area.position = V((X0 + X1) / 2, H / 2, (Z0 + Z1) / 2); area.add_child(cs); area.reverb_bus_enabled = true; area.reverb_bus_name = "Reverb"; area.reverb_bus_amount = 0.7
	area.collision_layer = 0; area.collision_mask = 0; add_child(area)
	if letter == "A":
		# the player's cell: storytelling + the vent
		named.vent = b.act({"p": V(-101.9, 0.4, -41.6), "kind": "vent", "label": "Loose vent grate", "r": 1.3, "to": V(-103.3, 0, -41.6), "id": "vent"})
		named.vent_back = b.act({"p": V(-102.6, 0.4, -41.6), "kind": "vent", "label": "Crawl back through the vent", "r": 1.0, "to": V(-101.2, 0, -41.8), "back": true, "id": "vent_back"})
		b.box(-102.12, 0.15, -42.0, -102.08, 0.65, -41.2, "steel", false)
		named.stash = b.act({"p": V(-101.9, 1.1, -43.0), "kind": "stash", "label": "Loose block (stash)", "r": 1.3})
		named.bed = b.act({"p": V(-100.6, 0.6, -42.3), "kind": "bed", "label": "Sleep", "r": 1.4})
		b.act({"p": V(-98.6, 1.1, -41.3), "kind": "mirror", "label": "Look in the mirror", "r": 1.0})
		b.act({"p": V(-100.0, 0.9, -41.4), "kind": "note", "note": "letter_nia", "label": "Read Nia's letter", "r": 1.2})
		b.graffiti("||||| ||||| ||||| |||", V(-102.05, 1.5, -43.4), PI / 2, Color(0.12, 0.1, 0.08), 0.15)
		named.chase_hatch = b.act({"p": V(-103.3, 0.3, -56.8), "kind": "hatch", "label": "Rusted floor hatch", "to": V(-103.3, -5, -56.8), "r": 1.2})
		b.box(-104, 0, -57.5, -102.6, 0.04, -56.1, "metal_paint", false)
		named.maint_door = door(-102.25, 0, -56.9, "z", 1, 2.4, "swing", {"name": "Maintenance Door", "locked": "maintkey", "no_nav": true})
		ladder(-103.3, -56.4, -5, 0, PI)

# ---------------------------------------------------------------- solitary
func _solitary() -> void:
	var SX0 = -46.0; var SX1 = -24.0; var SZ0 = -58.0; var SZ1 = -40.0
	shell(SX0, SZ0, SX1, SZ1, 4, "concrete_raw", "cinder_grey", "concrete_dark", {"e": [op(-50, -48, 2.5)]}, {"label": "SEG"})
	b.zone("Solitary Confinement", SX0, SZ0, SX1, SZ1, {"access": "staff", "indoor": true})
	named.shu_door = door(-24, 0, -49, "z", 2, 2.5, "swing", {"name": "Segregation Unit", "locked": "staff"})
	b.sign("SEGREGATION UNIT", V(-23.6, 3.0, -49), PI / 2, 0.3, Color(0.35, 0.05, 0.04))
	wall_z(-36, SZ0 + 0.25, SZ1 - 0.25, 0, 4, 0.3, "cinder_grey", [op(-50, -48, 2.4)])
	named.shu_cells = []
	for i in 6:
		var za = SZ0 + 0.25 + i * 2.95; var zb = za + 2.95
		b.box(SX0 + 0.25, 0, za - 0.1, -36, 4, za + 0.1, "cinder_grey")
		b.box(SX0 + 0.5, 0, za + 0.4, SX0 + 1.3, 0.45, zb - 0.4, "concrete_raw"); b.box(SX0 + 0.55, 0.45, za + 0.5, SX0 + 1.25, 0.55, zb - 0.6, "mattress", false)
		b.prop("toilet_sink", V(-37.2, 0, za + 0.7), -PI / 2)
		var d = door(-36, 0, (za + zb) / 2, "z", 1.0, 2.3, "swing", {"name": "Isolation Cell", "locked": "staff", "no_nav": true})
		named.shu_cells.append({"p": V(-40, 0, (za + zb) / 2), "door": d})
		b.prop("ceiling_lamp", V(-40, 3.9, (za + zb) / 2), 0.0, "none", 0.4)
		if i % 2 == 0: b.light(-40, 3.3, (za + zb) / 2, Color(1, 0.9, 0.7), 0.5, 5)
	b.graffiti("they hear you\nwhen you scream", V(-45.7, 1.4, -42), PI / 2, Color(0.6, 0.55, 0.5))
	b.prop("office_desk", V(-28, 0, -45), -PI / 2); b.prop("office_chair", V(-29, 0, -45), PI / 2)
	b.spot("guardpost", -29, 0, -45, PI / 2, "Solitary Confinement")
	var z = SZ0 + 3
	while z < SZ1:
		b.prop("ceiling_lamp", V(-30, 3.88, z), 0.0, "none"); b.light(-30, 3.2, z, Color(0.95, 0.97, 1), 0.8, 8); b.nav(-30, 0, z); z += 5.0
	b.act({"p": V(-27.5, 1, -45), "kind": "note", "note": "shu_log", "label": "Read the segregation log"})

# ---------------------------------------------------------------- cafeteria & kitchen
func _cafeteria() -> void:
	var CX0 = 62.0; var CX1 = 104.0; var CZ0 = -58.0; var CZ1 = -24.0; var CH = 5.0
	shell(CX0, CZ0, CX1, CZ1, CH, "concrete_raw", "cinder_green|cinder_cream", "tiles_green", {
		"w": [op(-42, -38, 3.0), win(-54, -48, 2.2, 4.2), win(-32, -26, 2.2, 4.2)], "e": [op(-50, -47, 3.0)], "n": [win(70, 76, 2.2, 4.2)]}, {"label": "MESS HALL", "ceil": "concrete_floor"})
	b.zone("Cafeteria", CX0, CZ0, 90, CZ1, {"access": "public", "indoor": true})
	b.zone("Kitchen", 90, CZ0, CX1, CZ1, {"access": "work", "indoor": true, "work": "kitchen"})
	door(62, 0, -40, "z", 4, 3, "swing", {"name": "Cafeteria", "auto": true})
	named.kitchen_back = door(104, 0, -48.5, "z", 3, 3, "swing", {"name": "Kitchen Delivery Door", "locked": "staff"})
	b.sign("DINING HALL", V(61.65, 3.6, -40), -PI / 2, 0.45, Color(0.14, 0.2, 0.1))
	for r in 4:
		for c in 3:
			var tx = 67 + c * 7.5; var tz = -53 + r * 7.0
			b.prop("cafeteria_table", V(tx, 0, tz), 0.0)
			for s in [-1, 1]:
				var t = -1.65
				while t <= 1.7: b.spot("sit", tx + t, 0, tz + s * 0.75, PI if s > 0 else 0.0, "Cafeteria", {"eat": true, "table": V(tx, 0, tz)}); t += 0.66
	wall_z(90, CZ0 + 0.25, CZ1 - 0.25, 0, CH, 0.25, "cinder_white", [op(-56, -54, 2.4), {"a": -46.0, "b": -34.0, "bottom": 0.95, "top": 2.2, "frame": false}])
	b.prop("serving_counter", V(88.9, 0, -40), PI / 2)
	b.prop("serving_tray_stack", V(87.2, 0.9, -46.5), 0.0, "none")
	named.kitchen_door = door(90, 0, -55, "z", 2, 2.4, "swing", {"name": "Kitchen", "locked": "kitchen"})
	for i in 4: b.prop("stove", V(98, 0, -55 + i * 2.6), -PI / 2)
	b.box(96.5, 3.2, -57, 99.5, 3.8, -45, "metal_bare")
	b.box(92, 0, -36, 103.5, 0.9, -34.8, "metal_bare"); b.box(93, 0, -44, 95, 0.9, -38, "metal_bare")
	for i in 5: b.prop("barrel", V(102.8, 0, -41 + i * 0.8), 0.0)
	b.prop("shelf_metal", V(101, 0, -27), 0.0); b.prop("shelf_metal", V(95.5, 0, -27), 0.0)
	named.kitchen_spots = []
	for p in [[96.8, -54], [96.8, -51], [94, -41], [94, -37], [100, -35.6], [89.2, -40], [89.2, -36]]:
		named.kitchen_spots.append(b.spot("work", p[0], 0, p[1], PI / 2 if p[0] > 96 else (-PI / 2 if p[0] < 90 else PI), "Kitchen", {"job": "kitchen"}))
	b.act({"p": V(101, 1, -27.5), "kind": "container", "loot": ["sugar", "yeast", "snack", "spoon"], "label": "Search the pantry", "restricted": true, "id": "pantry"})
	named.food = b.act({"p": V(87.2, 1, -40), "kind": "food", "label": "Take a tray", "r": 2.4})
	b.act({"p": V(94, 1, -40.5), "kind": "pickup", "item": "knife", "label": "Paring knife", "once": true, "restricted": true, "id": "knife"})
	var x = 66.0
	while x < 88:
		var z = -53.0
		while z < -26: b.prop("ceiling_lamp", V(x, CH - 0.12, z), 0.0, "none"); b.light(x, CH - 0.8, z, Color(0.92, 0.96, 1), 1.2, 10); b.nav(x, 0, z - 2.0); z += 7.0
		x += 7.0
	var z2 = -52.0
	while z2 <= -28: b.prop("hanging_lamp", V(97, CH - 0.1, z2), 0.0, "none"); b.light(97, CH - 1.6, z2, Color(1, 0.85, 0.65), 1.4, 10); z2 += 6.0
	for p in [[93, -50], [93, -40], [100, -38], [88.8, -55]]: b.nav(p[0], 0, p[1])
	b.spot("guardpost", 64, 0, -46, PI / 2, "Cafeteria"); b.spot("guardpost", 85, 0, -28, PI, "Cafeteria")
	b.sign("NO TALKING IN LINE", V(89.85, 2.6, -40), -PI / 2, 0.22, Color(0.4, 0.06, 0.04))
	b.prop("dumpster", V(106.2, 0, -42), PI / 2); b.prop("dumpster", V(106.2, 0, -36), PI / 2)
	drainpipe(104.6, -30, 0, CH, -PI / 2)
	var area = Area3D.new(); var cs = CollisionShape3D.new(); var bs = BoxShape3D.new(); bs.size = Vector3(28, CH, 34); cs.shape = bs; area.position = V(76, CH / 2, -41)
	area.add_child(cs); area.reverb_bus_enabled = true; area.reverb_bus_name = "Reverb"; area.reverb_bus_amount = 0.5; area.collision_layer = 0; add_child(area)

# ---------------------------------------------------------------- gym & showers
func _gym() -> void:
	var GX0 = 62.0; var GX1 = 104.0; var GZ0 = -16.0; var GZ1 = 22.0; var GH = 6.0
	shell(GX0, GZ0, GX1, GZ1, GH, "concrete_raw", "cinder_blue|cinder_white", "concrete_dark", {
		"w": [op(-2, 2, 3.0), win(-12, -6, 3, 5), win(5, 9, 3, 5)], "n": [win(80, 86, 3, 5)]}, {"label": "GYM"})
	b.zone("Gym", GX0, GZ0, GX1, 8, {"access": "public", "indoor": true})
	b.zone("Showers", GX0, 8, GX1, GZ1, {"access": "public", "indoor": true})
	door(62, 0, 0, "z", 4, 3, "swing", {"name": "Gym", "auto": true})
	b.sign("GYMNASIUM", V(61.65, 3.8, 0), -PI / 2, 0.45, Color(0.12, 0.12, 0.22))
	b.box(66, 0.0, -14, 100, 0.03, 6, "leather", false, false)
	for i in 5: b.prop("weight_bench", V(68 + i * 3, 0, -10), 0.0); b.spot("workout", 68 + i * 3, 0, -10, 0.0, "Gym", {"act": "bench"})
	b.prop("weight_rack", V(69, 0, -15.3), 0.0); b.prop("weight_rack", V(73, 0, -15.3), 0.0)
	for i in 4: b.prop("punching_bag", V(86 + i * 3, 0, -12), 0.0, "box"); b.spot("workout", 86 + i * 3, 0, -11.2, PI, "Gym", {"act": "bag"})
	b.prop("boxing_ring", V(87, 0, -1), 0.0, "none")
	b.collider(V(84, 0, -4), V(90, 0.72, 2)); b.collider(V(84, 0.72, -4.05), V(90, 2.0, -3.95), true); b.collider(V(84, 0.72, 1.95), V(90, 2.0, 2.05), true)
	b.collider(V(83.95, 0.72, -4), V(84.05, 2.0, 2), true); b.collider(V(89.95, 0.72, -4), V(90.05, 2.0, 2), true)
	named.ring = V(87, 0.72, -1)
	for p in [[81.5, -1, PI / 2], [87, 3.6, PI], [87, -5.5, 0.0]]: b.spot("stand", p[0], 0, p[1], p[2], "Gym", {"act": "watch"})
	for i in 6: b.spot("workout", 70 + i * 2, 0, 0, 0.0, "Gym", {"act": "pushup"})
	named.rope = b.act({"p": V(99, 1, -14.8), "kind": "pickup", "item": "rope", "label": "Climbing rope (coiled)", "once": true, "id": "rope"})
	b.box(98, 0, -15.5, 100, 2.2, -15, "metal_bare")
	var x = 68.0
	while x < 102:
		var z = -12.0
		while z < 8: b.prop("hanging_lamp", V(x, GH - 0.1, z), 0.0, "none"); b.light(x, GH - 1.7, z, Color(0.9, 0.95, 1), 2.0, 13); z += 7.0
		x += 8.0
	x = 66.0
	while x < 102:
		var z = -12.0
		while z <= 6:
			if not (x > 80 and x < 94 and z > -7 and z < 5): b.nav(x, 0, z)
			z += 6.0
		x += 6.0
	b.spot("guardpost", 64, 0, -6, PI / 2, "Gym")
	# showers
	wall_x(8, GX0 + 0.25, GX1 - 0.25, 0, GH, 0.25, ["cinder_white", "tiles_white"], [op(70, 72, 2.5)])
	b.box(GX0 + 0.25, 0.02, 8.2, GX1 - 0.25, 0.04, GZ1 - 0.25, "tiles_white", false, false)
	b.box(GX0 + 0.25, 0, GZ1 - 0.4, GX1 - 0.25, 2.4, GZ1 - 0.25, "tiles_white")
	for i in 10:
		var sx = 76 + i * 2.6; b.prop("shower_head", V(sx, 0, GZ1 - 0.45), PI, "none"); b.spot("shower", sx, 0, GZ1 - 1.3, PI, "Showers")
	for i in 6: b.prop("sink", V(64.6, 0, 10 + i * 1.8), PI / 2)
	b.prop("bench", V(70, 0, 15), PI / 2); b.prop("locker_bank", V(74.5, 0, 8.45), 0.0)
	x = 68.0
	while x < 102: b.prop("ceiling_lamp", V(x, GH - 0.12, 15), 0.0, "none"); b.light(x, GH - 0.8, 15, Color(0.9, 0.95, 1), 1.0, 9); b.nav(x, 0, 14); x += 8.0
	b.nav(71, 0, 10)
	b.act({"p": V(64.6, 1.2, 13.6), "kind": "mirror", "label": "Look in the mirror"})
	b.act({"p": V(76, 1, 20.5), "kind": "shower", "label": "Take a shower", "r": 2.0})
	b.graffiti("WATCH YOUR BACK\nin here", V(103.7, 1.6, 15), -PI / 2, Color(0.15, 0.15, 0.15))
	drainpipe(104.6, -8, 0, GH, -PI / 2)
	var area = Area3D.new(); var cs = CollisionShape3D.new(); var bs = BoxShape3D.new(); bs.size = Vector3(42, GH, 14); cs.shape = bs; area.position = V(83, GH / 2, 15)
	area.add_child(cs); area.reverb_bus_enabled = true; area.reverb_bus_name = "Reverb"; area.reverb_bus_amount = 0.85; area.collision_layer = 0; add_child(area)

# ---------------------------------------------------------------- medical
func _medical() -> void:
	var MX0 = 62.0; var MX1 = 104.0; var MZ0 = 30.0; var MZ1 = 58.0; var MH = 4.5
	for r in [[MX0, MZ0, 96.6, MZ1], [99.4, MZ0, MX1, MZ1], [96.6, MZ0, 99.4, 40], [96.6, 50, 99.4, MZ1]]: b.box(r[0], -0.3, r[1], r[2], 0.02, r[3], "tiles_white", false, false)
	shell(MX0, MZ0, MX1, MZ1, MH, "cinder_white", "cinder_white", "", {"w": [op(43, 45.5, 2.8), win(34, 38, 1.3, 3), win(50, 54, 1.3, 3)]}, {"label": "INFIRMARY", "ceil": "concrete_floor"})
	b.zone("Medical Wing", MX0, MZ0, MX1, MZ1, {"access": "public", "indoor": true})
	door(62, 0, 44.25, "z", 2.5, 2.8, "swing", {"name": "Infirmary", "auto": true})
	b.sign("INFIRMARY", V(61.65, 3.4, 44.25), -PI / 2, 0.4, Color(0.45, 0.05, 0.05))
	wall_x(51, 70, MX1 - 0.25, 0, MH, 0.2, "cinder_white", [op(76, 77.2, 2.4), op(86, 87.2, 2.4)])
	wall_z(70, MZ0 + 0.25, MZ1 - 0.25, 0, MH, 0.2, "cinder_white", [op(43.6, 45, 2.4), op(33, 34.2, 2.4), op(53.5, 54.7, 2.4)])
	wall_x(40, 70.1, MX1 - 0.25, 0, MH, 0.2, "cinder_white", [op(80, 81.2, 2.4)])
	wall_z(96, 40.1, 50.9, 0, MH, 0.2, "cinder_white", [op(49, 50.4, 2.4)])
	b.zone("Infirmary Reception", MX0, MZ0, 70, MZ1, {"access": "public", "indoor": true, "parent": "Medical Wing"})
	b.box(66, 0, 40, 66.8, 1.0, 47, "wood_dark")
	for i in 5: b.prop("office_chair", V(63, 0, 49 + i * 0.7), -PI / 2)
	b.spot("guardpost", 68, 0, 42, -PI / 2, "Infirmary Reception")
	for i in 4: b.spot("sit", 63, 0, 49 + i * 0.7, -PI / 2, "Infirmary Reception")
	for p in [[66, 44], [66, 34], [66, 54]]: b.nav(p[0], 0, p[1])
	b.prop("ceiling_lamp", V(66, MH - 0.12, 44), 0.0, "none"); b.light(66, MH - 0.8, 44, Color(0.92, 0.96, 1), 1.4, 10)
	b.zone("Infirmary Ward", 70, MZ0, 104, 40, {"access": "public", "indoor": true, "parent": "Medical Wing"})
	for i in 6:
		b.prop("med_bed", V(73 + i * 4, 0, 32.4), 0.0); b.box(75 + i * 4, 0.3, 31, 75.05 + i * 4, 2.2, 35.5, "blanket", false)
		b.spot("bed", 73 + i * 4, 0.3, 32.4, 0.0, "Infirmary Ward", {"med": true})
	var x = 74.0
	while x < 96: b.prop("ceiling_lamp", V(x, MH - 0.12, 35), 0.0, "none"); b.light(x, MH - 0.8, 35, Color(0.92, 0.96, 1), 1.1, 9); b.nav(x, 0, 37.5); x += 6.0
	named.med_bed = V(73, 0.75, 32.4)
	b.zone("Doctor's Office", 70, 51, 86, MZ1, {"access": "staff", "indoor": true, "parent": "Medical Wing"})
	b.prop("office_desk", V(78, 0, 55), 0.0); b.prop("office_chair", V(78, 0, 55.9), 0.0); b.prop("bookshelf", V(73, 0, 57.6), PI); b.prop("filing_cabinet", V(85.4, 0, 56), -PI / 2)
	b.act({"p": V(78, 1, 55), "kind": "note", "note": "okafor_notes", "label": "Dr. Okafor's notes"})
	b.prop("ceiling_lamp", V(78, MH - 0.12, 54.5), 0.0, "none"); b.light(78, MH - 0.8, 54.5, Color(1, 0.9, 0.75), 1.0, 8); b.nav(76.6, 0, 52.5)
	b.spot("work", 78, 0, 55.9, PI, "Doctor's Office", {"job": "doctor"})
	b.zone("Pharmacy", 86, 51, MX1, MZ1, {"access": "staff", "indoor": true, "parent": "Medical Wing"})
	named.pharm_door = door(86.6, 0, 51, "x", 1.2, 2.4, "swing", {"name": "Pharmacy", "locked": "medkey"})
	b.prop("shelf_metal", V(93, 0, 57.4), 0.0); b.prop("shelf_metal", V(97, 0, 57.4), 0.0); b.prop("shelf_metal", V(95, 0, 53.6), 0.0)
	b.act({"p": V(95, 1, 56.5), "kind": "container", "loot": ["painkillers", "bandage", "sedative", "heartmeds"], "label": "Search the medicine shelves", "restricted": true, "id": "pharmacy"})
	b.prop("ceiling_lamp", V(95, MH - 0.12, 55.5), 0.0, "none"); b.light(95, MH - 0.8, 55.5, Color(0.92, 0.96, 1), 1.0, 8)
	b.zone("Exam Rooms", 70, 40, 96, 51, {"access": "public", "indoor": true, "parent": "Medical Wing"})
	for ex in [74.0, 84.0]: b.prop("med_bed", V(ex, 0, 46), PI / 2); b.prop("sink", V(ex + 4, 0, 50.7), PI); b.prop("ceiling_lamp", V(ex + 2, MH - 0.12, 45.5), 0.0, "none"); b.light(ex + 2, MH - 0.8, 45.5, Color(0.92, 0.96, 1), 1.1, 8)
	wall_z(81, 40.1, 50.9, 0, MH, 0.2, "cinder_white", [op(41, 42.2, 2.4)])
	b.act({"p": V(74, 1, 46), "kind": "heal", "label": "Treat injuries (first aid)", "r": 1.8})
	b.act({"p": V(89, 1, 50.6), "kind": "container", "loot": ["bandage", "bandage", "painkillers"], "label": "Search the supply cabinet", "id": "medsupply"})
	b.nav(77, 0, 42); b.nav(88, 0, 45)
	# stairwell down to the old morgue
	b.zone("Basement Stairs", 96, 40, 104, 51, {"access": "staff", "indoor": true, "parent": "Medical Wing"})
	named.basement_door = door(96, 0, 49.7, "z", 1.4, 2.4, "swing", {"name": "Basement", "locked": "medkey"})
	for k in 20:
		var zb = 50.0 - k * 0.5; b.box(96.6, -5.3, zb - 0.5, 99.4, -(k + 1) * 0.25, zb, "concrete_raw")
	b.box(96.6, -5.3, 37.6, 99.4, -5, 40, "concrete_raw")
	wall_z(96.5, 37.5, 50.9, -5, 0, 0.2, "concrete_raw", [{"a": 37.8, "b": 39.8, "top": -2.6, "frame": false}]); wall_z(99.5, 37.5, 50.9, -5, 0, 0.2, "concrete_raw"); wall_x(37.6, 96.5, 99.6, -5, 0, 0.2, "concrete_raw")
	b.box(99.45, 0, 40, 99.55, 1.0, 50, "metal_yellow")
	b.nav(98, -5, 39); b.nav(98, 0, 50.4)
	b.light(98, -1.5, 45, Color(0.85, 0.95, 1), 0.6, 8)

# ---------------------------------------------------------------- library & chapel
func _library() -> void:
	var LX0 = -56.0; var LX1 = -34.0; var LZ0 = 64.0; var LZ1 = 84.0; var LH = 5.0
	shell(LX0, LZ0, LX1, LZ1, LH, "brick", "cinder_rust|cinder_cream", "wood", {"n": [op(-46, -44, 2.8), win(-54, -50, 1.5, 3.8), win(-40, -36, 1.5, 3.8)], "w": [win(70, 74, 1.5, 3.8)]}, {"label": "LIBRARY"})
	b.zone("Library", LX0, LZ0, -45, LZ1, {"access": "public", "indoor": true})
	b.zone("Chapel", -45, LZ0, LX1, LZ1, {"access": "public", "indoor": true})
	door(-45, 0, LZ0, "x", 2, 2.8, "swing", {"name": "Library", "auto": true})
	b.sign("LIBRARY  ·  CHAPEL", V(-45, 3.4, LZ0 - 0.3), PI, 0.4, Color(0.16, 0.11, 0.07))
	wall_z(-45.5, LZ0 + 6, LZ1 - 0.25, 0, LH, 0.2, "cinder_cream", [op(72, 74, 2.6)])
	for i in 5:
		b.prop("bookshelf", V(-53.5, 0, 70 + i * 2.4), 0.0); b.prop("bookshelf", V(-49, 0, 70 + i * 2.4), 0.0)
	b.prop("bookshelf", V(-55.6, 0, 79), PI / 2); b.prop("cafeteria_table", V(-51, 0, 66.8), 0.0)
	for t in [-1.0, 0.0, 1.0]:
		b.spot("sit", -51 + t, 0, 66.05, 0.0, "Library"); b.spot("sit", -51 + t, 0, 67.55, PI, "Library")
	b.prop("office_desk", V(-48, 0, 82.5), PI); b.prop("office_chair", V(-48, 0, 83.3), PI)
	b.spot("work", -48, 0, 83.3, PI, "Library", {"job": "library"})
	named.rug = b.act({"p": V(-54.6, 0.2, 78.8), "kind": "rug", "label": "Worn rug", "r": 1.3})
	b.box(-55.3, 0.02, 77.9, -53.9, 0.04, 79.7, "metal_red", false, false)
	named.lib_hatch = b.act({"p": V(-54.6, 0.3, 78.8), "kind": "hatch", "label": "Trapdoor", "to": V(-54.6, -5, 78.8), "hidden": true, "r": 1.1})
	ladder(-54.6, 78.4, -5, 0, 0.0)
	var x = -54.0
	while x < -46:
		var z = 67.0
		while z < 84: b.prop("hanging_lamp", V(x, LH - 0.1, z), 0.0, "none"); b.light(x, LH - 1.6, z, Color(1, 0.82, 0.6), 1.0, 8); z += 5.0
		x += 4.0
	for p in [[-47, 67], [-47, 75], [-47, 81], [-46.5, 73]]: b.nav(p[0], 0, p[1])
	b.act({"p": V(-49, 1, 70), "kind": "note", "note": "flood_1974", "label": "Browse: county history"})
	b.act({"p": V(-49, 1, 77.2), "kind": "container", "loot": ["book", "paperclip", "paperclip"], "label": "Browse the shelves", "id": "libshelf"})
	for r in 6:
		for s in [-1, 1]:
			var px = -39.5 + s * 2.6; var pz = 68 + r * 2.0
			b.prop("pew", V(px, 0, pz), 0.0)
			for k in [-1, 0, 1]: b.spot("sit", px + k * 1.1, 0, pz - 0.05, PI, "Chapel")
	b.prop("altar", V(-39.5, 0.0, 81.6), PI); b.box(-42, 0, 80, -37, 0.2, 83.5, "wood_dark")
	b.light(-39.5, 3.8, 82.5, Color(1, 0.75, 0.45), 2.0, 10, "indoor", true)
	for p in [[-39.5, 66], [-39.5, 74], [-39.5, 79]]: b.nav(p[0], 0, p[1])
	b.spot("stand", -39.5, 0.2, 80.6, PI, "Chapel", {"act": "preach"})
	b.prop("hanging_lamp", V(-39.5, LH - 0.1, 70), 0.0, "none"); b.light(-39.5, LH - 1.6, 70, Color(1, 0.8, 0.55), 1.2, 9)
	b.prop("hanging_lamp", V(-39.5, LH - 0.1, 76), 0.0, "none"); b.light(-39.5, LH - 1.6, 76, Color(1, 0.8, 0.55), 1.2, 9)
	drainpipe(-33.6, 78, 0, LH, -PI / 2)
	named.rope_point = b.act({"p": V(-45, LH + 0.9, 83.4), "kind": "rope", "label": "Throw the rope to the perimeter wall", "r": 2.2})
	named.fence_cut = b.act({"p": V(-45, 1.0, 97.4), "kind": "fence", "label": "Cut through the outer fence", "r": 2.5, "to": V(-45, 0.3, 100.5)})

# ---------------------------------------------------------------- workshop, warehouse, power
func _workshop() -> void:
	var KX0 = -28.0; var KX1 = 4.0; var KZ0 = 62.0; var KZ1 = 84.0; var KH = 5.5
	shell(KX0, KZ0, KX1, KZ1, KH, "concrete_raw", "cinder_grey|cinder_white", "concrete_dark", {"n": [op(-14, -10, 3.2), win(-26, -20, 3, 4.8), win(-4, 2, 3, 4.8)]}, {"label": "WORKSHOP"})
	b.zone("Workshop", KX0, KZ0, KX1, KZ1, {"access": "work", "indoor": true, "work": "workshop"})
	door(-12, 0, KZ0, "x", 4, 3.2, "swing", {"name": "Workshop", "locked": "worktime"})
	b.sign("INDUSTRIES  ·  PLATE SHOP", V(-12, 4.0, KZ0 - 0.3), PI, 0.38, Color(0.22, 0.18, 0.05))
	named.work_spots = []
	for r in 3:
		for c in 4:
			var wx = -24 + c * 6.5; var wz = 68 + r * 5.0
			b.prop("workbench", V(wx, 0, wz), 0.0)
			named.work_spots.append(b.spot("work", wx, 0, wz - 0.9, 0.0, "Workshop", {"job": "workshop"}))
			b.prop("hanging_lamp", V(wx, KH - 0.1, wz), 0.0, "none"); b.light(wx, KH - 1.6, wz, Color(0.9, 0.95, 1), 1.4, 10)
	b.prop("shelf_metal", V(-26.6, 0, 74), PI / 2); b.prop("shelf_metal", V(-26.6, 0, 77), PI / 2); b.prop("shelf_metal", V(2.6, 0, 74), -PI / 2); b.prop("shelf_metal", V(2.6, 0, 77), -PI / 2)
	for i in 6: b.prop("pallet_boxes", V(-20 + i * 2.2, 0, 82.5), 0.0)
	named.screwdriver = b.act({"p": V(-17.5, 1.05, 78), "kind": "pickup", "item": "screwdriver", "label": "Screwdriver", "once": true, "restricted": true, "id": "screwdriver"})
	named.fuse = b.act({"p": V(2.4, 1, 70), "kind": "pickup", "item": "fuse", "label": "Insulated fuse puller", "once": true, "restricted": true, "id": "fuse"})
	b.act({"p": V(-26.2, 1, 73), "kind": "container", "loot": ["wire", "tape", "scrap", "battery", "paperclip"], "label": "Search the parts bins", "restricted": true, "id": "partsbins"})
	var x = -24.0
	while x < 2: b.nav(x, 0, 65); x += 6.0
	x = -27.0
	while x < 2: b.nav(x, 0, 75.5); x += 6.5
	b.spot("guardpost", -12, 0, 64, PI, "Workshop")
	b.sign("SAFETY FIRST\n0 DAYS SINCE INCIDENT", V(3.65, 3.0, 66), -PI / 2, 0.2, Color(0.12, 0.35, 0.12))
	drainpipe(-28.4, 70, 0, KH, PI / 2)

func _warehouse() -> void:
	var HX0 = 12.0; var HX1 = 44.0; var HZ0 = 62.0; var HZ1 = 84.0; var HH = 6.0
	shell(HX0, HZ0, HX1, HZ1, HH, "concrete_raw", "cinder_grey", "concrete_dark", {"n": [op(18, 21, 3.0)], "s": [{"a": 22.0, "b": 30.0, "top": 4.5, "frame": false}]}, {"label": "WAREHOUSE"})
	b.zone("Warehouse", HX0, HZ0, HX1, HZ1, {"access": "work", "indoor": true, "work": "warehouse"})
	door(19.5, 0, HZ0, "x", 3, 3, "swing", {"name": "Warehouse", "locked": "worktime"})
	named.dock_door = door(26, 0, HZ1, "x", 8, 4.5, "gate", {"name": "Loading Dock", "locked": "staff", "no_nav": true})
	for r in 3:
		for c in 2:
			for k in 3: b.prop("shelf_metal", V(15 + c * 18 + k * 2.5, 0, 67 + r * 5), 0.0)
	for i in 8: b.prop("pallet_boxes", V(15 + (i % 4) * 2, 0, 81 - floor(i / 4.0) * 1.5), 0.0)
	named.carts = []
	for i in 3:
		var cx = 34 + i * 2.2
		b.prop("laundry_cart", V(cx, 0, 81), 0.0); named.carts.append(b.act({"p": V(cx, 1, 81), "kind": "cart", "label": "Laundry cart", "r": 1.4}))
	named.cutters = b.act({"p": V(42.5, 1, 64), "kind": "pickup", "item": "cutters", "label": "Bolt cutters", "once": true, "restricted": true, "id": "cutters"})
	b.box(41.6, 0, 63, 43.6, 1, 64.5, "metal_red")
	var x = 16.0
	while x < 44:
		var z = 66.0
		while z < 84: b.prop("hanging_lamp", V(x, HH - 0.1, z), 0.0, "none"); b.light(x, HH - 1.6, z, Color(0.9, 0.95, 1), 1.3, 10); z += 6.0
		x += 7.0
	x = 15.0
	while x < 44: b.nav(x, 0, 64.5); x += 7.0
	x = 15.0
	while x < 44: b.nav(x, 0, 79); x += 9.0
	named.dock_spots = [b.spot("work", 20, 0, 79, 0.0, "Warehouse", {"job": "warehouse"}), b.spot("work", 24, 0, 75, 0.0, "Warehouse", {"job": "warehouse"}), b.spot("work", 38, 0, 70, 0.0, "Warehouse", {"job": "warehouse"})]
	b.spot("guardpost", 30, 0, 82, 0.0, "Warehouse"); b.spot("guardpost", 20, 0, 64, PI, "Warehouse")
	b.box(20, -0.3, 84.25, 32, 1.1, 87, "concrete_raw")
	b.zone("Loading Dock", 20, 84, 32, 90, {"access": "staff"})
	named.truck_spot = V(26, 0, 88.5)
	drainpipe(44.4, 70, 0, HH, -PI / 2)

func _powerhouse() -> void:
	shell(54, 68, 70, 84, 4, "concrete_raw", "cinder_grey", "concrete_dark", {"n": [op(61, 63, 2.5)]}, {"label": "POWER"})
	b.zone("Power House", 54, 68, 70, 84, {"access": "staff", "indoor": true})
	door(62, 0, 68, "x", 2, 2.5, "swing", {"name": "Power House", "locked": "maintkey"})
	b.sign("DANGER  HIGH VOLTAGE", V(62, 3.2, 67.7), PI, 0.25, Color(0.7, 0.55, 0.05), Color(0.05, 0.05, 0.05))
	b.prop("generator", V(62, 0, 76.5), 0.0)
	b.prop("electrical_panel", V(69.3, 0, 71.5), -PI / 2)
	named.breaker = b.act({"p": V(68.9, 1.6, 71.5), "kind": "breaker", "label": "Main breaker panel", "r": 1.5})
	b.light(62, 3.5, 72, Color(1, 0.85, 0.6), 1.2, 10); b.light(62, 3.5, 81, Color(1, 0.85, 0.6), 1.2, 10)
	b.prop("dumpster", V(52.8, 0, 76), PI / 2); drainpipe(70.4, 76, 0, 4, -PI / 2)
	b.prop("cctv", V(54, 3.8, 67.6), PI * 1.1, "none"); cameras.append({"p": V(54, 3.8, 67.6), "dir": PI * 1.1, "fov": 0.9, "range": 22.0})

# ---------------------------------------------------------------- yard
func _yard() -> void:
	b.zone("Yard", -58, -60, 60, 58, {"access": "public", "outdoor": true, "priority": -2})
	# running track (ring mesh)
	var ring = TorusMesh.new(); ring.inner_radius = 18.0; ring.outer_radius = 21.0; ring.rings = 64; ring.ring_segments = 3
	var rmi = b.mesh_instance(ring, "court", Transform3D(Basis().scaled(Vector3(1.45, 0.002, 1.0)), V(6, 0.02, 12)), false)
	var inner = CylinderMesh.new(); inner.top_radius = 18.0; inner.bottom_radius = 18.0; inner.height = 0.02; inner.radial_segments = 64
	b.mesh_instance(inner, "grass", Transform3D(Basis().scaled(Vector3(1.45, 1, 1)), V(6, 0.0, 12)), false)
	for i in 12:
		var a = i * TAU / 12.0; b.nav(6 + cos(a) * 19.5 * 1.45, 0, 12 + sin(a) * 19.5, "track")
	named.track = {"c": V(6, 0, 12), "rx": 19.5 * 1.45, "rz": 19.5}
	# basketball
	b.box(-52, 0, -36, -28, 0.025, -18, "court", false, false)
	for r in [[-51.8, -35.8, -28.2, -35.7], [-51.8, -18.3, -28.2, -18.2], [-51.8, -35.8, -51.7, -18.2], [-28.3, -35.8, -28.2, -18.2], [-40.05, -35.8, -39.95, -18.2]]: b.box(r[0], 0.025, r[1], r[2], 0.03, r[3], "plastic_white", false, false)
	b.prop("basketball_hoop", V(-53.4, 0, -27), PI / 2); b.prop("basketball_hoop", V(-26.6, 0, -27), -PI / 2)
	for i in 8: b.spot("hoop", -48 + (i % 4) * 5, 0, -32 + floor(i / 4.0) * 9, 0.0, "Basketball Court", {"act": "hoop"})
	b.zone("Basketball Court", -52, -36, -28, -18, {"access": "public", "outdoor": true, "parent": "Yard"})
	# weight pit
	b.box(34, 0, -42, 54, 0.15, -26, "concrete_raw")
	for i in 6:
		var wx = 37 + (i % 3) * 6.0; var wz = -38 + floor(i / 3.0) * 7
		b.prop("weight_bench", V(wx, 0.15, wz), 0.0); b.spot("workout", wx, 0.15, wz, 0.0, "Weight Pit", {"act": "bench"})
	b.prop("weight_rack", V(44, 0.15, -27), PI)
	for i in 4: b.spot("workout", 38 + i * 4, 0.15, -30, 0.0, "Weight Pit", {"act": "pushup"})
	b.zone("Weight Pit", 34, -42, 54, -26, {"access": "public", "outdoor": true, "parent": "Yard", "faction": "saints"})
	b.spot("stand", 33, 0, -34, PI / 2, "Weight Pit", {"act": "watch"}); b.spot("stand", 46, 0.15, -27.5, PI, "Weight Pit", {"act": "lean", "voss_meet": true})
	# bleachers (8 m sections facing -X)
	for i in 3:
		var bz = 2.0 + i * 8.0
		b.prop("bleachers", V(-26, 0, bz + 4), -PI / 2, "none")
		for r in 5:
			b.collider(V(-26.0 + r * 0.6 - 0.18, 0, bz), V(-26.0 + r * 0.6 + 0.18, 0.45 * (r + 1), bz + 8))
			var sz = bz + 0.6
			while sz < bz + 7.6: b.spot("sit", -26.0 + r * 0.6, 0.45 * (r + 1) - 0.45, sz, -PI / 2, "Bleachers"); sz += 1.2
	b.zone("Bleachers", -27, 0, -22, 26, {"access": "public", "outdoor": true, "parent": "Yard"})
	for p in [[34, -12, 0.0], [34, -4, 0.0], [44, -12, 0.0], [44, -4, 0.0], [-40, 6, PI / 2], [-40, 16, PI / 2], [-40, 26, PI / 2], [38, 40, 0.0], [46, 46, 0.0]]:
		b.prop("picnic_table", V(p[0], 0, p[1]), p[2])
		var bas = Basis(Vector3.UP, p[2])
		for s in [-1, 1]:
			for t in [-0.5, 0.5]:
				var sp: Vector3 = V(p[0], 0, p[1]) + bas * V(t, 0, s * 0.65)
				b.spot("sit", sp.x, 0, sp.z, p[2] + (PI if s > 0 else 0.0), "Yard", {"table": V(p[0], 0, p[1])})
	b.prop("handball_wall", V(22, 0, 44.3), 0.0)
	b.graffiti("ASHGROVE\nNEVER FORGET", V(22, 2.6, 44.62), 0.0, Color(0.8, 0.78, 0.6), 0.9)
	for i in 4: b.spot("stand", 16 + i * 4, 0, 42.6, 0.0, "Yard", {"act": "lean"})
	b.prop("guard_shack", V(-3, 0, -47.5), 0.0, "none")
	b.collider(V(-6, 0, -50), V(0, 1.2, -49.9)); b.collider(V(-6, 0, -45.1), V(0, 1.2, -45)); b.collider(V(-6, 0, -50), V(-5.9, 3, -45)); b.collider(V(-0.1, 0, -50), V(0, 1.2, -45)); b.collider(V(-6.3, 3, -50.3), V(0.3, 3.3, -44.7))
	named.shack = V(-3, 0, -47.5)
	b.spot("guardpost", 1.2, 0, -47.5, PI / 2, "Yard"); b.spot("guardpost", 10, 0, 30, 0.0, "Yard"); b.spot("guardpost", -20, 0, 50, PI, "Yard"); b.spot("guardpost", 52, 0, 10, -PI / 2, "Yard")
	b.spot("nap", -3, 0, -48.4, 0.0, "Yard", {"act": "nap"})
	for p in [[-45, -45], [-15, -55], [20, -50], [50, -45], [-50, 0], [-20, 35], [30, 25], [55, 0], [-50, 50], [0, 52], [40, 52], [-10, 10], [55, 30]]:
		b.prop("light_pole", V(p[0], 0, p[1]), 0.0, "box"); b.light(p[0], 8.6, p[1], Color(1.0, 0.8, 0.5), 3.5, 24, "pole")
	for c in [[-15, -55, 0.4], [50, -45, -0.8], [-50, 50, 2.4], [55, 30, -2.0]]:
		b.prop("cctv", V(c[0] + 0.3, 7.5, c[1]), c[2], "none"); cameras.append({"p": V(c[0], 7.5, c[1]), "dir": c[2], "fov": 0.8, "range": 32.0})
	_fence_line(V(-58, 0, 58), V(50, 0, 58), [-14.0, -6.0])
	named.industry_gate = door(-10, 0, 58, "x", 8, 4, "gate", {"name": "Industry Gate", "locked": "worktime"})
	_fence_line(V(50, 0, 58), V(50, 0, 62), []); _fence_line(V(50, 0, 62), V(58, 0, 62), [])
	b.sign("INDUSTRY ZONE\nWORK DETAIL ONLY", V(-16, 3.2, 57.8), PI, 0.25, Color(0.22, 0.18, 0.05))
	b.zone("Industry Zone", -58, 58, 110, 90, {"access": "work", "outdoor": true, "priority": -1})
	for p in [[-30, -10], [30, -20], [0, 40], [50, 20], [-45, 40], [10, -40]]: b.prop("trash_can", V(p[0], 0, p[1]), 0.0)
	for i in 6: b.prop("bench", V(-12 + i * 4, 0, -56), 0.0); b.spot("sit", -12 + i * 4, 0, -56.1, 0.0, "Yard")
	var x = -54.0
	while x <= 56:
		var z = -54.0
		while z <= 54:
			if not (x > -48 and x < -22 and z < -38): b.nav(x, 0, z)
			z += 8.0
		x += 8.0
	x = -54.0
	while x <= 104:
		var z = 60.0
		while z <= 88: b.nav(x, 0, z); z += 6.0
		x += 8.0
	var zz = -86.0
	while zz <= 88: b.nav(-106.5, 0, zz); b.nav(56, 0, zz); b.nav(107, 0, zz); zz += 8.0
	x = -100.0
	while x <= 100: b.nav(x, 0, -88); b.nav(x, 0, -61.5); x += 8.0
	zz = -56.0
	while zz <= 60: b.nav(-59.5, 0, zz); b.nav(59, 0, zz); zz += 6.0
	for p in [[-12, 56], [-12, 60], [19.5, 60], [-45, 62], [-61.5 + 1.2, -34], [-61.5 + 1.2, 32]]: b.nav(p[0], 0, p[1])
	b.act({"p": V(-40, 0.3, 27), "kind": "pickup", "item": "cigarettes", "label": "Dropped cigarettes", "once": true, "id": "yard_cigs"})
	b.act({"p": V(23, 0.6, 43.9), "kind": "note", "note": "kite_wall", "label": "A note tucked in a crack"})
	b.act({"p": V(-57, 0.3, -14), "kind": "pickup", "item": "scrap", "label": "Rusted metal strip", "once": true, "id": "yard_scrap"})

# ---------------------------------------------------------------- tunnels
func _tunnels() -> void:
	var F = -5.0; var H = 2.6
	var seg = func(x0: float, z0: float, x1: float, z1: float, opts := {}) -> void:
		var along_x = absf(x1 - x0) > absf(z1 - z0); var w: float = opts.get("w", 2.4); var h: float = opts.get("h", H)
		var a0 = minf(x0, x1) if along_x else minf(z0, z1); var a1 = maxf(x0, x1) if along_x else maxf(z0, z1); var c = z0 if along_x else x0
		var bx = func(a: float, e: float, p0: float, p1: float, y0: float, y1: float, mat: String) -> void:
			if along_x: b.box(a, y0, p0, e, y1, p1, mat)
			else: b.box(p0, y0, a, p1, y1, e, mat)
		bx.call(a0, a1, c - w / 2, c + w / 2, F - 0.3, F, "concrete_dark")
		bx.call(a0, a1, c - w / 2 - 0.3, c + w / 2 + 0.3, F + h, F + h + 0.3, "tunnel_brick")
		for sd in [[c - w / 2 - 0.3, c - w / 2, opts.get("gn", [])], [c + w / 2, c + w / 2 + 0.3, opts.get("gp", [])]]:
			var cur = a0
			var gl: Array = sd[2].duplicate(); gl.sort_custom(func(p, q): return p[0] < q[0])
			for g in gl:
				if g[0] > cur: bx.call(cur, g[0], sd[0], sd[1], F, F + h, "tunnel_brick")
				cur = g[1]
			if a1 > cur: bx.call(cur, a1, sd[0], sd[1], F, F + h, "tunnel_brick")
		var t = a0 + 2.0
		while t < a1 - 1.0:
			b.prop("pipe_run", V(t, F + h - 0.35, c - w / 2 + 0.3) if along_x else V(c - w / 2 + 0.3, F + h - 0.35, t), PI / 2 if along_x else 0.0, "none"); t += 4.0
		if not opts.get("dark", false):
			t = a0 + 6.0
			while t < a1:
				var lp = V(t, F + h - 0.3, c) if along_x else V(c, F + h - 0.3, t)
				b.box(lp.x - 0.12, F + h - 0.12, lp.z - 0.12, lp.x + 0.12, F + h, lp.z + 0.12, "lamp", false, false); b.light(lp.x, lp.y - 0.2, lp.z, Color(1, 0.65, 0.35), 0.9, 9, "tunnel"); t += 14.0
		t = a0 + 2.0
		while t < a1: b.nav(t if along_x else c, F, c if along_x else t, "tunnel"); t += 8.0
		var area = Area3D.new(); var cs = CollisionShape3D.new(); var bs = BoxShape3D.new(); bs.size = Vector3(a1 - a0, h, w) if along_x else Vector3(w, h, a1 - a0); cs.shape = bs
		area.position = V((a0 + a1) / 2, F + h / 2, c) if along_x else V(c, F + h / 2, (a0 + a1) / 2); area.add_child(cs); area.reverb_bus_enabled = true; area.reverb_bus_name = "Reverb"; area.reverb_bus_amount = 1.0; area.collision_layer = 0; add_child(area)
	seg.call(-104.5, -59, -45.8, -59, {"gp": [[-104.2, -102.4], [-48.3, -45.9]]})
	b.box(-104.8, F, -60.5, -104.5, F + H, -57.5, "tunnel_brick"); b.box(-45.8, F, -60.5, -45.5, F + H, -57.5, "tunnel_brick")
	b.box(-104.2, F - 0.3, -57.8, -102.4, F, -55.8, "concrete_dark")
	b.box(-104.5, F, -55.8, -102.1, F + 5, -55.5, "tunnel_brick"); b.box(-104.5, F, -57.8, -104.2, F + 5, -55.5, "tunnel_brick"); b.box(-102.4, F, -57.8, -102.1, F + 5, -55.5, "tunnel_brick")
	b.zone("Utility Tunnels", -105, -61, -44, -55, {"y0": -6, "y1": -1, "access": "staff", "underground": true, "secret": true, "priority": 6})
	seg.call(-47.1, -57.8, -47.1, 66)
	b.zone("Old Service Tunnel", -49, -58, -45, 66, {"y0": -6, "y1": -1, "access": "staff", "underground": true, "secret": true, "priority": 6})
	b.act({"p": V(-47.1, F + 0.6, 10), "kind": "note", "note": "tunnel_carving", "label": "Words scratched into the brick"})
	b.graffiti("R.D. 1974\nTHE WATER KNOWS THE WAY", V(-45.92, F + 1.2, 10), -PI / 2, Color(0.75, 0.7, 0.6), 0.25)
	b.box(-46.4, F, 30, -45.95, F + 0.25, 31.6, "fabric", false)
	b.act({"p": V(-46.2, F + 0.3, 31), "kind": "pickup", "item": "flashlight", "label": "Remains (search)", "once": true, "id": "remains"})
	# boiler room under the library
	var RX0 = -55.6; var RX1 = -30.0; var RZ0 = 66.0; var RZ1 = 80.0
	b.box(RX0, F - 0.3, RZ0, RX1, F, RZ1, "concrete_dark"); b.box(RX0, F + 4, RZ0, RX1, F + 4.3, RZ1, "concrete_raw")
	wall_x(RZ0, RX0, RX1, F, F + 4, 0.4, "tunnel_brick", [{"a": -48.3, "b": -45.9, "top": F + H, "frame": false}])
	wall_x(RZ1, RX0, RX1, F, F + 4, 0.4, "tunnel_brick", [{"a": -42.2, "b": -39.8, "top": F + H, "frame": false}])
	wall_z(RX0, RZ0, RZ1, F, F + 4, 0.4, "tunnel_brick"); wall_z(RX1, RZ0, RZ1, F, F + 4, 0.4, "tunnel_brick", [{"a": 72.8, "b": 75.2, "top": F + H, "frame": false}])
	b.zone("Boiler Room", RX0, RZ0, RX1, RZ1, {"y0": -6, "y1": -0.5, "access": "staff", "underground": true, "secret": true, "priority": 6})
	b.prop("boiler", V(-44, F, 72), 0.0); b.prop("boiler", V(-36, F, 72), PI, "box", 0.75)
	b.light(-40, F + 3.4, 69, Color(1, 0.5, 0.25), 2.0, 14, "tunnel", true); b.light(-50, F + 3.4, 77, Color(1, 0.5, 0.25), 1.4, 12, "tunnel")
	for p in [[-50, 68], [-32, 78], [-50, 77], [-40, 69], [-40, 78.5], [-34, 75.5]]: b.nav(p[0], F, p[1], "tunnel")
	b.act({"p": V(-33, F + 1, 68), "kind": "container", "loot": ["tape", "wire", "battery", "scrap"], "label": "Old toolbox", "id": "toolbox"})
	b.act({"p": V(-54.8, F + 1, 72), "kind": "note", "note": "ray_1974", "label": "Faded work order (1974)"})
	b.prop("crate", V(-53.5, F, 68.5), 0.3); b.prop("crate", V(-53.6, F + 1, 68.5), 0.1, "box", 0.8); b.prop("barrel", V(-32, F, 79), 0.0)
	# storm drain to the river
	seg.call(-41, 80, -41, 128, {"dark": true})
	named.grate = b.act({"p": V(-41, F + 1, 94.4), "kind": "grate", "label": "Rusted iron grate", "r": 1.8})
	named.grate_node = b.prop_node("grate", Transform3D(Basis(), V(-41, F, 95)))
	var gb = StaticBody3D.new(); gb.collision_layer = 8; var gcs = CollisionShape3D.new(); var gbs = BoxShape3D.new(); gbs.size = Vector3(2.4, H, 0.2); gcs.shape = gbs; gb.add_child(gcs); gb.position = V(-41, F + H / 2, 95); add_child(gb)
	named.grate_body = gb
	b.zone("Storm Drain", -43, 80, -39, 167, {"y0": -6, "y1": 2, "access": "staff", "underground": true, "secret": true, "drain": true, "priority": 6})
	seg.call(-41, 128, -41, 136, {"h": 1.25, "dark": true})
	b.box(-42.5, F + 1.55, 128, -39.5, F + H + 0.3, 136, "tunnel_brick", false)
	for i in 5: b.prop("rock", V(-41.8 + rng.randf() * 1.6, F, 128.5 + i * 1.5), rng.randf() * TAU, "none", 0.3)
	seg.call(-41, 136, -41, 150, {"dark": true})
	b.light(-41, F + 2, 140, Color(0.4, 0.5, 0.65), 0.5, 10, "tunnel")
	var outF = -1.0; var N = 16
	for k in N:
		var z0 = 150.0 + k; var top = F + (outF - F) * (k + 1) / N
		b.box(-42.2, F - 0.3, z0, -39.8, top, z0 + 1, "concrete_dark"); b.box(-42.5, F, z0, -42.2, top + H, z0 + 1, "tunnel_brick"); b.box(-39.8, F, z0, -39.5, top + H, z0 + 1, "tunnel_brick")
		b.box(-42.5, top + H, z0, -39.5, top + H + 0.3, z0 + 1, "tunnel_brick")
		if k % 3 == 0: b.nav(-41, top, z0 + 0.5, "tunnel")
	named.outfall = V(-41, outF, 167)
	# east utility tunnel to the medical basement
	seg.call(-30, 74, 86.2, 74)
	seg.call(87.4, 75.2, 87.4, 52, {"gn": [[72.8, 75.2]]}); b.box(86.2, F, 75.2, 88.6, F + H, 75.5, "tunnel_brick")
	b.zone("East Utility Tunnel", -30, 72, 89, 76, {"y0": -6, "y1": -1, "access": "staff", "underground": true, "secret": true, "priority": 6})
	b.zone("East Utility Tunnel", 86, 52, 89, 76, {"y0": -6, "y1": -1, "access": "staff", "underground": true, "secret": true, "priority": 6})
	named.tunnel_gate = door(87.4, F, 60, "x", 2.4, 2.6, "gate", {"name": "Tunnel Gate", "locked": "maintkey"})
	b.act({"p": V(20, F + 0.5, 73.3), "kind": "container", "loot": ["cigarettes", "lighter", "phone"], "label": "Hidden smuggler stash", "id": "smuggler"})
	b.graffiti("L.M. CREW\nNO SNITCHES", V(30, F + 1.2, 72.85), 0.0, Color(0.85, 0.7, 0.2))

func _med_basement() -> void:
	var F = -5.0; var X0 = 76.0; var X1 = 96.5; var Z0 = 34.0; var Z1 = 52.0
	b.box(X0, F - 0.3, Z0, X1, F, Z1, "concrete_dark")
	wall_x(Z0, X0, 99.6, F, 0, 0.4, "cinder_white"); wall_x(Z1, X0, 99.6, F, 0, 0.4, "cinder_white", [{"a": 86.2, "b": 88.6, "top": F + 2.6, "frame": false}])
	wall_z(X0, Z0, Z1, F, 0, 0.4, "cinder_white"); wall_z(X1, Z0, Z1, F, -0.1, 0.2, "cinder_white", [{"a": 37.8, "b": 39.8, "top": F + 2.4, "frame": false}])
	b.box(X0, -0.4, Z0, X1, -0.3, Z1, "concrete_floor")
	b.zone("Medical Basement", X0, Z0, 99.6, Z1, {"y0": -6, "y1": -0.5, "access": "staff", "underground": true, "indoor": true, "priority": 6})
	for i in 6: b.box(77 + i * 1.1, F, 34.3, 78 + i * 1.1, F + 2, 35, "steel")
	b.prop("med_bed", V(83.2, F, 41.6), PI / 2)
	for i in 3: b.prop("filing_cabinet", V(90 + i * 0.6, F, 48.5), 0.0)
	b.prop("shelf_metal", V(80, F, 50.5), 0.0); b.prop("office_desk", V(88, F, 44), PI / 2)
	b.act({"p": V(88, F + 1, 44), "kind": "evidence", "item": "autopsy", "label": "Archived autopsy files", "once": true, "id": "autopsy"})
	b.prop("ceiling_lamp", V(86, -0.42, 43), 0.0, "none"); b.light(86, -1.0, 43, Color(0.85, 1, 0.92), 1.0, 14, "tunnel", true); b.light(80, -1.0, 48, Color(0.85, 1, 0.92), 0.5, 10, "tunnel")
	for p in [[80, 38], [88, 38], [92, 46], [80, 46], [87.4, 50.5]]: b.nav(p[0], F, p[1], "basement")

# ---------------------------------------------------------------- outside the walls
func _outside() -> void:
	# road north
	var rm = PlaneMesh.new(); rm.size = Vector2(9, 300); rm.subdivide_depth = 75
	var st = SurfaceTool.new(); st.create_from(rm, 0)
	var arrays = st.commit_to_arrays(); var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in vs.size(): var p = vs[i] + V(4, 0, -250); p.y = terrain_height(p.x, p.z) + 0.04; vs[i] = p
	arrays[Mesh.ARRAY_VERTEX] = vs; var road = ArrayMesh.new(); road.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	b.mesh_instance(road, "asphalt", Transform3D(), false)
	var z = -140.0
	while z > -390: b.prop("light_pole", V(9.5, terrain_height(9.5, z), z), 0.0); b.light(9.5, terrain_height(9.5, z) + 8.6, z, Color(1, 0.8, 0.5), 3.0, 22, "pole"); z -= 30.0
	for r in [[-128, -108, 128, -101], [-128, 101, 128, 108], [-128, -108, -121, 108], [121, -108, 128, 108]]: b.box(r[0], -0.06, r[1], r[2], 0.03, r[3], "asphalt", false, false)
	b.sign("ASHGROVE MAXIMUM SECURITY PENITENTIARY\nSTATE DEPARTMENT OF CORRECTIONS", V(12, 2.3 + terrain_height(12, -150), -150), PI, 0.32, Color(0.06, 0.18, 0.1))
	b.box(11.9, terrain_height(12, -150), -150.2, 12.1, terrain_height(12, -150) + 1.6, -150.1, "metal_paint")
	# river + bridge
	var wm = PlaneMesh.new(); wm.size = Vector2(800, 46)
	water = b.mesh_instance(wm, "water", Transform3D(Basis(), V(0, WATER_Y, RIVER_Z)), false)
	b.box(150, 0.6, RIVER_Z - 26, 158, 1.0, RIVER_Z + 26, "concrete_raw")
	for s in [150, 158]: b.box(s - 0.15, 1.0, RIVER_Z - 26, s + 0.15, 1.9, RIVER_Z + 26, "concrete_raw")
	for bz in [RIVER_Z - 10, RIVER_Z + 10]: b.box(152, -4, bz - 1, 156, 0.6, bz + 1, "concrete_raw")
	b.zone("Big Muddy River", -400, RIVER_Z - 20, 400, RIVER_Z + 20, {"outer": true, "priority": -4})
	for i in 18:
		var rx = -41 + rng.randf_range(-7, 7); var rz = 166 + rng.randf() * 8
		b.prop("rock", V(rx, terrain_height(rx, rz), rz), rng.randf() * TAU, "none", rng.randf_range(0.4, 1.0))
	# forest
	for i in 1400:
		var x = rng.randf_range(-370, 370); var zz = rng.randf_range(-370, 370)
		if absf(x) < 136 and absf(zz) < 116: continue
		if absf(x - 4) < 14 and zz < -100: continue
		if absf(zz - RIVER_Z) < 16: continue
		if x > -40 and x < 40 and zz < -100 and zz > -136: continue
		if absf(x - 154) < 10 and absf(zz - RIVER_Z) < 40: continue
		if absf(x + 41) < 12 and zz > 140 and zz < 182: continue
		var y = terrain_height(x, zz)
		b.prop("tree_pine" if rng.randf() < 0.88 else "tree_dead", V(x, y, zz), rng.randf() * TAU, "none", rng.randf_range(0.7, 1.5))
		if rng.randf() < 0.2: b.collider(V(x - 0.3, y, zz - 0.3), V(x + 0.3, y + 6, zz + 0.3))
	for i in 220:
		var x = rng.randf_range(-320, 320); var zz = rng.randf_range(-320, 320)
		if absf(x) < 128 and absf(zz) < 110: continue
		b.prop("bush" if rng.randf() < 0.6 else "rock", V(x, terrain_height(x, zz), zz), rng.randf() * TAU, "none", rng.randf_range(0.6, 1.6))
	# Mae's diner (a landmark and a way out)
	var gx = 40.0; var gz = -230.0; var gy = terrain_height(gx, gz)
	b.box(gx - 12, gy - 0.1, gz - 10, gx + 12, gy + 0.06, gz + 10, "asphalt", false, false)
	b.box(gx + 2, gy, gz - 6, gx + 12, gy + 4, gz + 4, "brick"); b.box(gx + 1.8, gy + 4, gz - 6.2, gx + 12.2, gy + 4.4, gz + 4.2, "roof")
	b.box(gx + 1.98, gy + 1, gz - 4, gx + 2.0, gy + 2.6, gz + 2, "lamp", false, false)
	b.box(gx - 10, gy + 4.5, gz - 4, gx - 2, gy + 5, gz + 4, "plastic_white")
	for d in [[-9, -3], [-3, -3], [-9, 3], [-3, 3]]: b.box(gx + d[0] - 0.2, gy, gz + d[1] - 0.2, gx + d[0] + 0.2, gy + 4.5, gz + d[1] + 0.2, "plastic_white")
	b.light(gx - 6, gy + 4.2, gz, Color(1, 0.95, 0.8), 4.0, 20, "pole"); b.light(gx + 6, gy + 3, gz - 7, Color(1, 0.25, 0.2), 2.0, 8, "pole")
	b.sign("MAE'S DINER  ·  GAS", V(gx + 1.9, gy + 5.4, gz - 1), -PI / 2, 0.8, Color(0.45, 0.05, 0.05), Color(1, 0.93, 0.75))
	b.prop("car", V(gx - 6, gy, gz), 0.0)
	b.zone("Mae's Diner", gx - 14, gz - 12, gx + 14, gz + 12, {"outer": true, "freedom": true, "priority": 2})
	var fx = -220.0; var fz = -40.0; var fy = terrain_height(fx, fz)
	b.box(fx - 6, fy, fz - 5, fx + 6, fy + 4, fz - 4.7, "wood_dark"); b.box(fx - 6, fy, fz + 4.7, fx + 6, fy + 4, fz + 5, "wood_dark")
	b.box(fx - 6, fy, fz - 5, fx - 5.7, fy + 4, fz + 5, "wood_dark"); b.box(fx + 5.7, fy, fz - 5, fx + 6, fy + 4, fz + 1, "wood_dark")
	b.box(fx - 6.5, fy + 4, fz - 5.5, fx + 6.5, fy + 4.3, fz + 5.5, "roof")
	b.zone("Abandoned Farmhouse", fx - 8, fz - 8, fx + 8, fz + 8, {"outer": true, "freedom": true, "priority": 2})
	b.zone("Outside the Walls", -400, -400, 400, 400, {"outer": true, "priority": -5})
