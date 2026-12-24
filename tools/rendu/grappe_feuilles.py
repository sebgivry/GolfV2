"""Grappe de feuilles dessinée (style dessin animé) pour le feuillage des arbres (game/world/tree_cartes.gdshader).
Image en niveaux de gris teintée par la couleur du bouquet : feuilles en goutte, nervure, bord sombre fin, plus
claires vers la pointe ; alpha = découpe des feuilles (bords nets, pas de carré). Deux grappes côte à côte :
feuilles allongées (feuillus, érable) et feuilles rondes (tremble, buisson).
Sortie : assets/parcours/objets/grappe_feuilles.png (1024 x 512).
python3 tools/rendu/grappe_feuilles.py
"""
import math
import os
import random

import numpy as np
from PIL import Image

S = 512  # une grappe
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "parcours", "objets", "grappe_feuilles.png")


def largeur(t, ronde):
    """Demi-largeur relative d'une feuille à la position t (0 base, 1 pointe)."""
    t = np.clip(t, 0.0, 1.0)
    if ronde:
        return np.maximum(np.sin(np.pi * t), 0.0) ** 0.7
    return np.maximum(np.sin(np.pi * t ** 0.8), 0.0) ** 1.15 * (1.0 - 0.2 * t)


def grappe(seed, ronde):
    """Dessin en numpy (dégradés continus) : chaque feuille recouvre les précédentes."""
    rnd = random.Random(seed)
    W = S * 2
    yy, xx = np.mgrid[0:W, 0:W].astype(np.float32)
    val = np.zeros((W, W), np.float32)
    alpha = np.zeros((W, W), np.float32)
    c = W / 2
    R = W * 0.40
    feuilles = []
    for k in range(110 if ronde else 90):
        r = R * math.sqrt(rnd.random())
        a = rnd.uniform(0, 2 * math.pi)
        px, py = c + r * math.cos(a), c + r * math.sin(a)
        # Au bord, les feuilles pointent vers l'extérieur ; au centre, n'importe où
        ang = a + rnd.uniform(-0.6, 0.6) if r > R * 0.35 else rnd.uniform(0, 2 * math.pi)
        long = W * (rnd.uniform(0.13, 0.17) if ronde else rnd.uniform(0.17, 0.23))
        larg = long * (0.40 if ronde else 0.27)
        # Le fond (prof faible) plus sombre ; les feuilles du centre et du haut sont devant
        prof = 0.55 * rnd.random() + 0.45 * (1.0 - r / R) * 0.8 + 0.2 * (1.0 - py / W)
        feuilles.append((prof, px, py, ang, long, larg))
    feuilles.sort()
    for prof, px, py, ang, long, larg in feuilles:
        ca, sa = math.cos(ang), math.sin(ang)
        bx, by = px - ca * long * 0.4, py - sa * long * 0.4
        x0, x1 = int(max(0, min(bx, bx + ca * long) - larg - 4)), int(min(W, max(bx, bx + ca * long) + larg + 4))
        y0, y1 = int(max(0, min(by, by + sa * long) - larg - 4)), int(min(W, max(by, by + sa * long) + larg + 4))
        if x1 <= x0 or y1 <= y0:
            continue
        X = xx[y0:y1, x0:x1] - bx
        Y = yy[y0:y1, x0:x1] - by
        u = (X * ca + Y * sa) / long  # le long de la feuille
        v = (-X * sa + Y * ca) / larg  # en travers (-1..1)
        w = largeur(u, ronde)
        q = np.abs(v) / np.maximum(w, 1e-3)  # 0 nervure, 1 bord
        dedans = (u >= 0) & (u <= 1) & (q < 1.0)
        # Couverture adoucie sur un pixel environ
        bord_px = (1.0 - q) * w * larg
        cov = np.clip(bord_px * 0.9, 0.0, 1.0) * ((u >= 0) & (u <= 1))
        v0 = 0.50 + 0.42 * prof
        shade = v0 * (0.78 + 0.30 * u)  # plus claire vers la pointe
        shade = shade * np.where(v < 0, 0.86, 1.0)  # un côté de la nervure à l'ombre
        shade = shade * (1.0 - 0.18 * np.clip((q - 0.80) / 0.2, 0, 1))  # bord un peu plus sombre
        shade = shade * (1.0 - 0.30 * np.clip(1.0 - np.abs(v) * larg / (W * 0.003), 0, 1) * (u < 0.9))  # nervure
        cov = cov * dedans
        val[y0:y1, x0:x1] = val[y0:y1, x0:x1] * (1 - cov) + shade * cov
        alpha[y0:y1, x0:x1] = np.maximum(alpha[y0:y1, x0:x1], cov)
    v = Image.fromarray(np.clip(val * 255, 0, 255).astype(np.uint8)).resize((S, S), Image.LANCZOS)
    a = Image.fromarray(np.clip(alpha * 255, 0, 255).astype(np.uint8)).resize((S, S), Image.LANCZOS)
    return np.asarray(v), np.asarray(a)


def etale(rgb, a):
    from scipy import ndimage
    plein = a > 127
    _, (iy, ix) = ndimage.distance_transform_edt(~plein, return_indices=True)
    return rgb[iy, ix]


img = np.zeros((S, 2 * S, 4), np.uint8)
for k, ronde in enumerate((False, True)):
    v, a = grappe(11 + 7 * k, ronde)
    v = etale(v, a)
    img[:, k * S:(k + 1) * S, 0] = v
    img[:, k * S:(k + 1) * S, 1] = v
    img[:, k * S:(k + 1) * S, 2] = v
    img[:, k * S:(k + 1) * S, 3] = a
Image.fromarray(img).save(OUT)
print("écrit", OUT)
