# DEADLOCK: THE ESCAPE — realistic character generator (MakeHuman / MPFB, CC0 assets).
# Builds anatomically modelled, rigged humans with per-character faces, skin, eyes, brows, lashes, teeth,
# hair, facial hair, clothing and facial shape keys, and exports one GLB per character (no animations:
# all characters share the 'game_engine' skeleton and use the common mocap library from mocap.py).
#   blender -b -P tools/blender/mh_characters.py -- <out_dir> [name,name] [--preview <png_dir>] [--lod]
import bpy, bmesh, json, sys, os, math, random, re
import numpy as np
from mathutils import Vector

argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
OUT = argv[0] if argv else 'game/assets/models/characters'
ONLY = argv[1].split(',') if len(argv) > 1 and not argv[1].startswith('--') else None
PREVIEW = argv[argv.index('--preview') + 1] if '--preview' in argv else None
os.makedirs(OUT, exist_ok=True)

from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.targetservice import TargetService
from bl_ext.user_default.mpfb.services.faceservice import FaceService
from bl_ext.user_default.mpfb.services.exportservice import ExportService
from bl_ext.user_default.mpfb.services.locationservice import LocationService

DATA = LocationService.get_user_data() if hasattr(LocationService, 'get_user_data') else os.path.join(bpy.utils.extension_path_user('bl_ext.user_default.mpfb'), 'data')
MPFB = os.path.dirname(os.path.dirname(os.path.abspath(__import__('bl_ext.user_default.mpfb', fromlist=['x']).__file__))) if False else os.path.join(os.path.dirname(__import__('bl_ext.user_default.mpfb', fromlist=['x']).__file__), 'data')
TGT = os.path.join(MPFB, 'targets')
A = lambda *p: os.path.join(DATA, *p)

