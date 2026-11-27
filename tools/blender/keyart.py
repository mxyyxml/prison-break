# Key art: Malik behind cell bars, hard rim light. Renders splash (16:9) and icon (square) plates.
#   blender -b -P tools/blender/keyart.py -- <malik.glb> <out_dir>
import bpy, sys, os, math
from mathutils import Vector
argv = sys.argv[sys.argv.index('--') + 1:]
GLB, OUT = argv[0], argv[1]
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=GLB)
scn = bpy.context.scene
arm = next(o for o in scn.objects if o.type == 'ARMATURE')
if arm.animation_data is None: arm.animation_data_create()
act = bpy.data.actions.get('guard_idle') or bpy.data.actions.get('idle')
if act: arm.animation_data.action = act
scn.frame_set(20)
# bars
for i in range(-6, 7):
    bpy.ops.mesh.primitive_cylinder_add(radius=0.018, depth=3.2, location=(i * 0.13, -0.55, 1.6))
    o = bpy.context.active_object; m = bpy.data.materials.new('bar'); m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value = (0.05, 0.055, 0.06, 1); b.inputs['Metallic'].default_value = 1; b.inputs['Roughness'].default_value = 0.35
    o.data.materials.append(m)
bpy.ops.mesh.primitive_plane_add(size=6, location=(0, 0.9, 1.5), rotation=(math.pi / 2, 0, 0))
wall = bpy.context.active_object; wm = bpy.data.materials.new('wall'); wm.use_nodes = True
wm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.03, 0.035, 0.035, 1); wall.data.materials.append(wm)
def light(name, loc, energy, color, size=0.5):
    L = bpy.data.objects.new(name, bpy.data.lights.new(name, 'AREA')); L.data.energy = energy; L.data.color = color; L.data.size = size; L.location = loc
    L.rotation_euler = (Vector((0, 0, 1.7)) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); scn.collection.objects.link(L)
light('rim', (1.4, 0.8, 2.3), 260, (1.0, 0.55, 0.25), 0.6)
light('rim2', (-1.3, 0.7, 2.0), 120, (0.45, 0.6, 1.0), 0.6)
light('key', (0.6, -2.2, 2.2), 55, (1.0, 0.92, 0.85), 1.5)
w = bpy.data.worlds.new('w'); w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (0.004, 0.004, 0.005, 1); scn.world = w
cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); scn.collection.objects.link(cam); scn.camera = cam
scn.render.engine = 'CYCLES'; scn.cycles.samples = 48; scn.cycles.use_denoising = True; scn.view_settings.view_transform = 'AgX'; scn.view_settings.look = 'AgX - Punchy'
def shot(path, res, loc, target, lens):
    cam.location = loc; cam.data.lens = lens; cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    scn.render.resolution_x, scn.render.resolution_y = res; scn.render.filepath = path; bpy.ops.render.render(write_still=True)
shot(os.path.join(OUT, 'keyart_wide.png'), (1920, 1080), (-0.35, -2.6, 1.72), (-0.35, 0, 1.62), 55)
shot(os.path.join(OUT, 'keyart_face.png'), (512, 512), (0.0, -1.15, 1.73), (0, 0, 1.71), 75)
print('KEYART_DONE')
