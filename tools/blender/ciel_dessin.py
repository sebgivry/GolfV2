"""Nuages du style dessin : cumulus modelés en 3D, éclairés par le soleil du jeu, rendus en panorama par Cycles.

    PROJET=<dossier du projet> [LARGEUR=6144] blender --background --factory-startup --python-exit-code 3 --python tools/blender/ciel_dessin.py

Écrit assets/ciel/nuages_dessin.png : R = lumière du nuage, V = opacité. Colonnes : azimut (milieu = vers le fond du jeu,
-Z), lignes : hauteur de 60 degrés (haut) à 0 (bas). Le dégradé du ciel est peint par game/world/sky_dessin.gdshader.
Aucune ressource externe.
"""
import math
import os
import random

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

W = int(os.environ.get('LARGEUR', '6144'))
H = W // 6
SORTIE = os.path.join(os.environ['PROJET'], 'assets', 'ciel', 'nuages_dessin.png')
SOLEIL = Vector((-0.7018, 0.5848, 0.4067))  # look.gdshaderinc, SUN_DIR, dans le repère de Blender (x, -z, y)

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
rnd = random.Random(7)
mat = bpy.data.materials.new('nuage')
if not mat.node_tree:
    mat.use_nodes = True
b = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
b.inputs['Base Color'].default_value = (0.93, 0.93, 0.93, 1)
b.inputs['Roughness'].default_value = 1.0
b.inputs['Specular IOR Level'].default_value = 0.0


def boule(n):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=n, radius=1.0)
    bm.verts.index_update()
    r = np.array([v.co for v in bm.verts]), np.array([[v.index for v in f.verts] for f in bm.faces])
    bm.free()
    return r


BOULES = {3: boule(3), 4: boule(4)}


def cumulus(az, ht, larg, haut, graine):
    """az, ht : degrés ; larg, haut : taille en degrés. Boules empilées, base plate, gros bourgeons au centre."""
    r = random.Random(graine)
    D = 100.0
    u = D * math.pi / 180
    boules = []
    tours = [(r.uniform(-0.28, 0.28), r.uniform(0.75, 1.0))] + [(r.uniform(-0.85, 0.85), r.uniform(0.35, 0.75)) for _ in range(r.randint(2, 4))]
    for x0, k in tours:
        h = haut * k
        rr = larg * 0.17 * (0.6 + 0.6 * k)
        n = max(2, int(h / (rr * 0.75)))
        for i in range(n):
            t = i / n
            boules.append((x0 * larg * 0.5 + r.uniform(-.3, .3) * rr, r.uniform(-.5, .5) * rr, t * h, rr * (1.0 - 0.42 * t) * r.uniform(0.85, 1.15)))
    for i in range(int(larg / haut * 5) + 5):
        t = (i + r.random()) / (int(larg / haut * 5) + 5) * 2 - 1
        boules.append((t * larg * 0.5, r.uniform(-.06, .06) * larg, r.uniform(0.0, 0.08) * haut, larg * 0.085 * (1.15 - 0.75 * abs(t)) * r.uniform(0.8, 1.25)))
    petits = []
    for x, y, z, q in boules:
        for _ in range(16):
            a, e = r.uniform(0, 6.28), math.asin(r.uniform(-0.1, 1))
            d = Vector((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e)))
            petits.append((x + d.x * q * 0.86, y + d.y * q * 0.86, z + d.z * q * 0.86, q * r.uniform(0.30, 0.62)))
    vs, fs, nv = [], [], 0
    for x, y, z, q in boules + petits:
        bv, bf = BOULES[3 if q < larg * .06 else 4]
        vs.append(bv * (q * u, q * u, q * u * 0.95) + (x * u, y * u, z * u))
        fs.append(bf + nv)
        nv += len(bv)
    me = bpy.data.meshes.new('n')
    me.from_pydata(np.concatenate(vs).tolist(), [], np.concatenate(fs).tolist())
    ob = bpy.data.objects.new('nuage', me)
    sc.collection.objects.link(ob)
    m = ob.modifiers.new('r', 'REMESH')
    m.mode = 'VOXEL'
    m.voxel_size = max(0.16, larg * u / 260)
    s = ob.modifiers.new('s', 'SMOOTH')
    s.iterations, s.factor = 2, 0.5
    me2 = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    ob.modifiers.clear()
    ob.data = me2
    pas = larg * u * 0.030
    g = Vector((graine * 3.7, graine * 1.3, 0))
    co = [v.co.copy() for v in me2.vertices]
    no = [v.normal.copy() for v in me2.vertices]
    for v, c, n in zip(me2.vertices, co, no):
        k = noise.noise(c / pas * 0.5 + g) * 0.75 + noise.noise(c / pas * 1.25 + g) * 0.32
        c = c + n * k * pas * 0.35
        if c.z < 0:
            c.z *= 0.42  # base aplatie
        v.co = c
    for p in me2.polygons:
        p.use_smooth = True
    me2.materials.append(mat)
    a, e = math.radians(az), math.radians(ht)
    q = D * math.cos(e)
    ob.matrix_world = Matrix.Translation((math.sin(a) * q, math.cos(a) * q, D * math.sin(e))) @ Matrix.Rotation(-a, 4, 'Z')


k = 0
# Au loin, au ras de l'horizon : une rangée de petits cumulus, en groupes
a = -180.0
while a < 178:
    g = rnd.uniform(9, 22)
    cumulus(a + g / 2, rnd.uniform(2.0, 5.5), g, g * rnd.uniform(0.30, 0.50), 100 + k)
    a += g * rnd.uniform(0.95, 1.7)
    k += 1