# ----------------------------------------------------------------------------- cast
# race weights: (african, asian, caucasian). face: list of (target relative path, weight). colours are sRGB.
ORANGE, GREY, NAVY, BLACK = (0.8, 0.33, 0.08), (0.52, 0.53, 0.52), (0.13, 0.17, 0.27), (0.07, 0.07, 0.075)
OUTFITS = {
    'inmate': dict(clothes='male_casualsuit06', top=ORANGE, bottom=ORANGE, shoes='shoes05'),
    'inmate_grey': dict(clothes='male_casualsuit06', top=GREY, bottom=GREY, shoes='shoes05'),
    'inmate_tee': dict(clothes='male_casualsuit06', top=(0.82, 0.81, 0.78), bottom=ORANGE, shoes='shoes05'),
    'guard': dict(clothes='male_casualsuit01', top=NAVY, bottom=BLACK, shoes='shoes03', belt=True),
    'guard_f': dict(clothes='female_casualsuit01', top=NAVY, bottom=BLACK, shoes='shoes03', belt=True),
    'captain': dict(clothes='male_casualsuit01', top=(0.86, 0.85, 0.80), bottom=BLACK, shoes='shoes03', belt=True),
    'doctor': dict(clothes='female_elegantsuit01', top=(0.9, 0.9, 0.88), bottom=(0.25, 0.32, 0.42), shoes='shoes04'),
    'suit': dict(clothes='male_elegantsuit01', top=None, bottom=None, shoes='shoes04'),
}
def R(af, asn, ca): return {'african': af, 'asian': asn, 'caucasian': ca}
CAST = {
    'malik': dict(macro=dict(gender=1.0, age=0.52, muscle=0.72, weight=0.55, height=0.62, proportions=0.75, race=R(1, 0, 0)), skin='middleage_african_male', tone=0.92,
                  eyes='brown', brows='eyebrow011', hair=None, scalp='fade', hair_tint=(0.02, 0.016, 0.014), beard='full', outfit='inmate',
                  face=[('head/head-square', .35), ('chin/chin-width-incr', .3), ('chin/chin-prominent-incr', .25), ('nose/nose-flaring-incr', .35), ('nose/nose-width2-incr', .25),
                        ('mouth/mouth-lowerlip-volume-incr', .3), ('cheek/l-cheek-bones-incr', .25), ('cheek/r-cheek-bones-incr', .22), ('neck/neck-scale-horiz-incr', .35),
                        ('torso/torso-vshape-incr', .35), ('torso/torso-muscle-pectoral-incr', .3), ('eyebrows/eyebrows-trans-down', .2), ('asym/asym-jaw-1-l', .25), ('asym/asym-eye-2-r', .2), ('asym/asym-mouth-1-l', .2)]),
    'tomas': dict(macro=dict(gender=1.0, age=0.38, muscle=0.45, weight=0.42, height=0.42, race=R(0.1, 0.15, 0.75)), skin='young_caucasian_male', tone=0.82, eyes='brown', brows='eyebrow002', hair='short04',
                  hair_tint=(0.06, 0.045, 0.035), beard='stubble', outfit='inmate', face=[('nose/nose-hump-incr', .3), ('head/head-oval', .4), ('asym/asym-nose-1-r', .3)]),
    'ray': dict(macro=dict(gender=1.0, age=0.95, muscle=0.35, weight=0.5, height=0.48, race=R(1, 0, 0)), skin='old_african_male' , tone=0.9, eyes='brownlight', brows='eyebrow005', hair='short02',
                hair_tint=(0.62, 0.6, 0.57), beard='full_grey', outfit='inmate', glasses=True, face=[('head/head-age-incr', .6), ('nose/nose-width2-incr', .3), ('asym/asym-eye-3-l', .3)]),
    'lou': dict(macro=dict(gender=1.0, age=0.62, muscle=0.55, weight=0.9, height=0.7, race=R(0, 0, 1)), skin='middleage_caucasian_male', tone=1.0, eyes='blue', brows='eyebrow007', hair=None,
                beard='goatee', beard_tint=(0.25, 0.17, 0.1), outfit='inmate_tee', face=[('neck/neck-double-incr', .5), ('head/head-fat-incr', .5), ('nose/nose-volume-incr', .3)]),
    'kane': dict(macro=dict(gender=1.0, age=0.45, muscle=1.0, weight=0.65, height=0.82, proportions=0.8, race=R(1, 0, 0)), skin='young_african_male', tone=0.7, eyes='brown', brows='eyebrow012', hair=None,
                 beard='goatee', outfit='inmate', face=[('head/head-square', .5), ('forehead/forehead-nubian-incr', .3), ('chin/chin-prominent-incr', .4), ('asym/asym-brown-1-l', .4)]),
    'bruno': dict(macro=dict(gender=1.0, age=0.5, muscle=0.85, weight=0.8, height=0.85, race=R(0, 0, 1)), skin='middleage_caucasian_male', tone=0.95, eyes='grey', brows='eyebrow004', hair='short04',
                  hair_tint=(0.35, 0.24, 0.12), beard='full', beard_tint=(0.3, 0.2, 0.1), outfit='inmate', face=[('head/head-rectangular', .5), ('neck/neck-scale-horiz-incr', .6)]),
    'curtis': dict(macro=dict(gender=1.0, age=0.48, muscle=0.25, weight=0.22, height=0.5, race=R(0.3, 0, 0.7)), skin='young_caucasian_male2', tone=0.75, eyes='brownlight', brows='eyebrow003', hair='short03',
                   hair_tint=(0.18, 0.12, 0.07), beard='stubble', outfit='inmate', face=[('cheek/l-cheek-volume-decr', .6), ('cheek/r-cheek-volume-decr', .6), ('l-eye-bag-incr', .0), ('asym/asym-nose-2-l', .4)]),
    'amos': dict(macro=dict(gender=1.0, age=0.6, muscle=0.5, weight=0.55, height=0.55, race=R(1, 0, 0)), skin='middleage_african_male', tone=0.95, eyes='brown', brows='eyebrow009', hair='afro01',
                 hair_tint=(0.08, 0.07, 0.06), beard='full', outfit='inmate', face=[('nose/nose-width3-incr', .3), ('mouth/mouth-upperlip-volume-incr', .3)]),
    'roach': dict(macro=dict(gender=1.0, age=0.4, muscle=0.4, weight=0.35, height=0.35, race=R(0, 0.2, 0.8)), skin='young_caucasian_male', tone=0.7, eyes='green', brows='eyebrow006', hair='short01',
                  hair_tint=(0.05, 0.04, 0.03), beard='mustache', outfit='inmate', face=[('nose/nose-point-up', .4), ('ears/l-ear-scale-incr', .4), ('ears/r-ear-scale-incr', .4)]),
    'voss': dict(macro=dict(gender=1.0, age=0.6, muscle=0.6, weight=0.62, height=0.85, race=R(0, 0, 1)), skin='middleage_caucasian_male', tone=1.0, eyes='blue', brows='eyebrow008', hair='short03',
                 hair_tint=(0.32, 0.24, 0.16), beard=None, outfit='captain', face=[('chin/chin-prominent-incr', .5), ('nose/nose-hump-incr', .4), ('head/head-rectangular', .4), ('eyebrows/eyebrows-angle-down', .5)]),
    'briggs': dict(macro=dict(gender=1.0, age=0.45, muscle=0.9, weight=0.75, height=0.95, race=R(0, 0, 1)), skin='young_caucasian_male2', tone=1.0, eyes='blue', brows='eyebrow004', hair='short04',
                   hair_tint=(0.4, 0.28, 0.15), beard='stubble', outfit='guard', face=[('head/head-square', .6), ('neck/neck-scale-horiz-incr', .6)]),
    'reyes': dict(macro=dict(gender=0.0, age=0.42, muscle=0.55, weight=0.45, height=0.5, race=R(0.1, 0.1, 0.8)), skin='middleage_caucasian_female', tone=0.78, eyes='brown', brows='eyebrow001', hair='ponytail01',
                  hair_tint=(0.05, 0.035, 0.03), beard=None, outfit='guard_f', face=[('nose/nose-scale-horiz-decr', .2)]),
    'doyle': dict(macro=dict(gender=1.0, age=0.7, muscle=0.35, weight=0.85, height=0.5, race=R(0, 0, 1)), skin='old_caucasian_male', tone=1.0, eyes='bluegreen', brows='eyebrow007', hair='short01',
                  hair_tint=(0.45, 0.3, 0.18), beard='mustache', beard_tint=(0.4, 0.28, 0.16), outfit='guard', face=[('head/head-fat-incr', .6), ('neck/neck-double-incr', .6), ('nose/nose-volume-incr', .4)]),
    'okafor': dict(macro=dict(gender=0.0, age=0.5, muscle=0.45, weight=0.5, height=0.55, race=R(1, 0, 0)), skin='young_african_female', tone=0.85, eyes='brown', brows='eyebrow001', hair='bob01',
                   hair_tint=(0.04, 0.035, 0.03), beard=None, outfit='doctor', glasses=True, face=[]),
    'crane': dict(macro=dict(gender=1.0, age=0.85, muscle=0.35, weight=0.55, height=0.55, race=R(0, 0, 1)), skin='old_caucasian_male', tone=1.0, eyes='grey', brows='eyebrow005', hair='short03',
                  hair_tint=(0.7, 0.69, 0.66), beard=None, outfit='suit', glasses=True, face=[('head/head-oval', .4), ('nose/nose-scale-vert-incr', .3)]),
}
# generic population (distinct people, not recolours)
GEN = [('inmate_a', 1, 0.4, 0.75, 'afro01', 'goatee', 'inmate'), ('inmate_b', 3, 0.55, 0.6, 'short04', 'full', 'inmate_tee'), ('inmate_c', 1, 0.3, 0.45, 'short02', None, 'inmate'),
       ('inmate_d', 3, 0.45, 0.5, 'short01', 'mustache', 'inmate_grey'), ('inmate_e', 3, 0.5, 0.85, None, 'stubble', 'inmate'), ('inmate_f', 1, 0.35, 0.5, 'short02', 'stubble', 'inmate_grey'),
       ('inmate_g', 2, 0.5, 0.65, 'short04', 'goatee', 'inmate'), ('inmate_h', 1, 0.8, 0.5, 'short02', 'full_grey', 'inmate'), ('guard_a', 2, 0.4, 0.55, 'short01', None, 'guard'),
       ('guard_b', 1, 0.5, 0.7, 'short02', 'goatee', 'guard'), ('guard_c', 3, 0.55, 0.5, 'short03', 'stubble', 'guard'), ('guard_d', 1, 0.45, 0.85, None, None, 'guard')]
