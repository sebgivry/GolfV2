"""Images lisses des arbres (une seule façon de les dessiner, à toutes les distances : tree_sprite.gdshader).
Prend les rendus de tools/rendu/imposteurs.gd lancé avec SPRITE=1 CASE=1024 MAILLAGE=pres (4 côtés à 10°,
3 passes : couleur sans lumière, normale, occlusion + feuille) et les adoucit : contour du feuillage arrondi,
ombrage lissé (plus de facettes ni de grain qui scintillent), puis les réduit de moitié. Le tronc reste net.
Sorties (assets/parcours/objets/) :
  arbres_sprites.png   : couleur sans lumière (sRGB), alpha = couverture
  arbres_sprites_n.png : normale dans le plan de l'image (x droite, y haut, z vers la caméra), occlusion (A)
  arbres_sprites.json  : par modèle, [centre en hauteur, côté de l'image] (repère du modèle)
Une rangée par modèle, une colonne par côté (4 versions de l'arbre : chaque arbre en prend une au hasard).
python3 tools/rendu/arbres_sprites.py dossier_des_rendus   (demande numpy, pillow, scipy)
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

SRC = sys.argv[1]
DST = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "parcours", "objets")
MODELES = 8
COTES = 4
ELEV = math.radians(10.0)
CELL = 512  # après réduction de moitié

# Douceur, en pixels du rendu (1024)
FLOU_CONTOUR = 9.0  # arrondit la découpe des bouquets
FLOU_NORMALE = 11.0  # efface les facettes
FLOU_COULEUR = 5.0  # efface le grain des feuilles


def charge(m, p, v):
    return np.asarray(Image.open(f"{SRC}/m{m}_p{p}_v{v:02d}.png").convert("RGBA")).astype(np.float32) / 255.0




def flou_pondere(x, w, s, w2=None):
    """Flou gaussien de x pondéré par w (les pixels vides ne tirent pas la moyenne vers 0). Là où w ne couvre
    presque rien (dessous du feuillage, vu de dos), on reprend le flou pondéré par w2."""
    num = ndimage.gaussian_filter(x * w[..., None], (s, s, 0))
    den = ndimage.gaussian_filter(w, s)[..., None]
    r = num / np.maximum(den, 1e-4)
    if w2 is not None:
        r2 = flou_pondere(x, w2, s)
        r = np.where(den > 0.05, r, r2)
    return r


def reduit(a):
    return (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]) * 0.25


def etale(rgb, plein):
    """Couleurs des pixels vides : celles des pixels pleins les plus proches (pas de liseré dans les mipmaps)."""
    if plein.all():
        return rgb
    _, (iy, ix) = ndimage.distance_transform_edt(~plein, return_indices=True)
    return rgb[iy, ix]


couleur = np.zeros((MODELES * CELL, COTES * CELL, 4), np.uint8)
normale = np.zeros((MODELES * CELL, COTES * CELL, 4), np.uint8)
for m in range(MODELES):
    for v in range(COTES):
        p1, p2, p3 = charge(m, 1, v), charge(m, 2, v), charge(m, 3, v)
        cov = p1[..., 3]
        feuille = (p3[..., 1] > 0.5) & (cov > 0.5)
        # Bois : seulement le vrai bois (le bord du feuillage, à moitié feuille, restait net et sombre)
        bois = (cov > 0.5) & (p3[..., 1] < 0.05)
        # Brindilles de moins de 5 pixels de large (pointe des sapins, bouts de branches) : traits noirs isolés
        bois = ndimage.binary_opening(bois, iterations=2)
        # Seulement le tronc et ce qui y tient (une bande du bord d'un sapin était marquée comme du bois)
        lab, nb = ndimage.label(bois)
        if nb > 1:
            ys, xs = np.nonzero(bois)
            bois = lab == lab[ys.max(), xs[ys.argmax()]]
        feuille = feuille | ((cov > 0.5) & ~bois)
        # Contour du feuillage : flou puis seuil adouci (bords ronds, sans dents de triangles)
        fc = ndimage.gaussian_filter(np.where(feuille, cov, 0.0), FLOU_CONTOUR)
        fc = np.clip((fc - 0.42) / 0.16, 0.0, 1.0)
        fc = fc * fc * (3.0 - 2.0 * fc)
        cov2 = np.maximum(fc, np.where(bois, cov, 0.0) * (1.0 - fc))
        w_f = feuille.astype(np.float32)
        # Normales : dans le repère de la vue, lissées sur le feuillage
        az = 2.0 * math.pi * v / COTES
        d = np.array([math.sin(az) * math.cos(ELEV), math.sin(ELEV), math.cos(az) * math.cos(ELEV)])
        r = np.cross([0.0, 1.0, 0.0], d)
        r /= np.linalg.norm(r)
        u = np.cross(d, r)
        n = p2[..., :3] * 2.0 - 1.0
        nv = np.stack([n @ r, n @ u, n @ d], -1)
        # Les faces retournées (bord des bouquets, vues de dos) ne comptent pas : elles faisaient un liseré sombre
        w_n = w_f * np.clip(nv[..., 2] * 4.0, 0.0, 1.0)
        nf = flou_pondere(nv, w_n, FLOU_NORMALE, w_f)
        nf[..., 2] = np.maximum(nf[..., 2], 0.25)
        # Le feuillage gagné par l'arrondi du contour prend la normale lissée voisine (déjà le cas avec le flou)
        nv = np.where(bois[..., None], nv, nf)
        nv[..., 2] = np.maximum(nv[..., 2], 0.15)  # bord du tronc vu de dos : pas de liseré noir
        nv /= np.maximum(np.linalg.norm(nv, axis=-1, keepdims=True), 1e-4)
        # Couleur et occlusion : grain des feuilles adouci
        alb = p1[..., :3]
        albf = flou_pondere(alb, w_n, FLOU_COULEUR, w_f)
        alb = np.where(bois[..., None], alb, albf)
        ao = p3[..., :1]
        aof = flou_pondere(ao, w_n, FLOU_NORMALE, w_f)
        ao = np.where(bois[..., None], ao, aof)
        plein = cov2 > 0.02
        # Réduction de moitié (les pixels vides prennent d'abord la valeur des pleins voisins)
        alb = reduit(etale(alb, feuille | bois))
        nv = reduit(etale(nv, feuille | bois))
        ao = reduit(etale(ao, feuille | bois))
        c2 = reduit(cov2)
        y, x = m * CELL, v * CELL
        couleur[y:y + CELL, x:x + CELL, :3] = np.clip(alb * 255.0 + 0.5, 0, 255)
        couleur[y:y + CELL, x:x + CELL, 3] = np.clip(c2 * 255.0 + 0.5, 0, 255)
        normale[y:y + CELL, x:x + CELL, :3] = np.clip((nv * 0.5 + 0.5) * 255.0 + 0.5, 0, 255)
        normale[y:y + CELL, x:x + CELL, 3] = np.clip(ao[..., 0] * 255.0 + 0.5, 0, 255)
    print("modèle", m)
Image.fromarray(couleur).save(os.path.join(DST, "arbres_sprites.png"))
Image.fromarray(normale).save(os.path.join(DST, "arbres_sprites_n.png"))
cad = json.load(open(f"{SRC}/cadres.json"))
json.dump({k: c[:2] for k, c in cad.items()}, open(os.path.join(DST, "arbres_sprites.json"), "w"), indent=1)
print("atlas", couleur.shape)
