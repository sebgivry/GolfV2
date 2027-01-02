# Garde-robe du golfeur : découpe le golfeur entier (sortie de build_rond.py) en un corps et des pièces de tête
# interchangeables, et modèle les autres coiffures, chapeaux, visages, barbes et lunettes (formules, aucune ressource externe).
#   pip install bpy scikit-image scipy
#   git show c67d7c8:assets/golfeur/golfeur.glb > /tmp/entier.glb
#   python3 pieces.py /tmp/entier.glb ../../assets/golfeur/golfeur.glb ../../assets/golfeur/pieces.glb
# Le corps garde le squelette, les poids et l'élan d'origine, octet pour octet : seuls des triangles de la tête partent.
# Les pièces d'origine (casquette, cheveux, visage) sont reprises telles quelles : le golfeur de départ ne change pas.
# Repère de ce fichier : celui de Blender (z en haut, le visage regarde vers -y), comme build_rond.py.
import bpy, bmesh, json, math, struct, sys
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from skimage.measure import marching_cubes

SRC, OUT_BODY, OUT_PIECES = sys.argv[1:4]

# Palette 8 x 4 : même ordre que PALETTE dans game/golfer_look.gd
PAL = ['peau', 'polo', 'pantalon', 'garniture', 'ceinture', 'cheveux', 'blanc', 'iris',
       'noir', 'bouche', 'gant', 'metal', 'semelle', 'chapeau', 'visiere', 'levre',
       'souliers', 'bande', 'fanion', 'mat', 'sourcils', 'paupiere', 'barbe', 'monture',
       'verre', 'dents', 'taches', 'bijou']