# À mi-hauteur : de beaux nuages espacés
a = -172.0
while a < 168:
    g = rnd.uniform(26, 46)
    cumulus(a + g / 2, rnd.uniform(9, 17), g, g * rnd.uniform(0.40, 0.58), 200 + k)
    a += g + rnd.uniform(6, 24)
    k += 1
# Plus haut : quelques-uns
a = -160.0
while a < 150:
    g = rnd.uniform(12, 20)
    cumulus(a + g / 2, rnd.uniform(40, 48), g, g * rnd.uniform(0.40, 0.55), 300 + k)
    a += g + rnd.uniform(38, 75)
    k += 1
print('total', k, 'nuages')

sol = bpy.data.objects.new('Soleil', bpy.data.lights.new('Soleil', 'SUN'))
sol.data.energy = 1.7
sol.data.angle = math.radians(6)
sol.rotation_euler = SOLEIL.to_track_quat('Z', 'Y').to_euler()
sc.collection.objects.link(sol)
sc.world = bpy.data.worlds.new('ciel')
if not sc.world.node_tree:
    sc.world.use_nodes = True
fond = next(n for n in sc.world.node_tree.nodes if n.type == 'BACKGROUND')
fond.inputs[0].default_value = (1, 1, 1, 1)
fond.inputs[1].default_value = 1.0
# Ciel plus clair d'en haut : les bourgeons gardent du relief même à contre-jour
arbre = sc.world.node_tree
geo, sep, rampe = (arbre.nodes.new(t) for t in ('ShaderNodeTexCoord', 'ShaderNodeSeparateXYZ', 'ShaderNodeMapRange'))
rampe.inputs['From Min'].default_value, rampe.inputs['From Max'].default_value = -0.5, 1.0
rampe.inputs['To Min'].default_value, rampe.inputs['To Max'].default_value = 0.05, 1.25
arbre.links.new(geo.outputs['Generated'], sep.inputs[0])
arbre.links.new(sep.outputs['Z'], rampe.inputs['Value'])
arbre.links.new(rampe.outputs[0], fond.inputs[1])
cam = bpy.data.cameras.new('c')
cam.type = 'PANO'
for cible in (cam, getattr(cam, 'cycles', None)):
    if cible and hasattr(cible, 'panorama_type'):
        cible.panorama_type = 'EQUIRECTANGULAR'
        cible.latitude_min, cible.latitude_max = 0.0, math.radians(60)
        cible.longitude_min, cible.longitude_max = -math.pi, math.pi
        break
oc = bpy.data.objects.new('c', cam)
oc.rotation_euler = (math.pi / 2, 0, 0)  # regarde vers +Y
sc.collection.objects.link(oc)
sc.camera = oc
sc.render.engine = 'CYCLES'
pr = bpy.context.preferences.addons['cycles'].preferences
pr.compute_device_type = 'OPTIX'
pr.get_devices()
for d in pr.devices:
    d.use = d.type == 'OPTIX'
sc.cycles.device = 'GPU'
sc.cycles.samples = 96
sc.cycles.use_denoising = True
sc.cycles.max_bounces = sc.cycles.diffuse_bounces = 6
sc.render.film_transparent = True
sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = W, H, 100
sc.view_settings.view_transform = 'Raw'
sc.render.image_settings.file_format = 'OPEN_EXR'
sc.render.image_settings.color_mode = 'RGBA'
tmp = os.path.join(bpy.app.tempdir, 'nuages.exr')
sc.render.filepath = tmp
bpy.ops.render.render(write_still=True)
im = bpy.data.images.load(tmp)
px = np.empty(W * H * 4, np.float32)
im.pixels.foreach_get(px)
px = px.reshape(H, W, 4)
al, lu = px[..., 3], px[..., 0]


def flou(x, s):
    """Gaussien ; l'image fait le tour en largeur."""
    e = int(4 * s)
    x = np.pad(x, ((e, e), (0, 0)), 'edge')
    fy, fx = np.fft.fftfreq(x.shape[0])[:, None], np.fft.rfftfreq(x.shape[1])[None]
    return np.fft.irfft2(np.fft.rfft2(x) * np.exp(-2 * (math.pi * s) ** 2 * (fy ** 2 + fx ** 2)), x.shape)[e:-e]


f = W / 6144
# Couleur étendue hors du nuage (pas de liseré), bords adoucis : comme peints au pinceau
lu_e = flou(lu, 5 * f) / np.maximum(flou(al, 5 * f), 1e-3)
lu = np.where(al > 0.98, lu, lu_e)
lu = 0.75 * lu + 0.25 * flou(lu, 5 * f)
doux = flou(al, 4.0 * f)
doux = 0.6 * doux + 0.4 * flou(al, 12 * f)
doux = np.clip((doux - 0.12) / 0.70, 0, 1)
doux = doux * doux * (3 - 2 * doux)
print('lumière', [round(float(np.percentile(lu[al > .9], q)), 3) for q in (2, 25, 50, 75, 98)], 'couvert', round(float(al.mean()), 3))
lo, hi = np.percentile(lu[al > .9], (2, 97))
out = np.ones((H, W, 4), np.float32)
out[..., 0], out[..., 1], out[..., 2] = np.clip((lu - lo) / (hi - lo), 0, 1), doux, 0
o = bpy.data.images.new('nuages_dessin', W, H, alpha=False)
o.colorspace_settings.name = 'Non-Color'
o.pixels.foreach_set(out.reshape(-1))
o.filepath_raw = SORTIE
o.file_format = 'PNG'
o.save()
print('écrit', SORTIE, os.path.getsize(SORTIE))