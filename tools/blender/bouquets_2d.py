"""Images des bouquets de feuilles des arbres stylisés (feuillage en 2D, demande du 21 déc.) : chaque bouquet de
la couronne est une image tournée vers la caméra (game/world/tree_feuilles.gdshader). Des centaines de petites
feuilles dessinées une à une, de l'arrière vers l'avant, chacune avec sa normale (une boule bosselée de feuilles),
un liseré sombre et une nervure claire : un feuillage net et « fini » même de près.

    python3 tools/blender/bouquets_2d.py

Écrit assets/parcours/objets/bouquets.png (couleur : multiplicateur de la teinte du bouquet, alpha = découpe) et
bouquets_n.png (normale vue de face : x à droite, y en haut, z vers l'œil ; alpha = occlusion).
Atlas 4 x 4 : une rangée par forme de feuille (ovale, ronde, érable, chêne), 4 variantes par rangée.
"""
import math
import os
import random

import numpy as np
from PIL import Image

PROJET = os.path.join(os.path.dirname(__file__), "..", "..")
SORTIE = os.path.join(PROJET, "assets", "parcours", "objets")
CASE = 512
SUR = 2  # suréchantillonnage
FORMES = ["ovale", "ronde", "erable", "chene"]
# Feuilles par bouquet et taille (fraction du rayon de l'image)
REGLAGE = {"ovale": (1150, 0.115), "ronde": (1300, 0.095), "erable": (820, 0.14), "chene": (1000, 0.125)}


def profil(forme, u, v):
    """Dans le repère de la feuille (u le long, de 0 à 1 ; v en travers, en fraction de la longueur) : dedans ?"""
    if forme == "ronde":
        w = 0.42 * np.power(np.clip(np.sin(np.pi * u), 0, 1), 0.65)
    elif forme == "erable":
        # Cinq pointes : rayon qui varie avec l'angle autour du centre de la feuille
        cx, cy = u - 0.5, v
        a = np.arctan2(cy, cx)
        r = np.hypot(cx, cy)
        lim = 0.34 + 0.16 * np.power(np.abs(np.cos(2.5 * (a - np.pi / 2))), 2.0)
        return r < lim
    elif forme == "chene":
        w = 0.30 * np.power(np.clip(np.sin(np.pi * u), 0, 1), 0.8) * (1.0 + 0.30 * np.sin(u * np.pi * 7.0))
    else:
        w = 0.28 * np.power(np.clip(np.sin(np.pi * u), 0, 1), 0.75) * (1.0 - 0.25 * u)
    return np.abs(v) < w