SKINS = {1: ['young_african_male', 'middleage_african_male'], 2: ['young_asian_male', 'old_asian_male'], 3: ['young_caucasian_male', 'middleage_caucasian_male', 'young_caucasian_male2']}
rng = random.Random(11)
for name, race, age, muscle, hair, beard, outfit in GEN:
    r = R(0.9, 0.0, 0.1) if race == 1 else (R(0, 0.85, 0.15) if race == 2 else R(0.05, 0, 0.95))
    face = [(f'asym/asym-{rng.choice(["jaw-1", "eye-2", "nose-1", "mouth-1", "cheek-1", "ear-2"])}-{rng.choice("lr")}', rng.uniform(0.2, 0.5)) for _ in range(3)]
    face += [(rng.choice(['head/head-square', 'head/head-oval', 'head/head-round', 'head/head-rectangular', 'head/head-diamond']), rng.uniform(0.2, 0.6)),
             (rng.choice(['nose/nose-hump-incr', 'nose/nose-flaring-incr', 'nose/nose-point-up', 'nose/nose-scale-vert-incr', 'nose/nose-width2-incr']), rng.uniform(0.2, 0.5))]
    CAST[name] = dict(macro=dict(gender=1.0, age=age, muscle=muscle, weight=rng.uniform(0.35, 0.8), height=rng.uniform(0.35, 0.8), race=r), skin=rng.choice(SKINS[race]), tone=rng.uniform(0.75, 1.0),
                      eyes=rng.choice(['brown', 'brownlight', 'blue', 'grey', 'green']) if race != 1 else 'brown', brows=f'eyebrow{rng.randint(1, 12):03d}', hair=hair,
                      hair_tint=(0.06, 0.05, 0.04) if race != 3 else rng.choice([(0.06, 0.05, 0.04), (0.3, 0.2, 0.1), (0.45, 0.33, 0.2)]), beard=beard, outfit=outfit, face=face)
# selectable multiplayer prisoner appearances
for i, (race, hair, beard) in enumerate([(1, 'short04', 'stubble'), (3, 'short03', 'full'), (2, 'short01', None), (1, 'afro01', 'goatee')]):
    r = [R(1, 0, 0), R(0, 0, 1), R(0, 1, 0), R(0.8, 0, 0.2)][[1, 3, 2, 1].index(race) if False else i]
    CAST[f'player_{i + 1}'] = dict(macro=dict(gender=1.0, age=0.4 + i * 0.07, muscle=0.6, weight=0.5, height=0.5 + i * 0.05, race=r), skin=SKINS[race][i % len(SKINS[race])], tone=0.9,
                                   eyes='brown', brows=f'eyebrow0{10 - i:02d}'[-3:].rjust(3, '0') if False else f'eyebrow{(i * 3) % 12 + 1:03d}', hair=hair, hair_tint=(0.06, 0.05, 0.04),
                                   beard=beard, outfit='inmate', face=[('asym/asym-jaw-2-l', 0.3), ('head/head-square', 0.2 * i)])


# ----------------------------------------------------------------------------- helpers
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _tint_cache.clear()   # cached images belong to the previous scene

def target(basemesh, rel, w):
    p = os.path.join(TGT, rel + '.target.gz')
    if os.path.exists(p) and w > 0: TargetService.load_target(basemesh, p, weight=w)

def srgb_to_lin(c): return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)

def find_mhclo(kind, name):
    d = A(kind, name)
    for f in os.listdir(d):
        if f.endswith('.mhclo'): return os.path.join(d, f)
    raise FileNotFoundError(d)

def images_of(mat):
    out = {}
    if not mat or not mat.use_nodes: return out
    for n in mat.node_tree.nodes:
        if n.type == 'TEX_IMAGE' and n.image:
            nm = n.image.name.lower(); fp = (n.image.filepath or '').lower()
            key = 'normal' if 'normal' in nm or 'normal' in fp else ('ao' if '_ao' in nm or '_ao' in fp else ('rough' if 'rough' in nm or 'spec' in nm else 'diffuse'))
            out.setdefault(key, n.image)
    return out

def pbr(name, diffuse=None, normal=None, tint=None, rough=0.7, rough_img=None, alpha=False, desaturate=False, metal=0.0, normal_strength=1.0, normalise=True, flatten=False):
    """Clean Principled material that exports to glTF/Godot unchanged. tint is sRGB."""
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes['Principled BSDF']
    b.inputs['Roughness'].default_value = rough; b.inputs['Metallic'].default_value = metal
    if diffuse is not None:
        tx = nt.nodes.new('ShaderNodeTexImage'); tx.image = diffuse
        col = tx.outputs['Color']
        if desaturate or tint:
            img = _tinted_copy(diffuse, tint, desaturate, 'flatten' if flatten else None, normalise=normalise, keep_alpha=alpha); tx.image = img
        nt.links.new(col, b.inputs['Base Color'])
        if alpha: nt.links.new(tx.outputs['Alpha'], b.inputs['Alpha']); m.blend_method = 'CLIP'; m.alpha_threshold = 0.4
    elif tint:
        b.inputs['Base Color'].default_value = (*srgb_to_lin(tint), 1)
    if normal is not None:
        normal.colorspace_settings.name = 'Non-Color'
        tn = nt.nodes.new('ShaderNodeTexImage'); tn.image = normal; nm = nt.nodes.new('ShaderNodeNormalMap'); nm.inputs['Strength'].default_value = normal_strength
        nt.links.new(tn.outputs['Color'], nm.inputs['Color']); nt.links.new(nm.outputs['Normal'], b.inputs['Normal'])
    if rough_img is not None:
        rough_img.colorspace_settings.name = 'Non-Color'
        tr = nt.nodes.new('ShaderNodeTexImage'); tr.image = rough_img; nt.links.new(tr.outputs['Color'], b.inputs['Roughness'])
    return m

