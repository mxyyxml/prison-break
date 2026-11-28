# DEADLOCK: THE ESCAPE — motion-capture animation library.
# CMU Graphics Lab Motion Capture Database (mocap.cs.cmu.edu, free for all uses) ASF/AMC clips are
# retargeted onto the shared MPFB 'game_engine' skeleton, cut into loops / one-shots automatically,
# and exported as one reusable animation library (animations.glb) + metadata (speeds, events).
#   blender -b -P tools/blender/mocap.py -- <cmu_dir> <out_glb> <meta_json> [--preview <png_dir>]
import bpy, sys, os, math, json, re
import numpy as np
from mathutils import Matrix, Vector, Quaternion, Euler

argv = sys.argv[sys.argv.index('--') + 1:]
CMU, OUT_GLB, OUT_META = argv[0], argv[1], argv[2]
PREVIEW = argv[argv.index('--preview') + 1] if '--preview' in argv else None
FPS = 30

# ============================================================================ ASF / AMC
def parse_asf(path):
    txt = open(path).read(); bones = {}; hier = {}
    unit_len = float(re.search(r'length\s+([\d.]+)', txt).group(1))
    root_axis = re.search(r':root.*?axis\s+(\w+)', txt, re.S).group(1)
    for blk in re.findall(r'begin(.*?)end', txt.split(':bonedata')[1].split(':hierarchy')[0], re.S):
        name = re.search(r'name\s+(\S+)', blk).group(1)
        d = np.array([float(x) for x in re.search(r'direction\s+(\S+)\s+(\S+)\s+(\S+)', blk).groups()])
        L = float(re.search(r'length\s+(\S+)', blk).group(1))
        ax = [float(x) for x in re.search(r'axis\s+(\S+)\s+(\S+)\s+(\S+)', blk).groups()]
        dof = re.search(r'dof\s+([^\n]+)', blk); dof = dof.group(1).split() if dof else []
        bones[name] = {'dir': d, 'len': L, 'C': euler_xyz(np.radians(ax)), 'dof': dof}
    for line in txt.split(':hierarchy')[1].split('begin')[1].split('end')[0].strip().split('\n'):
        p = line.split()
        if p: hier[p[0]] = p[1:]
    parent = {c: p for p, cs in hier.items() for c in cs}
    return {'bones': bones, 'parent': parent, 'children': hier, 'scale': (1.0 / unit_len) * 0.0254}

def euler_xyz(a):  # static XYZ: R = Rz @ Ry @ Rx
    cx, cy, cz = np.cos(a); sx, sy, sz = np.sin(a)
    Rx = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]]); Ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]); Rz = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return Rz @ Ry @ Rx

def parse_amc(path):
    frames = []; cur = None
    for line in open(path):
        line = line.strip()
        if not line or line[0] in '#:': continue
        if line.isdigit(): cur = {}; frames.append(cur); continue
        p = line.split(); cur[p[0]] = [float(x) for x in p[1:]]
    return frames

def fk(asf, frame):
    """Global rotation (3x3) and position of every joint for one AMC frame (CMU coordinates, metres)."""
    B, S = asf['bones'], asf['scale']; R = {}; P = {}
    rv = frame['root']
    Croot = np.eye(3)
    R['root'] = euler_xyz(np.radians(rv[3:6])); P['root'] = np.array(rv[:3]) * S
    stack = list(asf['children'].get('root', []))
    order = []
    def walk(n):
        for c in asf['children'].get(n, []): order.append(c); walk(c)
    walk('root')
    for b in order:
        par = asf['parent'][b]; bd = B[b]
        vals = frame.get(b, []); rot = [0.0, 0.0, 0.0]
        for i, d in enumerate(bd['dof']):
            if d in ('rx', 'ry', 'rz') and i < len(vals): rot['xyz'.index(d[1])] = vals[i]
        L = bd['C'] @ euler_xyz(np.radians(rot)) @ bd['C'].T
        R[b] = R[par] @ L
        P[b] = P[par] + R[b] @ bd['dir'] * bd['len'] * S   # position of the segment's END joint
    return R, P

