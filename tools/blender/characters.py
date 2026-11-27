# DEADLOCK: THE ESCAPE — character generator.
# Builds rigged, animated humans (body, sculpted head with facial shape keys, clothing, hair)
# and exports one GLB per character. Run:
#   blender -b -P tools/blender/characters.py -- <out_dir> [name,name] [--preview <png_dir>]
import bpy, bmesh, math, sys, os, random
from mathutils import Vector, Matrix, Euler, kdtree, noise

argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
OUT = argv[0] if argv else 'game/assets/models/characters'
ONLY = argv[1].split(',') if len(argv) > 1 and not argv[1].startswith('--') else None
PREVIEW = argv[argv.index('--preview') + 1] if '--preview' in argv else None
os.makedirs(OUT, exist_ok=True)
FPS = 24

# ----------------------------------------------------------------------------- cast
BASE = dict(height=1.8, build=1.0, muscle=1.0, female=False, skin=(0.23, 0.13, 0.08), hair='fade', hair_color=(0.02, 0.015, 0.01),
            beard='none', eye=(0.12, 0.06, 0.03), outfit='inmate', face={}, glasses=False, cap=False, tattoo=False, scar=False)
ORANGE, KHAKI, NAVY, BLACK, WHITE = (0.55, 0.13, 0.02), (0.35, 0.29, 0.17), (0.035, 0.05, 0.085), (0.015, 0.015, 0.017), (0.75, 0.74, 0.7)
OUTFITS = {
    'inmate': dict(top=ORANGE, bottom=ORANGE, shoes=(0.32, 0.32, 0.3), sleeve='short'),
    'inmate_tee': dict(top=(0.7, 0.69, 0.65), bottom=ORANGE, shoes=(0.32, 0.32, 0.3), sleeve='short'),
    'guard': dict(top=NAVY, bottom=BLACK, shoes=(0.01, 0.01, 0.01), sleeve='short', belt=True, badge=True),
    'captain': dict(top=(0.72, 0.71, 0.66), bottom=BLACK, shoes=(0.01, 0.01, 0.01), sleeve='long', belt=True, badge=True),
    'doctor': dict(top=(0.8, 0.8, 0.78), bottom=(0.1, 0.16, 0.24), shoes=(0.03, 0.03, 0.03), sleeve='long', coat=True),
    'suit': dict(top=(0.04, 0.04, 0.05), bottom=(0.04, 0.04, 0.05), shoes=(0.01, 0.01, 0.01), sleeve='long', tie=True),
}
SK = {'dark': (0.11, 0.06, 0.035), 'deep': (0.17, 0.09, 0.05), 'brown': (0.26, 0.15, 0.08), 'tan': (0.42, 0.26, 0.15), 'olive': (0.5, 0.33, 0.2), 'light': (0.68, 0.48, 0.36), 'pale': (0.75, 0.56, 0.45)}
CAST = {
    'malik': dict(skin=SK['deep'], hair='fade', beard='full', muscle=1.12, build=1.02, height=1.84, face=dict(jaw=1.15, chin=0.7, nose_w=1.2, lips=1.25, brow=1.1, cheek=1.1)),
    'tomas': dict(skin=SK['olive'], hair='curly', beard='stubble', muscle=0.9, build=0.92, height=1.72, face=dict(jaw=0.9, nose_len=1.1, eye_depth=0.8)),
    'ray': dict(skin=SK['brown'], hair='grey', hair_color=(0.45, 0.44, 0.42), beard='full', glasses=True, build=0.95, muscle=0.85, height=1.76, face=dict(cheek=0.8, brow=1.2, nose_w=1.15)),
    'lou': dict(skin=SK['light'], hair='bald', beard='goatee', hair_color=(0.12, 0.08, 0.05), build=1.35, muscle=1.15, height=1.86, outfit='inmate_tee', face=dict(jaw=1.3, width=1.08, nose_len=1.1)),
    'kane': dict(skin=SK['dark'], hair='bald', beard='goatee', muscle=1.3, build=1.08, height=1.9, tattoo=True, scar=True, face=dict(jaw=1.3, brow=1.4, eye_depth=1.3, nose_w=1.2)),
    'curtis': dict(skin=SK['tan'], hair='buzz', hair_color=(0.15, 0.1, 0.06), beard='stubble', build=0.82, muscle=0.8, height=1.74, face=dict(cheek=0.6, eye_depth=1.4, jaw=0.85)),
    'amos': dict(skin=SK['brown'], hair='dreads', beard='full', build=1.0, height=1.79, face=dict(lips=1.15, nose_w=1.15)),
    'voss': dict(skin=SK['pale'], hair='slick', hair_color=(0.2, 0.14, 0.08), beard='none', outfit='captain', build=1.1, muscle=1.05, height=1.87, face=dict(jaw=1.25, nose_len=1.2, brow=1.2, eye_depth=1.2)),
    'reyes': dict(skin=SK['olive'], hair='bun', hair_color=(0.03, 0.02, 0.015), outfit='guard', female=True, height=1.68, build=0.9, muscle=0.85, face=dict(jaw=0.8, nose_len=0.85, lips=1.1, width=0.95)),
    'doyle': dict(skin=SK['light'], hair='buzz', hair_color=(0.35, 0.18, 0.08), beard='mustache', outfit='guard', build=1.3, height=1.8, cap=True, face=dict(width=1.08, jaw=1.1)),
    'okafor': dict(skin=SK['dark'], hair='bun', outfit='doctor', female=True, glasses=True, height=1.7, build=0.9, muscle=0.85, face=dict(lips=1.2, nose_w=1.1, jaw=0.85)),
    'crane': dict(skin=SK['pale'], hair='grey', hair_color=(0.5, 0.49, 0.46), outfit='suit', build=1.1, height=1.8, glasses=True, face=dict(jaw=0.9, nose_len=1.2)),
    'briggs': dict(skin=SK['light'], hair='shaved', outfit='guard', build=1.25, muscle=1.25, height=1.93, beard='stubble', face=dict(jaw=1.35, brow=1.3, width=1.1)),
    # generic population (tinted further in-engine)
    'inmate_a': dict(skin=SK['brown'], hair='cornrows', beard='goatee', muscle=1.05),
    'inmate_b': dict(skin=SK['light'], hair='buzz', hair_color=(0.2, 0.13, 0.07), beard='full', build=1.15, outfit='inmate_tee', tattoo=True),
    'inmate_c': dict(skin=SK['dark'], hair='fade', beard='none', build=0.95, height=1.76, face=dict(lips=1.2, nose_w=1.2)),
    'inmate_d': dict(skin=SK['tan'], hair='slick', hair_color=(0.02, 0.02, 0.02), beard='mustache', build=1.05, face=dict(nose_len=1.15)),
    'inmate_e': dict(skin=SK['pale'], hair='shaved', beard='stubble', build=1.2, muscle=1.15, tattoo=True, height=1.85),
    'inmate_f': dict(skin=SK['deep'], hair='afro', beard='stubble', build=0.9, height=1.78, outfit='inmate_tee'),
    'inmate_g': dict(skin=SK['olive'], hair='buzz', beard='goatee', build=1.25, height=1.7, face=dict(width=1.06)),
    'inmate_h': dict(skin=SK['brown'], hair='grey', hair_color=(0.4, 0.4, 0.38), beard='full', build=1.1, height=1.75),
    'guard_a': dict(skin=SK['tan'], hair='buzz', outfit='guard', cap=True, build=1.05),
    'guard_b': dict(skin=SK['brown'], hair='fade', outfit='guard', beard='goatee', build=1.15),
    'guard_c': dict(skin=SK['pale'], hair='slick', hair_color=(0.3, 0.22, 0.12), outfit='guard', beard='stubble', build=1.0, height=1.83),
    'guard_d': dict(skin=SK['dark'], hair='shaved', outfit='guard', build=1.2, muscle=1.1, cap=True),
}


def P(name):
    p = {**BASE, **CAST[name]}; p['face'] = {**dict(jaw=1, chin=0.5, eye_depth=1, brow=1, nose_len=1, nose_w=1, lips=1, cheek=1, width=1), **p['face']}
    p['o'] = {**OUTFITS[p['outfit']]}; p['name'] = name; return p


# ----------------------------------------------------------------------------- helpers
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = FPS

