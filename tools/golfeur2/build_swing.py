# Transfère un élan de golf CMU (BVH) sur un personnage Quaternius et ajoute le bâton.
# Usage : python3 -I build_swing.py -- perso.glb elan.bvh sortie.blend f0 f1
import bpy, sys, math, json
from mathutils import Matrix, Vector, Quaternion

args = sys.argv[sys.argv.index('--') + 1:]
CHAR, BVH, OUT = args[0], args[1], args[2]
F0, F1 = int(args[3]), int(args[4])
CLUB_L = 0.93
TILT, HIP_BACK, HIP_DOWN = 30.0, 0.09, 0.08
HAND_OUT, HAND_DOWN = 0.07, 0.05
GRIP_DX, GRIP_DZ = 0.0, -0.03

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
bpy.ops.import_scene.gltf(filepath=CHAR)
T = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
T.name = 'Golfeur_Squelette'
for o in list(bpy.data.objects):
    if o.name.startswith('Icosphere'):
        bpy.data.objects.remove(o)
if T.animation_data:
    T.animation_data.action = None
    for tr in list(T.animation_data.nla_tracks):
        T.animation_data.nla_tracks.remove(tr)
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)

# ---- style « dessin animé » : maillage adouci (sommets soudés, normales lisses, subdivision), tête et mains agrandies
import bmesh, os
DECIM = 0.4
IMPACT_SQUAT = float(args[7]) if len(args) > 7 else 0.07
ARM_S = float(args[6]) if len(args) > 6 else 1.12
HEAD_S, HAND_S, SUBDIV = float(args[5]) if len(args) > 5 else 1.3, float(os.environ.get('GOLFEUR_HAND', '1.15')), 1
MESHES = [o for o in bpy.data.objects if o.type == 'MESH']
import os
RAW = os.environ.get('GOLFEUR_RAW') == '1'  # personnage déjà lisse (Universal Base Characters) : pas de retouche
for o in MESHES:
    for m in list(o.modifiers):
        if m.type == 'ARMATURE': m.object = T
    if RAW:
        continue
    bm = bmesh.new(); bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bm.to_mesh(o.data); bm.free()
    bpy.context.view_layer.objects.active = o
    with bpy.context.temp_override(object=o):
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    for p in o.data.polygons: p.use_smooth = True
    if SUBDIV:
        sm = o.modifiers.new('sub', 'SUBSURF'); sm.levels = SUBDIV; sm.render_levels = SUBDIV
        with bpy.context.temp_override(object=o):
            bpy.ops.object.modifier_move_to_index(modifier='sub', index=0)
            bpy.ops.object.modifier_apply(modifier='sub')
        dm = o.modifiers.new('dec', 'DECIMATE'); dm.ratio = DECIM
        with bpy.context.temp_override(object=o):
            bpy.ops.object.modifier_move_to_index(modifier='dec', index=0)
            bpy.ops.object.modifier_apply(modifier='dec')
for pb in T.pose.bones:
    pb.matrix_basis = Matrix()
T.pose.bones['Head'].scale = (HEAD_S,) * 3
for sd in 'LR':
    # bras plus longs (style « arcade », et pour tenir le bâton bas comme un vrai golfeur)
    T.pose.bones['UpperArm.' + sd].scale = (1, ARM_S, 1)
    T.pose.bones['LowerArm.' + sd].scale = (1, ARM_S, 1)
    T.pose.bones['Wrist.' + sd].scale = (HAND_S, HAND_S / ARM_S ** 2, HAND_S)
bpy.context.view_layer.update()
for o in MESHES:
    arms = [m for m in o.modifiers if m.type == 'ARMATURE']
    if not arms:
        print('SANS ARMATURE', o.name, o.parent_type, o.parent_bone)
        continue
    arm = arms[0]
    with bpy.context.temp_override(object=o):
        bpy.ops.object.modifier_copy(modifier=arm.name)
        bpy.ops.object.modifier_apply(modifier=arm.name)
bpy.context.view_layer.objects.active = T
bpy.ops.object.mode_set(mode='POSE')
bpy.ops.pose.select_all(action='SELECT')
bpy.ops.pose.armature_apply(selected=False)
bpy.ops.object.mode_set(mode='OBJECT')

