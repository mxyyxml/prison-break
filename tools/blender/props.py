# DEADLOCK: THE ESCAPE — environment kit & prop generator.
# Every prop: beveled geometry, smart-UV unwrapped, named materials (mapped to baked PBR sets in-engine).
#   blender -b -P tools/blender/props.py -- <out_dir> [name,name] [--preview <png_dir>]
import bpy, bmesh, math, sys, os, random
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
OUT = argv[0] if argv else 'game/assets/models/props'
ONLY = argv[1].split(',') if len(argv) > 1 and not argv[1].startswith('--') else None
PREVIEW = argv[argv.index('--preview') + 1] if '--preview' in argv else None
os.makedirs(OUT, exist_ok=True)
rnd = random.Random(7)

COLORS = {  # base colours; in-engine these names pick textured materials
    'concrete_raw': (0.38, 0.37, 0.35), 'concrete_floor': (0.42, 0.41, 0.39), 'concrete_dark': (0.16, 0.16, 0.15), 'cinder_paint': (0.75, 0.74, 0.7),
    'metal_paint': (0.2, 0.23, 0.25), 'metal_bare': (0.45, 0.46, 0.47), 'steel': (0.6, 0.6, 0.6), 'chrome': (0.8, 0.8, 0.8), 'metal_yellow': (0.6, 0.45, 0.05),
    'metal_red': (0.35, 0.05, 0.03), 'metal_green': (0.12, 0.22, 0.15), 'wood': (0.3, 0.18, 0.09), 'wood_dark': (0.12, 0.07, 0.04), 'fabric': (0.8, 0.8, 0.8),
    'mattress': (0.55, 0.53, 0.45), 'blanket': (0.18, 0.21, 0.16), 'linen': (0.75, 0.74, 0.7), 'porcelain': (0.85, 0.85, 0.82), 'glass': (0.6, 0.7, 0.72),
    'rubber': (0.02, 0.02, 0.02), 'plastic_black': (0.03, 0.03, 0.03), 'plastic_white': (0.8, 0.8, 0.78), 'screen': (0.05, 0.25, 0.15), 'lamp': (1, 0.95, 0.85),
    'lamp_red': (1, 0.1, 0.05), 'paper': (0.85, 0.82, 0.72), 'cardboard': (0.45, 0.33, 0.2), 'brick': (0.4, 0.15, 0.1), 'tunnel_brick': (0.25, 0.21, 0.17),
    'chainlink': (0.6, 0.62, 0.64), 'car_paint': (0.15, 0.02, 0.02), 'bark': (0.12, 0.08, 0.05), 'foliage': (0.05, 0.1, 0.03), 'rock': (0.3, 0.29, 0.27),
    'asphalt': (0.08, 0.08, 0.08), 'leather': (0.08, 0.05, 0.03), 'blue_paint': (0.05, 0.12, 0.3), 'roof': (0.12, 0.12, 0.12), 'book': (0.3, 0.1, 0.08),
}
_mats = {}
def M(name):
    if name in _mats: return _mats[name]
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value = (*COLORS.get(name, (0.5, 0.5, 0.5)), 1)
    b.inputs['Roughness'].default_value = 0.15 if name in ('chrome', 'glass', 'porcelain') else 0.7
    b.inputs['Metallic'].default_value = 1.0 if name in ('steel', 'chrome', 'metal_bare') else 0.0
    if name.startswith('lamp') or name == 'screen':
        b.inputs['Emission Color'].default_value = (*COLORS[name], 1); b.inputs['Emission Strength'].default_value = 4 if name.startswith('lamp') else 1.5
    _mats[name] = m; return m

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True); _mats.clear()

def _obj(bm, mat, bevel=0.0, smooth=False):
    me = bpy.data.meshes.new('p'); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new('p', me); bpy.context.collection.objects.link(o); me.materials.append(M(mat))
    for f in me.polygons: f.use_smooth = smooth
    if bevel > 0:
        b = o.modifiers.new('bev', 'BEVEL'); b.width = bevel; b.segments = 2; b.limit_method = 'ANGLE'; b.harden_normals = True
    return o

def box(sx, sy, sz, x=0, y=0, z=0, mat='metal_paint', bevel=0.008, rz=0.0, rx=0.0, ry=0.0):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0); bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
    if rx or ry or rz: bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(rx, 3, 'X') @ Matrix.Rotation(ry, 3, 'Y') @ Matrix.Rotation(rz, 3, 'Z'))
    bmesh.ops.translate(bm, verts=bm.verts, vec=(x, y, z)); return _obj(bm, mat, bevel)

def cyl(r, h, x=0, y=0, z=0, mat='steel', seg=16, r2=None, axis='Z', caps=True, bevel=0.0):
    bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=caps, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=h)
    if axis == 'X': bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi / 2, 3, 'Y'))
    if axis == 'Y': bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi / 2, 3, 'X'))
    bmesh.ops.translate(bm, verts=bm.verts, vec=(x, y, z)); return _obj(bm, mat, bevel, smooth=True)

def sphere(r, x=0, y=0, z=0, mat='steel', sx=1, sy=1, sz=1, seg=16):
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=seg // 2 + 2, radius=r)
    bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts); bmesh.ops.translate(bm, verts=bm.verts, vec=(x, y, z)); return _obj(bm, mat, 0, True)

def torus(R, r, x=0, y=0, z=0, mat='steel', rx=0.0, ry=0.0, seg=24):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=seg, minor_segments=6, location=(x, y, z), rotation=(rx, ry, 0))
    o = bpy.context.active_object; o.data.materials.append(M(mat)); return o

def tube(points, r, mat='steel', seg=8):  # polyline pipe
    cu = bpy.data.curves.new('c', 'CURVE'); cu.dimensions = '3D'; cu.bevel_depth = r; cu.bevel_resolution = 2
    sp = cu.splines.new('POLY'); sp.points.add(len(points) - 1)
    for p, co in zip(sp.points, points): p.co = (*co, 1)
    o = bpy.data.objects.new('t', cu); bpy.context.collection.objects.link(o)
    dg = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(o.evaluated_get(dg)); bpy.data.objects.remove(o)
    o2 = bpy.data.objects.new('t', me); bpy.context.collection.objects.link(o2); me.materials.clear(); me.materials.append(M(mat))
    for f in me.polygons: f.use_smooth = True
    return o2

def plane(sx, sz, x=0, y=0, z=0, mat='chainlink', rz=0.0):
    bm = bmesh.new(); bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=0.5)
    bmesh.ops.scale(bm, vec=(sx, sz, 1), verts=bm.verts); bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi / 2, 3, 'X'))
    bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(rz, 3, 'Z')); bmesh.ops.translate(bm, verts=bm.verts, vec=(x, y, z))
    return _obj(bm, mat)

def finish(name, objs):
    for o in objs:
        for m in list(o.modifiers):
            bpy.context.view_layer.objects.active = o
            try: bpy.ops.object.modifier_apply(modifier=m.name)
            except RuntimeError: o.modifiers.remove(m)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1: bpy.ops.object.join()
    o = bpy.context.active_object; o.name = name; o.data.name = name
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.003, scale_to_bounds=False)
    bpy.ops.mesh.remove_doubles(threshold=0.0001)
    bpy.ops.object.mode_set(mode='OBJECT')
    return o


