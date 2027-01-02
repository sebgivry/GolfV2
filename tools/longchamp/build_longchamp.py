"""Construit le parcours Longchamp (Sherbrooke) pour le jeu, à partir de données ouvertes.

Sources (dans tools/longchamp/source/) :
  - osm_longchamp.json : OpenStreetMap (© contributeurs OpenStreetMap, licence ODbL 1.0).
    Greens, drapeaux (numérotés), fosses de sable, étangs, ruisseaux, arbres, boisés, limite du club.
  - srtm30m.json : altitude SRTM 30 m (NASA, domaine public), via api.opentopodata.org.
  - La carte de pointage (normales, verges des départs blancs et bleus) : publique.

  - LiDAR du Québec (MRNF, licence CC-BY 4.0) : hauteur de canopée (couloirs des trous, arbres) et
    altitude du terrain (voir lidar_routing.py).

OpenStreetMap n'a pas les départs ni les allées de ce club. Le script suit les couloirs sans arbres du
LiDAR : chaque départ est placé près du green précédent, à la distance de la carte de pointage mesurée
le long du couloir, et l'allée suit l'axe du couloir (doglegs compris). Sans LiDAR, il revient à des
allées droites (place_tees, make_fairways).

Sortie (data/longchamp/) :
  - course.json : les 18 trous (normale, longueur, départ, green, eau, limites, arbres, relief);
  - trou_NN_carte.bin (image PNG; extension .bin pour que Godot exporte le fichier tel quel) : distances signées (m) à l'allée (R), au sable (V), à l'eau (B), aux autres greens (A);
  - trou_NN_ombre.bin (image PNG, 1 m par pixel) : éclairage précalculé des arbres. R = ombre portée
    par le soleil du jeu (au-delà de la portée des ombres en temps réel), V = occlusion au pied des arbres;
  - trou_NN_green.bin (image PNG) : distance signée au bord du green du trou;
  - trou_NN_pente.bin (image PNG, 0,5 m par pixel) : altitude du green et de ses abords, au millimètre
    (R = octet fort, V = octet faible, 32768 = altitude de référence du green) : vraies pentes du LiDAR;
  - trou_NN_relief.bin (image PNG, 2 m par pixel) : relief du trou, au centimètre (R fort, V faible).

Le contour de chaque green part d'OpenStreetMap, puis il est recalé sur le plateau du green que le LiDAR
montre (zone de faible pente entourée des talus), quand les deux concordent.

Lancer (Python 3, numpy, scipy, shapely, pillow) :
    python3 tools/longchamp/build_longchamp.py
"""
import json
import math
import os
import random

import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lidar_routing  # noqa: E402
from PIL import Image, ImageDraw
from scipy import ndimage
from shapely import affinity
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, 'source')
OUT = os.path.join(HERE, '..', '..', 'data', 'longchamp')

YD = 0.9144
# Carte de pointage publique du club (normale 72)
PAR = [5, 4, 4, 4, 5, 4, 3, 4, 4, 4, 4, 3, 5, 4, 3, 4, 3, 5]
WHITE = [466, 352, 350, 350, 495, 350, 150, 320, 350, 355, 415, 145, 470, 365, 134, 350, 132, 480]
BLUE = [473, 352, 376, 370, 520, 381, 189, 355, 368, 378, 457, 171, 498, 429, 162, 366, 173, 494]

MAP_RES = 0.5  # m par pixel de la carte des surfaces
SHADE_RES = 1.0  # m par pixel de l'éclairage précalculé
# Soleil du jeu (game/course_view.gd, set_course) : du point (-60, 45, L/2 - 50) vers (0, 0, L/2).
SUN = np.array([60.0, -45.0, 50.0]) / np.linalg.norm([60.0, -45.0, 50.0])
MAP_SIDE = 160.0  # la carte couvre x de -160 à 160 m
MAP_BACK = 60.0  # derrière le départ
MAP_FRONT = 80.0  # derrière le green
SDF_SCALE = 8.0  # 1 m = 8 niveaux : ±16 m
GREEN_RES = 0.125
GREEN_SCALE = 16.0  # ±8 m
GREEN_PAD = 4.0  # marge autour du green, dans le rectangle du green
H_STEP = 2.0  # maille du relief (m)
GP_RES = 0.5  # maille de l'altitude du green (m)
PIN_MARGIN = 6.0 * 0.3048 + 0.3  # règle des 6 pi, avec une petite marge

with open(os.path.join(SRC, 'srtm30m.json')) as f:
    SRTM = json.load(f)
LAT0, LON0 = SRTM['lat0'], SRTM['lon0']
KX = 111320 * math.cos(math.radians(LAT0))
KY = 110574.0


def xy(n):
    return ((n['lon'] - LON0) * KX, (n['lat'] - LAT0) * KY)


def load_osm():
    with open(os.path.join(SRC, 'osm_longchamp.json')) as f:
        els = json.load(f)['elements']
    N = {e['id']: e for e in els if e['type'] == 'node'}
    W = {e['id']: e for e in els if e['type'] == 'way'}
    R = {e['id']: e for e in els if e['type'] == 'relation'}
    return N, W, R


def way_pts(N, w):
    return [xy(N[i]) for i in w['nodes'] if i in N]


def rel_rings(N, W, r, role):
    segs = [list(W[m['ref']]['nodes']) for m in r['members']
            if m['type'] == 'way' and m['role'] == role and m['ref'] in W]
    rings = []
    while segs:
        cur = segs.pop(0)
        changed = True
        while cur[0] != cur[-1] and changed:
            changed = False
            for s in segs:
                if s[0] == cur[-1]:
                    cur += s[1:]
                elif s[-1] == cur[-1]:
                    cur += s[::-1][1:]
                else:
                    continue
                segs.remove(s)
                changed = True
                break
        pts = [xy(N[i]) for i in cur if i in N]
        if len(pts) > 3:
            rings.append(pts)
    return rings


