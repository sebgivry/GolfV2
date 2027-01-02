"""Plans des trous pour les menus (vue du dessus illustrée, départ en bas, green en haut).

    python3 tools/menu/plans_trous.py            # les 18 trous de Longchamp
Lit les mêmes cartes que le jeu (data/longchamp/trou_NN_carte.bin, _green.bin et course.json)
et écrit assets/menu/longchamp/trou_NN.jpg (numpy, pillow).
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ICI = os.path.dirname(os.path.abspath(__file__))
RACINE = os.path.normpath(os.path.join(ICI, "..", ".."))
PARCOURS = os.environ.get("PARCOURS", "longchamp")
DATA = os.path.join(RACINE, "data", PARCOURS)
SORTIE = os.path.join(RACINE, "assets", "menu", PARCOURS)

W, H = 420, 700  # image finale (portrait)
SS = 2  # suréchantillonnage (bords lisses)

ROUGH = np.array([62, 128, 52])
ROUGH2 = np.array([48, 104, 42])
HORS = np.array([36, 74, 38])
ALLEE = np.array([118, 190, 74])
ALLEE2 = np.array([104, 176, 64])
GREEN = np.array([150, 222, 96])
COLLET = np.array([122, 200, 80])
SABLE = np.array([240, 224, 172])
SABLE_BORD = np.array([210, 186, 128])
EAU = np.array([52, 150, 214])
EAU_BORD = np.array([150, 214, 245])


def smooth(d, w):
    """0 dehors, 1 dedans, transition douce de largeur w (m) au bord (d : distance signée)."""
    return np.clip(0.5 - d / w, 0.0, 1.0)


def mix(img, col, a):
    a = a[..., None]
    return img * (1 - a) + col * a


def plan(h, cible):
    n = int(h["trou"])
    c = h["carte"]
    carte = np.asarray(Image.open(os.path.join(DATA, c["image"])), dtype=np.float32)
    sd = (carte - 128.0) / float(c["echelle"])  # (ny, nx, 4) : allée, sable, eau, autres greens
    x0, y0, res = c["x0"], c["y0"], c["res"]
    g = h["green"]
    # Cadre : l'axe du trou et le green, avec une marge, au format de l'image
    axe = np.array(h["axe"], dtype=np.float32)
    pts = np.vstack([axe, [[g["cx"], g["cy"]]], [[0.0, 0.0]]])
    xmin, ymin = pts.min(0) - [40, 30]
    xmax, ymax = pts.max(0) + [40, 40]
    cx, cy = (xmin + xmax) / 2, (ymin + ymax) / 2
    sw, sh = xmax - xmin, ymax - ymin
    k = max(sw / W, sh / H)  # m par pixel
    wpx, hpx = W * SS, H * SS
    mpp = k / SS
    # x du parcours : vers la GAUCHE de qui regarde le green (comme en jeu) -> x décroît vers la droite
    xs = cx - (np.arange(wpx) - wpx / 2 + 0.5) * mpp
    ys = cy - (np.arange(hpx) - hpx / 2 + 0.5) * mpp  # y vers le haut (green en haut)
    X, Y = np.meshgrid(xs, ys)
    # Lecture des distances (plus proche voisin sur une grille de 0,5 m : assez fin)
    u = np.clip(((X - x0) / res).astype(int), 0, carte.shape[1] - 1)
    v = np.clip(((Y - y0) / res).astype(int), 0, carte.shape[0] - 1)
    dehors_carte = (X < x0) | (Y < y0) | (X > x0 + carte.shape[1] * res) | (Y > y0 + carte.shape[0] * res)
    d = sd[v, u]
    d[dehors_carte] = 16.0
    # Green (coordonnées du green : origine au coin, comme CourseMap.green_sdf)
    gi = np.asarray(Image.open(os.path.join(DATA, g["image"])), dtype=np.float32)
    gx = (X - (g["cx"] - g["w"] / 2)) / g["res"]
    gy = (Y - (g["cy"] - g["h"] / 2)) / g["res"]
    ing = (gx >= 0) & (gy >= 0) & (gx < gi.shape[1]) & (gy < gi.shape[0])
    gd = np.full(X.shape, 16.0, np.float32)
    gd[ing] = (gi[gy[ing].astype(int), gx[ing].astype(int)] - 128.0) / float(g["echelle"])

    # Rough avec de grandes taches douces
    rng = np.random.default_rng(n)
    tache = Image.fromarray((rng.random((hpx // 40 + 2, wpx // 40 + 2)) * 255).astype(np.uint8))
    tache = np.asarray(tache.resize((wpx, hpx), Image.BICUBIC), dtype=np.float32)[..., None] / 255.0
    img = ROUGH * (1 - tache * 0.5) + ROUGH2 * (tache * 0.5)
    # Hors limites
    lim = [(p[0], p[1]) for p in h["limites"]]
    if len(lim) > 2:
        m = Image.new("L", (wpx, hpx), 0)
        poly = [(-(px - cx) / mpp + wpx / 2, -(py - cy) / mpp + hpx / 2) for px, py in lim]
        ImageDraw.Draw(m).polygon(poly, fill=255)
        dedans = np.asarray(m.filter(ImageFilter.GaussianBlur(3 * SS)), dtype=np.float32) / 255.0
        img = mix(img, HORS, 1 - dedans)
    # Allée avec bandes de tonte
    bande = ((np.floor(Y / 9.0) % 2) == 0)
    allee = np.where(bande[..., None], ALLEE, ALLEE2)
    img = img * (1 - smooth(d[..., 0], 1.2)[..., None]) + allee * smooth(d[..., 0], 1.2)[..., None]
    # Autres greens et green du trou (collet autour)
    img = mix(img, COLLET, np.maximum(smooth(gd - 1.6, 0.8), smooth(d[..., 3] - 1.6, 0.8)))
    img = mix(img, GREEN, np.maximum(smooth(gd, 0.6), smooth(d[..., 3], 0.6)))
    # Sable : bord plus foncé
    img = mix(img, SABLE_BORD, smooth(d[..., 1], 0.6))
    img = mix(img, SABLE, smooth(d[..., 1] + 0.7, 0.6))
    # Eau : bord clair
    img = mix(img, EAU_BORD, smooth(d[..., 2], 0.6))
    img = mix(img, EAU, smooth(d[..., 2] + 1.2, 0.8))

    im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB")

    def P(px, py):
        return (-(px - cx) / mpp + wpx / 2, -(py - cy) / mpp + hpx / 2)

    # Arbres : ombre portée, puis couronne avec un reflet
    arbres = [a for a in h.get("arbres", []) if xmin - 20 < a[0] < xmax + 20 and ymin - 20 < a[1] < ymax + 20]
    ombre = Image.new("L", (wpx, hpx), 0)
    od = ImageDraw.Draw(ombre)
    for a in arbres:
        r = max(2.0, float(a[5]) if len(a) > 5 else 4.0) / mpp
        x, y = P(a[0], a[1])
        od.ellipse([x - r + r * 0.35, y - r + r * 0.45, x + r + r * 0.35, y + r + r * 0.45], fill=110)
    ombre = ombre.filter(ImageFilter.GaussianBlur(2 * SS))
    im = Image.composite(Image.new("RGB", im.size, (10, 30, 12)), im, ombre)
    dr = ImageDraw.Draw(im)
    for a in sorted(arbres, key=lambda a: -a[1]):
        r = max(2.0, float(a[5]) if len(a) > 5 else 4.0) / mpp
        x, y = P(a[0], a[1])
        conifere = int(a[2]) >= 2 if len(a) > 2 else False
        base = (34, 84, 44) if conifere else (46, 108, 44)
        clair = (60, 120, 62) if conifere else (78, 148, 62)
        dr.ellipse([x - r, y - r, x + r, y + r], fill=base)
        dr.ellipse([x - r * 0.75, y - r * 0.8, x + r * 0.35, y + r * 0.3], fill=clair)

    # Ligne de jeu (pointillés le long de l'axe, jusqu'au drapeau)
    pin = (g["cx"] - g["w"] / 2 + g["drapeau"][0], g["cy"] - g["h"] / 2 + g["drapeau"][1])
    chemin = [tuple(p) for p in axe] + [pin]
    pas, t = 7.0, 0.0
    for (ax, ay), (bx, by) in zip(chemin, chemin[1:]):
        L = math.hypot(bx - ax, by - ay)
        while t < L:
            f = t / max(L, 1e-6)
            x, y = P(ax + (bx - ax) * f, ay + (by - ay) * f)
            rr = 1.6 * SS
            dr.ellipse([x - rr, y - rr, x + rr, y + rr], fill=(255, 255, 255))
            t += pas
        t -= L
    # Départ et drapeau
    tx, ty = P(0.0, 0.0)
    s = 4.5 * SS
    dr.rounded_rectangle([tx - s * 1.6, ty - s, tx + s * 1.6, ty + s], radius=s * 0.6, fill=(255, 255, 255))
    px, py = P(*pin)
    dr.ellipse([px - 3 * SS, py - 3 * SS, px + 3 * SS, py + 3 * SS], fill=(20, 30, 20))
    dr.line([px, py, px, py - 26 * SS], fill=(255, 255, 255), width=int(2 * SS))
    dr.polygon([(px, py - 26 * SS), (px + 15 * SS, py - 21 * SS), (px, py - 16 * SS)], fill=(235, 60, 50))

    im = im.resize((W, H), Image.LANCZOS)
    im.save(cible, quality=86)


def main():
    course = json.load(open(os.path.join(DATA, "course.json")))
    os.makedirs(SORTIE, exist_ok=True)
    seuls = [int(a) for a in sys.argv[1:]]
    for h in course["trous"]:
        if seuls and int(h["trou"]) not in seuls:
            continue
        cible = os.path.join(SORTIE, "trou_%02d.jpg" % int(h["trou"]))
        plan(h, cible)
        print(cible)


if __name__ == "__main__":
    main()