# ============================================================================ props (origin on floor, front = -Y)
def bunk():
    o = []
    for x in (-0.45, 0.45):
        for y in (-0.98, 0.98): o.append(box(0.05, 0.05, 1.75, x, y, 0.875, 'metal_paint', 0.006))
    for z in (0.42, 1.38):
        o += [box(0.95, 0.04, 0.06, 0, -0.98, z, 'metal_paint'), box(0.95, 0.04, 0.06, 0, 0.98, z, 'metal_paint'), box(0.04, 2.0, 0.06, -0.45, 0, z, 'metal_paint'), box(0.04, 2.0, 0.06, 0.45, 0, z, 'metal_paint')]
        for k in range(6): o.append(box(0.88, 0.03, 0.015, 0, -0.85 + k * 0.34, z + 0.02, 'metal_bare', 0.003))
        o.append(box(0.86, 1.94, 0.13, 0, 0, z + 0.1, 'mattress', 0.04))
        o.append(box(0.55, 0.32, 0.1, 0, 0.78, z + 0.21, 'linen', 0.04))
        bl = box(0.9, 1.3, 0.03, 0, -0.25 + rnd.uniform(-0.1, 0.1), z + 0.18, 'blanket', 0.012); o.append(bl)
        o.append(box(0.92, 0.05, 0.22, 0, -0.32 + rnd.uniform(-0.05, 0.05), z + 0.08, 'blanket', 0.02))
    for k in range(4): o.append(box(0.36, 0.03, 0.03, 0.25, -1.0, 0.6 + k * 0.25, 'metal_paint'))
    return o

def toilet_sink():
    o = [box(0.55, 0.22, 1.05, 0, 0.32, 0.525, 'steel', 0.02)]
    o.append(cyl(0.22, 0.4, 0, 0.0, 0.2, 'steel', 24, 0.19)); o.append(torus(0.19, 0.035, 0, 0.0, 0.42, 'steel'))
    o.append(box(0.5, 0.3, 0.08, 0, 0.12, 0.9, 'steel', 0.02)); o.append(cyl(0.11, 0.06, 0, 0.12, 0.92, 'chrome', 20))
    o.append(cyl(0.012, 0.15, 0, 0.28, 1.0, 'chrome', 8)); o.append(cyl(0.015, 0.03, 0.15, 0.25, 0.97, 'chrome', 8))
    o.append(box(0.4, 0.01, 0.5, 0, 0.43, 1.45, 'chrome', 0.004))
    return o

def cell_desk():
    o = [box(0.9, 0.45, 0.04, 0, 0, 0.75, 'metal_paint', 0.01), box(0.04, 0.4, 0.73, -0.4, 0, 0.37, 'metal_paint'), box(0.04, 0.4, 0.73, 0.4, 0, 0.37, 'metal_paint')]
    o.append(cyl(0.18, 0.05, 0, -0.45, 0.45, 'metal_paint', 20)); o.append(cyl(0.03, 0.45, 0, -0.45, 0.22, 'metal_paint', 8))
    for i in range(5): o.append(box(0.03 + rnd.random() * 0.02, 0.17, 0.2 + rnd.random() * 0.06, -0.38 + i * 0.05, 0.1, 0.87, rnd.choice(['book', 'blue_paint', 'paper', 'cardboard']), 0.004))
    o.append(box(0.21, 0.28, 0.006, 0.15, -0.05, 0.775, 'paper', 0)); o.append(cyl(0.04, 0.1, 0.33, 0.1, 0.82, 'plastic_white', 12))
    return o

def cell_bars():  # fixed bar panel 1.9 wide x 3.2 tall (x from 0 to 1.9)
    o = []
    for i in range(15): o.append(cyl(0.017, 3.2, 0.06 + i * 0.127, 0, 1.6, 'metal_paint', 8))
    for z in (0.04, 1.45, 3.16): o.append(box(1.9, 0.05, 0.07, 0.95, 0, z, 'metal_paint', 0.008))
    return o

def cell_door():  # sliding door 1.1 wide, hinge side at x=0
    o = []
    for i in range(9): o.append(cyl(0.017, 3.15, 0.06 + i * 0.125, 0, 1.6, 'metal_paint', 8))
    for z in (0.05, 1.45, 3.15): o.append(box(1.1, 0.06, 0.08, 0.55, 0, z, 'metal_paint', 0.008))
    o += [box(0.06, 0.07, 3.2, 0.03, 0, 1.6, 'metal_paint'), box(0.06, 0.07, 3.2, 1.07, 0, 1.6, 'metal_paint')]
    o.append(box(0.35, 0.09, 0.22, 0.3, 0, 1.45, 'metal_bare', 0.01)); o.append(box(0.2, 0.12, 0.08, 0.3, 0, 1.25, 'metal_bare', 0.01))
    return o

def table_round():
    o = [cyl(0.6, 0.05, 0, 0, 0.75, 'steel', 32, bevel=0.01), cyl(0.09, 0.72, 0, 0, 0.37, 'steel', 12), cyl(0.3, 0.03, 0, 0, 0.015, 'steel', 20)]
    for i in range(4):
        a = i * math.pi / 2 + math.pi / 4; x, y = math.sin(a) * 0.95, math.cos(a) * 0.95
        o += [cyl(0.18, 0.05, x, y, 0.46, 'steel', 20, bevel=0.008), cyl(0.04, 0.46, x, y, 0.23, 'steel', 8), box(0.04, 0.6, 0.04, x * 0.65, y * 0.65, 0.08, 'steel', 0.005, rz=-a)]
    return o

def cafeteria_table():  # 4m long table with fixed benches
    o = [box(4.0, 0.85, 0.05, 0, 0, 0.75, 'steel', 0.01)]
    for x in (-1.7, 1.7): o += [box(0.06, 0.7, 0.72, x, 0, 0.36, 'steel'), box(0.06, 2.1, 0.06, x, 0, 0.05, 'steel')]
    for y in (-0.75, 0.75): o += [box(4.0, 0.3, 0.05, 0, y, 0.45, 'steel', 0.008)] + [box(0.05, 0.05, 0.45, x, y, 0.22, 'steel') for x in (-1.7, 0, 1.7)]
    for i in range(6): o.append(box(0.4, 0.3, 0.02, -1.5 + i * 0.6, rnd.choice((-0.25, 0.25)), 0.785, 'plastic_white', 0.006))
    return o

def serving_counter():  # 6m along x
    o = [box(6, 0.9, 0.9, 0, 0, 0.45, 'steel', 0.01), box(6.1, 1.0, 0.04, 0, 0, 0.92, 'steel', 0.005)]
    for i in range(6): o += [box(0.8, 0.5, 0.12, -2.5 + i, 0.05, 0.88, 'chrome', 0.004), box(0.75, 0.45, 0.02, -2.5 + i, 0.05, 0.86, 'lamp', 0)]
    o += [box(6, 0.04, 0.5, 0, -0.1, 1.35, 'glass', 0.004), box(6, 0.4, 0.03, 0, -0.65, 0.85, 'metal_bare')]
    for x in (-2.95, 2.95): o.append(box(0.04, 0.04, 0.5, x, -0.1, 1.15, 'steel'))
    return o