def mat(name, color, rough=0.8, metal=0.0):
    m = bpy.data.materials.get(name)
    if m: return m
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value = (*color, 1)
    b.inputs['Roughness'].default_value = rough; b.inputs['Metallic'].default_value = metal
    return m

def obj_from_bm(name, bm, materials=()):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    for m in materials: me.materials.append(m)
    for poly in me.polygons: poly.use_smooth = True
    return o

def gauss(x, s): return math.exp(-(x * x) / (2 * s * s))
def sat(x): return max(0.0, min(1.0, x))


# ----------------------------------------------------------------------------- skeleton (A-pose, Z up, faces -Y)
def joints(p):
    s, b, m = p['height'] / 1.8, p['build'], p['muscle'] * (0.86 if p['female'] else 1)
    sh = 0.2 * m if not p['female'] else 0.17
    a = math.radians(40)
    J = {
        'pelvis': (0, 0, 0.96), 'waist': (0, 0, 1.09), 'chest': (0, 0, 1.28), 'upper': (0, 0, 1.43), 'neck0': (0, 0, 1.52), 'neck1': (0, -0.005, 1.65), 'head': (0, 0, 1.62), 'crown': (0, 0, 1.84),
        'clav': (0.03, 0.0, 1.47), 'sh': (sh, 0.02, 1.465),
    }
    sx, sz = J['sh'][0], J['sh'][2]
    J['el'] = (sx + 0.30 * math.sin(a), 0.03, sz - 0.30 * math.cos(a))
    J['wr'] = (J['el'][0] + 0.25 * math.sin(a), 0.0, J['el'][2] - 0.25 * math.cos(a))
    J['hand'] = (J['wr'][0] + 0.08 * math.sin(a), -0.005, J['wr'][2] - 0.08 * math.cos(a))
    J['fing'] = (J['wr'][0] + 0.17 * math.sin(a), -0.01, J['wr'][2] - 0.17 * math.cos(a))
    hw = 0.095 * (1.06 if p['female'] else 1)
    J.update({'hip': (hw, 0, 0.92), 'knee': (hw + 0.005, -0.01, 0.52), 'ankle': (hw + 0.005, 0.03, 0.09), 'ball': (hw + 0.008, -0.08, 0.03), 'toe': (hw + 0.01, -0.15, 0.025)})
    return {k: Vector(v) * s for k, v in J.items()}


def mirror(v): return Vector((-v.x, v.y, v.z))


# ----------------------------------------------------------------------------- body via Skin modifier
def build_body(p, J):
    b, m, f = p['build'], p['muscle'], p['female']
    verts, edges, radii = [], [], []
    def V(co, r): verts.append(co); radii.append(r); return len(verts) - 1
    sc = p['height'] / 1.8
    R = lambda x, y: (x * sc, y * sc)
    pel = V(J['pelvis'], R(0.155 * b * (1.08 if f else 1), 0.11 * b))
    wai = V(J['waist'], R(0.138 * b * (0.88 if f else 1), 0.1 * b))
    che = V(J['chest'], R(0.158 * m, (0.125 if f else 0.118) * max(b, m)))
    upp = V(J['upper'], R(0.19 * m, 0.115 * m))
    n0 = V(J['neck0'], R(0.074 * m, 0.068)); n1 = V(J['neck1'], R(0.062 * m, 0.064))
    edges += [(pel, wai), (wai, che), (che, upp), (upp, n0), (n0, n1)]
    for side in (1, -1):
        mv = (lambda v: v) if side > 0 else mirror
        sh = V(mv(J['sh']), R(0.06 * m, 0.062 * m)); el = V(mv(J['el']), R(0.043 * (0.8 + 0.2 * m), 0.043 * (0.8 + 0.2 * m)))
        wr = V(mv(J['wr']), R(0.032, 0.024)); ha = V(mv(J['hand']), R(0.05, 0.02)); fi = V(mv(J['fing']), R(0.044, 0.014))
        mid_ua = V(mv((J['sh'] + J['el']) / 2), R(0.054 * m, 0.054 * m)); mid_fa = V(mv(J['el'] * 0.65 + J['wr'] * 0.35), R(0.047 * (0.85 + 0.15 * m), 0.043))
        th = V(mv(J['wr'] * 0.4 + J['hand'] * 0.6 + Vector((0, -0.035 * sc, 0.0))), R(0.014, 0.014))
        trap = V(mv(Vector((0.1, 0.015, 1.49)) * sc), R(0.07 * m, 0.065))
        edges += [(n0, trap), (trap, sh), (upp, sh), (sh, mid_ua), (mid_ua, el), (el, mid_fa), (mid_fa, wr), (wr, ha), (ha, fi), (wr, th)]
        hp = V(mv(J['hip']), R(0.1 * b, 0.1 * b)); mt = V(mv(J['hip'] * 0.5 + J['knee'] * 0.5), R(0.082 * b, 0.084 * b))
        kn = V(mv(J['knee']), R(0.056, 0.058)); calf = V(mv(J['knee'] * 0.6 + J['ankle'] * 0.4 + Vector((0, 0.012 * sc, 0))), R(0.058, 0.064))
        an = V(mv(J['ankle']), R(0.034, 0.036)); bl = V(mv(J['ball']), R(0.042, 0.03)); to = V(mv(J['toe']), R(0.038, 0.022))
        edges += [(pel, hp), (hp, mt), (mt, kn), (kn, calf), (calf, an), (an, bl), (bl, to)]
    me = bpy.data.meshes.new('body_skel'); me.from_pydata([tuple(v) for v in verts], edges, [])
    o = bpy.data.objects.new('BodySkel', me); bpy.context.collection.objects.link(o)
    sk = o.modifiers.new('skin', 'SKIN'); sk.use_smooth_shade = True; sk.branch_smoothing = 0.6
    for i, r in enumerate(radii): me.skin_vertices[0].data[i].radius = r
    me.skin_vertices[0].data[pel].use_root = True
    o.modifiers.new('sub', 'SUBSURF').levels = 2
    dg = bpy.context.evaluated_depsgraph_get(); me2 = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
    bpy.data.objects.remove(o)
    body = bpy.data.objects.new('Body', me2); bpy.context.collection.objects.link(body)
    # subtle anatomy: pecs/glutes/calves via displacement along normals
    bm = bmesh.new(); bm.from_mesh(me2); bm.normal_update()
    for v in bm.verts:
        c = v.co / sc; n = v.normal
        d = 0.0
        if 1.22 < c.z < 1.4 and n.y < -0.4: d += (0.012 if not f else 0.03) * m * gauss(abs(c.x) - 0.085, 0.05) * gauss(c.z - 1.3, 0.05)   # pecs / bust
        if 0.86 < c.z < 1.0 and n.y > 0.4: d += 0.015 * b * gauss(abs(c.x) - 0.07, 0.06) * gauss(c.z - 0.9, 0.05)        # glutes
        if c.z < 1.0: d += 0.004 * noise.noise(c * 40)
        if 1.0 < c.z < 1.15 and n.y < -0.5: d -= 0.006 * (b - 0.9)
        v.co += n * d * sc
    bm.to_mesh(me2); bm.free()
    for poly in me2.polygons: poly.use_smooth = True
    return body