def uv_of(name):
    i = PAL.index(name); return ((i % 8 + .5) / 8, (i // 8 + .5) / 4)


# ---------------------------------------------------------------- lecture du golfeur entier
raw = open(SRC, 'rb').read()
nj = struct.unpack('<I', raw[12:16])[0]
js = json.loads(raw[20:20 + nj]); BIN = raw[28 + nj:]
prim = js['meshes'][0]['primitives'][0]
DT = {5126: '<f4', 5123: '<u2', 5125: '<u4', 5121: 'u1'}; NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}


def view(i):
    v = js['bufferViews'][i]; o = v.get('byteOffset', 0); return BIN[o:o + v['byteLength']]


def acc(i):
    a = js['accessors'][i]
    return np.frombuffer(view(a['bufferView']), DT[a['componentType']], a['count'] * NC[a['type']], a.get('byteOffset', 0)).reshape(a['count'], -1).copy()


ATT = {k: acc(i) for k, i in prim['attributes'].items()}
IDX = acc(prim['indices']).reshape(-1, 3).astype(int)
nv = len(ATT['POSITION'])
_, LAB = connected_components(coo_matrix((np.ones(2 * len(IDX)), (np.r_[IDX[:, 0], IDX[:, 1]], np.r_[IDX[:, 1], IDX[:, 2]])), (nv, nv)))
# Îlots dans l'ordre de build_rond.py
assert LAB.max() == 46, 'le golfeur entier a changé : revoir les numéros des îlots'
CELLS = {0: 'polo', 1: 'bande', 2: 'garniture', 3: 'garniture', 4: 'garniture', 5: 'pantalon', 6: 'pantalon', 7: 'pantalon', 8: 'ceinture',
         9: 'metal', 10: 'souliers', 15: 'souliers', 20: 'peau', 21: 'gant', 22: 'ceinture', 23: 'peau', 24: 'peau', 25: 'peau',
         26: 'blanc', 27: 'iris', 28: 'noir', 29: 'blanc', 30: 'paupiere', 31: 'sourcils', 32: 'blanc', 33: 'iris', 34: 'noir', 35: 'blanc',
         36: 'paupiere', 37: 'sourcils', 38: 'bouche', 39: 'cheveux', 40: 'cheveux', 41: 'chapeau', 42: 'visiere', 43: 'visiere',
         44: 'visiere', 45: 'mat', 46: 'fanion'}
for i in (11, 12, 13, 14, 16, 17, 18, 19): CELLS[i] = 'semelle'
for i, c in CELLS.items(): ATT['TEXCOORD_0'][LAB == i] = uv_of(c)
BODY = [i for i in range(47) if i < 24 or i == 25]


def take(labels):
    keep = np.isin(LAB, labels); new = np.cumsum(keep) - 1
    return {k: v[keep] for k, v in ATT.items()}, new[IDX[keep[IDX[:, 0]]]]


# ---------------------------------------------------------------- écriture glTF
class Glb:
    def __init__(s, base): s.js, s.bin = base, b''

    def put(s, data, target=None):
        s.bin += b'\0' * (-len(s.bin) % 4)
        v = {'buffer': 0, 'byteLength': len(data), 'byteOffset': len(s.bin)}
        if target: v['target'] = target
        s.js['bufferViews'].append(v); s.bin += data
        return len(s.js['bufferViews']) - 1

    def accessor(s, a, kind, norm=False, index=False):
        ct = {'f': 5126, 'H': 5123, 'B': 5121}[a.dtype.char]
        d = {'bufferView': s.put(a.tobytes(), 34963 if index else 34962), 'componentType': ct, 'count': len(a) if not index else a.size, 'type': kind}
        if norm: d['normalized'] = True
        if kind == 'VEC3': d['min'], d['max'] = a.min(0).tolist(), a.max(0).tolist()
        s.js['accessors'].append(d); return len(s.js['accessors']) - 1

    def save(s, path):
        s.bin += b'\0' * (-len(s.bin) % 4)
        s.js['buffers'] = [{'byteLength': len(s.bin)}]
        j = json.dumps(s.js, separators=(',', ':')).encode(); j += b' ' * (-len(j) % 4)
        open(path, 'wb').write(struct.pack('<III', 0x46546C67, 2, 28 + len(j) + len(s.bin)) + struct.pack('<II', len(j), 0x4E4F534A) + j
                               + struct.pack('<II', len(s.bin), 0x004E4942) + s.bin)


def primitive(g, at, idx):
    p = {'attributes': {}, 'mode': 4}
    for k, v in at.items():
        kind = {1: 'SCALAR', 2: 'VEC2', 3: 'VEC3', 4: 'VEC4'}[v.shape[1]]
        p['attributes'][k] = g.accessor(v, kind, norm=k == 'COLOR_0' and v.dtype.char != 'f')
    p['indices'] = g.accessor(idx.astype('<u2'), 'SCALAR', index=True)
    return p


def save_body():
    skip = set(prim['attributes'].values()) | {prim['indices']}
    base = {k: v for k, v in js.items() if k not in ('accessors', 'bufferViews', 'buffers', 'meshes', 'animations', 'skins')}
    base.update(accessors=[], bufferViews=[])
    g = Glb(base); remap = {}
    for i, a in enumerate(js['accessors']):
        if i in skip: continue
        a = dict(a); a['bufferView'] = g.put(view(a['bufferView'])); remap[i] = len(base['accessors']); base['accessors'].append(a)
    an = json.loads(json.dumps(js['animations'])); sk = json.loads(json.dumps(js['skins']))
    for a in an:
        for s in a['samplers']: s['input'], s['output'] = remap[s['input']], remap[s['output']]
    for s in sk: s['inverseBindMatrices'] = remap[s['inverseBindMatrices']]
    base['animations'], base['skins'] = an, sk
    at, idx = take(BODY)
    base['meshes'] = [{'name': 'Corps', 'primitives': [primitive(g, at, idx)]}]
    g.save(OUT_BODY)
    print('corps :', len(at['POSITION']), 'sommets,', len(idx), 'triangles')


# ---------------------------------------------------------------- champs de distance (mêmes formules que build_rond.py)
class Grid:
    def __init__(s, lo, hi, h):
        s.lo, s.h = np.array(lo, float), h
        ax = [(lo[i] + h * np.arange(int(math.ceil((hi[i] - lo[i]) / h)) + 1)).astype(np.float32) for i in range(3)]
        s.X, s.Y, s.Z = np.meshgrid(*ax, indexing='ij')


class Pt:
    def __init__(s, x, y, z): s.X, s.Y, s.Z = (np.array([v], float) for v in (x, y, z))


def ell(g, c, r):
    x, y, z = g.X - c[0], g.Y - c[1], g.Z - c[2]
    k0 = np.sqrt((x / r[0])**2 + (y / r[1])**2 + (z / r[2])**2) + 1e-6
    k1 = np.sqrt((x / r[0]**2)**2 + (y / r[1]**2)**2 + (z / r[2]**2)**2) + 1e-6
    return k0 * (k0 - 1) / k1


def cone(g, a, b, ra, rb):
    a, b = np.array(a, float), np.array(b, float); d = b - a
    t = np.clip(((g.X - a[0]) * d[0] + (g.Y - a[1]) * d[1] + (g.Z - a[2]) * d[2]) / max(d @ d, 1e-9), 0, 1)
    return np.sqrt((g.X - a[0] - t * d[0])**2 + (g.Y - a[1] - t * d[1])**2 + (g.Z - a[2] - t * d[2])**2) - (ra + (rb - ra) * t)


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1); return b * (1 - h) + a * h - k * h * (1 - h)


def smax(a, b, k): return -smin(-a, -b, k)


def chain(g, pts, rad, k=0.0):
    out = None
    for a, b, ra, rb in zip(pts[:-1], pts[1:], rad[:-1], rad[1:]):
        c = cone(g, a, b, ra, rb)
        out = c if out is None else (smin(out, c, k) if k else np.minimum(out, c))
    return out


