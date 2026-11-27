# Bakes the game's PBR material library from procedural Blender node graphs.
# Run: blender -b -P tools/blender/materials.py -- <out_dir> [size]
# Tileable by construction: noise is sampled on a 4D torus (cos/sin of u and v).
import bpy, sys, os, math

argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
OUT = argv[0] if argv else 'game/assets/textures'
SIZE = int(argv[1]) if len(argv) > 1 else 1024
ONLY = argv[2].split(',') if len(argv) > 2 else None
os.makedirs(OUT, exist_ok=True)

scn = bpy.context.scene
scn.render.engine = 'CYCLES'
scn.cycles.device = 'CPU'
scn.cycles.samples = 1
bpy.ops.wm.read_factory_settings(use_empty=True)
scn = bpy.context.scene
scn.render.engine = 'CYCLES'; scn.cycles.samples = 1
bpy.ops.mesh.primitive_plane_add(size=2)
plane = bpy.context.active_object


class G:  # tiny node-graph helper
    def __init__(self, name):
        self.mat = bpy.data.materials.new(name); self.mat.use_nodes = True
        self.t = self.mat.node_tree; self.n = self.t.nodes; self.l = self.t.links
        self.n.clear(); self.out = self.n.new('ShaderNodeOutputMaterial')
        tc = self.n.new('ShaderNodeTexCoord')
        sep = self.node('ShaderNodeSeparateXYZ', tc.outputs['UV'])
        # torus mapping: (cos u, sin u, cos v) + W = sin v, radius R scales feature size
        self.u = sep.outputs[0]; self.v = sep.outputs[1]

    def node(self, kind, *inputs, **props):
        nd = self.n.new(kind)
        for k, v in props.items():
            if hasattr(nd, k): setattr(nd, k, v)
            else: nd.inputs[k].default_value = v
        for i, src in enumerate(inputs):
            if src is None: continue
            if isinstance(src, (int, float)): nd.inputs[i].default_value = src
            else: self.l.new(src, nd.inputs[i])
        return nd

    def math(self, op, a, b=0.0, clamp=False):
        nd = self.n.new('ShaderNodeMath'); nd.operation = op; nd.use_clamp = clamp
        for i, s in enumerate((a, b)):
            if isinstance(s, (int, float)): nd.inputs[i].default_value = s
            else: self.l.new(s, nd.inputs[i])
        return nd.outputs[0]

    def torus(self, R, period=1.0):
        # 3D vector + W for 4D noise, tileable over UV [0,1] with `period` repeats
        tau = 2 * math.pi * period
        cu = self.math('COSINE', self.math('MULTIPLY', self.u, tau)); su = self.math('SINE', self.math('MULTIPLY', self.u, tau))
        cv = self.math('COSINE', self.math('MULTIPLY', self.v, tau)); sv = self.math('SINE', self.math('MULTIPLY', self.v, tau))
        comb = self.node('ShaderNodeCombineXYZ', self.math('MULTIPLY', cu, R), self.math('MULTIPLY', su, R), self.math('MULTIPLY', cv, R))
        return comb.outputs[0], self.math('MULTIPLY', sv, R)

    def noise(self, R, detail=6, rough=0.55, distort=0.0, period=1):
        vec, w = self.torus(R, period)
        nd = self.n.new('ShaderNodeTexNoise'); nd.noise_dimensions = '4D'
        nd.inputs['Scale'].default_value = 1.0; nd.inputs['Detail'].default_value = detail
        nd.inputs['Roughness'].default_value = rough; nd.inputs['Distortion'].default_value = distort
        self.l.new(vec, nd.inputs['Vector']); self.l.new(w, nd.inputs['W'])
        return nd.outputs['Fac']

    def voronoi(self, R, feature='F1', metric='EUCLIDEAN', out='Distance'):
        vec, w = self.torus(R)
        nd = self.n.new('ShaderNodeTexVoronoi'); nd.voronoi_dimensions = '4D'; nd.feature = feature; nd.distance = metric
        nd.inputs['Scale'].default_value = 1.0
        self.l.new(vec, nd.inputs['Vector']); self.l.new(w, nd.inputs['W'])
        return nd.outputs[out]

    def ramp(self, fac, stops):
        nd = self.n.new('ShaderNodeValToRGB'); cr = nd.color_ramp
        while len(cr.elements) < len(stops): cr.elements.new(0.5)
        for e, (p, c) in zip(cr.elements, stops):
            e.position = p; e.color = (*c, 1) if len(c) == 3 else c
        self.l.new(fac, nd.inputs['Fac']); return nd.outputs['Color']

    def mix(self, a, b, fac, blend='MIX'):
        nd = self.n.new('ShaderNodeMix'); nd.data_type = 'RGBA'; nd.blend_type = blend
        for sock, s in ((nd.inputs[0], fac), (nd.inputs[6], a), (nd.inputs[7], b)):
            if isinstance(s, (int, float)): sock.default_value = s
            elif isinstance(s, tuple): sock.default_value = (*s, 1)
            else: self.l.new(s, sock)
        return nd.outputs[2]

    def bricks(self, rows, cols, mortar=0.02, offset=0.5):
        # tileable brick mask using UV directly: integer rows/cols guarantee tiling
        nd = self.n.new('ShaderNodeTexBrick')
        nd.offset = offset; nd.squash = 1.0
        nd.inputs['Scale'].default_value = 1.0
        nd.inputs['Mortar Size'].default_value = mortar; nd.inputs['Mortar Smooth'].default_value = 0.1
        nd.inputs['Brick Width'].default_value = 1.0 / cols; nd.inputs['Row Height'].default_value = 1.0 / rows
        nd.inputs['Color1'].default_value = (1, 1, 1, 1); nd.inputs['Color2'].default_value = (0.75, 0.75, 0.75, 1); nd.inputs['Mortar'].default_value = (0, 0, 0, 1)
        tc = self.n.new('ShaderNodeTexCoord'); self.l.new(tc.outputs['UV'], nd.inputs['Vector'])
        return nd.outputs['Fac'], nd.outputs['Color']

    def finish(self, color, rough, height, bump=1.0):
        self.color, self.rough, self.height, self.bump = color, rough, height, bump