_tint_cache = {}
def _tinted_copy(img, tint, desat, extra=None, maxsize=2048, normalise=True, keep_alpha=True):
    """Bake colour edits into a new image (textures carry the dye, so the glTF stays a plain PBR material)."""
    key = (img.name, tint, desat, extra, normalise, keep_alpha)
    if key in _tint_cache: return _tint_cache[key]
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    rgb = px[..., :3]
    if desat:
        lum = rgb @ np.array([0.2126, 0.7152, 0.0722], np.float32)
        if normalise: lum = lum / max(1e-3, float(np.percentile(lum, 90)))   # normalise so the dye defines the colour
        if extra == 'flatten': lum = np.maximum(lum, float(np.percentile(lum, 50)) * 0.85); extra = None   # erase printed logos, keep folds
        else: lum = lum * 2.2
        rgb = np.repeat(lum[..., None], 3, axis=2)
    if tint: rgb = rgb * np.array(srgb_to_lin(tint) if False else tint, np.float32)
    if extra is not None: rgb = extra(rgb)
    px[..., :3] = np.clip(rgb, 0, 1)
    if not keep_alpha: px[..., 3] = 1.0
    out = bpy.data.images.new(img.name + '_dyed', w, h, alpha=True); out.pixels = px.ravel().tolist(); out.pack()
    if w > maxsize: out.scale(maxsize, maxsize * h // w)
    _tint_cache[key] = out
    return out

def position_map(obj, size):
    """UV-space map of world positions (HxWx3) + coverage, from the evaluated, deformed mesh."""
    dg = bpy.context.evaluated_depsgraph_get(); ev = obj.evaluated_get(dg); me = ev.data; me.calc_loop_triangles()
    uv = me.uv_layers.active.data; mw = ev.matrix_world
    P = np.zeros((size, size, 3), np.float32); cov = np.zeros((size, size), bool)
    vco = [mw @ v.co for v in me.vertices]
    for tri in me.loop_triangles:
        p = np.array([[uv[li].uv.x * size, uv[li].uv.y * size] for li in tri.loops], np.float32)
        w = np.array([tuple(vco[vi]) for vi in tri.vertices], np.float32)
        x0, y0 = np.floor(p.min(0)).astype(int); x1, y1 = np.ceil(p.max(0)).astype(int)
        x0, y0 = max(x0, 0), max(y0, 0); x1, y1 = min(x1, size - 1), min(y1, size - 1)
        if x1 < x0 or y1 < y0: continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        (ax, ay), (bx, by), (cx, cy) = p
        d = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(d) < 1e-9: continue
        l1 = ((by - cy) * (gx - cx) + (cx - bx) * (gy - cy)) / d; l2 = ((cy - ay) * (gx - cx) + (ax - cx) * (gy - cy)) / d; l3 = 1 - l1 - l2
        inside = (l1 >= -0.01) & (l2 >= -0.01) & (l3 >= -0.01)
        pos = l1[..., None] * w[0] + l2[..., None] * w[1] + l3[..., None] * w[2]
        sub = P[y0:y1 + 1, x0:x1 + 1]; sub[inside] = pos[inside]; cov[y0:y1 + 1, x0:x1 + 1] |= inside
    return P, cov

def sstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1); return t * t * (3 - 2 * t)

def face_landmarks(bm, top):
    """Chin height and head depth offset from the midline profile, so hair fields fit every head size and posture."""
    gi = bm.vertex_groups['body'].index
    mid = [bm.matrix_world @ v.co for v in bm.data.vertices if abs(v.co.x) < 0.006 and any(g.group == gi for g in v.groups)]
    def front(z): sl = [p.y for p in mid if abs(p.z - z) < 0.005]; return min(sl) if sl else 1.0
    nose = min(front(top - k / 100) for k in range(10, 21))
    chin = top - 0.232
    for k in range(15, 33):
        if front(top - k / 100) < nose + 0.045: chin = top - k / 100 - 0.005
        else: break
    return {'chin': chin, 'yoff': nose + 0.105}