def union(ds, k):
    out = ds[0]
    for d in ds[1:]: out = smin(out, d, k)
    return out


CY, CZ = -.0056, 1.4630   # centre de la tête (C dans build_rond.py), vérifié ci-dessous
pos = lambda l: ATT['POSITION'][np.isin(LAB, l)]
assert abs((pos([26])[:, 1].min() + pos([26])[:, 1].max()) / 2 - CZ - .012) < .002


def head(g):
    return smin(ell(g, (0, CY + .010, CZ + .035), (.196, .192, .195)), ell(g, (0, CY - .012, CZ - .085), (.176, .166, .130)), .10)


def front(x, z):   # y de la surface du visage
    lo, hi = CY - .32, CY
    for _ in range(40):
        m = (lo + hi) / 2
        if float(head(Pt(x, m, z))[0]) > 0: lo = m
        else: hi = m
    return lo


def sculpt(g, sdf, tris, cell):
    v, f, _, _ = marching_cubes(np.pad(np.clip(sdf, -3 * g.h, 3 * g.h).astype(np.float32), 1, constant_values=3 * g.h), 0.0)
    v = (v - 1) * g.h + g.lo
    me = bpy.data.meshes.new('p'); me.from_pydata(v.tolist(), [], f.tolist())
    bm = bmesh.new(); bm.from_mesh(me)
    for _ in range(3): bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new('p', me); bpy.context.scene.collection.objects.link(ob)
    if len(f) > tris:
        m = ob.modifiers.new('d', 'DECIMATE'); m.ratio = tris / len(f); m.use_collapse_triangulate = True
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
    ev.calc_loop_triangles()
    V = np.array([x.co[:] for x in ev.vertices]); N = np.array([x.normal[:] for x in ev.vertices])
    F = np.array([t.vertices[:] for t in ev.loop_triangles])
    bpy.data.objects.remove(ob)
    return V, N, F, cell


# ---------------------------------------------------------------- pièces
PIECES = {}   # nom -> (attributs glTF, triangles)
TODO = {}     # nom -> [(sommets, normales, triangles, case)]
def add(name, *parts): TODO[name] = parts


G = Grid((-.34, CY - .40, CZ - .36), (.34, CY + .36, CZ + .36), .0065)
H = head(G)
X, Y, Z = G.X, G.Y - CY, G.Z - CZ          # centrés sur la tête
AX = np.abs(X)
ears = np.minimum(ell(G, (.205, CY + .010, CZ - .037), (.042, .054, .062)), ell(G, (-.205, CY + .010, CZ - .037), (.042, .054, .062)))
plane = Z - .128 + Y * .10                 # bord de la casquette : dedans si > 0
dome = smin(H - .017, ell(G, (0, CY + .012, CZ + .105), (.190, .190, .168)), .05)


def under(hair):   # même coiffure sous un chapeau : plaquée près du bord, coupée dedans
    lim = H - .013 - np.maximum(0, -plane - .012) * 2.2
    return smax(smax(hair, lim, .010), plane - .035, .004)


def scalp(th, fx=.105, back=-.11):   # calotte d'épaisseur th ; fx : hauteur de la lisière au front
    line = -(Y - .030 + .125 * np.clip((Z + .010) / .06, 0, 1) + .30 * np.clip((Z - fx + .035) / .05, 0, 1))
    d = smax(H - th, line, .018)
    d = smax(d, back - Z, .03)
    return smax(d, -ears, .008)


def side(k, a, b, ra, rb): return cone(G, (k * a[0], CY + a[1], CZ + a[2]), (k * b[0], CY + b[1], CZ + b[2]), ra, rb)
def ball(c, r): return ell(G, (c[0], CY + c[1], CZ + c[2]), r if isinstance(r, tuple) else (r, r, r))
def locks(pts, r0, r1):   # mèche courbe
    n = len(pts); return chain(G, [(p[0], CY + p[1], CZ + p[2]) for p in pts], [r0 + (r1 - r0) * i / (n - 1) for i in range(n)], .008)


def hair(name, full, tris=2600, low=None, low_tris=1900):
    add('cheveux_' + name, sculpt(G, full, tris, 'cheveux'))
    add('cheveux_%s_bas' % name, sculpt(G, under(full if low is None else low), low_tris, 'cheveux'))


burns = union([side(k, (.184, -.045, .09), (.186, -.046, -.030), .030, .014) for k in (1, -1)], .01)
nape = lambda d, r=.040: union([d] + [ball((x, .155 * math.sqrt(max(0, 1 - (x / .19)**2)), z), (r * .85, .036, r * 1.1))
                                      for x, z in ((-.11, -.085), (-.058, -.105), (0, -.114), (.058, -.105), (.11, -.085))], .014)