# ----------------------------------------------------------------------------- head
HS = (0.09, 0.118, 0.109)  # half extents: x, up, front
def sculpt(d, F):
    x, y, z = d.x, d.y, d.z; r, dx, dz = 1.0, 0.0, 0.0
    if y > 0.1 and z < 0.2: r += 0.06 * y * (0.2 - z)
    if y < -0.15: dx -= x * sat((-y - 0.15) / 0.8) * (0.34 - F['jaw'] * 0.22)
    if y < -0.55 and z > 0.2: dz += 0.1 * F['chin'] * sat((-y - 0.55) / 0.3) * z
    if z > 0.45: dz -= 0.08 * (z - 0.45)
    if z > 0.55:
        for s in (-1, 1): dz -= 0.13 * F['eye_depth'] * gauss(x - s * 0.4, 0.15) * gauss(y - 0.18, 0.11)
        dz += 0.07 * F['brow'] * gauss(y - 0.36, 0.07) * gauss(abs(x) - 0.35, 0.25)
        tt = sat((0.28 - y) / 0.42); prof = (0.05 + 0.22 * tt ** 1.6) * F['nose_len'] * (gauss(y + 0.16, 0.05) if y < -0.16 else 1)
        w = (0.07 + 0.14 * tt) * F['nose_w']
        if -0.3 < y < 0.3: dz += prof * gauss(x, w * 0.65)
        if -0.26 < y < -0.05: dz += 0.06 * F['nose_w'] * gauss(abs(x) - w * 0.9, 0.05) * gauss(y + 0.15, 0.05)
        dz += 0.075 * F['lips'] * gauss(y + 0.33, 0.045) * gauss(x, 0.24); dz += 0.085 * F['lips'] * gauss(y + 0.47, 0.05) * gauss(x, 0.22)
        dz -= 0.04 * gauss(y + 0.4, 0.016) * gauss(x, 0.26); dz -= 0.03 * gauss(y + 0.56, 0.04) * gauss(x, 0.2)
    if z > 0.2:
        ck = gauss(abs(x) - 0.62, 0.16) * gauss(y - 0.02, 0.14); dx += math.copysign(0.06 * F['cheek'] * ck, x); dz += 0.03 * F['cheek'] * ck
    return r, dx, dz

def head_point(d, F, mul=1.0):
    r, dx, dz = sculpt(d, F)
    return Vector(((d.x * r + dx) * HS[0] * F['width'] * mul, -(d.z * r + dz) * HS[2] * mul, d.y * r * HS[1] * mul))

def sphere_bm(seg=48, rings=36):
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1.0, calc_uvs=True); return bm

def to_local(v):  # blender sphere coords -> (x, up, front) unit dir
    d = Vector((v.x, v.z, -v.y)).normalized(); return d

def build_head(p, hc):
    F = p['face']; bm = sphere_bm(56, 42)
    dirs = {}
    for v in bm.verts: d = to_local(v.co); dirs[v.index] = d; v.co = head_point(d, F) + hc
    o = obj_from_bm('Head', bm)
    # shape keys: facial expressions & visemes
    o.shape_key_add(name='Basis')
    me = o.data
    def key(name, fn):
        k = o.shape_key_add(name=name, from_mix=False)
        for i, v in enumerate(me.vertices):
            d = dirs[i]; off = fn(d)
            if off: k.data[i].co = v.co + Vector(off) * 0.001
    mouth = lambda d: d.z > 0.4
    key('jaw_open', lambda d: (0, -2 * sat((-0.42 - d.y) / 0.1), -11 * sat((-0.42 - d.y) / 0.12)) if mouth(d) and d.y < -0.41 else ((0, 0, -2 * sat((-0.35 - d.y) / 0.07)) if mouth(d) and d.y < -0.35 else None))
    key('aa', lambda d: (0, -1, -8 * sat((-0.42 - d.y) / 0.1)) if mouth(d) and d.y < -0.41 else ((0, 0, 2) if mouth(d) and -0.4 < d.y < -0.28 and abs(d.x) < 0.25 else None))
    key('oo', lambda d: (-d.x * 9 * gauss(d.y + 0.4, 0.08), -4 * gauss(d.y + 0.4, 0.07) * gauss(d.x, 0.25), 0) if mouth(d) and abs(d.x) < 0.45 else None)
    key('ee', lambda d: (d.x * 8 * gauss(d.y + 0.4, 0.08), 1, 1.5 * math.copysign(1, -0.4 - d.y) * gauss(d.y + 0.4, 0.04)) if mouth(d) and abs(d.x) < 0.45 else None)
    key('mbp', lambda d: (0, -1.5 * gauss(d.y + 0.4, 0.06) * gauss(d.x, 0.25), 0.8 * math.copysign(1, -0.4 - d.y) * -gauss(d.y + 0.4, 0.03)) if mouth(d) else None)
    key('smile', lambda d: (math.copysign(3, d.x) * gauss(abs(d.x) - 0.28, 0.08) * gauss(d.y + 0.4, 0.08), 0, 3 * gauss(abs(d.x) - 0.28, 0.1) * gauss(d.y + 0.4, 0.1) + 1.2 * gauss(abs(d.x) - 0.55, 0.15) * gauss(d.y + 0.05, 0.12)) if d.z > 0.2 else None)
    key('frown', lambda d: (0, 0, -2.5 * gauss(abs(d.x) - 0.28, 0.08) * gauss(d.y + 0.42, 0.08) - 2 * gauss(abs(d.x) - 0.2, 0.15) * gauss(d.y - 0.34, 0.06)) if d.z > 0.3 else None)
    key('brow_up', lambda d: (0, 0, 3 * gauss(abs(d.x) - 0.35, 0.2) * gauss(d.y - 0.36, 0.08)) if d.z > 0.4 else None)
    return o, dirs

def shell(p, hc, name, keep, thickness, material):
    F = p['face']; bm = sphere_bm(72, 54); hidden = []
    for v in bm.verts:
        d = to_local(v.co); t = keep(d)
        if t is None: hidden.append(v); t = 0.94  # tucked under the scalp: gives a soft, tapered hairline
        v.co = head_point(d, F, t) + hc
    # drop faces that are entirely hidden (keeps the tapered border ring)
    hs = set(hidden); bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(v in hs for v in f.verts)], context='FACES')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    o = obj_from_bm(name, bm, [material])
    if thickness: sol = o.modifiers.new('sol', 'SOLIDIFY'); sol.thickness = thickness; sol.offset = -1
    return o

def hair_fn(style):
    def keep(d):
        line = d.y > 0.28 - (0.65 * -d.z if d.z < 0 else 0) and not (d.z > 0.55 and d.y < 0.62)
        if style == 'bun' or style == 'slick': line = d.y > 0.2 - (0.7 * -d.z if d.z < 0 else 0) and not (d.z > 0.6 and d.y < 0.55)
        if not line: return None
        t = {'fade': 1.012 + 0.03 * sat((d.y - 0.5) / 0.4), 'buzz': 1.015, 'shaved': 1.006, 'grey': 1.03, 'slick': 1.035 + 0.01 * d.y, 'bun': 1.03,
             'afro': 1.0 + 0.2 * sat((d.y + 0.2) / 0.8), 'curly': 1.0 + 0.09 * sat((d.y + 0.2) / 0.8) + 0.008 * noise.noise(d * 12),
             'cornrows': 1.016 + 0.01 * max(0.0, math.sin(d.x * 42)), 'dreads': 1.03}.get(style, 1.02)
        return t
    return keep

def beard_fn(style):
    def keep(d):
        if style == 'full':
            if d.y < -0.08 and d.z > -0.35 and not (d.z > 0.55 and -0.52 < d.y < -0.28 and abs(d.x) < 0.22) and not (d.z > 0.5 and d.y > -0.2 and abs(d.x) < 0.5):
                return 1.018 + 0.022 * sat((-d.y - 0.5) / 0.4)
        elif style == 'goatee':
            if d.z > 0.5 and d.y < -0.25 and abs(d.x) < 0.3 and not (-0.5 < d.y < -0.36 and abs(d.x) < 0.22): return 1.025
        elif style == 'mustache':
            if d.z > 0.62 and -0.35 < d.y < -0.24 and abs(d.x) < 0.3: return 1.03
        return None
    return keep


# ----------------------------------------------------------------------------- face parts
def eye_material():
    return mat('Eye', (0.5, 0.46, 0.42), 0.05)