def hair_fields(P, cov, top, beard, scalp, L=None):
    """Facial-hair and short-scalp-hair density from 3D landmarks (metres; character faces -Y, y relative to the ear plane)."""
    L = L or {'chin': top - 0.232, 'yoff': 0.0}
    x, y, z = P[..., 0], P[..., 1] - L['yoff'], P[..., 2]; ax = np.abs(x)
    chin = L['chin']; face = cov & (z > chin - 0.07)
    lips = sstep(1.0, 0.75, np.sqrt((x / 0.03) ** 2 + ((z - (chin + 0.047)) / 0.0135) ** 2)) * sstep(-0.05, -0.08, y)
    out_b = np.zeros_like(z)
    if beard:
        cheek_line = chin + 0.052 + 0.065 * sstep(0.03, 0.075, ax)                 # rises from mouth corner to sideburn
        below_cheek = sstep(cheek_line + 0.008, cheek_line - 0.008, z)
        neck_line = sstep(chin - 0.03, chin - 0.008, z) * sstep(0.06, 0.0, y + 0.02 - ax * 0.4)  # trimmed under the jaw
        front = sstep(0.05, 0.0, y)
        full = below_cheek * neck_line * front * (1 - lips)
        must = sstep(0.034, 0.026, ax) * sstep(chin + 0.056, chin + 0.061, z) * sstep(chin + 0.076, chin + 0.07, z) * sstep(-0.05, -0.08, y)
        side = sstep(0.05, 0.062, ax) * sstep(chin + 0.14, chin + 0.12, z) * sstep(0.035, 0.0, y) * sstep(-0.035, -0.02, y)
        if beard in ('full', 'full_grey'): out_b = np.maximum(np.maximum(full, must), side * below_cheek.clip(0.6, 1))
        elif beard == 'stubble': out_b = np.maximum(full, must) * 0.55
        elif beard == 'goatee': out_b = np.maximum(full * sstep(0.04, 0.028, ax), must)
        elif beard == 'mustache': out_b = must
    out_s = np.zeros_like(z)
    if scalp:
        hairline_front = top - 0.055                                                   # forehead hairline
        crown = sstep(hairline_front - 0.006, hairline_front + 0.006, z) * sstep(-0.07, -0.05, y) + sstep(-0.05, -0.07, -y) * 0
        crown = np.maximum(crown, sstep(-0.045, -0.02, y) * sstep(chin + 0.13, chin + 0.15, z))   # sides & back above the ears
        fade = sstep(chin + 0.12, chin + 0.2, z) if scalp == 'fade' else 1.0          # skin fade: denser towards the crown
        nape = sstep(chin + 0.06, chin + 0.1, z) * sstep(0.02, 0.05, y)
        out_s = np.maximum(crown * (0.35 + 0.65 * fade), nape * 0.5) * cov
    return np.clip(out_b, 0, 1) * face, np.clip(out_s, 0, 1)

def set_mats(obj, mats):
    """Replace all materials on obj (MPFB links some slots at object level, which would override mesh data)."""
    for sl in obj.material_slots: sl.link = 'DATA'
    obj.data.materials.clear()
    for m in mats: obj.data.materials.append(m)
    for sl in obj.material_slots: sl.link = 'DATA'


# ----------------------------------------------------------------------------- build
def build(name):
    reset(); P = CAST[name]; O = OUTFITS[P['outfit']]
    macro = TargetService.get_default_macro_info_dict()
    for k, v in P['macro'].items(): macro[k] = v
    bm = HumanService.create_human(mask_helpers=True, detailed_helpers=True, extra_vertex_groups=True, feet_on_ground=True, scale=0.1, macro_detail_dict=macro)
    bm.name = 'Body'
    for rel, w in P.get('face', []): target(bm, rel, w)
    # rig first, fitted to the final body: proxies added afterwards get armature modifiers + weights
    TargetService.bake_targets(bm)   # the rig fits the basis mesh, so bake macros/face targets into it first
    HumanService.add_builtin_rig(bm, 'game_engine')
    # proxies
    eyes = HumanService.add_mhclo_asset(find_mhclo('eyes', 'high-poly'), bm, asset_type='Eyes', subdiv_levels=0)
    brows = HumanService.add_mhclo_asset(find_mhclo('eyebrows', P['brows']), bm, asset_type='Eyebrows', subdiv_levels=0)
    lashes = HumanService.add_mhclo_asset(find_mhclo('eyelashes', 'eyelashes01'), bm, asset_type='Eyelashes', subdiv_levels=0)
    teeth = HumanService.add_mhclo_asset(find_mhclo('teeth', 'teeth_base'), bm, asset_type='Teeth', subdiv_levels=0)
    tongue = HumanService.add_mhclo_asset(find_mhclo('tongue', 'tongue01'), bm, asset_type='Tongue', subdiv_levels=0)
    hair = HumanService.add_mhclo_asset(find_mhclo('hair', P['hair']), bm, asset_type='Hair', subdiv_levels=0) if P.get('hair') else None
    clothes = HumanService.add_mhclo_asset(find_mhclo('clothes', O['clothes']), bm, asset_type='Clothes', subdiv_levels=0)
    shoes = HumanService.add_mhclo_asset(find_mhclo('clothes', O['shoes']), bm, asset_type='Clothes', subdiv_levels=0)
    HumanService.set_character_skin(A('skins', P['skin'], P['skin'] + '.mhmat'), bm, skin_type='GAMEENGINE')
    _expressions(bm)
    FaceService.interpolate_targets(bm)
    _materials(name, P, O, bm, eyes, brows, lashes, teeth, tongue, hair, clothes, shoes)
    return bm

def _expressions(bm):
    """Compose the game's facial shape keys (names used by CharModel lip-sync/blink) from MakeHuman expression units.
    Body/face modelling targets are baked first, so each expression key is a pure relative delta on the final face."""
    TargetService.bake_targets(bm)
    bm.shape_key_add(name='Basis')
    U = os.path.join(TGT, 'expression', 'units', 'african')
    recipes = {
        'blink': {'eye-left-closure': 1, 'eye-right-closure': 1},
        'jaw_open': {'mouth-open': 0.8},
        'aa': {'mouth-open': 0.65, 'mouth-parling': 0.4},
        'oo': {'mouth-pursing': 0.8, 'mouth-protusion': 0.6, 'mouth-open': 0.15},
        'ee': {'mouth-retraction': 0.7, 'mouth-open': 0.2},
        'mbp': {'mouth-compression': 0.8},
        'smile': {'mouth-corner-puller': 0.7, 'mouth-elevation': 0.2, 'eye-left-slit': 0.25, 'eye-right-slit': 0.25},
        'frown': {'mouth-depression': 0.6, 'eyebrows-left-down': 0.6, 'eyebrows-right-down': 0.6},
        'brow_up': {'eyebrows-left-up': 0.8, 'eyebrows-right-up': 0.8},
        'squint': {'eye-left-slit': 0.7, 'eye-right-slit': 0.7},
    }
    units = sorted({u for r in recipes.values() for u in r})
    for u in units: TargetService.load_target(bm, os.path.join(U, u + '.target.gz'), weight=0.0, name='u_' + u)
    kb = bm.data.shape_keys.key_blocks; n = len(bm.data.vertices)
    basis = np.empty(n * 3, np.float32); kb['Basis'].data.foreach_get('co', basis)
    delta = {}
    for u in units:
        a = np.empty(n * 3, np.float32); kb['u_' + u].data.foreach_get('co', a); delta[u] = a - basis
    for out, mix in recipes.items():
        k = bm.shape_key_add(name=out, from_mix=False)
        co = basis.copy()
        for u, w in mix.items(): co += delta[u] * w
        k.data.foreach_set('co', co); k.value = 0.0
    for u in units: bm.shape_key_remove(kb['u_' + u])