def stove():
    o = [box(1.2, 0.8, 0.9, 0, 0, 0.45, 'steel', 0.01), box(1.0, 0.02, 0.4, 0, -0.41, 0.4, 'metal_bare', 0.004)]
    for dx in (-0.3, 0.3):
        for dy in (-0.18, 0.18): o += [torus(0.12, 0.012, dx, dy, 0.91, 'plastic_black'), cyl(0.05, 0.02, dx, dy, 0.91, 'plastic_black')]
    o += [cyl(0.2, 0.28, -0.3, -0.18, 1.06, 'steel', 24, caps=True), cyl(0.012, 0.3, -0.3, 0.05, 1.25, 'steel', 6, axis='Y')]
    for i in range(5): o.append(cyl(0.02, 0.04, -0.45 + i * 0.22, -0.42, 0.75, 'plastic_black', 10, axis='Y'))
    return o

def shelf_metal():  # 2.4 long
    o = []
    for x in (-1.2, 1.2):
        for y in (-0.42, 0.42): o.append(box(0.05, 0.05, 2.4, x, y, 1.2, 'metal_yellow', 0.004))
    for k in range(5):
        z = 0.12 + k * 0.55; o.append(box(2.45, 0.9, 0.04, 0, 0, z, 'metal_bare', 0.004))
        if k == 4: continue
        x = -1.1
        while x < 1.0:
            w = rnd.uniform(0.3, 0.55); h = rnd.uniform(0.18, 0.45)
            if rnd.random() < 0.85: o.append(box(w - 0.04, rnd.uniform(0.5, 0.8), h, x + w / 2, 0, z + 0.02 + h / 2, rnd.choice(['cardboard', 'cardboard', 'plastic_white', 'metal_red']), 0.01))
            x += w
    return o

def locker_bank():  # 6 lockers, 2.4 wide
    o = [box(2.52, 0.5, 1.95, 0, 0, 0.975, 'metal_green', 0.004), box(2.52, 0.5, 0.1, 0, 0, 0.05, 'plastic_black', 0)]
    for i in range(6):
        x = -1.05 + i * 0.42; o.append(box(0.39, 0.02, 1.8, x, -0.255, 1.0, 'metal_green', 0.004))
        for k in range(5): o.append(box(0.22, 0.01, 0.015, x, -0.27, 1.55 + k * 0.04, 'plastic_black', 0))
        o.append(box(0.03, 0.04, 0.12, x + 0.13, -0.28, 1.05, 'chrome', 0.004))
    return o

def office_desk():
    o = [box(1.6, 0.8, 0.04, 0, 0, 0.75, 'wood_dark', 0.006), box(0.45, 0.75, 0.73, -0.55, 0, 0.365, 'metal_paint'), box(0.04, 0.75, 0.73, 0.78, 0, 0.365, 'metal_paint')]
    for k in range(3): o.append(box(0.4, 0.02, 0.2, -0.55, -0.385, 0.15 + k * 0.23, 'metal_bare', 0.004))
    o += [box(0.55, 0.04, 0.34, 0.1, 0.22, 1.05, 'plastic_black', 0.01), box(0.51, 0.005, 0.3, 0.1, 0.198, 1.05, 'screen', 0), box(0.06, 0.06, 0.18, 0.1, 0.24, 0.85, 'plastic_black'), box(0.25, 0.18, 0.02, 0.1, 0.25, 0.775, 'plastic_black')]
    o += [box(0.45, 0.15, 0.02, 0.1, -0.12, 0.775, 'plastic_black', 0.004), box(0.07, 0.11, 0.025, 0.45, -0.1, 0.78, 'plastic_black', 0.008)]
    for i in range(4): o.append(box(0.21, 0.29, 0.004, -0.4 + rnd.uniform(-0.1, 0.1), rnd.uniform(-0.2, 0.2), 0.772 + i * 0.004, 'paper', 0, rz=rnd.uniform(-0.3, 0.3)))
    o += [cyl(0.04, 0.1, 0.6, 0.2, 0.82, 'plastic_white', 12), box(0.2, 0.14, 0.12, -0.6, 0.25, 0.83, 'plastic_black', 0.01)]
    return o

def office_chair():
    o = [box(0.48, 0.46, 0.08, 0, 0, 0.48, 'fabric', 0.03), box(0.46, 0.08, 0.55, 0, 0.24, 0.85, 'fabric', 0.03), cyl(0.03, 0.4, 0, 0, 0.26, 'chrome', 8)]
    for i in range(5):
        a = i * 2 * math.pi / 5; o += [box(0.3, 0.04, 0.03, math.sin(a) * 0.15, math.cos(a) * 0.15, 0.06, 'plastic_black', 0.005, rz=-a + math.pi / 2), sphere(0.03, math.sin(a) * 0.3, math.cos(a) * 0.3, 0.03, 'plastic_black')]
    for x in (-0.26, 0.26): o += [box(0.04, 0.3, 0.03, x, 0.02, 0.68, 'plastic_black', 0.01), box(0.03, 0.03, 0.2, x, 0.1, 0.58, 'plastic_black')]
    return o

def filing_cabinet():
    o = [box(0.5, 0.62, 1.35, 0, 0, 0.675, 'metal_paint', 0.006)]
    for k in range(4): o += [box(0.46, 0.02, 0.3, 0, -0.315, 0.2 + k * 0.33, 'metal_paint', 0.004), box(0.14, 0.03, 0.025, 0, -0.33, 0.28 + k * 0.33, 'chrome', 0.004), box(0.08, 0.01, 0.04, 0, -0.326, 0.24 + k * 0.33, 'paper', 0)]
    return o

def bookshelf():
    o = [box(2.4, 0.03, 2.2, 0, 0.17, 1.1, 'wood', 0.004), box(0.04, 0.36, 2.2, -1.2, 0, 1.1, 'wood', 0.006), box(0.04, 0.36, 2.2, 1.2, 0, 1.1, 'wood', 0.006)]
    for k in range(6):
        z = 0.05 + k * 0.42; o.append(box(2.4, 0.36, 0.03, 0, 0, z, 'wood', 0.004))
        if k == 5: continue
        x = -1.16
        while x < 1.1:
            w = rnd.uniform(0.025, 0.06); h = rnd.uniform(0.2, 0.33)
            if rnd.random() < 0.9: o.append(box(w, rnd.uniform(0.18, 0.26), h, x + w / 2, 0.02, z + 0.015 + h / 2, rnd.choice(['book', 'blue_paint', 'wood_dark', 'paper', 'metal_red', 'blanket', 'cardboard']), 0.002, ry=rnd.uniform(-0.05, 0.05)))
            x += w + 0.003
    return o

def med_bed():
    o = [box(0.95, 2.0, 0.08, 0, 0, 0.58, 'steel', 0.01), box(0.9, 1.95, 0.14, 0, 0, 0.69, 'linen', 0.04), box(0.6, 0.35, 0.1, 0, 0.75, 0.8, 'linen', 0.04)]
    for x in (-0.45, 0.45):
        for y in (-0.95, 0.95): o += [cyl(0.02, 0.55, x, y, 0.28, 'chrome', 8), sphere(0.04, x, y, 0.04, 'plastic_black')]
    o += [box(0.95, 0.04, 0.55, 0, 1.0, 0.85, 'steel', 0.01), box(0.95, 0.04, 0.35, 0, -1.0, 0.75, 'steel', 0.01)]
    o += [cyl(0.015, 1.9, 0.6, 0.85, 0.95, 'chrome', 8), box(0.12, 0.05, 0.2, 0.6, 0.85, 1.75, 'glass', 0.01), box(0.4, 0.02, 0.025, 0.6, 0.85, 1.9, 'chrome', 0)]
    return o

