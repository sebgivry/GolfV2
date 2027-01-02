"""Lumière précalculée (lumiere.png) d'un trou au style dessin, avec les arbres sculptés (arbres.py).

    godot --headless --path . --script res://tools/blender/hauteurs.gd -- 2 <prefixe> dessin
    PROJET=<dossier du projet> PREFIXE=<prefixe> blender --background --factory-startup \
        --python-exit-code 3 --python tools/blender/cuire_lumiere.py

Blender et numpy seulement (carte graphique si possible). Ne refait pas sol.png : cuire_trou.py s'en charge, et
appelle aussi poser_arbres(). R = part du soleil (ombres des arbres et du relief), V = part du ciel ; 25 cm par pixel.
"""
import json
import math
import os

import bpy
import numpy as np
from mathutils import Matrix, Vector

RES = 0.25
NOMS = ['feuillu', 'tremble', 'sapin_a', 'sapin_b', 'sapin_c', 'buisson', 'erable', 'feuillu_b', 'pin', 'pin_b', 'azalee']  # comme tree_models.gd
VERS_SOLEIL = (-0.7018, -0.5848, 0.4067)  # look.gdshaderinc, repère (x, y du trou, haut)


def mat_mat(nom):
    m = bpy.data.materials.new(nom)
    if not m.node_tree:
        m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    d = nt.nodes.new('ShaderNodeBsdfDiffuse')
    d.inputs['Color'].default_value = (0.8, 0.8, 0.8, 1)
    nt.links.new(d.outputs[0], nt.nodes.new('ShaderNodeOutputMaterial').inputs['Surface'])
    return m


def poser_arbres(racine, info):
    """Les arbres du jeu (arbres.glb, version moyenne) aux places exportées par hauteurs.gd."""
    avant = set(bpy.data.objects)
    for glb in ('arbres.glb', 'arbres_sud.glb') if any(e[0] > 7 for e in info['modeles']) else ('arbres.glb',):
        bpy.ops.import_scene.gltf(filepath=os.path.join(racine, 'assets', 'parcours', 'objets', glb))
    neufs = [o for o in bpy.data.objects if o not in avant]
    protos = {}
    mat = mat_mat('Arbres')
    for o in neufs:
        nom = o.name.split('.')[0]
        if o.type == 'MESH' and nom.endswith('_moyen'):
            me = o.data.copy()
            # Blender (x, -z, haut) -> Godot (x, haut, z)
            v = np.empty(len(me.vertices) * 3, np.float32)
            me.vertices.foreach_get('co', v)
            v = v.reshape(-1, 3)
            me.vertices.foreach_set('co', np.stack([v[:, 0], v[:, 2], -v[:, 1]], -1).reshape(-1))
            me.materials.clear()
            me.materials.append(mat)
            me.update()
            protos[nom[:-6]] = me
    for o in neufs:
        bpy.data.objects.remove(o)
    coll = bpy.data.collections.new('Arbres')
    bpy.context.scene.collection.children.link(coll)
    ech = np.array([[1, 0, 0, 0], [0, 0, 1, 0], [0, 1, 0, 0], [0, 0, 0, 1]], np.float32)  # Godot -> (x, y du trou, haut)
    for e in info['modeles']:
        g = np.eye(4, dtype=np.float32)
        g[:3, 0], g[:3, 1], g[:3, 2], g[:3, 3] = e[1:4], e[4:7], e[7:10], e[10:13]
        o = bpy.data.objects.new('arbre', protos[NOMS[int(e[0])]])
        o.matrix_world = Matrix((ech @ g).tolist())
        coll.objects.link(o)


def poser_voiturette(racine, info, hs):
    """Son ombre est cuite : elle est trop loin du départ pour l'ombre en temps réel du jeu."""
    f = os.path.join(racine, 'assets', 'parcours', 'objets', 'depart_%02d.glb' % info['trou'])
    if not os.path.exists(f):
        return
    avant = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=f)
    bpy.context.view_layer.update()
    for o in [o for o in bpy.data.objects if o not in avant]:
        if o.type == 'MESH' and o.name.startswith('voiturette'):
            x, y = o.location.x, -o.location.y
            z = float(hs[int(round((y - info['y0']) / info['res'])), int(round((x - info['x0']) / info['res']))])
            me = o.data.copy()
            m = o.matrix_world.copy()
            for v in me.vertices:
                p = m @ v.co
                v.co = (p.x, -p.y, p.z - o.location.z + z)
            me.materials.clear()
            me.materials.append(mat_mat('Voiturette'))
            me.update()
            bpy.context.scene.collection.objects.link(bpy.data.objects.new('ombre_voiturette', me))
            print('voiturette posée en %.1f, %.1f' % (x, y))
        bpy.data.objects.remove(o)


