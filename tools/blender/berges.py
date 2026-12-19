"""Objets des berges (style dessin) : pierres, roseaux, quenouilles, nénuphars, touffes d'herbe.

    PROJET=<dossier du projet> blender --background --factory-startup --python-exit-code 3 \
        --python tools/blender/berges.py

Écrit assets/parcours/objets/berges.glb. Le jeu les sème le long de l'eau (game/world/bank_props.gd).
Même peinture par sommet et même occlusion que les objets du départ (objets_depart.py).
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from objets_depart import PIERRE, PROJET, Objet, materiau  # noqa: E402

SORTIE = os.path.join(PROJET, 'assets', 'parcours', 'objets', 'berges.glb')
ROSEAU = (0.30, 0.50, 0.17)
ROSEAU_P = (0.50, 0.62, 0.24)
QUENOUILLE = (0.40, 0.24, 0.13)
NENUPHAR = (0.17, 0.42, 0.20)


def brin(o, x, y, h, penche, cap, larg, bas, haut):
    """Feuille effilée : pyramide à trois côtés, courbée, donc visible de partout sans double face."""
    bm = bmesh.new()
    d = Vector((math.cos(cap), math.sin(cap), 0))
    rangs = []
    for t, k in ((0.0, 1.0), (0.55, 0.8)):
        c = Vector((x, y, h * t - 0.15 * (t == 0))) + d * penche * t * t
        rangs.append([bm.verts.new(c + Vector((math.cos(cap + a), math.sin(cap + a), 0)) * larg * k * (1.0 if a else 0.45))
                      for a in (0.0, 2.2, -2.2)])
    p = bm.verts.new(Vector((x, y, h)) + d * penche)
    for i in range(3):
        j = (i + 1) % 3
        bm.faces.new((rangs[0][i], rangs[0][j], rangs[1][j], rangs[1][i]))
        bm.faces.new((rangs[1][i], rangs[1][j], p))
    n = len(o.verts)
    o.ajoute(bm, bas)
    from objets_depart import lin
    for i in range(3, 7):
        k = 0.5 if i < 6 else 1.0
        a, b = lin(bas), lin(haut)
        o.cols[n + i] = tuple(u + (v - u) * k for u, v in zip(a, b))


def roseaux(nom, graine, n, h, quenouilles):
    o = Objet(nom)
    r = random.Random(graine)
    for i in range(n):
        a = i * 2.39996
        q = 0.34 * math.sqrt((i + 0.5) / n)
        x, y = q * math.cos(a), q * math.sin(a)
        brin(o, x, y, h * r.uniform(0.7, 1.1), h * r.uniform(0.10, 0.38), a + r.uniform(-0.6, 0.6), 0.032, ROSEAU, ROSEAU_P)
    for i in range(quenouilles):
        a = i * 2.1 + graine
        x, y = 0.15 * math.cos(a), 0.15 * math.sin(a)
        z = h * r.uniform(1.0, 1.2)
        o.tour([(0.012, -0.1), (0.010, z)], (x, y, 0), ROSEAU, 4)
        o.tour([(0.0, z - 0.02), (0.042, z + 0.02), (0.042, z + 0.22), (0.0, z + 0.27)], (x, y, 0), QUENOUILLE, 6)
    return o


def herbes(nom, graine):
    o = Objet(nom)
    r = random.Random(graine)
    for i in range(11):
        a = i * 2.39996
        q = 0.22 * math.sqrt((i + 0.5) / 11)
        brin(o, q * math.cos(a), q * math.sin(a), r.uniform(0.28, 0.50), r.uniform(0.10, 0.24), a, 0.035, (0.17, 0.36, 0.12), (0.42, 0.60, 0.21))
    return o


def pierres(nom, graine):
    o = Objet(nom)
    r = random.Random(graine)
    o.galet((0, 0, 0.10), (0.46, 0.36, 0.30), PIERRE, graine, 2, 0.35)
    for i in range(4):
        a = i * 1.7 + graine
        t = r.uniform(0.13, 0.27)
        o.galet((0.60 * math.cos(a), 0.46 * math.sin(a), 0.02), (t * 1.2, t, t * 0.8), (0.52, 0.50, 0.46) if i % 2 else PIERRE,
                graine + i + 1, 1 if t < 0.2 else 2, 0.25)
    return o


def nenuphars(nom, graine, fleur):
    """Feuilles posées sur l'eau, légèrement bombées, avec leur échancrure."""
    o = Objet(nom)
    r = random.Random(graine)
    for k in range(6):
        a = k * 2.39996
        q = 0.62 * math.sqrt(k + 0.2)
        x, y, t, cap = q * math.cos(a), q * math.sin(a), r.uniform(0.20, 0.34), r.uniform(0, 6.28)
        bm = bmesh.new()
        # Feuille ronde, nervurée, au bord légèrement relevé
        ns = 22
        c = bm.verts.new((x, y, 0.030))
        an = [[bm.verts.new((x + t * q2 * math.cos(b), y + t * q2 * math.sin(b), z2)) for b in (cap + 0.22 + (6.28 - 0.44) * i / ns for i in range(ns + 1))]
              for q2, z2 in ((0.55, 0.024), (0.94, 0.020), (1.0, 0.040))]
        for i in range(ns):
            bm.faces.new((c, an[0][i], an[0][i + 1]))
            for a2, b2 in zip(an, an[1:]):
                bm.faces.new((a2[i], b2[i], b2[i + 1], a2[i + 1]))
        n = len(o.faces)

        def nervures(p, _n, c0):
            q2 = math.hypot(p.x - x, p.y - y) / t
            b = math.atan2(p.y - y, p.x - x) - cap - 0.22
            i = round((b % 6.2832) / (6.28 - 0.44) * ns)
            kk = (1.28 if i % 2 else 0.84) if q2 > 0.3 else 1.35
            return (0.50, 0.52, 0.24) if q2 > 0.97 else tuple(v * kk for v in c0)
        o.ajoute(bm, NENUPHAR if k % 3 else (0.26, 0.49, 0.20), teinte=nervures)
        # surface ouverte : toujours vers le haut
        for i in range(n, len(o.faces)):
            p, q1, q2 = (o.verts[j] for j in o.faces[i][:3])
            if (q1 - p).cross(q2 - p).z < 0:
                o.faces[i].reverse()
        if fleur and k == 1:
            for z2, t2, c2 in ((0.05, 0.14, (0.97, 0.74, 0.86)), (0.075, 0.105, (0.99, 0.88, 0.94))):
                o.fleur((x, y, z2), (0.1 * z2, 0, 1), t2, c2, (0.98, 0.78, 0.2), 8)
    return o


bpy.ops.wm.read_factory_settings(use_empty=True)
mat = materiau()
for nom, o in (('roseaux_a', roseaux('roseaux_a', 1, 12, 1.15, 3)), ('roseaux_b', roseaux('roseaux_b', 2, 10, 0.85, 0)),
               ('herbes', herbes('herbes', 3)), ('pierres_a', pierres('pierres_a', 3)), ('pierres_b', pierres('pierres_b', 8)),
               ('nenuphars_a', nenuphars('nenuphars_a', 1, True)), ('nenuphars_b', nenuphars('nenuphars_b', 5, False))):
    ob = bpy.data.objects.new(nom, o.finir(mat, not nom.startswith('nenu'), True))
    bpy.context.scene.collection.objects.link(ob)
    ob.select_set(True)
    print('%-12s %5d triangles' % (nom, sum(len(p.vertices) - 2 for p in ob.data.polygons)))
bpy.ops.export_scene.gltf(filepath=SORTIE, export_format='GLB', use_selection=True, export_yup=True,
                          export_materials='NONE', export_texcoords=True, export_vertex_color='ACTIVE',
                          export_animations=False)
print('écrit', SORTIE, os.path.getsize(SORTIE))
