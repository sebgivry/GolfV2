"""Grains peints du style dessin : feuilles, aiguilles, écorces, pierre, bois. Répétables, sans ressource externe.

    PROJET=<dossier du projet> blender --background --factory-startup --python-exit-code 3 --python tools/blender/grains.py

Écrit dans assets/parcours/objets/ :
  grain_<arbre>.png (game/world/tree_dessin.gdshader) : R feuillage (feuilles ou aiguilles), V écorce (0,5 = la couleur
      peinte, relief éclairé de la gauche), B seconde teinte de l'écorce (mousse, lichen, marques du bouleau) ;
  feuilles.png (arbres lointains) : R feuilles, V aiguilles ;
  grain_objets.png (tee_props.gdshader) : R pierre, V bois (veines le long de v), B feuilles.
0,5 = neutre partout, sauf la seconde teinte (0 = rien).
"""
import math
import os
import random

import bpy
import numpy as np

N = 512
DIR = os.path.join(os.environ['PROJET'], 'assets', 'parcours', 'objets')
rng = np.random.default_rng(7)
JJ, II = np.mgrid[0:N, 0:N].astype(np.float32)


def bruit(sx, sy=None):
    """Bruit lissé, répétable, d'écart type 1 ; sx, sy : taille des taches en pixels."""
    sy = sy or sx
    f = np.fft.fftfreq(N)
    k = np.exp(-2 * math.pi ** 2 * ((f[:, None] * sy) ** 2 + (f[None] * sx) ** 2))
    a = np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * k))
    return ((a - a.mean()) / a.std()).astype(np.float32)


def norme(a, e, m=0.5):
    return (a - a.mean()) / a.std() * e + m