def face_parts(p, hc, M):
    F = p['face']; objs = []
    for s in (1, -1):
        ec = Vector((s * 0.4 * HS[0] * F['width'], -HS[2] * 0.72, 0.2 * HS[1])) + hc
        bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=14, radius=0.0125, calc_uvs=True)
        bmesh.ops.translate(bm, verts=bm.verts, vec=ec); objs.append(obj_from_bm('Eye', bm, [eye_material()]))
        for r, dy, nm, col in ((0.0058, 0.0118, 'Iris', p['eye']), (0.0026, 0.0123, 'Pupil', (0.005, 0.005, 0.005))):
            bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=r, radius2=r, depth=0.0004)
            bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 3, 'X'))
            bmesh.ops.translate(bm, verts=bm.verts, vec=ec + Vector((0, -dy, 0))); objs.append(obj_from_bm(nm, bm, [mat(nm, col, 0.08)]))
        # eyelid: upper hemisphere shell slightly larger, shape key 'blink' closes it
        bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=10, radius=0.0136, calc_uvs=True)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < 0.0015 or v.co.y > 0.006], context='VERTS')
        bmesh.ops.translate(bm, verts=bm.verts, vec=ec); lid = obj_from_bm('Lid', bm, [M['skin']])
        lid.shape_key_add(name='Basis'); k = lid.shape_key_add(name='blink', from_mix=False)
        rot = Matrix.Rotation(math.radians(-95), 4, 'X')
        for i, v in enumerate(lid.data.vertices): k.data[i].co = ec + (rot @ (v.co - ec))
        objs.append(lid)
        # brow
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
        bmesh.ops.scale(bm, vec=(0.034, 0.008, 0.007), verts=bm.verts)
        bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(-8 * s), 3, 'Y'))
        bmesh.ops.translate(bm, verts=bm.verts, vec=Vector((s * 0.4 * HS[0] * F['width'], -HS[2] * (0.84 + 0.03 * F['brow']), 0.37 * HS[1])) + hc)
        objs.append(obj_from_bm('Brow', bm, [M['hair']]))
        # ear
        bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=10, radius=1.0)
        bmesh.ops.scale(bm, vec=(0.011, 0.02, 0.03), verts=bm.verts)
        bmesh.ops.translate(bm, verts=bm.verts, vec=Vector((s * HS[0] * F['width'] * 0.97, 0.008, 0.0)) + hc)
        objs.append(obj_from_bm('Ear', bm, [M['skin']]))
    # mouth interior (dark) visible when jaw opens
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=0.022)
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector((0, -HS[2] * 0.62, -0.42 * HS[1])) + hc)
    objs.append(obj_from_bm('MouthIn', bm, [M['mouth']]))
    if p['glasses']:
        for s in (1, -1):
            bm = bmesh.new(); bmesh.ops.create_circle(bm, cap_ends=False, radius=0.018, segments=16)
            bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 3, 'X'))
            bmesh.ops.translate(bm, verts=bm.verts, vec=Vector((s * 0.4 * HS[0] * F['width'], -HS[2] * 1.02, 0.2 * HS[1])) + hc)
            o = obj_from_bm('Glasses', bm, [M['metal']]); w = o.modifiers.new('w', 'WIREFRAME'); w.thickness = 0.0025; objs.append(o)
    return objs


# ----------------------------------------------------------------------------- clothing (grown from the body surface)
def grow(body, name, cuts, offset, materials, mat_fn, folds=0.004):
    # cuts: list of (point, normal): keep the side the normal points to
    bm = bmesh.new(); bm.from_mesh(body.data)
    for co, no, region in cuts:
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if (v.co - co).dot(no) < -1e-5 and region(v.co)], context='VERTS')
    bm.normal_update()
    for v in bm.verts:
        c = v.co; fold = folds * (noise.noise(c * Vector((18, 18, 6))) + 0.5 * noise.noise(c * 45))
        v.co = c + v.normal * (offset + fold)
    for f in bm.faces: f.material_index = mat_fn(f.calc_center_median())
    o = obj_from_bm(name, bm, materials)
    sol = o.modifiers.new('sol', 'SOLIDIFY'); sol.thickness = 0.004; sol.offset = -1
    return o

def build_clothes(p, body, J, M):
    o, s = p['o'], p['height'] / 1.8; out = []
    ALL = lambda c: True
    cuts = [(J['neck0'] + Vector((0, 0, 0.012 * s)), Vector((0, 0.2, -1)), lambda c: math.hypot(c.x, c.y) < 0.085 * s), (J['ankle'] + Vector((0, 0, 0.05 * s)), Vector((0, 0, 1)), ALL)]
    for side in (1, -1):
        mv = (lambda v: v) if side > 0 else mirror
        if o['sleeve'] == 'short': a, b, t = mv(J['sh']), mv(J['el']), 0.48
        else: a, b, t = mv(J['el']), mv(J['wr']), 0.93
        a0, a1 = mv(J['sh']), mv(J['fing'])
        def near_arm(c, a0=a0, a1=a1):  # only cut geometry close to this arm's bone line
            d = a1 - a0; t2 = max(0.0, min(1.0, (c - a0).dot(d) / d.length_squared)); return (c - (a0 + d * t2)).length < 0.11 * s
        cuts.append((a.lerp(b, t), (a - b).normalized(), near_arm))
    if o.get('coat'):
        top_mi = lambda c: 0
    else:
        top_mi = lambda c: 0 if c.z > J['pelvis'].z + 0.04 * s else 1
    cl = grow(body, 'Clothes', cuts, 0.009 * s, [M['top'], M['bottom']], top_mi, 0.005)
    # V-neck / collar: open the front of the neckline slightly
    out.append(cl)
    shoes = grow(body, 'Shoes', [(J['ankle'] + Vector((0, 0, 0.045 * s)), Vector((0, 0, -1)), lambda c: True)], 0.013 * s, [M['shoes']], lambda c: 0, 0.0)
    bmq = bmesh.new(); bmq.from_mesh(shoes.data)
    for v in bmq.verts: v.co.z = max(v.co.z, 0.0)
    bmq.to_mesh(shoes.data); bmq.free(); out.append(shoes)
    if o.get('coat'):  # lab coat skirt hangs from waist to knee
        bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=False, segments=24, radius1=0.2 * p['build'] * s, radius2=0.175 * p['build'] * s, depth=0.5 * s)
        bmesh.ops.translate(bm, verts=bm.verts, vec=(0, 0, J['pelvis'].z - 0.2 * s)); out.append(obj_from_bm('Coat', bm, [M['top']]))
    if o.get('belt'):
        bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=False, segments=24, radius1=0.16 * p['build'] * s, radius2=0.16 * p['build'] * s, depth=0.045 * s)
        bmesh.ops.scale(bm, vec=(1, 0.78, 1), verts=bm.verts); bmesh.ops.translate(bm, verts=bm.verts, vec=(0, 0, J['pelvis'].z + 0.02 * s))
        out.append(obj_from_bm('Belt', bm, [M['black']]))
        for x, w, h, d, z, nm in ((0.17, 0.05, 0.13, 0.08, -0.05, 'Holster'), (-0.17, 0.035, 0.45, 0.035, -0.2, 'Baton'), (0.09, 0.05, 0.09, 0.03, 0.33, 'Radio')):
            bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1); bmesh.ops.scale(bm, vec=(w * s, d * s, h * s), verts=bm.verts)
            y = -0.12 * p['muscle'] * s if nm == 'Radio' else 0.0
            bmesh.ops.translate(bm, verts=bm.verts, vec=(x * p['build'] * s, y, J['pelvis'].z + z * s)); out.append(obj_from_bm(nm, bm, [M['black']]))
    if o.get('badge'):
        bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.018 * s, radius2=0.018 * s, depth=0.004)
        bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 3, 'X'))
        bmesh.ops.translate(bm, verts=bm.verts, vec=(-0.08 * s, -0.13 * p['muscle'] * s, 1.34 * s)); out.append(obj_from_bm('Badge', bm, [M['metal']]))
    if o.get('tie'):
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1); bmesh.ops.scale(bm, vec=(0.04 * s, 0.01, 0.32 * s), verts=bm.verts)
        bmesh.ops.translate(bm, verts=bm.verts, vec=(0, -0.125 * p['muscle'] * s, 1.3 * s)); out.append(obj_from_bm('Tie', bm, [M['tie']]))
    if p['outfit'].startswith('inmate'):  # stencilled number patch
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1); bmesh.ops.scale(bm, vec=(0.08 * s, 0.004, 0.025 * s), verts=bm.verts)
        bmesh.ops.translate(bm, verts=bm.verts, vec=(0.09 * s, -0.128 * p['muscle'] * s, 1.33 * s)); out.append(obj_from_bm('Patch', bm, [M['white']]))
    return out


# ----------------------------------------------------------------------------- armature
BONES = [  # name, parent, head joint, tail joint
    ('hips', None, 'pelvis', 'waist'), ('spine', 'hips', 'waist', 'chest'), ('chest', 'spine', 'chest', 'upper'),
    ('neck', 'chest', 'neck0', 'neck1'), ('head', 'neck', 'neck1', 'crown'),
    ('clavicle', 'chest', 'clav', 'sh'), ('upperarm', 'clavicle', 'sh', 'el'), ('forearm', 'upperarm', 'el', 'wr'), ('hand', 'forearm', 'wr', 'fing'),
    ('thigh', 'hips', 'hip', 'knee'), ('shin', 'thigh', 'knee', 'ankle'), ('foot', 'shin', 'ankle', 'ball'), ('toe', 'foot', 'ball', 'toe'),
]
SIDED = {'clavicle', 'upperarm', 'forearm', 'hand', 'thigh', 'shin', 'foot', 'toe'}

