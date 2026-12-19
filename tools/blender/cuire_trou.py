"""Finition d'un trou dans Blender : sol en matériaux photo et lumière précalculée (Cycles).

    godot --headless --path . --script res://tools/blender/hauteurs.gd -- 2 /tmp/cuis/trou_02
    /opt/bvenv/bin/python tools/blender/cuire_trou.py 2 /tmp/cuis/trou_02 [--rapide]

(Blender 5.3 en module Python : pip install bpy==5.3.1 pillow scipy. Avec Blender installé :
blender -b --python tools/blender/cuire_trou.py -- 2 /tmp/cuis/trou_02.)

Produit, dans assets/parcours/trou_NN/ :
  - sol.png : couleur du sol à 25 cm par pixel sur la carte du trou (allée, roughs, départ, collets,
    fosses, sous-bois, berges), composée de textures photo Poly Haven (CC0), avec bandes de tonte,
    lisières tondues et ombres des bords de coupe ;
  - lumiere.png : 25 cm par pixel. R = part du soleil qui arrive au sol (ombres des arbres et du relief,
    feuillage ajouré), V = part du ciel (occlusion du relief et des arbres).
Et la scène elle-même, trou_NN.blend (à côté du préfixe d'entrée), à ouvrir dans Blender pour
retoucher à la main : couleurs, textures et échelles sont des nœuds du matériau « Sol ».
"""
import json
import math
import os
import sys
import urllib.request

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import commun  # noqa: E402

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

SOL_RES = 0.25
LUM_RES = 0.25
TEX_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'textures')
# Textures photo (Poly Haven, CC0) : téléchargées au premier lancement, hors du dépôt
PHOTOS = ['leafy_grass', 'sparse_grass', 'forest_leaves_02', 'coast_sand_01', 'forrest_ground_01']

# Palette (sRGB), comme game/world/look.gdshaderinc, un peu moins saturée : la photo apporte la variété
PAL = {
    'deep': (0.170, 0.290, 0.105), 'rough': (0.235, 0.385, 0.135), 'cut': (0.300, 0.475, 0.160),
    'fair': (0.360, 0.590, 0.190), 'tee': (0.370, 0.600, 0.195), 'collar': (0.370, 0.600, 0.200),
    'green': (0.470, 0.700, 0.240), 'sand': (0.860, 0.800, 0.650), 'mud': (0.190, 0.200, 0.135),
    'floor': (0.235, 0.230, 0.135),
}


def lin(c):
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


def photo(name):
    os.makedirs(TEX_DIR, exist_ok=True)
    path = os.path.join(TEX_DIR, name + '_2k.jpg')
    if not os.path.exists(path):
        ua = {'User-Agent': 'golfv2-outils/1.0'}  # sans nom de client, Poly Haven refuse (403)
        with urllib.request.urlopen(urllib.request.Request('https://api.polyhaven.com/files/' + name, headers=ua)) as r:
            files = json.load(r)
        key = 'Diffuse' if 'Diffuse' in files else 'diffuse'
        url = files[key]['2k']['jpg']['url']
        print('téléchargement', url)
        with urllib.request.urlopen(urllib.request.Request(url, headers=ua)) as r, open(path, 'wb') as fo:
            fo.write(r.read())
    return path


# ---------------------------------------------------------------- masques (numpy)

def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def inside(d, soft):
    return 1.0 - smoothstep(-soft, soft, d)