# Pieds : dans le squelette d'origine, ce sont des cibles d'IK attachées à la racine. On les rattache aux jambes.
bpy.context.view_layer.objects.active = T
bpy.ops.object.mode_set(mode='EDIT')
eb = T.data.edit_bones
for sd in 'LR':
    eb['Foot.' + sd].parent = eb['LowerLeg.' + sd]
    if 'PT.' + sd in eb: eb.remove(eb['PT.' + sd])
cb = eb.new('Club')
cb.head = (0, 0, 0); cb.tail = (0, CLUB_L, 0); cb.parent = eb['Root']
bpy.ops.object.mode_set(mode='OBJECT')
for pb in T.pose.bones:
    pb.rotation_mode = 'QUATERNION'

bpy.ops.import_anim.bvh(filepath=BVH, global_scale=0.056444, rotate_mode='NATIVE', axis_forward='-Z', axis_up='Y',
                        update_scene_fps=True, update_scene_duration=True)
S = bpy.context.object
FPS = sc.render.fps

MAP = [('Hips', 'Body'), ('Hips', 'Hips'), ('LowerBack', 'Abdomen'), ('Spine', 'Torso'), ('Spine1', 'Chest'), ('Neck', 'Neck'), ('Head', 'Head'),
       ('LeftShoulder', 'Shoulder.L'), ('LeftArm', 'UpperArm.L'), ('LeftForeArm', 'LowerArm.L'), ('LeftHand', 'Wrist.L'),
       ('RightShoulder', 'Shoulder.R'), ('RightArm', 'UpperArm.R'), ('RightForeArm', 'LowerArm.R'), ('RightHand', 'Wrist.R'),
       ('LeftUpLeg', 'UpperLeg.L'), ('LeftLeg', 'LowerLeg.L'), ('LeftFoot', 'Foot.L'),
       ('RightUpLeg', 'UpperLeg.R'), ('RightLeg', 'LowerLeg.R'), ('RightFoot', 'Foot.R')]
upd = bpy.context.view_layer.update


def sworld(n):
    return S.matrix_world @ S.pose.bones[n].matrix


def spos(n):
    return S.matrix_world @ S.pose.bones[n].head


def sdir(n):
    pb = S.pose.bones[n]
    return ((S.matrix_world @ pb.tail) - (S.matrix_world @ pb.head)).normalized()


def tw(n):
    return T.matrix_world @ T.pose.bones[n].matrix


def tpos(n):
    return T.matrix_world @ T.pose.bones[n].head


def set_rot(n, R3, pos=None):
    """Donne à l'os n l'orientation monde R3 (et la position pos si donnée)."""
    pb = T.pose.bones[n]
    A = T.matrix_world.inverted().to_3x3() @ R3
    M = A.normalized().to_4x4()
    M.translation = pb.matrix.translation if pos is None else T.matrix_world.inverted() @ pos
    pb.matrix = M
    upd()


def ydir(n):
    return (tw(n).to_3x3() @ Vector((0, 1, 0))).normalized()


def aim(n, d):
    """Tourne l'os n (rotation minimale) pour que son axe Y pointe vers d."""
    q = ydir(n).rotation_difference(d.normalized())
    set_rot(n, q.to_matrix() @ tw(n).to_3x3())


# ---- 1) pose de référence (T-pose) : image 1 du BVH; le personnage aligné os par os
sc.frame_set(1)
for s, t in MAP:
    if t != 'Hips':
        aim(t, sdir(s))
OFF = {t: sworld(s).to_3x3().inverted() @ tw(t).to_3x3() for s, t in MAP}
OFF_BODY_INV = T.data.bones['Body'].matrix_local.to_3x3().inverted()
ratio = T.data.bones['Hips'].head_local.z / spos('Hips').z
arm_t = (T.data.bones['UpperArm.L'].length + T.data.bones['LowerArm.L'].length)
arm_s = (spos('LeftForeArm') - spos('LeftArm')).length + (spos('LeftHand') - spos('LeftForeArm')).length
karm = arm_t / arm_s
print('ratio', ratio, 'bras', arm_t, arm_s)

# repère de la main au repos : axe de la paume (vers le bas en T-pose) dans le repère local de l'os
for pb in T.pose.bones:
    pb.matrix_basis = Matrix()
