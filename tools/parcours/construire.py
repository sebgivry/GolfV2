"""Construit Val-Pinède (data/val_pinede/) à partir de données ouvertes, avec la même écriture que Longchamps.

Sources (tools/parcours/val_pinede/source/), repère local en mètres :
  - carte_osm.json : © contributeurs OpenStreetMap (ODbL 1.0) : axes des trous, allées, greens, fosses, départs, eau;
  - lidar_mnt1m.png (cm au-dessus de 40 m) et lidar_mhc1m.png (hauteur des arbres x 5) : USGS 3DEP, domaine public;
  - srtm90m_horizon.json : SRTM (NASA, domaine public).

    python3 tools/parcours/construire.py [trou ...]      # puis : godot ... --script res://tools/parcours/departs.gd -- val_pinede
Le relief sort à 2 m ; tools/blender/sculpter_relief.py (PARCOURS=val_pinede) le refait à 1 m.
"""
import json
import math
import os
import random
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image
from scipy import ndimage
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import substring, unary_union

ICI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(ICI, '..', 'longchamp'))
import build_longchamp as B  # noqa: E402

B.SRC = os.path.join(ICI, 'val_pinede', 'source')
B.OUT = os.path.join(ICI, '..', '..', 'data', 'val_pinede')
B.MNT1_X0, B.MNT1_Y0 = -999.5, -1099.5
B.PAR = [4, 5, 4, 3, 4, 3, 4, 5, 4, 4, 4, 3, 5, 4, 5, 3, 4, 4]
B.WHITE = [365, 515, 340, 170, 400, 165, 330, 480, 395, 450, 400, 145, 455, 380, 475, 145, 370, 385]
B.BLUE = [445, 585, 350, 240, 495, 180, 450, 570, 460, 495, 520, 155, 545, 440, 550, 170, 450, 465]
PIN = 4  # genre d'arbre « grand pin » (core/tree_field.gd, game/world/forest.gd)


def polys(l):
    return [Polygon(r[0], r[1:]).buffer(0) for r in l]


def lire():
    with open(os.path.join(B.SRC, 'carte_osm.json')) as f:
        s = json.load(f)
    g = {'greens': polys(s['greens']), 'bunkers': polys(s['fosses']), 'water': polys(s['eau']), 'woods': polys(s['bois']),
         'streams': [LineString(r) for r in s['ruisseaux']], 'bound': Polygon(s['limite']).buffer(0), 'pins': {}, 'green_of': {}}
    g['water_all'] = unary_union(g['water'] + [r.buffer(1.5) for r in g['streams']])
    axes = {int(k): LineString(v) for k, v in s['axes'].items()}
    for h, l in axes.items():
        bout = Point(l.coords[-1])
        gr = min(g['greens'], key=lambda q: q.distance(bout))
        g['green_of'][h] = gr
        dans = [p for p in s['drapeaux'] if gr.buffer(-2).contains(Point(p))]
        g['pins'][h] = tuple(dans[0]) if dans else tuple(gr.representative_point().coords[0])
    return s, g, axes


def arbres(s, allees):
    """Un arbre par sommet de couronne du LiDAR, à moins de 26 m d'une clairière. [x, y, hauteur, rayon, -, genre]"""
    from skimage.segmentation import watershed
    h = np.array(Image.open(os.path.join(B.SRC, 'lidar_mhc1m.png')), dtype=float) / 5.0
    ny, nx = h.shape
    bati = B.raster(polys(s['batiments']), B.MNT1_X0 - 0.5, B.MNT1_Y0 - 0.5, 1.0, nx, ny)
    h[ndimage.binary_dilation(bati, iterations=2)] = 0.0
    sm = ndimage.gaussian_filter(h, 1.3)
    mk, n = ndimage.label((sm == ndimage.maximum_filter(sm, size=7)) & (sm > 5.0))
    lab = watershed(-sm, mk, mask=sm > 3.0)
    idx = range(1, n + 1)
    aire = ndimage.sum(np.ones_like(sm), lab, idx)
    pos = ndimage.maximum_position(sm, mk, idx)
    ouvert = ndimage.binary_opening(sm < 3.0, iterations=5)
    bord = ndimage.distance_transform_edt(~ouvert)
    rng = random.Random(7)
    out = []
    for (j, i), a in zip(pos, aire):
        if bord[j, i] > 26.0:
            continue
        ht = float(h[j, i])
        r = float(np.clip(math.sqrt(a / math.pi), 1.8, 6.5))
        pin = ht > 14.0 and rng.random() < 0.88
        out.append((B.MNT1_X0 + i, B.MNT1_Y0 + j, ht, r, False, PIN if pin else rng.choice((1, 2))))
    print('%d arbres (hauteur médiane %.0f m, %d pins)' % (len(out), np.median([t[2] for t in out]), sum(t[5] == PIN for t in out)))
    return out