CC = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)   # CMU (Y up, +Z fwd) -> Blender (Z up, -Y fwd)

def load_clip(trial):
    subj = trial.split('_')[0]
    asf = parse_asf(os.path.join(CMU, subj + '.asf')); frames = parse_amc(os.path.join(CMU, trial + '.amc'))
    fps = 60 if subj in ('77',) else 120
    step = max(1, int(round(fps / FPS)))
    out = []
    for f in frames[::step]:
        R, P = fk(asf, f)
        out.append({k: (CC @ R[k] @ CC.T, CC @ P[k]) for k in R})
    # rest directions (segment directions with zero motion), Blender coords
    rest_dir = {b: CC @ asf['bones'][b]['dir'] for b in asf['bones']}
    return {'frames': out, 'rest_dir': rest_dir, 'asf': asf}

# ============================================================================ target skeleton
MAP = {  # target bone: (source joint giving orientation, source segment used for its rest direction)
    'pelvis': 'root', 'spine_01': 'lowerback', 'spine_02': 'upperback', 'spine_03': 'thorax', 'neck_01': 'lowerneck', 'head': 'head',
    'clavicle_l': 'lclavicle', 'upperarm_l': 'lhumerus', 'lowerarm_l': 'lradius', 'hand_l': 'lwrist',
    'clavicle_r': 'rclavicle', 'upperarm_r': 'rhumerus', 'lowerarm_r': 'rradius', 'hand_r': 'rwrist',
    'thigh_l': 'lfemur', 'calf_l': 'ltibia', 'foot_l': 'lfoot', 'ball_l': 'ltoes', 'thigh_r': 'rfemur', 'calf_r': 'rtibia', 'foot_r': 'rfoot', 'ball_r': 'rtoes',
}
SRC_DIR = {'root': 'lowerback', 'head': 'head', 'lowerneck': 'upperneck'}

def make_reference_rig():
    from bl_ext.user_default.mpfb.services.humanservice import HumanService
    from bl_ext.user_default.mpfb.services.targetservice import TargetService
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m = TargetService.get_default_macro_info_dict(); m.update(gender=1.0, muscle=0.6, height=0.6)
    bm = HumanService.create_human(scale=0.1, macro_detail_dict=m)
    HumanService.add_builtin_rig(bm, 'game_engine')
    rig = bm.parent; bpy.data.objects.remove(bm)
    rig.name = 'Rig'; rig.data.name = 'Rig'
    return rig

def rot3(m): return np.array([[m[i][j] for j in range(3)] for i in range(3)])

def rot_between(a, b):
    a = a / np.linalg.norm(a); b = b / np.linalg.norm(b); v = np.cross(a, b); c = float(np.dot(a, b))
    if c < -0.9999: return -np.eye(3)
    vx = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]]); return np.eye(3) + vx + vx @ vx / (1 + c)