def build_armature(J):
    ad = bpy.data.armatures.new('Rig'); arm = bpy.data.objects.new('Rig', ad); bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm; bpy.ops.object.mode_set(mode='EDIT')
    eb = ad.edit_bones
    for name, parent, h, t in BONES:
        for side in ((1, '_L'), (-1, '_R')) if name in SIDED else ((1, ''),):
            mv = (lambda v: v) if side[0] > 0 else mirror
            b = eb.new(name + side[1]); b.head = mv(J[h]); b.tail = mv(J[t])
            if name == 'head': b.tail = J['crown']
            b.align_roll(Vector((0, -1, 0)) if name not in ('foot', 'toe') else Vector((0, 0, 1)))
            if parent: b.parent = eb[parent + (side[1] if parent in SIDED else '')]
            b.use_connect = False
    bpy.ops.object.mode_set(mode='OBJECT')
    return arm


# ----------------------------------------------------------------------------- animation
# Poses are rotations in *armature space* (X pitch, Y side-bend/abduction, Z twist) applied about each
# bone's head, converted to local bone space. Conventions for limbs hanging down: -X swings forward.
def rot_local(pb, eul):
    R = pb.bone.matrix_local.to_3x3(); W = Euler(eul, 'XYZ').to_matrix()
    return (R.inverted() @ W @ R).to_quaternion()

BASE_POSE = {'upperarm_L': (0, 0.66, 0), 'upperarm_R': (0, -0.66, 0), 'forearm_L': (-0.15, 0, 0), 'forearm_R': (-0.15, 0, 0)}
def S(p, t=0.0): return math.sin(p + t)
def C(p, t=0.0): return math.cos(p + t)
def pos(x): return max(0.0, x)

def walk_pose(ph, amp=1.0, run=0.0, lean=0.05, limp=0.0):
    A = (0.42 + 0.25 * run) * amp; k = 0.75 + 0.85 * run
    P = {
        'thigh_L': (-S(ph) * A * (1 - limp * 0.5), 0, 0), 'thigh_R': (S(ph) * A, 0, 0),
        'shin_L': (0.06 + pos(S(ph, 1.6)) * k * amp * (1 - limp * 0.6), 0, 0), 'shin_R': (0.06 + pos(S(ph, 1.6 + math.pi)) * k * amp, 0, 0),
        'foot_L': (S(ph) * 0.22 * amp, 0, 0), 'foot_R': (-S(ph) * 0.22 * amp, 0, 0),
        'upperarm_L': (S(ph) * (0.32 + 0.4 * run) * amp, 0.66 - 0.05 * run, 0), 'upperarm_R': (-S(ph) * (0.32 + 0.4 * run) * amp, -0.66 + 0.05 * run, 0),
        'forearm_L': (-0.2 - 1.1 * run - pos(-S(ph)) * 0.25 * amp, 0, 0), 'forearm_R': (-0.2 - 1.1 * run - pos(S(ph)) * 0.25 * amp, 0, 0),
        'spine': (lean + 0.2 * run, 0, 0), 'hips': (0, limp * 0.06 * S(ph), S(ph) * 0.09 * amp), 'chest': (0, 0, -S(ph) * 0.13 * amp),
        'head': (-0.05 * run, 0, S(ph) * 0.05 * amp),
        '_loc': (0, 0, -abs(C(ph)) * (0.022 + 0.04 * run) * amp - limp * pos(S(ph)) * 0.05),
    }
    return P

def merge(*ps):
    out = {}
    for p in ps:
        for k, v in p.items():
            if k in out and k != '_loc': out[k] = tuple(a + b for a, b in zip(out[k], v))
            else: out[k] = v
    return out

def stand(t):
    br = math.sin(t * 2 * math.pi)
    return merge(BASE_POSE, {'chest': (br * 0.015, 0, 0), 'head': (0.02, 0, math.sin(t * 2 * math.pi) * 0.06), 'upperarm_L': (0, 0.02 * br, 0), 'upperarm_R': (0, -0.02 * br, 0), 'thigh_L': (0, -0.03, 0), 'thigh_R': (0, 0.03, 0)})

def crouch_base():
    return {'thigh_L': (-1.15, -0.1, 0), 'thigh_R': (-1.15, 0.1, 0), 'shin_L': (1.7, 0, 0), 'shin_R': (1.7, 0, 0), 'foot_L': (-0.55, 0, 0), 'foot_R': (-0.55, 0, 0),
            'spine': (0.4, 0, 0), 'head': (-0.3, 0, 0), 'upperarm_L': (-0.35, 0.5, 0), 'upperarm_R': (-0.35, -0.5, 0), 'forearm_L': (-0.7, 0, 0), 'forearm_R': (-0.7, 0, 0), '_loc': (0, 0, -0.38)}

def guard_up():
    return {'upperarm_L': (-1.15, 0.35, 0), 'upperarm_R': (-0.95, -0.35, 0), 'forearm_L': (-1.9, 0, 0), 'forearm_R': (-2.0, 0, 0), 'spine': (0.12, 0, 0), 'chest': (0, 0, 0.25),
            'thigh_L': (-0.28, -0.08, 0), 'shin_L': (0.35, 0, 0), 'thigh_R': (0.22, 0.08, 0), 'shin_R': (0.2, 0, 0), 'head': (0.12, 0, -0.2), '_loc': (0, 0, -0.06)}

def lie(face_up=True, z=0.13):  # whole body horizontal via hips rotation
    return {'hips': (-math.pi / 2 if face_up else math.pi / 2, 0, 0), '_loc': (0, 0.0, -0.96 + z)}

def punch(side, t, kind='jab'):
    e = math.sin(min(1, t / 0.45) * math.pi); A, O = ('_R', '_L') if side else ('_L', '_R'); sgn = -1 if side else 1
    P = merge(guard_up())
    if kind in ('jab', 'cross'):
        P['upperarm' + A] = (-1.0 - 0.6 * e, sgn * 0.2, 0); P['forearm' + A] = (-2.0 + 1.95 * e, 0, 0)
        P['chest'] = (0, 0, sgn * 0.5 * e * (1.4 if kind == 'cross' else 0.7)); P['spine'] = (0.12, 0, sgn * 0.15 * e)
    elif kind == 'hook':
        P['upperarm_R'] = (-1.35, -0.2 - 0.9 * e, 0); P['forearm_R'] = (-1.6, 0, 0.6 * e); P['chest'] = (0, 0, -0.75 * e); P['spine'] = (0.12, 0, -0.3 * e)
    elif kind == 'uppercut':
        P['upperarm_R'] = (-0.4 - 1.5 * e, -0.3, 0); P['forearm_R'] = (-1.9, 0, 0); P['spine'] = (-0.1 * e, 0, -0.2 * e); P['thigh_R'] = (-0.3 * e, 0.08, 0); P['_loc'] = (0, 0, -0.08 + 0.05 * e)
    elif kind == 'baton':
        P['upperarm_R'] = (-2.7 + 2.4 * e, -0.4, 0); P['forearm_R'] = (-0.5, 0, 0); P['chest'] = (0, 0, -0.4 * e); P['spine'] = (0.25 * e, 0, 0)
    return P