def tile_mask(g, n, width):  # grid lines mask (1 on grout), n tiles across
    def axis(c):
        f = g.math('FRACT', g.math('MULTIPLY', c, n))
        d = g.math('MINIMUM', f, g.math('SUBTRACT', 1.0, f))
        return g.math('LESS_THAN', d, width)
    return g.math('MAXIMUM', axis(g.u), axis(g.v))


# ---------------------------------------------------------------- recipes
def concrete(g, base, dark, polish=0.5, stain=0.6):
    n1 = g.noise(3, 8, 0.6); n2 = g.noise(1.2, 4, 0.5); sp = g.noise(40, 2, 0.4)
    col = g.ramp(n1, [(0.3, dark), (0.7, base)])
    st = g.math('MULTIPLY', g.math('SUBTRACT', n2, 0.55, True), stain * 3, True)
    col = g.mix(col, tuple(c * 0.55 for c in dark), st)
    col = g.mix(col, tuple(c * 0.6 for c in base), g.math('GREATER_THAN', sp, 0.72))
    rough = g.math('ADD', 1 - polish, g.math('MULTIPLY', g.math('SUBTRACT', n2, 0.5), 0.8))
    h = g.math('ADD', g.math('MULTIPLY', n1, 0.6), g.math('MULTIPLY', sp, 0.25))
    g.finish(col, rough, h, 0.6)

def m_concrete_floor(g): concrete(g, (0.42, 0.41, 0.39), (0.25, 0.25, 0.24), 0.75, 0.6)
def m_concrete_raw(g): concrete(g, (0.38, 0.37, 0.35), (0.2, 0.2, 0.19), 0.1, 1.0)
def m_concrete_dark(g): concrete(g, (0.16, 0.16, 0.155), (0.08, 0.08, 0.08), 0.4, 0.8)