upd()
PALM = {}
for sd in 'LR':
    R = tw('Wrist.' + sd).to_3x3()
    # paume = côté des doigts repliés : direction moyenne doigts - poignet, projetée hors de l'axe Y, vers le bas en T-pose
    PALM[sd] = R.inverted() @ Vector((0, 0, -1))
LEN = {n: T.data.bones[n].length for n in ('UpperArm.L', 'LowerArm.L', 'UpperArm.R', 'LowerArm.R',
                                            'UpperLeg.L', 'LowerLeg.L', 'UpperLeg.R', 'LowerLeg.R')}
# longueur réelle jambe : la cheville est la tête de l'os du pied
LEG = {}
for sd in 'LR':
    a = (T.data.bones['LowerLeg.' + sd].head_local - T.data.bones['UpperLeg.' + sd].head_local).length
    b = (T.data.bones['Foot.' + sd].head_local - T.data.bones['LowerLeg.' + sd].head_local).length
    LEG[sd] = (a, b)
ARM = {}
for sd in 'LR':
    a = (T.data.bones['LowerArm.' + sd].head_local - T.data.bones['UpperArm.' + sd].head_local).length
    b = (T.data.bones['Wrist.' + sd].head_local - T.data.bones['LowerArm.' + sd].head_local).length
    ARM[sd] = (a, b)
ANKLE_Z = T.data.bones['Foot.L'].head_local.z
FOOT_Z = ANKLE_Z
TOE_EXTRA = 0.08
def _foot_len(sd):
    b = T.data.bones['Foot.' + sd]
    if 'Toe.' + sd in T.data.bones:  # cheville -> base des orteils, à plat
        d = T.data.bones['Toe.' + sd].head_local - b.head_local
        return Vector((d.x, d.y, 0)).length
    return b.length
FOOT_LEN = {sd: _foot_len(sd) for sd in 'LR'}


def two_bone(upper, lower, end, target, lens):
    """IK à deux os : garde le plan du coude/genou actuel."""
    a, b = lens
    s = tpos(upper)
    e0 = tpos(lower)
    d = target - s
    dist = min(d.length, (a + b) * 0.999)
    dn = d.normalized()
    pole = (e0 - s) - dn * (e0 - s).dot(dn)
    if pole.length < 1e-5:
        pole = Vector((1, 0, 0))
    pole.normalize()
    x = (a * a - b * b + dist * dist) / (2 * dist)
    h = math.sqrt(max(a * a - x * x, 0))
    elbow = s + dn * x + pole * h
    aim(upper, elbow - s)
    # l'os du bas commence au coude : on vise la cible depuis sa vraie tête
    aim(lower, (s + dn * dist) - tpos(lower))


# ---- 2) pose FK frame par frame + mesures pour le bâton
def fk(fr):
    sc.frame_set(fr)
    for pb in T.pose.bones:
        pb.matrix_basis = Matrix()
    upd()
    hs = spos('Hips') * ratio
    hs = hs + Vector((-HIP_BACK, 0, -HIP_DOWN))
    for s, t in MAP:
        R = sworld(s).to_3x3() @ OFF[t]
        if t in ('Hips', 'Body'):
            R = Matrix.Rotation(math.radians(TILT), 3, 'Y') @ R
        if t == 'Body':
            off = T.data.bones['Body'].head_local - T.data.bones['Hips'].head_local
            set_rot(t, R, hs + R @ (OFF_BODY_INV @ off))
        else:
            set_rot(t, R, hs if t == 'Hips' else None)


def shoulders():
    return (tpos('UpperArm.L') + tpos('UpperArm.R')) / 2


def src_shoulders():
    return (spos('LeftArm') + spos('RightArm')) / 2


FR = list(range(F0, F1 + 1))
data = []
for fr in FR:
    fk(fr)
    C = shoulders()
    wl = C + (spos('LeftHand') - src_shoulders()) * karm + Vector((HAND_OUT, 0, -HAND_DOWN))
    nm = {'L': 'Left', 'R': 'Right'}
    data.append({'C': C, 'wl': wl, 'feet': {sd: spos(nm[sd] + 'Foot') * ratio for sd in 'LR'},
                 'toes': {sd: spos(nm[sd] + 'ToeBase') * ratio for sd in 'LR'}})

