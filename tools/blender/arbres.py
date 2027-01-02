"""Arbres et arbustes du style dessin : volumes pleins, arrondis, peints par sommet (aucune texture, aucune
transparence : peu coûteux sur téléphone).

    PROJET=<dossier du projet> [BLEND=<scène à enregistrer>] \
        blender --background --factory-startup --python-exit-code 3 --python tools/blender/arbres.py

Écrit assets/parcours/objets/arbres.glb : pour chaque modèle, <nom>_pres, _moyen et _loin, pied à l'origine.
Couleur : RVB peint, alpha = occlusion (lancer de rayons). UV.x : 1 = feuillage, 0 = bois ; UV.y : hauteur 0..1.
UV2 : place dans grain_<arbre>.png (feuillage et écorce, tools/blender/grains.py). Petites feuilles détachées : UV.x = 2.
Les trois niveaux partagent les mêmes bouquets. TEXCOORD_2 à 7 (CUSTOM0 à 2 dans Godot) : où chaque sommet doit
aller pour prendre exactement la forme, la normale et la couleur du niveau suivant. Le jeu glisse de l'un à
l'autre avec la distance : aucun saut visible quand la caméra vole au-dessus des arbres.
Le jeu les met à la hauteur et au rayon de couronne de la physique (game/world/forest.gd).
"""
import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

PROJET = os.environ['PROJET']
SUD = os.environ.get('JEU') == 'sud'  # JEU=sud : grands pins et buissons en fleurs (Val-Pinède), dans arbres_sud.glb
SORTIE = os.path.join(PROJET, 'assets', 'parcours', 'objets', 'arbres_sud.glb' if SUD else 'arbres.glb')

ECORCE = (0.41, 0.34, 0.28)  # frêne : gris brun
ECORCE_ROUSSE = (0.41, 0.30, 0.22)  # chêne : brun chaud
ECORCE_ERABLE = (0.46, 0.41, 0.36)  # érable : gris
ECORCE_SAPIN = (0.42, 0.29, 0.22)  # sapin : roux
BOULEAU = (0.88, 0.85, 0.79)


def lin(c):
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(x + (y - x) * t for x, y in zip(a, b))


TUILE = 2.6  # m couverts par l'image des feuilles, sur un arbre de 10 m (écorce : 1 tour x 2 m)

DIRS = []
for _i in range(48):
    _z = 1 - (2 * _i + 1) / 48
    _a = _i * 2.39996
    _r = math.sqrt(1 - _z * _z)
    DIRS.append(Vector((_r * math.cos(_a), _r * math.sin(_a), _z)))


class Maille:
    def __init__(self):
        self.v, self.n, self.c, self.f, self.u, self.t = [], [], [], [], [], []
        self.piece = []  # bouquet du sommet (-1 bois, -2 cœur sombre, -3 sapin, -4 petite feuille)
        self.base = {}  # petite feuille : le point où elle se replie
        self.cadre = {}  # petite feuille : clé -> son losange, cible du niveau précédent
        self.centre = None
        self.cible = None

    def sommet(self, p, n, c, feuille, uv=(0.0, 0.0), piece=-1):
        self.piece.append(piece)
        self.v.append(Vector(p))
        self.n.append(Vector(n).normalized())
        self.c.append(c)
        self.u.append(feuille)
        self.t.append(uv)
        return len(self.v) - 1


def noyau(lobes, tris, graine, grain):
    """Union arrondie de boules aplaties (x, y, z, rayon, aplatissement), bosselée, réduite à ~tris triangles."""
    bm = bmesh.new()
    for x, y, z, r, k in lobes:
        m = Matrix.Translation((x, y, z)) @ Matrix.Diagonal((r, r, r * k, 1.0))
        bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0, matrix=m)
    me = bpy.data.meshes.new('noyau')
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new('noyau', me)
    bpy.context.scene.collection.objects.link(ob)
    r = ob.modifiers.new('r', 'REMESH')
    r.mode = 'VOXEL'
    r.voxel_size = grain
    s = ob.modifiers.new('s', 'SMOOTH')
    s.iterations = 3
    s.factor = 0.5
    dg = bpy.context.evaluated_depsgraph_get()
    me2 = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    ob.modifiers.clear()
    ob.data = me2
    g = Vector((graine * 7.3, graine * 1.7, graine * 3.1))
    nrm = [v.normal.copy() for v in me2.vertices]
    for v, n in zip(me2.vertices, nrm):
        v.co += n * grain * 1.7 * noise.noise(v.co * (0.16 / grain) + g)
    me2.update()
    d = ob.modifiers.new('d', 'DECIMATE')
    d.ratio = min(1.0, tris / max(1, sum(len(p.vertices) - 2 for p in me2.polygons)))
    t = ob.modifiers.new('t', 'TRIANGULATE')
    dg = bpy.context.evaluated_depsgraph_get()
    out = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bpy.data.objects.remove(ob)
    return out


def occlusion(arbre, p, n, portee):
    tot = libre = 0.0
    for d in DIRS:
        w = d.dot(n)
        if w <= 0.05:
            continue
        tot += w
        h = arbre.ray_cast(p + n * 0.03 * portee, d, portee)
        libre += w if h[0] is None else w * 0.7 * h[3] / portee
    return libre / tot if tot else 1.0