def m_cinder_paint(g):
    fac, _ = g.bricks(8, 2, 0.008); fac = g.math('SUBTRACT', 1.0, fac)
    n = g.noise(6, 6, 0.6); grime = g.noise(1.5, 4, 0.5); chips = g.noise(14, 5, 0.7)
    paint = g.ramp(n, [(0.3, (0.72, 0.71, 0.67)), (0.7, (0.8, 0.79, 0.75))])
    col = g.mix((0.45, 0.44, 0.41), paint, fac)
    col = g.mix(col, (0.38, 0.37, 0.35), g.math('GREATER_THAN', chips, 0.7))
    col = g.mix(col, (0.3, 0.28, 0.24), g.math('MULTIPLY', g.math('SUBTRACT', grime, 0.55, True), 2.5, True))
    h = g.math('ADD', g.math('MULTIPLY', fac, 0.7), g.math('MULTIPLY', n, 0.2))
    rough = g.math('ADD', 0.45, g.math('MULTIPLY', g.math('SUBTRACT', 1.0, fac), 0.5))
    g.finish(col, rough, h, 1.2)

def m_metal_paint(g):
    n = g.noise(4, 6, 0.6); rust = g.noise(2.5, 8, 0.65, 0.3); br = g.noise(60, 2, 0.3)
    paint = g.ramp(n, [(0.2, (0.18, 0.21, 0.23)), (0.8, (0.24, 0.27, 0.29))])
    rc = g.ramp(g.noise(10, 6), [(0.3, (0.18, 0.07, 0.03)), (0.7, (0.42, 0.2, 0.08))])
    m = g.math('MULTIPLY', g.math('SUBTRACT', rust, 0.62, True), 8, True)
    col = g.mix(paint, rc, m)
    rough = g.math('ADD', g.math('MULTIPLY', m, 0.5), g.math('ADD', 0.35, g.math('MULTIPLY', br, 0.15)))
    h = g.math('SUBTRACT', 0.5, g.math('MULTIPLY', m, 0.3))
    g.finish(col, rough, h, 0.8)

def m_metal_bare(g):
    br = g.noise(80, 3, 0.3); n = g.noise(3, 5)
    col = g.ramp(n, [(0.3, (0.32, 0.33, 0.34)), (0.7, (0.45, 0.46, 0.47))])
    g.finish(col, g.math('ADD', 0.25, g.math('MULTIPLY', br, 0.25)), br, 0.2)

def m_tiles_white(g):
    grout = tile_mask(g, 8, 0.03); n = g.noise(3, 5); dirt = g.noise(1.5, 4)
    col = g.mix((0.78, 0.79, 0.77), (0.28, 0.28, 0.26), grout)
    col = g.mix(col, (0.45, 0.42, 0.35), g.math('MULTIPLY', g.math('SUBTRACT', dirt, 0.55, True), 2, True))
    rough = g.math('ADD', g.math('MULTIPLY', grout, 0.7), g.math('ADD', 0.08, g.math('MULTIPLY', n, 0.2)))
    g.finish(col, rough, g.math('SUBTRACT', 1.0, grout), 1.0)

def m_tiles_green(g):
    grout = tile_mask(g, 6, 0.025); n = g.noise(3, 5)
    col = g.mix(g.ramp(n, [(0.3, (0.42, 0.5, 0.44)), (0.7, (0.5, 0.58, 0.5))]), (0.2, 0.21, 0.2), grout)
    g.finish(col, g.math('ADD', g.math('MULTIPLY', grout, 0.6), 0.2), g.math('SUBTRACT', 1.0, grout), 1.0)

def m_brick(g):
    fac, _ = g.bricks(16, 4, 0.012); fac = g.math('SUBTRACT', 1.0, fac)
    n = g.noise(8, 6); v = g.noise(20, 2)
    bc = g.ramp(v, [(0.2, (0.3, 0.1, 0.06)), (0.8, (0.5, 0.2, 0.12))])
    col = g.mix((0.4, 0.38, 0.34), g.mix(bc, (0.15, 0.1, 0.08), g.math('MULTIPLY', n, 0.4)), fac)
    g.finish(col, 0.85, g.math('ADD', g.math('MULTIPLY', fac, 0.7), g.math('MULTIPLY', n, 0.3)), 1.5)

