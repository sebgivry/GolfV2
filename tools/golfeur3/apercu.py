# Images de contrôle du golfeur rond : blender --background golfeur.blend --python apercu.py -- sortie.png [T] [tête]
# « T » : pose de repos ; sinon adresse, sommet, impact, fin. « tete » : gros plan du visage.
import bpy, sys, math
import numpy as np
from mathutils import Vector
a = sys.argv[sys.argv.index('--') + 1:]
out, opts = a[0], a[1:]
sc = bpy.context.scene
for e in ('BLENDER_EEVEE', 'BLENDER_EEVEE_NEXT'):
    try: sc.render.engine = e; break
    except TypeError: pass
w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
bg = next(n for n in w.node_tree.nodes if n.type == 'BACKGROUND'); bg.inputs[0].default_value = (.55, .68, .85, 1); bg.inputs[1].default_value = .8
def sun(rot, e, c):
    l = bpy.data.lights.new('s', 'SUN'); l.energy = e; l.color = c; l.angle = .15
    o = bpy.data.objects.new('s', l); o.rotation_euler = [math.radians(v) for v in rot]; sc.collection.objects.link(o)
sun((50, 10, 40), 3.2, (1, .94, .84))
bpy.ops.mesh.primitive_plane_add(size=12); pl = bpy.context.object
m = bpy.data.materials.new('p'); m.use_nodes = True
next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED').inputs['Base Color'].default_value = (.17, .40, .09, 1); pl.data.materials.append(m)
cam = bpy.data.objects.new('c', bpy.data.cameras.new('c')); sc.collection.objects.link(cam); sc.camera = cam
sc.view_settings.view_transform = 'Standard'
T = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
W, H = 420, 520
sc.render.resolution_x, sc.render.resolution_y = W, H
def shot(tgt, d, dist, lens=60):
    d = Vector(d).normalized(); cam.data.lens = lens
    cam.location = Vector(tgt) + d * dist; cam.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
    sc.render.filepath = out + '.tmp.png'; bpy.ops.render.render(write_still=True)
    im = bpy.data.images.load(sc.render.filepath); px = np.zeros(W * H * 4, np.float32); im.pixels.foreach_get(px)
    bpy.data.images.remove(im); return px.reshape(H, W, 4)
rows = []
if 'T' in opts or 'tete' in opts:
    T.data.pose_position = 'REST'; pl.location.z = -.046
    zt = T.data.bones['mixamorig:Head'].head_local.z
    views = [(0, -1, .1), (.8, -1, .15), (1, 0, .05), (-.7, 1, .25)]
    if 'T' in opts: rows.append([shot((0, 0, .82), v, 3.9) for v in views])
    if 'tete' in opts: rows.append([shot((0, 0, zt + .18), v, 1.35) for v in views])
else:
    for v in ((1, 0, .12), (-.25, -1, .25), (1, -1, .25)):
        r = []
        for f in (0, 50, 73, 92, 185):
            sc.frame_set(f); r.append(shot((.25, 0, .85), v, 4.3))
        rows.append(r)
sheet = np.concatenate([np.concatenate(r, axis=1) for r in rows[::-1]], axis=0)
im = bpy.data.images.new('o', sheet.shape[1], sheet.shape[0]); im.pixels.foreach_set(sheet.ravel()); im.filepath_raw = out; im.file_format = 'PNG'; im.save()
