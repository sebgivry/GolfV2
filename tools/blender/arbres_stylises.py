"""Arbres stylisés (allure « dessin ») pour les trous au style vif, modelés dans Blender.

    /opt/bvenv/bin/python tools/blender/arbres_stylises.py

(Avec Blender installé : blender -b --python tools/blender/arbres_stylises.py.)

Chaque arbre est un volume plein et arrondi, sans transparence : couronne de boules fondues ensemble
(remaillage par voxels, puis allègement) pour les feuillus, étages de cônes ondulés pour les sapins.
Deux niveaux de détail par arbre : proche (quelques centaines de triangles) et lointain (une soixantaine).
Les normales de la couronne sont adoucies vers la forme d'ensemble (ombrage net et doux, comme peint)
et l'ombre interne est précalculée par lancer de rayons dans chaque sommet.

Produit assets/arbres_stylises/modeles.json, dans le même ordre que game/world/tree_models.gd
(feuillu, tremble, sapin A, B, C) plus un buisson. Pour chaque niveau : v (sommets, repère Godot :
x, haut, z), n (normales), c (R = ombre interne 0..1, V = 1 feuillage / 0 bois), i (triangles).
"""
import json
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import commun  # noqa: E402

import bpy  # noqa: E402  (avant bmesh et mathutils)
import bmesh  # noqa: E402
from mathutils import Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

OUT = os.path.join(commun.RACINE, 'assets', 'arbres_stylises', 'modeles.json')
RNG = np.random.default_rng(7)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def to_object(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def evaluated(ob):
    """Maillage après modificateurs : (sommets, triangles)."""
    dg = bpy.context.evaluated_depsgraph_get()
    eo = ob.evaluated_get(dg)
    me = eo.to_mesh()
    me.calc_loop_triangles()
    v = np.array([p.co[:] for p in me.vertices], np.float64)
    t = np.array([lt.vertices[:] for lt in me.loop_triangles], np.int64)
    eo.to_mesh_clear()
    return v, t


def blob_crown(name, spheres, voxel, tris, seed):
    """Boules fondues en une couronne : remaillage par voxels, lissage, bosses douces, allègement."""
    bm = bmesh.new()
    for c, r in spheres:
        m = bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0)
        for v in m['verts']:
            v.co = Vector((v.co.x * r[0] + c[0], v.co.y * r[1] + c[1], v.co.z * r[2] + c[2]))
    ob = to_object(name, bm)
    rm = ob.modifiers.new('voxels', 'REMESH')
    rm.mode = 'VOXEL'
    rm.voxel_size = voxel
    sm = ob.modifiers.new('lisse', 'SMOOTH')
    sm.factor = 0.8
    sm.iterations = 6
    tex = bpy.data.textures.new(name + '_bosses', 'CLOUDS')
    tex.noise_scale = voxel * 9.0
    tex.noise_depth = 1
    dp = ob.modifiers.new('bosses', 'DISPLACE')
    dp.texture = tex
    dp.strength = voxel * 1.2
    dp.mid_level = 0.5
    v, t = evaluated(ob)
    dc = ob.modifiers.new('allege', 'DECIMATE')
    dc.ratio = min(1.0, tris / max(len(t), 1))
    v, t = evaluated(ob)
    bpy.data.objects.remove(ob)
    return v, t


def cone(c0, c1, r0, r1, sides, wave=0.0, waves=0, droop=0.0, seed=0.0):
    """Tronc de cône (bas c0 rayon r0, haut c1 rayon r1), bord du bas ondulé et tombant, fermé dessous."""
    c0, c1 = np.asarray(c0, float), np.asarray(c1, float)
    a = np.arange(sides) * 2 * math.pi / sides + seed
    rr = r0 * (1.0 + wave * np.sin(a * waves + seed * 3.0))
    bot = np.stack([c0[0] + np.cos(a) * rr, c0[1] + np.sin(a) * rr, c0[2] - droop * (rr / max(r0, 1e-6))], -1)
    if r1 <= 1e-6:
        top = c1[None, :]
    else:
        top = np.stack([c1[0] + np.cos(a) * r1, c1[1] + np.sin(a) * r1, np.full(sides, c1[2])], -1)
    under = np.array([[c0[0], c0[1], c0[2] + 0.25 * (c1[2] - c0[2])]])
    v = np.concatenate([bot, top, under])
    t = []
    nt = len(top)
    ui = sides + nt
    for k in range(sides):
        k1 = (k + 1) % sides
        if nt == 1:
            t.append([k, k1, sides])
        else:
            t.append([k, k1, sides + k1])
            t.append([k, sides + k1, sides + k])
        t.append([k1, k, ui])
    return v, np.array(t, np.int64)