def _materials(name, P, O, bm, eyes, brows, lashes, teeth, tongue, hair, clothes, shoes):
    # skin: CC0 MakeHuman diffuse + facial hair & stubble painted in UV space + pore normal + roughness variation
    si = images_of(bm.active_material)
    sk = si.get('diffuse')
    tone = P.get('tone', 1.0)
    pelvis_z = 0.95
    gi = bm.vertex_groups['body'].index if 'body' in bm.vertex_groups else None   # skip MakeHuman helper geometry
    head_top = max((bm.matrix_world @ v.co).z for v in bm.data.vertices if gi is None or any(g.group == gi for g in v.groups))
    beard = P.get('beard'); scalp = P.get('scalp'); ROUGH = [None]; SHELL = {}
    LM = face_landmarks(bm, head_top); SHELL_LM.update(LM)
    def facial_hair(rgb):
        rgb = rgb * tone
        if not beard and not scalp: return rgb
        size = rgb.shape[0]
        Pm, cov = position_map(bm, size)
        fb, fs = hair_fields(Pm, cov, head_top, beard, scalp, LM)
        g = np.random.default_rng(7)
        grain = g.random((size, size)).astype(np.float32)                             # individual hairs
        streak = np.repeat(g.random((size, size // 4)).astype(np.float32), 4, axis=1)  # short strand runs
        tex = np.clip(0.45 + 0.55 * (0.6 * grain + 0.4 * streak), 0, 1)
        bc = np.array(P.get('beard_tint', (0.008, 0.006, 0.005) if beard != 'full_grey' else (0.45, 0.44, 0.42)), np.float32)
        sc = np.array(P.get('hair_tint', (0.015, 0.012, 0.01)), np.float32)
        SHELL['fb'], SHELL['fs'], SHELL['grain'] = fb, fs, grain
        db = np.clip(fb * (0.25 + 0.75 * tex), 0, 1)[..., None] * 0.6; ds = np.clip(fs * tex, 0, 1)[..., None] * 0.6   # skin shadow; volume comes from the shells
        # roughness: matte hair, slightly glossy lips, skin in between (red channel read by glTF/Godot)
        lips = sstep(1.0, 0.75, np.sqrt((Pm[..., 0] / 0.03) ** 2 + ((Pm[..., 2] - (LM['chin'] + 0.047)) / 0.0135) ** 2)) * cov
        rough = 0.6 + 0.25 * np.maximum(db[..., 0], ds[..., 0]) - 0.15 * lips + 0.05 * (grain - 0.5)
        ROUGH[0] = np.clip(rough, 0.3, 0.95)
        rgb = rgb * (1 - db) + bc * db
        return rgb * (1 - ds) + sc * ds
    skin_img = _tinted_copy(sk, None, False, facial_hair, keep_alpha=False) if sk else None
    rimg = None
    if ROUGH[0] is not None:
        hgt, wid = ROUGH[0].shape; px = np.ones((hgt, wid, 4), np.float32); px[..., 0] = px[..., 1] = px[..., 2] = ROUGH[0]
        rimg = bpy.data.images.new('skin_rough', wid, hgt); rimg.pixels = px.ravel().tolist(); rimg.pack()
        if wid > 1024: rimg.scale(1024, 1024)
    skin_mat = pbr('Skin', skin_img, None, rough=0.6, rough_img=rimg)
    set_mats(bm, [skin_mat])
    # eyes / brows / lashes / teeth
    for obj, nm, rough, alpha in ((eyes, 'Eye', 0.06, True), (brows, 'Brow', 0.8, True), (lashes, 'Lash', 0.8, True), (teeth, 'Teeth', 0.25, False), (tongue, 'Tongue', 0.4, False)):
        ims = images_of(obj.active_material)
        if nm == 'Eye':
            iris = A('eyes', 'materials', P['eyes'] + '_eye.png')
            ims['diffuse'] = bpy.data.images.load(iris) if os.path.exists(iris) else ims.get('diffuse')
        set_mats(obj, [pbr(nm, ims.get('diffuse'), ims.get('normal'), rough=rough, alpha=alpha)])
    if hair:
        ims = images_of(hair.active_material)
        set_mats(hair, [pbr('Hair', ims.get('diffuse'), ims.get('normal'), tint=P.get('hair_tint'), desaturate=True, rough=0.5, alpha=True, normalise=False)])
    # clothing: dyed fabric; two-tone outfits split by height into Top/Bottom slots
    ims = images_of(clothes.active_material)
    if O['top'] is None:
        set_mats(clothes, [pbr('Suit', ims.get('diffuse'), ims.get('normal'), rough=0.75)])
    else:
        top = pbr('Top', ims.get('diffuse'), ims.get('normal'), tint=O['top'], desaturate=True, rough=0.88, flatten=True)
        bot = pbr('Bottom', ims.get('diffuse'), ims.get('normal'), tint=O['bottom'], desaturate=True, rough=0.9, flatten=True)
        set_mats(clothes, [top, bot])
        mw = clothes.matrix_world
        for poly in clothes.data.polygons: poly.material_index = 1 if (mw @ poly.center).z < pelvis_z + 0.04 else 0
    ims = images_of(shoes.active_material)
    set_mats(shoes, [pbr('Shoes', ims.get('diffuse'), ims.get('normal'), rough=0.5)])
    for o, n in ((eyes, 'Eyes'), (brows, 'Brows'), (lashes, 'Lashes'), (teeth, 'Teeth'), (tongue, 'Tongue'), (hair, 'Hair'), (clothes, 'Clothes'), (shoes, 'Shoes')):
        if o: o.name = n; o.data.name = n
    if O.get('belt'): _belt(bm)
    if P.get('glasses'): _glasses(bm)
    rig = bm.parent
    if SHELL: _shells(bm, P, SHELL, head_top)

SHELL_LAYERS = 4
SHELL_LM = {}
def _shells(bm, P, F, head_top):
    """Short beard / fade hair as stacked alpha-tested shells over the face (the usual real-time technique for short hair):
    copies of the hairy skin region pushed out along the normals, each layer keeping only the denser/longer strands."""
    beard, scalp = P.get('beard'), P.get('scalp')
    size = F['fb'].shape[0]
    g = np.random.default_rng(11)
    strand = np.clip(g.random((size, size)).astype(np.float32) * 0.75 + 0.25 * np.repeat(g.random((size, size // 2)).astype(np.float32), 2, axis=1), 0, 1)
    dens = np.maximum(F['fb'], F['fs'])
    alpha = np.clip(dens * strand * 1.05, 0, 1)
    bc = np.array(P.get('beard_tint', (0.05, 0.04, 0.032) if beard != 'full_grey' else (0.5, 0.49, 0.47)), np.float32)
    sc = np.array(P.get('hair_tint', (0.05, 0.04, 0.032)), np.float32)
    wb = (F['fb'] >= F['fs'])[..., None]
    rgb = np.where(wb, bc, sc) * (0.75 + 0.5 * strand[..., None])
    px = np.concatenate([np.clip(rgb, 0, 1), alpha[..., None]], axis=2).astype(np.float32)
    img = bpy.data.images.new('hair_shell', size, size, alpha=True); img.pixels = px.ravel().tolist(); img.pack()
    if size > 1024: img.scale(1024, 1024)
    # per-vertex density -> which faces get shells
    gi = bm.vertex_groups['body'].index
    me = bm.data; co = np.array([bm.matrix_world @ v.co for v in me.vertices], np.float32).reshape(-1, 1, 3)
    vb, vs = hair_fields(co, np.ones(co.shape[:2], bool), head_top, beard, scalp, SHELL_LM)
    vd = np.maximum(vb, vs)[:, 0]; vbeard = (vb >= vs)[:, 0]
    in_body = np.array([any(gr.group == gi for gr in v.groups) for v in me.vertices])
    sh = bm.copy(); sh.data = me.copy(); sh.name = sh.data.name = 'Shell'
    bm.users_collection[0].objects.link(sh)
    for m in list(sh.modifiers):
        if m.type != 'ARMATURE': sh.modifiers.remove(m)
    b = bmesh.new(); b.from_mesh(sh.data); b.verts.ensure_lookup_table()
    step = {v: (0.0016 if vbeard[v.index] else 0.0009) for v in b.verts}   # beard grows longer than a skin fade
    keep = lambda f: all(in_body[v.index] for v in f.verts) and max(vd[v.index] for v in f.verts) > 0.04
    bmesh.ops.delete(b, geom=[f for f in b.faces if not keep(f)], context='FACES')
    bmesh.ops.delete(b, geom=[v for v in b.verts if not v.link_faces], context='VERTS')
    b.verts.ensure_lookup_table(); b.normal_update()
    shapes = list(b.verts.layers.shape.values())
    base_faces = list(b.faces)
    layers = [base_faces]
    for i in range(1, SHELL_LAYERS):
        d = bmesh.ops.duplicate(b, geom=base_faces)
        layers.append([e for e in d['geom'] if isinstance(e, bmesh.types.BMFace)])
        vmap = d['vert_map']
        for ov, nv in vmap.items():
            if ov in step and nv not in step: step[nv] = step[ov]; nv.normal = ov.normal
    for i, faces in enumerate(layers):
        for f in faces: f.material_index = i
        vs_ = {v for f in faces for v in f.verts}
        for v in vs_:
            off = v.normal * step[v] * (i + 1)
            v.co += off
            for sl in shapes: v[sl] = v[sl] + off
    b.to_mesh(sh.data); b.free()
    mats = []
    for i in range(SHELL_LAYERS):
        m = pbr('Shell%d' % i, img, None, rough=0.75, alpha=True)
        m.alpha_threshold = 0.15 + 0.2 * i if hasattr(m, 'alpha_threshold') else 0
        mats.append(m)
    set_mats(sh, mats)
    print('SHELLS', len(sh.data.polygons), 'faces', flush=True)

def _attach(obj, bone, bm):
    """Rigidly skin a prop to one bone (bone-parented objects don't survive the glTF -> Godot trip in place)."""
    rig = bm.parent
    mw = obj.matrix_world.copy()
    obj.parent = rig; obj.matrix_world = mw
    vg = obj.vertex_groups.new(name=bone); vg.add(range(len(obj.data.vertices)), 1.0, 'REPLACE')
    obj.modifiers.new('Armature', 'ARMATURE').object = rig

def _belt(bm):
    rig = bm.parent
    z = (rig.matrix_world @ rig.pose.bones['pelvis'].head).z + 0.03
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=0.17, depth=0.05, location=(0, 0.0, z))
    belt = bpy.context.active_object; belt.scale = (1.0, 0.72, 1.0); belt.name = 'Belt'
    belt.data.materials.append(pbr('Leather', None, None, tint=(0.05, 0.045, 0.04), rough=0.4))
    _attach(belt, 'pelvis', bm)

def _glasses(bm):
    eyes = bpy.data.objects['Eyes']                       # place the lenses on this face's actual eyes
    bb = [eyes.matrix_world @ Vector(c) for c in eyes.bound_box]
    cx = (min(v.x for v in bb) + max(v.x for v in bb)) / 2; half = (max(v.x for v in bb) - min(v.x for v in bb)) / 4
    front = min(v.y for v in bb) - 0.012; cz = (min(v.z for v in bb) + max(v.z for v in bb)) / 2
    for s in (1, -1):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.019, minor_radius=0.0018, location=(cx + s * half, front, cz), rotation=(math.pi / 2, 0, 0))
        g = bpy.context.active_object; g.name = 'Glasses'; g.data.materials.append(pbr('Frame', None, None, tint=(0.05, 0.05, 0.05), rough=0.3, metal=0.6))
        _attach(g, 'head', bm)

def export(name, bm):
    ExportService.bake_modifiers_remove_helpers(bm, bake_masks=True, bake_subdiv=False, remove_helpers=True, also_proxy=True)
    rig = bm.parent
    pel = rig.matrix_world @ rig.data.bones['pelvis'].head_local
    zmin = min((bm.matrix_world @ v.co).z for v in bm.data.vertices)
    unskinned = [o.name for o in rig.children_recursive if o.type == 'MESH' and o.parent_type != 'BONE' and not any(m.type == 'ARMATURE' for m in o.modifiers)]
    assert not unskinned and pel.z > 0.7, ('rig not fitted', tuple(pel), unskinned)
    O = OUTFITS[CAST[name]['outfit']]
    top = max((bm.matrix_world @ v.co).z for v in bm.data.vertices)
    with open(os.path.join(OUT, f'{name}.json'), 'w') as f:   # read by CharModel: baked dye (for re-tinting) and proportions
        json.dump({'top': O['top'], 'bottom': O['bottom'], 'height': round(top, 3), 'hip': round(pel.z, 3)}, f)
    bpy.ops.object.select_all(action='DESELECT')
    rig.select_set(True)
    for o in rig.children_recursive: o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    path = os.path.join(OUT, f'{name}.glb')
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_animations=False, export_morph=True, export_morph_normal=False,
                              export_skins=True, export_apply=False, export_yup=True, export_image_format='JPEG', export_jpeg_quality=88, export_def_bones=False)
    print('EXPORTED', path, os.path.getsize(path) // 1024, 'KB', flush=True)

def preview(name, pngdir):
    os.makedirs(pngdir, exist_ok=True); scn = bpy.context.scene
    _preview_core(name, pngdir)
    body = bpy.data.objects['Body']
    for key in ('aa', 'smile', 'blink'):
        for o in bpy.data.objects:
            if o.type == 'MESH' and o.data.shape_keys and key in o.data.shape_keys.key_blocks: o.data.shape_keys.key_blocks[key].value = 1.0
        _shot(name, pngdir, 'face_' + key)
        for o in bpy.data.objects:
            if o.type == 'MESH' and o.data.shape_keys and key in o.data.shape_keys.key_blocks: o.data.shape_keys.key_blocks[key].value = 0.0

def _shot(name, pngdir, tag):
    scn = bpy.context.scene; cam = scn.camera
    top = max((o.matrix_world @ Vector(c)).z for o in scn.objects if o.type == 'MESH' and o.name == 'Body' for c in o.bound_box)
    cam.location = (0.12, -0.55, top - 0.1); cam.data.lens = 70
    cam.rotation_euler = (Vector((0, 0, top - 0.11)) - Vector(cam.location)).to_track_quat('-Z', 'Y').to_euler()
    scn.render.resolution_x = scn.render.resolution_y = 420; scn.render.filepath = os.path.join(pngdir, f'{name}_{tag}.png'); bpy.ops.render.render(write_still=True)

def _preview_core(name, pngdir):
    scn = bpy.context.scene
    rig = next(o for o in scn.objects if o.type == 'ARMATURE')
    # relax the T/A pose arms for the portrait
    for side in 'lr':
        pb = rig.pose.bones.get(f'upperarm_{side}')
        if pb: pb.rotation_mode = 'XYZ'; pb.rotation_euler = (0, 0, 0);
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); scn.collection.objects.link(cam); scn.camera = cam
    for nm, loc, e, col in (('Key', (1.6, -2.4, 2.6), 520, (1, 0.95, 0.9)), ('Fill', (-2.2, -1.6, 1.6), 140, (0.8, 0.88, 1)), ('Rim', (0.4, 2.2, 2.4), 420, (1, 0.85, 0.7))):
        L = bpy.data.objects.new(nm, bpy.data.lights.new(nm, 'AREA')); L.data.energy = e; L.data.size = 1.5; L.data.color = col; L.location = loc
        L.rotation_euler = (Vector((0, 0, 1.3)) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); scn.collection.objects.link(L)
    w = bpy.data.worlds.new('w'); w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (0.18, 0.19, 0.2, 1); scn.world = w
    scn.render.engine = 'CYCLES'; scn.cycles.samples = 32; scn.cycles.use_denoising = True; scn.view_settings.view_transform = 'AgX'
    top = max((o.matrix_world @ Vector(c)).z for o in scn.objects if o.type == 'MESH' for c in o.bound_box)
    for tag, loc, look, lens, res in (('full', (0.5, -3.6, 1.0), (0, 0, top * 0.53), 50, (520, 780)), ('face', (0.18, -0.62, top - 0.11), (0, 0, top - 0.12), 70, (560, 560)), ('side', (-0.7, -0.35, top - 0.12), (0, 0, top - 0.12), 70, (560, 560))):
        cam.location = loc; cam.data.lens = lens; cam.rotation_euler = (Vector(look) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        scn.render.resolution_x, scn.render.resolution_y = res; scn.render.filepath = os.path.join(pngdir, f'{name}_{tag}.png'); bpy.ops.render.render(write_still=True)

for nm in CAST:
    if ONLY and nm not in ONLY: continue
    b = build(nm)
    if PREVIEW: preview(nm, PREVIEW)
    export(nm, b)
print('DONE')