def depart(h, axe, tertres):
    """Départ blanc : le vrai tertre le plus proche de la distance de la carte, sinon le point de l'axe."""
    L = B.WHITE[h - 1] * B.YD
    vise = axe.interpolate(axe.length - L)
    best = (14.0, vise)
    for t in tertres:
        c = t.centroid
        if axe.distance(c) < 16 and t.area > 25:
            d = abs((axe.length - axe.project(c)) - L)
            if d < best[0]:
                best = (d, c)
    return (best[1].x, best[1].y), best[0]


PENTE_MAX = 0.045  # au-delà, à la vitesse des greens du jeu, une balle ne s'arrête plus


def adoucir_greens(g, mnt):
    """Les vrais greens penchent trop pour la vitesse de green du jeu. On garde leurs formes, mais on réduit l'inclinaison
    d'ensemble, puis les bosses, jusqu'à ce que 95 % de la surface soit sous PENTE_MAX ; raccord fondu sur 14 m autour."""
    def pente95(a, m):
        gy, gx = np.gradient(ndimage.gaussian_filter(a, 1.5))
        return float(np.percentile(np.hypot(gx, gy)[m], 95))
    ny, nx = mnt.shape
    for h, gr in g['green_of'].items():
        x0, y0, x1, y1 = (int(v) for v in gr.buffer(24).bounds)
        i0, j0 = max(x0 - int(B.MNT1_X0), 0), max(y0 - int(B.MNT1_Y0), 0)
        sl = np.s_[j0:min(j0 + y1 - y0, ny), i0:min(i0 + x1 - x0, nx)]
        a = mnt[sl]
        jj, ii = np.mgrid[0:a.shape[0], 0:a.shape[1]]
        ox, oy = B.MNT1_X0 + i0 - 0.5, B.MNT1_Y0 + j0 - 0.5
        m = B.raster([gr], ox, oy, 1.0, a.shape[1], a.shape[0])
        dehors = ndimage.distance_transform_edt(~B.raster([gr.buffer(2.5)], ox, oy, 1.0, a.shape[1], a.shape[0]))
        t = np.clip(1.0 - dehors / 14.0, 0, 1)
        w = t * t * (3 - 2 * t)
        M = np.stack([ii[m], jj[m], np.ones(m.sum())], 1)
        co = np.linalg.lstsq(M, a[m], rcond=None)[0]
        plan = co[0] * ii + co[1] * jj + co[2]
        moy = a[m].mean()
        avant = pente95(a, m)
        for k in np.arange(1.0, 0.24, -0.05):  # k : part gardée de l'inclinaison ; les bosses, un peu plus
            b = a + w * (moy + (plan - moy) * k + (a - plan) * (0.4 + 0.6 * k) - a)
            if pente95(b, m) <= PENTE_MAX:
                break
        mnt[sl] = b
        print('green %2d : pente (95 %%) %.1f %% -> %.1f %%, inclinaison gardée à %.0f %%' % (h, 100 * avant, 100 * pente95(b, m), 100 * k))
    q = np.round((mnt - 40.0) * 100).astype(np.uint16)
    Image.fromarray(q).save(os.path.join(B.SRC, 'relief_jeu.png'))