def fbm(shape, res, sizes, seed):
    """Bruit fractal lisse (-1..1 environ), tailles des taches en m."""
    rng = np.random.default_rng(seed)
    out = np.zeros(shape, np.float32)
    amp, tot = 1.0, 0.0
    for s in sizes:
        cells = max(int(s / res), 1)
        g = rng.standard_normal((shape[0] // cells + 3, shape[1] // cells + 3)).astype(np.float32)
        z = ndimage.zoom(g, cells, order=3)[:shape[0], :shape[1]]
        out += amp * z
        tot += amp
        amp *= 0.55
    return out / tot


def stripes(u, w):
    d = np.abs(np.mod(u / w, 1.0) - 0.5) - 0.25
    return np.where(d > 0, 1.0, -1.0) * smoothstep(0, 0.02, np.abs(d)) * 1.0


def masks(h, info):
    cx0, cy0, cw, ch = info['carte']
    nx, ny = int(round(cw / SOL_RES)), int(round(ch / SOL_RES))
    jj, ii = np.mgrid[0:ny, 0:nx].astype(np.float32)
    x = cx0 + (ii + 0.5) * SOL_RES
    y = cy0 + (jj + 0.5) * SOL_RES
    sd, c = commun.sdf_map(h)
    u = (x - c['x0']) / c['res'] - 0.5
    v = (y - c['y0']) / c['res'] - 0.5
    ch4 = [ndimage.map_coordinates(sd[..., k], [v, u], order=3, mode='nearest') for k in range(4)]
    fw, sand, water, other = ch4
    gs, g = commun.green_sdf(h)
    gox, goy = commun.green_origin(h)
    gu = (x - gox) / g['res'] - 0.5
    gv = (y - goy) / g['res'] - 0.5
    gd = ndimage.map_coordinates(gs, [gv, gu], order=3, mode='constant', cval=99.0)
    ingr = (gu > 0) & (gv > 0) & (gu < gs.shape[1] - 1) & (gv < gs.shape[0] - 1)
    gd = np.where(ingr, gd, 99.0)
    gcx, gcy = info['green'][0], info['green'][1]
    tx, ty = info['depart'][0], info['depart'][1]
    ax = np.array(info['axe'], dtype=np.float32)
    ax /= np.linalg.norm(ax)
    hx, hy = info['drapeau']

    # Bruits : lisière du rough irrégulière, bords tondus nets, taches
    n_big = fbm(x.shape, SOL_RES, [9.0, 4.0, 1.5], 1)
    n_mid = fbm(x.shape, SOL_RES, [2.5, 0.8], 2)
    n_fine = fbm(x.shape, SOL_RES, [0.6], 3)

    dg = np.hypot((x - gcx) / 1.4, y - gcy)
    dtx, dty = np.abs(x - tx), np.abs(y - ty)
    tee_box = np.maximum(dtx - 16.0, np.maximum(-8.0 - y, y - 58.0))
    rd = np.minimum(np.minimum(fw - 13.0, dg - 30.0), tee_box)
    rough = inside(rd + 1.6 * n_big, 0.5)
    cut1 = inside(fw - 1.7 + 0.05 * n_fine, 0.08)
    fair = inside(fw, 0.06)
    tee_d = np.hypot(np.maximum(dtx - 3.4, 0), np.maximum(dty - 5.4, 0)) - 0.6
    tee = inside(tee_d, 0.05)
    collar_m = 1.08
    collar = np.maximum(inside(gd - collar_m, 0.04), inside(other, 0.05))
    green = inside(gd, 0.03)
    sandm = inside(sand + 0.04 * n_fine, 0.04)
    bank = inside(water - 0.55 - 0.25 * n_mid, 0.06) * (1.0 - inside(water, 0.03))
    mud = inside(water, 0.03)

    # Sous-bois : feuilles et terre sous les couronnes (hors des surfaces tondues)
    cov = np.zeros(x.shape, bool)
    for t in info['arbres']:
        r = t[5] * (0.85 if t[3] != 0 else 0.7)
        i0, i1 = int((t[0] - r - cx0) / SOL_RES), int((t[0] + r - cx0) / SOL_RES) + 1
        j0, j1 = int((t[1] - r - cy0) / SOL_RES), int((t[1] + r - cy0) / SOL_RES) + 1
        if i1 < 0 or j1 < 0 or i0 >= nx or j0 >= ny:
            continue
        i0, j0 = max(i0, 0), max(j0, 0)
        i1, j1 = min(i1, nx), min(j1, ny)
        sub = (x[j0:j1, i0:i1] - t[0]) ** 2 + (y[j0:j1, i0:i1] - t[1]) ** 2 < r * r
        cov[j0:j1, i0:i1] |= sub
    d_out = ndimage.distance_transform_edt(~cov) * SOL_RES
    d_in = ndimage.distance_transform_edt(cov) * SOL_RES
    cd = d_out - d_in
    mown = np.maximum.reduce([fair, cut1, tee, collar, green])
    floor = 0.8 * inside(cd + 1.2 * n_mid + 1.2, 1.0) * (1.0 - mown) * (1.0 - sandm) * (1.0 - 0.7 * rough)

    # Facteur de luminosité : bandes de tonte, ombres des bords de coupe, creux des fosses
    across = (x - tx) * -ax[1] + (y - ty) * ax[0]
    along_hole = (x - hx) * ax[0] + (y - hy) * ax[1]
    mul = np.ones(x.shape, np.float32)
    mul *= 1.0 + 0.085 * stripes(across, 9.0) * fair * (1 - tee)
    mul *= 1.0 + 0.07 * stripes(across, 1.5) * tee
    mul *= 1.0 + 0.06 * stripes(along_hole, 1.6) * green
    mul *= 1.0 + 0.04 * stripes(gd, 0.7) * collar * (1 - green)
    mul *= 1.0 - 0.14 * (1.0 - smoothstep(0.0, 0.8, -rd)) * rough * (1 - mown)
    mul *= 1.0 - 0.16 * (1.0 - smoothstep(0.0, 0.7, fw - 1.7)) * (fw > 1.7) * (1 - mown * 0)
    mul *= 1.0 - 0.12 * (1.0 - smoothstep(0.0, 0.45, fw)) * (fw > 0)
    mul *= 1.0 - 0.14 * (1.0 - smoothstep(0.0, 0.5, gd - collar_m)) * (gd > collar_m)
    lip = (1.0 - smoothstep(0.0, 0.45, sand)) * (sand > 0)
    mul *= 1.0 - 0.25 * lip
    under = 1.0 - smoothstep(0.0, 1.4, -sand)
    mul *= 1.0 - 0.28 * under * under * sandm
    # Usure : départ et entrée du green un peu piétinés (taches plus jaunes = plus sombres ici)
    mul *= 1.0 - 0.05 * np.clip(n_mid, 0, 1) * tee

    A = np.stack([rough, cut1, fair, tee], -1)
    B = np.stack([collar, green, sandm, floor], -1)
    C = np.stack([bank, mud, mul * 0.5, np.zeros_like(mul)], -1)
    return (nx, ny), A, B, C


def flat_colors(A, B, C):
    """Le même sol en couleurs unies (linéaires) : sol cuit / sol uni = ce qu'ajoutent les photos."""
    P = {k: np.array(lin(v), np.float32) for k, v in PAL.items()}
    c = np.broadcast_to(P['deep'], A.shape[:2] + (3,)).copy()
    for k, w in [('rough', A[..., 0]), ('floor', B[..., 3]), ('cut', A[..., 1]), ('fair', A[..., 2]),
                 ('tee', A[..., 3]), ('collar', B[..., 0]), ('green', B[..., 1]), ('sand', B[..., 2]),
                 ('mud', C[..., 1])]:
        c += (P[k] - c) * w[..., None]
    c *= 1.0 + (np.array([0.55, 0.58, 0.48], np.float32) - 1.0) * C[..., 0:1]
    return c * (C[..., 2:3] * 2.0)


def np_image(name, arr):
    ny, nx = arr.shape[:2]
    img = bpy.data.images.new(name, nx, ny, alpha=True, float_buffer=True)
    img.colorspace_settings.name = 'Non-Color'
    img.alpha_mode = 'CHANNEL_PACKED'  # 4 masques indépendants (pas d'alpha prémultiplié)
    img.pixels.foreach_set(arr.astype(np.float32).reshape(-1))
    img.pack()
    return img


# ---------------------------------------------------------------- scène

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.render.threads_mode = 'AUTO'
    return sc


def grid_mesh(name, xs0, ys0, res, nx, ny, z, uv_rect, res_y=None):
    """Grille régulière (lignes = y croissants), UV = position dans uv_rect (x0, y0, w, h)."""
    jj, ii = np.mgrid[0:ny, 0:nx]
    vx = (xs0 + ii * res).reshape(-1)
    vy = (ys0 + jj * (res_y or res)).reshape(-1)
    verts = np.stack([vx, vy, z.reshape(-1)], -1).astype(np.float32)
    q = (jj[:-1, :-1] * nx + ii[:-1, :-1]).reshape(-1)
    quads = np.stack([q, q + 1, q + nx + 1, q + nx], -1)
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(verts))
    me.vertices.foreach_set('co', verts.reshape(-1))
    me.loops.add(quads.size)
    me.loops.foreach_set('vertex_index', quads.reshape(-1).astype(np.int32))
    me.polygons.add(len(quads))
    me.polygons.foreach_set('loop_start', np.arange(0, quads.size, 4, dtype=np.int32))
    me.polygons.foreach_set('loop_total', np.full(len(quads), 4, np.int32))
    me.update()
    me.validate()
    uvl = me.uv_layers.new(name='carte')
    lv = verts[quads.reshape(-1)]
    uv = np.stack([(lv[:, 0] - uv_rect[0]) / uv_rect[2], (lv[:, 1] - uv_rect[1]) / uv_rect[3]], -1)
    uvl.data.foreach_set('uv', uv.reshape(-1).astype(np.float32))
    me.shade_smooth()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def icosphere(sub):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub, radius=1.0)
    ob = bpy.context.active_object
    v = np.array([p.co[:] for p in ob.data.vertices], np.float32)
    f = np.array([p.vertices[:] for p in ob.data.polygons], np.int32)
    bpy.data.objects.remove(ob)
    return v, f