def merge(parts):
    vs, ts, n = [], [], 0
    for v, t in parts:
        vs.append(v)
        ts.append(t + n)
        n += len(v)
    return np.concatenate(vs), np.concatenate(ts)


def vertex_normals(v, t):
    fn = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    n = np.zeros_like(v)
    for k in range(3):
        np.add.at(n, t[:, k], fn)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def soft_normals(v, n, center, radii, k):
    """Normales mêlées à celles de l'ellipsoïde d'ensemble : la couronne s'éclaire comme une forme simple."""
    e = (v - center) / (radii ** 2)
    e /= np.maximum(np.linalg.norm(e, axis=1, keepdims=True), 1e-9)
    m = n * (1 - k) + e * k
    return m / np.maximum(np.linalg.norm(m, axis=1, keepdims=True), 1e-9)


def occlusion(v, n, all_v, all_t, dist, rays=48):
    """Part du ciel vue par chaque sommet (rayons dans l'hémisphère de la normale, portée dist)."""
    bvh = BVHTree.FromPolygons([Vector(p) for p in all_v], all_t.tolist(), epsilon=1e-5)
    g = np.random.default_rng(3)
    d = g.normal(size=(rays, 3))
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    out = np.empty(len(v))
    for i in range(len(v)):
        p, nn = v[i], n[i]
        seen = 0.0
        tot = 0.0
        for r in d:
            c = float(np.dot(r, nn))
            if c <= 0:
                r = -r
                c = -c
            hit = bvh.ray_cast(Vector(p + nn * 0.02 * dist), Vector(r), dist)
            w = c
            tot += w
            if hit[0] is None:
                seen += w
        out[i] = seen / max(tot, 1e-9)
    return out


def finish(leaves, wood, crown_c, crown_r, soft, ao_dist):
    """Assemble un niveau de détail : normales adoucies, ombre interne, repère Godot."""
    lv, lt = leaves
    ln = soft_normals(lv, vertex_normals(lv, lt), crown_c, crown_r, soft)
    wv, wt = wood
    wn = vertex_normals(wv, wt)
    av, at = merge([leaves, wood])
    lo = occlusion(lv, ln, av, at, ao_dist)
    wo = occlusion(wv, wn, av, at, ao_dist)
    # Le cœur et le dessous de la couronne, plus sombres (comme une ombre peinte)
    up = np.clip((lv[:, 2] - (crown_c[2] - crown_r[2])) / (2 * crown_r[2]), 0, 1)
    lo = lo * (0.72 + 0.28 * up)
    v = np.concatenate([lv, wv])
    n = np.concatenate([ln, wn])
    ao = np.concatenate([lo, wo])
    leaf = np.concatenate([np.ones(len(lv)), np.zeros(len(wv))])
    t = np.concatenate([lt, wt + len(lv)])
    # Blender (x, y, z haut) -> Godot (x, haut, z) : l'échange y/z inverse le sens des triangles, ce qu'il
    # faut justement (faces avant : sens inverse des aiguilles d'une montre dans Blender, l'autre dans Godot)
    gv = v[:, [0, 2, 1]]
    gn = n[:, [0, 2, 1]]
    gt = t
    col = np.stack([ao, leaf], -1)
    return {
        'v': np.round(gv, 3).reshape(-1).tolist(),
        'n': np.round(gn, 3).reshape(-1).tolist(),
        'c': np.round(col, 3).reshape(-1).tolist(),
        'i': gt.reshape(-1).astype(int).tolist(),
    }, len(t)


def trunk(h, r0, r1, sides, branches=()):
    parts = [cone((0, 0, -0.3), (0, 0, h), r0, r1, sides)]
    for b0, b1, br in branches:
        parts.append(cone(b0, b1, br, br * 0.45, max(4, sides - 2)))
    return merge(parts)