def tube(ma, rangs, seg, uv0=0.0):
    """Peau d'écorce sur des anneaux [(centre, axe1, axe2, rayon(angle), couleur(angle), occlusion, v)]."""
    prec = None
    for c, e1, e2, ray, coul, ao, v in rangs:
        rg = []
        for i in range(seg + 1):  # dernier = premier, pour la couture de l'image
            a = 2 * math.pi * (i % seg) / seg
            d = e1 * math.cos(a) + e2 * math.sin(a)
            rg.append(ma.sommet(c + d * ray(a), d, (*lin(coul(a, d)), ao), 0.0, (uv0 + i / seg, v)))
        if prec:
            for i in range(seg):
                ma.f += [(prec[i], prec[i + 1], rg[i + 1]), (prec[i], rg[i + 1], rg[i])]
        prec = rg


def branche(ma, a, b, ra, rb, seg, couleur, niv=0, graine=1):
    """Branche courbe et effilée de a à b ; de près, deux rameaux en partent."""
    a, b = Vector(a), Vector(b)
    rnd = random.Random(graine)
    long = (b - a).length
    plie = Vector((0, 0, -0.10 * long)) + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), 0)) * 0.05 * long
    pts = [a.lerp(b, t) + plie * 4 * t * (1 - t) for t in ((0, 0.18, 0.42, 0.7, 1.0) if niv == 0 else (0, 0.35, 1.0))]
    rangs = []
    e1 = None
    for k, p in enumerate(pts):
        t = (p - a).length / long
        ax = (pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)]).normalized()
        e1 = ax.orthogonal().normalized() if e1 is None else (e1 - ax * e1.dot(ax)).normalized()
        r = (ra + (rb - ra) * t) * (1.25 if k == 0 else 1.0)
        # dessous plus sombre : la branche a du volume même sous la couronne
        rangs.append((p, e1, ax.cross(e1), lambda _a, r=r: r, lambda _a, d: mix(tuple(v * 0.62 for v in couleur), couleur, d.z * 0.7 + 0.6),
                      0.75 - 0.25 * t, long * t * 0.5))
    tube(ma, rangs, seg, graine * 0.37)
    if niv == 0 and ra > 0.1:
        for k in (2, 3):
            d = ((b - a).normalized() + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(0.2, 0.9))) * 0.8).normalized()
            branche(ma, pts[k], pts[k] + d * long * 0.45, ra * 0.5, rb * 0.4, 4, couleur, 1, graine + k)


