# Golfeur « rond » (style dessin) : personnage original modelé par formules (champs de distance, unions douces),
# posé sur le squelette « mixamorig » et l'élan déjà cuits dans assets/golfeur/golfeur.glb (version MakeHuman).
#   blender --background --factory-startup --python build_rond.py -- source.glb sortie.blend sortie.glb sortie.json
# 1. proportions de dessin : jambes, dos et bras raccourcis, mains agrandies ; l'élan est recuit (pieds plantés,
#    poings joints sur la poignée) ; 2. formes ; 3. poids ; 4. ombrage doux par sommet ; 5. export.
import bpy, bmesh, sys, math, json
import numpy as np
import openvdb
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

SRC, OUT_BLEND, OUT_GLB, OUT_JSON = sys.argv[sys.argv.index('--') + 1:][:4]

K_LEG, K_SPINE, K_ARM, K_HAND = 0.75, 0.90, 0.74, 1.30
FIST_SEP = 0.108     # distance entre les deux poings sur la poignée
CLUB_L = 0.93
P = 'mixamorig:'

# Palette : une case par couleur (une seule surface, un seul appel de dessin). Même ordre que golfer_body.gd.
PAL = ['peau', 'polo', 'pantalon', 'creme', 'marine', 'cheveux', 'blanc', 'iris', 'noir', 'bouche', 'gant',
       'metal', 'semelle', 'casquette', 'visiere', 'levre']
COL = {'peau': '#f2b48c', 'polo': '#f0583a', 'pantalon': '#f3ead6', 'creme': '#fff6e3', 'marine': '#24406e',
       'cheveux': '#6b3a1e', 'blanc': '#ffffff', 'iris': '#2f8f83', 'noir': '#1d1a1f', 'bouche': '#7a2b2b',
       'gant': '#ffffff', 'metal': '#f2c14e', 'semelle': '#fbfbf7', 'casquette': '#fff6e3', 'visiere': '#24406e',
       'levre': '#d9805f'}

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.fps = 60
bpy.ops.import_scene.gltf(filepath=SRC)
T = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
for o in list(bpy.data.objects):
    if o != T: bpy.data.objects.remove(o)
act = T.animation_data.action
F1 = int(round(act.frame_range[1]))
upd = bpy.context.view_layer.update
BONES = [b.name for b in T.data.bones]
PARENT = {b.name: b.parent.name if b.parent else None for b in T.data.bones}
CHILD = {b.name: [c.name for c in b.children_recursive] for b in T.data.bones}
OLD_REST = {b.name: b.matrix_local.copy() for b in T.data.bones}
assert all(abs(v) < 1e-6 for v in T.location) and tuple(T.scale) == (1, 1, 1)

# ---------------------------------------------------------------- élan d'origine, image par image
old = []
for f in range(F1 + 1):
    sc.frame_set(f)
    old.append({n: T.pose.bones[n].matrix.copy() for n in BONES})
T.animation_data.action = None
bpy.data.actions.remove(act)

# ---------------------------------------------------------------- nouveau squelette au repos
def kof(n):
    s = n.replace(P, '')
    for side in ('Left', 'Right'): s = s.replace(side, '')
    if s in ('Leg', 'Foot'): return K_LEG
    if s in ('Spine1', 'Spine2', 'Neck', 'Spine'): return K_SPINE
    if s in ('ForeArm', 'Hand'): return K_ARM
    if s.startswith('Hand') and s != 'Hand': return K_HAND
    return 1.0


NEW = {}
ankle = OLD_REST[P + 'LeftFoot'].translation.z
for n in BONES:
    m = OLD_REST[n].copy(); p = PARENT[n]
    if p:
        m.translation = NEW[p].translation + (OLD_REST[n].translation - OLD_REST[p].translation) * kof(n)
    elif n == P + 'Hips':
        m.translation.z = m.translation.z - (1 - K_LEG) * (OLD_REST[P + 'LeftUpLeg'].translation.z - ankle)
    NEW[n] = m
bpy.context.view_layer.objects.active = T; T.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
for eb in T.data.edit_bones: eb.use_connect = False
for n in BONES:
    eb = T.data.edit_bones[n]
    L = eb.length * (kof(n) if 'Hand' in n else 1.0)
    eb.matrix = NEW[n]; eb.length = max(L, 0.01)
bpy.ops.object.mode_set(mode='OBJECT')
REST = {b.name: b.matrix_local.copy() for b in T.data.bones}
J = {n.replace(P, ''): REST[n].translation.copy() for n in BONES}

# ---------------------------------------------------------------- élan recuit
def fk(src, hips_pos):
    W = {}
    for n in BONES:
        if n == 'Club': continue
        p = PARENT[n]
        pos = W[p] @ (REST[p].inverted() @ REST[n]).translation if p else hips_pos
        W[n] = Matrix.Translation(pos) @ src[n].to_3x3().normalized().to_4x4()
    return W


