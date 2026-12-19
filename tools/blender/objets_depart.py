"""Objets du départ d'un trou (style dessin) : bornes, banc, panneau, lave-balles, massifs, roches.

    PROJET=<dossier du projet> TROU=2 TERRAIN=<préfixe écrit par hauteurs.gd> BLEND=<scène à enregistrer> \
        blender --background --factory-startup --python tools/blender/objets_depart.py
TERRAIN et BLEND sont facultatifs. Toujours en arrière-plan ; ouvrir ensuite le .blend pour regarder.

Tout est modelé ici (aucune ressource externe), peint par sommet, sans texture. L'alpha de la couleur
porte l'occlusion (lancer de rayons). La disposition se règle dans cette scène : le jeu reprend la
position et l'angle de chaque objet (game/world/tee_props.gd) et le pose sur son propre relief.

Repère : X Blender = x du trou, Y Blender = -y du trou (celui de l'export glTF, sans miroir).
"""
import json
import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

PROJET = globals().get('PROJET') or os.environ.get('PROJET')
TERRAIN = globals().get('TERRAIN') or os.environ.get('TERRAIN')
TROU = int(globals().get('TROU') or os.environ.get('TROU', '2'))
NOM = 'Depart_trou_%02d' % TROU
SORTIE = os.path.join(PROJET, 'assets', 'parcours', 'objets', 'depart_%02d.glb' % TROU)

BOIS = (0.66, 0.42, 0.22)
BOIS_F = (0.43, 0.26, 0.15)
CREME = (0.97, 0.93, 0.82)
VERT = (0.09, 0.27, 0.20)
METAL = (0.20, 0.23, 0.25)
PIERRE = (0.58, 0.55, 0.50)
TERRE = (0.34, 0.21, 0.13)
FEUILLE = (0.24, 0.50, 0.16)
ROUGE = (0.82, 0.16, 0.13)
OR = (0.96, 0.70, 0.16)
FLEURS = [(0.96, 0.34, 0.50), (0.99, 0.97, 0.92), (1.0, 0.77, 0.14), (0.60, 0.36, 0.82)]


def lin(c):
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