def tronc(ma, pts, seg, couleur, bouleau=False):
    """pts = [(x, y, z, rayon)]. Pied évasé en racines, tronc légèrement noueux ; l'écorce est dans grain_<arbre>.png.
    Le pied est plus sombre, le haut aussi (sous la couronne)."""
    loin = seg <= 4
    if not loin:  # anneaux intermédiaires, en courbe douce
        q = []
        for k in range(len(pts) - 1):
            p0, p1, p2, p3 = (Vector(pts[max(0, min(len(pts) - 1, k + j))]) for j in (-1, 0, 1, 2))
            for t in ((0, 0.5) if p2[2] - p1[2] > 0.9 and seg >= 12 else (0,)):
                q.append(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
        pts = q + [Vector(pts[-1])]
    n = len(pts)
    rangs = []
    for k, (x, y, z, r) in enumerate(pts):
        def ray(a, z=z, r=r):
            if loin:
                return r
            rac = max(0.0, 1.0 - max(z, 0.0) / 0.75) ** 1.5
            return r * (1.0 + 0.50 * rac * max(0.0, math.cos(a * 4 + 0.6 + 0.8 * math.sin(a))) ** 1.5
                        + 0.07 * noise.noise(Vector((math.cos(a) * 1.5, math.sin(a) * 1.5, z * 0.9))))

        def coul(a, d, z=z):
            if bouleau:
                return mix((0.42, 0.36, 0.30), couleur, 0.15 + max(z, 0.0) * 1.1)
            c = mix(couleur, tuple(v * 0.80 for v in couleur), max(0.0, 1.0 - z))
            t = noise.noise(Vector((d.x * 2.1, d.y * 2.1, z * 0.5)))
            return mix(c, (0.47, 0.44, 0.39) if t > 0 else tuple(v * 0.7 for v in c), abs(t) * 0.9)
        rangs.append((Vector((x, y, z)), Vector((1, 0, 0)), Vector((0, 1, 0)), ray, coul, 0.50 if k == 0 else (0.45 if k == n - 1 else 0.95), z * 0.5))
    tube(ma, rangs, seg)


# Demi-contours de feuille : (le long 0..1, largeur en demi-largeurs), de la queue à la pointe
FORMES = {'ovale': [(0.0, 0.0), (0.20, 0.82), (0.52, 1.0), (1.0, 0.0)],
          'ronde': [(0.0, 0.0), (0.16, 0.95), (0.50, 1.12), (1.0, 0.0)],
          'chene': [(0.0, 0.0), (0.22, 0.62), (0.34, 0.42), (0.52, 1.05), (0.66, 0.60), (0.80, 0.78), (1.0, 0.0)],
          'rameau': [(0.0, 0.0), (0.22, 0.95), (0.29, 0.45), (0.50, 0.90), (0.57, 0.38), (0.78, 0.60), (1.0, 0.0)],
          'erable': [(0.0, 0.0), (0.08, 1.05), (0.30, 0.50), (0.55, 1.45), (0.66, 0.50), (1.0, 0.0)]}
# Feuilles découpées (érable, chêne, rameaux de sapin) de près : 2 à 7 fois plus de triangles pour un gain peu
# visible sur téléphone (essai du 19 déc.). Désactivé : losanges simples, l'écorce et les branches restent.
DECOUPE = False
PLI = 0.42  # le long : la plus grande largeur du losange simplifié


def feuille(ma, p0, av, co, d, lo, la, no, col, cb, cle, uv, forme=None, pas=0.0):
    """Une feuille. forme : pliée sur sa nervure, les deux moitiés prennent la lumière différemment (de près) ;
    sinon un losange. Chaque sommet sait où il tombe sur le losange du niveau suivant (viser)."""
    def place(s, t):
        return p0 + av * lo * s + co * lo * la * t

    def pose(s, t, p, n, k):  # pas > 0 : l'image est dépliée le long de la feuille (aiguilles)
        i = ma.sommet(p, n, (*(min(1.0, x * k) for x in col[:3]), col[3]), 2.0, (uv[0] + t * la * lo * pas, uv[1] + s * lo * pas), -4)
        ma.base[i] = (p0, no, cb, cle, (s, t))
        return i
    if cle:
        ma.cadre[cle] = (place, d * lo, no, col)
    if forme is None:
        ix = [pose(s, t, place(s, t) - d * lo * (0.15 if s == 1.0 else 0.0), no, 1.0) for s, t in ((0, 0), (PLI, 1), (1, 0), (PLI, -1))]
        ma.f += [(ix[0], ix[1], ix[2]), (ix[0], ix[2], ix[3])]
        return
    contour = FORMES[forme]
    for c in (1, -1):
        n2 = (no - co * 0.55 * c).normalized()
        k = 1.08 if c > 0 else 0.86
        ce = pose(0.36, 0.0, place(0.36, 0) - d * lo * 0.03, n2, k * 0.92)
        ix = [pose(s, t * c, place(s, t * c) + d * lo * (0.10 * min(t, 1.0) - 0.22 * s * s), n2, k * (0.72 + 0.42 * s)) for s, t in contour]
        ma.f += [(ce, a, b) if c > 0 else (ce, b, a) for a, b in zip(ix, ix[1:])]


def sur_losange(cadre, s, t):
    """Le point (s, t) ramené sur le losange simplifié, dans son plan."""
    place, haut, no, col = cadre
    a = min(abs(t), s / PLI, (1.0 - s) / (1.0 - PLI))
    return place(s, math.copysign(a, t)) - haut * 0.15 * max(0.0, s - PLI * a), no, col


def feuillage(ma, lobes, bas, haut, nb, rayon, niv, graine, grain, nfeu=(16, 12), tfeu=0.42, forme='ovale'):
    """Couronne en bouquets : des boules bosselées posées sur la forme d'ensemble (lobes), serrées l'une contre
    l'autre, sur un cœur sombre. nb et rayon = (près et moyen, loin). Les bouquets lointains sont les premiers des
    bouquets proches, en plus gros. nfeu = (grandes, petites) feuilles qui dépassent de chaque
    bouquet (tfeu : longueur) : les grandes restent à moyenne distance, les petites ne sont dessinées que de près."""
    me = noyau(lobes, 700, graine, grain)
    loin = niv == 2
    rnd = random.Random(graine)
    vs = [v.co.copy() for v in me.vertices]
    ns = [v.normal.copy() for v in me.vertices]
    z0, z1 = min(v.z for v in vs), max(v.z for v in vs)
    centre = Vector((sum(v.x for v in vs) / len(vs), sum(v.y for v in vs) / len(vs), z0 + (z1 - z0) * 0.42))
    ma.centre = centre
    # Points bien répartis sur la surface : le plus loin possible des précédents
    cand = [(v, n) for v, n in zip(vs, ns)]
    rnd.shuffle(cand)
    poses = [max(cand, key=lambda c: c[0].z)]
    dist = [(c[0] - poses[0][0]).length for c in cand]
    while len(poses) < nb[0]:
        k = max(range(len(cand)), key=lambda i: dist[i] * (1.0 if cand[i][1].z > -0.5 else 0.75))
        poses.append(cand[k])
        dist = [min(d, (c[0] - cand[k][0]).length) for d, c in zip(dist, cand)]
    tirage = [(rnd.uniform(0.80, 1.22), rnd.uniform(0, 6.28), rnd.uniform(0, 3), rnd.uniform(-0.15, 0.17), rnd.random(), rnd.random())
              for _ in poses]
    g = Vector((graine * 7.3, graine * 1.7, graine * 3.1))

    def bouquets(nombre, ray, sub):
        boules, pieces = [], []
        for (p, n), (kr, a, b, *_r) in list(zip(poses, tirage))[:nombre]:
            r = ray * kr
            c = p - n * r * 0.62
            boules.append((c, n, r))
            bm = bmesh.new()
            bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0, matrix=Matrix.Rotation(a, 4, 'Z') @ Matrix.Rotation(b, 4, 'X'))
            bm.verts.index_update()
            pts = []
            for v in bm.verts:
                d = v.co.normalized()
                k = r * (1.0 + (0.30 * noise.noise(d * 2.1 + c * 3.0 + g) if not loin else 0.0))
                pts.append((c + Vector((d.x, d.y, d.z * 0.90)) * k, d))
            pieces.append((pts, [tuple(v.index for v in f.verts) for f in bm.faces]))
            bm.free()
        return boules, pieces
    boules, pieces = bouquets(nb[1] if loin else nb[0], rayon[1] if loin else rayon[0], (2, 1, 1)[niv])
    # Occlusion : toujours celle des bouquets moyens, pour que les niveaux aient les mêmes ombres
    _, ombre = (None, pieces) if niv else bouquets(nb[0], rayon[0], 2)
    # Cœur sombre, rentré sous les bouquets
    coeur = noyau(lobes, 34 if loin else 60, graine, grain)
    cv = [centre + (v.co - centre) * (0.80 if loin else 0.84) for v in coeur.vertices]
    cf = [tuple(p.vertices) for p in coeur.polygons]
    av, af = list(cv), list(cf)
    for pts, f in ombre:
        b = len(av)
        av += [p for p, _ in pts]
        af += [tuple(b + i for i in q) for q in f]
    arbre = BVHTree.FromPolygons(av, af)
    portee = (z1 - z0) * 0.40
    froid = tuple(v * k for v, k in zip(bas, (0.72, 0.88, 1.15)))
    chaud = mix(haut, tuple(min(1.0, v * k) for v, k in zip(haut, (1.22, 1.10, 0.95))), 0.8)

    def peint(p, n, ao, clair):
        t = (p.z - z0) / (z1 - z0)
        t = 0.50 * t + 0.42 * (n.z * 0.5 + 0.5) + clair
        c = mix(froid, bas, t * 4.0) if t < 0.25 else (mix(bas, haut, (t - 0.25) / 0.50) if t < 0.75 else mix(haut, chaud, (t - 0.75) * 3.0))
        return (*lin(c), 0.10 + 0.90 * ao)
    b = len(ma.v)
    for p, v in zip(cv, coeur.vertices):
        ma.sommet(p, v.normal, (*lin(mix(bas, haut, 0.1)), 0.55 if loin else 0.36), 1.0, (p.x * 0.4, p.z * 0.4), -2)
    ma.f += [tuple(b + i for i in f) for f in cf]
    for q, ((pts, f), (c, axe, r)) in enumerate(zip(pieces, boules)):
        teinte, uo, vo = tirage[q][3:6]

        def enfoui(p, marge=0.82):
            return any(k != q and ((p - c2).length < r2 * marge) for k, (c2, _, r2) in enumerate(boules))
        cache = [enfoui(p) or d.dot(axe) < -0.45 for p, d in pts]
        f = [x for x in f if not all(cache[i] for i in x)]
        garde = {i for x in f for i in x}
        e1 = axe.orthogonal().normalized()
        e2 = axe.cross(e1)

        def image(d):  # autour de l'axe du bouquet : pas de couture sur la moitié visible
            ang = math.acos(max(-1.0, min(1.0, d.dot(axe))))
            pl = Vector((d.dot(e1), d.dot(e2)))
            pl = pl.normalized() * ang * r if pl.length > 1e-5 else pl
            return (pl.x / TUILE + uo, pl.y / TUILE + vo)
        num = {}
        for i, (p, d) in enumerate(pts):
            if i not in garde:
                continue
            ens = (p - centre).normalized()
            no = (d * 0.68 + ens * 0.45).normalized()
            ao = occlusion(arbre, p, (d * 0.5 + ens * 0.5).normalized(), portee)
            num[i] = ma.sommet(p, no, peint(p, d, ao, teinte), 1.0, image(d), q)
        ma.f += [tuple(num[i] for i in x) for x in f]
        if True:
            # Feuilles qui dépassent, visibles des deux côtés ; mêmes places pour les niveaux proche et moyen. De loin,
            # les premières seulement, plus grosses : la silhouette reste découpée au lieu de montrer ses facettes
            for no_feuille in range((sum(nfeu), nfeu[0], 6)[niv]):
                rnd2 = random.Random(graine * 10000 + q * 100 + no_feuille)
                grande = no_feuille < nfeu[0]
                for _ in range(12):
                    d = Vector((rnd2.gauss(0, 1), rnd2.gauss(0, 1), rnd2.gauss(0, 1))).normalized()
                    if d.dot(axe) > -0.15:
                        p = c + Vector((d.x, d.y, d.z * 0.90)) * r * (1.0 + (0.30 * noise.noise(d * 2.1 + c * 3.0 + g) if not loin else -0.06))
                        if not enfoui(p, 1.02):
                            break
                else:
                    continue
                tg = Vector((rnd2.uniform(-1, 1), rnd2.uniform(-1, 1), rnd2.uniform(-1.0, 0.5)))
                tg = (tg - d * tg.dot(d)).normalized()
                av_ = (tg * 0.80 + d * rnd2.uniform(0.35, 0.95)).normalized()
                co = av_.cross(d).normalized()
                lo = tfeu * rnd2.uniform(0.80, 1.25) * ((3.0 if loin else 1.6) if grande else 1.0)
                p0 = p - d * 0.22 * lo
                ens = (p - centre).normalized()
                no = (d * 0.68 + ens * 0.45).normalized()
                cb = peint(p, d, occlusion(arbre, p, (d * 0.5 + ens * 0.5).normalized(), portee), teinte)
                col = list(cb)
                kt = rnd2.uniform(0.92, 1.45)
                col = (*(min(1.0, x * kt) for x in col[:3]), min(1.0, col[3] * 1.05))
                la = 0.30 if loin else 0.215  # demi-largeur : feuille effilée, pas un losange
                # deux côtés : cull_disabled dans le shader ; la découpe fine (érable, chêne) sur les grandes seulement
                feuille(ma, p0, av_, co, d, lo, la, no, col, cb, (q, no_feuille) if grande else None, image(d),
                        None if niv or not DECOUPE else (forme if grande or forme == 'ronde' else 'ovale'))