# plan d'élan : ligne de cible (+Y) et le bâton à l'adresse
C0, W0 = data[0]['C'], data[0]['wl']
G0 = W0 + Vector((GRIP_DX, 0, GRIP_DZ))
d0 = math.sqrt(max(CLUB_L ** 2 - (G0.z - 0.0) ** 2, 0.05))
shaft0 = Vector((d0, 0, -G0.z)).normalized()
e1 = Vector((0, 1, 0))
n = shaft0.cross(e1).normalized()
e2 = e1.cross(n).normalized()  # dans le plan, perpendiculaire à la ligne de cible (vers le bas et la balle)


def ang(v):
    return math.atan2(v.dot(e1), v.dot(e2))


th = [ang(d['wl'] - d['C']) for d in data]
for i in range(1, len(th)):
    while th[i] - th[i - 1] > math.pi: th[i] -= 2 * math.pi
    while th[i] - th[i - 1] < -math.pi: th[i] += 2 * math.pi
psi0 = ang(shaft0)
h0 = psi0 - th[0]
i_top = min(range(len(th) // 2 + 60), key=lambda i: th[i])  # mains au plus loin en arrière
i_imp = next(i for i in range(i_top, len(th)) if th[i] >= th[0])
th_top = th[i_top]
psi_top = psi0 - math.radians(235)  # sommet compact (3/4)
h_top = psi_top - th_top
th_end = max(th[i_imp:])
h_fin = psi0 + math.radians(290) - th_end
print('sommet', i_top, 'impact', i_imp, 'deg', math.degrees(th[0]), math.degrees(th_top), math.degrees(th_end))


def smooth(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def hinge(i):
    t = th[i]
    if i <= i_top:
        p = (th[0] - t) / (th[0] - th_top)
        return h0 + (h_top - h0) * smooth(p) ** 1.2
    if i <= i_imp:
        q = (t - th_top) / (th[0] - th_top)
        return h_top + (h0 - h_top) * smooth(q) ** 2.5  # relâchement tardif des poignets
    p = (t - th[0]) / max(th_end - th[0], 1e-3)
    return h0 + (h_fin - h0) * smooth(p)


def club_dir(i):
    p = th[i] + hinge(i)
    return (e2 * math.cos(p) + e1 * math.sin(p)).normalized()


# correction verticale autour de l'impact : la semelle touche le sol au même endroit qu'à l'adresse
head0 = G0 + shaft0 * CLUB_L


def grip_of(i, dz):
    return data[i]["wl"] + Vector((GRIP_DX, 0, GRIP_DZ + dz))


imp_head = grip_of(i_imp, 0) + club_dir(i_imp) * CLUB_L
dz_imp = -imp_head.z + 0.0
sig = 0.14 * FPS
print('écart semelle impact', imp_head, 'correction', dz_imp)

# ---- retouche du rythme : montée au naturel, descente plus vive (comme un bon joueur), fin un peu plus rapide
OUT_FPS = 30
I_START = 20
SCALE_UP, SCALE_DOWN, SCALE_FIN = 1.0, 0.6, 0.85
def warp(i):  # index source -> temps de sortie (s)
    t0 = (min(i, i_top) - I_START) / FPS * SCALE_UP
    t1 = (min(max(i, i_top), i_imp) - i_top) / FPS * SCALE_DOWN
    t2 = (max(i, i_imp) - i_imp) / FPS * SCALE_FIN
    return t0 + t1 + t2
T_END = warp(len(FR) - 1)
OUT_FRAMES = []
for k in range(int(T_END * OUT_FPS) + 1):
    t = k / OUT_FPS
    i = min(range(I_START, len(FR)), key=lambda j: abs(warp(j) - t))
    OUT_FRAMES.append((k, i))
# l'image de l'impact tombe exactement sur une image de sortie
k_imp = round(warp(i_imp) * OUT_FPS)
OUT_FRAMES[k_imp] = (k_imp, i_imp)

act = bpy.data.actions.new('Elan')
T.animation_data_create()
T.animation_data.action = act
FINGERS = [f + str(k) + '.' + sd for sd in 'LR' for f in ('Index', 'Middle', 'Ring', 'Pinky') for k in (1, 2, 3)]
THUMB = ['Thumb' + str(k) + '.' + sd for sd in 'LR' for k in (1, 2, 3)]
# sens de flexion des doigts, trouvé au repos (T-pose, paumes vers le bas) : l'axe et le signe qui
# font descendre le bout du doigt (les rouleaux des os changent d'un personnage à l'autre)
CURL = {}
for pb in T.pose.bones:
    pb.matrix_basis = Matrix()
upd()
for nme in FINGERS + THUMB:
    pb = T.pose.bones[nme]
    tip = T.pose.bones[nme[:-3] + '3' + nme[-2:]]
    best = None
    for ax in ((1, 0, 0), (0, 0, 1)):
        for sg in (1, -1):
            pb.rotation_quaternion = Quaternion(ax, sg * 0.6); upd()
            dz = (T.matrix_world @ tip.tail).z
            if best is None or dz < best[0]: best = (dz, ax, sg)
            pb.rotation_quaternion = (1, 0, 0, 0)
    upd()
    CURL[nme] = (best[1], best[2])
club_heads = {}
reach_err = {}
for k, i in OUT_FRAMES:
    fr = FR[i]
    fk(fr)
    w = math.exp(-((i - i_imp) ** 2) / (2 * sig * sig))
    # même posture à l'adresse qu'à l'impact (genoux fléchis, mains basses), relâchée pendant la montée
    w = max(w, 1.0 - smooth((i - I_START) / (0.45 * FPS)))
    dz = -IMPACT_SQUAT * w
    # le golfeur fléchit un peu les genoux autour de l'impact (les mains descendent avec lui)
    bm = tw('Body'); set_rot('Body', bm.to_3x3(), bm.translation + Vector((0, 0, dz)))
    # pieds plantés (IK des jambes)
    # Pieds à plat au sol : seul le pied droit décolle le talon à la fin (pivot sur les orteils).
    feet_heads = {}
    for sd in 'LR':
        f, t = data[i]['feet'][sd], data[i]['toes'][sd]
        fwd = Vector((t.x - f.x, t.y - f.y, 0)).normalized()
        lift = 0.0
        if sd == 'R':
            f0, t0 = data[I_START]['feet'][sd], data[I_START]['toes'][sd]
            a0 = math.atan2(t0.z - f0.z, Vector((t0.x - f0.x, t0.y - f0.y)).length)
            a = math.atan2(t.z - f.z, Vector((t.x - f.x, t.y - f.y)).length)
            lift = min(max(a0 - a, 0.0), math.radians(45))  # talon levé = orteils plus bas que la cheville
            lift *= smooth((i - i_imp) / (0.15 * FPS))  # jamais avant l'impact
        flen = FOOT_LEN[sd] + TOE_EXTRA  # pivot au bout de la chaussure
        toe = Vector((f.x, f.y, 0)) + fwd * flen
        toe.z = FOOT_Z
        d = (fwd * math.cos(lift) - Vector((0, 0, 1)) * math.sin(lift)).normalized()  # du talon vers les orteils
        head = toe - d * flen
        feet_heads[sd] = (head, d)
    # si une jambe n'atteint pas son pied, on descend le bassin (genoux un peu fléchis)
    drop = 0.0
    for sd in 'LR':
        hp = tpos('UpperLeg.' + sd); head = feet_heads[sd][0]
        L = sum(LEG[sd]) * 0.985
        dxy = Vector((head.x - hp.x, head.y - hp.y)).length
        need = (hp.z - head.z) - math.sqrt(max(L * L - dxy * dxy, 0.0))
        drop = max(drop, need)
    if drop > 0:
        bm = tw('Body'); set_rot('Body', bm.to_3x3(), bm.translation - Vector((0, 0, drop)))
    for sd in 'LR':
        head, d = feet_heads[sd]
        two_bone('UpperLeg.' + sd, 'LowerLeg.' + sd, 'Foot.' + sd, head, LEG[sd])
        rest = T.data.bones['Foot.' + sd].matrix_local.to_3x3()
        rdir = rest @ Vector((0, 1, 0))
        rdir = Vector((rdir.x, rdir.y, 0)).normalized()  # on garde la pente du pied au repos
        set_rot('Foot.' + sd, (rdir.rotation_difference(d).to_matrix() @ rest), None)
    sh = club_dir(i)
    x0 = n.cross(sh).normalized()
    g = grip_of(i, dz)  # haut du bâton
    # Les bras du personnage sont plus courts que ceux du golfeur capté : si une main n'atteint pas
    # la poignée, on rapproche le bâton des épaules (le jeu repose ensuite la semelle au sol).
    for it in range(6):
        worst = None
        for sd, along in (('L', 0.06), ('R', 0.15)):
            pn_ = (-x0 if sd == 'L' else x0)
            wt = g + sh * along - sh * 0.085 - pn_ * 0.035
            sp = tpos('UpperArm.' + sd)
            short = (wt - sp).length - sum(ARM[sd]) * 0.985
            if short > 0 and (worst is None or short > worst[0]):
                worst = (short, (sp - wt).normalized())
        if worst is None:
            break
        g = g + worst[1] * (worst[0] + 0.002)
    # repère du bâton : Y le long du manche vers la tête, X = face (vers la cible à l'adresse)
    x = e1 - sh * e1.dot(sh)
    if x.length < 1e-3:
        x = n.cross(sh)
    x.normalize()
    # la face suit la rotation du plan : on tourne X autour du manche avec la normale du plan
    x = n.cross(sh).normalized() if True else x
    z = x.cross(sh).normalized()
    CR = Matrix((x, sh, z)).transposed()
    set_rot('Club', CR, g)
    club_heads[i] = g + sh * CLUB_L
    if i == i_imp:
        GRIP_IMP, SHAFT_IMP = g.copy(), sh.copy()
    # mains sur la poignée
    for sd, along, palm_sign in (('L', 0.06, -1), ('R', 0.15, 1)):
        p = g + sh * along
        palm_n = -x if sd == 'L' else x  # paume gauche vers l'arrière, paume droite vers la cible
        palm_n = (palm_n - sh * palm_n.dot(sh)).normalized()
        # orientation de la main : Y (doigts) entre l'avant-bras et le manche, paume selon palm_n
        pl = PALM[sd]
        a1 = Matrix((Vector((0, 1, 0)), pl.normalized(), Vector((0, 1, 0)).cross(pl).normalized())).transposed()
        fa = ydir('LowerArm.' + sd)
        for it in range(3):
            yl = (fa * 0.6 + sh * 0.4).normalized()
            pn = (palm_n - yl * palm_n.dot(yl)).normalized()
            wrist = p - yl * 0.085 - pn * 0.035
            two_bone('UpperArm.' + sd, 'LowerArm.' + sd, 'Wrist.' + sd, wrist, ARM[sd])
            fa = ydir('LowerArm.' + sd)
        e_ = (tpos('Wrist.' + sd) - wrist).length
        if e_ > reach_err.get(sd, (0, 0))[0]: reach_err[sd] = (round(e_, 3), k)
        if k in (0, k_imp): print('poignet', sd, k, round(e_, 3))
        b1 = Matrix((yl, pn, yl.cross(pn).normalized())).transposed()
        set_rot('Wrist.' + sd, b1 @ a1.inverted())
    # doigts refermés sur la poignée
    for nme in FINGERS:
        ax, sg = CURL[nme]
        T.pose.bones[nme].rotation_quaternion = Quaternion(ax, sg * math.radians({'1': 50, '2': 60, '3': 40}[nme[-3]]))
    for nme in THUMB:
        ax, sg = CURL[nme]
        T.pose.bones[nme].rotation_quaternion = Quaternion(ax, sg * math.radians(25))
    upd()
    for pb in T.pose.bones:
        pb.keyframe_insert('rotation_quaternion', frame=k)
        if pb.name in ('Hips', 'Club', 'Body'):
            pb.keyframe_insert('location', frame=k)

sc.frame_start = 0
sc.frame_end = len(OUT_FRAMES) - 1
sc.render.fps = OUT_FPS
bpy.data.objects.remove(S)
hd = club_heads[i_imp]
info = {'fps': OUT_FPS, 'frames': len(OUT_FRAMES), 'top': warp(i_top), 'impact': k_imp / OUT_FPS, 'end': T_END,
        'ball': [hd.x, hd.y, hd.z], 'head_address': list(club_heads[OUT_FRAMES[0][1]]),
        'grip_impact': list(GRIP_IMP), 'shaft_impact': list(SHAFT_IMP), 'club_len': CLUB_L}
print('INFO', json.dumps(info))
print('écart max poignet/cible', reach_err)
json.dump(info, open(OUT.replace('.blend', '.json'), 'w'), indent=1)
bpy.ops.wm.save_as_mainfile(filepath=OUT)
