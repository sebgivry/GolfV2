# Transfère une animation Mixamo (FBX) sur le golfeur MakeHuman (squelette « mixamo » de MPFB),
# joint les deux poings sur la poignée et ajoute l'os du bâton.
# python3 -I retarget_mixamo.py -- golfeur_mx.blend "Golf Drive (3).fbx" sortie.blend sortie.json [nom_action]
import bpy, sys, math, json
from mathutils import Matrix, Vector, Quaternion

a = sys.argv[sys.argv.index('--') + 1:]
TGT, SRC, OUT, OUTJ = a[:4]
ACTION = a[4] if len(a) > 4 else 'Elan'
CLUB_L = 0.93
OUT_FPS = 60

bpy.ops.wm.open_mainfile(filepath=TGT)
sc = bpy.context.scene
T = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
MESHES = [o for o in bpy.data.objects if o.type == 'MESH' and o.find_armature() == T]
before = set(bpy.data.objects)
bpy.ops.import_scene.fbx(filepath=SRC)
new = [o for o in bpy.data.objects if o not in before]
S = [o for o in new if o.type == 'ARMATURE'][0]
for o in new:
    if o.type == 'MESH': bpy.data.objects.remove(o)
act = S.animation_data.action
F0, F1 = int(act.frame_range[0]), int(act.frame_range[1])
SRC_FPS = sc.render.fps
upd = bpy.context.view_layer.update

names = [b.name for b in T.data.bones if b.name in S.data.bones]
order = [b.name for b in T.data.bones if b.name in names]  # parents avant enfants


def s_rest(n):
    return S.matrix_world @ S.data.bones[n].matrix_local


# ---- 1. le golfeur prend la pose de repos de Mixamo (bras en T) : même posture au repos des deux côtés
S.animation_data.action = None
for pb in S.pose.bones: pb.matrix_basis = Matrix()
for pb in T.pose.bones: pb.matrix_basis = Matrix()
upd()
for n in order:
    pb = T.pose.bones[n]
    M = T.matrix_world @ pb.matrix
    sr = s_rest(n)
    sb = S.data.bones[n]
    d_s = ((S.matrix_world @ sb.tail_local) - (S.matrix_world @ sb.head_local)).normalized()
    d_t = M.to_3x3().col[1].normalized()
    q = d_t.rotation_difference(d_s)
    R = q.to_matrix() @ M.to_3x3().normalized()
    W = Matrix.Translation(M.translation) @ R.to_4x4()
    pb.matrix = T.matrix_world.inverted() @ W
    upd()
for o in MESHES:
    arm = [m for m in o.modifiers if m.type == 'ARMATURE'][0]
    with bpy.context.temp_override(object=o):
        bpy.ops.object.modifier_copy(modifier=arm.name)
        bpy.ops.object.modifier_apply(modifier=arm.name)
bpy.context.view_layer.objects.active = T
for o in bpy.context.view_layer.objects: o.select_set(o == T)
bpy.ops.object.mode_set(mode='POSE')
bpy.ops.pose.armature_apply(selected=False)
bpy.ops.object.mode_set(mode='EDIT')
cb = T.data.edit_bones.new('Club')
cb.head = (0, 0, 0); cb.tail = (0, CLUB_L, 0); cb.roll = 0
bpy.ops.object.mode_set(mode='OBJECT')
for pb in T.pose.bones:
    pb.rotation_mode = 'QUATERNION'
upd()

# ---- 2. correspondance des orientations au repos
TW = T.matrix_world.copy(); TWi = TW.inverted()
C = {n: s_rest(n).to_3x3().normalized().inverted() @ (TW @ T.data.bones[n].matrix_local).to_3x3().normalized() for n in order}
HIPS = 'mixamorig:Hips'
ratio = (TW @ T.data.bones[HIPS].head_local).z / s_rest(HIPS).translation.z
hip_rest_s = s_rest(HIPS).translation
hip_rest_t = (TW @ T.data.bones[HIPS].head_local)
G = Matrix.Rotation(math.radians(90), 3, 'Z')  # Mixamo regarde vers -Y ; le jeu veut le golfeur face à +X (cible +Y)

S.animation_data.action = act