def sapin(ma, h, r, base, etages, pointes, graine, bas, haut, niv=0):
    """Conifère : jupes étagées au bord dentelé, pointes tombantes."""
    rnd = random.Random(graine)
    loin = niv == 2
    for e in range(etages):
        t = e / (etages - 1) if etages > 1 else 0.0
        z = base + (h - base) * (t ** 0.92) * 0.80
        re = r * (1 - t) ** 0.85 * 0.90 + r * 0.17
        ht = (h - base) / etages * (1.85 if not loin else 2.1)
        sommet_z = h if e == etages - 1 else min(h * 0.985, z + ht)
        n = pointes if not loin else pointes // 2
        tour = rnd.uniform(0, 6.28)
        cx, cy = rnd.uniform(-.03, .03) * r, rnd.uniform(-.03, .03) * r

        def coul(k, ao):
            return (*lin(mix(bas, haut, k + 0.28 * t)), ao)
        som = ma.sommet((cx, cy, sommet_z), (0, 0, 1), coul(0.25, 0.75 if e < etages - 1 else 1.0), 1.0, (0, 0), -3)
        mil, bord, creux = [], [], []
        tu = 3.0 if e < etages * 0.6 else 2.0
        ecarts = [rnd.uniform(0.86, 1.14) for _ in range(2 * n)]
        chutes = [rnd.uniform(0.6, 1.5) for _ in range(2 * n)]
        for i in range(2 * n + 1):  # dernier sommet = premier, pour la couture de l'image
            a = tour + math.pi * i / n
            dent = i % 2 == 0
            rr = re * (ecarts[i % (2 * n)] if dent else 0.77)
            zz = z - (0.12 * ht * chutes[i % (2 * n)] if dent else -0.09 * ht)
            d = Vector((math.cos(a), math.sin(a), 0))
            no = (d * 0.82 + Vector((0, 0, 0.57)))
            if niv == 0:
                pm = Vector((cx, cy, 0)) + d * rr * 0.50 + Vector((0, 0, z + (sommet_z - z) * (0.47 if dent else 0.40)))
                mil.append(ma.sommet(pm, no + Vector((0, 0, 0.15)), coul(0.30 if dent else 0.16, 0.72), 1.0, (tu * i / (2 * n), 0.5 * re / TUILE), -3))
            pb = Vector((cx, cy, 0)) + d * rr + Vector((0, 0, zz))
            bord.append(ma.sommet(pb, no, coul(0.85 if dent else 0.40, 1.0 if dent else 0.72), 1.0, (tu * i / (2 * n), re / TUILE), -3))
        cen = ma.sommet((cx, cy, z + 0.22 * ht), (0, 0, -1), coul(0.0, 0.50), 1.0, (0, 0), -3)
        for i in range(2 * n):
            j = i + 1
            if niv:
                ma.f.append((som, bord[i], bord[j]))
            else:
                ma.f += [(som, mil[i], mil[j]), (mil[i], bord[i], bord[j]), (mil[i], bord[j], mil[j])]
        dessous = [ma.sommet(ma.v[b], (ma.n[b].x * 0.4, ma.n[b].y * 0.4, -0.9), coul(0.22, 0.85), 1.0, (0, 0), -3) for b in bord]
        if e < (2 if loin else etages):
            for i in range(2 * n):
                ma.f.append((cen, dessous[i + 1], dessous[i]))
        if loin:
            continue
        # Rameaux : des palmes étroites couchées sur la jupe, pointes claires (pousses de l'année)
        rnd2 = random.Random(graine * 1000 + e)
        for i in range(0, 2 * n, 2):
            for j in range(4 if niv == 0 and DECOUPE else 1):
                s = (0.86, 0.62, 0.74, 0.42)[j] + rnd2.uniform(-0.05, 0.05)
                a = tour + math.pi * (i + (0, 0.5, -0.5, 0.3)[j] + rnd2.uniform(-.2, .2)) / n
                d = Vector((math.cos(a), math.sin(a), 0))
                bas_ = Vector((cx, cy, 0)) + d * re * 0.97 + Vector((0, 0, z - 0.08 * ht))
                p = Vector((cx, cy, sommet_z)).lerp(bas_, s)
                no = (d * 0.75 + Vector((0, 0, 0.66))).normalized()
                av = (bas_ - Vector((cx, cy, sommet_z))).normalized()
                av = (av + d * rnd2.uniform(0.15, 0.45) + Vector((-d.y, d.x, 0)) * rnd2.uniform(-0.35, 0.35)).normalized()
                co = av.cross(no).normalized()
                cb = coul(0.45, 0.8)
                col = (*(min(1.0, v * rnd2.uniform(0.95, 1.25)) for v in coul(0.48 + 0.42 * rnd2.random(), 1)[:3]), 0.90)
                feuille(ma, p, av, co, no, re * rnd2.uniform(0.26, 0.40) + 0.18, 0.21, no, col, cb, ('s', e, i) if j == 0 else None,
                        (tu * i / (2 * n), s * re / TUILE), None if niv or not DECOUPE else 'rameau', 1.0 / TUILE)


