"""GolfV2 : éclairage précalculé du parcours de Longchamp (carte « ombre » de chaque trou).

Recalcule data/longchamp/trou_NN_ombre.bin à partir des arbres de course.json, sans refaire tout le
parcours (tools/longchamp/build_longchamp.py, qui demande le LiDAR) :
  R : part de soleil (255 au soleil ; 255 - 0,6 × ombre dans l'ombre des arbres)
  V : occlusion au pied des arbres (le ciel est en partie caché sous les couronnes)
  B : 255
Par rapport à la première version : soleil plus bas (24° au lieu de 30° : ombres plus longues, qui
traversent l'allée), carte deux fois plus fine (0,5 m), ombre des couronnes allongée dans l'axe du
soleil (une sphère éclairée en biais projette une ellipse), bord moins flou.
Le soleil doit rester celui de game/world/look.gdshaderinc (SUN_DIR) et de golf_world.gd.

    python tools/longchamp/make_shade.py
"""
import json
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
DATA = os.path.join(ROOT, "data", "longchamp")
RES = 0.5  # m par pixel
# Direction de la lumière (du soleil vers le sol), coordonnées du parcours (x, hauteur, y)
SUN_AZ = np.array([60.0, 50.0]) / math.hypot(60.0, 50.0)
SUN_ELEV = math.radians(24.0)
SUN = np.array([SUN_AZ[0] * math.cos(SUN_ELEV), -math.sin(SUN_ELEV), SUN_AZ[1] * math.cos(SUN_ELEV)])


def shade_hole(hole: dict) -> None:
    sd = hole["ombre"]
    x0, y0 = sd["x0"], sd["y0"]
    w_m, h_m = sd["nx"] * sd["res"], sd["ny"] * sd["res"]
    nx, ny = int(round(w_m / RES)), int(round(h_m / RES))
    sun_img = Image.new("L", (nx, ny), 0)
    ao_img = Image.new("L", (nx, ny), 0)
    ds, da = ImageDraw.Draw(sun_img), ImageDraw.Draw(ao_img)
    reach = np.array([SUN[0], SUN[2]]) / -SUN[1]  # déplacement au sol de l'ombre, par mètre de hauteur
    along = SUN_AZ
    across = np.array([-along[1], along[0]])
    stretch = 1.0 / math.sin(SUN_ELEV)  # une boule éclairée en biais : ombre allongée
    for tr in hole["arbres"]:
        x, y, size = tr[0], tr[1], tr[3]
        tint = math.fmod(abs(x * 12.9898 + y * 78.233) * 0.137, 1.0)
        hgt = tr[4] if len(tr) > 4 else (10.0 + 9.0 * tint) * size
        r = tr[5] * 0.85 if len(tr) > 4 else hgt * (0.28 + 0.06 * tint) * 0.85

        def px(p):
            return ((p[0] - x0) / RES, (p[1] - y0) / RES)

        for hz, rr, val in ((hgt * 0.62, r, 230), (hgt * 0.35, r * 0.75, 210)):
            c = np.array([x, y]) + reach * hz
            pts = []
            for k in range(20):
                a = k / 20.0 * math.tau
                q = c + along * math.cos(a) * rr * stretch * 0.85 + across * math.sin(a) * rr
                pts.append(px(q))
            ds.polygon(pts, fill=val)
        # le tronc
        ds.line([px((x, y)), px(np.array([x, y]) + reach * hgt * 0.45)], fill=170,
                width=max(1, int(0.5 / RES)))
        pa = px((x, y))
        ra = r * 1.3 / RES
        da.ellipse([pa[0] - ra, pa[1] - ra, pa[0] + ra, pa[1] + ra], fill=255)
    sun_a = np.asarray(sun_img.filter(ImageFilter.GaussianBlur(0.7 / RES)), dtype=np.float32)
    ao_a = np.asarray(ao_img.filter(ImageFilter.GaussianBlur(2.5 / RES)), dtype=np.float32)
    lit = np.clip(255 - sun_a * 0.6, 0, 255).astype(np.uint8)
    ao = np.clip(255 - ao_a * 0.3, 0, 255).astype(np.uint8)
    out = np.dstack([lit, ao, np.full_like(lit, 255)])
    Image.fromarray(out, "RGB").save(os.path.join(DATA, sd["image"]), "PNG", optimize=True)
    sd.update({"res": RES, "nx": nx, "ny": ny})


def main() -> None:
    path = os.path.join(DATA, "course.json")
    with open(path) as f:
        course = json.load(f)
    for hole in course["trous"]:
        shade_hole(hole)
        print("trou %2d : %d arbres" % (hole["trou"], len(hole["arbres"])))
    with open(path, "w") as f:
        json.dump(course, f, ensure_ascii=False, separators=(",", ":"))
    d = -SUN
    print("SUN_DIR (x, haut, y) = vec3(%.4f, %.4f, %.4f)" % (d[0], -SUN[1], d[2]))


if __name__ == "__main__":
    main()
