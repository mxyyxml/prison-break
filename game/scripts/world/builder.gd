class_name LevelBuilder
extends RefCounted
## Level construction toolkit: merged static geometry (per material per chunk), server-side collision,
## MultiMesh-instanced Blender props, and the gameplay metadata (nav, spots, zones, doors, interactables).

const CHUNK := 40.0
const L_WORLD := 1
const L_SEE := 8        # see-through blockers (bars, fences, glass): stop bodies, not sight
const PROP_DIR := "res://assets/models/props/"

var root: Node3D
var space: RID
var bodies: Array[RID] = []
var shapes: Array[RID] = []
var batches = {}
var props = {}
var nav_nodes: Array = []
var spots: Array = []
var zones: Array = []
var interacts: Array = []
var doors: Array = []
var ladders: Array = []
var lights: Array = []
var footprints: Array = []
var _body_solid: RID
var _body_see: RID

func _init(parent: Node3D) -> void:
	root = parent
	space = parent.get_world_3d().space
	_body_solid = _make_body(L_WORLD); _body_see = _make_body(L_SEE)

func _make_body(layer: int) -> RID:
	var b = PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(b, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_space(b, space)
	PhysicsServer3D.body_set_collision_layer(b, layer); PhysicsServer3D.body_set_collision_mask(b, 0)
	bodies.append(b); return b

func free_all() -> void:
	for b in bodies: PhysicsServer3D.free_rid(b)
	for s in shapes: PhysicsServer3D.free_rid(s)
	bodies.clear(); shapes.clear()

# ---------------------------------------------------------------- collision
func collider(a: Vector3, b: Vector3, see := false) -> void:
	var size = (b - a).abs()
	if size.x < 0.001 or size.y < 0.001 or size.z < 0.001: return
	var s = PhysicsServer3D.box_shape_create(); PhysicsServer3D.shape_set_data(s, size * 0.5); shapes.append(s)
	PhysicsServer3D.body_add_shape(_body_see if see else _body_solid, s, Transform3D(Basis(), (a + b) * 0.5))

func shape_xf(shape: Shape3D, xf: Transform3D, see := false) -> void:
	PhysicsServer3D.body_add_shape(_body_see if see else _body_solid, shape.get_rid(), xf)
	_keep.append(shape)
var _keep: Array = []

# ---------------------------------------------------------------- geometry batching
func _batch(mat: String, center: Vector3, cast: bool) -> Dictionary:
	var k = "%s|%d|%d|%d|%s" % [mat, floori(center.x / CHUNK), floori(center.z / CHUNK), floori(center.y / 6.0), cast]
	if not batches.has(k): batches[k] = {"mat": mat, "cast": cast, "v": [], "n": [], "t": [], "uv": [], "i": []}  # plain Arrays: mutable by reference inside the dict
	return batches[k]

const _FACES := [  # normal, tangent, u-axis, v-axis
	[Vector3.RIGHT, Vector3(0, 0, -1)], [Vector3.LEFT, Vector3(0, 0, 1)], [Vector3.UP, Vector3.RIGHT], [Vector3.DOWN, Vector3.RIGHT], [Vector3.BACK, Vector3.RIGHT], [Vector3.FORWARD, Vector3.LEFT]]

## Axis-aligned box. mat == "" -> collision only. col: true | false. see: see-through collider.
func box(x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, mat: String, col := true, cast := true, see := false) -> void:
	var a = Vector3(minf(x0, x1), minf(y0, y1), minf(z0, z1)); var b = Vector3(maxf(x0, x1), maxf(y0, y1), maxf(z0, z1))
	if col: collider(a, b, see)
	if mat == "": return
	var c = (a + b) * 0.5; var h = (b - a) * 0.5
	var bt = _batch(mat, c, cast)
	for f in _FACES:
		var n: Vector3 = f[0]; var t: Vector3 = f[1]; var bn = n.cross(t)
		var base = bt.v.size()
		for s in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
			var p = c + n * h + t * h * s[0] + bn * h * s[1]
			bt.v.append(p); bt.n.append(n); bt.t.append_array([t.x, t.y, t.z, 1.0]); bt.uv.append(Vector2(p.dot(t), p.dot(bn)))
		bt.i.append_array([base, base + 2, base + 1, base, base + 3, base + 2])

## Arbitrary mesh (e.g. terrain/ramp) added as its own instance.
func mesh_instance(m: Mesh, mat: String, xf := Transform3D(), cast := true) -> MeshInstance3D:
	var mi = MeshInstance3D.new(); mi.mesh = m; mi.material_override = MatLib.get_mat(mat) if mat != "" else null; mi.transform = xf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi); return mi

# ---------------------------------------------------------------- props (Blender GLBs, MultiMesh instanced)
func _prop_def(name: String) -> Dictionary:
	if props.has(name): return props[name]
	var scn: PackedScene = load(PROP_DIR + name + ".glb")
	var inst = scn.instantiate()
	var mi: MeshInstance3D = _find_mesh(inst)
	var m: Mesh = mi.mesh.duplicate()
	MatLib.apply_to_mesh(m)
	var d = {"mesh": m, "aabb": m.get_aabb(), "xf": {}}
	inst.free(); props[name] = d; return d

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D: return n
	for c in n.get_children():
		var r = _find_mesh(c)
		if r: return r
	return null

## Place a prop. col: "box" (AABB collider), "none", or "see" (see-through AABB).
func prop(name: String, pos: Vector3, rot_y := 0.0, col := "box", scl := 1.0) -> AABB:
	var d = _prop_def(name)
	var xf = Transform3D(Basis(Vector3.UP, rot_y).scaled(Vector3.ONE * scl), pos)
	var k = "%d|%d" % [floori(pos.x / CHUNK), floori(pos.z / CHUNK)]
	if not d.xf.has(k): d.xf[k] = []
	d.xf[k].append(xf)
	var wa: AABB = xf * (d.aabb as AABB)
	if col != "none": collider(wa.position, wa.end, col == "see")
	return wa