def viser(ma, sv):
    """Pour chaque sommet, sa place, sa normale et sa couleur dans le niveau suivant sv (None : lui-même)."""
    ma.cible = []

    def arbre(garde):
        num, v, f = {}, [], []
        for x in sv.f:
            if garde(sv.piece[x[0]]):
                for i in x:
                    if i not in num:
                        num[i] = len(v)
                        v.append(sv.v[i])
                f.append(x)
        return (BVHTree.FromPolygons(v, [tuple(num[i] for i in x) for x in f]), f) if f else None

    def lire(a, p, k):
        x = a[1][k]
        w = barycentrique(p, *(sv.v[i] for i in x))
        n = sum((sv.n[i] * q for i, q in zip(x, w)), Vector())
        return p, n.normalized() if n.length > 1e-6 else sv.n[x[0]], tuple(sum(sv.c[i][j] * q for i, q in zip(x, w)) for j in range(4))
    cache = {}

    def par_piece(q):
        if q not in cache:
            cache[q] = arbre(lambda z: z == q)
        return cache[q]
    if sv is None:
        ma.cible = [(p, n, c) for p, n, c in zip(ma.v, ma.n, ma.c)]
        return
    memes = {q for q in ma.piece if q >= 0} == {q for q in sv.piece if q >= 0}
    feuil = arbre(lambda z: z >= 0)
    for i, (p, n, c, q) in enumerate(zip(ma.v, ma.n, ma.c, ma.piece)):
        if q == -4:
            b, nb, cb, cle, (s, t) = ma.base[i]
            # Grande feuille : la même au niveau suivant ; petite, ou dernier niveau : elle rentre dans le bouquet
            ma.cible.append(sur_losange(sv.cadre[cle], s, t) if cle in sv.cadre else (b, nb, cb))
        elif q == -2:
            ma.cible.append((p, n, c) if memes else (ma.centre + (p - ma.centre) * 0.8, n, c))
        elif q >= 0 and not memes:
            d = (p - ma.centre).normalized()
            h = feuil[0].ray_cast(ma.centre + d * 40.0, -d)
            if h[0] is None:
                h = feuil[0].find_nearest(p)
            ma.cible.append(lire(feuil, h[0], h[2]))
        else:
            a = par_piece(q)
            h = a[0].find_nearest(p) if a else None
            ma.cible.append(lire(a, h[0], h[2]) if h and h[0] is not None else (p, n, c))


