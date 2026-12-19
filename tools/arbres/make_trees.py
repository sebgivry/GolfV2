# Arbres du jeu, tirés de vrais modèles 3D libres de droits (Poly Haven, CC0).
#
# Un modèle Poly Haven compte des millions de triangles : trop pour un téléphone. Ce script en tire,
# pour chaque arbre, une version allégée qui garde sa silhouette et son feuillage :
#  - le bois (tronc et grosses branches) réduit à environ un millier de triangles ;
#  - le feuillage remplacé par une centaine de « cartes » : les feuilles sont regroupées en
#    paquets voisins, et chaque paquet est photographié à plat, vu de face, dans un atlas
#    (couleur + transparence, et normales pour la lumière). C'est la technique des « nuages de
#    panneaux » des jeux mobiles : de près, on voit les vraies feuilles du modèle, aux bons endroits.
#  - l'image lointaine de l'arbre complet, vue de 8 côtés (pour les arbres au loin).
#
# Blender en module Python (bpy), rendu Cycles sur le processeur :
#   python make_trees.py <modèle.gltf> <nom> <dossier de sortie> [objet] [cartes]
# Sortie : <nom>.json (maillages), <nom>_feuilles.exr, <nom>_feuilles_n.exr, <nom>_loin.exr,
#          <nom>_loin_n.exr ; tools/arbres/assemble.py en fait les images du jeu.
import bpy, bmesh, sys, os, math, json
import numpy as np
from mathutils import Vector, Matrix

