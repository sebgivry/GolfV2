"""Tapis d'aiguilles sous les grands pins d'un parcours : canal bleu de lumiere.png (lu par game/world/terrain.gdshader
en même temps que la lumière : aucune lecture de texture de plus). À relancer après cuire_lumiere.py, qui remet le bleu à 0.

PARCOURS=val_pinede python3 tools/parcours/paille.py [trous]
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

RACINE = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PARCOURS = os.environ.get('PARCOURS', 'val_pinede')
DATA = os.path.join(RACINE, 'data', PARCOURS)
PIN = 4


def bruit(nx, ny, pas, maille, graine):
    g = np.random.default_rng(graine).random((int(ny * pas / maille) + 4, int(nx * pas / maille) + 4))
    yy, xx = np.mgrid[0:ny, 0:nx] * pas / maille
    return ndimage.map_coordinates(g, [yy, xx], order=3, mode='nearest')


def un(h, departs):
    n = h['trou']
    dos = os.path.join(RACINE, 'assets/parcours', PARCOURS, 'trou_%02d' % n)
    with open(os.path.join(dos, 'cuisson.json')) as f:
        z = json.load(f)
    chemin = os.path.join(dos, 'lumiere.png')
    lum = np.array(Image.open(chemin).convert('RGB'))
    ny, nx = lum.shape[:2]
    pas = z['w'] / nx
    yy, xx = np.mgrid[0:ny, 0:nx].astype(np.float32)
    X, Y = z['x0'] + (xx + 0.5) * pas, z['y0'] + (yy + 0.5) * pas
    # Densité des pins autour de chaque point
    d = np.zeros((ny, nx), np.float32)
    for t in h['arbres']:
        i, j = int((t[0] - z['x0']) / pas), int((t[1] - z['y0']) / pas)
        if t[2] == PIN and 0 <= i < nx and 0 <= j < ny:
            d[j, i] += 1.0
    s = 5.0 / pas
    d = ndimage.gaussian_filter(d, s) * 2 * np.pi * s * s  # 1 au pied d'un pin seul
    # Loin de tout ce qui est tondu, du sable et de l'eau
    c = h['carte']
    a = (np.array(Image.open(os.path.join(DATA, c['image'])).convert('RGBA'), dtype=np.float32) - 128.0) / c['echelle']
    lit = [(Y - c['y0']) / c['res'] - 0.5, (X - c['x0']) / c['res'] - 0.5]
    b = bruit(nx, ny, pas, 3.0, n) * 0.6 + bruit(nx, ny, pas, 1.1, n + 50) * 0.4 - 0.5
    libre = np.full((ny, nx), 9.0, np.float32)
    for k, marge in enumerate((3.2, 2.5, 3.5, 7.0)):  # allée, sable, eau, autres greens
        libre = np.minimum(libre, ndimage.map_coordinates(a[..., k], lit, order=1, mode='nearest') - marge)
    g = h['green']
    gi = (np.array(Image.open(os.path.join(DATA, g['image'])).convert('L'), dtype=np.float32) - 128.0) / g['echelle']
    dedans = ndimage.distance_transform_edt(gi > 0) * g['res']
    gx, gy = X - (g['cx'] - g['w'] / 2), Y - (g['cy'] - g['h'] / 2)
    dg = ndimage.map_coordinates(dedans, [gy / g['res'], gx / g['res']], order=1, mode='nearest')
    hors = np.hypot(np.maximum(np.maximum(-gx, gx - g['w']), 0), np.maximum(np.maximum(-gy, gy - g['h']), 0))
    libre = np.minimum(libre, np.maximum(dg, hors) - 7.0)
    for p in [[0, 0], departs['avances'][n - 1], departs['bleus'][n - 1]]:
        libre = np.minimum(libre, np.hypot(X - p[0], Y - p[1]) - 10.0)
    v = np.minimum((d - 0.55 + b * 0.5) * 3.0, libre + b * 1.6)
    v = np.clip(v / 0.5 + 0.5, 0, 1)
    # Le même tapis à 1 m, pour l'herbe en 3D (CourseMap.paille, lu par le jeu sans passer par la carte graphique)
    k = int(round(1.0 / pas))
    w = v[:ny // k * k, :nx // k * k].reshape(ny // k, k, nx // k, k).mean((1, 3))
    Image.fromarray((w * 255 + 0.5).astype(np.uint8)).save(os.path.join(DATA, 'trou_%02d_paille.bin' % n), 'PNG', optimize=True)
    lum[..., 2] = (v * 255 + 0.5).astype(np.uint8)
    Image.fromarray(lum).save(chemin, optimize=True)
    print('trou %2d : %.0f %% du sol sous les aiguilles' % (n, 100 * v.mean()))


if __name__ == '__main__':
    with open(os.path.join(DATA, 'course.json')) as f:
        trous = json.load(f)['trous']
    with open(os.path.join(DATA, 'departs.json')) as f:
        dep = json.load(f)
    lot = [int(a) for a in sys.argv[1:]] or range(1, 19)
    for t in trous:
        if t['trou'] in lot:
            un(t, dep)