def leaf_card_material(name):
    """Cartes de feuillage du modèle : l'image des feuilles (alpha) découpe l'ombre, comme dans le jeu."""
    m = bpy.data.materials.new('Feuilles_' + name)
    nt = m.node_tree
    nt.nodes.clear()
    out = node(nt, 'ShaderNodeOutputMaterial', (600, 0))
    img = bpy.data.images.load(os.path.join(commun.RACINE, 'assets', 'arbres', 'feuilles_%s.png' % name), check_existing=True)
    tex = node(nt, 'ShaderNodeTexImage', (-300, 0), image=img)
    uv = node(nt, 'ShaderNodeUVMap', (-500, 0), uv_map='feuilles')
    nt.links.new(uv.outputs['UV'], tex.inputs['Vector'])
    cut = node(nt, 'ShaderNodeMath', (0, 0), operation='GREATER_THAN')
    cut.inputs[1].default_value = 0.5  # même seuil que tree_leaf.gdshader (ALPHA_SCISSOR_THRESHOLD)
    nt.links.new(tex.outputs['Alpha'], cut.inputs[0])
    dif = node(nt, 'ShaderNodeBsdfDiffuse', (200, 100))
    dif.inputs['Color'].default_value = (0.08, 0.16, 0.05, 1)
    tr = node(nt, 'ShaderNodeBsdfTransparent', (200, -100))
    mix = node(nt, 'ShaderNodeMixShader', (400, 0))
    nt.links.new(cut.outputs[0], mix.inputs['Fac'])
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(dif.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs['Surface'])
    return m


