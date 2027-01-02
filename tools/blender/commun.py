"""Données d'un trou, partagées par les scripts Blender du dossier. Parcours : variable PARCOURS (longchamp par défaut).

Repère d'un trou (le même que le jeu) : origine au départ, y vers le green, x vers la gauche de
l'écran, altitudes en m au-dessus du départ (« altitude_depart » du trou dans course.json).
Dans Blender : X = x du trou, Y = y du trou, Z = altitude.
"""
import json
import math
import os

import numpy as np
from PIL import Image

RACINE = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
PARCOURS = os.environ.get('PARCOURS', 'longchamp')
DATA = os.path.join(RACINE, 'data', PARCOURS)
if PARCOURS == 'longchamp':
    SRC = os.path.join(RACINE, 'tools', 'longchamp', 'source')
    MNT1_X0, MNT1_Y0, MNT1_Z0 = -780.0, -480.0, 190.0  # lidar_mnt1m.png (tools/longchamp/build_longchamp.py)
else:
    SRC = os.path.join(RACINE, 'tools', 'parcours', PARCOURS, 'source')
    MNT1_X0, MNT1_Y0, MNT1_Z0 = -999.5, -1099.5, 40.0  # tools/parcours/construire.py

# Soleil du jeu (game/world/look.gdshaderinc, SUN_DIR) : direction VERS le soleil, repère du trou (x, y, z)
SUN_TO = np.array([-0.7018, -0.5848, 0.4067])


def course():
    with open(os.path.join(DATA, 'course.json')) as f:
        return json.load(f)


def save_course(d):
    # Même écriture que build_longchamp.py (séparateurs compacts : le fichier reste petit)
    with open(os.path.join(DATA, 'course.json'), 'w') as f:
        json.dump(d, f, separators=(',', ':'))


def hole(d, n):
    return d['trous'][n - 1]


def frame(h):
    """Départ T (repère LiDAR) et axes : monde = T + x * lft + y * f."""
    if 'depart_m' in h:  # parcours décrit en mètres (construire.py)
        T = np.array(h['depart_m'])
    else:
        with open(os.path.join(SRC, 'srtm30m.json')) as f:
            s = json.load(f)
        lat0, lon0 = s['lat0'], s['lon0']
        kx = 111320 * math.cos(math.radians(lat0))
        ky = 110574.0
        lat, lon = h['depart_latlon']
        T = np.array([(lon - lon0) * kx, (lat - lat0) * ky])
    c = math.radians(h['cap_deg'])
    f = np.array([math.sin(c), math.cos(c)])
    lft = np.array([-f[1], f[0]])
    return T, lft, f


def mnt1():
    """MNT LiDAR à 1 m (m d'altitude), lignes = y croissants."""
    jeu = os.path.join(SRC, 'relief_jeu.png')  # greens adoucis (tools/parcours/construire.py)
    return np.array(Image.open(jeu if os.path.exists(jeu) else os.path.join(SRC, 'lidar_mnt1m.png')), dtype=float) / 100.0 + MNT1_Z0


def to_world(h, lx, ly):
    T, lft, f = frame(h)
    return T[0] + lft[0] * lx + f[0] * ly, T[1] + lft[1] * lx + f[1] * ly


def sdf_map(h):
    """Cartes de distance signée du trou (m, < 0 dedans) : allée, sable, eau, autres greens."""
    c = h['carte']
    a = np.array(Image.open(os.path.join(DATA, c['image'])).convert('RGBA'), dtype=np.float32)
    return (a - 128.0) / c['echelle'], c


def green_sdf(h):
    g = h['green']
    a = np.array(Image.open(os.path.join(DATA, g['image'])).convert('L'), dtype=np.float32)
    return (a - 128.0) / g['echelle'], g


def green_origin(h):
    g = h['green']
    return g['cx'] - g['w'] / 2.0, g['cy'] - g['h'] / 2.0


def trees(h):
    t = h['arbres']
    return json.loads(t) if isinstance(t, str) else t


def listval(h, k):
    v = h.get(k, [])
    return json.loads(v) if isinstance(v, str) else v