def deciduous(name, H, crown_c, crown_r, n_blobs, seed, lean=0.0, tris=900):
    """Feuillu : tronc, quelques branches, couronne de boules."""
    g = np.random.default_rng(seed)
    cc = np.array(crown_c, float)
    cr = np.array(crown_r, float)
    spheres = [(cc + np.array([lean, 0, -0.1 * cr[2]]), cr * 0.62)]
    for k in range(n_blobs):
        a = 2 * math.pi * k / n_blobs + g.uniform(-0.3, 0.3)
        el = g.uniform(-0.35, 0.75)
        d = np.array([math.cos(a) * math.cos(el), math.sin(a) * math.cos(el), math.sin(el)])
        s = g.uniform(0.38, 0.52)
        spheres.append((cc + d * cr * (1 - s) * 0.95, cr * s * np.array([1, 1, 0.85])))
    base = cc[2] - cr[2]
    br = [((0, 0, base * 0.85), tuple(cc + np.array([math.cos(a), math.sin(a), -0.1]) * cr * 0.55), 0.16 * cr[0] / 4)
          for a in (0.4, 2.5, 4.4)]
    near_l = blob_crown(name, spheres, cr.min() * 0.16, tris, seed)
    far_l = blob_crown(name + '_loin', spheres, cr.min() * 0.3, 70, seed)
    tw = 0.045 * cr[0] + 0.1
    near = finish(near_l, trunk(cc[2], tw, tw * 0.55, 8, br), cc, cr, 0.75, cr.max() * 0.8)
    far = finish(far_l, trunk(base + 0.5, tw, tw * 0.7, 4), cc, cr, 0.75, cr.max() * 0.8)
    return near, far


def conifer(name, H, R, tiers, base, seed, waves=7, wave=0.12, slim=1.0):
    """Sapin : étages de cônes, chacun un peu plus étroit, bord du bas ondulé et tombant."""
    g = np.random.default_rng(seed)
    out = []
    for sides, wv in ((14, wave), (7, 0.0)):
        parts = []
        span = H - base
        for k in range(tiers):
            f0 = k / tiers
            z0 = base + span * (f0 ** 1.05) * 0.92
            z1 = min(H, z0 + span * (1.7 / tiers + 0.08))
            r0 = R * (1.0 - f0 * 0.82) * slim
            if k == tiers - 1:
                z1 = H
            parts.append(cone((0, 0, z0), (0, 0, z1), r0, 0.0, sides, wv, waves, droop=0.35 * r0 / R * 1.2,
                              seed=g.uniform(0, 6.28)))
        leaves = merge(parts)
        cc = np.array([0, 0, (base + H) * 0.5])
        cr = np.array([R * slim, R * slim, (H - base) * 0.5])
        wood = trunk(base + 1.0, 0.05 * R + 0.12, 0.08 * R, 7 if sides > 7 else 4)
        out.append(finish(leaves, wood, cc, cr, 0.5, R * 1.4))
    return out[0], out[1]


def meta(name, near, far, H, cc, cr):
    H = round(float(np.max(np.array(near[0]['v']).reshape(-1, 3)[:, 1])), 3)  # sommet réel
    return {'name': name, 'height': H, 'frame': H,
            'crown_c': [round(cc[0], 3), round(cc[2], 3), round(cc[1], 3)],
            'crown_r': [round(cr[0], 3), round(cr[2], 3), round(cr[1], 3)],
            'near': near[0], 'far': far[0], 'tris': [near[1], far[1]]}


def main():
    reset()
    vs = []
    # Feuillu : grand arbre rond (taille du « feuillu » du jeu, couronne un peu plus ramassée)
    n, f = deciduous('feuillu', 18.0, (0, 0, 11.0), (7.6, 7.2, 6.2), 9, 11)
    vs.append(meta('feuillu', n, f, 17.2, (0, 0, 11.0), (7.6, 7.2, 6.2)))
    # Tremble : petit arbre élancé, couronne haute et étroite
    n, f = deciduous('tremble', 5.0, (0, 0, 3.0), (1.5, 1.5, 1.9), 7, 23, lean=0.1, tris=600)
    vs.append(meta('tremble', n, f, 4.9, (0, 0, 3.0), (1.5, 1.5, 1.9)))
    # Sapins : élancé, moyen, trapu
    for name, H, R, tiers, base, seed, slim in (('sapin_a', 19.0, 3.6, 6, 3.0, 31, 1.0),
                                                ('sapin_b', 14.0, 3.2, 5, 2.2, 37, 1.0),
                                                ('sapin_c', 14.5, 3.4, 4, 2.6, 41, 1.1)):
        n, f = conifer(name, H, R, tiers, base, seed, slim=slim)
        vs.append(meta(name, n, f, H, (0, 0, (base + H) * 0.5), (R * slim, R * slim, (H - base) * 0.5)))
    # Buisson : boule basse (arbustes du parcours)
    n, f = deciduous('buisson', 1.6, (0, 0, 0.75), (1.0, 1.0, 0.75), 6, 53, tris=240)
    vs.append(meta('buisson', n, f, 1.5, (0, 0, 0.75), (1.0, 1.0, 0.75)))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, 'w') as fh:
        json.dump({'variants': vs}, fh, separators=(',', ':'))
    for v in vs:
        print(v['name'], 'triangles proche/loin :', v['tris'])
    print('écrit', OUT, os.path.getsize(OUT) // 1024, 'Ko')


if __name__ == '__main__':
    main()