def two_bone(W, up, lo, ha, target):
    up, lo, ha = P + up, P + lo, P + ha
    A, B, C = W[up].translation.copy(), W[lo].translation.copy(), W[ha].translation.copy()
    a, b = (B - A).length, (C - B).length
    t = target - A
    d = min(t.length, (a + b) * 0.9985); tn = t.normalized()
    pole = (B - A) - tn * (B - A).dot(tn)
    pole = pole.normalized() if pole.length > 1e-6 else Vector((0, 0, -1))
    ca = max(-1, min(1, (a * a + d * d - b * b) / (2 * a * d)))
    B2 = A + tn * a * ca + pole * a * math.sqrt(max(0, 1 - ca * ca)); C2 = A + tn * d
    r1 = (B - A).rotation_difference(B2 - A).to_matrix()
    r2 = (C - B).rotation_difference(C2 - B2).to_matrix()
    W[up] = Matrix.Translation(A) @ (r1 @ W[up].to_3x3()).to_4x4()
    W[lo] = Matrix.Translation(B2) @ (r2 @ W[lo].to_3x3()).to_4x4()
    for n in [ha] + CHILD[ha]: W[n] = Matrix.Translation(C2 - C) @ W[n]


def palm(W, s):
    return W[P + s + 'Hand'].translation * 0.35 + W[P + s + 'HandMiddle1'].translation * 0.65


base = old[0][P + 'Hips'].translation.copy()
ank0 = (old[0][P + 'LeftFoot'].translation.z + old[0][P + 'RightFoot'].translation.z) / 2
def scaled(v):  # même trajectoire, à l'échelle des jambes, les chevilles restent à leur hauteur
    return Vector((base.x + (v.x - base.x) * K_LEG, base.y + (v.y - base.y) * K_LEG, ank0 + (v.z - ank0) * K_LEG))


W0 = fk(old[0], scaled(old[0][P + 'Hips'].translation))
foot_off = {s: W0[P + s + 'Foot'].translation - scaled(old[0][P + s + 'Foot'].translation) for s in ('Left', 'Right')}
for s in foot_off: foot_off[s].z = 0
info = json.load(open(SRC.rsplit('.', 1)[0] + '_elan.json'))
new_act = bpy.data.actions.new('Elan'); T.animation_data.action = new_act
for pb in T.pose.bones: pb.rotation_mode = 'QUATERNION'
i_imp = round(info['impact'] * 60)
prevq = {}
for f, src in enumerate(old):
    W = fk(src, scaled(src[P + 'Hips'].translation))
    for s in ('Left', 'Right'):
        o = src[P + s + 'Foot'].translation
        tg = scaled(o) + foot_off[s]; tg.z = o.z   # hauteur réelle du pied (talon levé au finish)
        two_bone(W, s + 'UpLeg', s + 'Leg', s + 'Foot', tg)
    d = src['Club'].to_3x3().normalized().col[1]
    for _ in range(3):
        pl, pr = palm(W, 'Left'), palm(W, 'Right'); c = (pl + pr) / 2
        # le long du manche, chaque poing à sa place ; en travers, on garde au plus 3 cm d'écart
        for s, q0, al in (('Left', pl, -FIST_SEP / 2), ('Right', pr, FIST_SEP / 2)):
            perp = (q0 - c) - d * (q0 - c).dot(d)
            if perp.length > 0.03: perp = perp.normalized() * 0.03
            two_bone(W, s + 'Arm', s + 'ForeArm', s + 'Hand', W[P + s + 'Hand'].translation + c + d * al + perp - q0)
    c = (palm(W, 'Left') + palm(W, 'Right')) / 2
    top = c - d * (FIST_SEP / 2 + 0.05)
    W['Club'] = Matrix.Translation(top) @ src['Club'].to_3x3().normalized().to_4x4()
    if f == 0: head0 = top + d * CLUB_L
    if f == i_imp: gi, si, hi = top.copy(), d.copy(), top + d * CLUB_L
    for n in BONES:
        p = PARENT[n]
        rest = W[p] @ (REST[p].inverted() @ REST[n]) if p else REST[n]
        mb = rest.inverted() @ W[n]
        pb = T.pose.bones[n]
        q = mb.to_quaternion()
        if n in prevq and q.dot(prevq[n]) < 0: q.negate()
        prevq[n] = q.copy(); pb.rotation_quaternion = q
        pb.keyframe_insert('rotation_quaternion', frame=f)
        if not p:
            pb.location = mb.translation; pb.keyframe_insert('location', frame=f)
sc.frame_start, sc.frame_end = 0, F1
info.update(grip_impact=list(gi), shaft_impact=list(si), ball=list(hi), head_address=list(head0), club_len=CLUB_L)
json.dump(info, open(OUT_JSON, 'w'), indent=1)
print('tête du bâton : adresse z %.3f, impact z %.3f ; poignée z %.3f' % (head0.z, hi.z, gi.z))

# ---------------------------------------------------------------- champs de distance
class Grid:
    def __init__(s, lo, hi, h):
        s.lo, s.h = np.array(lo, float), h
        n = np.ceil((np.array(hi, float) - s.lo) / h).astype(int) + 1
        ax = [(s.lo[i] + h * np.arange(n[i])).astype(np.float32) for i in range(3)]
        s.X, s.Y, s.Z = np.meshgrid(*ax, indexing='ij')


def ell(g, c, r):
    x, y, z = g.X - c[0], g.Y - c[1], g.Z - c[2]
    k0 = np.sqrt((x / r[0])**2 + (y / r[1])**2 + (z / r[2])**2) + 1e-6
    k1 = np.sqrt((x / r[0]**2)**2 + (y / r[1]**2)**2 + (z / r[2]**2)**2) + 1e-6
    return k0 * (k0 - 1) / k1


def cone(g, a, b, ra, rb):
    a, b = np.array(a, float), np.array(b, float); d = b - a
    t = np.clip(((g.X - a[0]) * d[0] + (g.Y - a[1]) * d[1] + (g.Z - a[2]) * d[2]) / max(d @ d, 1e-9), 0, 1)
    return np.sqrt((g.X - a[0] - t * d[0])**2 + (g.Y - a[1] - t * d[1])**2 + (g.Z - a[2] - t * d[2])**2) - (ra + (rb - ra) * t)