src, name, outdir = sys.argv[1], sys.argv[2], sys.argv[3]
only = sys.argv[4] if len(sys.argv) > 4 and sys.argv[4] != '-' else None
K = int(sys.argv[5]) if len(sys.argv) > 5 else 110
WOOD_TRIS = int(sys.argv[6]) if len(sys.argv) > 6 else 1400
ATLAS = 2048
LOIN = 512 # case d'une vue lointaine
VIEWS = 8
os.makedirs(outdir, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
if src.lower().endswith('.fbx'):
    # Modèles Quaternius (FBX) : les textures sont à part, une par matériau (<matériau>.png), dans
    # le dossier ARBRES_TEX ; feuillage en cartes à transparence
    bpy.ops.import_scene.fbx(filepath=src)
    texdir = os.environ['ARBRES_TEX']
    for m in bpy.data.materials:
        f = os.path.join(texdir, m.name + '.png')
        if not os.path.exists(f):
            continue
        m.use_nodes = True
        nt = m.node_tree; nt.nodes.clear()
        t = nt.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(f); t.image.name = 'diff_' + m.name
        b = nt.nodes.new('ShaderNodeBsdfPrincipled'); o = nt.nodes.new('ShaderNodeOutputMaterial')
        nt.links.new(t.outputs[0], b.inputs['Base Color']); nt.links.new(t.outputs[1], b.inputs['Alpha'])
        nt.links.new(b.outputs[0], o.inputs[0])
else:
    bpy.ops.import_scene.gltf(filepath=src, directory=os.path.dirname(src) + '/', files=[{'name': os.path.basename(src)}])
sc = bpy.context.scene
objs = [o for o in sc.objects if o.type == 'MESH']
if only:
    for o in objs:
        if only not in o.name:
            bpy.data.objects.remove(o)
    objs = [o for o in sc.objects if o.type == 'MESH']
assert len(objs) == 1, [o.name for o in objs]
src_obj = objs[0]
src_obj.data.transform(src_obj.matrix_world)
src_obj.matrix_world = Matrix.Identity(4)
if src.lower().endswith('.fbx'):
    # La plupart de ces FBX ont la hauteur vers -Y une fois importés : on remet l'arbre debout (Z)
    _c = np.array([v.co[:] for v in src_obj.data.vertices])
    _ext = _c.max(0) - _c.min(0)
    if _ext[1] > _ext[2] and abs(_c[:, 1].min()) > abs(_c[:, 1].max()):
        src_obj.data.transform(Matrix.Rotation(-math.pi / 2, 4, 'X'))
me = src_obj.data

LEAF_WORDS = ('leaves', 'twig', 'leaf')
leaf_mats = [i for i, m in enumerate(me.materials) if any(w in m.name.lower() for w in LEAF_WORDS)]
print('feuillage :', [me.materials[i].name for i in leaf_mats])

# --- Lecture du maillage (numpy) ---
nv = len(me.vertices)
co = np.empty(nv * 3, np.float32); me.vertices.foreach_get('co', co); co = co.reshape(-1, 3)
npoly = len(me.polygons)
ls = np.empty(npoly, np.int32); me.polygons.foreach_get('loop_start', ls)
lt = np.empty(npoly, np.int32); me.polygons.foreach_get('loop_total', lt)
mi = np.empty(npoly, np.int32); me.polygons.foreach_get('material_index', mi)
nl = len(me.loops)
lv = np.empty(nl, np.int32); me.loops.foreach_get('vertex_index', lv)
uv = np.empty(nl * 2, np.float32); me.uv_layers[0].data.foreach_get('uv', uv); uv = uv.reshape(-1, 2)

# Pied de l'arbre à l'origine (centre du tronc au sol)
zmin = co[:, 2].min()
low = co[co[:, 2] < zmin + 0.5]
foot = np.array([np.median(low[:, 0]), np.median(low[:, 1]), zmin], np.float32)
co = co - foot
src_obj.data.transform(Matrix.Translation(-Vector(foot.tolist())))
height = float(co[:, 2].max())
print('hauteur', height, 'pied', foot)

is_leaf = np.isin(mi, leaf_mats)
loop_poly = np.repeat(np.arange(npoly), lt)
leaf_polys = np.nonzero(is_leaf)[0]
leaf_loop_mask = is_leaf[loop_poly]

# Centre de chaque polygone de feuille
sums = np.zeros((npoly, 3), np.float64)
np.add.at(sums, loop_poly[leaf_loop_mask], co[lv[leaf_loop_mask]])
cent = (sums[leaf_polys] / lt[leaf_polys, None]).astype(np.float32)

# Couronne : boîte des feuilles
cmin, cmax = cent.min(0), cent.max(0)
crown_c = (cmin + cmax) / 2
crown_r = (cmax - cmin) / 2
print('couronne', crown_c, crown_r, 'feuilles', len(leaf_polys))

# --- Paquets de feuilles : k-moyennes sur les centres ---
rng = np.random.default_rng(3)
sample = cent[rng.choice(len(cent), min(len(cent), 120000), replace=False)]
centers = sample[rng.choice(len(sample), K, replace=False)]

def assign(pts, centers):
    out = np.empty(len(pts), np.int32)
    for i in range(0, len(pts), 200000):
        d = ((pts[i:i + 200000, None, :] - centers[None]) ** 2).sum(-1)
        out[i:i + 200000] = d.argmin(1)
    return out

for it in range(18):
    a = assign(sample, centers)
    for k in range(K):
        sel = sample[a == k]
        centers[k] = sel.mean(0) if len(sel) else sample[rng.integers(len(sample))]
lab = assign(cent, centers)
print('paquets ok')

# --- Une carte par paquet : plan principal (ACP), tourné vers l'extérieur de la couronne ---
poly_lab = np.full(npoly, -1, np.int32); poly_lab[leaf_polys] = lab
loop_lab = poly_lab[loop_poly]
cards = []
G = math.ceil(math.sqrt(K))
TILE = 1.0 / G
PAD = 0.04 * TILE
for k in range(K):
    lm = loop_lab == k
    if lm.sum() < 3:
        cards.append(None); continue
    pts = co[lv[lm]]
    c = pts.mean(0)
    w, v = np.linalg.eigh(np.cov((pts - c).T))
    e3 = v[:, 0]                       # normale : axe le plus mince
    out_dir = (c - crown_c) / np.maximum(crown_r, 0.1)
    if np.dot(e3, out_dir) < 0: e3 = -e3
    # La carte reste plutôt debout et tournée vers dehors : mélange avec la direction extérieure
    od = out_dir / (np.linalg.norm(out_dir) + 1e-6)
    e3 = e3 * 0.5 + od * 0.5
    e3 /= np.linalg.norm(e3)
    up = np.array([0, 0, 1.0])
    e1 = np.cross(up, e3);
    if np.linalg.norm(e1) < 1e-3: e1 = np.array([1.0, 0, 0])
    e1 /= np.linalg.norm(e1)
    e2 = np.cross(e3, e1)
    R = np.stack([e1, e2, e3])          # monde -> carte
    q = (pts - c) @ R.T
    lo = np.percentile(q[:, :2], 0.5, axis=0); hi = np.percentile(q[:, :2], 99.5, axis=0)
    size = hi - lo
    dmax = float(max(size)) + 1e-4
    s = (TILE - 2 * PAD) / dmax         # m -> unités de l'atlas
    gx, gy = k % G, k // G
    org = np.array([gx * TILE + PAD + ((TILE - 2 * PAD) - size[0] * s) / 2,
                    1.0 - (gy + 1) * TILE + PAD + ((TILE - 2 * PAD) - size[1] * s) / 2])
    cards.append(dict(k=k, c=c, R=R, lo=lo, hi=hi, s=s, org=org, depth=float(np.abs(q[:, 2]).max())))

# --- Maillage « atlas » : chaque feuille déplacée dans la case de sa carte ---
sel_loops = np.nonzero(leaf_loop_mask & (loop_lab >= 0))[0]
pos = co[lv[sel_loops]].astype(np.float64)
labs = loop_lab[sel_loops]
newpos = np.zeros_like(pos)
for cd in cards:
    if cd is None: continue
    m = labs == cd['k']
    q = (pos[m] - cd['c']) @ cd['R'].T
    newpos[m, 0] = cd['org'][0] + (q[:, 0] - cd['lo'][0]) * cd['s']
    newpos[m, 1] = cd['org'][1] + (q[:, 1] - cd['lo'][1]) * cd['s']
    newpos[m, 2] = q[:, 2] * cd['s']
# polygones des feuilles gardées, chacun avec ses propres sommets
keep_polys = leaf_polys[lab >= 0]
p_lt = lt[keep_polys]
p_ls = np.concatenate([[0], np.cumsum(p_lt)[:-1]]).astype(np.int32)
loop_src = np.concatenate([np.arange(ls[p], ls[p] + lt[p]) for p in keep_polys]) if len(keep_polys) < 50 else None
if loop_src is None:
    # version vectorisée de la même chose
    starts = np.repeat(ls[keep_polys], p_lt)
    offs = np.arange(p_lt.sum()) - np.repeat(p_ls, p_lt)
    loop_src = starts + offs
# position de chaque boucle gardée
inv = np.full(nl, -1, np.int64); inv[sel_loops] = np.arange(len(sel_loops))
verts = newpos[inv[loop_src]].astype(np.float32)
am = bpy.data.meshes.new('atlas')
am.vertices.add(len(verts)); am.vertices.foreach_set('co', verts.ravel())
am.loops.add(len(verts)); am.loops.foreach_set('vertex_index', np.arange(len(verts), dtype=np.int32))
am.polygons.add(len(keep_polys))
am.polygons.foreach_set('loop_start', p_ls); am.polygons.foreach_set('loop_total', p_lt.astype(np.int32))
am.polygons.foreach_set('material_index', np.zeros(len(keep_polys), np.int32))
uvl = am.uv_layers.new(name='UVMap'); uvl.data.foreach_set('uv', uv[loop_src].ravel())
am.update(calc_edges=True)
am.validate()
leaf_mat_src = me.materials[leaf_mats[0]]

def tex_of(mat):
    for n in mat.node_tree.nodes:
        if n.type == 'TEX_IMAGE' and n.image and 'diff' in n.image.name:
            return n.image
    return None

def emission_mat(name, image=None, normal=False, alpha=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    em = nt.nodes.new('ShaderNodeEmission')
    # Feuillage en cartes à transparence (Quaternius) : découpé par l'alpha de son image
    cut_img = alpha if alpha is not None else (image if image is not None and src.lower().endswith('.fbx') else None)
    if cut_img is not None:
        ta = nt.nodes.new('ShaderNodeTexImage'); ta.image = cut_img
        gt = nt.nodes.new('ShaderNodeMath'); gt.operation = 'GREATER_THAN'; gt.inputs[1].default_value = 0.5
        nt.links.new(ta.outputs[1], gt.inputs[0])
        tr = nt.nodes.new('ShaderNodeBsdfTransparent')
        mx = nt.nodes.new('ShaderNodeMixShader')
        nt.links.new(gt.outputs[0], mx.inputs[0]); nt.links.new(tr.outputs[0], mx.inputs[1]); nt.links.new(em.outputs[0], mx.inputs[2])
        nt.links.new(mx.outputs[0], out.inputs[0])
    else:
        nt.links.new(em.outputs[0], out.inputs[0])
    if normal:
        geo = nt.nodes.new('ShaderNodeNewGeometry')
        # normale tournée vers la caméra (feuilles à deux faces)
        mix = nt.nodes.new('ShaderNodeMix'); mix.data_type = 'VECTOR'
        neg = nt.nodes.new('ShaderNodeVectorMath'); neg.operation = 'SCALE'; neg.inputs[3].default_value = -1.0
        nt.links.new(geo.outputs['Normal'], neg.inputs[0])
        nt.links.new(geo.outputs['Backfacing'], mix.inputs[0])
        nt.links.new(geo.outputs['Normal'], mix.inputs[4])
        nt.links.new(neg.outputs[0], mix.inputs[5])
        nt.links.new(mix.outputs[1], em.inputs[0])
    elif image is not None:
        t = nt.nodes.new('ShaderNodeTexImage'); t.image = image
        nt.links.new(t.outputs[0], em.inputs[0])
    else:
        em.inputs[0].default_value = (0.3, 0.25, 0.2, 1)
    return m

leaf_img = tex_of(leaf_mat_src)
col_mat = emission_mat('col', leaf_img)
nrm_mat = emission_mat('nrm', normal=True, alpha=leaf_img if src.lower().endswith('.fbx') else None)
ao = bpy.data.objects.new('atlas', am)
sc.collection.objects.link(ao)
am.materials.append(col_mat)

# --- Rendu Cycles ---
sc.render.engine = 'CYCLES'
sc.cycles.device = 'CPU'
sc.cycles.samples = 24
sc.cycles.use_denoising = False
sc.cycles.max_bounces = 0
sc.render.film_transparent = True
sc.render.filter_size = 0.8
sc.render.image_settings.file_format = 'OPEN_EXR'
sc.render.image_settings.color_depth = '16'
sc.render.image_settings.color_mode = 'RGBA'
w = bpy.data.worlds.new('w'); sc.world = w
camd = bpy.data.cameras.new('cam'); camd.type = 'ORTHO'
cam = bpy.data.objects.new('cam', camd); sc.collection.objects.link(cam); sc.camera = cam

def render(path, res_x, res_y):
    sc.render.resolution_x = res_x; sc.render.resolution_y = res_y
    sc.render.resolution_percentage = 100
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)

src_obj.hide_render = True
camd.ortho_scale = 1.0
camd.clip_start = 0.01; camd.clip_end = 10.0
cam.location = (0.5, 0.5, 5.0); cam.rotation_euler = (0, 0, 0)
render(os.path.join(outdir, name + '_feuilles.exr'), ATLAS, ATLAS)
am.materials[0] = nrm_mat
render(os.path.join(outdir, name + '_feuilles_n.exr'), ATLAS, ATLAS)
ao.hide_render = True
print('atlas ok')

# --- Bois allégé ---
wood = src_obj.copy(); wood.data = src_obj.data.copy(); sc.collection.objects.link(wood)
# Bois gardé : le tronc et les maîtresses branches (matériau « trunk ») ; les rameaux fins
# disparaissent, on ne les verrait pas sous les cartes
trunk_mats = [i for i, m in enumerate(me.materials) if 'trunk' in m.name.lower()]
drop = set(leaf_mats) | (set(range(len(me.materials))) - set(trunk_mats) if trunk_mats else set())
bm = bmesh.new(); bm.from_mesh(wood.data)
bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in drop], context='FACES')
bm.to_mesh(wood.data); bm.free()
wood.data.update()
bpy.context.view_layer.objects.active = wood
for o in sc.objects: o.select_set(o == wood)
ntri = sum(len(p.vertices) - 2 for p in wood.data.polygons)
mod = wood.modifiers.new('dec', 'DECIMATE'); mod.ratio = min(1.0, WOOD_TRIS / max(ntri, 1))
bpy.ops.object.modifier_apply(modifier='dec')
wm_ = wood.data
bm = bmesh.new(); bm.from_mesh(wm_); bmesh.ops.triangulate(bm, faces=bm.faces); bm.to_mesh(wm_); bm.free()
uvw = wm_.uv_layers[0]
wood_v, wood_n, wood_uv = [], [], []
for p in wm_.polygons:
    for li in p.loop_indices:
        vi = wm_.loops[li].vertex_index
        wood_v.append(list(wm_.vertices[vi].co)); wood_n.append(list(p.normal if not p.use_smooth else wm_.vertices[vi].normal))
        wood_uv.append(list(uvw.data[li].uv))
