"""Gazon peint du style dessin : touffes, herbe rase, sable ratissé. Répétable, sans ressource externe.

    PROJET=<dossier du projet> blender --background --factory-startup --python-exit-code 3 --python tools/blender/sol_dessin.py

Écrit assets/sol/dessin_sol.png (R herbe rase, V touffes du rough, B sable, A grandes touffes) et dessin_normales.png
(RV herbe rase, BA touffes), même codage que photo_sol.png : 0,5 = teinte de la palette. Lu par terrain.gdshader.
"""
import math
import os
import random

import bpy
import numpy as np

N = 1024
COTE = 5.0  # m couverts par l'image (golf_world.gd, _set_style)
PX = N / COTE
DIR = os.path.join(os.environ['PROJET'], 'assets', 'sol')


def flou(a, s):
    f = np.fft.fftfreq(N)
    k = np.exp(-2 * (math.pi * s) ** 2 * (f[:, None] ** 2 + f[None] ** 2))
    return np.real(np.fft.ifft2(np.fft.fft2(a) * k))


def norme(a, e):
    return (a - a.mean()) / a.std() * e


def brins(img, haut, x, y, cap, lo, la, ton, courbe):
    """Un brin peint : effilé, sombre au pied, clair à la pointe, avec une nervure."""
    r = int(lo + la + 3)
    i0, j0 = int(x), int(y)
    jj, ii = np.mgrid[-r:r + 1, -r:r + 1].astype(np.float32)
    dx, dy = ii - (x - i0), jj - (y - j0)
    u = (dx * math.cos(cap) + dy * math.sin(cap)) / lo
    v = -dx * math.sin(cap) + dy * math.cos(cap) - courbe * lo * u * u
    larg = la * np.clip(1 - u, 0, 1) ** 0.7 * np.clip(u * 6 + 0.5, 0, 1)
    m = np.clip(larg - np.abs(v) + 0.5, 0, 1) * (u > -0.05) * (u < 1)
    val = ton * (0.35 + 0.85 * np.clip(u, 0, 1)) + 0.10 * np.sign(v) * (np.abs(v) > 0.4)
    js, is_ = (np.arange(j0 - r, j0 + r + 1) % N)[:, None], (np.arange(i0 - r, i0 + r + 1) % N)[None]
    img[js, is_] = img[js, is_] * (1 - m) + val * m
    haut[js, is_] = np.maximum(haut[js, is_] * (1 - m * 0.6), m * (0.3 + 0.7 * np.clip(u, 0, 1)) * ton)


rnd = random.Random(12)
rng = np.random.default_rng(12)

# Rough : mèches d'herbe couchées, chacune dans son sens, du fond vers le dessus
sens = norme(flou(rng.standard_normal((N, N)), 42), 1.5)
rough = np.full((N, N), 0.22, np.float32)
hr = np.zeros((N, N), np.float32)
pas = 0.155 * PX
nb = int(N / pas)
pts = [((i + rnd.random()) * N / nb, (j + rnd.random()) * N / nb) for i in range(nb) for j in range(nb)]
pts += [(rnd.uniform(0, N), rnd.uniform(0, N)) for _ in range(len(pts) // 2)]
rnd.shuffle(pts)
for k, (x, y) in enumerate(pts):
    ton = rnd.uniform(0.50, 1.05) * (0.75 + 0.25 * k / len(pts))
    t0 = float(sens[int(y) % N, int(x) % N]) + rnd.uniform(-0.7, 0.7)
    q = rnd.randint(7, 12)
    for b in range(q):
        brins(rough, hr, x + rnd.gauss(0, 5), y + rnd.gauss(0, 5), t0 + (b / (q - 1) - 0.5) * 2.0, rnd.uniform(0.10, 0.20) * PX, rnd.uniform(1.8, 3.2),
              ton * rnd.uniform(0.8, 1.2), rnd.uniform(-.35, .35))
grand = norme(flou(rng.standard_normal((N, N)), 34), 1.0)
touffe = norme(flou(rough, 13), 1.0)
rough = norme(flou(rough, 0.9) - flou(rough, 40) * 0.6, 0.085)

# Herbe rase : petits coups de pinceau courts
ras = np.zeros((N, N), np.float32)
hs = np.zeros((N, N), np.float32)
for _ in range(15000):
    brins(ras, hs, rnd.uniform(0, N), rnd.uniform(0, N), rnd.uniform(0, 6.28), rnd.uniform(5, 11), rnd.uniform(1.0, 1.7),
          rnd.uniform(0.4, 1.0), rnd.uniform(-.3, .3))
ras = norme(ras - flou(ras, 25), 0.066) + norme(flou(rng.standard_normal((N, N)), 16), 0.022)

# Sable : grains, petits cailloux et creux doux (les sillons du râteau, qui suivent le bord, sont dans terrain.gdshader)
grains = norme(flou(rng.standard_normal((N, N)), 1.1), 1.0)
bosses = flou(rng.standard_normal((N, N)), 9)
sable = 0.030 * grains - 0.10 * (grains > 2.3) + 0.09 * (grains < -2.4) + norme(bosses - np.roll(bosses, 3, 1), 0.026) + norme(flou(rng.standard_normal((N, N)), 24), 0.02)


def pente(h, force):
    return (np.roll(h, 1, 1) - np.roll(h, -1, 1)) * force, (np.roll(h, 1, 0) - np.roll(h, -1, 0)) * force


def ecrire(nom, canaux):
    px = np.clip(np.stack(canaux, -1) + 0.5, 0, 1).astype(np.float32)
    im = bpy.data.images.new(nom, N, N, alpha=True)
    im.colorspace_settings.name = 'Non-Color'
    im.alpha_mode = 'CHANNEL_PACKED'
    im.pixels.foreach_set(px.reshape(-1))
    im.filepath_raw = os.path.join(DIR, nom + '.png')
    im.file_format = 'PNG'
    im.save()
    print('écrit', im.filepath_raw, [round(float(c.std()), 3) for c in canaux])


ecrire('dessin_sol', [ras, rough, sable, norme(touffe * 0.6 + grand * 0.8, 0.12)])
a, b = pente(flou(hs, 0.8), 0.25)
c, d = pente(flou(hr, 1.8), 0.34)
ecrire('dessin_normales', [np.clip(v, -.5, .5) for v in (a, b, c, d)])
