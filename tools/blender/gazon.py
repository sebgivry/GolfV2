"""Gazon vu de près, fabriqué dans Blender : des dizaines de milliers de brins modelés, rendus par Cycles
vus de dessus, en tuile sans raccord. Le jeu s'en sert pour le grain de l'herbe près de la caméra
(game/world/terrain.gdshader), sur tous les trous.

    /opt/bvenv/bin/python tools/blender/gazon.py [--rapide]

Écrit assets/sol/gazon.png (1024 x 1024, niveaux de gris centrés sur 0,5, un gazon par canal) :
  R allée et départs (brins de 1,5 à 3 cm, tuile de 0,6 m), V rough (5 à 10 cm, 1,2 m),
  B green (tondu à 4 mm, 0,4 m), A gros rough (8 à 18 cm, touffes, 2 m).
"""
import math
import os
import sys

import numpy as np
from PIL import Image

import bpy
from mathutils import Vector

RACINE = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
SIZE = 1024

# tuile (m), brins par cm², hauteur min/max (m), largeur (m), inclinaison max (rad), touffes
KINDS = [
    ('allee', 0.6, 11.0, 0.015, 0.030, 0.0022, 0.9, 0),
    ('rough', 1.2, 2.8, 0.05, 0.10, 0.0030, 1.1, 0),
    ('green', 0.4, 75.0, 0.004, 0.008, 0.0015, 0.8, 0),
    ('gros_rough', 2.0, 1.1, 0.08, 0.18, 0.0038, 1.2, 1),
]