def gather():
    N, W, R = load_osm()
    g = {'pins': {}, 'greens': [], 'bunkers': [], 'water': [], 'woods': [], 'trees': [], 'rows': [], 'streams': []}
    for n in N.values():
        t = n.get('tags', {})
        if t.get('golf') == 'pin':
            g['pins'][int(t['ref'])] = xy(n)
        elif t.get('golf') == 'clubhouse':
            g['club'] = xy(n)
        elif t.get('natural') == 'tree':
            g['trees'].append(xy(n))
    for w in W.values():
        t = w.get('tags', {})
        p = way_pts(N, w)
        if len(p) < 2:
            continue
        closed = w['nodes'][0] == w['nodes'][-1] and len(p) > 3
        if t.get('golf') == 'green' and closed:
            g['greens'].append(Polygon(p).buffer(0))
        elif t.get('golf') == 'bunker' and closed:
            g['bunkers'].append(Polygon(p).buffer(0))
        elif t.get('natural') == 'water' and closed:
            g['water'].append(Polygon(p).buffer(0))
        elif t.get('natural') in ('wood', 'scrub') and closed:
            g['woods'].append(Polygon(p).buffer(0))
        elif t.get('natural') == 'tree_row':
            g['rows'].append(LineString(p))
        elif t.get('waterway') in ('stream', 'ditch', 'drain'):
            g['streams'].append(LineString(p))
    for r in R.values():
        t = r.get('tags', {})
        outer = [Polygon(q).buffer(0) for q in rel_rings(N, W, r, 'outer')]
        inner = [Polygon(q).buffer(0) for q in rel_rings(N, W, r, 'inner')]
        if not outer:
            continue
        shape = unary_union(outer)
        if inner:
            shape = shape.difference(unary_union(inner))
        if t.get('natural') == 'water':
            g['water'].append(shape)
        elif t.get('natural') in ('wood', 'scrub'):
            g['woods'].append(shape)
        elif t.get('leisure') == 'golf_course':
            g['bound'] = shape
    # Le green de chaque trou : celui qui contient le drapeau
    g['green_of'] = {}
    for h, p in g['pins'].items():
        for gr in g['greens']:
            if gr.contains(Point(p)):
                g['green_of'][h] = gr
    assert len(g['green_of']) == 18, 'il manque des greens'
    # Les ruisseaux comptent comme de l'eau (obstacle), 1,5 m de chaque côté
    g['water_all'] = unary_union(g['water'] + [s.buffer(1.5) for s in g['streams']])
    return g


def gcen(g, h):
    c = g['green_of'][h].centroid
    return (c.x, c.y)


def place_tees(g):
    """Chaque départ : à la distance de la carte de pointage du green, le plus près possible du green
    précédent (le chemin du golfeur), dans les limites, hors de l'eau, loin des autres greens,
    et sans que la ligne départ-green croise celle d'un autre trou."""
    bound_in = g['bound'].buffer(-8)
    tees = {}
    for it in range(3):
        prev = g['club']
        for h in range(1, 19):
            gc = gcen(g, h)
            best = None
            for L in [WHITE[h - 1] * YD * f for f in (0.93, 0.97, 1.0)] + [BLUE[h - 1] * YD]:
                for k in range(180):
                    a = k * 2 * math.pi / 180
                    T = (gc[0] + L * math.cos(a), gc[1] + L * math.sin(a))
                    line = LineString([T, gc])
                    s = math.dist(T, prev) + 0.4 * abs(L - WHITE[h - 1] * YD)
                    if not bound_in.contains(Point(T)):
                        s += 2000
                    if g['water_all'].distance(Point(T)) < 10:
                        s += 2000
                    for h2, gr in g['green_of'].items():
                        if h2 != h:
                            if gr.distance(Point(T)) < 30:
                                s += 1000
                            if gr.distance(line) < 12:
                                s += 600
                    s += 3 * line.difference(g['bound']).length
                    for h2, T2 in tees.items():
                        if h2 != h and LineString([T2, gcen(g, h2)]).intersects(line):
                            s += 700
                    if best is None or s < best[0]:
                        best = (s, T)
            tees[h] = best[1]
            prev = gc
    return tees


def make_fairways(g, tees):
    """Allée droite du départ au green, de largeur qui varie doucement. Elle évite l'eau, les fosses et
    les autres greens. Normale 3 : seulement un tablier devant le green."""
    rng = random.Random(1234)
    fws = {}
    for h in range(1, 19):
        T = np.array(tees[h])
        G = np.array(gcen(g, h))
        L = float(np.linalg.norm(G - T))
        f = (G - T) / L
        parts = []
        if PAR[h - 1] == 3:
            y_start = L - 42.0
        else:
            y_start = 45.0 + rng.random() * 15.0
        ph = rng.random() * 6.28
        y = y_start
        while y <= L - 6.0:
            # plus large dans la zone d'arrivée des coups de départ (200 à 260 m)
            w = 15.0 + 2.5 * math.sin(y * 0.021 + ph) + 3.0 * math.exp(-((y - 235.0) / 45.0) ** 2)
            if PAR[h - 1] == 3:
                w = 9.0 + 3.0 * (y - y_start) / 42.0
            if y > L - 40:  # l'allée se resserre vers le green
                w = min(w, 11.0 + (L - y) * 0.15)
            c = T + f * y
            parts.append(Point(c[0], c[1]).buffer(w, 24))
            y += 4.0
        fw = unary_union(parts).buffer(4.0).buffer(-4.0)
        keep_out = [g['water_all'].buffer(3.0)] + [gr.buffer(5.0) for h2, gr in g['green_of'].items() if h2 != h]
        fw = fw.difference(unary_union(keep_out)).intersection(g['bound'].buffer(-3))
        fws[h] = fw.buffer(1.5).buffer(-1.5)
    return fws


def make_path_fairways(g, routes, lid):
    """Allée le long de l'axe du couloir (LiDAR), de largeur qui varie doucement, dans le couloir."""
    rng = random.Random(1234)
    fws = {}
    for h in range(1, 19):
        pts = routes[h][1]
        line = LineString(pts)
        L = line.length
        y_start = L - 42.0 if PAR[h - 1] == 3 else 45.0 + rng.random() * 15.0
        ph = rng.random() * 6.28
        parts = []
        s = y_start
        while s <= L - 6.0:
            w = 15.0 + 2.5 * math.sin(s * 0.021 + ph) + 3.0 * math.exp(-((s - 235.0) / 45.0) ** 2)
            if PAR[h - 1] == 3:
                w = 9.0 + 3.0 * (s - y_start) / 42.0
            if s > L - 40:
                w = min(w, 11.0 + (L - s) * 0.15)
            c = line.interpolate(s)
            parts.append(c.buffer(w, 24))
            s += 3.0
        fw = unary_union(parts).buffer(4.0).buffer(-4.0)
        keep_out = [g['water_all'].buffer(3.0)] + [gr.buffer(5.0) for h2, gr in g['green_of'].items() if h2 != h]
        fws[h] = fw.difference(unary_union(keep_out)).intersection(g['bound'].buffer(-3)).buffer(1.5).buffer(-1.5)
    return fws