def weight_bench():
    o = [box(0.3, 1.2, 0.1, 0, 0, 0.45, 'leather', 0.03), box(0.08, 0.08, 0.4, 0, -0.45, 0.2, 'metal_paint'), box(0.08, 0.08, 0.4, 0, 0.45, 0.2, 'metal_paint'), box(0.5, 0.08, 0.05, 0, 0.45, 0.03, 'metal_paint'), box(0.5, 0.08, 0.05, 0, -0.45, 0.03, 'metal_paint')]
    for x in (-0.5, 0.5): o += [box(0.06, 0.06, 1.2, x, 0.55, 0.6, 'metal_paint'), box(0.12, 0.08, 0.05, x, 0.52, 1.1, 'metal_paint')]
    o.append(cyl(0.015, 1.9, 0, 0.55, 1.15, 'chrome', 8, axis='X'))
    for x in (-0.75, -0.68, 0.68, 0.75): o.append(cyl(0.22 if abs(x) < 0.72 else 0.17, 0.05, x, 0.55, 1.15, 'rubber', 24, axis='X'))
    return o

def weight_rack():
    o = [box(1.8, 0.4, 0.05, 0, 0, 0.03, 'metal_paint'), box(1.8, 0.4, 0.04, 0, 0, 0.5, 'metal_paint')]
    for x in (-0.88, 0.88): o.append(box(0.05, 0.4, 0.9, x, 0, 0.45, 'metal_paint'))
    for i in range(8):
        r = 0.06 + i * 0.008; x = -0.75 + i * 0.21
        for dx in (-0.06, 0.06): o.append(cyl(r, 0.05, x + dx, 0, 0.6 + r, 'rubber', 16, axis='X'))
        o.append(cyl(0.015, 0.2, x, 0, 0.6 + r, 'chrome', 8, axis='X'))
    return o

def punching_bag():
    return [cyl(0.2, 1.1, 0, 0, 1.55, 'leather', 20, bevel=0.0), cyl(0.205, 0.08, 0, 0, 2.06, 'plastic_black', 20), cyl(0.205, 0.08, 0, 0, 1.04, 'plastic_black', 20), cyl(0.008, 0.6, 0, 0, 2.4, 'steel', 6), box(0.1, 0.6, 0.06, 0, 0.2, 2.7, 'metal_paint')]

def boxing_ring():
    o = [box(6, 6, 0.7, 0, 0, 0.35, 'blue_paint', 0.02), box(5.9, 5.9, 0.03, 0, 0, 0.715, 'fabric', 0.01)]
    for x in (-2.9, 2.9):
        for y in (-2.9, 2.9): o += [cyl(0.08, 1.5, x, y, 1.45, 'metal_red', 12), box(0.2, 0.2, 0.3, x, y, 1.9, 'rubber', 0.04)]
    for z in (1.1, 1.5, 1.9):
        for (a, b) in (((-2.9, -2.9), (2.9, -2.9)), ((2.9, -2.9), (2.9, 2.9)), ((2.9, 2.9), (-2.9, 2.9)), ((-2.9, 2.9), (-2.9, -2.9))):
            o.append(tube([(a[0], a[1], z), (b[0], b[1], z)], 0.025, 'metal_red'))
    for i in range(3): o.append(box(0.8, 0.3, 0.2 + i * 0.2, 3.2, -1.5 + i * 0.0, 0.1 + i * 0.1, 'metal_paint', 0.01))
    return o

def shower_head():
    return [tube([(0, 0.05, 0.6), (0, 0.05, 2.15), (0, -0.2, 2.2)], 0.018, 'chrome'), cyl(0.06, 0.05, 0, -0.22, 2.17, 'chrome', 16), cyl(0.03, 0.06, 0, 0.03, 1.15, 'chrome', 10, axis='Y'), box(0.03, 0.03, 0.1, 0.05, 0.0, 1.15, 'chrome')]

def sink():
    return [box(0.6, 0.45, 0.15, 0, -0.1, 0.82, 'porcelain', 0.04), cyl(0.07, 0.75, 0, 0.0, 0.38, 'porcelain', 12), cyl(0.012, 0.18, 0, 0.08, 0.98, 'chrome', 8), box(0.5, 0.015, 0.6, 0, 0.14, 1.5, 'chrome', 0.004)]

def bench():
    o = [box(2.0, 0.38, 0.05, 0, 0, 0.45, 'wood', 0.008)]
    for x in (-0.8, 0.8): o += [box(0.06, 0.32, 0.43, x, 0, 0.215, 'metal_paint'), box(0.06, 0.38, 0.04, x, 0, 0.02, 'metal_paint')]
    return o

def picnic_table():
    o = [box(2.0, 0.8, 0.05, 0, 0, 0.76, 'wood', 0.008)]
    for y in (-0.65, 0.65): o.append(box(2.0, 0.28, 0.05, 0, y, 0.45, 'wood', 0.008))
    for x in (-0.75, 0.75):
        for s in (-1, 1): o.append(box(0.06, 0.06, 1.0, x, s * 0.32, 0.4, 'metal_paint', 0.005, rx=s * 0.55))
        o.append(box(0.06, 1.55, 0.06, x, 0, 0.42, 'metal_paint'))
    return o

def bleachers():  # 8m wide, 5 rows rising toward +Y
    o = []
    for i in range(5):
        o += [box(8, 0.35, 0.05, 0, i * 0.6, 0.45 * (i + 1), 'wood', 0.006), box(8, 0.03, 0.4, 0, i * 0.6 - 0.2, 0.45 * (i + 1) - 0.2, 'metal_bare', 0)]
    for x in (-3.8, -1.3, 1.3, 3.8):
        for i in range(5): o.append(box(0.06, 0.06, 0.45 * (i + 1), x, i * 0.6, 0.225 * (i + 1), 'metal_bare'))
        o.append(box(0.06, 2.6, 0.06, x, 1.2, 1.15, 'metal_bare', 0, rx=-math.atan2(1.8, 2.4)))
    o.append(box(8, 0.04, 0.04, 0, 2.6, 3.2, 'metal_bare')); o += [box(0.04, 0.04, 1.0, x, 2.6, 2.75, 'metal_bare') for x in (-3.8, 0, 3.8)]
    return o

def basketball_hoop():
    return [cyl(0.08, 3.2, 0, 0.6, 1.6, 'metal_paint', 12), box(0.06, 1.0, 0.06, 0, 0.1, 3.1, 'metal_paint', 0, rx=0.1), box(1.8, 0.04, 1.05, 0, -0.4, 3.4, 'plastic_white', 0.01),
            box(0.6, 0.045, 0.45, 0, -0.42, 3.25, 'metal_red', 0), torus(0.23, 0.012, 0, -0.68, 3.05, 'metal_red'), cyl(0.25, 0.4, 0, -0.68, 2.85, 'chainlink', 12, 0.18, caps=False)]