def tri_mesh(name, v, uv=None, uv_name='uv'):
    """Maillage en triangles à la suite (comme modeles.json), repère Godot (x, haut, z) -> Blender."""
    v = np.array(v, np.float32).reshape(-1, 3)[:, [0, 2, 1]]
    n = len(v) // 3
    me = bpy.data.meshes.new(name)
    me.from_pydata(v.tolist(), [], np.arange(n * 3).reshape(n, 3).tolist())
    if uv is not None:
        u = np.array(uv, np.float32).reshape(-1, 2)
        lay = me.uv_layers.new(name=uv_name)
        lay.data.foreach_set('uv', u.reshape(-1))
    me.update()
    return me


def toon_protos():
    """Arbres stylisés (assets/arbres_stylises/, tools/blender/arbres_stylises.py) : volumes pleins, maillage proche."""
    with open(os.path.join(commun.RACINE, 'assets', 'arbres_stylises', 'modeles.json')) as f:
        variants = json.load(f)['variants']
    mat = plain_material('Arbre_stylise', (0.15, 0.3, 0.1, 1))
    protos = []
    for v in variants:
        p = np.array(v['near']['v'], np.float32).reshape(-1, 3)[:, [0, 2, 1]]
        t = np.array(v['near']['i'], np.int64).reshape(-1, 3)
        me = bpy.data.meshes.new('stylise_' + v['name'])
        me.from_pydata(p.tolist(), [], t.tolist())
        me.update()
        me.materials.append(mat)
        protos.append((me,))
    return protos