class Objet:
    """Un objet fait de plusieurs pièces, dans un seul maillage peint par sommet."""

    def __init__(self, nom):
        self.nom = nom
        self.verts, self.faces, self.cols = [], [], []

    def ajoute(self, bm, couleur, m=None, varie=0.0):
        if m is not None:
            bm.transform(m)
        # Faces vers l'extérieur : recalc_face_normals retourne parfois une pièce entière, le volume signé tranche
        bm.normal_update()
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        ctr = sum((v.co for v in bm.verts), Vector()) / len(bm.verts)
        if sum((f.calc_center_median() - ctr).dot(f.normal) * f.calc_area() for f in bm.faces) < 0.0:
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.verts.index_update()
        n = len(self.verts)
        for v in bm.verts:
            self.verts.append(v.co.copy())
            k = 1.0 + varie * noise.noise(v.co * 3.1)
            self.cols.append(tuple(min(1.0, x * k) for x in lin(couleur)))
        self.faces += [[n + v.index for v in f.verts] for f in bm.faces]
        bm.free()

    def boite(self, taille, pos, couleur, rayon=0.02, rot=None, seg=2):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.transform(bm, matrix=Matrix.Diagonal((*taille, 1.0)), verts=bm.verts)
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=rayon, segments=seg, profile=0.5, affect='EDGES')
        self.ajoute(bm, couleur, Matrix.Translation(pos) @ (rot or Matrix.Identity(4)))

    def tour(self, profil, pos, couleur, seg=16, rot=None):
        """Pièce tournée : profil = [(rayon, hauteur)] de bas en haut."""
        bm = bmesh.new()
        rangs = []
        for r, z in profil:
            if r < 1e-4:
                rangs.append([bm.verts.new((0, 0, z))])
            else:
                rangs.append([bm.verts.new((r * math.cos(2 * math.pi * i / seg), r * math.sin(2 * math.pi * i / seg), z))
                              for i in range(seg)])
        for a, b in zip(rangs, rangs[1:]):
            for i in range(seg):
                j = (i + 1) % seg
                q = [a[i % len(a)], a[j % len(a)], b[j % len(b)], b[i % len(b)]]
                u = []
                for v in q:
                    if v not in u:
                        u.append(v)
                if len(u) >= 3:
                    bm.faces.new(u)
        self.ajoute(bm, couleur, Matrix.Translation(pos) @ (rot or Matrix.Identity(4)))

    def galet(self, pos, taille, couleur, graine, sub=2, bosse=0.22, varie=0.25):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
        g = Vector((graine * 7.3, graine * 1.7, graine * 3.1))
        for v in bm.verts:
            v.co *= 1.0 + bosse * noise.noise(v.co * 1.3 + g)
        m = Matrix.Translation(pos) @ Matrix.Rotation(graine * 2.4, 4, 'Z') @ Matrix.Diagonal((*taille, 1.0))
        self.ajoute(bm, couleur, m, varie)

    def finir(self, mat, sol=True):
        me = bpy.data.meshes.new(self.nom)
        me.from_pydata(self.verts, [], self.faces)
        me.update()
        for p in me.polygons:
            p.use_smooth = True
        # Occlusion : 40 rayons par sommet, le sol compte (pied des objets plus sombre)
        vs = list(self.verts)
        fs = [list(f) for f in self.faces]
        if sol:
            n = len(vs)
            vs += [Vector(c) for c in ((-9, -9, 0), (9, -9, 0), (9, 9, 0), (-9, 9, 0))]
            fs.append([n, n + 1, n + 2, n + 3])
        arbre = BVHTree.FromPolygons(vs, fs)
        dirs = []
        for i in range(40):
            z = 1 - (2 * i + 1) / 40
            a = i * 2.39996
            r = math.sqrt(1 - z * z)
            dirs.append(Vector((r * math.cos(a), r * math.sin(a), z)))
        att = me.color_attributes.new('Col', 'FLOAT_COLOR', 'POINT')
        for v in me.vertices:
            no = v.normal
            tot = libre = 0.0
            for d in dirs:
                w = d.dot(no)
                if w <= 0.05:
                    continue
                tot += w
                touche = arbre.ray_cast(v.co + no * 0.006, d, 0.7)
                libre += w if touche[0] is None else w * 0.8 * (touche[3] / 0.7)
            ao = libre / tot if tot else 1.0
            if v.co.z < -0.01:
                ao = 0.3
            att.data[v.index].color = (*self.cols[v.index], 0.25 + 0.75 * ao)
        me.color_attributes.active_color = att
        me.materials.append(mat)
        return me


def RX(d): return Matrix.Rotation(math.radians(d), 4, 'X')
def RY(d): return Matrix.Rotation(math.radians(d), 4, 'Y')
def RZ(d): return Matrix.Rotation(math.radians(d), 4, 'Z')


# ---------------------------------------------------------------- les objets (façade vers -Y)

def borne():
    o = Objet('borne')
    o.tour([(0, -0.05), (0.135, -0.05), (0.14, 0.015), (0.125, 0.045), (0.06, 0.055)], (0, 0, 0), VERT)
    o.tour([(0.06, 0.05), (0.052, 0.07), (0.06, 0.09)], (0, 0, 0), OR, 12)
    r, cz = 0.115, 0.185
    prof = [(r * math.sin(a), cz - r * math.cos(a)) for a in [math.pi * k / 10 for k in range(0, 11)]]
    o.tour([(max(a, 0.0), z) for a, z in prof], (0, 0, 0), (0.98, 0.97, 0.94))
    return o


def banc():
    o = Objet('banc')
    for s in (-1, 1):
        o.boite((0.10, 0.50, 0.09), (0.62 * s, 0.0, 0.03), PIERRE, 0.03)
        o.boite((0.085, 0.10, 0.42), (0.62 * s, -0.17, 0.23), BOIS_F, 0.025)
        o.boite((0.085, 0.10, 0.92), (0.62 * s, 0.20, 0.46), BOIS_F, 0.025, RX(-9))
        o.boite((0.10, 0.54, 0.07), (0.62 * s, 0.0, 0.40), BOIS_F, 0.025)
        o.boite((0.11, 0.50, 0.06), (0.74 * s, -0.02, 0.64), BOIS, 0.028)
        o.boite((0.085, 0.08, 0.24), (0.74 * s, -0.20, 0.52), BOIS_F, 0.02)
    for k in range(4):
        o.boite((1.62, 0.115, 0.05), (0, -0.21 + 0.135 * k, 0.455), BOIS, 0.02)
    for k in range(3):
        o.boite((1.62, 0.045, 0.125), (0, 0.205 + 0.026 * k, 0.60 + 0.155 * k), BOIS, 0.02, RX(-9))
    return o