ANIMS = {  # name: (frames, loop, fn(t in [0,1)) -> pose)
    'idle': (72, True, stand),
    'walk': (30, True, lambda t: merge(BASE_POSE, walk_pose(t * 2 * math.pi))),
    'run': (20, True, lambda t: merge(BASE_POSE, walk_pose(t * 2 * math.pi, 1.0, 0.8))),
    'sprint': (16, True, lambda t: merge(BASE_POSE, walk_pose(t * 2 * math.pi, 1.15, 1.0, 0.12))),
    'injured_walk': (40, True, lambda t: merge(BASE_POSE, walk_pose(t * 2 * math.pi, 0.7, 0, 0.18, 1.0), {'upperarm_R': (-0.5, -0.3, 0), 'forearm_R': (-1.4, 0, 0.5)})),
    'crouch_idle': (60, True, lambda t: merge(crouch_base(), {'chest': (math.sin(t * 6.28) * 0.02, 0, 0)})),
    'crouch_walk': (40, True, lambda t: merge(crouch_base(), {k: tuple(x * 0.6 for x in v) for k, v in walk_pose(t * 2 * math.pi).items() if k.startswith(('thigh', 'shin', 'hips'))})),
    'fight_idle': (24, True, lambda t: merge(guard_up(), {'_loc': (0, 0, -0.06 + math.sin(t * 6.28) * 0.012), 'chest': (0, 0, 0.25 + math.sin(t * 6.28) * 0.05)})),
    'block': (16, True, lambda t: merge(guard_up(), {'upperarm_L': (-1.35, 0.15, 0), 'upperarm_R': (-1.35, -0.15, 0), 'forearm_L': (-2.2, 0, 0), 'forearm_R': (-2.2, 0, 0), 'head': (0.3, 0, 0), 'spine': (0.2, 0, 0)})),
    'jab': (10, False, lambda t: punch(False, t, 'jab')),
    'cross': (12, False, lambda t: punch(True, t, 'cross')),
    'hook': (14, False, lambda t: punch(True, t, 'hook')),
    'uppercut': (15, False, lambda t: punch(True, t, 'uppercut')),
    'baton': (15, False, lambda t: punch(True, t, 'baton')),
    'dodge': (12, False, lambda t: merge(guard_up(), {'spine': (0.5 * math.sin(t * math.pi), 0.3 * math.sin(t * math.pi), 0), 'thigh_L': (-0.8 * math.sin(t * math.pi), 0, 0), 'shin_L': (1.1 * math.sin(t * math.pi), 0, 0), 'thigh_R': (-0.5 * math.sin(t * math.pi), 0, 0), 'shin_R': (1.0 * math.sin(t * math.pi), 0, 0), '_loc': (0, 0, -0.3 * math.sin(t * math.pi))})),
    'hit': (12, False, lambda t: merge(BASE_POSE, {'spine': (-0.4 * math.sin(t * math.pi), 0, 0.2), 'head': (-0.5 * math.sin(t * math.pi), 0.3 * math.sin(t * math.pi), 0), 'upperarm_L': (0, 0.66 + 0.5 * math.sin(t * math.pi), 0), 'upperarm_R': (0, -0.66 - 0.5 * math.sin(t * math.pi), 0), 'thigh_R': (0.3 * math.sin(t * math.pi), 0, 0)})),
    'knockdown': (24, False, lambda t: merge(BASE_POSE, {k: tuple(x * min(1, t * 1.6) for x in v) if k != '_loc' else (0, 0, (-0.96 + 0.13) * min(1, t * 1.4)) for k, v in lie().items()}, {'upperarm_L': (0, 1.6 * t, 0), 'upperarm_R': (0, -1.2 * t, 0)})),
    'down': (48, True, lambda t: merge(BASE_POSE, lie(), {'upperarm_L': (0, 1.6, 0), 'upperarm_R': (0, -1.2, 0), 'head': (0, 0, 0.5), 'thigh_L': (-0.2, -0.15, 0), 'shin_L': (0.5, 0, 0), 'chest': (math.sin(t * 6.28) * 0.02, 0, 0)})),
    'getup': (30, False, lambda t: merge(BASE_POSE, {k: tuple(x * (1 - t) for x in v) if k != '_loc' else (0, 0, (-0.96 + 0.13) * (1 - t) ** 1.5) for k, v in lie().items()}, {'thigh_L': (-1.2 * math.sin(t * math.pi), 0, 0), 'shin_L': (1.6 * math.sin(t * math.pi), 0, 0), 'spine': (0.6 * math.sin(t * math.pi), 0, 0)})),
    'jump': (14, False, lambda t: merge(BASE_POSE, {'thigh_L': (-0.6 * t, 0, 0), 'shin_L': (0.9 * t, 0, 0), 'thigh_R': (-0.15, 0, 0), 'shin_R': (0.4 * t, 0, 0), 'upperarm_L': (-0.6 * t, 0.9, 0), 'upperarm_R': (-0.6 * t, -0.9, 0), 'spine': (0.1, 0, 0)})),
    'fall': (16, True, lambda t: merge(BASE_POSE, {'thigh_L': (-0.6, 0, 0), 'shin_L': (0.9, 0, 0), 'thigh_R': (-0.15 + 0.1 * math.sin(t * 6.28), 0, 0), 'shin_R': (0.5, 0, 0), 'upperarm_L': (-0.4, 1.1 + 0.1 * math.sin(t * 6.28), 0), 'upperarm_R': (-0.4, -1.1, 0)})),
    'land': (10, False, lambda t: merge(BASE_POSE, {'thigh_L': (-0.9 * math.sin(t * math.pi), 0, 0), 'thigh_R': (-0.9 * math.sin(t * math.pi), 0, 0), 'shin_L': (1.4 * math.sin(t * math.pi), 0, 0), 'shin_R': (1.4 * math.sin(t * math.pi), 0, 0), 'foot_L': (-0.5 * math.sin(t * math.pi), 0, 0), 'foot_R': (-0.5 * math.sin(t * math.pi), 0, 0), 'spine': (0.4 * math.sin(t * math.pi), 0, 0), '_loc': (0, 0, -0.32 * math.sin(t * math.pi))})),
    'vault': (18, False, lambda t: merge(BASE_POSE, {'upperarm_L': (-1.4 * math.sin(t * math.pi), 0.4, 0), 'upperarm_R': (-1.4 * math.sin(t * math.pi), -0.4, 0), 'thigh_L': (-1.3 * math.sin(t * math.pi), -0.3, 0), 'thigh_R': (-1.5 * math.sin(t * math.pi), 0.3, 0), 'shin_L': (1.5 * math.sin(t * math.pi), 0, 0), 'shin_R': (1.7 * math.sin(t * math.pi), 0, 0), 'spine': (0.35 * math.sin(t * math.pi), 0, 0)})),
    'mantle': (24, False, lambda t: merge(BASE_POSE, {'upperarm_L': (-2.6 * (1 - t) - 0.4, 0.3, 0), 'upperarm_R': (-2.6 * (1 - t) - 0.4, -0.3, 0), 'forearm_L': (-0.5 * (1 - t), 0, 0), 'forearm_R': (-0.5 * (1 - t), 0, 0), 'thigh_L': (-1.4 * math.sin(t * math.pi), 0, 0), 'shin_L': (1.6 * math.sin(t * math.pi), 0, 0), 'thigh_R': (-0.5 * math.sin(t * math.pi), 0, 0), 'shin_R': (1.0 * math.sin(t * math.pi), 0, 0), 'spine': (0.4, 0, 0)})),
    'climb': (24, True, lambda t: merge(BASE_POSE, {'upperarm_L': (-2.7 - 0.35 * math.sin(t * 6.28), 0.2, 0), 'upperarm_R': (-2.7 + 0.35 * math.sin(t * 6.28), -0.2, 0), 'forearm_L': (-0.6 - 0.4 * math.sin(t * 6.28), 0, 0), 'forearm_R': (-0.6 + 0.4 * math.sin(t * 6.28), 0, 0), 'thigh_L': (-0.9 - 0.45 * math.sin(t * 6.28), 0, 0), 'thigh_R': (-0.9 + 0.45 * math.sin(t * 6.28), 0, 0), 'shin_L': (1.3, 0, 0), 'shin_R': (1.3, 0, 0), 'head': (-0.35, 0, 0)})),
    'sit': (72, True, lambda t: merge(BASE_POSE, {'thigh_L': (-1.55, -0.08, 0), 'thigh_R': (-1.55, 0.08, 0), 'shin_L': (1.55, 0, 0), 'shin_R': (1.55, 0, 0), 'upperarm_L': (-0.45, 0.6, 0), 'upperarm_R': (-0.45, -0.6, 0), 'forearm_L': (-0.9, 0, 0), 'forearm_R': (-0.9, 0, 0), 'spine': (0.1 + math.sin(t * 6.28) * 0.015, 0, 0), '_loc': (0, 0.02, -0.47)})),
    'sit_eat': (48, True, lambda t: merge(BASE_POSE, {'thigh_L': (-1.55, -0.08, 0), 'thigh_R': (-1.55, 0.08, 0), 'shin_L': (1.55, 0, 0), 'shin_R': (1.55, 0, 0), 'upperarm_L': (-0.6, 0.6, 0), 'forearm_L': (-1.0, 0, 0), 'upperarm_R': (-0.5 - 0.5 * pos(math.sin(t * 6.28)), -0.5, 0), 'forearm_R': (-1.0 - 1.2 * pos(math.sin(t * 6.28)), 0, 0), 'spine': (0.2, 0, 0), 'head': (0.2, 0, 0), '_loc': (0, 0.02, -0.47)})),
    'sleep': (96, True, lambda t: merge(BASE_POSE, lie(True, 0.14), {'upperarm_L': (0, 0.4, 0), 'upperarm_R': (0, -0.4, 0), 'head': (0, 0, 0.5), 'thigh_L': (-0.25, 0, 0), 'shin_L': (0.5, 0, 0), 'chest': (math.sin(t * 6.28) * 0.03, 0, 0)})),
    'lean': (72, True, lambda t: merge(BASE_POSE, {'upperarm_L': (-0.5, 0.35, 0), 'upperarm_R': (-0.5, -0.35, 0), 'forearm_L': (-1.8, 0, -0.5), 'forearm_R': (-1.8, 0, 0.5), 'thigh_R': (-0.15, 0.05, 0), 'shin_R': (0.35, 0, 0), 'spine': (-0.07, 0, 0), 'head': (0, 0, math.sin(t * 6.28) * 0.1)})),
    'guard_idle': (72, True, lambda t: merge(BASE_POSE, {'upperarm_L': (0.05, 0.42, 0), 'upperarm_R': (0.05, -0.42, 0), 'forearm_L': (-1.05, 0, 0.8), 'forearm_R': (-1.05, 0, -0.8), 'thigh_L': (0, -0.07, 0), 'thigh_R': (0, 0.07, 0), 'head': (0, 0, math.sin(t * 6.28) * 0.25), 'chest': (-0.04, 0, 0)})),
    'talk': (48, True, lambda t: merge(stand(t), {'upperarm_R': (-0.4 - 0.2 * math.sin(t * 12.56), -0.55, 0), 'forearm_R': (-1.0 - 0.3 * math.sin(t * 6.28), 0, 0.3), 'upperarm_L': (-0.2 * pos(math.sin(t * 6.28 + 2)), 0.6, 0), 'forearm_L': (-0.6, 0, 0)})),
    'interact': (16, False, lambda t: merge(BASE_POSE, {'upperarm_R': (-1.3 * math.sin(t * math.pi), -0.4, 0), 'forearm_R': (-0.6 * math.sin(t * math.pi), 0, 0), 'spine': (0.25 * math.sin(t * math.pi), 0, 0), 'head': (0.3 * math.sin(t * math.pi), 0, 0)})),
    'pickup': (20, False, lambda t: merge(BASE_POSE, {'spine': (0.8 * math.sin(t * math.pi), 0, 0), 'upperarm_R': (-0.9 * math.sin(t * math.pi), -0.5, 0), 'thigh_L': (-0.7 * math.sin(t * math.pi), 0, 0), 'thigh_R': (-0.7 * math.sin(t * math.pi), 0, 0), 'shin_L': (1.1 * math.sin(t * math.pi), 0, 0), 'shin_R': (1.1 * math.sin(t * math.pi), 0, 0), '_loc': (0, 0, -0.25 * math.sin(t * math.pi))})),
    'pushup': (36, True, lambda t: merge(BASE_POSE, {'hips': (math.pi / 2 - 0.22 - 0.1 * pos(math.sin(t * 6.28)), 0, 0), '_loc': (0, 0, -0.96 + 0.22 + 0.15 * pos(math.sin(t * 6.28)))}, {'upperarm_L': (-1.5, 0.45, 0), 'upperarm_R': (-1.5, -0.45, 0), 'forearm_L': (-0.9 * (1 - pos(math.sin(t * 6.28))), 0, 0), 'forearm_R': (-0.9 * (1 - pos(math.sin(t * 6.28))), 0, 0), 'head': (-0.4, 0, 0)})),
    'bench': (48, True, lambda t: merge(BASE_POSE, lie(True, 0.6), {'upperarm_L': (-1.57, 0.4, 0), 'upperarm_R': (-1.57, -0.4, 0), 'forearm_L': (-1.4 * (1 - pos(math.sin(t * 6.28))), 0, 0), 'forearm_R': (-1.4 * (1 - pos(math.sin(t * 6.28))), 0, 0), 'thigh_L': (-1.3, -0.2, 0), 'thigh_R': (-1.3, 0.2, 0), 'shin_L': (1.5, 0, 0), 'shin_R': (1.5, 0, 0)})),
    'bag': (24, True, lambda t: punch(t >= 0.5, (t * 2) % 1, 'jab' if t < 0.5 else 'cross')),
    'work': (36, True, lambda t: merge(BASE_POSE, {'upperarm_L': (-0.8, 0.5, 0), 'upperarm_R': (-0.8 - 0.15 * math.sin(t * 6.28), -0.5, 0), 'forearm_L': (-0.8, 0, 0), 'forearm_R': (-0.9 - 0.35 * math.sin(t * 6.28), 0, 0), 'spine': (0.32, 0, 0), 'head': (0.35, 0, 0)})),
    'shower': (24, True, lambda t: merge(BASE_POSE, {'upperarm_L': (-2.4, 0.6, 0), 'upperarm_R': (-2.4, -0.6, 0), 'forearm_L': (-1.5 - 0.3 * math.sin(t * 6.28), 0, 0), 'forearm_R': (-1.5 - 0.3 * math.sin(t * 6.28 + 1), 0, 0), 'head': (0.35, 0, 0)})),
    'surrender': (24, True, lambda t: merge(BASE_POSE, {'upperarm_L': (-0.2, -0.9, 0), 'upperarm_R': (-0.2, 0.9, 0), 'forearm_L': (0, -1.2, 0), 'forearm_R': (0, 1.2, 0), 'head': (0.3, 0, 0)})),
    'cuffed': (24, True, lambda t: merge(BASE_POSE, {'upperarm_L': (0.45, 0.45, 0), 'upperarm_R': (0.45, -0.45, 0), 'forearm_L': (-0.3, 0, -0.6), 'forearm_R': (-0.3, 0, 0.6), 'head': (0.35, 0, 0), 'spine': (0.1, 0, 0)})),
    'radio': (48, True, lambda t: merge(BASE_POSE, {'upperarm_R': (-0.7, 0.15, 0), 'forearm_R': (-2.2, 0, 0.6), 'head': (0.1, 0, -0.35)})),
    'wave': (24, False, lambda t: merge(BASE_POSE, {'upperarm_R': (0, -2.4 * math.sin(t * math.pi), 0), 'forearm_R': (-0.5 + 0.4 * math.sin(t * 20), 0, 0)})),
}