def trees_mesh(info):
    """Les arbres du trou : les mêmes modèles 3D que le jeu (assets/arbres/modeles.json, game/world/
    tree_models.gd), placés comme game/world/forest.gd, feuilles découpées par leur image ; arbustes en boules.
    Trou au style « dessin » (info['dessin']) : arbres et arbustes stylisés."""
    toon = info.get('dessin', False)
    with open(os.path.join(commun.RACINE, 'assets', 'arbres', 'modeles.json')) as f:
        variants = [] if toon else json.load(f)['variants']
    bark = plain_material('Ecorce', (0.2, 0.15, 0.1, 1))
    protos = toon_protos() if toon else []
    for k, v in enumerate(variants):
        wood = tri_mesh('bois_' + v['name'], v['wood']['v'])
        wood.materials.append(bark)
        uv = np.array(v['cards']['uv'], np.float32).reshape(-1, 2)
        uv[:, 1] = 1.0 - uv[:, 1]  # UV Godot (v vers le bas) -> Blender
        cards = tri_mesh('feuilles_' + v['name'], v['cards']['v'], uv, 'feuilles')
        cards.materials.append(leaf_card_material(v['name']))
        protos.append((wood, cards))
    coll = bpy.data.collections.new('Arbres')
    bpy.context.scene.collection.children.link(coll)
    P = np.array([[1, 0, 0, 0], [0, 0, 1, 0], [0, 1, 0, 0], [0, 0, 0, 1]], np.float32)
    for e in info['modeles']:
        mi = int(e[0])
        bx, by, bz, o = e[1:4], e[4:7], e[7:10], e[10:13]
        G = np.eye(4, dtype=np.float32)
        G[:3, 0], G[:3, 1], G[:3, 2], G[:3, 3] = bx, by, bz, o
        M = P @ G @ P
        for me in protos[mi]:
            ob = bpy.data.objects.new(me.name, me)
            ob.matrix_world = Matrix(M.tolist())
            coll.objects.link(ob)
    # Arbustes : boules
    sv, sf = icosphere(2)
    vs, fs, nc = [], [], 0
    for b in ([] if toon else info['arbustes']):
        x, y, z, hh = b
        vs.append(sv * np.array([hh * 0.6, hh * 0.6, hh * 0.45], np.float32) + np.array([x, y, z + hh * 0.4], np.float32))
        fs.append(sf + nc)
        nc += len(sv)
    if vs:
        me = bpy.data.meshes.new('Arbustes')
        me.from_pydata(np.concatenate(vs).tolist(), [], np.concatenate(fs).tolist())
        me.update()
        me.materials.append(leaf_material())
        ob = bpy.data.objects.new('Arbustes', me)
        coll.objects.link(ob)


def node(nt, kind, loc, **kw):
    n = nt.nodes.new(kind)
    n.location = loc
    for k, v in kw.items():
        setattr(n, k, v)
    return n


def leaf_material():
    """Feuillage ajouré : le soleil passe par les trous (ombres tachetées, pas des disques pleins)."""
    m = bpy.data.materials.new('Feuillage')
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = node(nt, 'ShaderNodeOutputMaterial', (600, 0))
    dif = node(nt, 'ShaderNodeBsdfDiffuse', (200, 100))
    dif.inputs['Color'].default_value = (0.08, 0.16, 0.05, 1)
    tr = node(nt, 'ShaderNodeBsdfTransparent', (200, -100))
    tc = node(nt, 'ShaderNodeTexCoord', (-600, 0))
    nz = node(nt, 'ShaderNodeTexNoise', (-400, 0))
    nz.inputs['Scale'].default_value = 0.9
    nz.inputs['Detail'].default_value = 4.0
    ramp = node(nt, 'ShaderNodeValToRGB', (-150, 0))
    # ~80 % de feuilles : l'ombre d'un feuillu est franche, avec quelques taches de soleil
    ramp.color_ramp.elements[0].position = 0.31
    ramp.color_ramp.elements[1].position = 0.36
    mix = node(nt, 'ShaderNodeMixShader', (400, 0))
    nt.links.new(tc.outputs['Object'], nz.inputs['Vector'])
    nt.links.new(nz.outputs['Fac'], ramp.inputs['Fac'])
    nt.links.new(ramp.outputs['Color'], mix.inputs['Fac'])
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(dif.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs['Surface'])
    return m


def plain_material(name, col):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = node(nt, 'ShaderNodeOutputMaterial', (300, 0))
    dif = node(nt, 'ShaderNodeBsdfDiffuse', (0, 0))
    dif.inputs['Color'].default_value = col
    nt.links.new(dif.outputs[0], out.inputs['Surface'])
    return m