class Retarget:
    def __init__(self, rig):
        self.rig = rig; self.bones = rig.data.bones
        self.order = [b.name for b in rig.data.bones]            # parents before children
        self.rest = {b.name: rot3(b.matrix_local) for b in self.bones}
        self.rest_pos = {b.name: np.array(b.head_local) for b in self.bones}
        self.rest_dir = {b.name: np.array(b.tail_local - b.head_local) for b in self.bones}
        pel = self.rest_pos['pelvis']; ank = self.rest_pos['foot_l']
        self.hip_h = pel[2] - ank[2]

    def solve(self, clip, frames, in_place=True, keep_z=True, heading=None):
        """World-delta retarget. Returns per-frame {bone: local basis quaternion} + pelvis basis location."""
        src0 = clip['rest_dir']; asf = clip['asf']
        align = {}
        for t, s in MAP.items():
            sd = src0[SRC_DIR.get(s, s)]
            align[t] = rot_between(self.rest_dir[t], sd) @ self.rest[t]
        src_hip_h = None
        fr = [clip['frames'][i] for i in frames]
        # source leg length for scaling root translation
        f0 = clip['frames'][0]
        src_leg = np.linalg.norm(f0['lfemur'][1] - f0['ltibia'][1]) + np.linalg.norm(f0['ltibia'][1] - f0['lfoot'][1])
        tgt_leg = np.linalg.norm(self.rest_pos['thigh_l'] - self.rest_pos['calf_l']) + np.linalg.norm(self.rest_pos['calf_l'] - self.rest_pos['foot_l'])
        scale = tgt_leg / src_leg
        # facing: rotate around Z so the subject faces -Y
        Hz = np.eye(3)
        if heading is not None:
            Hz = np.array([[math.cos(heading), -math.sin(heading), 0], [math.sin(heading), math.cos(heading), 0], [0, 0, 1]])
        root0 = fr[0]['root'][1]
        out = []
        ground = min(min(f['ltoes'][1][2], f['rtoes'][1][2]) for f in fr)
        for f in fr:
            world = {}; basis = {}
            for b in self.order:
                pb = self.bones[b]; par = pb.parent.name if pb.parent else None
                if b in MAP:
                    world[b] = Hz @ f[MAP[b]][0] @ align[b]
                elif par in world:
                    world[b] = world[par] @ (self.rest[par].T @ self.rest[b])   # follow parent rigidly
                else:
                    world[b] = self.rest[b]
                rel_rest = self.rest[par].T @ self.rest[b] if par else self.rest[b]
                parent_w = world[par] if par else np.eye(3)
                B = rel_rest.T @ parent_w.T @ world[b]
                basis[b] = Matrix(B.tolist()).to_quaternion()
            pos = Hz @ (f['root'][1] - root0) * scale
            hz = (f['root'][1][2] - ground) * scale
            if in_place: pos[0] = pos[1] = 0.0
            target = np.array([pos[0], pos[1], hz if keep_z else self.rest_pos['pelvis'][2]])
            loc = self.rest['pelvis'].T @ (target - self.rest_pos['pelvis'])
            out.append((basis, Vector(loc.tolist())))
        return out

# ============================================================================ clip analysis
def series(clip, joint, axis):
    return np.array([f[joint][1][axis] for f in clip['frames']])

def heading_of(clip, a, b):
    """Angle that rotates the subject's average facing in [a,b) onto -Y (from hip orientation)."""
    vs = []
    for f in clip['frames'][a:b]:
        left = f['lfemur'][1] - f['rfemur'][1] if False else f['lclavicle'][1] - f['rclavicle'][1]
        fwd = np.cross(left, np.array([0, 0, 1.0]))        # facing = left x up
        vs.append(fwd[:2])
    v = np.mean(vs, axis=0); ang = math.atan2(v[1], v[0])
    return (-math.pi / 2) - ang

def travel_heading(clip, a, b):
    d = clip['frames'][b - 1]['root'][1] - clip['frames'][a]['root'][1]
    return (-math.pi / 2) - math.atan2(d[1], d[0])

def gait_cycle(clip, a=None, b=None, foot='ltoes'):
    """Find one gait cycle near the middle: consecutive maxima of the foot's forward offset from the root."""
    n = len(clip['frames']); a = a or int(n * 0.15); b = b or int(n * 0.85)
    h = travel_heading(clip, a, b)
    Hz = np.array([[math.cos(h), -math.sin(h)], [math.sin(h), math.cos(h)]])
    rel = np.array([(Hz @ (f[foot][1] - f['root'][1])[:2])[1] * -1 for f in clip['frames']])   # forward = -Y
    peaks = [i for i in range(a + 1, b - 1) if rel[i] > rel[i - 1] and rel[i] >= rel[i + 1] and rel[i] > np.percentile(rel[a:b], 70)]
    peaks = [p for i, p in enumerate(peaks) if i == 0 or p - peaks[i - 1] > 8]
    if len(peaks) < 2: return a, min(b, a + 36), h
    mid = len(peaks) // 2 - 1 if len(peaks) > 2 else 0
    s, e = peaks[mid], peaks[mid + 1]
    return s, e, h

def speed_over(clip, a, b):
    d = clip['frames'][b]['root'][1] - clip['frames'][a]['root'][1]
    return float(np.linalg.norm(d[:2]) / max(1e-3, (b - a) / FPS))