base = smax(smin(nape(scalp(.024)), burns, .014), -ears, .008)

# Classique : celle du golfeur de départ, avec un dessus complet quand il est nu-tête (raie de côté, mèches balayées)
def sweep(n, x0, x1, top, r, lean, drop=.0):
    out = []
    for i in range(n):
        u = i / (n - 1); x = x0 + (x1 - x0) * u
        p = [(x * .55 + .01, .03, top), (x * .9, -.085, top - .012), (x + lean * .6, -.168 + abs(x) * .28, .128), (x + lean, -.178 + abs(x + lean) * .42, .094 - drop)]
        out.append(chain(G, [(a, CY + b, CZ + c) for a, b, c in p], [r * .3, r * .9, r * .85, r * .38], .012))
    return union(out, .016)
d = smin(base, sweep(6, -.110, .135, .196, .040, -.045), .03)
hair('classique', d, 3000)
del TODO['cheveux_classique_bas']
# Ras : une ombre de cheveux
d = smax(scalp(.0095, .118, -.10), -ears, .006)
hair('ras', d, 1500, None, 1100)
# En pics
sp = []
for i, (x, y, z, dx, dy, dz) in enumerate([(-.10, -.10, .155, -.045, -.070, .055), (-.035, -.135, .165, -.015, -.085, .065), (.035, -.135, .165, .02, -.085, .065), (.10, -.10, .155, .05, -.065, .055),
        (-.08, -.02, .195, -.045, -.035, .085), (0, -.05, .205, .0, -.055, .095), (.08, -.02, .195, .05, -.03, .085), (-.10, .07, .165, -.06, .035, .075), (0, .05, .205, .0, .02, .095), (.10, .07, .165, .06, .035, .075),
        (-.05, .13, .13, -.03, .075, .06), (.05, .13, .13, .03, .075, .06)]):
    sp.append(locks([(x, y, z), (x + dx * .6, y + dy * .6, z + dz * .7), (x + dx, y + dy, z + dz)], .050, .006))
hair('pics', smin(base, union(sp, .02), .02), 3200, base)
# Bouclé : grosses boucles rondes
rng = np.random.default_rng(5); cur = [scalp(.030)]
n = 110
for i in range(n):
    z = 1 - 2 * (i + .5) / n; a = i * 2.399963; r = math.sqrt(1 - z * z)
    p = np.array((r * math.cos(a), r * math.sin(a), z)); q = p * (.212, .205, .205) + (0, .008, .040)
    if q[2] < -.105 or (q[1] < -.02 and q[2] < .135 - .03 * (abs(q[0]) > .12) and q[1] < .0) or (abs(q[0]) > .10 and q[2] < .03 and q[1] < .085): continue
    cur.append(ball(q, .046 + .008 * rng.random()))
d = smax(union(cur, .006), -ears, .006); hair('boucle', d, 5200, d, 2600)
# Mi-long ondulé : couvre les oreilles jusqu'à la mâchoire
def mane(bottom, out, waves):
    w = .006 * np.sin((G.Z - CZ) * waves + np.arctan2(Y, X) * 3)
    col = smax(ell(G, (0, CY + .030, CZ - .02), (.196 + out, .196 + out, .26)) + w, bottom - Z, .035)
    jaw = .9 * np.maximum(0, -.05 - Z)   # s'ouvre vers l'arrière sous la mâchoire
    col = smax(col, -(Y + .045 - jaw + .10 * np.clip((Z - .03) / .08, 0, 1)), .025)
    d = smax(smin(col, H - .026 + 3 * np.maximum(0, -(Y + .045 + .32 * np.clip((Z - .07) / .05, 0, 1))), .02), -(H + .012), .006)
    return smax(smax(d, bottom - Z, .02), np.minimum(.03, jaw - .045 - Y) - .3 * np.maximum(0, Z + .05), .012)
d = smin(mane(-.165, .022, 48), sweep(6, .125, -.110, .196, .042, .045), .03); hair('milong', d, 3600, mane(-.165, .022, 48), 2600)
# Long : jusqu'aux épaules, derrière
back = smax(ell(G, (0, CY + .105, CZ - .10), (.170, .105, .215)) + .005 * np.sin(X * 95), -.285 - Z, .03)
d0 = smin(mane(-.13, .016, 20), back, .04)
fr = union([sweep(3, .02, .115, .196, .042, .050, .020), sweep(3, -.02, -.115, .196, .042, -.050, .020)], .012)
hair('long', smin(d0, fr, .03), 3600, d0, 2800)
# Tirés : base lisse des trois coiffures attachées
slick = smax(smin(scalp(.019, .118, -.105), burns + .008, .012), -ears, .008)
pony = union([ball((0, .215, .010), .036), locks([(0, .215, .010), (0, .285, -.020), (0, .305, -.100), (0, .275, -.185), (0, .285, -.235)], .046, .012),
              locks([(0, .215, .010), (.012, .275, -.05), (.01, .28, -.13)], .05, .04)], .03)