def panneau():
    o = Objet('panneau')
    for s in (-1, 1):
        o.boite((0.13, 0.13, 1.72), (0.60 * s, 0, 0.82), BOIS_F, 0.03)
        for k, (dx, dy, t) in enumerate([(-.14, -.1, .13), (.12, -.13, .15), (.02, .15, .14), (.17, .07, .10)]):
            o.galet((0.60 * s + dx, dy, 0.04), (t, t * .85, t * .75), PIERRE, 3 + k + 5 * s)
    o.boite((1.14, 0.07, 0.86), (0, 0, 1.02), BOIS, 0.03)
    o.boite((1.00, 0.04, 0.72), (0, -0.035, 1.02), CREME, 0.018)
    o.boite((0.95, 0.04, 0.67), (0, -0.045, 1.02), VERT, 0.016)
    for s in (-1, 1):  # petit toit à deux pans
        o.boite((0.86, 0.36, 0.06), (0.37 * s, 0, 1.755), BOIS, 0.025, RY(17 * s))
    o.boite((0.10, 0.40, 0.09), (0, 0, 1.885), BOIS_F, 0.03)
    return o


def lave_balles():
    o = Objet('lave_balles')
    o.tour([(0, -0.04), (0.17, -0.04), (0.17, 0.03), (0.14, 0.055), (0.045, 0.07), (0.04, 0.70)], (0, 0, 0), METAL, 14)
    o.tour([(0.04, 0.66), (0.115, 0.69), (0.125, 0.73), (0.125, 0.99), (0.11, 1.03), (0, 1.04)], (0, 0, 0), ROUGE, 16)
    o.tour([(0.127, 0.83), (0.132, 0.835), (0.132, 0.885), (0.127, 0.89)], (0, 0, 0), CREME, 16)
    o.tour([(0.02, 1.02), (0.02, 1.12), (0.05, 1.135), (0.055, 1.17), (0.035, 1.20), (0, 1.205)], (0, 0, 0), OR, 12)
    o.boite((0.03, 0.02, 0.42), (0.15, -0.03, 0.62), CREME, 0.008)  # serviette
    return o


def massif(nom, graine):
    """Massif de fleurs en forme de haricot, bordé de galets."""
    o = Objet(nom)
    rnd = random.Random(graine)

    def bord(a):
        r = 1.0 + 0.13 * math.cos(2 * a + graine) - 0.16 * math.exp(-((a - 4.7) / 0.55) ** 2)
        return Vector((1.75 * r * math.cos(a), 0.85 * r * math.sin(a), 0))
    bm = bmesh.new()
    haut = bm.verts.new((0, 0, 0.26))
    n = 24
    an = []
    for t, z in ((0.5, 0.22), (0.85, 0.11), (1.02, -0.12)):
        an.append([bm.verts.new(bord(2 * math.pi * i / n) * t + Vector((0, 0, z))) for i in range(n)])
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((haut, an[0][i], an[0][j]))
        for a, b in zip(an, an[1:]):
            bm.faces.new((a[i], b[i], b[j], a[j]))
    o.ajoute(bm, TERRE)
    a = 0.0
    k = 0
    while a < 2 * math.pi - 0.12:
        t = rnd.uniform(0.11, 0.17)
        p = bord(a)
        o.galet((p.x, p.y, 0.035), (t * 1.15, t, t * 0.8), PIERRE, graine + k)
        a += 2.05 * t / max(0.6, math.hypot(1.75 * math.sin(a), 0.85 * math.cos(a)))
        k += 1
    # Touffes de feuillage, plus hautes au centre, puis les fleurs dessus, par groupes de couleur
    for i in range(15):
        a = i * 2.39996
        t = math.sqrt((i + 0.5) / 15) * 0.80
        p = bord(a % (2 * math.pi)) * t
        h = 0.30 - 0.15 * t + rnd.uniform(-0.03, 0.04)
        r = rnd.uniform(0.21, 0.29)
        z0 = 0.24 * (1 - t * t) + 0.02
        o.galet((p.x, p.y, z0 + h * 0.4), (r, r, h), FEUILLE, graine + 40 + i, 2, 0.35, 0.5)
        c = FLEURS[(i + graine) % 4 if i % 3 else graine % 4]
        for q in range(5):
            b = q * 2.39996 + i
            u = math.sqrt((q + 0.3) / 5) * 0.92
            s = rnd.uniform(0.042, 0.062)
            o.galet((p.x + r * u * math.cos(b), p.y + r * u * math.sin(b), z0 + h * 0.4 + h * 1.0 * math.sqrt(1 - u * u * 0.8) + 0.015),
                    (s, s, s * 0.8), c, q + i, 1, 0.0, 0.0)
    return o


