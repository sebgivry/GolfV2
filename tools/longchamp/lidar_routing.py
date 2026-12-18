"""Tracé des trous de Longchamp à partir du LiDAR du Québec (licence CC-BY 4.0).

La carte de hauteur de canopée montre les couloirs sans arbres : chaque trou y passe. Pour chaque trou,
on cherche le chemin le plus « central » dans les couloirs, du green vers un départ placé près du green
précédent, dont la longueur suit la carte de pointage. Ce chemin donne l'axe de l'allée (doglegs compris).

Sources (tools/longchamp/source/) :
  - lidar_canopee.png : « Hauteur de canopée lidar » (service WMS du MRNF, geoegl.msp.gouv.qc.ca),
    image de 2100 x 1440 px, du 45,449 N / 71,979 O au 45,436 N / 71,952 O (environ 1 m par pixel);
  - lidar_mnt20.json : altitude du terrain lidar (même service), maille de 20 m, au mètre près.
"""
import json
import math
import os

import numpy as np
from PIL import Image
from scipy import ndimage
from shapely.geometry import LineString, Point
from shapely.ops import substring
from skimage.graph import MCP_Geometric

BBOX = (45.436, -71.979, 45.449, -71.952)  # sud, ouest, nord, est
STEP = 2.0  # maille du calcul des chemins (m)


class Lidar:
    def __init__(self, src, xy):
        img = np.array(Image.open(os.path.join(src, 'lidar_canopee.png')).convert('RGB')).astype(int)
        # Blanc ou gris pâle = pas de végétation haute (allées, greens, rough tondu)
        self.open = (img.min(axis=2) > 215) & ((img.max(axis=2) - img.min(axis=2)) < 20)
        self.ny, self.nx = self.open.shape
        s, w, n, e = BBOX
        self.x0, self.y1 = xy({'lat': n, 'lon': w})
        self.x1, self.y0 = xy({'lat': s, 'lon': e})
        self.rx = (self.x1 - self.x0) / self.nx
        self.ry = (self.y1 - self.y0) / self.ny
        # Arbres : canopée sur une zone d'au moins quelques mètres (pas un buisson isolé)
        self.canopy = ndimage.binary_opening(~self.open, iterations=1)

    def pix(self, x, y):
        return (x - self.x0) / self.rx - 0.5, (self.y1 - y) / self.ry - 0.5

    def is_open(self, x, y):
        i, j = self.pix(x, y)
        i, j = int(round(i)), int(round(j))
        if 0 <= i < self.nx and 0 <= j < self.ny:
            return bool(self.open[j, i])
        return False

    def sample(self, arr, xs, ys, order=0):
        i, j = self.pix(np.asarray(xs), np.asarray(ys))
        return ndimage.map_coordinates(arr.astype(float), [j, i], order=order, mode='nearest')

    def grid(self):
        """Grille de calcul des chemins (STEP m) : coordonnées et masque ouvert."""
        gx = np.arange(self.x0 + STEP / 2, self.x1, STEP)
        gy = np.arange(self.y1 - STEP / 2, self.y0, -STEP)
        X, Y = np.meshgrid(gx, gy)
        o = self.sample(self.open, X.ravel(), Y.ravel(), 0).reshape(X.shape) > 0.5
        return gx, gy, o


