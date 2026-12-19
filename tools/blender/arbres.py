"""Arbres et arbustes du style dessin : volumes pleins, arrondis, peints par sommet (aucune texture, aucune
transparence : peu coûteux sur téléphone).

    PROJET=<dossier du projet> [BLEND=<scène à enregistrer>] \
        blender --background --factory-startup --python-exit-code 3 --python tools/blender/arbres.py

Écrit assets/parcours/objets/arbres.glb : pour chaque modèle, <nom>_pres, _moyen et _loin, pied à l'origine.
Couleur : RVB peint, alpha = occlusion (lancer de rayons). UV.x : 1 = feuillage, 0 = bois ; UV.y : hauteur 0..1.
UV2 : place dans feuilles.png (grain du feuillage, dessiné ici aussi).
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
SORTIE = os.path.join(PROJET, 'assets', 'parcours', 'objets', 'arbres.glb')

ECORCE = (0.37, 0.27, 0.20)
ECORCE_ROUSSE = (0.42, 0.28, 0.19)
BOULEAU = (0.93, 0.90, 0.84)


def lin(c):
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(x + (y - x) * t for x, y in zip(a, b))


TUILE = 2.6  # m couverts par l'image des feuilles, sur un arbre de 10 m

DIRS = []
for _i in range(48):
    _z = 1 - (2 * _i + 1) / 48
    _a = _i * 2.39996
    _r = math.sqrt(1 - _z * _z)
    DIRS.append(Vector((_r * math.cos(_a), _r * math.sin(_a), _z)))


class Maille:
    def __init__(self):
        self.v, self.n, self.c, self.f, self.u, self.t = [], [], [], [], [], []

    def sommet(self, p, n, c, feuille, uv=(0.0, 0.0)):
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


def branche(ma, a, b, ra, rb, seg, peint):
    """Tronc ou branche : tube conique de a à b."""
    a, b = Vector(a), Vector(b)
    q = (b - a).to_track_quat('Z', 'Y')
    rangs = []
    for p, r in ((a, ra), (b, rb)):
        rg = []
        for i in range(seg):
            n = q @ Vector((math.cos(2 * math.pi * i / seg), math.sin(2 * math.pi * i / seg), 0))
            rg.append(ma.sommet(p + n * r, n, peint(p, i), 0.0))
        rangs.append(rg)
    for i in range(seg):
        j = (i + 1) % seg
        ma.f += [(rangs[0][i], rangs[0][j], rangs[1][j]), (rangs[0][i], rangs[1][j], rangs[1][i])]


def tronc(ma, pts, seg, couleur, bouleau=False):
    """pts = [(x, y, z, rayon)]. Le pied est plus sombre, le haut aussi (sous la couronne)."""
    rangs = []
    n = len(pts)
    for k, (x, y, z, r) in enumerate(pts):
        rg = []
        for i in range(seg):
            d = Vector((math.cos(2 * math.pi * i / seg), math.sin(2 * math.pi * i / seg), 0.0))
            c = couleur
            if bouleau and k % 2 == 1 and 0 < k < n - 1 and (i * 2 + k) % 3 != 0:
                c = mix(BOULEAU, (0.16, 0.14, 0.13), 0.85)
            ao = 0.55 if k == 0 else (0.5 if k == n - 1 else 0.95)
            rg.append(ma.sommet(Vector((x, y, z)) + d * r, d, (*lin(c), ao), 0.0))
        rangs.append(rg)
    for a, b in zip(rangs, rangs[1:]):
        for i in range(seg):
            j = (i + 1) % seg
            ma.f += [(a[i], a[j], b[j]), (a[i], b[j], b[i])]


def feuillage(ma, lobes, bas, haut, nb, rayon, niv, graine, grain):
    """Couronne en bouquets : nb boules bosselées posées sur la forme d'ensemble (lobes), serrées l'une contre
    l'autre, sur un cœur sombre. Les faces enfouies sont retirées."""
    me = noyau(lobes, 700, graine, grain)
    sub = 1 if niv == 2 else 2
    rnd = random.Random(graine)
    vs = [v.co.copy() for v in me.vertices]
    ns = [v.normal.copy() for v in me.vertices]
    fs = [tuple(p.vertices) for p in me.polygons]
    z0, z1 = min(v.z for v in vs), max(v.z for v in vs)
    centre = Vector((sum(v.x for v in vs) / len(vs), sum(v.y for v in vs) / len(vs), z0 + (z1 - z0) * 0.42))
    # Points bien répartis sur la surface : le plus loin possible des précédents
    cand = [(v, n) for v, n in zip(vs, ns)]
    rnd.shuffle(cand)
    poses = [max(cand, key=lambda c: c[0].z)]
    dist = [(c[0] - poses[0][0]).length for c in cand]
    while len(poses) < nb:
        k = max(range(len(cand)), key=lambda i: dist[i] * (1.0 if cand[i][1].z > -0.5 else 0.75))
        poses.append(cand[k])
        dist = [min(d, (c[0] - cand[k][0]).length) for d, c in zip(dist, cand)]
    boules = []
    for p, n in poses:
        r = rayon * rnd.uniform(0.82, 1.18)
        boules.append((p - n * r * 0.62, n, r))
    pieces = []
    g = Vector((graine * 7.3, graine * 1.7, graine * 3.1))
    for c, n, r in boules:
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0, matrix=Matrix.Rotation(rnd.uniform(0, 6.28), 4, 'Z') @ Matrix.Rotation(rnd.uniform(0, 3), 4, 'X'))
        bm.verts.index_update()
        pts = []
        for v in bm.verts:
            d = v.co.normalized()
            k = r * (1.0 + (0.30 * noise.noise(d * 2.3 + c * 3.0 + g) if sub > 1 else 0.0))
            pts.append((c + Vector((d.x, d.y, d.z * 0.90)) * k, d))
        pieces.append((pts, [tuple(v.index for v in f.verts) for f in bm.faces]))
        bm.free()
    # Cœur sombre, rentré sous les bouquets
    coeur = noyau(lobes, 60 if niv < 2 else 34, graine, grain)
    cv = [centre + (v.co - centre) * 0.86 for v in coeur.vertices]
    cf = [tuple(p.vertices) for p in coeur.polygons]
    av, af = list(cv), list(cf)
    for pts, f in pieces:
        b = len(av)
        av += [p for p, _ in pts]
        af += [tuple(b + i for i in q) for q in f]
    arbre = BVHTree.FromPolygons(av, af)
    portee = (z1 - z0) * 0.40

    def peint(p, n, ao, clair):
        t = (p.z - z0) / (z1 - z0)
        t = 0.55 * t + 0.35 * (n.z * 0.5 + 0.5) + clair
        return (*lin(mix(bas, haut, t)), 0.12 + 0.88 * ao)
    b = len(ma.v)
    for p, v in zip(cv, coeur.vertices):
        ma.sommet(p, v.normal, (*lin(mix(bas, haut, 0.1)), (0.30, 0.42, 0.55)[niv]), 1.0, (p.x * 0.4, p.z * 0.4))
    ma.f += [tuple(b + i for i in f) for f in cf]
    for q, ((pts, f), (c, axe, r)) in enumerate(zip(pieces, boules)):
        def enfoui(p):
            return any(k != q and ((p - c2).length < r2 * (0.80 if niv == 0 else 0.92)) for k, (c2, _, r2) in enumerate(boules))
        cache = [enfoui(p) or (d.dot(axe) < (-0.45 if niv == 0 else -0.25)) for p, d in pts]
        f = [x for x in f if not all(cache[i] for i in x)]
        garde = {i for x in f for i in x}
        teinte = rnd.uniform(-0.10, 0.14)
        uo, vo = rnd.random(), rnd.random()
        e1 = axe.orthogonal().normalized()
        e2 = axe.cross(e1)
        num = {}
        for i, (p, d) in enumerate(pts):
            if i not in garde:
                continue
            ens = (p - centre).normalized()
            no = (d * 0.68 + ens * 0.45).normalized()
            ao = occlusion(arbre, p, (d * 0.5 + ens * 0.5).normalized(), portee)
            # Projection autour de l'axe du bouquet : pas de couture sur la moitié visible
            ang = math.acos(max(-1.0, min(1.0, d.dot(axe))))
            pl = Vector((d.dot(e1), d.dot(e2)))
            pl = pl.normalized() * ang * r if pl.length > 1e-5 else pl
            num[i] = ma.sommet(p, no, peint(p, d, ao, teinte), 1.0, (pl.x / TUILE + uo, pl.y / TUILE + vo))
        ma.f += [tuple(num[i] for i in x) for x in f]