def roches(nom, graine):
    o = Objet(nom)
    o.galet((0, 0, 0.16), (0.58, 0.44, 0.42), PIERRE, graine, 3, 0.35)
    o.galet((0.62, -0.18, 0.07), (0.33, 0.28, 0.24), (0.52, 0.50, 0.47), graine + 1, 2, 0.35)
    o.galet((-0.50, -0.32, 0.04), (0.22, 0.20, 0.16), PIERRE, graine + 2, 2, 0.3)
    for i in range(5):
        a = i * 1.3 + graine
        o.galet((0.62 * math.cos(a), 0.5 * math.sin(a) - 0.05, 0.05), (0.17, 0.15, 0.15), FEUILLE, graine + 9 + i, 2, 0.4, 0.5)
    return o


def sac():
    """Sac de golf sur ses pattes, clubs dépassant."""
    o = Objet('sac')
    inc = RX(-14)
    o.tour([(0, 0.0), (0.135, 0.0), (0.15, 0.04), (0.14, 0.12), (0.135, 0.62), (0.16, 0.70), (0.165, 0.78), (0.14, 0.80), (0.13, 0.74), (0, 0.72)], (0, 0, 0.03), (0.12, 0.30, 0.56), 16, inc)
    for z, c in ((0.16, OR), (0.56, OR)):
        o.tour([(0.150, z), (0.156, z + 0.012), (0.156, z + 0.04), (0.150, z + 0.052)], (0, 0, 0.03), c, 16, inc)
    o.boite((0.20, 0.10, 0.30), (0, -0.07, 0.36), (0.09, 0.23, 0.45), 0.04, inc)
    o.boite((0.14, 0.05, 0.14), (0, -0.14, 0.34), CREME, 0.02, inc)
    for s in (-1, 1):
        o.tour([(0.012, 0.0), (0.012, 0.74)], (0.20 * s, 0.30, 0.0), METAL, 6, RX(26) @ RY(-11 * s))
    for i, (x, y, h, t) in enumerate([(-.06, -.03, .98, 0), (.05, -.05, 1.02, 0), (.0, .05, 1.06, 1), (-.07, .06, 1.10, 1), (.08, .04, .95, 0)]):
        o.tour([(0.008, 0.6), (0.008, h)], (x, y, 0.03), (0.75, 0.77, 0.80), 6, inc)
        p = inc @ Vector((0, 0, h)) + Vector((x, y, 0.03))
        if t:
            o.galet(p + Vector((0.03, 0, 0.01)), (0.075, 0.055, 0.05), (ROUGE, VERT)[i % 2], i, 2, 0.0, 0.0)
        else:
            o.boite((0.09, 0.022, 0.055), p + Vector((0.03, 0, 0.01)), (0.80, 0.82, 0.85), 0.01, RY(18))
    return o


def cloture():
    """Clôture de perches : deux poteaux, deux perches, 2,4 m."""
    o = Objet('cloture')
    for x in (-1.2, 1.2):
        o.boite((0.13, 0.13, 1.05), (x, 0, 0.45), BOIS_F, 0.035)
        o.boite((0.17, 0.17, 0.05), (x, 0, 0.985), BOIS, 0.02)
    for z, a in ((0.42, 1.2), (0.76, -1.0)):
        o.boite((2.55, 0.075, 0.11), (0, 0.0, z), BOIS, 0.03, RY(a))
    return o


