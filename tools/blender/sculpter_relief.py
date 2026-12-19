"""Relief sculpté d'un trou : remplace trou_NN_relief.bin (maille de 2 m) par un relief de 1 m, partagé
par la physique (core/course.gd) et l'affichage (game/world/terrain.gd).

    /opt/bvenv/bin/python tools/blender/sculpter_relief.py 2

À partir du LiDAR à 1 m (même source que tools/longchamp/build_longchamp.py) :
  - surfaces tondues (allée, départs, collets) : relief lissé sur 3 m, sans le grain du relevé (la balle
    roule proprement) ; rough : lissé sur 1,5 m comme avant ; le passage de l'un à l'autre est fondu;
  - départ : plateau de niveau, surélevé de 25 cm, talus en pente douce tout autour;
  - le green garde exactement son relief de putting (core/course.gd le pose par-dessus, sur son rectangle).
Le relief d'origine (2 m) reste dans l'historique Git ; relancer build_longchamp.py le régénère.
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import abords  # noqa: E402
import commun  # noqa: E402

STEP = 1.0
SIG_ROUGH = 1.5
SIG_MOWN = 3.0
TEE_HALF = (4.0, 6.0)  # demi-côtés du plateau de départ (m) : la zone tondue du départ (terrain.gdshader)
TEE_RAISE = 0.25
TEE_BANK = 3.0  # largeur du talus


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def main(n):
    d = commun.course()
    h = commun.hole(d, n)
    r = h['relief']
    # Même emprise, maille de 1 m
    ex = (r['nx'] - 1) * r['pas']
    ey = (r['ny'] - 1) * r['pas']
    nx, ny = int(round(ex / STEP)) + 1, int(round(ey / STEP)) + 1
    jj, ii = np.mgrid[0:ny, 0:nx]
    lx = r['x0'] + ii * STEP
    ly = r['y0'] + jj * STEP
    wx, wy = commun.to_world(h, lx, ly)
    mnt = commun.mnt1()
    coords = [wy - commun.MNT1_Y0, wx - commun.MNT1_X0]
    z0 = h['altitude_depart']
    rough = ndimage.map_coordinates(ndimage.gaussian_filter(mnt, SIG_ROUGH), coords, order=3, mode='nearest') - z0
    mown = ndimage.map_coordinates(ndimage.gaussian_filter(mnt, SIG_MOWN), coords, order=3, mode='nearest') - z0

    # Surfaces tondues : allée (et autres départs, déjà dans le canal allée), autres greens
    sd, c = commun.sdf_map(h)
    u = (lx - c['x0']) / c['res'] - 0.5
    v = (ly - c['y0']) / c['res'] - 0.5
    inside_map = (u >= 0) & (v >= 0) & (u <= c['nx'] - 1) & (v <= c['ny'] - 1)
    fw = ndimage.map_coordinates(sd[..., 0], [v, u], order=1, mode='nearest')
    og = ndimage.map_coordinates(sd[..., 3], [v, u], order=1, mode='nearest')
    dist = np.where(inside_map, np.minimum(fw - 1.7, og - 1.5), 16.0)  # 1re coupe et collets compris
    w_mown = 1.0 - smoothstep(-1.0, 4.0, dist)
    z = rough + (mown - rough) * w_mown

    # Départ : plateau de niveau, surélevé, avec talus
    dx = np.abs(lx - 0.0) - TEE_HALF[0]
    dy = np.abs(ly) - TEE_HALF[1]
    out = np.hypot(np.maximum(dx, 0), np.maximum(dy, 0)) + np.minimum(np.maximum(dx, dy), 0)
    pad = out <= 0
    level = float(np.mean(z[pad])) + TEE_RAISE
    w_tee = 1.0 - smoothstep(0.0, TEE_BANK, out)
    z = z + (level - z) * w_tee
    z = z + abords.buttes(n, lx, ly)  # buttes de chaque côté du départ
    print('trou %d : relief %dx%d à %.0f m, plateau de départ à %+.2f m' % (n, nx, ny, STEP, level))

    lo = float(np.floor(z.min() * 100) / 100)
    q = np.clip(np.round((z - lo) * 100), 0, 65535).astype(np.uint32)
    rgb = np.zeros((ny, nx, 3), np.uint8)
    rgb[..., 0] = q >> 8
    rgb[..., 1] = q & 255
    Image.fromarray(rgb, 'RGB').save(os.path.join(commun.DATA, r['image']), 'PNG')
    h['relief'] = {'x0': r['x0'], 'y0': r['y0'], 'pas': STEP, 'nx': nx, 'ny': ny, 'image': r['image'],
                   'min': lo, 'sculpte': 'tools/blender/sculpter_relief.py'}
    if n in abords.BUTTES:
        h['relief']['abords'] = abords.MARQUE
    commun.save_course(d)


if __name__ == '__main__':
    main(int(sys.argv[1]) if len(sys.argv) > 1 else 2)