def trash_can():
    return [cyl(0.28, 0.9, 0, 0, 0.45, 'metal_paint', 20, 0.25), cyl(0.3, 0.05, 0, 0, 0.9, 'metal_paint', 20), torus(0.27, 0.015, 0, 0, 0.6, 'metal_bare'), torus(0.27, 0.015, 0, 0, 0.3, 'metal_bare')]

def dumpster():
    o = [box(2.0, 1.4, 1.2, 0, 0, 0.75, 'blue_paint', 0.02), box(2.05, 1.45, 0.05, 0, 0.05, 1.37, 'plastic_black', 0.01, rx=-0.08)]
    for x in (-0.9, 0.9):
        for y in (-0.6, 0.6): o.append(cyl(0.07, 0.06, x, y, 0.08, 'rubber', 12, axis='X'))
    o += [box(0.06, 1.4, 0.06, -1.03, 0, 1.0, 'metal_bare'), box(0.06, 1.4, 0.06, 1.03, 0, 1.0, 'metal_bare')]
    return o

def crate():
    o = [box(1, 1, 1, 0, 0, 0.5, 'wood', 0.01)]
    for z in (0.05, 0.95): o += [box(1.02, 0.1, 0.08, 0, -0.47, z, 'wood_dark', 0.005), box(1.02, 0.1, 0.08, 0, 0.47, z, 'wood_dark', 0.005)]
    o.append(box(1.25, 0.08, 0.1, 0, -0.505, 0.5, 'wood_dark', 0.004, ry=math.atan2(0.85, 0.85)))
    return o

def barrel():
    return [cyl(0.3, 0.9, 0, 0, 0.45, 'metal_red', 24), torus(0.3, 0.015, 0, 0, 0.3, 'metal_red'), torus(0.3, 0.015, 0, 0, 0.6, 'metal_red'), cyl(0.05, 0.02, 0.15, 0, 0.9, 'metal_bare', 10)]

def pallet_boxes():
    o = [box(1.2, 1.0, 0.04, 0, 0, 0.13, 'wood', 0.004)] + [box(0.1, 1.0, 0.1, x, 0, 0.05, 'wood', 0.004) for x in (-0.55, 0, 0.55)]
    for i in range(2):
        for j in range(2):
            for k in range(rnd.randint(1, 3)): o.append(box(0.56, 0.46, 0.38, -0.29 + i * 0.58, -0.24 + j * 0.48, 0.34 + k * 0.4, 'cardboard', 0.01, rz=rnd.uniform(-0.04, 0.04)))
    return o

def light_pole():
    o = [cyl(0.15, 0.4, 0, 0, 0.2, 'concrete_raw', 16), cyl(0.09, 9, 0, 0, 4.8, 'metal_paint', 12, 0.06), box(2.0, 0.12, 0.12, 0, 0, 9.2, 'metal_paint')]
    for x in (-0.9, 0.9): o += [box(0.55, 0.4, 0.22, x, 0, 9.05, 'metal_paint', 0.02), box(0.48, 0.33, 0.02, x, 0, 8.93, 'lamp', 0)]
    return o

def wall_lamp():
    return [box(0.32, 0.22, 0.22, 0, -0.11, 0, 'metal_paint', 0.02, rx=0.3), box(0.28, 0.02, 0.18, 0, -0.2, -0.05, 'lamp', 0, rx=0.3), cyl(0.04, 0.1, 0, -0.02, 0.1, 'metal_paint', 8)]

def ceiling_lamp():  # fluorescent troffer, hangs below origin
    return [box(1.25, 0.32, 0.08, 0, 0, -0.04, 'metal_bare', 0.006), box(1.18, 0.26, 0.01, 0, 0, -0.085, 'lamp', 0)] + [cyl(0.003, 0.5, x, 0, 0.25, 'steel', 4) for x in (-0.5, 0.5)]

def hanging_lamp():
    return [cyl(0.006, 1.2, 0, 0, -0.6, 'plastic_black', 6), cyl(0.12, 0.22, 0, 0, -1.3, 'metal_paint', 20, 0.38, caps=False), sphere(0.09, 0, 0, -1.33, 'lamp')]

def cctv():
    return [box(0.06, 0.25, 0.06, 0, -0.12, 0, 'plastic_white', 0.01), box(0.16, 0.36, 0.16, 0, -0.35, -0.06, 'plastic_white', 0.03, rx=0.3), cyl(0.05, 0.03, 0, -0.54, -0.12, 'glass', 12, axis='Y'), sphere(0.012, 0.05, -0.53, -0.04, 'lamp_red')]

def fence_segment():  # 3m panel, 4.5m tall with razor coil on top
    o = [cyl(0.05, 5.0, -1.5, 0, 2.5, 'steel', 10), cyl(0.05, 5.0, 1.5, 0, 2.5, 'steel', 10), cyl(0.03, 3, 0, 0, 4.4, 'steel', 8, axis='X'), cyl(0.03, 3, 0, 0, 0.15, 'steel', 8, axis='X'), plane(3, 4.4, 0, 0, 2.3, 'chainlink')]
    for x in (-1.5, 1.5): o.append(box(0.04, 0.5, 0.04, x, 0.18, 4.75, 'steel', 0, rx=-0.5))
    for i in range(6): o.append(torus(0.32, 0.01, -1.25 + i * 0.5, 0.12, 4.85, 'chrome', rx=math.pi / 2, ry=0.25 * (i % 2), seg=14))
    return o

def perimeter_wall():  # 6m concrete panel, 7m tall, with cap and buttress
    o = [box(6, 1.0, 7, 0, 0, 3.5, 'concrete_raw', 0.02), box(6.1, 1.3, 0.25, 0, 0, 7.1, 'concrete_raw', 0.03), box(0.6, 0.4, 6.5, 2.7, -0.7, 3.25, 'concrete_raw', 0.02), box(6, 1.3, 0.4, 0, 0, 0.2, 'concrete_dark', 0.02)]
    for i in range(5): o.append(torus(0.4, 0.012, -2.4 + i * 1.2, 0, 7.55, 'chrome', rx=math.pi / 2, ry=0.3 * (i % 2), seg=14))
    return o

def watchtower():
    o = []
    for x in (-1.6, 1.6):
        for y in (-1.6, 1.6): o.append(box(0.4, 0.4, 11, x, y, 5.5, 'concrete_raw', 0.02))
    for z in (3, 6, 9):
        for s in (-1, 1): o += [box(3.2, 0.12, 0.15, 0, s * 1.6, z, 'metal_paint'), box(0.12, 3.2, 0.15, s * 1.6, 0, z, 'metal_paint')]
    o.append(box(5.4, 5.4, 0.3, 0, 0, 11.15, 'concrete_raw', 0.02))
    for s in (-1, 1): o += [box(5.2, 0.2, 1.0, 0, s * 2.6, 11.8, 'concrete_raw', 0.01), box(0.2, 5.2, 1.0, s * 2.6, 0, 11.8, 'concrete_raw', 0.01)]
    for x in (-2.6, 2.6):
        for y in (-2.6, 2.6): o.append(box(0.15, 0.15, 2.0, x, y, 13.3, 'metal_paint'))
    for s in (-1, 1): o += [box(5.1, 0.04, 1.8, 0, s * 2.6, 13.2, 'glass', 0), box(0.04, 5.1, 1.8, s * 2.6, 0, 13.2, 'glass', 0)]
    o += [box(6.2, 6.2, 0.3, 0, 0, 14.4, 'metal_paint', 0.02), box(0.8, 0.8, 0.5, 2.0, -2.0, 14.8, 'metal_paint', 0.02), cyl(0.3, 0.45, 2.0, -2.45, 14.8, 'lamp', 20, axis='Y')]
    o += [box(1.2, 0.6, 0.9, -1.5, 1.5, 11.75, 'metal_paint', 0.01), box(0.6, 0.3, 0.04, -1.5, 1.5, 12.22, 'screen', 0), office_chair_at(1.0, 1.0, 11.3)]
    return o