def tonneau():
    """Demi-tonneau fleuri."""
    o = Objet('tonneau')
    o.tour([(0, -0.04), (0.27, -0.04), (0.33, 0.14), (0.35, 0.28), (0.34, 0.44), (0.30, 0.45), (0.29, 0.38), (0, 0.38)], (0, 0, 0), BOIS, 18)
    for z, r in ((0.07, 0.312), (0.35, 0.352)):
        o.tour([(r - 0.01, z - 0.03), (r + 0.008, z - 0.02), (r + 0.008, z + 0.02), (r - 0.01, z + 0.03)], (0, 0, 0), METAL, 18)
    rnd = random.Random(4)
    for i in range(8):
        a = i * 2.39996
        q = 0.22 * math.sqrt((i + 0.4) / 8)
        p = Vector((q * math.cos(a), q * math.sin(a), 0.47))
        o.galet(p, (0.14, 0.14, 0.15), FEUILLE, 60 + i, 2, 0.35, 0.5)
        for k in range(4):
            b = k * 1.7 + i
            o.galet(p + Vector((0.09 * math.cos(b), 0.09 * math.sin(b), 0.10 + 0.03 * rnd.random())), (0.046, 0.046, 0.036), FLEURS[(i + k) % 3], k, 1, 0.0, 0.0)
    return o


def voiturette():
    """Voiturette de golf, formes rondes (avant vers -Y)."""
    o = Objet('voiturette')
    blanc, noir = (0.96, 0.95, 0.91), (0.13, 0.14, 0.16)
    o.boite((1.20, 2.25, 0.16), (0, 0.0, 0.36), noir, 0.06)
    o.boite((1.16, 0.62, 0.44), (0, -0.93, 0.58), VERT, 0.16, RX(-6), 4)       # capot
    o.boite((1.10, 0.10, 0.30), (0, -0.62, 0.86), VERT, 0.05, RX(-14))          # tableau de bord
    o.boite((1.20, 0.95, 0.40), (0, 0.72, 0.58), VERT, 0.14, None, 4)           # arrière
    o.boite((1.12, 0.50, 0.17), (0, 0.34, 0.84), CREME, 0.07, None, 3)          # assise
    o.boite((1.12, 0.15, 0.48), (0, 0.63, 1.10), CREME, 0.07, RX(-9), 3)        # dossier
    o.boite((1.14, 0.46, 0.05), (0, 1.02, 0.80), noir, 0.02)
    o.boite((1.36, 1.95, 0.09), (0, 0.05, 1.99), blanc, 0.045, None, 3)         # toit
    for s in (-1, 1):
        o.boite((0.05, 0.05, 1.25), (0.56 * s, -0.66, 1.38), noir, 0.015, RX(-9))
        o.boite((0.05, 0.05, 1.22), (0.56 * s, 0.78, 1.38), noir, 0.015, RX(4))
        o.galet((0.36 * s, -1.22, 0.64), (0.10, 0.06, 0.09), (1.0, 0.95, 0.70), 1, 2, 0.0, 0.0)
        o.galet((0.45 * s, 1.18, 0.60), (0.07, 0.04, 0.06), ROUGE, 1, 2, 0.0, 0.0)
        for y in (-0.82, 0.78):
            for r1, r2, e, c in ((0.0, 0.25, 0.11, noir), (0.0, 0.14, 0.125, blanc), (0.0, 0.05, 0.14, OR)):
                o.tour([(0, -e), (r2 * 0.9, -e), (r2, -e * 0.6), (r2, e * 0.6), (r2 * 0.9, e), (0, e)], (0.56 * s, y, 0.25), c, 18, RY(90))
    o.tour([(0.02, 0.0), (0.02, 0.42)], (-0.28, -0.60, 0.82), noir, 8, RX(-38))
    o.tour([(0.15, -0.016), (0.17, 0.0), (0.15, 0.016), (0.13, 0.0), (0.15, -0.016)], (-0.28, -0.36, 1.14), noir, 18, RX(-38))
    for i, x in enumerate((-0.27, 0.27)):  # deux sacs à l'arrière
        o.tour([(0, 0.0), (0.13, 0.0), (0.13, 0.62), (0.15, 0.70), (0, 0.69)], (x, 1.06, 0.82), (ROUGE, (0.12, 0.30, 0.56))[i], 14, RX(-8))
        for k in range(4):
            a = k * 1.57 + 0.5
            o.tour([(0.008, 0.6), (0.008, 0.92)], (x + 0.06 * math.cos(a), 1.06 + 0.06 * math.sin(a), 0.82), (0.75, 0.77, 0.80), 5, RX(-8))
            o.galet((x + 0.06 * math.cos(a), 1.19 + 0.06 * math.sin(a), 1.74), (0.055, 0.04, 0.04), (METAL, CREME, VERT, METAL)[k], k, 1, 0.0, 0.0)
    return o


# ---------------------------------------------------------------- la scène