fringe = sweep(5, -.08, .125, .196, .036, -.055)
d = smin(slick, pony, .012); hair('queue', smin(d, fringe, .03), 3200, d, 2400)
TODO['cheveux_queue'] += (sculpt(G, ell(G, (0, CY + .212, CZ + .010), (.046, .018, .046)), 260, 'visiere'),)
TODO['cheveux_queue_bas'] += (TODO['cheveux_queue'][1],)
# Chignon, bas sur la nuque
bun = union([ball((0, .225, -.040), (.070, .060, .066)), ball((.022, .245, -.020), .044), ball((-.020, .245, -.060), .044)], .010)
d = smin(slick, bun, .008); hair('chignon', smin(d, sweep(5, .08, -.125, .196, .036, .055), .018), 3000, d, 2200)
# Tresses de chaque côté
br = []
for k in (1, -1):
    for i in range(7):
        br.append(ball((k * (.196 + .010 * math.sin(i * .7) + .004 * (-1)**i), .085 - .008 * i, -.085 - .030 * i), (.030 - .0015 * i, .029 - .0015 * i, .024)))
d = smin(slick, union(br, .005), .010); hair('tresses', smin(d, fr, .018), 3800, d, 3000)
ties = [ball((k * .2, .036, -.285), (.024, .024, .012)) for k in (1, -1)]
ties = sculpt(G, np.minimum(*ties), 200, 'visiere')
tips = sculpt(G, np.minimum(*[ball((k * .2, .034, -.308), (.018, .018, .022)) for k in (1, -1)]), 200, 'cheveux')
for n_ in ('cheveux_tresses', 'cheveux_tresses_bas'): TODO[n_] += (ties, tips)
# Dessus de tête, pour la visière ouverte
add('cheveux_dessus', sculpt(G, smax(smin(H - .024, ball((0, .012, .105), (.182, .182, .150)), .04) + .004 * np.sin(X * 90 + Y * 30), -(plane - .004), .008), 1100, 'cheveux'))

# ---- chapeaux
ang = np.arctan2(Y - .01, X); rd = np.sqrt(X**2 + (Y - .01)**2)
rim = lambda th, lo, hi: smax(smax(dome - th, np.abs(plane - (lo + hi) / 2) - (hi - lo) / 2, .005), -(dome + .010), .004)
def brim(yc, sgn, z0):   # visière de casquette ; sgn = -1 devant, 1 derrière
    zz = Z - z0 + 1.15 * X**2 + sgn * (Y - yc) * .16
    return smax((np.sqrt((X / .168)**2 + ((Y - yc) / .165)**2) - 1) * .165, np.abs(zz) - .0095, .010)
seam = np.abs(np.sin(ang * 3)) * rd / 3
crown = smax(dome, -plane, .010) + .0045 * np.exp(-(seam / .0045)**2) * np.clip(rd / .03, 0, 1)
knob = sculpt(G, ball((0, .012, .274), (.022, .022, .013)), 160, 'visiere')
hole = np.sqrt(X**2 + (Z - .150)**2) - .046                        # ouverture et sangle, devant
add('chapeau_envers', sculpt(G, smax(crown, -np.maximum(hole, Y), .006), 2400, 'chapeau'), sculpt(G, rim(.004, -.003, .023), 900, 'visiere'),
    sculpt(G, brim(.182, 1, .118), 900, 'visiere'), knob, sculpt(G, smax(smax(smax(H - .021, np.abs(plane - .012) - .012, .004), Y, .005), -(H - .006), .003), 500, 'visiere'))
add('chapeau_visiere', sculpt(G, smax(smax(smin(H - .024, dome - .006, .01), np.abs(plane - .030) - .032, .010), -(dome + .008), .004), 1500, 'chapeau'),
    sculpt(G, brim(-.165, -1, .150), 1000, 'visiere'))
def skirt(w, slope, lift=.0, th=.0085):   # bord qui fait le tour
    r = np.sqrt((X / 1.0)**2 + ((Y - .008) / .98)**2)
    zz = Z - .132 + Y * .10 - lift + slope * (r - .195)
    return smax(smax(np.abs(zz) - th, r - .195 - w, .010), .175 - r, .004)