def build_actions(arm):
    bpy.context.view_layer.objects.active = arm; bpy.ops.object.mode_set(mode='POSE')
    pbs = arm.pose.bones
    for pb in pbs: pb.rotation_mode = 'QUATERNION'
    arm.animation_data_create()
    for name, (frames, loop, fn) in ANIMS.items():
        act = bpy.data.actions.new(name); act.use_fake_user = True; arm.animation_data.action = act
        step = 2 if frames > 30 else 1
        keys = list(range(0, frames + 1, step)) if not loop else list(range(0, frames + 1, step))
        if keys[-1] != frames: keys.append(frames)
        for f in keys:
            t = (f / frames) % 1.0 if loop else f / frames
            pose = fn(t)
            for pb in pbs:
                e = pose.get(pb.name, (0, 0, 0)); pb.rotation_quaternion = rot_local(pb, e)
                pb.keyframe_insert('rotation_quaternion', frame=f + 1)
            hip = pbs['hips']; loc = Vector(pose.get('_loc', (0, 0, 0)))
            hip.location = hip.bone.matrix_local.to_3x3().inverted() @ loc; hip.keyframe_insert('location', frame=f + 1)
        tr = arm.animation_data.nla_tracks.new(); tr.name = name; tr.strips.new(name, 1, act); tr.mute = True
    arm.animation_data.action = None
    bpy.ops.object.mode_set(mode='OBJECT')