def grille(info, hs):
    nx, ny, res = info['nx'], info['ny'], info['res']
    jj, ii = np.mgrid[0:ny, 0:nx]
    co = np.stack([info['x0'] + ii * res, info['y0'] + jj * res, hs], -1).astype(np.float32).reshape(-1, 3)
    q = (jj[:-1, :-1] * nx + ii[:-1, :-1]).reshape(-1)
    quads = np.stack([q, q + 1, q + nx + 1, q + nx], -1).astype(np.int32)
    me = bpy.data.meshes.new('Terrain')
    me.vertices.add(len(co))
    me.vertices.foreach_set('co', co.reshape(-1))
    me.loops.add(quads.size)
    me.loops.foreach_set('vertex_index', quads.reshape(-1))
    me.polygons.add(len(quads))
    me.polygons.foreach_set('loop_start', np.arange(0, quads.size, 4, dtype=np.int32))
    me.polygons.foreach_set('loop_total', np.full(len(quads), 4, np.int32))
    me.update()
    me.validate()
    x0, y0, w, h = info['carte']
    uv = me.uv_layers.new(name='carte')
    lv = co[quads.reshape(-1)]
    uv.data.foreach_set('uv', np.stack([(lv[:, 0] - x0) / w, (lv[:, 1] - y0) / h], -1).reshape(-1).astype(np.float32))
    me.shade_smooth()
    o = bpy.data.objects.new('Terrain', me)
    me.materials.append(mat_mat('Terrain'))
    bpy.context.scene.collection.objects.link(o)
    return o


def flou(a, s):
    r = int(3 * s + 1)
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / s) ** 2)
    k /= k.sum()
    for ax in (0, 1):
        p = np.pad(a, [(r, r) if i == ax else (0, 0) for i in (0, 1)], 'edge')
        a = sum(w * np.take(p, np.arange(i, i + a.shape[ax]), ax) for i, w in enumerate(k))
    return a


def main():
    projet, prefixe = os.environ['PROJET'], os.environ['PREFIXE']
    with open(prefixe + '.json') as f:
        info = json.load(f)
    assert info['dessin'], 'exporter avec « dessin »'
    hs = np.fromfile(prefixe + '.f32', np.float32).reshape(info['ny'], info['nx'])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    pr = bpy.context.preferences.addons['cycles'].preferences
    for t in ('OPTIX', 'CUDA'):
        try:
            pr.compute_device_type = t
            pr.get_devices()
            gpu = [d for d in pr.devices if d.type == t]
            for d in pr.devices:
                d.use = d.type == t
            if gpu:
                sc.cycles.device = 'GPU'
                print('calcul sur', gpu[0].name, t)
                break
        except TypeError:
            pass
    monde = bpy.data.worlds.new('Ciel')
    sc.world = monde
    if not monde.node_tree:
        monde.use_nodes = True
    fond = monde.node_tree.nodes['Background']
    fond.inputs['Color'].default_value = (1, 1, 1, 1)
    terr = grille(info, hs)
    poser_arbres(projet, info)
    poser_voiturette(projet, info, hs)
    sd = bpy.data.lights.new('Soleil', 'SUN')
    sd.energy = 3.0
    sd.angle = math.radians(1.2)
    sol = bpy.data.objects.new('Soleil', sd)
    sol.rotation_euler = Vector(VERS_SOLEIL).to_track_quat('Z', 'Y').to_euler()
    sc.collection.objects.link(sol)
    nx, ny = int(round(info['carte'][2] / RES)), int(round(info['carte'][3] / RES))
    bpy.context.view_layer.objects.active = terr
    terr.select_set(True)
    nt = terr.data.materials[0].node_tree
    cible = nt.nodes.new('ShaderNodeTexImage')
    nt.nodes.active = cible
    sc.render.bake.margin = 4
    sc.cycles.max_bounces = 0
    sc.cycles.use_denoising = False

    def cuire(nom, genre, n, **kw):
        img = bpy.data.images.new(nom, nx, ny, alpha=False, float_buffer=True)
        cible.image = img
        sc.cycles.samples = n
        bpy.ops.object.bake(type=genre, uv_layer='carte', **kw)
        a = np.empty(nx * ny * 4, np.float32)
        img.pixels.foreach_get(a)
        return a.reshape(ny, nx, 4)[..., 0]
    fond.inputs['Strength'].default_value = 0.0
    # ECHANTILLONS (facteur, 1 par défaut) : 0,25 pour cuire une série de trous sur un ordinateur sans carte graphique
    f_ech = float(os.environ.get('ECHANTILLONS', '1'))
    s = cuire('soleil', 'SHADOW', max(8, int(64 * f_ech)))
    fond.inputs['Strength'].default_value = 1.0
    sol.hide_render = True
    k = cuire('ciel', 'DIFFUSE', max(16, int(256 * f_ech)), pass_filter={'DIRECT'}) / 0.8
    s, k = flou(s, 0.8), flou(k, 1.6)
    print('soleil moyen %.2f, ciel moyen %.2f' % (s.mean(), k.mean()))
    out = bpy.data.images.new('lumiere', nx, ny, alpha=False)
    out.colorspace_settings.name = 'Non-Color'
    px = np.zeros((ny, nx, 4), np.float32)
    px[..., 0], px[..., 1], px[..., 3] = np.clip(s, 0, 1), np.clip(k, 0, 1), 1.0
    out.pixels.foreach_set(px[::-1].reshape(-1))  # 1re ligne du fichier = y le plus petit (comme cuire_trou.py)
    out.filepath_raw = os.path.join(projet, info.get('dossier', 'assets/parcours/trou_%02d' % info['trou']), 'lumiere.png')
    out.file_format = 'PNG'
    out.save()
    print('écrit', out.filepath_raw)


if __name__ == '__main__':
    main()