def barycentrique(p, a, b, c):
    u, v, w = b - a, c - a, p - a
    d00, d01, d11, d20, d21 = u.dot(u), u.dot(v), v.dot(v), w.dot(u), w.dot(v)
    d = d00 * d11 - d01 * d01
    if abs(d) < 1e-12:
        return 1.0, 0.0, 0.0
    y, z = (d11 * d20 - d01 * d21) / d, (d00 * d21 - d01 * d20) / d
    return 1.0 - y - z, y, z


def finir(ma, nom, h, zmax):
    util = sorted({i for f in ma.f for i in f})
    num = {i: k for k, i in enumerate(util)}
    k = h / zmax
    me = bpy.data.meshes.new(nom)
    me.from_pydata([ma.v[i] * k for i in util], [], [[num[i] for i in f] for f in ma.f])
    uv = me.uv_layers.new(name='UV')
    for lo in me.loops:
        i = util[lo.vertex_index]
        # Export glTF : v -> 1 - v
        uv.data[lo.index].uv = (ma.u[i], 1.0 - ma.v[i].z / zmax)
    uv2 = me.uv_layers.new(name='UV2')
    for lo in me.loops:
        a, b = ma.t[util[lo.vertex_index]]
        uv2.data[lo.index].uv = (a, 1.0 - b)
    # Cibles du fondu, dans le repère du jeu (x, haut, -y) : écart et occlusion, normale, couleur
    val = []
    for i in util:
        p, n, c = ma.cible[i]
        e = (p - ma.v[i]) * k
        val.append((e.x, e.z, -e.y, c[3], n.x, n.z, -n.y, 0.0, c[0], c[1], c[2], 1.0))
    for j in range(6):
        couche = me.uv_layers.new(name='M%d' % j)
        for lo in me.loops:
            w = val[lo.vertex_index]
            couche.data[lo.index].uv = (w[2 * j], 1.0 - w[2 * j + 1])
    att = me.color_attributes.new('Col', 'FLOAT_COLOR', 'POINT')
    for q, i in enumerate(util):
        att.data[q].color = ma.c[i]
    me.color_attributes.active_color = att
    for p in me.polygons:
        p.use_smooth = True
    me.normals_split_custom_set_from_vertices([ma.n[i] for i in util])
    me.update()
    return me


def V(*c):
    return c


# ---------------------------------------------------------------- les huit modèles

def feuillu(niv):
    m = Maille()
    loin = niv == 2
    lobes = [(0, 0, 6.5, 2.35, 1.05), (0.15, 0.1, 8.3, 1.65, 0.95)]
    for i, (d, z, r) in enumerate([(2.0, 5.0, 1.45), (2.15, 5.6, 1.35), (1.95, 4.8, 1.5), (2.1, 5.8, 1.4), (2.0, 5.2, 1.4)]):
        a = i * 1.2566 + 0.3
        lobes.append((d * math.cos(a), d * math.sin(a), z, r, 0.85))
    for i in range(3):
        a = i * 2.094 + 1.1
        lobes.append((1.55 * math.cos(a), 1.55 * math.sin(a), 7.3, 1.25, 0.9))
    t = [(0, 0, -0.5, 0.60), (0, 0, 0.12, 0.46), (0, 0, 0.5, 0.34), (0.08, 0, 2.2, 0.26), (0, 0, 4.4, 0.21), (0, 0, 6.2, 0.10)]
    if loin:
        tronc(m, [t[2], t[4]], 4, ECORCE)
    else:
        tronc(m, t, 8 if niv else 14, ECORCE)
        branche(m, (0.05, 0, 2.5), (1.4, 0.5, 4.6), 0.15, 0.08, 6, ECORCE, niv, 1)
        branche(m, (0.05, 0, 2.8), (-1.2, -0.7, 4.6), 0.14, 0.08, 6, ECORCE, niv, 5)
        branche(m, (0.02, 0, 3.1), (0.2, 1.3, 4.9), 0.12, 0.07, 6, ECORCE, niv, 9)
    feuillage(m, lobes, (0.10, 0.27, 0.12), (0.36, 0.58, 0.20), (22, 11), (1.32, 1.86), niv, 3, 0.22)
    return m, 10.0


