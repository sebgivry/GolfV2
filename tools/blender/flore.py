"""Petite flore du style dessin : touffes d'herbe, fleurs, fougères, champignons, feuilles mortes, souches, ourlets.

    PROJET=<dossier du projet> blender --background --factory-startup --python-exit-code 3 --python tools/blender/flore.py

Écrit assets/parcours/objets/flore.glb. tools/blender/semer_flore.gd choisit les places (une fois, hors du jeu) et
game/world/flore.gd les affiche. Couleur peinte par sommet, occlusion dans l'alpha. UV.x = 1 : herbe, dont la couleur
multiplie (x 2) celle du sol à cet endroit, pour s'y fondre ; UV.y : souplesse au vent (0 au pied).
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from objets_depart import PIERRE, PROJET, Objet, lin, materiau, RX, RY, RZ  # noqa: E402

SORTIE = os.path.join(PROJET, 'assets', 'parcours', 'objets', 'flore.glb')
VERT = (0.20, 0.44, 0.15)
VERT_C = (0.44, 0.66, 0.22)


class Plante(Objet):
    def __init__(self, nom):
        super().__init__(nom)
        self.uv = []

    def suivre(self, herbe=0.0, souple=0.0):
        """Complète UV des sommets ajoutés depuis le dernier appel."""
        for v in self.verts[len(self.uv):]:
            self.uv.append((herbe, max(0.0, v.z) * souple))

    def ruban(self, pts, larg, cote, cols, herbe, souple):
        """Feuille plate effilée le long de pts ; larg par point (0 = pointe)."""
        n = len(self.verts)
        rang = []
        for p, w, c in zip(pts, larg, cols):
            if w < 1e-4:
                self.verts.append(Vector(p)); self.cols.append(c); rang.append([len(self.verts) - 1])
            else:
                for s in (-1, 1):
                    self.verts.append(Vector(p) + cote * w * s); self.cols.append(c)
                rang.append([len(self.verts) - 2, len(self.verts) - 1])
        for a, b in zip(rang, rang[1:]):
            self.faces.append([a[0], a[-1], b[-1], b[0]] if len(a) == len(b) == 2 else [a[0], a[1], b[0]])
        assert n < len(self.verts)
        self.suivre(herbe, souple)

    def brin(self, x, y, h, penche, cap, larg, pied=0.30, pointe=0.80, teinte=(1, 1, 1), souple=1.0):
        d = Vector((math.cos(cap), math.sin(cap), 0))
        cote = Vector((-d.y, d.x, 0))
        o = Vector((x, y, 0))
        pts = [o + Vector((0, 0, -0.05)), o + d * penche * 0.25 + Vector((0, 0, h * 0.5)), o + d * penche + Vector((0, 0, h))]
        g = [tuple(t * k for t in teinte) for k in (pied, (pied + pointe) * 0.52, pointe)]
        self.ruban(pts, [larg, larg * 0.85, 0.0], cote, g, 1.0, souple)


def touffe(nom, graine, n, h, larg, ray, penche=(0.35, 0.8)):
    o = Plante(nom)
    r = random.Random(graine)
    for i in range(n):
        a = i * 2.39996 + r.uniform(-.2, .2)
        q = ray * math.sqrt((i + 0.4) / n)
        hh = h * r.uniform(0.7, 1.15) * (1.0 - 0.25 * q / ray)
        t = r.uniform(0.86, 1.14)
        o.brin(q * math.cos(a), q * math.sin(a), hh, hh * r.uniform(*penche) * (0.4 + q / ray), a + r.uniform(-.5, .5),
               larg * r.uniform(0.8, 1.2), 0.30 * t, 0.82 * t, (1.0 + 0.1 * r.random(), 1.0, 0.92))
    return o


def hautes(nom):
    """Herbes hautes avec leurs épis dorés."""
    o = touffe(nom, 5, 13, 0.46, 0.023, 0.19, (0.25, 0.6))
    r = random.Random(9)
    for i in range(4):
        a = i * 1.7
        x, y, h = 0.07 * math.cos(a), 0.07 * math.sin(a), r.uniform(0.50, 0.66)
        d = Vector((math.cos(a), math.sin(a), 0))
        cote = Vector((-d.y, d.x, 0))
        b = lin((0.47, 0.58, 0.22)); e = lin((0.86, 0.74, 0.42))
        pts = [Vector((x, y, 0)), Vector((x, y, h * 0.75)) + d * 0.04]
        o.ruban(pts, [0.005, 0.004], cote, [b, b], 0.0, 1.0)
        ep = [pts[1], pts[1] + d * 0.02 + Vector((0, 0, 0.06)), pts[1] + d * 0.07 + Vector((0, 0, 0.15))]
        for c2 in (cote, d):
            o.ruban(ep, [0.008, 0.026, 0.0], c2, [e, e, e], 0.0, 1.0)
    return o


def ourlet(nom, graine, h, long):
    """Petite frange d'herbe le long d'un bord (axe X), penchée vers -Y (le côté ras)."""
    o = Plante(nom)
    r = random.Random(graine)
    n = 9
    for i in range(n):
        x = (i / (n - 1) - 0.5) * long
        hh = h * r.uniform(0.65, 1.2)
        t = r.uniform(0.9, 1.12)
        o.brin(x, r.uniform(-0.01, 0.05), hh, hh * r.uniform(0.25, 0.75), -math.pi / 2 + r.uniform(-.8, .8), 0.022 * r.uniform(0.8, 1.25),
               0.34 * t, 0.78 * t, (1.05, 1.0, 0.92), 0.6)
    return o


def fleurs(nom, graine, petale, coeur, n, np, tp):
    o = touffe(nom, graine, 8, 0.17, 0.016, 0.15)
    r = random.Random(graine + 50)
    for i in range(n):
        a = i * 2.39996
        q = 0.17 * math.sqrt((i + 0.4) / n)
        h = r.uniform(0.17, 0.30)
        c = Vector((q * math.cos(a) * 1.25, q * math.sin(a) * 1.25, h))
        inc = Vector((math.cos(a), math.sin(a), 0)) * 0.35 + Vector((0, 0, 1))
        inc.normalize()
        o.ruban([Vector((q * math.cos(a), q * math.sin(a), 0)), c], [0.005, 0.004], Vector((-math.sin(a), math.cos(a), 0)),
                [lin(VERT), lin(VERT_C)], 0.0, 1.0)
        e1 = inc.orthogonal().normalized()
        e2 = inc.cross(e1)
        b = len(o.verts)
        o.verts.append(c + inc * 0.008); o.cols.append(lin(coeur))
        for k in range(2 * np):
            u = math.pi * k / np
            rr = tp * (1.0 if k % 2 else 0.66) * r.uniform(0.9, 1.1)
            o.verts.append(c + (e1 * math.cos(u) + e2 * math.sin(u)) * rr + inc * (0.016 if k % 2 else 0.0))
            o.cols.append(lin(petale if k % 2 else tuple(v * 0.86 for v in petale)))
        for k in range(2 * np):
            o.faces.append([b, b + 1 + k, b + 1 + (k + 1) % (2 * np)])
        o.suivre(0.0, 1.0)
        o.galet(c + inc * 0.012, (tp * 0.30, tp * 0.30, tp * 0.22), coeur, i, 1, 0.0, 0.0)
        o.suivre(0.0, 1.0)
    return o


def fougere(nom):
    o = Plante(nom)
    r = random.Random(3)
    for i in range(8):
        a = i * 2 * math.pi / 8 + r.uniform(-.2, .2)
        d = Vector((math.cos(a), math.sin(a), 0))
        cote = Vector((-d.y, d.x, 0))
        lo = r.uniform(0.42, 0.62)
        n = 9
        ax = [d * lo * t + Vector((0, 0, 0.42 * math.sin(min(1.0, t * 1.15) * 2.2) * lo / 0.55)) for t in [k / n for k in range(n + 1)]]
        for k in range(n):
            t = k / n
            w = 0.13 * math.sin(0.35 + t * 2.75) + 0.012
            c0, c1 = lin((0.15, 0.36, 0.13)), lin((0.42, 0.66, 0.20))
            c = tuple(u + (v - u) * (0.25 + 0.75 * t) for u, v in zip(c0, c1))
            m = ax[k].lerp(ax[k + 1], 0.45)
            for s in (-1, 1):
                b = len(o.verts)
                o.verts += [ax[k], ax[k + 1], m + cote * w * s + d * 0.035 - Vector((0, 0, w * 0.35))]
                o.cols += [tuple(v * 0.6 for v in c), tuple(v * 0.75 for v in c), c]
                o.faces.append([b, b + 1, b + 2])
        o.suivre(0.0, 0.7)
    return o


def champignons(nom):
    o = Plante(nom)
    for x, y, s, c in ((0, 0, 1.0, (0.84, 0.20, 0.13)), (0.13, 0.05, 0.68, (0.84, 0.20, 0.13)), (-0.06, 0.13, 0.5, (0.90, 0.42, 0.18))):
        o.tour([(0.030 * s, -0.04), (0.024 * s, 0.05 * s), (0.020 * s, 0.12 * s)], (x, y, 0), (0.95, 0.90, 0.78), 7)
        o.tour([(0.022 * s, 0.105 * s), (0.080 * s, 0.108 * s), (0.078 * s, 0.135 * s), (0.048 * s, 0.175 * s), (0.0, 0.19 * s)], (x, y, 0), c, 9)
        for k in range(5):
            a = k * 2.4
            q = 0.052 * s if k else 0.0
            o.galet((x + q * math.cos(a), y + q * math.sin(a), (0.168 if k else 0.188) * s), (0.011 * s,) * 3, (0.99, 0.96, 0.88), k, 1, 0, 0)
    o.suivre()
    return o


def feuilles(nom):
    o = Plante(nom)
    r = random.Random(8)
    for i in range(9):
        a = i * 2.39996
        q = 0.50 * math.sqrt((i + 0.3) / 9)
        c = Vector((q * math.cos(a), q * math.sin(a), 0.022))
        cap = r.uniform(0, 6.28)
        d = Vector((math.cos(cap), math.sin(cap), 0))
        s = Vector((-d.y, d.x, 0))
        lo = r.uniform(0.055, 0.085)
        co = lin(r.choice([(0.88, 0.50, 0.14), (0.80, 0.30, 0.12), (0.93, 0.72, 0.22), (0.62, 0.40, 0.18)]))
        b = len(o.verts)
        o.verts += [c - d * lo, c + s * lo * 0.55 + Vector((0, 0, 0.02)), c + d * lo + Vector((0, 0, 0.015)), c - s * lo * 0.55 + Vector((0, 0, 0.02))]
        o.cols += [tuple(v * 0.7 for v in co), co, co, tuple(v * 0.85 for v in co)]
        o.faces += [[b, b + 1, b + 2], [b, b + 2, b + 3]]
    o.suivre()
    return o


def cailloux(nom):
    o = Plante(nom)
    o.galet((0, 0, 0.05), (0.20, 0.15, 0.13), PIERRE, 3, 2, 0.3)
    o.galet((0.21, 0.07, 0.02), (0.11, 0.09, 0.08), (0.52, 0.50, 0.46), 5, 1, 0.25)
    o.galet((-0.12, 0.16, 0.01), (0.08, 0.07, 0.06), PIERRE, 7, 1, 0.25)
    o.suivre()
    return o


def souche(nom):
    o = Plante(nom)
    e = (0.40, 0.27, 0.18)
    bm = bmesh.new()
    seg = 12
    rg = []
    for z, r in ((-0.1, 0.40), (0.05, 0.31), (0.18, 0.25), (0.36, 0.24)):
        rg.append([bm.verts.new((math.cos(2 * math.pi * i / seg) * r * (1 + 0.22 * max(0, math.cos(4 * 2 * math.pi * i / seg)) * max(0, 0.25 - z) * 3),
                                 math.sin(2 * math.pi * i / seg) * r * (1 + 0.22 * max(0, math.cos(4 * 2 * math.pi * i / seg)) * max(0, 0.25 - z) * 3), z))
                   for i in range(seg)])
    for a, b in zip(rg, rg[1:]):
        for i in range(seg):
            bm.faces.new((a[i], a[(i + 1) % seg], b[(i + 1) % seg], b[i]))
    o.ajoute(bm, e, None, 0.5)
    for r, z, c in ((0.235, 0.362, (0.86, 0.68, 0.44)), (0.16, 0.366, (0.72, 0.52, 0.31)), (0.135, 0.369, (0.88, 0.71, 0.47)), (0.06, 0.372, (0.70, 0.50, 0.30))):
        o.tour([(r, z - 0.01), (r, z), (0.0, z)], (0, 0, 0), c, 12)
    o.galet((0.20, 0.08, 0.31), (0.13, 0.10, 0.07), (0.33, 0.52, 0.18), 2, 1, 0.3)
    o.galet((-0.24, -0.12, 0.06), (0.15, 0.12, 0.08), (0.30, 0.48, 0.17), 4, 1, 0.3)
    o.suivre()
    return o


def buche(nom):
    o = Plante(nom)
    e = (0.42, 0.29, 0.19)
    m = Matrix.Translation((0, 0, 0.15)) @ RY(90)
    prof = [(0.17, -0.75), (0.18, -0.35), (0.165, 0.2), (0.175, 0.75)]
    n = len(o.verts)
    o.tour(prof, (0, 0, 0.15), e, 10, RY(90))
    for s in (-1, 1):
        o.tour([(0.168, 0.0), (0.168, 0.012), (0.0, 0.013)], (0.752 * s, 0, 0.15), (0.86, 0.68, 0.44), 10, RY(90 * s))
        o.tour([(0.09, 0.0), (0.09, 0.018), (0.0, 0.019)], (0.752 * s, 0, 0.15), (0.72, 0.52, 0.31), 10, RY(90 * s))
    for x, t in ((-0.45, 0.20), (0.05, 0.28), (0.42, 0.16)):
        o.galet((x, 0.02, 0.31), (t, 0.12, 0.05), (0.33, 0.52, 0.18), int(x * 10) + 9, 1, 0.3)
    o.tour([(0.045, 0.0), (0.035, 0.16), (0.0, 0.165)], (0.25, -0.10, 0.22), e, 7, RX(55))
    o.suivre()
    return o


def canard(nom):
    """Canard colvert, vers -Y (sens de la nage)."""
    o = Plante(nom)
    gris, brun, vert = (0.80, 0.78, 0.74), (0.45, 0.30, 0.20), (0.08, 0.42, 0.28)
    o.galet((0, 0.02, 0.07), (0.15, 0.25, 0.11), gris, 0, 2, 0.0, 0.0)
    o.galet((0, -0.13, 0.10), (0.11, 0.12, 0.10), brun, 0, 2, 0.0, 0.0)
    o.galet((0, 0.25, 0.14), (0.06, 0.11, 0.045), (0.15, 0.14, 0.14), 0, 1, 0.0, 0.0)
    for s in (-1, 1):
        o.galet((0.115 * s, 0.05, 0.12), (0.045, 0.17, 0.075), (0.60, 0.52, 0.44), 0, 2, 0.0, 0.0)
        o.galet((0.055 * s, -0.275, 0.325), (0.014, 0.014, 0.014), (0.05, 0.05, 0.05), 0, 1, 0.0, 0.0)
    o.tour([(0.060, 0.10), (0.050, 0.19), (0.052, 0.20), (0.048, 0.215)], (0, -0.19, 0), (0.97, 0.96, 0.92), 10)
    o.galet((0, -0.215, 0.28), (0.072, 0.085, 0.085), vert, 0, 2, 0.0, 0.0)
    o.boite((0.06, 0.12, 0.028), (0, -0.335, 0.265), (0.97, 0.72, 0.15), 0.012)
    o.suivre()
    return o


def aile(o, s, pts, c0, c1):
    """Aile plate ; UV.x = côté (-1 ou 1) pour le battement."""
    b = len(o.verts)
    for p in pts:
        o.verts.append(Vector((p[0] * s, p[1], 0.0)))
        o.cols.append(tuple(u + (v - u) * min(1.0, abs(p[0]) / max(abs(q[0]) for q in pts)) for u, v in zip(lin(c0), lin(c1))))
        o.uv.append((float(s), abs(p[0])))
    for i in range(1, len(pts) - 1):
        o.faces.append([b, b + i, b + i + 1])


def papillon(nom):
    o = Plante(nom)
    for s in (-1, 1):
        aile(o, s, [(0.004, -0.012), (0.06, -0.075), (0.085, -0.045), (0.065, 0.0), (0.004, 0.006)], (0.99, 0.88, 0.45), (0.98, 0.55, 0.12))
        aile(o, s, [(0.004, 0.0), (0.055, 0.008), (0.06, 0.045), (0.03, 0.065), (0.004, 0.02)], (0.99, 0.80, 0.35), (0.93, 0.42, 0.10))
    o.galet((0, 0, 0), (0.007, 0.04, 0.007), (0.15, 0.10, 0.08), 0, 1, 0.0, 0.0)
    o.suivre()
    return o


def oiseau(nom):
    o = Plante(nom)
    c = (0.20, 0.23, 0.30)
    for s in (-1, 1):
        aile(o, s, [(0.03, -0.12), (0.35, -0.20), (0.80, 0.02), (0.36, 0.03), (0.03, 0.12)], c, (0.34, 0.38, 0.46))
    o.galet((0, 0, 0), (0.07, 0.28, 0.06), c, 0, 1, 0.0, 0.0)
    o.suivre()
    aile(o, 0.001, [(0.0, 0.2), (0.1, 0.42), (-0.1, 0.42)], c, c)
    return o


MODELES = [
    canard('canard'), papillon('papillon'), oiseau('oiseau'),
    touffe('herbe_a', 1, 9, 0.21, 0.022, 0.15), touffe('herbe_b', 2, 12, 0.31, 0.025, 0.20), hautes('herbe_c'),
    ourlet('ourlet', 4, 0.10, 0.40),
    fleurs('marguerites', 11, (0.99, 0.98, 0.94), (0.99, 0.78, 0.15), 6, 7, 0.055),
    fleurs('boutons_or', 12, (1.0, 0.83, 0.16), (0.90, 0.55, 0.10), 7, 5, 0.042),
    fleurs('violettes', 13, (0.66, 0.44, 0.90), (0.99, 0.85, 0.35), 7, 5, 0.046),
    fougere('fougere'), champignons('champignons'), feuilles('feuilles'), cailloux('cailloux'), souche('souche'), buche('buche'),
]


if __name__ == '__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat = materiau()
    for o in MODELES:
        me = o.finir(mat)
        uv = me.uv_layers.new(name='UV')
        for lo in me.loops:
            u, v = o.uv[lo.vertex_index]
            uv.data[lo.index].uv = (u, 1.0 - v)
        ob = bpy.data.objects.new(o.nom, me)
        bpy.context.scene.collection.objects.link(ob)
        ob.select_set(True)
        print('%-12s %5d triangles' % (o.nom, sum(len(p.vertices) - 2 for p in me.polygons)))
    bpy.ops.export_scene.gltf(filepath=SORTIE, export_format='GLB', use_selection=True, export_yup=True, export_materials='NONE',
                              export_texcoords=True, export_vertex_color='ACTIVE', export_animations=False)
    print('écrit', SORTIE, os.path.getsize(SORTIE))