def blades(tile, dens, h0, h1, wid, lean, clumps, rng):
    n = int(tile * tile * 1e4 * dens)
    if clumps:
        centers = rng.random((n // 25, 2)) * tile
        pick = rng.integers(0, len(centers), n)
        pos = (centers[pick] + rng.normal(0, 0.035, (n, 2))) % tile
    else:
        pos = rng.random((n, 2)) * tile
    # Tuile sans raccord : un brin près du bord est aussi posé de l'autre côté
    reach = h1 * 1.1
    extra = []
    for dx in (-tile, 0, tile):
        for dy in (-tile, 0, tile):
            if dx == 0 and dy == 0:
                continue
            q = pos + np.array([dx, dy])
            keep = (q[:, 0] > -reach) & (q[:, 0] < tile + reach) & (q[:, 1] > -reach) & (q[:, 1] < tile + reach)
            extra.append(np.nonzero(keep)[0])
    idx = np.concatenate([np.arange(n)] + extra)
    offs = [np.zeros((n, 2))]
    for (dx, dy), e in zip([(a, b) for a in (-tile, 0, tile) for b in (-tile, 0, tile) if (a, b) != (0, 0)], extra):
        offs.append(np.tile([dx, dy], (len(e), 1)))
    offs = np.concatenate(offs)
    # Paramètres par brin (les copies gardent ceux de l'original)
    hh = rng.uniform(h0, h1, n)
    ang = rng.uniform(0, 2 * math.pi, n)
    tilt = rng.uniform(0.15, lean, n) * rng.uniform(0.3, 1.0, n)
    ww = wid * rng.uniform(0.7, 1.3, n)
    hue = rng.random(n)
    dead = rng.random(n) < 0.05
    verts, faces, cols = [], [], []
    seg = 3
    for k, i in enumerate(idx):
        b = pos[i] + offs[k]
        d = np.array([math.cos(ang[i]), math.sin(ang[i])])
        side = np.array([-d[1], d[0]])
        v0 = len(verts)
        for s in range(seg + 1):
            t = s / seg
            bend = tilt[i] * t * t
            lx = math.sin(bend) * hh[i] * t
            z = math.cos(bend) * hh[i] * t
            half = ww[i] * 0.5 * (1.0 - t * 0.92)
            c = b + d * lx
            if s < seg:
                verts.append((*(c - side * half), z))
                verts.append((*(c + side * half), z))
            else:
                verts.append((*c, z))
        for s in range(seg - 1):
            a = v0 + 2 * s
            faces.append((a, a + 1, a + 3, a + 2))
        a = v0 + 2 * (seg - 1)
        faces.append((a, a + 1, a + 2))
        # Couleur : pied sombre, pointe plus claire et plus jaune ; quelques brins secs
        base = np.array([0.05, 0.11, 0.025]) * (0.8 + 0.4 * hue[i])
        tip = np.array([0.20, 0.36, 0.07]) * (0.8 + 0.4 * hue[i])
        if dead[i]:
            tip = np.array([0.42, 0.37, 0.18])
            base = np.array([0.20, 0.17, 0.08])
        for s in range(2 * seg + 1):
            t = min(s // 2, seg) / seg
            cols.append((*(base + (tip - base) * t), 1.0))
    return verts, faces, cols


def render(name, tile, dens, h0, h1, wid, lean, clumps, fast):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 8 if fast else 48
    sc.cycles.use_denoising = True
    sc.render.resolution_x = sc.render.resolution_y = SIZE
    sc.render.film_transparent = False
    sc.view_settings.view_transform = 'Standard'
    rng = np.random.default_rng(hash(name) % 2 ** 31)
    v, f, c = blades(tile, dens * (0.25 if fast else 1.0), h0, h1, wid, lean, clumps, rng)
    me = bpy.data.meshes.new(name)
    me.from_pydata(v, [], f)
    col = me.color_attributes.new('couleur', 'FLOAT_COLOR', 'POINT')
    col.data.foreach_set('color', np.array(c, np.float32).reshape(-1))
    ob = bpy.data.objects.new(name, me)
    sc.collection.objects.link(ob)
    m = bpy.data.materials.new('brin')
    nt = m.node_tree
    bsdf = nt.nodes['Principled BSDF']
    attr = nt.nodes.new('ShaderNodeAttribute')
    attr.attribute_name = 'couleur'
    nt.links.new(attr.outputs['Color'], bsdf.inputs['Base Color'])
    bsdf.inputs['Roughness'].default_value = 0.55
    bsdf.inputs['Subsurface Weight'].default_value = 0.0
    ob.data.materials.append(m)
    # Sol : terre sombre
    bpy.ops.mesh.primitive_plane_add(size=tile * 3, location=(tile / 2, tile / 2, 0))
    soil = bpy.context.active_object
    sm = bpy.data.materials.new('terre')
    sm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.035, 0.03, 0.018, 1)
    sm.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 1.0
    sm.node_tree.nodes['Principled BSDF'].inputs['Specular IOR Level'].default_value = 0.0
    soil.data.materials.append(sm)
    # Lumière : soleil haut et ciel (la tuile sert dans toutes les directions)
    sun = bpy.data.objects.new('soleil', bpy.data.lights.new('soleil', 'SUN'))
    sun.data.energy = 3.5
    sun.data.angle = math.radians(3)
    sun.rotation_euler = (math.radians(25), math.radians(10), 0)
    sc.collection.objects.link(sun)
    w = bpy.data.worlds.new('ciel')
    w.use_nodes = True
    w.node_tree.nodes['Background'].inputs['Color'].default_value = (0.6, 0.7, 0.85, 1)
    w.node_tree.nodes['Background'].inputs['Strength'].default_value = 0.9
    sc.world = w
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = tile
    cam.data.clip_end = 10
    cam.location = (tile / 2, tile / 2, 2.0)
    sc.collection.objects.link(cam)
    sc.camera = cam
    path = '/tmp/gazon_%s.png' % name
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return np.asarray(Image.open(path).convert('RGB'), np.float32) / 255.0


def main():
    fast = '--rapide' in sys.argv
    chans = []
    for k in KINDS:
        rgb = render(*k, fast)
        lum = rgb @ np.array([0.30, 0.59, 0.11], np.float32)
        lum = lum / lum.mean() * 0.5  # centré sur 0,5 : le jeu fait couleur x (2 x valeur)
        chans.append(np.clip(lum * 255 + 0.5, 0, 255).astype(np.uint8))
        Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8)).save('/tmp/gazon_%s_couleur.png' % k[0])
        print(k[0], 'fait')
    out = os.path.join(RACINE, 'assets', 'sol', 'gazon.png')
    Image.fromarray(np.stack(chans, -1), 'RGBA').save(out)
    print('écrit', out)


if __name__ == '__main__':
    main()