def solve(f):
    """Matrices monde des os du golfeur pour l'image f de la source."""
    sc.frame_set(f)
    Wd = {}
    for b in T.data.bones:
        n = b.name
        if n == 'Club':
            continue
        P = Wd[b.parent.name] if b.parent else TW
        rel = (b.parent.matrix_local.inverted() @ b.matrix_local) if b.parent else b.matrix_local
        rest_w = P @ rel
        if n in C:
            Rs = (S.matrix_world @ S.pose.bones[n].matrix).to_3x3().normalized()
            R = G @ Rs @ C[n]
        else:
            R = rest_w.to_3x3().normalized()
        if n == HIPS:
            ps = (S.matrix_world @ S.pose.bones[n].matrix).translation
            pos = G @ (Vector((hip_rest_t.x, hip_rest_t.y, 0)) + (ps - Vector((hip_rest_s.x, hip_rest_s.y, 0))) * ratio)
        else:
            pos = rest_w.translation
        Wd[n] = Matrix.Translation(pos) @ R.to_4x4()
    return Wd


def palm(Wd, side):
    h = Wd['mixamorig:%sHand' % side]
    m = Wd['mixamorig:%sHandMiddle1' % side]
    return h.translation * 0.35 + m.translation * 0.65


# orientation : à l'adresse, les mains sont devant le golfeur ; on le tourne pour qu'il regarde +X
G = Matrix.Identity(3)
_W = solve(F0)
fw = (palm(_W, 'Left') + palm(_W, 'Right')) / 2 - _W[HIPS].translation
ang = math.atan2(fw.y, fw.x)
G = Matrix.Rotation(-ang, 3, 'Z')
print('rotation appliquée', round(math.degrees(-ang), 1))

# ---- 3. analyse : départ, sommet, impact (hauteur de la tête du bâton)
frames = list(range(F0, F1 + 1))
info = []
for f in frames:
    Wd = solve(f)
    L, R_ = palm(Wd, 'Left'), palm(Wd, 'Right')
    d = None
    info.append((L, R_, d, Wd))
# Le bâton est tenu rigidement dans les poings : on fixe sa direction dans le repère de chaque main
# à l'image de départ (manche des mains vers le sol devant les pieds, environ 45°), puis on la suit.
D_ADDR = Vector((0.45, 0.0, -0.8)).normalized()
RL0 = info[0][3]['mixamorig:LeftHand'].to_3x3().normalized()
RR0 = info[0][3]['mixamorig:RightHand'].to_3x3().normalized()
vL, vR = RL0.transposed() @ D_ADDR, RR0.transposed() @ D_ADDR
for i, (L, R_, _, Wd) in enumerate(info):
    d = (Wd['mixamorig:LeftHand'].to_3x3().normalized() @ vL + Wd['mixamorig:RightHand'].to_3x3().normalized() @ vR).normalized()
    info[i] = (L, R_, d, Wd)
heads = [(L - d * 0.04 + d * CLUB_L) for L, R_, d, _ in info]
speed = [0] + [(info[i][0] - info[i - 1][0]).length * SRC_FPS for i in range(1, len(info))]
zs = [x[0].z for x in info]
i_top = next(i for i in range(5, len(info) - 5) if zs[i] >= max(zs[i - 5:i + 6]) and zs[i] - min(zs[i:i + int(0.5 * SRC_FPS)]) > 0.4)
i_imp = min(range(i_top, min(len(info), i_top + int(0.6 * SRC_FPS))), key=lambda i: heads[i].z)
i_go = max(i for i in range(0, i_top) if speed[i] < 0.12) if any(speed[i] < 0.12 for i in range(0, i_top)) else 0
i_start = max(0, i_go - int(0.25 * SRC_FPS))
print('départ', i_start, 'sommet', i_top, 'impact', i_imp, 'fin', len(info) - 1, 'tête impact', heads[i_imp])
# hauteur : les orteils au sol à l'adresse
W0 = info[i_start][3]
z_off = 0.008 - min(W0['mixamorig:LeftToeBase'].translation.z, W0['mixamorig:RightToeBase'].translation.z)

# repère du bâton : X = face (vers la cible à l'adresse), axe local de la main droite choisi une fois
L0, R0, d0, W0 = info[i_imp]
RH = W0['mixamorig:RightHand'].to_3x3().normalized()
cands = [(RH.col[0], 0, 1), (RH.col[0], 0, -1), (RH.col[2], 2, 1), (RH.col[2], 2, -1)]
ax = max(cands, key=lambda c: (c[0] * c[2]).dot(Vector((0, 1, 0))))
FACE_AX, FACE_SG = ax[1], ax[2]

DESC = {}
for b in T.data.bones:
    DESC[b.name] = [c.name for c in b.children_recursive]