def torus(g, c, n, R, r, ry=1.0):
    n = np.array(n, float); n /= np.linalg.norm(n)
    x, y, z = g.X - c[0], (g.Y - c[1]) / ry, g.Z - c[2]
    h = x * n[0] + y * n[1] + z * n[2]
    q = np.sqrt(np.maximum(x * x + y * y + z * z - h * h, 0)) - R
    return np.sqrt(q * q + h * h) - r


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)


def smax(a, b, k): return -smin(-a, -b, k)


def box(g, c, half, r):
    q = [np.abs(v - c[i]) - (half[i] - r) for i, v in enumerate((g.X, g.Y, g.Z))]
    out = np.sqrt(sum(np.maximum(v, 0)**2 for v in q))
    return out + np.minimum(np.maximum(np.maximum(q[0], q[1]), q[2]), 0) - r


PARTS = []  # (nom, couleur, sommets, faces, os permis, puissance)


def mesh(g, sdf, name, col, tris, bones, power=5.0):
    grid = openvdb.FloatGrid(background=1.0)
    grid.copyFromArray(np.clip(sdf, -3 * g.h, 3 * g.h).astype(np.float32))
    pts, tri, quads = grid.convertToPolygons(isovalue=0.0, adaptivity=0.0)
    me = bpy.data.meshes.new(name)
    me.from_pydata((pts * g.h + g.lo).tolist(), [], [list(map(int, q)) for q in quads] + [list(map(int, t)) for t in tri])
    bm = bmesh.new(); bm.from_mesh(me)
    for _ in range(3): bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me); sc.collection.objects.link(ob)
    n = sum(len(p.vertices) - 2 for p in me.polygons)
    if n > tris:
        m = ob.modifiers.new('d', 'DECIMATE'); m.ratio = tris / n; m.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = ob
        for o in bpy.context.view_layer.objects: o.select_set(o == ob)
        bpy.ops.object.modifier_apply(modifier='d')
    print('%-14s %6d -> %5d triangles' % (name, n, sum(len(p.vertices) - 2 for p in ob.data.polygons)))
    PARTS.append((ob, col, bones, power))


SIDES = (('Left', 1), ('Right', -1))
SP = ['Hips', 'Spine', 'Spine1', 'Spine2', 'LeftShoulder', 'RightShoulder', 'LeftArm', 'RightArm', 'LeftUpLeg', 'RightUpLeg']
hip, s0, s1, s2 = J['Hips'], J['Spine'], J['Spine1'], J['Spine2']
yb = 0.012
z_belt = hip.z + 0.052

# ---- polo (rentré dans le pantalon)
g = Grid((-.42, -.24, hip.z - .05), (.42, .26, s2.z + .22), .0075)
zc = (s1.z + s2.z) / 2 + .025
def torso(g):
    a = ell(g, (0, yb + .004, zc), (.186, .132, .165))
    b = ell(g, (0, yb - .016, s0.z + .035), (.172, .148, .150))
    return smin(a, b, .09)
def polo(g):
    d = torso(g)
    d = smin(d, cone(g, (-.10, yb + .030, J['LeftArm'].z - .040), (.10, yb + .030, J['LeftArm'].z - .040), .078, .078), .06)   # épaules et nuque
    for s, k in SIDES:
        A, B = J[s + 'Arm'], J[s + 'ForeArm']
        e = A.lerp(B, .62)
        sl = cone(g, (A.x - k * .07, A.y - .022, A.z - .035), e, .083, .074)
        sl = smax(sl, k * (g.X - e.x), .018)       # bas de manche coupé net, arrondi
        d = smin(d, sl, .07)
    return d
d = polo(g)
mesh(g, d, 'Polo', 'polo', 2600, SP)
# bande de couleur sur la poitrine et bords de manches
band = smax(d - .0035, np.abs(g.Z - (zc - .045)) - .024, .004)
band = np.maximum(band, np.abs(g.X) - .30)
band = smax(band, -(d + .012), .003)
mesh(g, band, 'Bande', 'creme', 900, SP, 'polo')
for s, k in SIDES:
    e = J[s + 'Arm'].lerp(J[s + 'ForeArm'], .62)
    gg = Grid((e.x - .05, e.y - .12, e.z - .12), (e.x + .05, e.y + .12, e.z + .12), .005)
    mesh(gg, torus(gg, (e.x - k * .008, e.y - .002, e.z - .001), (1, 0, 0), .0665, .0155), 'Manche' + s, 'creme', 420, SP, 'polo')
# col et patte de boutonnage
nk = J['Neck']
gg = Grid((-.13, -.16, nk.z - .10), (.13, .16, nk.z + .06), .005)
col = torus(gg, (0, yb + .012, nk.z - .012), (0, -.42, 1), .079, .019, .95)
col = smin(col, torus(gg, (0, yb + .008, nk.z - .027), (0, -.45, 1), .090, .013, .95), .02)
col = smax(col, -(cone(gg, (0, -.11, nk.z - .09), (0, -.13, nk.z + .03), .006, .030)), .012)
mesh(gg, col, 'Col', 'creme', 900, ['Spine2', 'Neck'])