def m_asphalt(g):
    n = g.noise(6, 8, 0.65); grit = g.noise(90, 2, 0.5); patch = g.noise(1.5, 3)
    col = g.ramp(n, [(0.3, (0.05, 0.05, 0.055)), (0.7, (0.12, 0.12, 0.125))])
    col = g.mix(col, (0.26, 0.26, 0.25), g.math('GREATER_THAN', grit, 0.66))
    wet = g.math('GREATER_THAN', patch, 0.62)
    g.finish(col, g.math('SUBTRACT', 0.92, g.math('MULTIPLY', wet, 0.65)), g.math('ADD', grit, g.math('MULTIPLY', n, 0.5)), 0.8)

def m_grass(g):
    n = g.noise(4, 6); b = g.noise(70, 3, 0.6); d = g.noise(1.5, 4)
    gc = g.ramp(b, [(0.2, (0.06, 0.1, 0.03)), (0.8, (0.18, 0.26, 0.08))])
    col = g.mix(gc, (0.2, 0.15, 0.09), g.math('MULTIPLY', g.math('SUBTRACT', d, 0.55, True), 4, True))
    col = g.mix(col, (0.1, 0.13, 0.05), g.math('MULTIPLY', n, 0.5))
    g.finish(col, 0.95, b, 1.0)

def m_dirt(g):
    n = g.noise(5, 7); s = g.noise(50, 2); pebble = g.voronoi(25)
    col = g.ramp(n, [(0.2, (0.17, 0.13, 0.09)), (0.8, (0.32, 0.26, 0.19))])
    col = g.mix(col, (0.38, 0.35, 0.3), g.math('LESS_THAN', pebble, 0.12))
    g.finish(col, 0.95, g.math('ADD', g.math('MULTIPLY', s, 0.4), g.math('MULTIPLY', g.math('LESS_THAN', pebble, 0.12), 0.5)), 1.2)

def m_wood(g):
    warp = g.noise(2, 5, 0.6)  # tileable warp keeps the grain seamless
    f = g.math('MULTIPLY', g.math('ADD', g.math('SINE', g.math('ADD', g.math('MULTIPLY', g.u, 2 * math.pi * 24), g.math('MULTIPLY', warp, 9))), 1.0), 0.5)
    col = g.ramp(f, [(0.2, (0.16, 0.09, 0.045)), (0.8, (0.33, 0.2, 0.1))])
    pf = g.math('FRACT', g.math('MULTIPLY', g.u, 4)); plank = g.math('LESS_THAN', g.math('MINIMUM', pf, g.math('SUBTRACT', 1.0, pf)), 0.006)
    col = g.mix(col, (0.05, 0.03, 0.02), plank)
    g.finish(col, g.math('ADD', 0.5, g.math('MULTIPLY', f, 0.2)), g.math('SUBTRACT', f, g.math('MULTIPLY', plank, 0.8)), 0.6)

def m_fabric(g):
    # twill weave: stripes in both directions with offset
    def stripes(c, freq):
        return g.math('SINE', g.math('MULTIPLY', c, freq * 2 * math.pi))
    a = stripes(g.math('ADD', g.u, g.v), 240); b = stripes(g.math('SUBTRACT', g.u, g.v), 240)
    weave = g.math('MULTIPLY', g.math('ADD', g.math('MAXIMUM', a, b), 1.0), 0.5)
    n = g.noise(5, 5); dirt = g.noise(1.5, 4)
    col = g.ramp(n, [(0.2, (0.72, 0.72, 0.72)), (0.8, (0.86, 0.86, 0.86))])
    col = g.mix(col, (0.45, 0.43, 0.4), g.math('MULTIPLY', g.math('SUBTRACT', dirt, 0.58, True), 2.5, True))
    g.finish(col, 0.9, g.math('ADD', g.math('MULTIPLY', weave, 0.6), g.math('MULTIPLY', n, 0.3)), 0.8)