bob = smax(smin(dome - .004, ball((0, .012, .150), (.176, .176, .118)), .03), -plane + .002, .012)
add('chapeau_bob', sculpt(G, bob, 2000, 'chapeau'), sculpt(G, skirt(.060, 1.05), 1700, 'chapeau'), sculpt(G, rim(.0085, .004, .032), 900, 'visiere'))
straw = smax(smin(dome - .004, ball((0, .012, .160), (.165, .168, .125)), .03), -plane, .012) + .0016 * np.sin(Z * 420)
wave = skirt(.125, .12 + .10 * np.cos(ang * 2), .004) + .0014 * np.sin(rd * 420)
add('chapeau_paille', sculpt(G, straw, 2000, 'chapeau'), sculpt(G, wave, 2400, 'chapeau'), sculpt(G, rim(.0095, .004, .040), 900, 'visiere'))
flat = smin(smax(dome - .002, -plane, .01), smax(ball((0, .012, .175), (.232, .236, .088)), -plane - .010, .02), .03) + .004 * np.exp(-(np.abs(np.sin(ang * 4)) * rd / 4 / .005)**2) * np.clip(rd / .03, 0, 1)
g2 = brim(-.140, -1, .146)
add('chapeau_gavroche', sculpt(G, flat, 3000, 'chapeau'), sculpt(G, g2, 800, 'visiere'), sculpt(G, ball((0, .012, .262), (.022, .022, .014)), 160, 'visiere'))
rib = .0045 * np.abs(np.sin(ang * 13))
tq = smax(smin(dome - .006, ball((0, .020, .150), (.170, .172, .165)), .05), -plane, .01) + rib * np.clip(rd / .06, 0, 1)
cuff = smax(smax(dome - .019, np.abs(plane - .020) - .034, .014), -(dome + .006), .006) + .006 * np.abs(np.sin(ang * 16))
Gp = Grid((-.08, CY - .06, CZ + .26), (.08, CY + .10, CZ + .42), .005)
pom = ell(Gp, (0, CY + .020, CZ + .335), (.052, .052, .050)) + .007 * np.sin(Gp.X * 130) * np.sin((Gp.Y - CY) * 130) * np.sin((Gp.Z - CZ) * 130)
add('chapeau_tuque', sculpt(G, tq, 2600, 'chapeau'), sculpt(G, cuff, 2200, 'visiere'), sculpt(Gp, pom, 700, 'visiere'))

# ---- lunettes, bijoux
Gf = Grid((-.24, CY - .27, CZ - .10), (.24, CY + .06, CZ + .10), .0036)
fx, fz = np.abs(Gf.X) - .072, Gf.Z - CZ - .008
fy = Gf.Y - CY + .214 - .9 * np.maximum(np.abs(Gf.X) - .03, 0)**2 * 3      # monture un peu galbée
arms = union([chain(Gf, [(k * .125, CY - .185, CZ + .020), (k * .180, CY - .112, CZ + .018), (k * .209, CY - .030, CZ + .012), (k * .211, CY + .020, CZ - .002)], [.0062] * 4) for k in (1, -1)], .004)
bridge = smax(np.sqrt((Gf.Z - CZ - .018)**2 + fy**2) - .0062, np.abs(Gf.X) - .030, .003)
def frame(shape, r=.0064): return union([np.sqrt(shape**2 + fy**2) - r, bridge, arms], .004)
def rrect(w, h, r): qx, qz = np.abs(fx) - w + r, np.abs(fz) - h + r; return np.sqrt(np.maximum(qx, 0)**2 + np.maximum(qz, 0)**2) + np.minimum(np.maximum(qx, qz), 0) - r
add('lunettes_rondes', sculpt(Gf, frame(np.sqrt(fx**2 + fz**2) - .054), 2200, 'monture'))
add('lunettes_carrees', sculpt(Gf, frame(rrect(.056, .040, .016), .0072), 2200, 'monture'))
sh = rrect(.058, .046 - .010 * np.clip(-fx / .05, 0, 1), .028)
add('lunettes_soleil', sculpt(Gf, frame(sh, .0070), 2000, 'monture'), sculpt(Gf, smax(sh, np.abs(fy) - .0048, .004), 700, 'verre'))
Ge = Grid((-.25, CY - .04, CZ - .13), (.25, CY + .06, CZ - .05), .004)
add('boucles', sculpt(Ge, np.minimum(*[ell(Ge, (k * .213, CY + .008, CZ - .092), (.0125,) * 3) for k in (1, -1)]), 300, 'bijou'))