def two_bone(Wd, side, target):
    up, lo, ha = ('mixamorig:%s%s' % (side, n) for n in ('Arm', 'ForeArm', 'Hand'))
    A, B, Cp = Wd[up].translation.copy(), Wd[lo].translation.copy(), Wd[ha].translation.copy()
    a, b = (B - A).length, (Cp - B).length
    t = target - A
    dist = min(t.length, (a + b) * 0.999)
    tn = t.normalized()
    pole = (B - A) - tn * (B - A).dot(tn)
    pole = pole.normalized() if pole.length > 1e-6 else Vector((0, 0, -1))
    ca = (a * a + dist * dist - b * b) / (2 * a * dist)
    sa = math.sqrt(max(0.0, 1 - ca * ca))
    B2 = A + tn * a * ca + pole * a * sa
    T2 = A + tn * dist
    r1 = (B - A).normalized().rotation_difference((B2 - A).normalized()).to_matrix()
    Wd[up] = Matrix.Translation(A) @ (r1 @ Wd[up].to_3x3()).to_4x4()
    r2 = (Cp - B).normalized().rotation_difference((T2 - B2).normalized()).to_matrix()
    Wd[lo] = Matrix.Translation(B2) @ (r2 @ Wd[lo].to_3x3()).to_4x4()
    delta = T2 - Cp
    for n in [ha] + DESC[ha]:
        if n in Wd: Wd[n] = Matrix.Translation(delta) @ Wd[n]


def join_hands(Wd, d):
    # les deux poings serrés l'un contre l'autre sur la poignée (les proportions du golfeur
    # écartent un peu les mains par rapport à celles de l'animation)
    pl, pr = palm(Wd, 'Left'), palm(Wd, 'Right')
    c = (pl + pr) / 2
    for side, p, along in (('Left', pl, -0.045), ('Right', pr, 0.045)):
        q = c + d * along
        perp = (p - c) - d * (p - c).dot(d)
        if perp.length > 0.03: perp = perp.normalized() * 0.03
        two_bone(Wd, side, Wd['mixamorig:%sHand' % side].translation + (q + perp - p))
    return c

# ---- 4. cuisson
new_act = bpy.data.actions.new(ACTION)
T.animation_data_create(); T.animation_data.action = new_act
sel = info[i_start:]
GRIP_IMP = SHAFT_IMP = None
for k, (L, R_, d, Wd) in enumerate(sel):
    Wd = dict(Wd)
    for n in Wd:
        Wd[n] = Matrix.Translation((0, 0, z_off)) @ Wd[n]
    for it in range(2):
        c = join_hands(Wd, d)
    top = c - d * 0.10  # haut de la poignée, au-dessus de la main gauche
    x = Wd['mixamorig:RightHand'].to_3x3().normalized().col[FACE_AX] * FACE_SG
    x = (x - d * x.dot(d)).normalized()
    z = x.cross(d).normalized()
    Wd['Club'] = Matrix.Translation(top) @ Matrix((x, d, z)).transposed().to_4x4()
    if k == i_imp - i_start:
        GRIP_IMP, SHAFT_IMP = top.copy(), d.copy()
    for b in T.data.bones:
        n = b.name
        pb = T.pose.bones[n]
        P = Wd[b.parent.name] if b.parent else TW
        rel = (b.parent.matrix_local.inverted() @ b.matrix_local) if b.parent else b.matrix_local
        if n not in Wd:
            continue
        pb.matrix_basis = (P @ rel).inverted() @ Wd[n]
        pb.keyframe_insert('rotation_quaternion', frame=k)
        if n in (HIPS, 'Club'):
            pb.keyframe_insert('location', frame=k)
sc.render.fps = OUT_FPS
sc.frame_start, sc.frame_end = 0, len(sel) - 1
for o in list(bpy.data.objects):
    if o == S or o.parent == S: bpy.data.objects.remove(o)
for ac in list(bpy.data.actions):
    if ac != new_act: bpy.data.actions.remove(ac)
bpy.ops.wm.save_as_mainfile(filepath=OUT)
n = len(sel)
out = {'fps': OUT_FPS, 'frames': n, 'top': (i_top - i_start) / SRC_FPS, 'impact': (i_imp - i_start) / SRC_FPS,
       'end': (n - 1) / SRC_FPS, 'grip_impact': list(GRIP_IMP), 'shaft_impact': list(SHAFT_IMP), 'club_len': CLUB_L,
       'ball': list(heads[i_imp]), 'head_address': list(heads[i_start])}
json.dump(out, open(OUTJ, 'w'), indent=1)
print('écrit', OUT, n, 'images')