def hand_peaks(clip, hand):
    p = np.array([f[hand][1] - f['thorax'][1] for f in clip['frames']]); ext = np.linalg.norm(p, axis=1)
    pk = [i for i in range(3, len(ext) - 3) if ext[i] == ext[i - 3:i + 4].max() and ext[i] > np.percentile(ext, 85)]
    return [i for j, i in enumerate(pk) if j == 0 or i - pk[j - 1] > 8], p

# ============================================================================ build actions
def bake_action(rig, rt, name, samples, loop=False, blend_loop=0):
    """samples: list of (basis dict, pelvis loc). blend_loop: frames over which the end is crossfaded into the start."""
    if loop and blend_loop:
        n = len(samples); k = min(blend_loop, n // 3)
        for i in range(k):
            t = (i + 1) / (k + 1); j = n - k + i
            b0, l0 = samples[j]; b1, l1 = samples[i]
            samples[j] = ({bn: b0[bn].slerp(b1[bn], t) for bn in b0}, l0.lerp(l1, t))
    act = bpy.data.actions.new(name); act.use_fake_user = True
    rig.animation_data.action = act
    for fi, (basis, loc) in enumerate(samples):
        for bn, q in basis.items():
            pb = rig.pose.bones[bn]; pb.rotation_mode = 'QUATERNION'
            if fi > 0:
                prev = pb.rotation_quaternion
                if prev.dot(q) < 0: q = -q                     # keep quaternion continuity
            pb.rotation_quaternion = q; pb.keyframe_insert('rotation_quaternion', frame=fi + 1)
        pp = rig.pose.bones['pelvis']; pp.location = loc; pp.keyframe_insert('location', frame=fi + 1)
    if loop:   # close the loop exactly
        for bn in samples[0][0]:
            rig.pose.bones[bn].rotation_quaternion = samples[0][0][bn]; rig.pose.bones[bn].keyframe_insert('rotation_quaternion', frame=len(samples) + 1)
        rig.pose.bones['pelvis'].location = samples[0][1]; rig.pose.bones['pelvis'].keyframe_insert('location', frame=len(samples) + 1)
    tr = rig.animation_data.nla_tracks.new(); tr.name = name; tr.strips.new(name, 1, act); tr.mute = True
    rig.animation_data.action = None
    return len(samples) / FPS

def pose_samples(rt, poses, frames):
    """Procedural fallback for rare actions: poses(t)-> {bone: (x,y,z) armature-space euler}; same conventions as mocap output."""
    out = []
    for fi in range(frames):
        t = fi / max(1, frames - 1); P = poses(t); world = {}; basis = {}
        for b in rt.order:
            pb = rt.bones[b]; par = pb.parent.name if pb.parent else None
            e = P.get(b)
            rel_rest = rt.rest[par].T @ rt.rest[b] if par else rt.rest[b]
            pw = world[par] if par else np.eye(3)
            own = rot3(Euler(e, 'XYZ').to_matrix()) if e else np.eye(3)
            world[b] = own @ pw @ rel_rest if par else own @ rt.rest[b]
            basis[b] = Matrix((rel_rest.T @ pw.T @ world[b]).tolist()).to_quaternion()
        loc = P.get('_loc', (0, 0, 0))
        out.append((basis, Vector((rt.rest['pelvis'].T @ np.array(loc)).tolist())))
    return out

def main():
    rig = make_reference_rig(); rig.animation_data_create(); rt = Retarget(rig)
    meta = {'speeds': {}, 'loops': [], 'events': {}, 'hip_height': float(rt.rest_pos['pelvis'][2])}
    cache = {}
    def clip(t):
        if t not in cache: cache[t] = load_clip(t)
        return cache[t]
    def cycle(name, trial, foot='ltoes', a=None, b=None, mirror_speed=False, face=False):
        c = clip(trial); s, e, h = gait_cycle(c, a, b, foot)
        if face: h = heading_of(c, s, e)   # sideways/backwards gaits: keep the body (not the travel) facing forward
        samples = rt.solve(c, range(s, e), in_place=True, heading=h)
        meta['speeds'][name] = round(speed_over(c, s, e) * (np.linalg.norm(rt.rest_pos['thigh_l'] - rt.rest_pos['foot_l']) / max(1e-3, np.linalg.norm(c['frames'][0]['lfemur'][1] - c['frames'][0]['lfoot'][1]))), 3)
        meta['loops'].append(name); bake_action(rig, rt, name, samples, loop=True, blend_loop=3)
        print('CLIP', name, trial, s, e, 'speed', meta['speeds'][name], flush=True)
    def window(name, trial, a, b, loop=False, blend=8, heading=None, in_place=True):
        c = clip(trial); n = len(c['frames']); a = max(0, min(a, n - 2)); b = max(a + 2, min(b, n))
        h = heading if heading is not None else heading_of(c, a, b)
        samples = rt.solve(c, range(a, b), in_place=in_place, heading=h)
        if loop: meta['loops'].append(name)
        d = bake_action(rig, rt, name, samples, loop=loop, blend_loop=blend if loop else 0)
        print('CLIP', name, trial, a, b, '%.2fs' % d, flush=True)
        return samples
    S = FPS
    # ---------------- locomotion (gait cycles, in place; speeds recorded to match playback to movement)
    cycle('walk', '16_15'); cycle('run', '16_35'); cycle('sprint', '16_55'); cycle('crouch_walk', '136_09', a=90, b=270)
    cycle('crouch_back', '136_11', a=60, b=315, face=True); cycle('strafe', '69_42', a=20, b=130, face=True)
    cycle('crawl', '111_03', a=75, b=285); cycle('push', '81_05', a=165, b=300)
    cycle('injured_walk', '77_19'); cycle('sneak', '17_03')
    # backwards/strafe from the 'navigate' take: pick segments by velocity direction relative to facing
    c = clip('09_12'); n = len(c['frames'])
    vel = [c['frames'][min(n - 1, i + 6)]['root'][1] - c['frames'][i]['root'][1] for i in range(n)]
    fwd = []
    for i, f in enumerate(c['frames']):
        left = f['lclavicle'][1] - f['rclavicle'][1]; fw = np.cross(left, np.array([0, 0, 1.0])); fw /= max(1e-6, np.linalg.norm(fw))
        v = vel[i][:2]; fwd.append((np.dot(fw[:2], v), np.dot(left[:2] / max(1e-6, np.linalg.norm(left[:2])), v)))
    back = [i for i, (f, s) in enumerate(fwd) if f < -0.08 and abs(s) < 0.05]
    if len(back) > 40:
        a = back[len(back) // 2 - 20]; window('walk_back', '09_12', a, a + 36, loop=True, blend=6)
    # ---------------- idles & social
    window('idle', '82_08', 0, 6 * S, loop=True, blend=20)
    window('guard_idle', '141_20', S, 7 * S, loop=True, blend=20)
    window('lean', '40_10', S, 8 * S, loop=True, blend=20)
    window('talk', '18_08', S, 7 * S, loop=True, blend=20)
    window('work', '13_20', 2 * S, 6 * S, loop=True, blend=14)
    # ---------------- stealth / crouch idle: lowest-hip window of the ducking take
    c = clip('139_09'); hz = series(c, 'root', 2); lo = int(np.argmin(hz))
    window('crouch_idle', '139_09', lo - S // 2, lo + S // 2, loop=True, blend=10)
    window('dodge', '77_09', max(0, int(np.argmin(series(clip('77_09'), 'head', 2))) - 12), int(np.argmin(series(clip('77_09'), 'head', 2))) + 14)
    # ---------------- jumps
    c = clip('16_01'); hz = series(c, 'root', 2); apex = int(np.argmax(hz))
    window('jump', '16_01', apex - 18, apex)
    window('fall', '16_01', apex - 2, apex + 4, loop=True, blend=2)
    land = apex + int(np.argmin(hz[apex:apex + S]))
    window('land', '16_01', land - 3, land + 15)
    c = clip('40_07'); hz = series(c, 'root', 2); pk = int(np.argmax(hz))
    window('vault', '40_07', pk - 16, pk + 14)
    # ---------------- ladder climb (cycle on hand height)
    c = clip('143_37'); hy = np.array([f['lhand'][1][2] - f['root'][1][2] for f in c['frames']])
    pk = [i for i in range(22, 62) if hy[i] == hy[max(0, i - 6):i + 7].max()]
    a0, a1 = (pk[0], pk[1]) if len(pk) >= 2 and pk[1] - pk[0] > 8 else (24, 56)
    samples = rt.solve(c, range(a0, a1), in_place=True, keep_z=False, heading=heading_of(c, a0, a1))
    meta['loops'].append('climb'); bake_action(rig, rt, 'climb', samples, loop=True, blend_loop=4)
    sc = np.linalg.norm(rt.rest_pos['thigh_l'] - rt.rest_pos['foot_l']) / max(1e-3, np.linalg.norm(c['frames'][0]['lfemur'][1] - c['frames'][0]['lfoot'][1]))
    meta['speeds']['climb'] = round(abs(c['frames'][a1]['root'][1][2] - c['frames'][a0]['root'][1][2]) / ((a1 - a0) / FPS) * sc, 3)
    print('CLIP climb', a0, a1, pk, flush=True)
    # ---------------- boxing: guard idle, block, punches classified by hand and path
    for trial in ('13_17', '14_01'):
        c = clip(trial); h = heading_of(c, 0, len(c['frames']))
        if 'fight_idle' not in meta['loops']:
            sp = np.array([np.linalg.norm(c['frames'][min(i + 1, len(c['frames']) - 1)]['lhand'][1] - f['lhand'][1]) + np.linalg.norm(c['frames'][min(i + 1, len(c['frames']) - 1)]['rhand'][1] - f['rhand'][1]) for i, f in enumerate(c['frames'])])
            calm = int(np.argmin(np.convolve(sp, np.ones(40) / 40, mode='same')[40:-40])) + 40
            window('fight_idle', trial, calm - 20, calm + 20, loop=True, blend=10, heading=h)
            window('block', trial, calm - 6, calm + 6, loop=True, blend=4, heading=h)
        for hand, kinds in (('lhand', ('jab',)), ('rhand', ('cross', 'hook', 'uppercut'))):
            pks, rel = hand_peaks(c, hand)
            for p in pks:
                a, b = p - 9, p + 12
                if a < 0 or b >= len(c['frames']): continue
                v = rel[p] - rel[a]
                kind = kinds[0]
                if hand == 'rhand':
                    if v[2] > 0.18: kind = 'uppercut'
                    elif abs(v[0]) > abs(v[1]) * 1.2: kind = 'hook'
                    else: kind = 'cross'
                if kind in meta['events']: continue
                window(kind, trial, a, b, heading=h)
                meta['events'][kind] = {'impact': round(9 / FPS, 3)}
    for k in ('jab', 'cross', 'hook', 'uppercut'):
        if k not in meta['events']: print('WARN no', k)
    # ---------------- sitting, picking up, getting up
    window('sit_down', '113_15', 38, 92); window('stand_up', '113_15', 132, 186)
    window('sit', '114_05', 0, 300, loop=True, blend=24)
    c = clip('26_09'); hz = series(c, 'rhand', 2); lo = int(np.argmin(hz))
    window('pickup', '26_09', lo - 18, lo + 18); meta['events']['pickup'] = {'grab': round(18 / FPS, 3)}
    window('interact', '26_09', lo - 10, lo + 10); meta['events']['interact'] = {'use': round(10 / FPS, 3)}
    c = clip('140_08'); hz = series(c, 'root', 2); n = len(hz)
    rise = int(np.argmax(hz > hz.min() + 0.05)); up = int(np.argmax(hz > hz.max() - 0.03))
    window('getup', '140_08', max(0, rise - 6), min(n, up + 8))
    gs = rt.solve(c, range(max(0, rise - 6), min(n, up + 8)), in_place=True, heading=heading_of(c, max(0, rise - 6), min(n, up + 8)))
    bake_action(rig, rt, 'knockdown', list(reversed(gs))[::2] + [gs[0]] * 6)
    down = rt.solve(c, range(max(0, rise - 20), max(1, rise - 4)), in_place=True, heading=heading_of(c, 0, rise))
    meta['loops'].append('down'); bake_action(rig, rt, 'down', down, loop=True, blend_loop=6)
    meta['loops'].append('sleep'); bake_action(rig, rt, 'sleep', down, loop=True, blend_loop=6)
    # ---------------- procedural (rare actions without a matching capture), same skeleton conventions
    def aim(chain):
        """[(bone, want_dir), ...] parent-first -> armature-space eulers that point each bone along want_dir
        (armature space: character faces -Y, its left is +X, up is +Z)."""
        out = {}; acc = Matrix.Identity(3)
        for b, want in chain:
            cur_dir = acc @ Vector(rt.rest_dir[b].tolist()).normalized()
            q = cur_dir.rotation_difference(Vector(want).normalized()); out[b] = tuple(q.to_euler('XYZ')); acc = q.to_matrix() @ acc
        return out
    def P(fn, frames, name, loop=False, raw=None):
        # the rig's rest arms hang in an A-pose, so arm swings about the forward (Y) axis were authored with the wrong sign
        flip = lambda t: {**{k: ((v[0], -v[1], v[2]) if k[:-2] in ('upperarm', 'lowerarm') else v) for k, v in fn(t).items()}, **(raw or {})}
        bake_action(rig, rt, name, pose_samples(rt, flip, frames), loop=loop, blend_loop=0)
        if loop: meta['loops'].append(name)
    arms_down = {'upperarm_l': (0, -0.75, 0), 'upperarm_r': (0, 0.75, 0)}
    def m(*ds):
        o = {}
        for d in ds:
            for k, v in d.items(): o[k] = tuple(a + b for a, b in zip(o.get(k, (0, 0, 0)), v)) if k != '_loc' else v
        return o
    sn = lambda t, f=1.0: math.sin(t * 2 * math.pi * f)
    P(lambda t: m(arms_down, {'upperarm_l': (0, 1.6, 0), 'upperarm_r': (0, -1.6, 0), 'lowerarm_l': (0, 0.9, 0), 'lowerarm_r': (0, -0.9, 0)}), 24, 'surrender', loop=True)
    P(lambda t: {'spine_03': (-0.05, 0, 0), 'head': (0.3, 0, 0)}, 24, 'cuffed', loop=True,
      raw={**aim([('upperarm_l', (0.18, 0.4, -0.9)), ('lowerarm_l', (-0.8, 0.3, -0.5))]), **aim([('upperarm_r', (-0.18, 0.4, -0.9)), ('lowerarm_r', (0.8, 0.3, -0.5))])})
    P(lambda t: m(arms_down, {'upperarm_l': (0, 0, 0), 'head': (0.15, 0, -0.35)}), 48, 'radio', loop=True,
      raw=aim([('upperarm_r', (0.3, -0.45, -0.84)), ('lowerarm_r', (0.5, -0.3, 0.81))]))
    P(lambda t: m(arms_down, {'upperarm_r': (0, -0.5 - 1.2 * math.sin(t * math.pi), 0), 'lowerarm_r': (-0.4 + 0.3 * sn(t, 3), 0, 0)}), 30, 'wave')
    P(lambda t: m(arms_down, {'upperarm_l': (-2.4, 0.5, 0), 'upperarm_r': (-2.4, -0.5, 0), 'lowerarm_l': (-1.5 - 0.3 * sn(t), 0, 0), 'lowerarm_r': (-1.5 - 0.3 * sn(t, 1) , 0, 0), 'head': (0.3, 0, 0)}), 36, 'shower', loop=True)
    P(lambda t: m(arms_down, {'pelvis': (math.pi / 2 - 0.22 - 0.1 * max(0, sn(t)), 0, 0), '_loc': (0, 0, -0.75 + 0.14 * max(0, sn(t))), 'upperarm_l': (-1.5, 0.75, 0), 'upperarm_r': (-1.5, -0.75, 0), 'lowerarm_l': (-0.9 * (1 - max(0, sn(t))), 0, 0), 'lowerarm_r': (-0.9 * (1 - max(0, sn(t))), 0, 0)}), 36, 'pushup', loop=True)
    P(lambda t: m(arms_down, {'pelvis': (-math.pi / 2, 0, 0), '_loc': (0, 0, -0.35), 'upperarm_l': (-1.57, 0.75, 0), 'upperarm_r': (-1.57, -0.75, 0), 'lowerarm_l': (-1.3 * (1 - max(0, sn(t))), 0, 0), 'lowerarm_r': (-1.3 * (1 - max(0, sn(t))), 0, 0), 'thigh_l': (0.3, 0, 0), 'thigh_r': (0.3, 0, 0), 'calf_l': (1.5, 0, 0), 'calf_r': (1.5, 0, 0)}), 48, 'bench', loop=True)
    P(lambda t: m(arms_down, {'pelvis': (math.pi / 2 - 0.3, 0, 0), '_loc': (0, 0, -0.55), 'upperarm_l': (-2.6 - 0.7 * sn(t), 0.75, 0), 'upperarm_r': (-2.6 + 0.7 * sn(t), -0.75, 0), 'thigh_l': (-0.3 * sn(t, 2), 0, 0), 'thigh_r': (0.3 * sn(t, 2), 0, 0), 'head': (-0.9, 0, 0)}), 40, 'swim', loop=True)
    P(lambda t: m(arms_down, {'upperarm_l': (-2.5 * (1 - t) - 0.3, 0.6, 0), 'upperarm_r': (-2.5 * (1 - t) - 0.3, -0.6, 0), 'lowerarm_l': (-0.5 * (1 - t), 0, 0), 'lowerarm_r': (-0.5 * (1 - t), 0, 0), 'thigh_l': (-1.4 * math.sin(t * math.pi), 0, 0), 'calf_l': (1.6 * math.sin(t * math.pi), 0, 0), 'thigh_r': (-0.5 * math.sin(t * math.pi), 0, 0), 'calf_r': (1.0 * math.sin(t * math.pi), 0, 0), 'spine_01': (0.4 * math.sin(t * math.pi), 0, 0)}), 28, 'mantle')
    P(lambda t: m(arms_down, {'spine_02': (-0.35 * math.sin(t * math.pi), 0, 0.2 * math.sin(t * math.pi)), 'head': (-0.45 * math.sin(t * math.pi), 0.25 * math.sin(t * math.pi), 0), 'upperarm_l': (0, 0.5 * math.sin(t * math.pi), 0), 'upperarm_r': (0, -0.5 * math.sin(t * math.pi), 0)}), 14, 'hit')
    P(lambda t: m(arms_down, {'spine_01': (-0.5 * math.sin(t * math.pi), 0, 0), 'upperarm_l': (0, 0.9 * math.sin(t * math.pi), 0), 'upperarm_r': (0, -0.9 * math.sin(t * math.pi), 0), 'thigh_r': (-0.5 * math.sin(t * math.pi), 0, 0)}), 20, 'stagger')
    # bag work reuses the boxing take; sitting-to-eat reuses the sit loop with an arm layer
    for src, dst in (('fight_idle', 'bag'), ('sit', 'sit_eat')):
        if src in bpy.data.actions:
            a2 = bpy.data.actions[src].copy(); a2.name = dst; a2.use_fake_user = True
            tr = rig.animation_data.nla_tracks.new(); tr.name = dst; tr.strips.new(dst, 1, a2); tr.mute = True
            meta['loops'].append(dst)
    meta['loops'] = sorted(set(meta['loops']))
    # ---------------- export the shared library
    bpy.ops.object.select_all(action='DESELECT'); rig.select_set(True); bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format='GLB', use_selection=True, export_animations=True, export_animation_mode='NLA_TRACKS',
                              export_force_sampling=True, export_optimize_animation_size=True, export_def_bones=False, export_skins=True, export_yup=True)
    json.dump(meta, open(OUT_META, 'w'), indent=1)
    print('EXPORTED', OUT_GLB, os.path.getsize(OUT_GLB) // 1024, 'KB', len(rig.animation_data.nla_tracks), 'clips', flush=True)

main()