def preparer():
    s, g, axes = lire()
    mnt = np.array(Image.open(os.path.join(B.SRC, 'lidar_mnt1m.png')), dtype=float) / 100.0 + 40.0
    B.refine_greens(g, mnt)
    B.refine_bunkers(g, mnt)
    adoucir_greens(g, mnt)
    tertres = polys(s['departs'])
    allees = polys(s['allees'])
    garde = unary_union([g['water_all'].buffer(1.5)] + [q.buffer(1.5) for q in g['green_of'].values()])
    fws = {i: a.buffer(1.5).buffer(-1.5).difference(garde) for i, a in enumerate(allees)}
    tees, ax, recul, degage, bleu = {}, {}, {}, [], {}
    for h, l in axes.items():
        T, ecart = depart(h, l, tertres)
        tees[h] = T
        reste = substring(l, l.project(Point(T)), l.length)
        ax[h] = [T] + list(reste.coords)[1:]
        bleu[h] = l.coords[0]
        d = math.dist(T, bleu[h])
        recul[h] = float(math.ceil(max(60.0, d + 40.0)))
        degage.append(LineString([bleu[h], T]).buffer(11.0))
        degage.append(Point(bleu[h]).buffer(16.0))
        print('trou %2d : blancs à %.0f m de la distance voulue, bleus %.0f m derrière' % (h, ecart, d))
    bl = []
    rng = random.Random(5)
    for x, y, ht in B.shrubs(None):
        # Buissons en fleurs par plages, comme des massifs le long des bois
        k = math.sin(x * 0.045 + 1.7 * math.sin(y * 0.031)) + math.sin(y * 0.052 + 1.3 * math.sin(x * 0.027 + 2.0))
        if k > 0.55:
            bl.append((x, y, ht, 1))
        elif rng.random() < 0.35:
            bl.append((x, y, ht))
    autres = {h: B.tee_box(np.array(tees[h]), (np.array(B.gcen(g, h)) - np.array(tees[h])) /
                           np.linalg.norm(np.array(B.gcen(g, h)) - np.array(tees[h]))) for h in tees}
    for i, t in enumerate(tertres):
        autres['tertre%d' % i] = t
    return dict(g=g, tees=tees, axes=ax, fws=fws, trees=arbres(s, allees), bushes=bl, all_rocks=B.rocks(g), other_tees=autres,
                hg=B.heights_global(mnt, 1.5), recul=recul, degage=degage), bleu


def un(h):
    fiche = B.ecrire_trous(**D, lieu=lambda T: {'depart_m': [round(float(T[0]), 3), round(float(T[1]), 3)]}, trous=[h])[0]
    T, G = np.array(D['tees'][h]), np.array(B.gcen(D['g'], h))
    f = (G - T) / np.linalg.norm(G - T)
    q = np.array(BLEU[h]) - T
    fiche['tertre_bleu'] = [0.0, 0.0] if np.hypot(*q) < 2.0 else [round(float(-q[0] * f[1] + q[1] * f[0]), 1), round(float(q.dot(f)), 1)]
    return fiche


if __name__ == '__main__':
    os.makedirs(B.OUT, exist_ok=True)
    D, BLEU = preparer()
    lot = [int(a) for a in sys.argv[1:]] or list(range(1, 19))
    chemin = os.path.join(B.OUT, 'course.json')
    with ProcessPoolExecutor(4) as p:  # fork : les données préparées sont partagées
        neufs = {f['trou']: f for f in p.map(un, lot)}
    if len(lot) < 18:
        with open(chemin) as f:
            neufs = {**{t['trou']: t for t in json.load(f)['trous']}, **neufs}
    with open(chemin, 'w') as f:
        json.dump({'nom': 'Val-Pinède', 'horizon': B.horizon(70.0), 'decor': 'pins',
                   'sources': ['© contributeurs OpenStreetMap (ODbL 1.0) : tracé, allées, greens, fosses, départs, eau',
                               'USGS 3DEP (domaine public) : relief, pentes des greens, arbres',
                               'SRTM (NASA, domaine public) : horizon'],
                   'trous': [neufs[h] for h in sorted(neufs)]}, f, separators=(',', ':'))