# ---- barbes
Gb = Grid((-.24, CY - .27, CZ - .27), (.24, CY + .08, CZ + .03), .0045)
Hb = head(Gb); bx, bz = np.abs(Gb.X), Gb.Z - CZ
def strokes(pts, rad, off=-.002): return chain(Gb, [(x, front(x, CZ + z) + off, CZ + z) for x, z in pts], rad)
mo = union([strokes([(k * .004, -.100), (k * .030, -.100), (k * .060, -.110), (k * .084, -.098)], [.017, .018, .013, .005]) for k in (1, -1)], .008)
mouth = np.sqrt((Gb.X / .078)**2 + ((bz + .126) / .030)**2) - 1
goat = smax(Hb - .020, (np.sqrt((Gb.X / .050)**2 + ((bz + .190) / .040)**2) - 1) * .04, .012)
full = smax(Hb - .019, smax(bz + .066 - .07 * np.clip((bx - .10) / .06, 0, 1) - .09 * np.clip((Gb.Y - CY + .12) / .08, 0, 1), -.245 - bz, .01), .014)
full = smax(full, -(np.minimum(mouth, 1) * .030), .008)
full = smax(full, Gb.Y - CY - .002, .02)
add('barbe_moustache', sculpt(Gb, mo, 700, 'barbe'))
add('barbe_bouc', sculpt(Gb, goat, 700, 'barbe'))
add('barbe_bouc_moustache', sculpt(Gb, goat, 700, 'barbe'), sculpt(Gb, mo, 700, 'barbe'))
add('barbe_pleine', sculpt(Gb, full, 2400, 'barbe'), sculpt(Gb, mo, 700, 'barbe'))

# ---- expressions : sourcils et bouches
Gs = Grid((-.15, CY - .24, CZ + .03), (.15, CY - .09, CZ + .15), .0032)
def brow(k, h0, h1, arch, r=.0135, x0=.028, x1=.116):   # hauteurs à l'intérieur et à l'extérieur
    p, q = [], []
    for i in range(9):
        u = i / 8; x = k * (x0 + (x1 - x0) * u); z = CZ + h0 + (h1 - h0) * u + arch * math.sin(math.pi * u)
        p.append((x, front(x, z) - .004, z)); q.append(r * (1 - .5 * u * u))
    return chain(Gs, p, q)
add('sourcils_concentre', sculpt(Gs, np.minimum(brow(1, .074, .102, .006, .0145), brow(-1, .074, .102, .006, .0145)), 600, 'sourcils'))
add('sourcils_taquin', sculpt(Gs, np.minimum(brow(1, .108, .104, .020), brow(-1, .082, .092, .005)), 600, 'sourcils'))
add('sourcils_fins', sculpt(Gs, np.minimum(brow(1, .096, .094, .018, .0080), brow(-1, .096, .094, .018, .0080)), 500, 'sourcils'))
Gm = Grid((-.11, CY - .24, CZ - .20), (.11, CY - .08, CZ - .07), .0028)
def line(f, x0, x1, r=.0062):
    p = []
    for i in range(15):
        u = i / 14; x = x0 + (x1 - x0) * u; z = CZ + f(u * 2 - 1); p.append((x, front(x, z) + .001, z))
    return chain(Gm, p, [r * (1 - .35 * abs(i / 7 - 1)**3) for i in range(15)])
add('bouche_droite', sculpt(Gm, line(lambda u: -.128 - .003 * u * u, -.040, .040), 260, 'bouche'))
add('bouche_coin', sculpt(Gm, line(lambda u: -.134 + .016 * max(0, u + .35)**2, -.040, .066), 280, 'bouche'))
add('bouche_levres', sculpt(Gm, line(lambda u: -.135 + .018 * u * u, -.046, .046, .0095), 400, 'levre'))
mx, mz = Gm.X / .064, Gm.Z - CZ + .112 - .012 * (Gm.X / .064)**2
Hm = head(Gm)
smile = np.maximum(mz, (np.sqrt(mx**2 + (np.minimum(mz, 0) / .052)**2) - 1) * .045)
add('bouche_rire', sculpt(Gm, smax(np.maximum(Hm - .0035, smile), -(Hm + .010), .003), 500, 'bouche'),
    sculpt(Gm, smax(np.maximum(Hm - .0060, np.maximum(smile + .005, -mz - .018)), -(Hm + .010), .002), 300, 'dents'))
# cils : trois pointes au coin de chaque œil
Gl = Grid((-.17, CY - .235, CZ + .02), (.17, CY - .09, CZ + .11), .0030)
ci = []
for k in (1, -1):
    for x, z, dx, dz in ((.096, .050, .022, .020), (.104, .040, .026, .010), (.084, .058, .014, .026)):
        a = (k * x, front(k * x, CZ + z) - .012, CZ + z); b = (k * (x + dx), front(k * (x + dx), CZ + z + dz) - .012, CZ + z + dz)
        ci.append(cone(Gl, a, b, .0058, .0026))
add('cils', sculpt(Gl, union(ci, .002), 420, 'paupiere'))
Gt = Grid((-.16, CY - .22, CZ - .10), (.16, CY - .08, CZ - .02), .0024)
fr_ = [ell(Gt, (k * x, front(x, CZ + z) + .0015, CZ + z), (.0062, .0040, .0055)) for k in (1, -1) for x, z in ((.080, -.050), (.100, -.056), (.120, -.048), (.090, -.070), (.112, -.072))]
add('taches', sculpt(Gt, union(fr_, .0005), 600, 'taches'))