print('bois', len(wood_v) // 3, 'triangles (de', ntri, ')')
wood.hide_render = True

# --- Cartes : quads dans l'espace de l'arbre ---
card_v, card_uv, card_n, card_c = [], [], [], []
for cd in cards:
    if cd is None: continue
    c, R, lo, hi, s, org = cd['c'], cd['R'], cd['lo'], cd['hi'], cd['s'], cd['org']
    e1, e2, e3 = R
    corners = [(lo[0], lo[1]), (hi[0], lo[1]), (hi[0], hi[1]), (lo[0], hi[1])]
    pts = [c + e1 * a + e2 * b for a, b in corners]
    uvs = [(org[0] + (a - lo[0]) * s, org[1] + (b - lo[1]) * s) for a, b in corners]
    # Direction depuis le centre de la couronne (lumière douce de la couronne) et profondeur
    d = (c - crown_c) / np.maximum(crown_r, 0.1)
    depth = float(np.clip(np.linalg.norm(d), 0, 1.2))
    for i in (0, 1, 2, 0, 2, 3):
        card_v.append(pts[i].tolist()); card_uv.append([uvs[i][0], 1.0 - uvs[i][1]])
        card_n.append(e3.tolist()); card_c.append([*(d / (np.linalg.norm(d) + 1e-6)).tolist(), depth])

# --- Images lointaines : l'arbre complet vu de 8 côtés ---
src_obj.hide_render = False
# matériaux d'origine -> émission couleur / normale
orig = list(me.materials)
cols = []
for m in orig:
    img = tex_of(m)
    cols.append(emission_mat('c_' + m.name, img))
fbx = src.lower().endswith('.fbx')
nrm_mats = [emission_mat('n_' + m.name, normal=True, alpha=tex_of(m) if (fbx and i in leaf_mats) else None)
            for i, m in enumerate(orig)]
mn = co.min(0); mx = co.max(0)
half = float(max(np.abs(mn[:2]).max(), np.abs(mx[:2]).max(), height / 2)) * 1.03
frame = 2 * half
camd.ortho_scale = frame
camd.clip_start = 0.1; camd.clip_end = 400
rows = []
for pass_n in (False, True):
    for i, m in enumerate(cols):
        me.materials[i] = nrm_mats[i] if pass_n else m
    for v in range(VIEWS):
        a = 2 * math.pi * v / VIEWS
        d = Vector((math.sin(a), -math.cos(a), 0))
        cam.location = Vector((0, 0, half)) + d * 150
        cam.rotation_euler = (math.pi / 2, 0, a)
        render(os.path.join(outdir, '%s_loin%s_%d.exr' % (name, '_n' if pass_n else '', v)), LOIN, LOIN)
print('loin ok')

json.dump(dict(name=name, height=height, crown_c=crown_c.tolist(), crown_r=crown_r.tolist(), frame=frame,
               views=VIEWS, wood=dict(v=wood_v, n=wood_n, uv=wood_uv),
               cards=dict(v=card_v, uv=card_uv, n=card_n, c=card_c),
               bark=(tex_of(orig[(trunk_mats or [i for i in range(len(orig)) if i not in leaf_mats])[0]]) or leaf_img).filepath),
          open(os.path.join(outdir, name + '.json'), 'w'))
print('FINI', name)