# ---- pantalon et ceinture
g = Grid((-.28, -.24, J['LeftFoot'].z - .03), (.28, .24, z_belt + .06), .0075)
d = ell(g, (0, yb - .010, hip.z - .015), (.172, .150, .130))
for s, k in SIDES:
    A, K_, F = J[s + 'UpLeg'], J[s + 'Leg'], J[s + 'Foot']
    leg = smin(cone(g, (A.x - k * .012, A.y, A.z - .03), K_, .100, .082), cone(g, K_, (F.x, F.y - .004, F.z + .045), .082, .080), .03)
    leg = smax(leg, F.z + .035 - g.Z, .014)
    d = smin(d, leg, .035)
d = smax(d, g.Z - z_belt, .016)
LEG = ['Hips', 'Spine', 'LeftUpLeg', 'LeftLeg', 'LeftFoot', 'RightUpLeg', 'RightLeg', 'RightFoot']
mesh(g, d, 'Pantalon', 'pantalon', 4400, LEG)
for s, k in SIDES:
    F = J[s + 'Foot']
    gg = Grid((F.x - .12, F.y - .12, F.z), (F.x + .12, F.y + .12, F.z + .09), .005)
    mesh(gg, smin(torus(gg, (F.x, F.y - .004, F.z + .046), (0, 0, 1), .077, .0115), torus(gg, (F.x, F.y - .004, F.z + .058), (0, 0, 1), .0765, .0105), .012),
         'Revers' + s, 'pantalon', 560, [s + 'Leg', s + 'Foot'])
gg = Grid((-.24, -.22, z_belt - .05), (.24, .24, z_belt + .04), .0055)
pz = ell(gg, (0, yb - .010, hip.z - .015), (.172, .150, .130))
bel = smax(np.sqrt((gg.X / .166)**2 + ((gg.Y - yb + .012) / .147)**2) * .156 - .156, np.abs(gg.Z - z_belt + .006) - .019, .010)
mesh(gg, bel, 'Ceinture', 'marine', 700, ['Hips', 'Spine'])
gg = Grid((-.05, -.19, z_belt - .05), (.05, -.10, z_belt + .04), .003)
mesh(gg, smax(box(gg, (0, yb - .160, z_belt - .006), (.030, .009, .023), .008), -box(gg, (0, yb - .170, z_belt - .006), (.018, .008, .011), .004), .003),
     'Boucle', 'metal', 260, ['Hips', 'Spine'])

# ---- souliers : bout rond, semelle blanche
zg = J['LeftFoot'].z - .112
for s, k in SIDES:
    F = J[s + 'Foot']; x = F.x + k * .006
    gg = Grid((x - .13, F.y - .27, zg - .01), (x + .13, F.y + .13, F.z + .07), .006)
    def shoe(gr):
        a = ell(gr, (x + k * .004, F.y - .135, zg + .040), (.077, .100, .066))
        b = ell(gr, (x, F.y + .010, zg + .050), (.062, .076, .072))
        c = cone(gr, (x, F.y - .060, zg + .070), (x, F.y + .002, F.z + .012), .050, .054)
        return smin(smin(a, b, .07), c, .04)
    up = shoe(gg)
    mesh(gg, smax(up, zg + .018 - gg.Z, .006), 'Soulier' + s, 'marine', 700, [s + 'Foot', s + 'ToeBase'], 6)
    so = smax(smax(up - .007, zg - gg.Z, .008), gg.Z - zg - .030, .008)
    mesh(gg, so, 'Semelle' + s, 'semelle', 600, [s + 'Foot', s + 'ToeBase'], 6)
    # lacets
    lac = None
    for i in range(3):
        yy = F.y - .050 - i * .030
        la = smax(up - .0065, np.sqrt((gg.Y - yy)**2 + (gg.Z - zg - .1)**2 * .0) - .0075, .005)
        la = smax(smax(la, np.abs(gg.X - x) - .030, .008), zg + .07 - gg.Z, .006)
        lac = la if lac is None else np.minimum(lac, la)
    mesh(gg, lac, 'Lacets' + s, 'semelle', 260, [s + 'Foot', s + 'ToeBase'], 6)