def office_chair_at(x, y, z):
    o = box(0.45, 0.45, 0.5, x, y, z + 0.25, 'fabric', 0.04); return o

def metal_door():  # 1.0 x 2.2 door slab, hinge at x=0
    return [box(1.0, 0.06, 2.2, 0.5, 0, 1.1, 'metal_paint', 0.008), box(0.3, 0.07, 0.45, 0.5, 0, 1.55, 'glass', 0.004), box(0.14, 0.12, 0.04, 0.85, 0, 1.0, 'chrome', 0.008), box(0.9, 0.065, 0.25, 0.5, 0, 0.2, 'metal_bare', 0.004)]

def door_frame():  # frame for 1.2 x 2.4 opening, wall thickness 0.3
    return [box(0.1, 0.34, 2.5, -0.65, 0, 1.25, 'metal_paint', 0.01), box(0.1, 0.34, 2.5, 0.65, 0, 1.25, 'metal_paint', 0.01), box(1.4, 0.34, 0.1, 0, 0, 2.45, 'metal_paint', 0.01)]

def gate_sliding():  # 4m wide gate
    o = [box(4, 0.08, 0.1, 0, 0, z, 'metal_paint', 0.01) for z in (0.1, 2.0, 3.9)] + [box(0.1, 0.1, 4, x, 0, 2, 'metal_paint', 0.01) for x in (-2, 2)]
    o += [cyl(0.02, 3.8, -1.9 + i * 0.2, 0, 2.0, 'metal_paint', 6) for i in range(20)]
    o += [box(5.7, 0.08, 0.08, 0, 0, 4.0 + 0.1 * math.sin(i), 'metal_paint', 0, rz=0) for i in range(1)]
    o.append(box(4.1, 0.06, 4.0, 0, 0.05, 2.0, 'chainlink', 0))
    return o

def boiler():
    return [cyl(1.4, 3.6, 0, 0, 1.8, 'metal_red', 32), cyl(1.42, 0.08, 0, 0, 3.0, 'metal_bare', 32), cyl(1.42, 0.08, 0, 0, 0.6, 'metal_bare', 32), sphere(1.4, 0, 0, 3.6, 'metal_red', sz=0.35, seg=32),
            cyl(0.25, 2.0, 0, 0, 4.6, 'metal_bare', 16), cyl(0.15, 1.2, 0, -1.6, 1.2, 'metal_bare', 12, axis='Y'), cyl(0.12, 0.05, 0.6, -1.4, 1.8, 'chrome', 20, axis='Y'), box(0.5, 0.2, 0.7, -0.6, -1.4, 1.2, 'metal_paint', 0.01),
            tube([(1.2, 0, 2.5), (2.2, 0, 2.5), (2.2, 0, 4.5)], 0.12, 'metal_bare')]

def generator():
    o = [box(10, 5, 2.4, 0, 0, 1.2, 'metal_yellow', 0.03), box(10.2, 5.2, 0.2, 0, 0, 0.1, 'concrete_dark', 0.01)]
    for i in range(6): o += [cyl(0.25, 0.6, -4 + i * 1.6, 0, 2.7, 'metal_bare', 16), box(0.6, 0.02, 1.5, -4 + i * 1.6, -2.51, 1.2, 'metal_paint', 0.004)]
    o.append(tube([(4.5, 0, 2.4), (4.5, 0, 3.4), (5.5, 0, 3.4)], 0.2, 'metal_bare'))
    return o

def electrical_panel():
    o = [box(1.1, 0.3, 1.6, 0, 0, 1.6, 'metal_paint', 0.01), box(1.0, 0.02, 1.4, 0, -0.16, 1.6, 'metal_bare', 0.004), box(0.08, 0.06, 0.25, 0.35, -0.2, 1.7, 'metal_red', 0.01)]
    for i in range(6): o.append(box(0.08, 0.05, 0.12, -0.35 + i * 0.12, -0.18, 1.3, 'plastic_black', 0.004))
    o += [sphere(0.025, -0.3 + i * 0.1, -0.18, 2.2, 'lamp' if i < 3 else 'lamp_red') for i in range(5)]
    o.append(box(0.3, 0.2, 0.6, -0.3, 0, 2.7, 'metal_bare', 0.01))
    return o

def car():
    o = [box(1.8, 4.4, 0.6, 0, 0, 0.65, 'car_paint', 0.08), box(1.62, 2.1, 0.5, 0, 0.2, 1.18, 'glass', 0.08), box(1.65, 2.0, 0.06, 0, 0.2, 1.45, 'car_paint', 0.03)]
    for x in (-0.85, 0.85):
        for y in (-1.4, 1.35): o += [cyl(0.34, 0.24, x, y, 0.34, 'rubber', 20, axis='X'), cyl(0.2, 0.25, x, y, 0.34, 'chrome', 14, axis='X')]
    o += [box(0.3, 0.02, 0.12, x, -2.2, 0.75, 'lamp', 0.01) for x in (-0.6, 0.6)] + [box(0.3, 0.02, 0.1, x, 2.2, 0.75, 'lamp_red', 0.01) for x in (-0.6, 0.6)]
    o += [box(1.82, 0.15, 0.12, 0, -2.22, 0.45, 'chrome', 0.03), box(1.82, 0.15, 0.12, 0, 2.22, 0.45, 'chrome', 0.03)]
    return o

def laundry_truck():
    o = [box(2.4, 2.2, 2.2, 0, -2.6, 1.5, 'plastic_white', 0.06), box(2.2, 0.05, 0.9, 0, -3.72, 1.9, 'glass', 0.03), box(2.5, 5.5, 2.8, 0, 1.4, 2.0, 'plastic_white', 0.03), box(2.5, 0.08, 0.6, 0, 4.16, 0.6, 'metal_bare', 0.01)]
    o.append(box(2.52, 4.5, 0.6, 0, 1.4, 2.4, 'blue_paint', 0.0))
    for y in (-2.6, 0.5, 3.2):
        for x in (-1.1, 1.1): o += [cyl(0.5, 0.35, x, y, 0.5, 'rubber', 20, axis='X'), cyl(0.28, 0.36, x, y, 0.5, 'steel', 14, axis='X')]
    o += [box(0.4, 0.04, 0.2, x, -3.71, 0.9, 'lamp', 0.02) for x in (-0.9, 0.9)]
    return o

def tree_pine():
    o = [cyl(0.25, 6, 0, 0, 3, 'bark', 8, 0.12)]
    for i, (r, z, h) in enumerate(((2.6, 3.2, 3.5), (2.1, 5.0, 3.2), (1.6, 6.8, 2.8), (1.0, 8.4, 2.2))):
        c = cyl(r, h, 0, 0, z, 'foliage', 9, 0.05);
        for v in c.data.vertices: v.co.x += rnd.uniform(-0.25, 0.25); v.co.y += rnd.uniform(-0.25, 0.25)
        o.append(c)
    return o