def ground_material(imgA, imgB, imgC, rect):
    """Matériau « Sol » : couches de textures photo, du gros rough au green, selon les masques du trou.

    Chaque couche = couleur cible x (photo / sa couleur moyenne) : la photo donne le grain et les
    nuances, la couleur cible garde l'allure du parcours. Tout se règle ici à la main dans Blender.
    """
    m = bpy.data.materials.new('Sol')
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    L = nt.links
    out = node(nt, 'ShaderNodeOutputMaterial', (2600, 0))
    emi = node(nt, 'ShaderNodeEmission', (2400, 0))
    L.new(emi.outputs[0], out.inputs['Surface'])
    uvn = node(nt, 'ShaderNodeUVMap', (-1400, 400), uv_map='carte')
    tc = node(nt, 'ShaderNodeTexCoord', (-1400, 0))

    def mask_img(img, y):
        n = node(nt, 'ShaderNodeTexImage', (-1100, y), image=img, interpolation='Linear', extension='EXTEND')
        L.new(uvn.outputs['UV'], n.inputs['Vector'])
        sep = node(nt, 'ShaderNodeSeparateColor', (-800, y))
        L.new(n.outputs['Color'], sep.inputs['Color'])
        return sep, n

    sA, nA = mask_img(imgA, 600)
    sB, nB = mask_img(imgB, 300)
    sC, nC = mask_img(imgC, 0)
    L.new(nA.outputs['Alpha'], node(nt, 'NodeReroute', (-700, 700)).inputs[0])
    tee_a = nA.outputs['Alpha']
    floor_a = nB.outputs['Alpha']

    means = {}

    def layer(name, tex, tile, strength, y, col=None):
        """Couleur d'une couche : photo ramenée à la couleur cible."""
        path = photo(tex)
        if tex not in means:
            a = np.asarray(Image.open(path).convert('RGB').resize((256, 256)), np.float32) / 255.0
            a = np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)
            means[tex] = a.reshape(-1, 3).mean(0)
        img = bpy.data.images.load(path, check_existing=True)
        # Deux lectures de la photo (échelles et angles différents), moyennées : la répétition de la
        # tuile ne se voit plus, même vue d'en haut
        samples = []
        for k, (sc_k, rot) in enumerate([(1.0, 0.0), (1.37, 0.65)]):
            mp = node(nt, 'ShaderNodeMapping', (-500, y - 120 * k))
            mp.inputs['Scale'].default_value = (1.0 / (tile * sc_k), 1.0 / (tile * sc_k), 1.0)
            mp.inputs['Rotation'].default_value = (0.0, 0.0, rot)
            L.new(tc.outputs['Object'], mp.inputs['Vector'])
            t_k = node(nt, 'ShaderNodeTexImage', (-300, y - 120 * k), image=img)
            L.new(mp.outputs['Vector'], t_k.inputs['Vector'])
            samples.append(t_k)
        it = node(nt, 'ShaderNodeMix', (-120, y), data_type='RGBA')
        it.inputs['Factor'].default_value = 0.5
        L.new(samples[0].outputs['Color'], it.inputs['A'])
        L.new(samples[1].outputs['Color'], it.inputs['B'])
        target = lin(PAL[col or name])
        k = [target[i] / max(means[tex][i], 1e-3) for i in range(3)]
        mul = node(nt, 'ShaderNodeMix', (0, y), data_type='RGBA', blend_type='MULTIPLY', label=name)
        mul.inputs['Factor'].default_value = 1.0
        L.new(it.outputs['Result'], mul.inputs['A'])
        mul.inputs['B'].default_value = (*k, 1.0)
        mx = node(nt, 'ShaderNodeMix', (200, y), data_type='RGBA', label=name + ' (force photo)')
        mx.inputs['Factor'].default_value = strength
        mx.inputs['A'].default_value = (*target, 1.0)
        L.new(mul.outputs['Result'], mx.inputs['B'])
        return mx.outputs['Result']

    layers = [
        ('deep', 'leafy_grass', 9.0, 0.6, None),
        ('rough', 'leafy_grass', 6.0, 0.5, sA.outputs['Red']),
        ('floor', 'forest_leaves_02', 6.0, 0.9, floor_a),
        ('cut', 'sparse_grass', 3.0, 0.25, sA.outputs['Green']),
        ('fair', 'sparse_grass', 5.0, 0.20, sA.outputs['Blue']),
        ('tee', 'sparse_grass', 3.0, 0.20, tee_a),
        ('collar', 'sparse_grass', 3.0, 0.20, sB.outputs['Red']),
        ('green', 'sparse_grass', 1.5, 0.22, sB.outputs['Green']),
        ('sand', 'coast_sand_01', 4.0, 0.75, sB.outputs['Blue']),
        ('mud', 'forrest_ground_01', 5.0, 0.6, sC.outputs['Green']),
    ]
    cur = None
    y = 900
    for i, (name, tex, tile, strength, fac) in enumerate(layers):
        col = layer(name, tex, tile, strength, y)
        if cur is None:
            cur = col
        else:
            mx = node(nt, 'ShaderNodeMix', (500 + i * 120, y), data_type='RGBA', label='+ ' + name)
            L.new(fac, mx.inputs['Factor'])
            L.new(cur, mx.inputs['A'])
            L.new(col, mx.inputs['B'])
            cur = mx.outputs['Result']
        y -= 300
    # Berge mouillée : plus sombre
    bank = node(nt, 'ShaderNodeMix', (1800, 0), data_type='RGBA', blend_type='MULTIPLY', label='berge')
    L.new(sC.outputs['Red'], bank.inputs['Factor'])
    L.new(cur, bank.inputs['A'])
    bank.inputs['B'].default_value = (0.55, 0.58, 0.48, 1)
    # Grandes taches de couleur dans l'herbe (sol plus ou moins arrosé)
    nz = node(nt, 'ShaderNodeTexNoise', (1500, -400))
    nz.inputs['Scale'].default_value = 0.025
    nz.inputs['Detail'].default_value = 3.0
    L.new(tc.outputs['Object'], nz.inputs['Vector'])
    tint = node(nt, 'ShaderNodeValToRGB', (1700, -400))
    tint.color_ramp.elements[0].color = (0.86, 0.84, 0.74, 1)
    tint.color_ramp.elements[1].color = (1.10, 1.12, 1.02, 1)
    tint.color_ramp.elements[0].position = 0.35
    tint.color_ramp.elements[1].position = 0.65
    L.new(nz.outputs['Fac'], tint.inputs['Fac'])
    grass_only = node(nt, 'ShaderNodeMath', (1700, -650), operation='SUBTRACT')
    grass_only.inputs[0].default_value = 1.0
    L.new(sB.outputs['Blue'], grass_only.inputs[1])
    tmix = node(nt, 'ShaderNodeMix', (2000, -200), data_type='RGBA', blend_type='MULTIPLY', label='taches')
    L.new(grass_only.outputs[0], tmix.inputs['Factor'])
    L.new(bank.outputs['Result'], tmix.inputs['A'])
    L.new(tint.outputs['Color'], tmix.inputs['B'])
    # Bandes de tonte, ombres des bords (facteur x 0,5 dans le canal bleu de C)
    k2 = node(nt, 'ShaderNodeMath', (1900, -600), operation='MULTIPLY')
    L.new(sC.outputs['Blue'], k2.inputs[0])
    k2.inputs[1].default_value = 2.0
    fin = node(nt, 'ShaderNodeVectorMath', (2200, -100), operation='SCALE')
    L.new(tmix.outputs['Result'], fin.inputs[0])
    L.new(k2.outputs[0], fin.inputs['Scale'])
    L.new(fin.outputs[0], emi.inputs['Color'])
    return m