func prop_node(name: String, xf: Transform3D, parent: Node3D = null) -> MeshInstance3D:
	var d = _prop_def(name)
	var mi = MeshInstance3D.new(); mi.mesh = d.mesh; mi.transform = xf
	(parent if parent else root).add_child(mi); return mi

func prop_aabb(name: String) -> AABB: return _prop_def(name).aabb

# ---------------------------------------------------------------- metadata
func nav(x: float, y: float, z: float, tag := "") -> Dictionary:
	var n = {"id": nav_nodes.size(), "p": Vector3(x, y, z), "tag": tag, "links": [], "door": null}
	nav_nodes.append(n); return n
func link(a: Dictionary, b: Dictionary) -> void:
	a.links.append(b.id); b.links.append(a.id)
func spot(type: String, x: float, y: float, z: float, rot := 0.0, zone := "", extra := {}) -> Dictionary:
	var s = {"type": type, "p": Vector3(x, y, z), "rot": rot, "zone": zone, "taken": null}
	s.merge(extra); spots.append(s); return s
func zone(name: String, x0: float, z0: float, x1: float, z1: float, opts := {}) -> Dictionary:
	var z = {"name": name, "x0": minf(x0, x1), "z0": minf(z0, z1), "x1": maxf(x0, x1), "z1": maxf(z0, z1), "y0": -1.0, "y1": 25.0, "access": "public", "priority": 0}
	z.merge(opts, true); zones.append(z); return z
func act(o: Dictionary) -> Dictionary:
	var d = {"r": 1.6, "enabled": true, "hidden": false}
	d.merge(o, true); interacts.append(d); return d
func light(x: float, y: float, z: float, color := Color(1.0, 0.92, 0.8), energy := 2.0, rng := 12.0, kind := "indoor", shadow := false) -> OmniLight3D:
	var l = OmniLight3D.new(); l.position = Vector3(x, y, z); l.light_color = color; l.light_energy = energy; l.omni_range = rng
	l.omni_attenuation = 1.2; l.shadow_enabled = shadow; l.distance_fade_enabled = true; l.distance_fade_begin = 45.0; l.distance_fade_length = 15.0
	l.light_volumetric_fog_energy = 0.25 if kind == "indoor" else 0.8; l.set_meta("kind", kind); l.set_meta("base", energy)
	root.add_child(l); lights.append(l); return l
func sign(text: String, pos: Vector3, rot_y: float, size := 0.5, bg := Color(0.1, 0.15, 0.12), fg := Color(0.92, 0.9, 0.82), width := 0.0) -> void:
	var w = width if width > 0 else text.split("\n")[0].length() * size * 0.42 + size
	var lines = text.split("\n").size()
	var back = Basis(Vector3.UP, rot_y)
	var bx = MeshInstance3D.new(); var bm = BoxMesh.new(); bm.size = Vector3(w, size * 1.25 * lines, 0.03); bx.mesh = bm
	var mat = StandardMaterial3D.new(); mat.albedo_color = bg; mat.roughness = 0.7; bx.material_override = mat
	bx.transform = Transform3D(back, pos); root.add_child(bx)
	var lb = Label3D.new(); lb.text = text; lb.font = load("res://assets/fonts/oswald-latin-700-normal.woff2"); lb.font_size = 96; lb.pixel_size = size / 140.0
	lb.modulate = fg; lb.outline_size = 0; lb.shaded = true; lb.double_sided = false
	lb.transform = Transform3D(back, pos + back.z * 0.02); root.add_child(lb)
func graffiti(text: String, pos: Vector3, rot_y: float, color := Color(0.75, 0.1, 0.1), size := 0.45) -> void:
	var lb = Label3D.new(); lb.text = text; lb.font = load("res://assets/fonts/oswald-latin-500-normal.woff2"); lb.font_size = 96; lb.pixel_size = size / 140.0
	lb.modulate = Color(color, 0.85); lb.shaded = true; lb.double_sided = false; lb.alpha_cut = Label3D.ALPHA_CUT_DISABLED
	lb.transform = Transform3D(Basis(Vector3.UP, rot_y).rotated(Basis(Vector3.UP, rot_y).z, randf_range(-0.06, 0.06)), pos); root.add_child(lb)

# ---------------------------------------------------------------- finish: commit batches & multimeshes
func finish() -> int:
	var draws = 0
	for k in batches:
		var bt: Dictionary = batches[k]
		var arr = []; arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = PackedVector3Array(bt.v); arr[Mesh.ARRAY_NORMAL] = PackedVector3Array(bt.n); arr[Mesh.ARRAY_TANGENT] = PackedFloat32Array(bt.t); arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array(bt.uv); arr[Mesh.ARRAY_INDEX] = PackedInt32Array(bt.i)
		var am = ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); am.surface_set_material(0, MatLib.get_mat(bt.mat))
		var mi = MeshInstance3D.new(); mi.mesh = am
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bt.cast else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi); draws += 1
	batches.clear()
	for name in props:
		var d: Dictionary = props[name]
		for k in d.xf:
			var list: Array = d.xf[k]
			var mm = MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = d.mesh; mm.instance_count = list.size()
			for i in list.size(): mm.set_instance_transform(i, list[i])
			var mmi = MultiMeshInstance3D.new(); mmi.multimesh = mm
			mmi.visibility_range_end = 260.0 if not name in ["watchtower", "perimeter_wall", "tree_pine", "tree_dead", "light_pole", "fence_segment"] else 0.0
			root.add_child(mmi); draws += 1
		d.xf = {}
	return draws