def tree_dead():
    o = [cyl(0.2, 5, 0, 0, 2.5, 'bark', 8, 0.08)]
    for i in range(5):
        a = i * 1.3; z = 2.2 + i * 0.6
        o.append(tube([(0, 0, z), (math.cos(a) * 1.4, math.sin(a) * 1.4, z + 1.0), (math.cos(a) * 1.9, math.sin(a) * 1.9, z + 1.8)], 0.06, 'bark'))
    return o

def rock():
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1.0); o = bpy.context.active_object; o.data.materials.append(M('rock'))
    for v in o.data.vertices: v.co *= rnd.uniform(0.75, 1.15); v.co.z *= 0.6
    return [o]

def bush():
    o = []
    for i in range(5): o.append(sphere(rnd.uniform(0.4, 0.7), rnd.uniform(-0.5, 0.5), rnd.uniform(-0.5, 0.5), rnd.uniform(0.3, 0.6), 'foliage', seg=8))
    return o

def laundry_cart():
    o = [box(1.2, 0.8, 0.8, 0, 0, 0.62, 'fabric', 0.05), box(1.24, 0.84, 0.05, 0, 0, 1.0, 'steel', 0.01)]
    for x in (-0.55, 0.55):
        for y in (-0.35, 0.35): o += [cyl(0.015, 0.95, x, y, 0.55, 'steel', 6), cyl(0.06, 0.04, x, y, 0.06, 'rubber', 12, axis='X')]
    for i in range(4): o.append(sphere(0.25, -0.3 + i * 0.2, rnd.uniform(-0.2, 0.2), 0.98, rnd.choice(['linen', 'fabric', 'blanket']), sz=0.5, seg=10))
    return o

def tv():
    return [box(1.2, 0.1, 0.72, 0, 0, 0, 'plastic_black', 0.02), box(1.1, 0.01, 0.62, 0, -0.055, 0, 'screen', 0), box(0.2, 0.4, 0.2, 0, 0.25, 0, 'metal_paint')]

def payphone():
    return [box(0.4, 0.2, 0.7, 0, 0, 1.4, 'chrome', 0.02), box(0.26, 0.02, 0.26, 0, -0.105, 1.35, 'plastic_black', 0.01), box(0.07, 0.1, 0.25, 0.16, -0.14, 1.45, 'plastic_black', 0.02), tube([(0.16, -0.1, 1.3), (0.1, -0.15, 1.1), (0.0, -0.11, 1.15)], 0.008, 'chrome')]

def vending_machine():
    o = [box(1.0, 0.85, 1.9, 0, 0, 0.95, 'metal_red', 0.02), box(0.6, 0.02, 1.2, -0.12, -0.43, 1.15, 'glass', 0.004), box(0.25, 0.02, 0.6, 0.33, -0.43, 1.2, 'plastic_black', 0.004)]
    for r in range(5):
        for c in range(4): o.append(box(0.1, 0.15, 0.14, -0.33 + c * 0.14, -0.3, 0.7 + r * 0.22, rnd.choice(['metal_red', 'blue_paint', 'metal_yellow', 'plastic_white']), 0.01))
    o.append(box(0.56, 0.02, 0.1, -0.12, -0.43, 1.82, 'lamp', 0))
    return o

def stairs_metal():  # 14 steps rising 3.5m along +Y over 10.5m, 2m wide, with rails
    o = []
    for i in range(14):
        o.append(box(2.0, 0.75, 0.05, 0, -5.25 + 0.375 + i * 0.75, 0.25 * (i + 1) - 0.025, 'metal_bare', 0.005))
        o.append(box(2.0, 0.03, 0.22, 0, -5.25 + i * 0.75, 0.25 * (i + 1) - 0.13, 'metal_paint', 0))
    for x in (-1.0, 1.0):
        o.append(box(0.06, 10.9, 0.25, x, 0, 1.6, 'metal_paint', 0, rx=math.atan2(3.5, 10.5)))
        o.append(tube([(x, -5.25, 1.0), (x, 5.25, 4.5)], 0.025, 'metal_yellow'))
        for i in range(0, 14, 3): o.append(cyl(0.02, 1.0, x, -5.25 + i * 0.75, 0.25 * i + 0.5, 'metal_yellow', 6))
    return o

def railing():  # 3m railing segment
    o = [tube([(-1.5, 0, 1.0), (1.5, 0, 1.0)], 0.025, 'metal_yellow'), tube([(-1.5, 0, 0.5), (1.5, 0, 0.5)], 0.015, 'metal_yellow'), box(3, 0.08, 0.08, 0, 0, 0.04, 'metal_paint', 0)]
    o += [cyl(0.02, 1.0, x, 0, 0.5, 'metal_yellow', 6) for x in (-1.5, -0.5, 0.5, 1.5)]
    return o

def tunnel_segment():  # 4m arched brick tunnel along Y, inner width 2.4, height 2.6
    o = [box(2.4, 4, 0.3, 0, 0, -0.15, 'concrete_dark', 0.0)]
    for s in (-1, 1): o.append(box(0.3, 4, 1.8, s * 1.35, 0, 0.9, 'tunnel_brick', 0.01))
    bm = bmesh.new(); seg = 12
    for i in range(seg + 1):
        a = math.pi * i / seg
        for y in (-2, 2):
            for rr in (1.2, 1.5): bm.verts.new((math.cos(a) * rr, y, 1.8 + math.sin(a) * rr * 0.65))
    bm.verts.ensure_lookup_table()
    for i in range(seg):
        b = i * 4; n = (i + 1) * 4
        for f in ((b, b + 2, n + 2, n), (b + 1, n + 1, n + 3, b + 3), (b, n, n + 1, b + 1), (b + 2, b + 3, n + 3, n + 2)): bm.faces.new([bm.verts[k] for k in f])
    o.append(_obj(bm, 'tunnel_brick'))
    o += [cyl(0.12, 4, -0.95, 0, 1.9, 'metal_bare', 12, axis='Y'), cyl(0.06, 4, -0.95, 0, 1.6, 'metal_red', 10, axis='Y'), box(0.06, 0.2, 0.06, -0.95, 0, 2.1, 'metal_paint')]
    o += [box(0.2, 0.08, 0.06, 0, 0, 2.35, 'metal_paint', 0.004), box(0.16, 0.06, 0.02, 0, 0, 2.31, 'lamp', 0)]
    return o

def grate():
    return [box(2.4, 0.1, 0.1, 0, 0, z, 'metal_bare', 0.01) for z in (0.05, 1.3, 2.55)] + [cyl(0.025, 2.6, -1.1 + i * 0.16, 0, 1.3, 'metal_red', 6) for i in range(15)]

def ladder():  # generic 1m section, tiles vertically
    return [box(0.05, 0.05, 1.0, x, 0, 0.5, 'steel', 0.005) for x in (-0.22, 0.22)] + [cyl(0.015, 0.44, 0, 0, 0.15 + k * 0.3, 'steel', 6, axis='X') for k in range(4)]