def sapin(ma, h, r, base, etages, pointes, graine, bas, haut, loin=False):
    """Conifère : jupes étagées au bord dentelé, pointes tombantes."""
    rnd = random.Random(graine)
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
            return (*lin(mix(bas, haut, k + 0.28 * t + rnd.uniform(-0.05, 0.05))), ao)
        som = ma.sommet((cx, cy, sommet_z), (0, 0, 1), coul(0.25, 0.75 if e < etages - 1 else 1.0), 1.0)
        mil, bord, creux = [], [], []
        tu = 3.0 if e < etages * 0.6 else 2.0
        ecarts = [rnd.uniform(0.94, 1.08) for _ in range(2 * n)]
        for i in range(2 * n + 1):  # dernier sommet = premier, pour la couture de l'image
            a = tour + math.pi * i / n
            dent = i % 2 == 0
            rr = re * (ecarts[i % (2 * n)] if dent else 0.74)
            zz = z - (0.10 * ht if dent else -0.10 * ht)
            d = Vector((math.cos(a), math.sin(a), 0))
            no = (d * 0.82 + Vector((0, 0, 0.57)))
            if not loin:
                pm = Vector((cx, cy, 0)) + d * rr * 0.50 + Vector((0, 0, z + (sommet_z - z) * 0.40))
                mil.append(ma.sommet(pm, no + Vector((0, 0, 0.15)), coul(0.30 if dent else 0.16, 0.72), 1.0, (tu * i / (2 * n), 0.5 * re / TUILE)))
            pb = Vector((cx, cy, 0)) + d * rr + Vector((0, 0, zz))
            bord.append(ma.sommet(pb, no, coul(0.85 if dent else 0.40, 1.0 if dent else 0.72), 1.0, (tu * i / (2 * n), re / TUILE)))
        cen = ma.sommet((cx, cy, z + 0.22 * ht), (0, 0, -1), coul(-0.1, 0.40), 1.0)
        for i in range(2 * n):
            j = i + 1
            if loin:
                ma.f.append((som, bord[i], bord[j]))
            else:
                ma.f += [(som, mil[i], mil[j]), (mil[i], bord[i], bord[j]), (mil[i], bord[j], mil[j])]
        dessous = [ma.sommet(ma.v[b], (ma.n[b].x * 0.4, ma.n[b].y * 0.4, -0.9), coul(0.0, 0.55), 1.0) for b in bord]
        if e < (2 if loin else etages):
            for i in range(2 * n):
                ma.f.append((cen, dessous[i + 1], dessous[i]))