def materiau():
    m = bpy.data.materials.new('objets')
    if hasattr(m, 'use_nodes'):
        m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    bsdf.inputs['Roughness'].default_value = 0.7
    vc = nt.nodes.new('ShaderNodeVertexColor')
    vc.layer_name = 'Col'
    mul = nt.nodes.new('ShaderNodeVectorMath')
    mul.operation = 'SCALE'
    nt.links.new(vc.outputs['Color'], mul.inputs[0])
    nt.links.new(vc.outputs['Alpha'], mul.inputs['Scale'])
    nt.links.new(mul.outputs['Vector'], bsdf.inputs['Base Color'])
    return m


def terrain(coll):
    """Le sol du jeu autour du départ (repère de travail, pas exporté). Renvoie la hauteur en (x, y du trou)."""
    if not TERRAIN or not os.path.exists(TERRAIN + '.json'):
        return lambda x, y: 0.0
    import numpy as np
    with open(TERRAIN + '.json') as f:
        j = json.load(f)
    h = np.fromfile(TERRAIN + '.f32', dtype=np.float32).reshape(j['ny'], j['nx'])

    def z(x, y):
        return float(h[int(round((y - j['y0']) / j['res'])), int(round((x - j['x0']) / j['res']))])
    nx, ny, pas = 81, 121, 0.5
    vs = [(-20 + i * pas, -(-15 + k * pas), z(-20 + i * pas, -15 + k * pas)) for k in range(ny) for i in range(nx)]
    fs = [(k * nx + i, (k + 1) * nx + i, (k + 1) * nx + i + 1, k * nx + i + 1) for k in range(ny - 1) for i in range(nx - 1)]
    me = bpy.data.meshes.new('sol_jeu')
    me.from_pydata(vs, [], fs)
    for p in me.polygons:
        p.use_smooth = True
    mats = []
    for nom, c in (('gazon', (0.36, 0.59, 0.19)), ('gazon_depart', (0.45, 0.70, 0.25))):
        m = bpy.data.materials.new(nom)
        if hasattr(m, 'use_nodes'):
            m.use_nodes = True
        b = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
        b.inputs['Base Color'].default_value = (*lin(c), 1)
        b.inputs['Roughness'].default_value = 1.0
        mats.append(m)
        me.materials.append(m)
    for p in me.polygons:
        if abs(p.center.x) < 4 and abs(p.center.y) < 6:
            p.material_index = 1
    me.update()
    coll.objects.link(bpy.data.objects.new('sol_jeu', me))
    return z


# nom du noeud, objet, x et y du trou, angle (0 = façade vers le joueur au départ)
DISPOSITION = {2: [
    ('borne_g', 'borne', 2.05, 5.1, 0), ('borne_d', 'borne', -2.05, 5.1, 0),
    ('panneau', 'panneau', -4.7, 15.6, 14), ('massif_1', 'massif_a', -4.8, 14.2, 8),
    ('massif_2', 'massif_b', 5.6, 17.0, -12), ('roches_1', 'roches', -7.2, 16.4, 30),
    ('roches_2', 'roches', 7.9, 18.2, 150), ('banc', 'banc', 6.4, 2.2, 78), ('lave_balles', 'lave_balles', 5.9, 4.6, 70),
    ('sac', 'sac', 5.6, 6.9, 40), ('tonneau_1', 'tonneau', 2.95, 8.6, 0), ('tonneau_2', 'tonneau', -2.95, 8.6, 90),
    ('voiturette', 'voiturette', 11.0, 29.0, 125), ('cloture_1', 'cloture', -9.0, 8.0, 92), ('cloture_2', 'cloture', -9.1, 10.4, 93),
    ('cloture_3', 'cloture', -9.3, 12.8, 96),
], 1: [
    ('borne_g', 'borne', 2.05, 5.1, 0), ('borne_d', 'borne', -2.05, 5.1, 0),
    ('panneau', 'panneau', 4.6, 15.4, -14), ('massif_1', 'massif_a', 4.7, 14.0, -8),
    ('massif_2', 'massif_b', -5.6, 16.6, 12), ('roches_1', 'roches', 7.3, 16.6, 150), ('roches_2', 'roches', -8.0, 18.0, 30),
    ('banc', 'banc', -6.4, 2.2, -78), ('lave_balles', 'lave_balles', -5.9, 4.6, -70), ('sac', 'sac', -5.7, 6.9, -40),
    ('tonneau_1', 'tonneau', 2.95, 8.6, 40), ('tonneau_2', 'tonneau', -2.95, 8.6, 10),
    ('voiturette', 'voiturette', -10.0, 30.0, -125), ('cloture_1', 'cloture', 9.0, 8.0, 88), ('cloture_2', 'cloture', 9.1, 10.4, 87),
    ('cloture_3', 'cloture', 9.3, 12.8, 84),
]}