def lisse(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def relief(h, d=2):
    """Éclairage peint : côté gauche et haut clairs, côté opposé sombre."""
    return (h - np.roll(h, d, 1)) + 0.5 * (h - np.roll(h, -d, 0))


def feuilles(total=560, lo0=26, lo1=38):
    """Feuilles peintes une à une, du fond vers le dessus, avec nervures et ombre portée."""
    rnd = random.Random(4)
    img = np.full((N, N), 0.16, np.float32)
    for k in range(total):
        cx, cy, a = rnd.uniform(0, N), rnd.uniform(0, N), rnd.uniform(0, 2 * math.pi)
        lo = rnd.uniform(lo0, lo1)
        la = lo * rnd.uniform(0.42, 0.55)
        dx = (II - cx + N / 2) % N - N / 2
        dy = (JJ - cy + N / 2) % N - N / 2
        ombre = np.clip(1.25 - np.hypot(dx - 3, dy + 3) / lo, 0, 1)
        img *= 1 - 0.30 * lisse(0, 0.6, ombre)
        u = (dx * math.cos(a) + dy * math.sin(a)) / lo
        v = (-dx * math.sin(a) + dy * math.cos(a)) / la
        bord = np.clip(1 - u * u, 0, 1) ** 0.8 * np.where(u > 0, 1 - 0.25 * u, 1) * (1 + 0.05 * np.sin(u * 22))
        m = np.clip((bord - np.abs(v)) * la * 0.8, 0, 1) * (np.abs(u) < 1)
        ton = 0.30 + 0.50 * k / total + rnd.uniform(-0.08, 0.08)
        nerv = np.abs(((u - np.abs(v) * 0.45) * 4.5) % 1 - 0.5)
        val = ton + 0.16 * u + 0.08 * np.sign(v) - 0.13 * (np.abs(v) < 0.07) - 0.05 * (nerv < 0.09)
        img = img * (1 - m) + val * m
    return np.clip(norme(img, 0.19), 0, 1)


def aiguilles(total=5200):
    """Rameaux d'aiguilles couchés vers le bas de la jupe (v croissant dans le jeu), pointes claires."""
    rnd = random.Random(9)
    img = np.full((N, N), 0.15, np.float32)
    for k in range(total):
        x, y, a = rnd.uniform(0, N), rnd.uniform(0, N), rnd.gauss(0, 0.42)
        lo, la = rnd.uniform(26, 52), rnd.uniform(1.6, 3.0)
        r = int(lo + 4)
        j0, i0 = int(y), int(x)
        jj, ii = np.mgrid[-r:r + 1, -r:r + 1].astype(np.float32)
        u = (-jj * math.cos(a) + ii * math.sin(a)) / lo
        v = jj * math.sin(a) + ii * math.cos(a)
        m = np.clip(la * np.clip(1 - u, 0, 1) ** 0.6 - np.abs(v) + 0.5, 0, 1) * (u > 0) * (u < 1)
        val = (0.25 + 0.45 * k / total + rnd.uniform(-.08, .08)) * (0.6 + 0.75 * u) + 0.05 * np.sign(v)
        js, is_ = (np.arange(j0 - r, j0 + r + 1) % N)[:, None], (np.arange(i0 - r, i0 + r + 1) % N)[None]
        img[js, is_] = img[js, is_] * (1 - m) + val * m
    return np.clip(norme(img, 0.18), 0, 1)


def crevasses(sx, sy, fond, large):
    """Écorce crevassée : réseau de sillons étirés vers le haut autour de plaques bombées."""
    # Sillons de largeur et de profondeur inégales (jamais un trait régulier), plaques rongées par des fissures fines
    a, b = np.abs(bruit(sx, sy)), np.abs(bruit(sx * 1.4, sy * 0.7))
    k = 1.0 + 0.45 * np.clip(bruit(sx * 2, sy), -1.6, 1.6)
    h = lisse(-0.05, 1.0, np.minimum(a, b * 1.2) / (large * np.clip(k, 0.35, 2)))
    fin = lisse(0.0, 0.5, np.abs(bruit(sx * 0.45, sy * 0.6)))
    h = h * (0.72 + 0.28 * fin)
    fibres = bruit(1.5, 14) * 0.045
    return np.clip(0.5 + (h - h.mean()) * fond + relief(h) * 0.42 + fibres + bruit(30, 70) * 0.05, 0.05, 1)


def mousse(seuil):
    return lisse(seuil, seuil + 0.7, bruit(26, 34) + 0.45 * bruit(5))


def bouleau():
    """Écorce blanche : lenticelles en tirets, quelques chevrons noirs, lambeaux qui se soulèvent."""
    rnd = random.Random(5)
    g = 0.60 + bruit(60, 12) * 0.022 + bruit(2.2, 1.1) * 0.012
    m = np.zeros((N, N), np.float32)
    for k in range(150):
        x, y = rnd.uniform(0, N), rnd.uniform(0, N)
        lo, la = rnd.uniform(6, 34) * (1.7 if k % 9 == 0 else 1), rnd.uniform(1.2, 2.8)
        dx, dy = (II - x + N / 2) % N - N / 2, (JJ - y - 3 * np.sin(II / 31 + k) + N / 2) % N - N / 2
        m = np.maximum(m, np.clip(la * np.clip(1 - (dx / lo) ** 2, 0, 1) ** 0.5 - np.abs(dy) + 0.5, 0, 1) * rnd.uniform(0.45, 0.95))
    for k in range(7):  # cicatrices de branches : un chevron et son œil
        x, y, t = rnd.uniform(0, N), (k + rnd.random()) * N / 7, rnd.uniform(22, 40)
        dx, dy = (II - x + N / 2) % N - N / 2, (JJ - y + N / 2) % N - N / 2
        ch = np.clip(7 * np.clip(1 - np.abs(dx) / t, 0, 1) - np.abs(dy + np.abs(dx) * 0.45) + 0.5, 0, 1)
        oe = np.clip(1.4 - np.hypot(dx / (t * 0.28), (dy + 2) / (t * 0.22)), 0, 1)
        m = np.maximum(m, np.maximum(ch, oe))
    for _ in range(9):  # lambeaux : ombre dessous, dessous rosé
        x, y, lo = rnd.uniform(0, N), rnd.uniform(0, N), rnd.uniform(40, 90)
        dx, dy = (II - x + N / 2) % N - N / 2, (JJ - y - 5 * np.sin(II / 23) + N / 2) % N - N / 2
        e = np.clip(1 - (dx / lo) ** 2, 0, 1)
        g += 0.10 * e * np.exp(-((dy - 4) / 3.5) ** 2) - 0.22 * e * np.exp(-((dy + 4) / 3.0) ** 2)
    return np.clip(g, 0, 1), m


def ecrire(nom, canaux):
    px = np.ones((N, N, 4), np.float32)
    for k, c in enumerate(canaux):
        px[..., k] = np.clip(c, 0, 1)
    im = bpy.data.images.new(nom, N, N, alpha=False)
    im.colorspace_settings.name = 'Non-Color'
    im.pixels.foreach_set(px.reshape(-1))
    im.filepath_raw = os.path.join(DIR, nom + '.png')
    im.file_format = 'PNG'
    im.save()
    print('écrit', im.filepath_raw)


F, A = feuilles(), aiguilles()
ecrire('grain_feuillu', (F, crevasses(7, 30, 0.50, 0.95), mousse(0.6)))
ecrire('grain_feuillu_b', (F, crevasses(10, 24, 0.58, 0.90), mousse(0.8)))
ecrire('grain_erable', (F, crevasses(12, 80, 0.40, 0.75), mousse(0.4)))
ecrire('grain_sapin', (A, crevasses(9, 11, 0.46, 0.80), mousse(0.9)))
G, M = bouleau()
ecrire('grain_tremble', (F, G, M))
ecrire('feuilles', (F, A, F))

# Pierre : piqûres, fissures fines, plages claires de lichen
fis = np.abs(bruit(34, 22))
pierre = 0.5 + bruit(20) * 0.045 + relief(bruit(5), 1) * 0.10 + bruit(1.3) * 0.035 - 0.30 * (1 - lisse(0.0, 0.055, fis)) \
    + 0.16 * lisse(1.15, 1.5, bruit(15) + 0.3 * bruit(3))
# Bois : veines étirées, cernes, fentes
onde = bruit(50, 170)
veine = np.sin(II * 2 * math.pi * 15 / N + onde * 2.6)
bois = 0.5 + 0.075 * veine + bruit(1.4, 46) * 0.055 - 0.20 * lisse(1.9, 2.6, bruit(2.2, 60)) + bruit(70, 120) * 0.03
ecrire('grain_objets', (pierre, bois, F))