def finir(ma, nom, h):
    util = sorted({i for f in ma.f for i in f})
    num = {i: k for k, i in enumerate(util)}
    zmax = max(ma.v[i].z for i in util)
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
    t = [(0, 0, -0.5, 0.52), (0, 0, 0.5, 0.34), (0.08, 0, 2.2, 0.26), (0, 0, 4.4, 0.22)]
    if loin:
        tronc(m, [t[1], t[3]], 4, ECORCE)
    else:
        tronc(m, t, 8, ECORCE)
        branche(m, (0.05, 0, 2.5), (1.4, 0.5, 4.6), 0.15, 0.08, 5, lambda p, i: (*lin(ECORCE), 0.7))
        branche(m, (0.05, 0, 2.8), (-1.2, -0.7, 4.6), 0.14, 0.08, 5, lambda p, i: (*lin(ECORCE), 0.7))
    feuillage(m, lobes, (0.10, 0.27, 0.12), (0.36, 0.58, 0.20), (28, 14, 9)[niv], (1.20, 1.58, 1.88)[niv], niv, 3, 0.22)
    return m, 10.0


def feuillu_b(niv):
    m = Maille()
    loin = niv == 2
    lobes = [(-0.3, 0, 5.6, 2.1, 0.85), (1.9, 0.4, 4.7, 1.7, 0.75), (-2.1, -0.5, 4.5, 1.6, 0.75), (0.2, 1.9, 4.8, 1.5, 0.78),
             (0.3, -2.0, 5.0, 1.5, 0.78), (0.7, 0.3, 7.1, 1.6, 0.8), (-1.0, 0.5, 6.7, 1.3, 0.85)]
    t = [(0, 0, -0.5, 0.55), (0, 0, 0.45, 0.36), (0.25, 0.05, 1.8, 0.29), (0.0, 0, 3.8, 0.24)]
    if loin:
        tronc(m, [t[1], t[3]], 4, ECORCE_ROUSSE)
    else:
        tronc(m, t, 8, ECORCE_ROUSSE)
        for b in ((1.7, 0.4, 4.2), (-1.8, -0.4, 4.1), (0.3, -1.6, 4.4)):
            branche(m, (0.2, 0, 1.9), b, 0.18, 0.09, 5, lambda p, i: (*lin(ECORCE_ROUSSE), 0.7))
    feuillage(m, lobes, (0.13, 0.30, 0.11), (0.43, 0.60, 0.20), (28, 14, 9)[niv], (1.14, 1.50, 1.75)[niv], niv, 11, 0.22)
    return m, 8.6