def feuillu_b(niv):
    m = Maille()
    loin = niv == 2
    lobes = [(-0.3, 0, 5.6, 2.1, 0.85), (1.9, 0.4, 4.7, 1.7, 0.75), (-2.1, -0.5, 4.5, 1.6, 0.75), (0.2, 1.9, 4.8, 1.5, 0.78),
             (0.3, -2.0, 5.0, 1.5, 0.78), (0.7, 0.3, 7.1, 1.6, 0.8), (-1.0, 0.5, 6.7, 1.3, 0.85)]
    t = [(0, 0, -0.5, 0.64), (0, 0, 0.12, 0.48), (0, 0, 0.45, 0.36), (0.25, 0.05, 1.8, 0.29), (0.0, 0, 3.8, 0.22), (0.1, 0, 5.4, 0.10)]
    if loin:
        tronc(m, [t[2], t[4]], 4, ECORCE_ROUSSE)
    else:
        tronc(m, t, 8 if niv else 14, ECORCE_ROUSSE)
        for k, b in enumerate(((1.7, 0.4, 4.2), (-1.8, -0.4, 4.1), (0.3, -1.6, 4.4))):
            branche(m, (0.2, 0, 1.75 + 0.2 * k), b, 0.18, 0.09, 6, ECORCE_ROUSSE, niv, 11 + 4 * k)
    feuillage(m, lobes, (0.13, 0.30, 0.11), (0.43, 0.60, 0.20), (23, 11), (1.24, 1.72), niv, 11, 0.22, forme='chene')
    return m, 8.6


def tremble(niv):
    m = Maille()
    loin = niv == 2
    lobes = [(0, 0, 8.6, 1.05, 1.15), (0.5, 0.3, 7.2, 1.15, 0.9), (-0.65, -0.1, 6.6, 1.15, 0.9), (0.1, -0.6, 5.8, 1.2, 0.85),
             (0.75, 0.2, 5.2, 1.15, 0.8), (-0.6, 0.55, 4.7, 1.15, 0.8), (0, 0, 6.6, 1.2, 1.6)]
    t = [(0, 0, -0.5, 0.36), (0, 0, 0.0, 0.30), (0, 0, 0.5, 0.21), (0.06, 0, 1.6, 0.18), (0.0, 0.03, 3.1, 0.145), (0, 0, 4.6, 0.12), (0, 0, 6.4, 0.06)]
    if loin:
        tronc(m, [t[1], t[-1]], 4, mix(BOULEAU, (0.16, 0.14, 0.13), 0.2))
    else:
        tronc(m, t, 8 if niv else 12, BOULEAU, True)
        for k, b in enumerate(((0.55, 0.3, 4.3), (-0.5, 0.2, 4.1))):
            branche(m, (0.0, 0, 3.0 + 0.3 * k), b, 0.07, 0.04, 5, (0.62, 0.57, 0.50), niv, 31 + 4 * k)
    feuillage(m, lobes, (0.25, 0.35, 0.11), (0.58, 0.62, 0.21), (20, 10), (0.93, 1.25), niv, 5, 0.18, (15, 10), 0.33, 'ronde')
    return m, 10.0


def erable(niv):
    m = Maille()
    loin = niv == 2
    lobes = [(0, 0, 5.9, 2.2, 1.0), (1.6, 0.6, 4.7, 1.5, 0.8), (-1.6, 0.5, 4.8, 1.5, 0.8), (0.1, -1.7, 4.7, 1.5, 0.8),
             (-0.2, 1.7, 5.1, 1.35, 0.8), (0.4, -0.2, 7.5, 1.35, 0.95)]
    t = [(0, 0, -0.5, 0.56), (0, 0, 0.12, 0.42), (0, 0, 0.45, 0.31), (-0.1, 0, 2.0, 0.24), (0, 0, 4.0, 0.19), (0, 0, 5.6, 0.09)]
    if loin:
        tronc(m, [t[2], t[4]], 4, ECORCE)
    else:
        tronc(m, t, 8 if niv else 14, ECORCE_ERABLE)
        for k, b in enumerate(((1.4, 0.5, 4.3), (-1.4, 0.4, 4.3), (0.1, -1.3, 4.5))):
            branche(m, (-0.08, 0, 2.0 + 0.25 * k), b, 0.15, 0.08, 6, ECORCE_ERABLE, niv, 23 + 4 * k)
    feuillage(m, lobes, (0.45, 0.14, 0.09), (0.83, 0.42, 0.16), (22, 11), (1.22, 1.66), niv, 8, 0.22, (16, 12), 0.36, 'erable')
    return m, 8.8


def buisson(niv):
    m = Maille()
    loin = niv == 2
    lobes = [(0, 0, 0.55, 0.60, 0.95), (0.55, 0.1, 0.38, 0.42, 0.9), (-0.5, 0.15, 0.40, 0.45, 0.9), (0.05, -0.5, 0.36, 0.42, 0.9),
             (-0.05, 0.5, 0.36, 0.40, 0.9)]
    feuillage(m, lobes, (0.12, 0.29, 0.12), (0.38, 0.59, 0.20), (9, 3), (0.32, 0.47), niv, 21, 0.07, (12, 6), 0.13)
    return m, 1.12


def conifere(h, r, base, etages, pointes, graine, bas, haut):
    def f(niv):
        m = Maille()
        loin = niv == 2
        if loin:
            tronc(m, [(0, 0, 0, 0.026 * h), (0, 0, base + 0.1 * h, 0.018 * h)], 4, ECORCE)
        else:
            tronc(m, [(0, 0, -0.5, 0.050 * h), (0, 0, 0.12, 0.038 * h), (0, 0, 0.5, 0.028 * h), (0, 0, base + 0.12 * h, 0.018 * h)], 8 if niv else 12, ECORCE_SAPIN)
        sapin(m, h, r, base, max(3, etages - 3) if loin else etages, pointes, graine, bas, haut, niv)
        return m, h
    return f