# ---- bras et mains (gant blanc à gauche seulement, comme au golf)
for s, k in SIDES:
    A, E, H = J[s + 'Arm'], J[s + 'ForeArm'], J[s + 'Hand']
    lo = (min(A.x, H.x + k * .03) - .03, A.y - .1, A.z - .1); hi_ = (max(A.x, H.x + k * .03) + .03, A.y + .1, A.z + .1)
    gg = Grid(lo, hi_, .006)
    arm = smin(cone(gg, A.lerp(E, .48), E, .049, .046), cone(gg, E, H, .046, .037), .03)
    arm = smin(arm, ell(gg, E.lerp(H, .32), (.075, .049, .047)), .03)
    if s == 'Left': mesh(gg, arm, 'Bras' + s, 'peau', 1100, [s + 'Arm', s + 'ForeArm', s + 'Hand'], 'bras')
    M, I, Pk = J[s + 'HandMiddle1'], J[s + 'HandIndex1'], J[s + 'HandPinky1']
    far = A.lerp(E, .40).x if s == 'Right' else H.x - .05
    gg = Grid((min(H.x - .05, M.x - .2), H.y - .13, H.z - .11), (max(far, M.x + .2), H.y + .11, H.z + .08), .004 if s == 'Left' else .0045)
    cen = (H + M) / 2
    h_ = ell(gg, (cen.x - k * .004, cen.y + .004, cen.z - .004), (.076, .060, .036))
    h_ = smin(h_, cone(gg, H, M, .036, .030), .03)
    bn = [s + 'Hand']
    for fi, r in (('Index', .0185), ('Middle', .019), ('Ring', .0180), ('Pinky', .0165)):
        p1, p2, p3 = (J['%sHand%s%d' % (s, fi, i)] for i in (1, 2, 3))
        tip = p3 + (p3 - p2) * .75
        fg = smin(cone(gg, p1 + (H - p1) * .25, p2, r * 1.05, r), cone(gg, p2, tip, r, r * .92), .006)
        h_ = smin(h_, fg, .007)
        bn += ['%sHand%s%d' % (s, fi, i) for i in (1, 2, 3)]
    t1, t2, t3 = (J['%sHandThumb%d' % (s, i)] for i in (1, 2, 3))
    th = smin(cone(gg, t1, t2, .027, .022), cone(gg, t2, t3 + (t3 - t2) * .5, .022, .020), .008)
    h_ = smin(h_, th, .014)
    bn += ['%sHandThumb%d' % (s, i) for i in (1, 2, 3)]
    if s == 'Left': mesh(gg, h_, 'MainLeft', 'gant', 2400, bn, 8)
    else:   # bras et main droits d'un seul tenant (peau sans couture au poignet)
        arm = smin(cone(gg, A.lerp(E, .48), E, .049, .046), cone(gg, E, H, .046, .037), .03)
        arm = smin(arm, ell(gg, E.lerp(H, .32), (.075, .049, .047)), .03)
        mesh(gg, smin(h_, arm, .02), 'BrasMainRight', 'peau', 3600, bn + ['RightForeArm', 'RightArm'], 'bras')
    if s == 'Left':
        gg = Grid((H.x - .06, H.y - .08, H.z - .08), (H.x + .05, H.y + .08, H.z + .08), .004)
        mesh(gg, smax(torus(gg, (H.x - .006, H.y, H.z), (1, 0, 0), .036, .0125), np.abs(gg.X - H.x + .006) - .012, .005), 'Poignet', 'marine', 360, ['LeftHand', 'LeftForeArm'], 6)

# ---- tête
HD = ['Head']
hb = J['Head']
C = Vector((0, hb.y - .030, hb.z + .185))
def head(g):
    a = ell(g, (0, C.y + .010, C.z + .035), (.196, .192, .195))
    b = ell(g, (0, C.y - .012, C.z - .085), (.176, .166, .130))
    return smin(a, b, .10)
G_ = Grid((-.30, C.y - .36, C.z - .27), (.30, C.y + .28, C.z + .30), .006)
H_ = head(G_)
gg = G_
d = H_
for k in (1, -1):
    ear = ell(gg, (k * .197, C.y + .014, C.z - .035), (.028, .042, .052))
    ear = smax(ear, -ell(gg, (k * .222, C.y + .004, C.z - .035), (.022, .024, .032)), .012)
    d = smin(d, ear, .018)
d = smin(d, ell(gg, (0, C.y - .205, C.z - .048), (.043, .042, .037)), .020)        # nez
mesh(gg, d, 'Tete', 'peau', 4200, HD)
g = Grid((-.1, hb.y - .12, nk.z - .08), (.1, hb.y + .12, hb.z + .08), .006)
mesh(g, cone(g, (0, nk.y - .022, nk.z - .06), (0, hb.y, hb.z + .05), .066, .066), 'Cou', 'peau', 300, ['Spine2', 'Neck', 'Head'])


def front(x, z, off=0.0):  # y de la surface du visage
    f = lambda y: float(head(Pt(x, y, z)).ravel()[0]) - off
    lo, hi = C.y - .32, C.y
    for _ in range(40):
        m = (lo + hi) / 2
        if f(m) > 0: lo = m
        else: hi = m
    return lo
class Pt:
    def __init__(s, x, y, z): s.X, s.Y, s.Z = (np.array([v], float) for v in (x, y, z))


def chain(g, pts, rad):
    out = None
    for a, b, ra, rb in zip(pts[:-1], pts[1:], rad[:-1], rad[1:]):
        c = cone(g, a, b, ra, rb); out = c if out is None else np.minimum(out, c)
    return out


for k in (1, -1):
    ex, ez = k * .071, C.z + .012
    ey = front(ex, ez)
    E = (ex, ey + .012, ez)
    gg = Grid((ex - .065, ey - .05, ez - .08), (ex + .065, ey + .07, ez + .08), .003)
    eye = ell(gg, E, (.043, .024, .058))
    mesh(gg, eye, 'Oeil%+d' % k, 'blanc', 360, HD)
    px = ex - k * .004
    rr = lambda cx, cz, a, b: (np.sqrt(((gg.X - cx) / a)**2 + ((gg.Z - cz) / b)**2) - 1) * min(a, b)
    fr = gg.Y - ey - .004
    mesh(gg, np.maximum(smax(eye - .0016, rr(px, ez - .002, .0255, .038), .002), fr), 'Iris%+d' % k, 'iris', 200, HD)
    mesh(gg, np.maximum(smax(eye - .0030, rr(px, ez - .002, .0155, .026), .002), fr), 'Pupille%+d' % k, 'noir', 160, HD)
    mesh(gg, np.maximum(smax(eye - .0045, rr(px + .008, ez + .015, .0075, .0095), .002), fr), 'Reflet%+d' % k, 'blanc', 80, HD)
    # paupière du haut : trait doux qui cerne l'œil
    lid = smax(eye - .004, -(eye - .0005), .002)
    lid = smax(np.maximum(lid, fr - .004), ez + .034 - gg.Z - (gg.X - ex) * k * .12, .003)
    mesh(gg, lid, 'Paupiere%+d' % k, 'cheveux', 260, HD)
    # sourcil
    pts, rad = [], []
    for i in range(9):
        u = i / 8; x = k * (.028 + .088 * u); z = C.z + .090 + .020 * math.sin(math.pi * (u * .75 + .20)) - .010 * u
        pts.append((x, front(x, z) - .004, z)); rad.append(.0135 * (1 - .55 * u * u))
    gg = Grid((min(p[0] for p in pts) - .03, min(p[1] for p in pts) - .03, C.z + .06), (max(p[0] for p in pts) + .03, max(p[1] for p in pts) + .03, C.z + .14), .003)
    mesh(gg, chain(gg, pts, rad), 'Sourcil%+d' % k, 'cheveux', 300, HD)