# ----------------------------------------------------------------------------- weights
def rigid(o, group):
    vg = o.vertex_groups.new(name=group); vg.add(range(len(o.data.vertices)), 1.0, 'REPLACE')

def copy_weights(src, dst):
    kd = kdtree.KDTree(len(src.data.vertices))
    for v in src.data.vertices: kd.insert(v.co, v.index)
    kd.balance()
    groups = {g.index: g.name for g in src.vertex_groups}
    for g in src.vertex_groups: dst.vertex_groups.new(name=g.name)
    for v in dst.data.vertices:
        co, idx, _ = kd.find(v.co)
        for g in src.data.vertices[idx].groups:
            if g.weight > 0.001: dst.vertex_groups[groups[g.group]].add([v.index], g.weight, 'REPLACE')

def parent_to(o, arm):
    o.parent = arm; m = o.modifiers.new('arm', 'ARMATURE'); m.object = arm


# ----------------------------------------------------------------------------- build one
def build(name):
    reset(); p = P(name); o = p['o']; J = joints(p); s = p['height'] / 1.8
    M = {'skin': mat('Skin', p['skin'], 0.5), 'hair': mat('Hair', p['hair_color'], 0.65), 'mouth': mat('Mouth', (0.05, 0.015, 0.015), 0.6),
         'top': mat('Top', o['top'], 0.9), 'bottom': mat('Bottom', o['bottom'], 0.9), 'shoes': mat('Shoes', o['shoes'], 0.6),
         'black': mat('Leather', (0.012, 0.012, 0.012), 0.45), 'metal': mat('Metal', (0.75, 0.62, 0.3), 0.3, 1.0), 'tie': mat('Tie', (0.25, 0.03, 0.03), 0.6), 'white': mat('Stencil', (0.85, 0.85, 0.82), 0.9)}
    body = build_body(p, J); body.data.materials.append(M['skin'])
    hc = Vector((0, -0.012 * s, J['head'].z + 0.085 * s))
    head, _ = build_head(p, hc); head.data.materials.append(M['skin'])
    parts = face_parts(p, hc, M)
    if p['hair'] != 'bald': parts.append(shell(p, hc, 'Hair', hair_fn(p['hair']), 0.0, M['hair']))
    if p['hair'] == 'bun':
        bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=12, radius=0.045 * s)
        bmesh.ops.translate(bm, verts=bm.verts, vec=hc + Vector((0, 0.1 * s, 0.04 * s))); parts.append(obj_from_bm('Bun', bm, [M['hair']]))
    if p['hair'] == 'dreads':
        for i in range(18):
            a = math.pi * 0.3 + i / 18 * math.pi * 1.4
            bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.007, radius2=0.009, depth=0.18 + (i % 3) * 0.04)
            bmesh.ops.translate(bm, verts=bm.verts, vec=hc + Vector((math.cos(a) * 0.075 * s, math.sin(a) * 0.075 * s, -0.06 * s)))
            parts.append(obj_from_bm('Dread', bm, [M['hair']]))
    if p['beard'] in ('full', 'goatee', 'mustache'): parts.append(shell(p, hc, 'Beard', beard_fn(p['beard']), 0.0, M['hair']))
    if p['beard'] == 'stubble':
        parts.append(shell(p, hc, 'Stubble', lambda d: 1.004 if (d.y < -0.1 and d.z > -0.3 and not (d.z > 0.55 and -0.52 < d.y < -0.28 and abs(d.x) < 0.22)) else None, 0.0, mat('StubbleMat', tuple(c * 0.7 for c in p['skin']), 0.9)))
    if p['cap']:
        bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=12, radius=0.1 * s)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < -0.001], context='VERTS')
        bmesh.ops.scale(bm, vec=(0.98 * p['face']['width'], 1.05, 0.78), verts=bm.verts); bmesh.ops.translate(bm, verts=bm.verts, vec=hc + Vector((0, 0.005, 0.035 * s)))
        parts.append(obj_from_bm('Cap', bm, [M['top']]))
        bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=0.08 * s, radius2=0.08 * s, depth=0.008)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y > 0.01], context='VERTS')
        bmesh.ops.translate(bm, verts=bm.verts, vec=hc + Vector((0, -0.06 * s, 0.035 * s))); parts.append(obj_from_bm('Brim', bm, [M['top']]))
    clothes = build_clothes(p, body, J, M)
    # skin tattoo tint: separate material on forearm faces
    if p['tattoo']:
        tm = mat('Tattoo', tuple(c * 0.55 + q for c, q in zip(p['skin'], (0.0, 0.01, 0.02))), 0.5); body.data.materials.append(tm)
        for poly in body.data.polygons:
            c = poly.center
            if c.x > J['el'].x - 0.04 * s and c.x < J['wr'].x and c.z > J['wr'].z: poly.material_index = 1
    arm = build_armature(J)
    # weights: body auto, clothes copied from body, head-attached parts rigid
    bpy.ops.object.select_all(action='DESELECT'); body.select_set(True); arm.select_set(True); bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type='ARMATURE_AUTO')
    for c in clothes:
        if c.name.startswith(('Clothes', 'Shoes', 'Coat', 'Belt', 'Holster', 'Baton', 'Badge', 'Tie', 'Patch', 'Radio')): copy_weights(body, c)
        parent_to(c, arm)
    for o2 in [head] + parts: rigid(o2, 'head'); parent_to(o2, arm)
    build_actions(arm)
    # tidy names for engine-side material overrides
    for ob in bpy.data.objects:
        if ob.type == 'MESH': ob.data.name = ob.name
    return arm, p


def export(name):
    path = os.path.join(OUT, f'{name}.glb')
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', export_animations=True, export_animation_mode='NLA_TRACKS', export_morph=True, export_morph_normal=False,
                              export_skins=True, export_apply=True, export_yup=True, export_force_sampling=True, export_optimize_animation_size=True, export_def_bones=False)
    print('EXPORTED', path, os.path.getsize(path) // 1024, 'KB', flush=True)


def preview(name, pngdir, action='idle', frame=1, tag='front', cam=(0, -3.4, 1.15), look=(0, 0, 1.0), lens=50, size=(512, 768)):
    os.makedirs(pngdir, exist_ok=True); scn = bpy.context.scene
    arm = bpy.data.objects['Rig']; arm.animation_data.action = bpy.data.actions[action]; scn.frame_set(frame)
    if 'PrevCam' not in bpy.data.objects:
        c = bpy.data.objects.new('PrevCam', bpy.data.cameras.new('PrevCam')); scn.collection.objects.link(c); scn.camera = c
        for nm, loc, e in (('Key', (2.5, -3, 3.5), 450), ('Fill', (-3, -2, 1.5), 120), ('Rim', (0.5, 3, 2.5), 400)):
            L = bpy.data.objects.new(nm, bpy.data.lights.new(nm, 'AREA')); L.data.energy = e; L.data.size = 2; L.location = loc
            L.rotation_euler = (Vector(look) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); scn.collection.objects.link(L)
        w = bpy.data.worlds.new('w'); w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (0.06, 0.065, 0.07, 1); scn.world = w
    c = bpy.data.objects['PrevCam']; c.location = cam; c.data.lens = lens
    c.rotation_euler = (Vector(look) - Vector(cam)).to_track_quat('-Z', 'Y').to_euler()
    scn.view_settings.view_transform = 'Standard'; scn.render.engine = 'CYCLES'; scn.cycles.samples = 24; scn.cycles.use_denoising = True
    scn.render.resolution_x, scn.render.resolution_y = size; scn.render.filepath = os.path.join(pngdir, f'{name}_{tag}.png')
    bpy.ops.render.render(write_still=True)


for name in CAST:
    if ONLY and name not in ONLY: continue
    build(name); export(name)
    if PREVIEW:
        preview(name, PREVIEW)
        preview(name, PREVIEW, tag='face', cam=(0.25, -0.75, 1.75 * P(name)['height'] / 1.8), look=(0, 0, 1.72 * P(name)['height'] / 1.8), lens=60, size=(512, 512))
        preview(name, PREVIEW, 'walk', 8, 'walk', cam=(-3.2, -1.6, 1.1))
print('DONE')