def route_holes(g, lid, par, white, blue, yd, club, pads=()):
    """Départ et axe (liste de points) de chaque trou. Les départs vont de préférence sur un vrai tertre
    du LiDAR (pads) : son centre ou l'un de ses bouts."""
    gx, gy, op = lid.grid()
    d_in = ndimage.distance_transform_edt(op) * STEP  # distance aux arbres, dans les couloirs
    cost = np.where(op, 1.0 + 3.0 / (1.0 + 0.35 * d_in), 25.0)
    water = g['water_all']

    def to_rc(p):
        return int(round((gy[0] - p[1]) / STEP)), int(round((p[0] - gx[0]) / STEP))

    def to_xy(rc):
        return (gx[rc[1]], gy[rc[0]])

    # L'eau se traverse (on joue par-dessus), mais l'allée la contourne : coût moyen
    from shapely import vectorized
    X, Y = np.meshgrid(gx, gy)
    wmask = vectorized.contains(water.buffer(1.0), X, Y)
    cost = np.where(wmask, 6.0, cost)
    greens = g['green_of']
    gmask = {h: vectorized.contains(gr.buffer(6.0), X, Y) for h, gr in greens.items()}

    routes = {}
    for it in range(2):  # 2e passe : chaque trou évite aussi les trous suivants
      prev = club
      for h in range(1, 19):
          gc = greens[h].centroid
          c = cost.copy()
          for h2, m in gmask.items():
              if h2 != h:
                  c = np.where(m, 60.0, c)  # on ne traverse pas un autre green
          mcp = MCP_Geometric(c)
          cum, _ = mcp.find_costs([to_rc((gc.x, gc.y))])
          L = white[h - 1] * yd
          Lb = blue[h - 1] * yd
          # Départs possibles : dans un couloir, à 12-170 m du green précédent, loin de l'eau et des greens
          cands = []
          pr, pc = to_rc(prev)
          rad = int(170 / STEP)
          for r in range(max(0, pr - rad), min(op.shape[0], pr + rad), 3):
              for q in range(max(0, pc - rad), min(op.shape[1], pc + rad), 3):
                  if not op[r, q] or d_in[r, q] < 6.0 or wmask[r, q]:
                      continue
                  p = to_xy((r, q))
                  dprev = math.dist(p, prev)
                  if dprev < 12 or dprev > 170:
                      continue
                  straight = math.dist(p, (gc.x, gc.y))
                  if straight > Lb * 1.02 or straight < L * 0.7:
                      continue
                  if any(gr.distance(Point(p)) < 25 for k, gr in greens.items() if k != h):
                      continue
                  # coût moyen par mètre (estimé) : un départ dans le bon couloir a un chemin presque droit
                  est = cum[r, q] / max(straight, 1.0)
                  if est > 2.2:
                      continue
                  cands.append((0.25 * dprev + 25.0 * (est - 1.0), p, (r, q)))
          # Un départ par trou : pas à moins de 15 m du départ d'un autre trou
          taken = [routes[k][0] for k in routes if k != h]
          cands = [c for c in cands if all(math.dist(c[1], t) > 15 for t in taken)]
          cands = sorted(cands)[:400]
          # Les vrais tertres (LiDAR) : un bonus net, même tout près des arbres
          for pd in pads:
              pts_pad = [pd['c']]
              if pd['len'] > 18:
                  for sgn in (-1, 1):
                      pts_pad.append(tuple(np.array(pd['c']) + sgn * pd['axis'] * (pd['len'] / 2 - 5)))
              for p in pts_pad:
                  dprev = math.dist(p, prev)
                  straight = math.dist(p, (gc.x, gc.y))
                  if dprev > 200 or straight > Lb * 1.05 or straight < L * (0.85 if par[h - 1] == 3 else 0.7):
                      continue
                  if any(gr.distance(Point(p)) < 20 for k, gr in greens.items() if k != h):
                      continue
                  if any(math.dist(p, t) <= 15 for t in taken):
                      continue
                  r, q = to_rc(p)
                  if not (0 <= r < op.shape[0] and 0 <= q < op.shape[1]):
                      continue
                  est = cum[r, q] / max(straight, 1.0)
                  if os.environ.get('DEBUG_HOLE') == str(h):
                      print('  tertre', [round(v) for v in p], 'est %.2f dprev %.0f' % (est, dprev))
                  if est > (5.0 if par[h - 1] == 3 else 2.6):  # une normale 3 se joue par-dessus les arbres
                      continue
                  cands.append((0.25 * dprev + 25.0 * (min(est, 2.6) - 1.0) - 60.0, p, (r, q), True))
          chosen = None
          for cand in cands:
              score, p, rc = cand[:3]
              k_len = 1.0 if len(cand) > 3 else 3.0  # vrai tertre : la carte peut parler d'un autre départ du tertre
              path = mcp.traceback(rc)
              pts = [to_xy(t) for t in path]
              length = sum(math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1))
              # longueur jouée : entre les départs blancs (un peu moins) et bleus
              if k_len < 2.0:
                  # vrai tertre : au plus 4 % plus long que les bleus, et le plus près possible des blancs
                  if length > Lb * 1.04:
                      continue
                  pen = abs(length - L) * 0.6
              elif length < L * 0.93:
                  pen = (L * 0.93 - length) * k_len
              elif length > Lb:
                  pen = (length - Lb) * k_len
              else:
                  pen = abs(length - L) * 0.3
              line = LineString(pts)
              core = substring(line, 25.0, max(26.0, line.length - 25.0))
              cross = 0.0
              for k, (T2, pts2) in routes.items():
                  other = LineString(pts2)
                  if k != h and core.distance(substring(other, 25.0, max(26.0, other.length - 25.0))) < 6.0:
                      cross += 600.0
              tot = score + pen + cross
              if os.environ.get('DEBUG_HOLE') == str(h) and score < -20:
                  print('  cand', [round(v) for v in p], 'score %.0f pen %.0f cross %.0f len %.0f' % (score, pen, cross, length))
              if chosen is None or tot < chosen[0]:
                  chosen = (tot, p, pts, length)
          if chosen is None:
              raise RuntimeError('trou %d : aucun départ trouvé' % h)
          tee, pts = chosen[1], chosen[2][::-1]  # du départ vers le green
          routes[h] = (tee, smooth(pts))
          prev = (gc.x, gc.y)
          if it == 1:
              print('trou %2d : départ (%.0f, %.0f), chemin %.0f v (blanc %d, bleu %d)' % (
                  h, tee[0], tee[1], chosen[3] / yd, white[h - 1], blue[h - 1]))
    return routes


def smooth(pts):
    """Axe lissé : simplification puis arrondi des coins (Chaikin)."""
    line = LineString(pts).simplify(12.0)
    p = list(line.coords)
    for _ in range(3):
        q = [p[0]]
        for a, b in zip(p[:-1], p[1:]):
            q.append((0.75 * a[0] + 0.25 * b[0], 0.75 * a[1] + 0.25 * b[1]))
            q.append((0.25 * a[0] + 0.75 * b[0], 0.25 * a[1] + 0.75 * b[1]))
        q.append(p[-1])
        p = q
    return p


def load_mnt(src):
    path = os.path.join(src, 'lidar_mnt20.json')
    if not os.path.exists(path):
        return None
    with open(path) as f:
        return json.load(f)