def bake(ob, img, kind, samples, **kw):
    sc = bpy.context.scene
    sc.cycles.samples = samples
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    for mat in ob.data.materials:
        nt = mat.node_tree
        for n in nt.nodes:
            n.select = False
        tn = nt.nodes.get('cible') or nt.nodes.new('ShaderNodeTexImage')
        tn.name = 'cible'
        tn.image = img
        tn.select = True
        nt.nodes.active = tn
    sc.render.bake.margin = 4
    sc.render.bake.target = 'IMAGE_TEXTURES'
    bpy.ops.object.bake(type=kind, uv_layer='carte', **kw)


def to_np(img):
    a = np.empty(img.size[0] * img.size[1] * 4, np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(img.size[1], img.size[0], 4)


def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
    n = int(argv[0])
    prefix = argv[1]
    fast = '--rapide' in argv
    d = commun.course()
    h = commun.hole(d, n)
    with open(prefix + '.json') as f:
        info = json.load(f)
    hs = np.fromfile(prefix + '.f32', np.float32).reshape(info['ny'], info['nx'])
    outdir = os.path.join(commun.RACINE, 'assets', 'parcours', 'trou_%02d' % n)
    os.makedirs(outdir, exist_ok=True)
    rect = info['carte']

    sc = reset()
    # Ciel : blanc uniforme (la part du ciel est mesurée, sa couleur est donnée par le jeu)
    world = bpy.data.worlds.new('Ciel')
    world.use_nodes = True
    world.node_tree.nodes['Background'].inputs['Color'].default_value = (1, 1, 1, 1)
    world.node_tree.nodes['Background'].inputs['Strength'].default_value = 1.0
    sc.world = world

    # ---- le sol : couleur
    (snx, sny), A, B, C = masks(h, info)
    print('masques %dx%d' % (snx, sny))
    imgA, imgB, imgC = np_image('masque_A', A), np_image('masque_B', B), np_image('masque_C', C)
    plane = grid_mesh('Plan_sol', rect[0], rect[1], rect[2], 2, 2, np.zeros((2, 2), np.float32), rect, rect[3])
    plane.data.materials.append(ground_material(imgA, imgB, imgC, rect))
    sol = bpy.data.images.new('sol', snx, sny, alpha=False, float_buffer=True)
    t0 = __import__('time').time()
    bake(plane, sol, 'EMIT', 1 if fast else 4)
    print('sol cuit en %.0f s' % (__import__('time').time() - t0))
    a = to_np(sol)[..., :3]
    # Rapport photo / uni (x 0,5) : le jeu le pose sur ses couleurs peintes (game/world/terrain.gdshader)
    ratio = a / np.maximum(flat_colors(A, B, C), 1e-4)
    Image.fromarray((np.clip(ratio * 0.5, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGB').save(os.path.join(outdir, 'sol.png'))
    a = np.where(a <= 0.0031308, a * 12.92, 1.055 * np.power(np.clip(a, 0, None), 1 / 2.4) - 0.055)
    # Aperçu du sol cuit en couleurs (pour le juger à l'œil), à côté de la scène .blend
    Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGB').save(prefix + '_sol_couleur.png')
    plane.hide_render = True

    # ---- la lumière : terrain + arbres, soleil du jeu
    terr = grid_mesh('Terrain', info['x0'], info['y0'], info['res'], info['nx'], info['ny'], hs, rect)
    terr.data.materials.append(plain_material('Terrain', (0.8, 0.8, 0.8, 1)))
    trees_mesh(info)
    sun_d = bpy.data.lights.new('Soleil', 'SUN')
    sun_d.energy = 3.0
    sun_d.angle = math.radians(1.2)
    sun = bpy.data.objects.new('Soleil', sun_d)
    sun.rotation_mode = 'QUATERNION'
    sun.rotation_quaternion = Vector(commun.SUN_TO.tolist()).to_track_quat('Z', 'Y')
    sc.collection.objects.link(sun)
    lnx, lny = int(round(rect[2] / LUM_RES)), int(round(rect[3] / LUM_RES))
    t0 = __import__('time').time()
    shadow = bpy.data.images.new('soleil', lnx, lny, alpha=False, float_buffer=True)
    # Le ciel compte aussi comme une lumière dans la passe d'ombre : éteint pendant celle-ci
    world.node_tree.nodes['Background'].inputs['Strength'].default_value = 0.0
    bake(terr, shadow, "SHADOW", 4 if fast else 48)
    world.node_tree.nodes['Background'].inputs['Strength'].default_value = 1.0
    print('ombres cuites en %.0f s' % (__import__('time').time() - t0))
    t0 = __import__('time').time()
    sun.hide_render = True
    skyv = bpy.data.images.new('ciel', lnx, lny, alpha=False, float_buffer=True)
    sc.cycles.max_bounces = 0
    bake(terr, skyv, "DIFFUSE", 8 if fast else 128, pass_filter={"DIRECT"})
    print('ciel cuit en %.0f s' % (__import__('time').time() - t0))
    sun.hide_render = False
    s = to_np(shadow)[..., 0]
    k = to_np(skyv)[..., 0] / 0.8  # albédo du terrain (0,8)
    s = ndimage.gaussian_filter(s, 0.6)
    k = ndimage.gaussian_filter(k, 1.0)
    lum = np.stack([s, np.clip(k, 0, 1), np.zeros_like(s)], -1)
    Image.fromarray((np.clip(lum, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGB').save(os.path.join(outdir, 'lumiere.png'))
    meta = {'x0': rect[0], 'y0': rect[1], 'w': rect[2], 'h': rect[3],
            'style': 'vif' if info.get('dessin') else 'photo'}  # allure du trou (game/world/golf_world.gd, _set_style)
    with open(os.path.join(outdir, 'cuisson.json'), 'w') as f:
        json.dump(meta, f)
    blend = os.path.join(os.path.dirname(prefix), 'trou_%02d.blend' % n)
    bpy.ops.wm.save_as_mainfile(filepath=blend, compress=True)
    print('fini :', outdir, blend)


if __name__ == '__main__':
    main()