def pipe_run():  # 4m ceiling pipe bundle along Y
    return [cyl(0.12, 4, 0, 0, 0, 'metal_bare', 12, axis='Y'), cyl(0.06, 4, 0.25, 0, 0.05, 'metal_red', 10, axis='Y'), cyl(0.04, 4, -0.22, 0, -0.03, 'metal_yellow', 8, axis='Y'),
            box(0.7, 0.06, 0.04, 0, -1.5, 0.15, 'metal_paint'), box(0.7, 0.06, 0.04, 0, 1.5, 0.15, 'metal_paint')]

def pillar():
    return [box(0.6, 0.6, 4.0, 0, 0, 2.0, 'concrete_raw', 0.03), box(0.7, 0.7, 0.3, 0, 0, 0.15, 'concrete_dark', 0.02)]

def window_frame():  # 2x2 barred window insert
    o = [box(2.1, 0.2, 0.08, 0, 0, z, 'metal_paint', 0.01) for z in (0.0, 2.0)] + [box(0.08, 0.2, 2.0, x, 0, 1.0, 'metal_paint', 0.01) for x in (-1.0, 1.0)]
    o += [cyl(0.015, 2.0, -0.9 + i * 0.15, -0.05, 1.0, 'metal_paint', 6) for i in range(13)] + [box(2.0, 0.02, 2.0, 0, 0.05, 1.0, 'glass', 0)]
    return o

def razor_coil():  # 3m
    return [torus(0.38, 0.012, -1.35 + i * 0.3, 0, 0.4, 'chrome', rx=math.pi / 2, ry=0.3 * (i % 2), seg=16) for i in range(10)]

def drainpipe():  # 1m segment w/ bracket
    return [cyl(0.07, 1.0, 0, 0, 0.5, 'metal_bare', 10), box(0.2, 0.12, 0.04, 0, 0.08, 0.8, 'metal_paint', 0.004)]

def handball_wall():
    return [box(16, 0.6, 4.5, 0, 0, 2.25, 'concrete_raw', 0.04), box(16.3, 0.8, 0.2, 0, 0, 4.55, 'concrete_dark', 0.02)]

def guard_shack():
    o = [box(6, 5, 0.2, 0, 0, 0.1, 'concrete_dark')]
    for s in (-1, 1): o.append(box(6, 0.2, 1.1, 0, s * 2.4, 0.65, 'concrete_raw', 0.01)); o.append(box(0.2, 5, 1.1, s * 2.9, 0, 0.65, 'concrete_raw', 0.01))
    for s in (-1, 1): o += [box(6, 0.06, 1.6, 0, s * 2.4, 2.0, 'glass', 0), box(0.06, 5, 1.6, s * 2.9, 0, 2.0, 'glass', 0)]
    for x in (-2.9, 2.9):
        for y in (-2.4, 2.4): o.append(box(0.15, 0.15, 3, x, y, 1.5, 'metal_paint'))
    o += [box(6.6, 5.6, 0.3, 0, 0, 3.1, 'roof', 0.02), box(2, 0.7, 0.9, 0, 1.8, 0.65, 'metal_paint', 0.01), box(1.6, 0.5, 0.04, 0, 1.8, 1.12, 'screen', 0)]
    return o

def serving_tray_stack():
    return [box(0.45, 0.35, 0.02, 0, 0, 0.01 + i * 0.022, 'plastic_white', 0.004) for i in range(12)]

def boxes_stack():
    return [box(0.6, 0.45, 0.4, rnd.uniform(-0.05, 0.05), rnd.uniform(-0.05, 0.05), 0.2 + i * 0.41, 'cardboard', 0.01, rz=rnd.uniform(-0.1, 0.1)) for i in range(3)]

def altar():
    return [box(2.4, 1.0, 1.0, 0, 0, 0.5, 'wood_dark', 0.02), box(2.6, 1.1, 0.05, 0, 0, 1.02, 'wood', 0.01), box(0.12, 0.06, 1.4, 0, 0.4, 1.9, 'wood', 0.01), box(0.7, 0.06, 0.12, 0, 0.4, 2.2, 'wood', 0.01)] + [cyl(0.025, 0.25, -0.9 + i * 0.36, 0, 1.17, 'paper', 8) for i in range(6)]

def pew():
    return [box(3.6, 0.45, 0.06, 0, 0, 0.45, 'wood_dark', 0.01), box(3.6, 0.06, 0.55, 0, 0.22, 0.75, 'wood_dark', 0.01)] + [box(0.06, 0.5, 0.45, x, 0, 0.22, 'wood_dark', 0.005) for x in (-1.75, 0, 1.75)]

def workbench():
    o = [box(2.8, 1.0, 0.95, 0, 0, 0.475, 'metal_paint', 0.01), box(2.9, 1.1, 0.05, 0, 0, 0.975, 'wood_dark', 0.005), box(0.8, 0.6, 0.6, -0.5, 0, 1.3, 'metal_yellow', 0.02), cyl(0.15, 0.2, -0.5, 0, 1.7, 'steel', 14)]
    o += [box(0.6, 0.3, 0.012, 0.8, -0.1, 1.01 + i * 0.012, 'chrome', 0.002) for i in range(5)] + [box(0.3, 0.3, 0.2, 1.1, 0.25, 1.1, 'metal_bare', 0.01)]
    return o

PROPS = {k: v for k, v in list(globals().items()) if callable(v) and k not in ('M', 'reset', 'box', 'cyl', 'sphere', 'torus', 'tube', 'plane', 'finish', 'office_chair_at', 'preview', '_obj', 'Vector', 'Matrix') and getattr(v, '__module__', None) == '__main__' and v.__code__.co_argcount == 0}


def preview(names, png):
    scn = bpy.context.scene
    c = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); scn.collection.objects.link(c); scn.camera = c
    L = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN')); L.data.energy = 4; L.rotation_euler = (0.7, 0.2, 0.6); scn.collection.objects.link(L)
    w = bpy.data.worlds.new('w'); w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (0.25, 0.27, 0.3, 1); w.node_tree.nodes['Background'].inputs[1].default_value = 0.8; scn.world = w
    scn.view_settings.view_transform = 'Standard'; scn.render.engine = 'CYCLES'; scn.cycles.samples = 16; scn.render.resolution_x = scn.render.resolution_y = 384
    for o in list(scn.objects):
        if o.type != 'MESH': continue
        for other in scn.objects:
            if other.type == 'MESH': other.hide_render = other is not o
        bb = [o.matrix_world @ Vector(v) for v in o.bound_box]; ctr = sum(bb, Vector()) / 8; rad = max((v - ctr).length for v in bb)
        c.location = ctr + Vector((-1.2, -1.6, 0.9)).normalized() * rad * 2.6; c.rotation_euler = (ctr - c.location).to_track_quat('-Z', 'Y').to_euler(); c.data.clip_end = 500
        scn.render.filepath = os.path.join(png, o.name + '.png'); bpy.ops.render.render(write_still=True)


for name, fn in PROPS.items():
    if ONLY and name not in ONLY: continue
    reset(); objs = fn(); o = finish(name, objs)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + '.glb'), export_format='GLB', export_apply=True, export_yup=True)
    print('PROP', name, len(o.data.vertices), flush=True)
    if PREVIEW: os.makedirs(PREVIEW, exist_ok=True); preview([name], PREVIEW)
print('DONE')