def tremble(niv):
    m = Maille()
    loin = niv == 2
    lobes = [(0, 0, 8.6, 1.05, 1.15), (0.5, 0.3, 7.2, 1.15, 0.9), (-0.65, -0.1, 6.6, 1.15, 0.9), (0.1, -0.6, 5.8, 1.2, 0.85),
             (0.75, 0.2, 5.2, 1.15, 0.8), (-0.6, 0.55, 4.7, 1.15, 0.8), (0, 0, 6.6, 1.2, 1.6)]
    t = [(0, 0, -0.5, 0.30), (0, 0, 0.35, 0.21), (0, 0, 0.55, 0.20), (0.03, 0, 1.2, 0.19), (0.03, 0, 1.4, 0.185),
         (0.05, 0, 2.2, 0.17), (0.05, 0, 2.4, 0.165), (0.05, 0, 3.1, 0.15), (0.03, 0, 3.3, 0.15), (0, 0, 4.6, 0.12)]
    if loin:
        tronc(m, [t[1], t[-1]], 4, mix(BOULEAU, (0.16, 0.14, 0.13), 0.2))
    else:
        tronc(m, t, 7, BOULEAU, True)
    feuillage(m, lobes, (0.25, 0.35, 0.11), (0.58, 0.62, 0.21), (24, 12, 8)[niv], (0.86, 1.10, 1.28)[niv], niv, 5, 0.18)
    return m, 10.0


def erable(niv):
    m = Maille()
    loin = niv == 2
    lobes = [(0, 0, 5.9, 2.2, 1.0), (1.6, 0.6, 4.7, 1.5, 0.8), (-1.6, 0.5, 4.8, 1.5, 0.8), (0.1, -1.7, 4.7, 1.5, 0.8),
             (-0.2, 1.7, 5.1, 1.35, 0.8), (0.4, -0.2, 7.5, 1.35, 0.95)]
    t = [(0, 0, -0.5, 0.48), (0, 0, 0.45, 0.31), (-0.1, 0, 2.0, 0.24), (0, 0, 4.0, 0.2)]
    if loin:
        tronc(m, [t[1], t[3]], 4, ECORCE)
    else:
        tronc(m, t, 8, ECORCE)
        for b in ((1.4, 0.5, 4.3), (-1.4, 0.4, 4.3)):
            branche(m, (-0.08, 0, 2.1), b, 0.15, 0.08, 5, lambda p, i: (*lin(ECORCE), 0.7))
    feuillage(m, lobes, (0.45, 0.14, 0.09), (0.83, 0.42, 0.16), (26, 13, 9)[niv], (1.12, 1.48, 1.68)[niv], niv, 8, 0.22)
    return m, 8.8