# ---------------------------------------------------------------- ombrage doux par sommet (occultation), comme build_rond.py
to_b = lambda p: np.c_[p[:, 0], -p[:, 2], p[:, 1]]     # glTF -> Blender
to_g = lambda p: np.c_[p[:, 0], p[:, 2], -p[:, 1]]
dirs = np.random.default_rng(3).normal(size=(40, 3)); dirs /= np.linalg.norm(dirs, axis=1)[:, None]
dirs = [Vector(x) for x in dirs]
body_at, body_f = take([0, 4, 24, 25]); BV, BF = to_b(body_at['POSITION']), body_f


def shade(V, N, F, occ_v, occ_f):
    bvh = BVHTree.FromPolygons([tuple(v) for v in occ_v], [tuple(map(int, f)) for f in occ_f])
    ao = np.ones(len(V))
    for i in range(len(V)):
        n = Vector(N[i]); o = Vector(V[i]) + n * .006; hit = tot = 0.0
        for r in dirs:
            c = r.dot(n)
            if c < 0: r, c = -r, -c
            tot += c; h = bvh.ray_cast(o, r, .16)
            if h[0] is not None: hit += c * (1 - h[3] / .16)
        ao[i] = 1 - .62 * hit / tot
    e = np.r_[F[:, :2], F[:, 1:], F[:, [2, 0]]]; deg = np.bincount(e.ravel(), minlength=len(V))
    for _ in range(6):
        s = np.bincount(e[:, 0], ao[e[:, 1]], len(V)) + np.bincount(e[:, 1], ao[e[:, 0]], len(V)); ao = .4 * ao + .6 * s / np.maximum(deg, 1)
    return np.c_[ao**.75, ao, ao, np.ones(len(V))]


def static(at): return {k: v for k, v in at.items() if k in ('POSITION', 'NORMAL', 'TEXCOORD_0', 'COLOR_0')}


for name, parts in TODO.items():
    V = np.concatenate([p[0] for p in parts]); N = np.concatenate([p[1] for p in parts])
    off = np.cumsum([0] + [len(p[0]) for p in parts]); F = np.concatenate([p[2] + o for p, o in zip(parts, off)])
    flat_ = name.startswith(('bouche', 'taches', 'cils'))
    col = np.ones((len(V), 4)) if flat_ else shade(V, N, F, np.r_[BV, V], np.r_[BF, F + len(BV)])
    uv = np.concatenate([np.tile(uv_of(p[3]), (len(p[0]), 1)) for p in parts])
    PIECES[name] = ({'POSITION': to_g(V).astype('<f4'), 'NORMAL': to_g(N).astype('<f4'), 'TEXCOORD_0': uv.astype('<f4'), 'COLOR_0': col.astype('<f4')}, F)
# Pièces d'origine, telles quelles
for name, labels in {'tete': [24], 'yeux': [26, 27, 28, 29, 30, 32, 33, 34, 35, 36], 'sourcils_doux': [31, 37], 'bouche_sourire': [38],
                     'cheveux_classique_bas': [39, 40], 'chapeau_casquette': [41, 42, 43, 44, 45, 46]}.items():
    at, idx = take(labels); PIECES[name] = (static(at), idx)
# La tête sans l'ombre peinte de la casquette et des cheveux d'origine, pour les autres coiffures ; joues rosées comme l'original
at, idx = take([24]); at = static(at); v, n_ = to_b(at['POSITION']), to_b(at['NORMAL'])
col = shade(v, n_, idx, BV, BF)
q = ((np.abs(v[:, 0]) - .112) / .046)**2 + ((v[:, 2] - CZ + .070) / .036)**2
e = .34 * np.exp(-q) + .22 * np.exp(-((v[:, 0] / .035)**2 + ((v[:, 2] - CZ + .048) / .03)**2)) * (v[:, 1] < CY - .215)
e *= (v[:, 2] > CZ - .2) & (v[:, 1] < CY - .05)
col[:, 1] *= 1 - e; col[:, 2] *= 1 - e * .9
PIECES['tete_nue'] = ({**at, 'COLOR_0': col.astype('<f4')}, idx)

save_body()
g = Glb({'asset': {'version': '2.0', 'generator': 'golfeur3/pieces.py'}, 'scene': 0, 'scenes': [{'nodes': []}], 'nodes': [], 'meshes': [], 'accessors': [], 'bufferViews': []})
for name, (at, idx) in sorted(PIECES.items()):
    g.js['scenes'][0]['nodes'].append(len(g.js['nodes'])); g.js['nodes'].append({'name': name, 'mesh': len(g.js['meshes'])})
    g.js['meshes'].append({'name': name, 'primitives': [primitive(g, at, idx)]})
    print('%-26s %5d sommets %5d triangles' % (name, len(at['POSITION']), len(idx)))
g.save(OUT_PIECES)