def faire():
    # Fichier neuf : on ne remplace jamais une scène dans la fenêtre ouverte (Blender 5.3 plante alors
    # en évaluant des objets supprimés). Ce script tourne en arrière-plan et enregistre un .blend.
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.name = NOM
    decor = bpy.data.collections.new('Decor (pas exporté)')
    objets = bpy.data.collections.new('Objets du départ')
    sc.collection.children.link(decor)
    sc.collection.children.link(objets)
    z = terrain(decor)
    mat = materiau()
    modeles = {}
    for nom, o in (('borne', borne()), ('banc', banc()), ('panneau', panneau()), ('lave_balles', lave_balles()),
                   ('massif_a', massif('massif_a', 1)), ('massif_b', massif('massif_b', 6)), ('roches', roches('roches', 4)),
                   ('sac', sac()), ('cloture', cloture()), ('tonneau', tonneau()), ('voiturette', voiturette())):
        modeles[nom] = o.finir(mat)
    tris = 0
    for nom, mod, x, y, ang in DISPOSITION.get(TROU, DISPOSITION[2 - TROU % 2]):
        ob = bpy.data.objects.new(nom, modeles[mod])
        ob.modifiers.new('Normales', 'WEIGHTED_NORMAL').keep_sharp = True
        ob.location = (x, -y, z(x, y))
        ob.rotation_euler.z = math.radians(180 + ang)
        objets.objects.link(ob)
        t = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        tris += t
        print('%-12s %5d triangles' % (nom, t))

    print('total %d triangles' % tris)
    # Soleil du jeu (look.gdshaderinc) et œil du joueur
    sol = bpy.data.objects.new('Soleil', bpy.data.lights.new('Soleil', 'SUN'))
    sol.data.energy = 4.0
    sol.data.color = (1.0, 0.9, 0.74)
    sol.rotation_euler = Vector((-0.7018, 0.5848, 0.4067)).to_track_quat('Z', 'Y').to_euler()
    decor.objects.link(sol)
    cam = bpy.data.objects.new('Oeil du joueur', bpy.data.cameras.new('Oeil du joueur'))
    cam.location = (0, 4.5, z(0, 0) + 1.5)
    cam.rotation_euler = (Vector((0, -22, z(0, 0) - 2.7)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    cam.data.sensor_fit = 'VERTICAL'
    cam.data.angle = math.radians(52)
    decor.objects.link(cam)
    sc.camera = cam
    sc.render.resolution_x, sc.render.resolution_y = 1080, 2160
    monde = bpy.data.worlds.new('Ciel')
    monde.color = (0.45, 0.55, 0.75)
    sc.world = monde
    return sc, objets


def exporter(sc, objets):
    os.makedirs(os.path.dirname(SORTIE), exist_ok=True)
    bpy.context.view_layer.update()
    for ob in sc.objects:
        ob.select_set(ob.name in objets.objects)
    bpy.ops.export_scene.gltf(filepath=SORTIE, export_format='GLB', use_selection=True, export_apply=True,
                              export_yup=True, export_materials='NONE', export_texcoords=False,
                              export_vertex_color='ACTIVE', export_animations=False)
    print('écrit', SORTIE, os.path.getsize(SORTIE))

def cadrer():
    """Montre la scène dans la vue 3D de la fenêtre ouverte."""
    for w in bpy.context.window_manager.windows:
        for a in w.screen.areas:
            if a.type == 'VIEW_3D':
                s = a.spaces.active
                s.shading.type = 'MATERIAL'
                s.shading.use_scene_lights = True
                s.shading.use_scene_world = False
                s.overlay.show_floor = False
                r3 = s.region_3d
                r3.view_perspective = 'PERSP'
                r3.view_location = (0, -10, 0.3)
                r3.view_distance = 19
                r3.view_rotation = (Vector((2, 14, 8))).to_track_quat('Z', 'Y')


if __name__ == '__main__':
    scene, coll_objets = faire()
    exporter(scene, coll_objets)
    cadrer()
    BLEND = globals().get('BLEND') or os.environ.get('BLEND')
    if BLEND:
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)