def m_tunnel_brick(g):
    fac, _ = g.bricks(10, 5, 0.015); fac = g.math('SUBTRACT', 1.0, fac)
    n = g.noise(8, 7); moss = g.noise(2, 6); wet = g.noise(1, 3)
    bc = g.ramp(n, [(0.2, (0.18, 0.15, 0.12)), (0.8, (0.32, 0.27, 0.22))])
    col = g.mix((0.06, 0.06, 0.05), bc, fac)
    col = g.mix(col, (0.1, 0.16, 0.06), g.math('MULTIPLY', g.math('SUBTRACT', moss, 0.6, True), 4, True))
    rough = g.math('SUBTRACT', 0.8, g.math('MULTIPLY', g.math('GREATER_THAN', wet, 0.5), 0.6))
    g.finish(col, rough, g.math('ADD', g.math('MULTIPLY', fac, 0.6), g.math('MULTIPLY', n, 0.4)), 1.5)

def m_roof(g):
    grav = g.voronoi(60); n = g.noise(4, 5); pud = g.noise(1.2, 3)
    col = g.ramp(n, [(0.2, (0.08, 0.08, 0.08)), (0.8, (0.18, 0.17, 0.16))])
    col = g.mix(col, (0.3, 0.29, 0.27), g.math('LESS_THAN', grav, 0.15))
    g.finish(col, g.math('SUBTRACT', 0.95, g.math('MULTIPLY', g.math('GREATER_THAN', pud, 0.64), 0.8)), g.math('SUBTRACT', 1.0, grav), 1.0)

def m_skin_detail(g):
    pores = g.voronoi(160); n = g.noise(20, 4)
    g.finish((0.8, 0.8, 0.8), g.math('ADD', 0.4, g.math('MULTIPLY', n, 0.2)), g.math('ADD', g.math('MULTIPLY', pores, 0.5), g.math('MULTIPLY', n, 0.3)), 0.4)

def m_grime(g):  # overlay mask: dark, used as detail/decal layer in-engine
    n = g.noise(2, 8, 0.7, 0.4); streak = g.noise(6, 3)
    m = g.math('MULTIPLY', g.math('SUBTRACT', n, 0.45, True), 3, True)
    g.finish(g.ramp(m, [(0, (1, 1, 1)), (1, (0.25, 0.22, 0.18))]), 0.9, m, 0.5)

RECIPES = {k[2:]: v for k, v in globals().items() if k.startswith('m_')}


def bake(name, fn):
    g = G(name); fn(g)
    plane.data.materials.clear(); plane.data.materials.append(g.mat)
    bsdf = g.n.new('ShaderNodeBsdfPrincipled')
    bump = g.n.new('ShaderNodeBump'); bump.inputs['Strength'].default_value = g.bump; bump.inputs['Distance'].default_value = 0.02
    g.l.new(g.height if not isinstance(g.height, (int, float)) else g.math('ADD', g.height, 0), bump.inputs['Height'])
    g.l.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    emit = g.n.new('ShaderNodeEmission')
    img_node = g.n.new('ShaderNodeTexImage')
    results = {}
    for kind in ('albedo', 'rough', 'normal'):
        img = bpy.data.images.new(f'{name}_{kind}', SIZE, SIZE, float_buffer=False)
        img.colorspace_settings.name = 'sRGB' if kind == 'albedo' else 'Non-Color'
        img_node.image = img; g.n.active = img_node
        for l in list(g.out.inputs['Surface'].links): g.l.remove(l)
        if kind == 'normal':
            g.l.new(bsdf.outputs[0], g.out.inputs['Surface'])
            bpy.ops.object.bake(type='NORMAL', normal_space='TANGENT', margin=0)
        else:
            src = g.color if kind == 'albedo' else g.rough
            for l in list(emit.inputs['Color'].links): g.l.remove(l)
            if isinstance(src, tuple): emit.inputs['Color'].default_value = (*src, 1)
            elif isinstance(src, (int, float)): emit.inputs['Color'].default_value = (src, src, src, 1)
            else: g.l.new(src, emit.inputs['Color'])
            g.l.new(emit.outputs[0], g.out.inputs['Surface'])
            bpy.ops.object.bake(type='EMIT', margin=0)
        img.filepath_raw = os.path.join(OUT, f'{name}_{kind}.png'); img.file_format = 'PNG'; img.save()
        results[kind] = img.filepath_raw
    print('BAKED', name, flush=True)


bpy.context.view_layer.objects.active = plane; plane.select_set(True)
for name, fn in RECIPES.items():
    if ONLY and name not in ONLY: continue
    bake(name, fn)
print('DONE')