# sourire
pts, rad = [], []
for i in range(15):
    u = i / 14 * 2 - 1; x = .064 * u + .004; z = C.z - .132 + .026 * u * u + .004 * u
    pts.append((x, front(x, z) + .001, z)); rad.append(.0062 * (1 - .35 * abs(u)**3))
gg = Grid((-.10, min(p[1] for p in pts) - .02, C.z - .16), (.10, max(p[1] for p in pts) + .03, C.z - .08), .0028)
mesh(gg, chain(gg, pts, rad), 'Bouche', 'bouche', 300, HD)

# ---- cheveux : calotte derrière, mèches rondes sur la nuque, favoris et toupet
gg = G_
hair = smax(H_ - .018, -(gg.Y - C.y - .030 + .115 * np.clip((gg.Z - C.z + .010) / .06, 0, 1)), .02)
hair = smax(hair, C.z - .105 - gg.Z, .03)
for x, z, r in ((-.115, -.105, .042), (-.062, -.128, .045), (0, -.138, .047), (.062, -.128, .045), (.115, -.105, .042)):
    yy = C.y + .010 + .165 * math.sqrt(max(0, 1 - (x / .19)**2))
    hair = smin(hair, ell(gg, (x, yy - .010, C.z + z + .018), (r * .80, .036, r * 1.15)), .014)
for k in (1, -1):
    hair = smin(hair, cone(gg, (k * .184, C.y - .045, C.z + .09), (k * .186, C.y - .046, C.z - .040), .034, .015), .015)
    hair = smax(hair, -(ell(gg, (k * .205, C.y + .012, C.z - .037), (.040, .050, .060))), .008)
mesh(gg, hair, 'Cheveux', 'cheveux', 2400, HD)
tf = None
for x, z, dx in ((-.085, .120, -.030), (-.035, .126, -.034), (.018, .128, -.030), (.070, .124, -.024)):
    a = (x, front(x, C.z + z) + .004, C.z + z + .02); b = (x + dx, front(x + dx, C.z + z - .030) - .006, C.z + z - .028)
    c = cone(gg, a, b, .028, .011); tf = c if tf is None else smin(tf, c, .010)
mesh(gg, tf, 'Toupet', 'cheveux', 600, HD)

# ---- casquette : calotte bombée, bandeau, visière courbe, bouton
plane = gg.Z - (C.z + .128) - (-(gg.Y - C.y)) * .10        # bord un peu relevé devant
dome = smin(H_ - .017, ell(gg, (0, C.y + .012, C.z + .105), (.190, .190, .168)), .05)
cap = smax(dome, -plane, .010)
# coutures des six panneaux
ang = np.arctan2(gg.Y - C.y - .01, gg.X); rad_ = np.sqrt(gg.X**2 + (gg.Y - C.y - .01)**2)
seam = np.abs(np.sin(ang * 3)) * rad_ / 3
cap = cap + .0045 * np.exp(-(seam / .0045)**2) * np.clip(rad_ / .03, 0, 1)
mesh(gg, cap, 'Casquette', 'casquette', 2600, HD)
bd = smax(smax(dome - .004, np.abs(plane - .010) - .013, .005), -(dome + .01), .004)
mesh(gg, bd, 'Bandeau', 'visiere', 900, HD)
gv = Grid((-.24, C.y - .40, C.z + .03), (.24, C.y - .02, C.z + .22), .005)
zz = gv.Z - (C.z + .150) + 1.15 * gv.X**2 - (-(gv.Y - C.y + .17)) * (-.16)
out = (np.sqrt((gv.X / .168)**2 + ((gv.Y - C.y + .165) / .165)**2) - 1) * .165
vis = smax(out, np.abs(zz) - .0085, .012)
mesh(gv, vis, 'Visiere', 'visiere', 900, HD)
gb = Grid((-.04, C.y - .03, C.z + .24), (.04, C.y + .05, C.z + .32), .004)
zt = next(z for z in np.arange(C.z + .32, C.z + .2, -.001) if float(ell(Pt(0, C.y + .012, z), (0, C.y + .012, C.z + .105), (.190, .190, .168))[0]) < .002)
mesh(gb, ell(gb, (0, C.y + .012, zt), (.021, .021, .011)), 'Bouton', 'visiere', 200, HD)
# écusson original : un fanion de vert
yy = C.y - .187
gb = Grid((-.07, C.y - .25, C.z + .15), (.07, C.y - .08, C.z + .28), .0025)
dm = smin(head(gb) - .017, ell(gb, (0, C.y + .012, C.z + .105), (.190, .190, .168)), .05)
disc = lambda r: np.sqrt(gb.X**2 + (gb.Z - C.z - .208)**2) - r
fx, fz = gb.X + .014, gb.Z - C.z - .206
pole = np.maximum(np.abs(fx) - .0038, np.abs(fz) - .036)
flag = np.maximum(np.maximum(-fx, np.abs(fz - .016) - .020 * (1 - fx / .050)), fx - .050)
for m_, n_, c_ in ((pole, 'Mat', 'marine'), (flag, 'Fanion', 'polo')):
    mesh(gb, np.maximum(smax(dm - .005, m_, .002), -(dm + .006)), n_, c_, 200, HD)