def canopy_trees(lid, g):
    """Arbres là où le LiDAR voit de la canopée : 1 arbre par case de 8 m couverte aux deux tiers,
    seulement à moins de 22 m d'un couloir ouvert (l'intérieur d'un bois ne se voit pas)."""
    rng = random.Random(7)
    edge = ndimage.distance_transform_edt(~lid.open) * lid.rx
    cov = ndimage.uniform_filter(lid.canopy.astype(float), size=7)
    trees = list(g['trees'])
    cell = 8.0
    y = lid.y0 + cell / 2
    while y < lid.y1:
        x = lid.x0 + cell / 2
        while x < lid.x1:
            px, py = x + rng.uniform(-2.5, 2.5), y + rng.uniform(-2.5, 2.5)
            i, j = lid.pix(px, py)
            i, j = int(round(i)), int(round(j))
            if 0 <= i < lid.nx and 0 <= j < lid.ny and cov[j, i] > 0.66 and edge[j, i] < 22.0:
                trees.append((px, py))
            x += cell
        y += cell
    return trees


def lidar_trees(lid, g):
    """Les vrais arbres, un par un, d'après le modèle de hauteur de canopée du LiDAR (lidar_mhc1m.png,
    hauteur × 5) : sommet de chaque couronne (maximum local), sa hauteur, et le rayon de la couronne
    (segmentation par bassins versants). Une couronne étroite pour sa hauteur = un conifère.
    Seulement à moins de 30 m d'un couloir ouvert (l'intérieur d'un bois ne se voit pas)."""
    from skimage.segmentation import watershed
    path = os.path.join(SRC, 'lidar_mhc1m.png')
    if not os.path.exists(path):
        return None
    h = np.array(Image.open(path), dtype=float) / 5.0
    sm = ndimage.gaussian_filter(h, 1.0)
    peaks = (sm == ndimage.maximum_filter(sm, size=5)) & (sm > 5.0)
    mk, n = ndimage.label(peaks)
    lab = watershed(-sm, mk, mask=sm > 2.5)
    area = ndimage.sum(np.ones_like(sm), lab, range(1, n + 1))
    pos = ndimage.maximum_position(sm, mk, range(1, n + 1))
    edge = ndimage.distance_transform_edt(~lid.open) * lid.rx
    out = []
    for (j, i), a in zip(pos, area):
        x, y = MNT1_X0 + i, MNT1_Y0 + j
        pi, pj = lid.pix(x, y)
        pi, pj = int(round(pi)), int(round(pj))
        if not (0 <= pi < lid.nx and 0 <= pj < lid.ny) or edge[pj, pi] > 30.0:
            continue
        ht = float(h[j, i])
        r = float(np.clip(math.sqrt(a / math.pi), 1.5, 9.0))
        out.append((float(x), float(y), ht, r, r / ht < 0.24))
    print('%d arbres du LiDAR (hauteur médiane %.0f m, %d conifères)' % (
        len(out), np.median([t[2] for t in out]), sum(t[4] for t in out)))
    return out


def shrubs(lid):
    """Arbustes : les vrais buissons du LiDAR (végétation de 0,8 à 4 m, loin des grands arbres), plus
    un sous-bois en lisière (au bord des couronnes, tous les 5 m environ), là où le LiDAR ne voit pas
    sous les arbres. [x, y, hauteur]."""
    path = os.path.join(SRC, 'lidar_mhc1m.png')
    if not os.path.exists(path):
        return []
    h = np.array(Image.open(path), dtype=float) / 5.0
    sm = ndimage.gaussian_filter(h, 0.7)
    pk = (sm == ndimage.maximum_filter(sm, size=3)) & (sm > 0.8) & (sm < 4.0)
    pk &= ndimage.maximum_filter(h, size=5) < 6.0
    out = [(MNT1_X0 + i, MNT1_Y0 + j, float(np.clip(h[j, i], 0.8, 4.0))) for j, i in zip(*np.nonzero(pk))]
    n_real = len(out)
    # Lisière : bande de 1 à 3 m sous le bord des couronnes
    canopy = sm > 5.0
    d_in = ndimage.distance_transform_edt(canopy)
    band = canopy & (d_in >= 1) & (d_in <= 3)
    rng = random.Random(11)
    jj, ii = np.nonzero(band)
    for j, i in zip(jj, ii):
        if (i * 7 + j * 13) % 34 == 0 and rng.random() < 0.9:
            out.append((MNT1_X0 + i + rng.uniform(-0.5, 0.5), MNT1_Y0 + j + rng.uniform(-0.5, 0.5), rng.uniform(1.0, 2.6)))
    print('%d arbustes (%d vus par le LiDAR, %d en lisière)' % (len(out), n_real, len(out) - n_real))
    return out


def rocks(g):
    """Roches (décor) : le long des ruisseaux et des rives d'étangs, comme dans les ruisseaux
    rocheux des Cantons-de-l'Est, et quelques blocs en lisière des boisés."""
    rng = random.Random(99)
    out = []
    for st in g['streams']:
        n = int(st.length / 9.0)
        for i in range(n):
            if rng.random() < 0.45:
                continue
            p = st.interpolate(rng.random() * st.length)
            a = rng.random() * 6.283
            d = 1.6 + rng.random() * 1.8
            out.append((p.x + math.cos(a) * d, p.y + math.sin(a) * d, 0.35 + rng.random() * 0.6))
    for w in g['water']:
        ring = w.exterior if w.geom_type == 'Polygon' else None
        if ring is None or ring.length < 30:
            continue
        for i in range(int(ring.length / 14.0)):
            if rng.random() < 0.5:
                continue
            p = ring.interpolate(rng.random() * ring.length)
            out.append((p.x + rng.uniform(-1, 1), p.y + rng.uniform(-1, 1), 0.4 + rng.random() * 0.7))
    for wd in g['woods']:
        ring = wd.exterior if wd.geom_type == 'Polygon' else None
        if ring is None:
            continue
        for i in range(int(ring.length / 60.0)):
            p = ring.interpolate(rng.random() * ring.length)
            out.append((p.x + rng.uniform(-3, 3), p.y + rng.uniform(-3, 3), 0.6 + rng.random() * 0.9))
    return out