def bouquet(forme, graine):
    n = CASE * SUR
    rnd = random.Random(graine)
    couleur = np.zeros((n, n, 3), np.float32)
    normale = np.zeros((n, n, 3), np.float32)
    occl = np.zeros((n, n), np.float32)
    plein = np.zeros((n, n), bool)
    nb, taille = REGLAGE[forme]
    feuilles = []
    for _ in range(nb):
        # Sur une boule bosselée : plus de feuilles près du bord (silhouette découpée)
        r = math.sqrt(rnd.random()) * 0.80
        if rnd.random() < 0.30:
            r = 0.68 + rnd.random() * 0.20
        a = rnd.random() * math.tau
        x, y = r * math.cos(a), r * math.sin(a) * 0.92
        z = math.sqrt(max(0.0, 1.0 - min(1.0, r / 0.86) ** 2))
        prof = z + rnd.uniform(-0.15, 0.15)  # profondeur (les plus proches dessinées en dernier)
        feuilles.append((prof, x, y, z, a, r))
    feuilles.sort()
    ys, xs = np.mgrid[0:n, 0:n]
    px = (xs + 0.5) / n * 2.0 - 1.0
    py = 1.0 - (ys + 0.5) / n * 2.0
    # Fond : le creux du bouquet, sombre, sous les feuilles (on ne voit jamais le ciel au travers du milieu)
    rr = np.hypot(px, py / 0.92)
    ang = np.arctan2(py, px)
    bord = 0.66 + 0.05 * np.sin(ang * 7 + graine) + 0.04 * np.sin(ang * 13 + graine * 2.3)
    fond = rr < bord
    zf = np.sqrt(np.clip(1 - (rr / 0.86) ** 2, 0.0, 1.0))
    couleur[fond] = 0.50
    normale[fond] = np.stack([px / 0.86, py / 0.86, np.maximum(zf, 0.15)], -1)[fond]
    normale[fond] /= np.linalg.norm(normale[fond], axis=-1, keepdims=True)
    occl[fond] = 0.25
    plein |= fond
    for prof, x, y, z, a, r in feuilles:
        lo = taille * rnd.uniform(0.80, 1.2)
        # Orientée vers l'extérieur, avec du jeu ; les feuilles du centre en tous sens
        ang = a + rnd.uniform(-1.1, 1.1) if r > 0.35 else rnd.random() * math.tau
        ang += -0.35  # légèrement tombantes
        d = np.array([math.cos(ang), math.sin(ang)])
        p0 = np.array([x, y]) - d * lo * 0.25
        x0, x1 = int(((min(p0[0], p0[0] + d[0] * lo) - lo * 0.5 + 1) / 2) * n), int(((max(p0[0], p0[0] + d[0] * lo) + lo * 0.5 + 1) / 2) * n) + 1
        y0, y1 = int(((1 - max(p0[1], p0[1] + d[1] * lo) - lo * 0.5) / 2) * n), int(((1 - min(p0[1], p0[1] + d[1] * lo) + lo * 0.5) / 2) * n) + 1
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, n), min(y1, n)
        if x1 <= x0 or y1 <= y0:
            continue
        qx = px[y0:y1, x0:x1] - p0[0]
        qy = py[y0:y1, x0:x1] - p0[1]
        u = (qx * d[0] + qy * d[1]) / lo
        v = (-qx * d[1] + qy * d[0]) / lo
        dedans = profil(forme, u, v) & (u >= 0) & (u <= 1)
        if not dedans.any():
            continue
        # Bord de la feuille : le même profil, un peu rentré
        coeur = profil(forme, (u - 0.5) * 1.12 + 0.5, v * 1.22) & dedans
        # Normale : celle de la boule, penchée par la feuille (bombée en travers)
        nb_ = np.array([x / 0.86, y / 0.86, max(z, 0.12)])
        nb_ /= np.linalg.norm(nb_)
        incl = rnd.uniform(-0.8, 0.8)
        nf = np.zeros(dedans.shape + (3,), np.float32)
        nf[..., 0] = nb_[0] + (-d[1]) * v * 2.4 + d[0] * incl
        nf[..., 1] = nb_[1] + d[0] * v * 2.4 + d[1] * incl
        nf[..., 2] = nb_[2]
        nf /= np.linalg.norm(nf, axis=-1, keepdims=True)
        clair = rnd.uniform(0.74, 1.24)
        teinte = np.array([rnd.uniform(0.95, 1.05), 1.0, rnd.uniform(0.90, 1.08)]) * clair
        c = np.broadcast_to(teinte, dedans.shape + (3,)).copy()
        # Nervure claire, liseré sombre
        nerv = (np.abs(v) < 0.018) & (u > 0.08) & (u < 0.85) & (forme != "erable")
        c[nerv] *= 1.18
        c[dedans & ~coeur] *= 0.50
        ao = 0.45 + 0.55 * min(1.0, prof * 1.15)
        sl = (slice(y0, y1), slice(x0, x1))
        couleur[sl][dedans] = c[dedans]
        normale[sl][dedans] = nf[dedans]
        occl[sl][dedans] = ao
        plein[sl] |= dedans
    return couleur, normale, occl, plein


def reduit(a):
    s = a.shape
    return a.reshape(s[0] // SUR, SUR, s[1] // SUR, SUR, *s[2:]).mean(axis=(1, 3))


def etale(img, cov, iters=16):
    img = img.copy()
    pl = cov > 0.02
    for _ in range(iters):
        s = np.zeros_like(img)
        k = np.zeros(pl.shape, np.float32)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                m = np.roll(np.roll(pl, dy, 0), dx, 1)
                s += np.roll(np.roll(img, dy, 0), dx, 1) * m[..., None]
                k += m
        neuf = (~pl) & (k > 0)
        img[neuf] = s[neuf] / k[neuf][:, None]
        pl |= neuf
    return img


def faire():
    atlas_c = np.zeros((4 * CASE, 4 * CASE, 4), np.uint8)
    atlas_n = np.zeros((4 * CASE, 4 * CASE, 4), np.uint8)
    for r, forme in enumerate(FORMES):
        for k in range(4):
            c, nm, o, pl = bouquet(forme, 100 * r + k + 1)
            cov = reduit(pl.astype(np.float32))
            w = np.maximum(cov, 1e-4)[..., None]
            c = reduit(c * pl[..., None]) / w
            nm = reduit(nm * pl[..., None]) / w
            o = reduit(o * pl)[..., None] / w
            c, nm, o = etale(c, cov), etale(nm, cov), etale(o, cov)
            nm /= np.maximum(np.linalg.norm(nm, axis=-1, keepdims=True), 1e-4)
            y, x = r * CASE, k * CASE
            # Couleur : multiplicateur autour de 1, rangé à moitié (0..2 -> 0..255)
            atlas_c[y:y + CASE, x:x + CASE, :3] = np.clip(c * 127.5, 0, 255)
            atlas_c[y:y + CASE, x:x + CASE, 3] = np.clip(cov * 255, 0, 255)
            atlas_n[y:y + CASE, x:x + CASE, :3] = np.clip((nm * 0.5 + 0.5) * 255, 0, 255)
            atlas_n[y:y + CASE, x:x + CASE, 3] = np.clip(o[..., 0] * 255, 0, 255)
            print(forme, k)
    Image.fromarray(atlas_c).save(os.path.join(SORTIE, "bouquets.png"))
    Image.fromarray(atlas_n).save(os.path.join(SORTIE, "bouquets_n.png"))


faire()