# ---------------------------------------------------------------- poids
RADIUS = {'Hips': .15, 'Spine': .17, 'Spine1': .17, 'Spine2': .18, 'LeftShoulder': .10, 'RightShoulder': .10,
          'LeftArm': .062, 'RightArm': .062, 'LeftUpLeg': .10, 'RightUpLeg': .10, 'LeftLeg': .08, 'RightLeg': .08}
def seg(n):
    a = np.array(J[n]); s = n.replace('Left', '').replace('Right', '')
    side = n[:len(n) - len(s)]
    nxt = {'Hips': 'Spine', 'Spine': 'Spine1', 'Spine1': 'Spine2', 'Spine2': 'Neck', 'Shoulder': side + 'Arm', 'Arm': side + 'ForeArm',
           'ForeArm': side + 'Hand', 'Hand': side + 'HandMiddle1', 'UpLeg': side + 'Leg', 'Leg': side + 'Foot', 'Foot': side + 'ToeBase', 'Neck': 'Head'}.get(s)
    if s.startswith('Hand') and s != 'Hand' and s[-1] in '12': nxt = n[:-1] + str(int(s[-1]) + 1)
    if nxt: return a, np.array(J[nxt])
    if s == 'ToeBase': return a, a + np.array((0, -.13, 0))
    if s == 'Head': return a, a + np.array((0, 0, .3))
    q = np.array(J[n[:-1] + '2']); return a, a + (a - q)


def sstep(x): x = np.clip(x, 0, 1); return x * x * (3 - 2 * x)


def weights(co, bones, p):
    # Bras et manches : toute une tranche du membre suit les mêmes os (aucune dent au pli du coude)
    if p == 'bras':
        s = 'Left' if bones[0].startswith('Left') else 'Right'; k = 1 if s == 'Left' else -1
        fingers = [b for b in bones if 'Hand' in b]
        W = np.zeros((len(co), len(bones))); ix = {b: i for i, b in enumerate(bones)}
        fw = weights(co, fingers, 8)
        x = co[:, 0] * k
        e = sstep((x - J[s + 'ForeArm'].x * k + .045) / .09); h = sstep((x - J[s + 'Hand'].x * k + .05) / .06)
        W[:, ix[s + 'Arm']] = 1 - e; W[:, ix[s + 'ForeArm']] = e * (1 - h)
        for j, b in enumerate(fingers): W[:, ix[b]] += e * h * fw[:, j]
        return W
    if p == 'polo':
        core = ['Hips', 'Spine', 'Spine1', 'Spine2']
        cw = weights(co, core, 5)
        W = np.zeros((len(co), len(bones))); ix = {b: i for i, b in enumerate(bones)}
        a = np.zeros(len(co)); sh = np.zeros(len(co))
        for s, k in SIDES:
            x = co[:, 0] * k; ax = J[s + 'Arm'].x * k
            hz = np.maximum(sstep((co[:, 2] - J[s + 'Arm'].z + .20) / .12), sstep((x - .19) / .05) * sstep((co[:, 2] - J[s + 'Arm'].z + .155) / .03))    # le haut du buste, et toute la manche
            a1 = sstep((x - ax + .075) / .13) * hz
            s1 = sstep((x - .03) / .14) * hz * (1 - a1) * .8
            W[:, ix[s + 'Arm']] = a1; W[:, ix[s + 'Shoulder']] = s1; a += a1; sh += s1
        for j, b in enumerate(core): W[:, ix[b]] = cw[:, j] * (1 - a - sh)
        k4 = np.sort(W, axis=1)[:, -4][:, None]
        W = np.where(W >= k4, W, 0)
        return W / W.sum(1, keepdims=True)
    if len(bones) == 1: return np.ones((len(co), 1))
    W = []
    for n in bones:
        a, b = seg(n); d = b - a
        t = np.clip((co - a) @ d / (d @ d), 0, 1)
        dist = np.linalg.norm(co - a - t[:, None] * d, axis=1)
        w = (RADIUS.get(n, .05) / np.maximum(dist, .004))**p
        if n.endswith(('UpLeg', 'Arm', 'Shoulder')) and 'Fore' not in n:   # chaque côté pour soi
            w *= np.clip(.5 + co[:, 0] * (1 if n.startswith('Left') else -1) / .06, 0, 1)
        W.append(w)
    W = np.array(W).T
    k = np.sort(W, axis=1)[:, -4][:, None] if W.shape[1] > 4 else 0
    W = np.where(W >= k, W, 0); W /= W.sum(1, keepdims=True)
    W[W < .02] = 0
    return W / W.sum(1, keepdims=True)


# ---------------------------------------------------------------- assemblage en un seul maillage
def lin(h):
    c = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return [v / 12.92 if v <= .04045 else ((v + .055) / 1.055)**2.4 for v in c]