def tee_box(T, f):
    # tertre de départ de 8 m x 12 m, aligné sur le trou (comme core/course.gd)
    r = np.array([f[1], -f[0]])
    c = [T + r * sx * 4.0 + f * sy * 6.0 for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    return Polygon(c)


def all_trees(g):
    """Arbres isolés d'OSM, alignements d'arbres (1 arbre / 7 m) et lisière des boisés (bande de 22 m,
    1 arbre / 90 m²) : l'intérieur d'un boisé ne se voit pas."""
    rng = random.Random(42)
    trees = list(g['trees'])
    for row in g['rows']:
        n = max(1, int(row.length / 7.0))
        for i in range(n + 1):
            p = row.interpolate(i / n, normalized=True)
            trees.append((p.x + rng.uniform(-1, 1), p.y + rng.uniform(-1, 1)))
    for wd in g['woods']:
        wd = wd.difference(wd.buffer(-22.0))
        x0, y0, x1, y1 = wd.bounds
        n = int(wd.area / 90.0)
        tries = 0
        while n > 0 and tries < n * 20:
            tries += 1
            p = (rng.uniform(x0, x1), rng.uniform(y0, y1))
            if wd.contains(Point(p)):
                trees.append(p)
                n -= 1
    return trees


def sdf(mask, res):
    inside = ndimage.distance_transform_edt(mask) * res
    outside = ndimage.distance_transform_edt(~mask) * res
    return np.where(mask, -(inside - 0.5 * res), outside - 0.5 * res)


SS_MAP = 4  # sur-échantillonnage des cartes de distances


def fine_sdf(mask, res, soft):
    """Distance signée (m), adoucie sur soft m (coins arrondis, bords sans marches)."""
    d = sdf(mask, res)
    return ndimage.gaussian_filter(d, soft / res) if soft > 0 else d


def raster(shapes, x0, y0, res, nx, ny, ss=1):
    """Masque des formes (coordonnées locales) sur la grille."""
    img = Image.new('L', (nx * ss, ny * ss), 0)
    d = ImageDraw.Draw(img)

    def draw(poly):
        if poly.is_empty:
            return
        if poly.geom_type in ('MultiPolygon', 'GeometryCollection'):
            for p in poly.geoms:
                draw(p)
            return
        if poly.geom_type != 'Polygon':
            return
        ext = [((x - x0) / res * ss, (y - y0) / res * ss) for x, y in poly.exterior.coords]
        d.polygon(ext, fill=255)
        for hole in poly.interiors:
            d.polygon([((x - x0) / res * ss, (y - y0) / res * ss) for x, y in hole.coords], fill=0)

    for s in shapes:
        draw(s)
    a = np.array(img) > 127
    if ss > 1:
        a = a.reshape(ny, ss, nx, ss).mean(axis=(1, 3)) > 0.5
    return a


def encode(d, scale):
    return np.clip(np.round(128 + d * scale), 0, 255).astype(np.uint8)


MNT1_X0, MNT1_Y0 = -780.0, -480.0  # coin de lidar_mnt1m.png (repère local, 1 m par pixel)


def load_mnt1():
    """MNT LiDAR à 1 m (lidar_mnt1m.png : cm au-dessus de 190 m), ou None."""
    path = os.path.join(SRC, 'lidar_mnt1m.png')
    if not os.path.exists(path):
        return None
    return np.array(Image.open(path), dtype=float) / 100.0 + 190.0


def refine_greens(g, mnt):
    """Recale chaque green d'OSM sur le plateau du green vu par le LiDAR (pente < 6 à 8 % entourée de talus)."""
    a = ndimage.gaussian_filter(mnt, 1.0)
    gy, gx = np.gradient(a)
    slope = np.hypot(gx, gy)
    for h, gr in list(g['green_of'].items()):
        if not any(_refine_green(g, h, gr, slope < lim) for lim in (0.06, 0.07, 0.08)):
            print('green %2d : contour OSM gardé' % h)


def _refine_green(g, h, gr, flat):
    from skimage import measure
    box = gr.buffer(8).bounds
    i0, j0 = int(box[0] - MNT1_X0), int(box[1] - MNT1_Y0)
    i1, j1 = int(box[2] - MNT1_X0) + 1, int(box[3] - MNT1_Y0) + 1
    jj, ii = np.mgrid[j0:j1, i0:i1]
    wx, wy = ii + MNT1_X0, jj + MNT1_Y0  # les valeurs du MNT sont à x0 + i
    allow = raster([gr.buffer(2.5)], i0 + MNT1_X0 - 0.5, j0 + MNT1_Y0 - 0.5, 1.0, i1 - i0, j1 - j0)
    core = raster([gr.buffer(-2.0)], i0 + MNT1_X0 - 0.5, j0 + MNT1_Y0 - 0.5, 1.0, i1 - i0, j1 - j0)
    m = ndimage.binary_opening(flat[j0:j1, i0:i1] & allow, iterations=2)
    lab, n = ndimage.label(m)
    if n == 0:
        return False
    best = np.argmax(ndimage.sum(core, lab, range(1, n + 1))) + 1
    m = ndimage.binary_fill_holes(lab == best)
    cs = measure.find_contours(ndimage.gaussian_filter(m.astype(float), 1.0), 0.5)
    if not cs:
        return False
    c = max(cs, key=len)
    poly = Polygon([(wx[0, 0] + q[1], wy[0, 0] + q[0]) for q in c]).buffer(0)
    poly = poly.buffer(-1.5).buffer(2.5).buffer(-1.0).simplify(0.3)  # contour adouci (ni pointes, ni creux)
    if poly.is_empty or poly.geom_type != 'Polygon':
        return False
    iou = poly.intersection(gr).area / poly.union(gr).area
    pin = Point(g['pins'][h])
    if 0.7 < poly.area / gr.area < 1.25 and iou > 0.65 and poly.contains(pin):
        g['green_of'][h] = poly
        print('green %2d recalé sur le plateau du LiDAR : %4.0f -> %4.0f m², recouvrement %.0f %%' % (
            h, gr.area, poly.area, iou * 100))
        return True
    cut = gr.intersection(poly.buffer(0.5)).buffer(-1.0).buffer(1.0)
    if poly.area > gr.area and cut.geom_type == 'Polygon' and cut.area > 0.8 * gr.area and cut.contains(pin):
        # Plateau plus grand que le green (avant-green plat) : on garde OSM, sans ses bouts sur les talus
        g['green_of'][h] = cut.simplify(0.3)
        print('green %2d : contour OSM retaillé au plateau du LiDAR : %4.0f -> %4.0f m²' % (h, gr.area, cut.area))
        return True
    return False

def detect_pads(mnt, g):
    """Tertres de départ vus par le LiDAR : petits plateaux plats, surélevés et rectangulaires, dans le club."""
    from shapely.geometry import MultiPoint
    a = ndimage.gaussian_filter(mnt, 0.8)
    gy, gx = np.gradient(a)
    hp = a - ndimage.median_filter(a, 25)
    cand = ndimage.binary_opening((np.hypot(gx, gy) < 0.035) & (hp > 0.15), iterations=2)
    lab, _ = ndimage.label(cand)
    inside = g['bound'].buffer(-3)
    pads = []
    for i, sl in enumerate(ndimage.find_objects(lab)):
        m = lab[sl] == i + 1
        area = int(m.sum())
        if area < 50 or area > 3000:
            continue
        jj, ii = np.nonzero(m)
        xs, ys = ii + sl[1].start + MNT1_X0, jj + sl[0].start + MNT1_Y0
        rect = MultiPoint(list(zip(xs.tolist(), ys.tolist()))).minimum_rotated_rectangle
        c = Point(float(xs.mean()), float(ys.mean()))
        if area / max(rect.area, 1.0) < 0.7 or not inside.contains(c) or g['water_all'].distance(c) < 3:
            continue
        if any(gr.distance(c) < 5 for gr in g['green_of'].values()):
            continue
        co = list(rect.exterior.coords)
        e1, e2 = np.subtract(co[1], co[0]), np.subtract(co[2], co[1])
        ax = e1 if np.linalg.norm(e1) >= np.linalg.norm(e2) else e2
        pads.append({'poly': rect.buffer(0.5, join_style=2), 'c': (c.x, c.y), 'axis': ax / np.linalg.norm(ax),
                     'len': float(np.linalg.norm(ax))})
    print('%d tertres de départ trouvés dans le LiDAR' % len(pads))
    return pads


def refine_bunkers(g, mnt):
    """Recale chaque fosse d'OSM sur le creux que montre le LiDAR, adoucit son contour et la tient à
    l'écart du green (collet de 1,1 m + 0,5 m)."""
    from skimage import measure
    a = ndimage.gaussian_filter(mnt, 0.6)
    hp = a - ndimage.gaussian_filter(a, 6)
    greens = unary_union(list(g['green_of'].values())).buffer(1.6)
    out, n_ok = [], 0
    for b in g['bunkers']:
        new = None
        box = b.buffer(6).bounds
        i0, j0 = int(box[0] - MNT1_X0), int(box[1] - MNT1_Y0)
        i1, j1 = int(box[2] - MNT1_X0) + 1, int(box[3] - MNT1_Y0) + 1
        if b.area > 15 and i0 > 0 and j0 > 0 and i1 < mnt.shape[1] and j1 < mnt.shape[0]:
            allow = raster([b.buffer(2.0)], i0 + MNT1_X0 - 0.5, j0 + MNT1_Y0 - 0.5, 1.0, i1 - i0, j1 - j0)
            core = raster([b.buffer(-1.0)], i0 + MNT1_X0 - 0.5, j0 + MNT1_Y0 - 0.5, 1.0, i1 - i0, j1 - j0)
            m = (hp[j0:j1, i0:i1] < -0.06) & allow
            lab, n = ndimage.label(m)
            if n and core.any():
                best = np.argmax(ndimage.sum(core, lab, range(1, n + 1))) + 1
                m = ndimage.binary_fill_holes(lab == best)
                cs = measure.find_contours(ndimage.gaussian_filter(m.astype(float), 0.8), 0.5)
                if cs:
                    c = max(cs, key=len)
                    poly = Polygon([(i0 + MNT1_X0 + q[1], j0 + MNT1_Y0 + q[0]) for q in c]).buffer(0)
                    if poly.geom_type == 'Polygon' and not poly.is_empty:
                        iou = poly.intersection(b).area / poly.union(b).area
                        if 0.6 < poly.area / b.area < 1.5 and iou > 0.5:
                            new = poly
        if new is not None:
            n_ok += 1
        else:
            new = b
        # contour doux : ni pointes ni angles (lèvre tondue en courbes)
        new = new.buffer(0.8, join_style=1).buffer(-1.6, join_style=1).buffer(0.8, join_style=1)
        new = new.difference(greens)
        if new.geom_type == 'MultiPolygon':
            new = max(new.geoms, key=lambda q: q.area)
        if new.area > 6:
            out.append(new.simplify(0.1))
    print('%d fosses sur %d recalées sur leur creux dans le LiDAR' % (n_ok, len(g['bunkers'])))
    g['bunkers'] = out


def heights_global(mnt=None, sigma=1.5):
    """Relief : LiDAR à 1 m (lissé sur sigma m), sinon LiDAR 20 m, sinon SRTM 30 m."""
    if mnt is not None:
        return ndimage.gaussian_filter(mnt, sigma), {'x0': MNT1_X0, 'y0': MNT1_Y0, 'step': 1.0}
    m = lidar_routing.load_mnt(SRC)
    if m is not None and all(v is not None for v in m['h']):
        a = np.array(m['h'], dtype=float).reshape(m['ny'], m['nx'])
        # valeurs au mètre près : on lisse un peu pour effacer les marches
        return ndimage.gaussian_filter(a, 1.0, mode='nearest'), m
    a = np.array(SRTM['h'], dtype=float).reshape(SRTM['ny'], SRTM['nx'])
    # SRTM compte aussi la hauteur des arbres : on lisse sur environ 45 m
    return ndimage.gaussian_filter(a, 1.5, mode='nearest'), SRTM


def sample_heights(hg, pts):
    a, s = hg
    cols = (pts[:, 0] - s['x0']) / s['step']
    rows = (pts[:, 1] - s['y0']) / s['step']
    return ndimage.map_coordinates(a, [rows, cols], order=3, mode='nearest')


def horizon(alt=215.0):
    """Horizon réel : pour chaque direction (tous les 2°), l'angle au-dessus de l'œil du plus haut relief
    dans trois bandes de distance (0,8-3 km, 3-10 km, 10-45 km), d'après SRTM 90 m.
    Le jeu dessine chaque bande comme une couronne de collines qui garde ces angles."""
    path = os.path.join(SRC, 'srtm90m_horizon.json')
    if not os.path.exists(path):
        return None
    with open(path) as f:
        d = json.load(f)
    eye = alt + 1.7  # altitude moyenne du club + yeux du golfeur
    R = 6371000.0
    bands = [(800, 3000), (3000, 10000), (10000, 46000)]
    nd = len(d['dist'])
    out = []
    for lo, hi in bands:
        angs = []
        for i, _a in enumerate(d['az']):
            best = -2.0
            for k, dist in enumerate(d['dist']):
                h = d['h'][i * nd + k]
                if h is None or not (lo <= dist < hi):
                    continue
                drop = dist * dist / (2 * R) * (1 - 0.13)  # courbure de la Terre et réfraction
                best = max(best, math.degrees(math.atan2(h - drop - eye, dist)))
            angs.append(round(best, 3))
        out.append({'de_m': lo, 'a_m': hi, 'angles': angs})
    return {'az_deg': d['az'], 'oeil_m': eye, 'bandes': out,
            'source': 'SRTM 90 m (NASA, domaine public)'}


def lieu(T):
    return {'depart_latlon': [round(LAT0 + T[1] / KY, 7), round(LON0 + T[0] / KX, 7)]}


def ecrire_trous(g, tees, axes, fws, trees, bushes, all_rocks, other_tees, hg, lid=None, recul=None, degage=(), lieu=lieu,
                 trous=range(1, 19)):
    """Écrit les cartes de chaque trou et rend leurs fiches (course.json). Partagé avec tools/parcours/construire.py.
    recul : m de carte derrière le départ, par trou (tertres reculés) ; degage : formes sans arbres en plus des couloirs."""
    hgg = hg  # greens : même relief (lissé sur 1,5 m : le bruit du LiDAR ferait zigzaguer la balle)
    holes = []
    for h in trous:
        T = np.array(tees[h])
        pin = np.array(g['pins'][h])
        G = np.array(gcen(g, h))
        L = float(np.linalg.norm(G - T))
        f = (G - T) / L
        # Le jeu affiche +x à la gauche de l'écran (caméra qui regarde vers +z) : x local = vers la gauche
        lft = np.array([-f[1], f[0]])
        # Passage monde -> local : x = (P - T)·lft, y = (P - T)·f
        mat = [lft[0], lft[1], f[0], f[1], -T.dot(lft), -T.dot(f)]

        def loc(shape):
            return affinity.affine_transform(shape, mat)

        def locp(p):
            q = np.array(p) - T
            return [float(q.dot(lft)), float(q.dot(f))]

        green = loc(g['green_of'][h])
        gx0, gy0, gx1, gy1 = green.bounds
        gw = math.ceil(gx1 - gx0 + 2 * GREEN_PAD)
        gh = math.ceil(gy1 - gy0 + 2 * GREEN_PAD)
        gcx = (gx0 + gx1) / 2
        gcy = (gy0 + gy1) / 2
        # Distance signée au bord du green, dans le repère du green (0..w, 0..h)
        gnx, gny = int(gw / GREEN_RES), int(gh / GREEN_RES)
        gox, goy = gcx - gw / 2, gcy - gh / 2
        gmask = raster([green], gox, goy, GREEN_RES, gnx, gny, 4)
        gsdf = sdf(gmask, GREEN_RES)
        Image.fromarray(encode(gsdf, GREEN_SCALE), 'L').save(os.path.join(OUT, 'trou_%02d_green.bin' % h), 'PNG', optimize=True)
        # Drapeau : celui d'OSM, ramené à 6 pi du bord au besoin
        pl = locp(pin)
        px, py = pl[0] - gox, pl[1] - goy
        for _ in range(200):
            i = min(max(int(px / GREEN_RES), 1), gnx - 2)
            j = min(max(int(py / GREEN_RES), 1), gny - 2)
            if gsdf[j, i] < -PIN_MARGIN:
                break
            gxd = gsdf[j, i + 1] - gsdf[j, i - 1]
            gyd = gsdf[j + 1, i] - gsdf[j - 1, i]
            n = math.hypot(gxd, gyd) or 1.0
            px -= gxd / n * 0.1
            py -= gyd / n * 0.1

        # Carte des surfaces
        back = (recul or {}).get(h, MAP_BACK)
        mx0, my0 = -MAP_SIDE, -back
        nx = int(2 * MAP_SIDE / MAP_RES)
        ny = int(math.ceil((L + back + MAP_FRONT) / MAP_RES))
        view = Polygon([(mx0 - 20, my0 - 20), (-mx0 + 20, my0 - 20), (-mx0 + 20, my0 + ny * MAP_RES + 20),
                        (mx0 - 20, my0 + ny * MAP_RES + 20)])
        fair = [loc(fws[k]) for k in fws] + [loc(other_tees[k]) for k in other_tees if k != h]
        fair = [s.intersection(view) for s in fair]
        sand = [loc(b).intersection(view) for b in g['bunkers']]
        water = loc(g['water_all']).intersection(view)
        others = [loc(gr).intersection(view) for k, gr in g['green_of'].items() if k != h]
        # Distances signées calculées sur une grille 4 fois plus fine, puis moyennées : les bords suivent
        # les vraies formes (pas les marches des pixels de 0,5 m). L'allée est en plus adoucie (tonte en courbes).
        fres, fnx, fny = MAP_RES / SS_MAP, nx * SS_MAP, ny * SS_MAP
        open_fine = None
        if lid is not None:
            # L'allée reste dans le couloir sans arbres du LiDAR (avec 2 m de marge)
            jj, ii = np.mgrid[0:fny, 0:fnx]
            lx = mx0 + (ii + 0.5) * fres
            ly = my0 + (jj + 0.5) * fres
            wx = T[0] + lft[0] * lx + f[0] * ly
            wy = T[1] + lft[1] * lx + f[1] * ly
            opn = ndimage.binary_dilation(lid.open, iterations=2)
            open_fine = lid.sample(opn, wx.ravel(), wy.ravel(), 0).reshape(fny, fnx) > 0.5
            del jj, ii, lx, ly, wx, wy
        n_fw = len(fws)
        chans = []
        for k, (shapes, soft) in enumerate(((fair[:n_fw], 1.2), (sand, 0.3), ([water], 0.5), (others, 0.25))):
            m = raster(shapes, mx0, my0, fres, fnx, fny)
            if k == 0 and open_fine is not None:
                m = ndimage.binary_opening(m & open_fine, iterations=2 * SS_MAP)
            d = fine_sdf(m, fres, soft)
            if k == 0:
                # départs (tertres) : coins nets, sans adoucir
                d = np.minimum(d, fine_sdf(raster(fair[n_fw:], mx0, my0, fres, fnx, fny), fres, 0.1))
            chans.append(encode(d.reshape(ny, SS_MAP, nx, SS_MAP).mean(axis=(1, 3)), SDF_SCALE))
        Image.fromarray(np.dstack(chans), 'RGBA').save(os.path.join(OUT, 'trou_%02d_carte.bin' % h), 'PNG', optimize=True)

        # Relief (m), maille de 2 m, au-delà de la carte pour le décor; au cm près, relatif au départ
        hx0, hy0 = -280.0, -100.0 - back
        hnx = int(560 / H_STEP) + 1
        hny = int((L + 200 - hy0) / H_STEP) + 1
        jj, ii = np.mgrid[0:hny, 0:hnx]
        lx, ly = hx0 + ii * H_STEP, hy0 + jj * H_STEP
        pts = T + lft * lx.reshape(-1, 1) + f * ly.reshape(-1, 1)
        h_tee = float(sample_heights(hg, np.array([T]))[0])
        hv = sample_heights(hg, pts).reshape(hny, hnx) - h_tee
        hmin = math.floor(hv.min() * 100) / 100
        hcm = np.clip(np.round((hv - hmin) * 100), 0, 65535).astype(np.int64)
        Image.fromarray(np.dstack([hcm >> 8, hcm & 255, np.zeros_like(hcm)]).astype(np.uint8), 'RGB').save(
            os.path.join(OUT, 'trou_%02d_relief.bin' % h), 'PNG', optimize=True)

        # Altitude du green et de ses abords (0,5 m, au mm), relative à son centre
        gpx, gpy = int(round(gw / GP_RES)) + 1, int(round(gh / GP_RES)) + 1
        jj, ii = np.mgrid[0:gpy, 0:gpx]
        lx, ly = gox + ii * GP_RES, goy + jj * GP_RES
        gh_abs = sample_heights(hgg, T + lft * lx.reshape(-1, 1) + f * ly.reshape(-1, 1)).reshape(gpy, gpx) - h_tee
        g_ref = round(float(sample_heights(hgg, np.array([T + lft * gcx + f * gcy]))[0]) - h_tee, 3)
        gmm = np.clip(np.round((gh_abs - g_ref) * 1000) + 32768, 0, 65535).astype(np.int64)
        Image.fromarray(np.dstack([gmm >> 8, gmm & 255, np.zeros_like(gmm)]).astype(np.uint8), 'RGB').save(
            os.path.join(OUT, 'trou_%02d_pente.bin' % h), 'PNG', optimize=True)

        # Eau à dessiner : chaque plan d'eau (polygone local simplifié)
        ponds = []
        wl = water.simplify(0.4)
        for p in (wl.geoms if hasattr(wl, 'geoms') else [wl]):
            if p.geom_type == 'Polygon' and p.area > 4.0:
                ponds.append([[round(x, 2), round(y, 2)] for x, y in list(p.exterior.coords)[:-1]])
        ob = loc(g['bound']).simplify(1.0)
        ob = max(ob.geoms, key=lambda p: p.area) if hasattr(ob, 'geoms') else ob
        # Arbres visibles depuis ce trou, à au moins 4 m du jeu (allée, green, sable, eau)
        # ... et rien entre le départ et le green (le couloir du trou reste dégagé)
        corridor = unary_union([LineString(axes[k]).buffer(14.0 if k == h else 9.0) for k in tees] + list(degage))
        clear = unary_union([fws[k].buffer(4) for k in fws] + [g['green_of'][h].buffer(8), corridor, Point(T).buffer(18.0)] +
                            [b.buffer(2) for b in g['bunkers']] + [g['water_all'].buffer(2)] +
                            [other_tees[k].buffer(6) for k in other_tees])
        clear_play = unary_union([fws[k].buffer(2) for k in fws] + [gr.buffer(4) for gr in g['green_of'].values()] +
                                 [b.buffer(1) for b in g['bunkers']])
        rl = []
        for x3, y3, r3 in all_rocks:
            q = locp((x3, y3))
            if abs(q[0]) < 200 and -100 < q[1] < L + 150 and not clear_play.contains(Point(x3, y3)):
                rl.append([round(q[0], 1), round(q[1], 1), round(r3, 2)])
        tl = []
        rng = random.Random(h)
        for t in trees:
            q = locp(t[:2])
            if abs(q[0]) < 230 and -110 < q[1] < L + 200 and not clear.contains(Point(t[:2])):
                if len(t) > 2:
                    # vrai arbre (LiDAR) : [x, y, espèce (0 = conifère), taille, hauteur (m), rayon de la couronne (m)]
                    tl.append([round(q[0], 1), round(q[1], 1), (t[5] if len(t) > 5 else 0 if t[4] else 1 + rng.randrange(3)),
                               round(t[2] / 14.5, 2), round(t[2], 1), round(t[3], 1)])
                else:
                    tl.append([round(q[0], 1), round(q[1], 1), rng.randrange(4), round(0.75 + rng.random() * 0.5, 2)])

        bl = []
        from shapely.prepared import prep
        no_bush = prep(unary_union([clear_play.buffer(1.5), Point(T).buffer(12.0), g['water_all'].buffer(1.0)]))
        for x3, y3, h3, *fleur in bushes:
            q = locp((x3, y3))
            if abs(q[0]) < 200 and -100 < q[1] < L + 150 and not no_bush.contains(Point(x3, y3)):
                bl.append([round(q[0], 1), round(q[1], 1), round(h3, 1)] + fleur)

        # Éclairage précalculé (mêmes hauteurs d'arbres que game/course_view.gd, _add_map_trees)
        snx, sny = int(2 * MAP_SIDE / SHADE_RES), int(math.ceil((L + back + MAP_FRONT) / SHADE_RES))
        sun_img = Image.new('L', (snx, sny), 0)
        ao_img = Image.new('L', (snx, sny), 0)
        ds, da = ImageDraw.Draw(sun_img), ImageDraw.Draw(ao_img)
        reach = np.array([SUN[0], SUN[2]]) / -SUN[1]  # déplacement au sol de l'ombre, par mètre de hauteur
        for tr in tl:
            x, y, size = tr[0], tr[1], tr[3]
            tint = math.fmod(abs(x * 12.9898 + y * 78.233) * 0.137, 1.0)
            hgt = tr[4] if len(tr) > 4 else (10.0 + 9.0 * tint) * size
            r = tr[5] * 0.8 if len(tr) > 4 else hgt * (0.28 + 0.06 * tint) * 0.8
            for hz, rr in ((hgt * 0.62, r), (hgt * 0.35, r * 0.8)):
                cx, cy = x + reach[0] * hz, y + reach[1] * hz
                sx, sy = (cx - mx0) / SHADE_RES, (cy - my0) / SHADE_RES
                rx = rr * 1.25 / SHADE_RES
                ds.ellipse([sx - rx, sy - rx, sx + rx, sy + rx], fill=200)
            # la bande entre le tronc et l'ombre de la couronne
            ds.line([((x - mx0) / SHADE_RES, (y - my0) / SHADE_RES),
                     ((x + reach[0] * hgt * 0.5 - mx0) / SHADE_RES, (y + reach[1] * hgt * 0.5 - my0) / SHADE_RES)],
                    fill=150, width=max(1, int(r * 0.6)))
            pa = ((x - mx0) / SHADE_RES, (y - my0) / SHADE_RES)
            ra = r * 1.3 / SHADE_RES
            da.ellipse([pa[0] - ra, pa[1] - ra, pa[0] + ra, pa[1] + ra], fill=255)
        sun_a = ndimage.gaussian_filter(np.array(sun_img, dtype=float), 1.6 / SHADE_RES)
        ao_a = ndimage.gaussian_filter(np.array(ao_img, dtype=float), 2.5 / SHADE_RES)
        lit = np.clip(255 - sun_a * 0.55, 0, 255).astype(np.uint8)  # ombre : 45 % de lumière en moins
        ao = np.clip(255 - ao_a * 0.3, 0, 255).astype(np.uint8)
        Image.fromarray(np.dstack([lit, ao, np.full_like(lit, 255)]), 'RGB').save(
            os.path.join(OUT, 'trou_%02d_ombre.bin' % h), 'PNG', optimize=True)

        holes.append({
            'trou': h, 'normale': PAR[h - 1], 'verges_blanc': WHITE[h - 1], 'verges_bleu': BLUE[h - 1],
            'longueur': round(L, 2),
            'altitude_depart': round(h_tee, 2),
            'longueur_jeu': round(LineString(axes[h]).length, 2),  # mesurée le long de l'allée
            **lieu(T),
            'cap_deg': round(math.degrees(math.atan2(f[0], f[1])) % 360, 1),
            'green': {'cx': round(gcx, 3), 'cy': round(gcy, 3), 'w': gw, 'h': gh, 'res': GREEN_RES,
                      'echelle': GREEN_SCALE, 'image': 'trou_%02d_green.bin' % h,
                      'drapeau': [round(px, 3), round(py, 3)],
                      'pente': {'image': 'trou_%02d_pente.bin' % h, 'res': GP_RES, 'nx': gpx, 'ny': gpy,
                                'ref': g_ref}},
            'carte': {'image': 'trou_%02d_carte.bin' % h, 'x0': mx0, 'y0': my0, 'res': MAP_RES,
                      'nx': nx, 'ny': ny, 'echelle': SDF_SCALE},
            'ombre': {'image': 'trou_%02d_ombre.bin' % h, 'x0': mx0, 'y0': my0, 'res': SHADE_RES, 'nx': snx, 'ny': sny},
            'relief': {'x0': hx0, 'y0': hy0, 'pas': H_STEP, 'nx': hnx, 'ny': hny,
                       'image': 'trou_%02d_relief.bin' % h, 'min': hmin},
            'eau': ponds,
            'limites': [[round(x, 1), round(y, 1)] for x, y in list(ob.exterior.coords)[:-1]],
            'arbres': tl,
            'roches': rl,
            'arbustes': bl,
            'axe': [[round(v, 1) for v in locp(p)] for p in axes[h]],
        })
        print('trou %2d  normale %d  %3.0f v  %d arbres  %d plans d\'eau' % (h, PAR[h - 1], L / YD, len(tl), len(ponds)))
    return holes


def main():
    os.makedirs(OUT, exist_ok=True)
    g = gather()
    mnt = load_mnt1()
    if mnt is not None:
        refine_greens(g, mnt)
        refine_bunkers(g, mnt)
    lid = None
    pads = []
    bushes = []
    if os.path.exists(os.path.join(SRC, 'lidar_canopee.png')):
        lid = lidar_routing.Lidar(SRC, xy)
        pads = detect_pads(mnt, g) if mnt is not None else []
        routes = lidar_routing.route_holes(g, lid, PAR, WHITE, BLUE, YD, g['club'], pads)
        tees = {h: routes[h][0] for h in routes}
        if os.environ.get('LONGCHAMP_TRACE'):
            with open(os.environ['LONGCHAMP_TRACE'], 'w') as fo:
                json.dump({h: routes[h][1] for h in routes}, fo)
        fws = make_path_fairways(g, routes, lid)
        trees = lidar_trees(lid, g) or canopy_trees(lid, g)
        bushes = shrubs(lid)
    else:
        routes = None
        tees = place_tees(g)
        fws = make_fairways(g, tees)
        trees = all_trees(g)
    hg = heights_global(mnt, 1.5)  # relief du parcours
    all_rocks = rocks(g)
    other_tees = {h: tee_box(np.array(tees[h]), (np.array(gcen(g, h)) - np.array(tees[h])) /
                             np.linalg.norm(np.array(gcen(g, h)) - np.array(tees[h]))) for h in tees}
    # Tous les vrais tertres du LiDAR (départs avant, arrière...) sont tondus comme des départs
    for i, pd in enumerate(pads):
        other_tees['tertre%d' % i] = pd['poly']
    axes = {k: (routes[k][1] if routes else [tees[k], gcen(g, k)]) for k in tees}
    holes = ecrire_trous(g, tees, axes, fws, trees, bushes, all_rocks, other_tees, hg, lid)
    with open(os.path.join(OUT, 'course.json'), 'w') as fo:
        json.dump({
            'nom': 'Longchamp (Sherbrooke)',
            'horizon': horizon(),
            'sources': ['© contributeurs OpenStreetMap (ODbL 1.0) : greens, drapeaux, fosses, eau, arbres, limites',
                        'LiDAR du Québec (MRNF, CC-BY 4.0) : couloirs des trous, arbres, relief du club et pentes des greens',
                        'SRTM (NASA, domaine public) : horizon (montagnes autour de Sherbrooke)',
                        'Carte de pointage publique du club : normales et distances',
                        'Départs et allées : estimés (absents d\'OpenStreetMap)'],
            'trous': holes,
        }, fo, separators=(',', ':'))


if __name__ == '__main__':
    main()