def buisson(niv):
    m = Maille()
    loin = niv == 2
    lobes = [(0, 0, 0.55, 0.60, 0.95), (0.55, 0.1, 0.38, 0.42, 0.9), (-0.5, 0.15, 0.40, 0.45, 0.9), (0.05, -0.5, 0.36, 0.42, 0.9),
             (-0.05, 0.5, 0.36, 0.40, 0.9)]
    feuillage(m, lobes, (0.12, 0.29, 0.12), (0.38, 0.59, 0.20), (5, 5, 2)[niv], (0.38, 0.38, 0.5)[niv], niv, 21, 0.07)
    return m, 1.12


def conifere(h, r, base, etages, pointes, graine, bas, haut):
    def f(niv):
        m = Maille()
        loin = niv == 2
        if loin:
            tronc(m, [(0, 0, 0, 0.026 * h), (0, 0, base + 0.1 * h, 0.018 * h)], 4, ECORCE)
        else:
            tronc(m, [(0, 0, -0.5, 0.042 * h), (0, 0, 0.4, 0.028 * h), (0, 0, base + 0.12 * h, 0.018 * h)], 7, ECORCE)
        sapin(m, h, r, base, (etages, etages - 1, max(3, etages - 2))[niv], (pointes, pointes - 3, pointes)[niv], graine, bas, haut, loin)
        return m, h
    return f


MODELES = [
    ('feuillu', feuillu), ('tremble', tremble),
    ('sapin_a', conifere(10.0, 3.0, 1.5, 6, 10, 2, (0.06, 0.20, 0.13), (0.22, 0.42, 0.22))),
    ('sapin_b', conifere(11.0, 2.5, 1.4, 7, 9, 4, (0.05, 0.19, 0.14), (0.18, 0.39, 0.24))),
    ('sapin_c', conifere(9.0, 2.9, 1.2, 5, 10, 7, (0.07, 0.22, 0.12), (0.26, 0.45, 0.21))),
    ('buisson', buisson), ('erable', erable), ('feuillu_b', feuillu_b),
]


def image_feuilles():
    """Feuilles peintes en gris, répétables dans les deux sens : le grain du feuillage (game/world/
    tree_dessin.gdshader). Dessinées une à une, du fond vers le dessus."""
    import numpy as np
    n = 256
    rnd = random.Random(4)
    img = np.full((n, n), 0.18, np.float32)
    jj, ii = np.mgrid[0:n, 0:n].astype(np.float32)
    total = 520
    for k in range(total):
        cx, cy = rnd.uniform(0, n), rnd.uniform(0, n)
        a = rnd.uniform(0, 2 * math.pi)
        lo = rnd.uniform(13, 19)
        la = lo * rnd.uniform(0.42, 0.55)
        dx = (ii - cx + n / 2) % n - n / 2
        dy = (jj - cy + n / 2) % n - n / 2
        u = (dx * math.cos(a) + dy * math.sin(a)) / lo
        v = (-dx * math.sin(a) + dy * math.cos(a)) / la
        bord = np.clip(1 - u * u, 0, 1) ** 0.8 * np.where(u > 0, 1 - 0.25 * u, 1)
        dedans = np.clip((bord - np.abs(v)) * la * 0.8, 0, 1) * (np.abs(u) < 1)
        ton = 0.28 + 0.50 * k / total + rnd.uniform(-0.08, 0.08)
        val = ton + 0.16 * u + 0.07 * np.sign(v) - 0.10 * (np.abs(v) < 0.10)
        img = img * (1 - dedans) + val * dedans
    img = (img - img.mean()) / img.std() * 0.19 + 0.5
    px = np.ones((n, n, 4), np.float32)
    px[..., :3] = np.clip(img, 0, 1)[..., None]
    im = bpy.data.images.new('feuilles', n, n, alpha=False)
    im.colorspace_settings.name = 'Non-Color'
    im.pixels.foreach_set(px.reshape(-1))
    im.filepath_raw = os.path.join(os.path.dirname(SORTIE), 'feuilles.png')
    im.file_format = 'PNG'
    im.save()


def faire():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    image_feuilles()
    for nom, f in MODELES:
        for q, suf in enumerate(('pres', 'moyen', 'loin')):
            m, h = f(q)
            me = finir(m, '%s_%s' % (nom, suf), h)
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