V, F, Nn, cell, WG = [], [], [], [], []
for ob, col, bones, p in PARTS:
    me = ob.data; me.update()
    co = np.array([v.co for v in me.vertices]); off = len(V)
    w = weights(co, bones, p)
    V += co.tolist(); Nn += [v.normal.copy() for v in me.vertices]
    cell += [PAL.index(col)] * len(co)
    WG += [[(bones[j], float(w[i, j])) for j in range(len(bones)) if w[i, j] > 0] for i in range(len(co))]
    F += [[v + off for v in pl.vertices] for pl in me.polygons]
for ob, *_ in PARTS: bpy.data.objects.remove(ob)
me = bpy.data.meshes.new('Golfeur_rond'); me.from_pydata(V, [], F)
body = bpy.data.objects.new('Golfeur_rond', me); sc.collection.objects.link(body)
me.shade_smooth()
uv = me.uv_layers.new(name='UVMap')
for l in me.loops:
    c = cell[l.vertex_index]; uv.data[l.index].uv = ((c % 4 + .5) / 4, 1 - (c // 4 + .5) / 4)
for n in BONES:
    if n != 'Club': body.vertex_groups.new(name=n)
for i, ws in enumerate(WG):
    for n, w in ws: body.vertex_groups[P + n].add([i], w, 'REPLACE')

# ombrage doux (occultation par sommet) ; joues rosées
bvh = BVHTree.FromPolygons(V, F)
rng = np.random.default_rng(3)
dirs = rng.normal(size=(40, 3)); dirs /= np.linalg.norm(dirs, axis=1)[:, None]
dirs = [Vector(x) for x in dirs]
AO = np.ones(len(V))
for i, v in enumerate(V):
    n = Nn[i]; o = Vector(v) + n * .006; hit = tot = 0.0
    for r in dirs:
        c = r.dot(n)
        if c < 0: r, c = -r, -c
        tot += c
        h = bvh.ray_cast(o, r, .16)
        if h[0] is not None: hit += c * (1 - h[3] / .16)
    AO[i] = 1 - .62 * hit / tot
ed = np.array([e.vertices[:] for e in me.edges]); deg = np.bincount(ed.ravel(), minlength=len(V))
for _ in range(6):   # adoucir, pour ne jamais voir les triangles
    s_ = np.bincount(ed[:, 0], AO[ed[:, 1]], len(V)) + np.bincount(ed[:, 1], AO[ed[:, 0]], len(V))
    AO = .4 * AO + .6 * s_ / np.maximum(deg, 1)
ca = me.color_attributes.new('Color', 'FLOAT_COLOR', 'POINT')
me.color_attributes.active_color = ca; me.color_attributes.render_color_index = 0
for i, v in enumerate(V):
    a_ = .5 + .5 * AO[i] if cell[i] == 2 else AO[i]   # pantalon pâle : creux plus légers
    r, g2, b = (a_,) * 3
    r = r**.75  # ombres un peu chaudes
    if cell[i] == 0 and v[2] > C.z - .2 and v[1] < C.y - .05:
        q = ((abs(v[0]) - .112) / .046)**2 + ((v[2] - C.z + .070) / .036)**2
        e = .34 * math.exp(-q)
        e += .22 * math.exp(-((v[0] / .035)**2 + ((v[2] - C.z + .048) / .03)**2)) * (v[1] < C.y - .215)
        g2 *= 1 - e; b *= 1 - e * .9
    ca.data[i].color = (r, g2, b, 1)

# matériau d'aperçu (Blender) : palette x ombrage. Le jeu fabrique la sienne (couleurs personnalisables).
img = bpy.data.images.new('palette', 64, 64)
px = np.ones((64, 64, 4), np.float32)
for i, n in enumerate(PAL):
    x, y = i % 4, 3 - i // 4
    px[y * 16:y * 16 + 16, x * 16:x * 16 + 16, :3] = [int(COL[n][j:j + 2], 16) / 255 for j in (1, 3, 5)]
img.pixels.foreach_set(px.ravel()); img.pack()
mat = bpy.data.materials.new('Golfeur'); mat.use_nodes = True
nt = mat.node_tree; bs = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
tx = nt.nodes.new('ShaderNodeTexImage'); tx.image = img; tx.interpolation = 'Closest'
vc = nt.nodes.new('ShaderNodeVertexColor'); vc.layer_name = 'Color'
mx = nt.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'
mx.inputs[0].default_value = 1
nt.links.new(tx.outputs[0], mx.inputs[6]); nt.links.new(vc.outputs[0], mx.inputs[7]); nt.links.new(mx.outputs[2], bs.inputs['Base Color'])
bs.inputs['Roughness'].default_value = .7
me.materials.append(mat)
body.parent = T
body.modifiers.new('Armature', 'ARMATURE').object = T
print('TOTAL', len(V), 'sommets,', sum(len(f) - 2 for f in F), 'triangles ; hauteur', round(max(v[2] for v in V) - min(v[2] for v in V), 3),
      'sol', round(min(v[2] for v in V), 3))
sc.frame_set(0)
bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
for o in bpy.data.objects: o.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format='GLB', export_animations=True, export_animation_mode='ACTIONS',
    export_force_sampling=True, export_frame_range=False, export_optimize_animation_size=True, export_apply=False, export_skins=True,
    export_morph=False, export_yup=True, export_materials='PLACEHOLDER', export_vertex_color='ACTIVE', export_all_vertex_colors=False)
