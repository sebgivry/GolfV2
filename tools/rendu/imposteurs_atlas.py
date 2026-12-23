"""Assemble les images des arbres vus de loin (tools/rendu/imposteurs.gd) en deux atlas :
assets/parcours/objets/arbres_images.png   : couleur sans lumière (sRGB), alpha = couverture
assets/parcours/objets/arbres_images_n.png : normale (RGB), occlusion (A)
Deux rangées par modèle, de 17 cases : 8 côtés à 4° puis 8 à 19°, vue d'en haut ;
8 côtés à 34° puis 8 à 49° (la 17e case vide).
python3 tools/rendu/imposteurs_atlas.py dossier_des_rendus
"""
import json
import os
import sys

import numpy as np
from PIL import Image

SRC = sys.argv[1]
DST = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "parcours", "objets")
CELL = 192
VUES = 17
VUES_FAITES = 33  # 8 côtés x 4 hauteurs + vue d'en haut
LISTE = list(range(8))
if len(sys.argv) > 4:  # essais : dossier de sortie, côté d'une case, modèles (ex. 0,2)
    DST, CELL, LISTE = sys.argv[2], int(sys.argv[3]), [int(x) for x in sys.argv[4].split(",")]
MODELES = len(LISTE)


def reduit(a):
    """Réduit de moitié (moyenne 2x2)."""
    a = a.astype(np.float32)
    return (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]) * 0.25


def etale(rgb, cov):
    """Couleurs des pixels vides : celles des pixels pleins voisins (pas de liseré sombre dans les mipmaps)."""
    rgb = rgb.copy()
    plein = cov > 0.02
    for _ in range(24):
        if plein.all():
            break
        s = np.zeros_like(rgb)
        n = np.zeros(plein.shape, np.float32)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                m = np.roll(np.roll(plein, dy, 0), dx, 1)
                s += np.roll(np.roll(rgb, dy, 0), dx, 1) * m[..., None]
                n += m
        neuf = (~plein) & (n > 0)
        rgb[neuf] = s[neuf] / n[neuf][:, None]
        plein = plein | neuf
    moy = rgb[cov > 0.5].mean(0) if (cov > 0.5).any() else np.zeros(3)
    rgb[~plein] = moy
    return rgb


couleur = np.zeros((2 * MODELES * CELL, VUES * CELL, 4), np.uint8)
normale = np.zeros((2 * MODELES * CELL, VUES * CELL, 4), np.uint8)
for r, m in enumerate(LISTE):
    for v in range(VUES_FAITES):
        p1 = np.asarray(Image.open(f"{SRC}/m{m}_p1_v{v:02d}.png").convert("RGBA"))
        p2 = np.asarray(Image.open(f"{SRC}/m{m}_p2_v{v:02d}.png").convert("RGBA"))
        p3 = np.asarray(Image.open(f"{SRC}/m{m}_p3_v{v:02d}.png").convert("RGBA"))
        cov = reduit(p1[..., 3]) / 255.0
        # Moyennes pondérées par la couverture (les pixels vides sont noirs)
        w = np.maximum(reduit(p1[..., 3:4].astype(np.float32)), 1e-3)
        c = reduit(p1[..., :3] * (p1[..., 3:4] / 255.0)) / (w / 255.0)
        n = reduit(p2[..., :3] * (p2[..., 3:4] / 255.0)) / (w / 255.0)
        o = reduit(p3[..., :1] * (p3[..., 3:4] / 255.0)) / (w / 255.0)
        c = etale(c, cov)
        n = etale(n, cov)
        o = etale(o, cov)
        if v == 32:  # vue d'en haut
            rr, col = 0, 16
        else:
            e, a = v // 8, v % 8
            rr, col = e // 2, (e % 2) * 8 + a
        y, x = (2 * r + rr) * CELL, col * CELL
        couleur[y:y + CELL, x:x + CELL, :3] = np.clip(c, 0, 255)
        # Couverture renforcée : les pointes fines (sapins) disparaissaient sous le seuil de 0,5 du jeu
        couleur[y:y + CELL, x:x + CELL, 3] = np.clip(np.power(cov, 0.55) * 255.0, 0, 255)
        normale[y:y + CELL, x:x + CELL, :3] = np.clip(n, 0, 255)
        normale[y:y + CELL, x:x + CELL, 3] = np.clip(o[..., 0], 0, 255)
Image.fromarray(couleur).save(os.path.join(DST, "arbres_images.png"))
Image.fromarray(normale).save(os.path.join(DST, "arbres_images_n.png"))
cad = json.load(open(f"{SRC}/cadres.json"))
json.dump(cad, open(os.path.join(DST, "arbres_images.json"), "w"), indent=1)
print("atlas", couleur.shape)