MODELES = [
    ('feuillu', feuillu), ('tremble', tremble),
    ('sapin_a', conifere(10.0, 3.0, 1.5, 7, 14, 2, (0.05, 0.19, 0.14), (0.22, 0.44, 0.22))),
    ('sapin_b', conifere(11.0, 2.5, 1.4, 8, 12, 4, (0.04, 0.18, 0.15), (0.17, 0.40, 0.25))),
    ('sapin_c', conifere(9.0, 2.9, 1.2, 6, 14, 7, (0.06, 0.21, 0.12), (0.27, 0.47, 0.21))),
    ('buisson', buisson), ('erable', erable), ('feuillu_b', feuillu_b),
]


def pin(lobes, h, rayon, graine, courbe):
    """Grand pin du sud : tronc nu et roux sur plus de la moitié de la hauteur, houppier ouvert en plateaux."""
    def f(niv):
        m = Maille()
        t = [(0, 0, -0.5, 0.30), (0, 0, 0.12, 0.23), (0, 0, 0.5, 0.185), (courbe, 0, 4.4, 0.16), (0.0, 0, 7.6, 0.12), (0, 0, h * 0.90, 0.05)]
        if niv == 2:
            tronc(m, [t[1], t[4]], 4, ECORCE_PIN)
        else:
            tronc(m, t, 6 if niv else 9, ECORCE_PIN)
            for k, (x, y, z, r, _) in enumerate(lobes[1:4]):
                branche(m, (0, 0, z - 0.75), (x * 0.8, y * 0.8, z - 0.1), 0.06, 0.035, 5, ECORCE_PIN, niv, 41 + 4 * k)
        feuillage(m, lobes, (0.07, 0.22, 0.12), (0.30, 0.50, 0.19), (15, 8), (0.86, 1.18), niv, graine, 0.20, (14, 8), 0.34, 'ronde')
        return m, h
    return f


def azalee(niv):
    m = Maille()
    lobes = [(0, 0, 0.50, 0.60, 0.9), (0.55, 0.1, 0.36, 0.42, 0.9), (-0.5, 0.15, 0.38, 0.45, 0.9), (0.05, -0.5, 0.34, 0.42, 0.9),
             (-0.05, 0.5, 0.34, 0.40, 0.9)]
    feuillage(m, lobes, (0.78, 0.22, 0.44), (1.0, 0.62, 0.76), (9, 3), (0.32, 0.47), niv, 33, 0.07, (12, 6), 0.13, 'ronde')
    return m, 1.08


ECORCE_PIN = (0.47, 0.30, 0.21)
if SUD:
    MODELES = [
        ('pin', pin([(0, 0, 11.2, 1.25, 0.75), (1.35, 0.3, 9.7, 1.25, 0.55), (-1.25, 0.6, 9.0, 1.25, 0.55), (0.1, -1.35, 8.3, 1.2, 0.5),
                     (0.3, 0.9, 10.4, 1.15, 0.6)], 12.0, 2.4, 51, 0.10)),
        ('pin_b', pin([(0.1, 0, 11.4, 1.0, 0.85), (-1.1, -0.3, 10.1, 1.1, 0.6), (1.15, -0.5, 9.2, 1.15, 0.55), (-0.2, 1.3, 8.4, 1.15, 0.5),
                       (-0.9, -0.8, 7.4, 0.9, 0.5)], 12.2, 2.3, 57, -0.14)),
        ('azalee', azalee),
    ]


def faire():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    for nom, f in MODELES:
        niveaux = [f(q) for q in range(3)]
        for q, suf in enumerate(('pres', 'moyen', 'loin')):
            m, h = niveaux[q]
            # Même mise à l'échelle pour les trois (le plus haut du feuillage, sans les petites feuilles)
            viser(m, niveaux[q + 1][0] if q < 2 else None)
            haut_m = max(v.z for v, u in zip(niveaux[1][0].v, niveaux[1][0].u) if u == 1.0)
            me = finir(m, '%s_%s' % (nom, suf), h, haut_m)
            ob = bpy.data.objects.new(me.name, me)
            ob.location = (0, 0, 0)
            sc.collection.objects.link(ob)
            print('%-16s %5d triangles %5d sommets' % (me.name, len(me.polygons), len(me.vertices)))
    for ob in list(sc.collection.objects):
        ob.select_set(True)
    os.makedirs(os.path.dirname(SORTIE), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=SORTIE, export_format='GLB', use_selection=True, export_yup=True,
                              export_materials='NONE', export_texcoords=True, export_normals=True,
                              export_vertex_color='ACTIVE', export_animations=False)
    print('écrit', SORTIE, os.path.getsize(SORTIE))


faire()
BLEND = os.environ.get('BLEND')
if BLEND:
    # Rangés côte à côte pour les regarder dans Blender
    mat = bpy.data.materials.new('arbres')
    if hasattr(mat, 'use_nodes'):
        mat.use_nodes = True
    nt = mat.node_tree
    vc = nt.nodes.new('ShaderNodeVertexColor')
    vc.layer_name = 'Col'
    mul = nt.nodes.new('ShaderNodeVectorMath')
    mul.operation = 'SCALE'
    nt.links.new(vc.outputs['Color'], mul.inputs[0])
    nt.links.new(vc.outputs['Alpha'], mul.inputs['Scale'])
    nt.links.new(mul.outputs['Vector'], next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED').inputs['Base Color'])
    for k, ob in enumerate(sorted(bpy.context.scene.objects, key=lambda o: o.name)):
        ob.location = ((k // 3) * 8.0, (k % 3) * -10.0, 0)
        ob.data.materials.append(mat)
    sol = bpy.data.objects.new('Soleil', bpy.data.lights.new('Soleil', 'SUN'))
    sol.data.energy = 4.0
    sol.rotation_euler = Vector((-0.7018, 0.5848, 0.4067)).to_track_quat('Z', 'Y').to_euler()
    bpy.context.scene.collection.objects.link(sol)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
