"""GolfV2 : ciel photo, tiré d'un panorama Poly Haven (CC0), pour game/world/sky.gdshader.

On garde la moitié haute du panorama (de l'horizon au zénith), réduite à 4096 × 1024 :
    ligne du haut = zénith, ligne du bas = horizon ; colonne u = azimut.
Le soleil du panorama est à u = SUN_U, 51° de hauteur : le shader tourne le ciel pour le placer
dans la direction du soleil du jeu (look.gdshaderinc, SUN_DIR).

    python tools/ciel/make_sky.py
"""
import os
import subprocess

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
ASSET = "kloofendal_48d_partly_cloudy_puresky"
URL = f"https://dl.polyhaven.org/file/ph-assets/HDRIs/extra/Tonemapped%20JPG/{ASSET}.jpg"
CACHE = os.path.join(os.environ.get("TMPDIR", "/tmp"), "golfv2_ciel", ASSET + ".jpg")
OUT = os.path.join(ROOT, "assets", "ciel", "ciel.jpg")
SUN_U = 0.597  # position du soleil dans le panorama (mesurée : pixel le plus lumineux, 51° de haut)


def main() -> None:
    if not os.path.exists(CACHE):
        os.makedirs(os.path.dirname(CACHE), exist_ok=True)
        subprocess.check_call(["curl", "-sSL", "-o", CACHE, URL])
    Image.MAX_IMAGE_PIXELS = None
    im = Image.open(CACHE).convert("RGB")
    w, h = im.size
    top = im.crop((0, 0, w, h // 2)).resize((4096, 1024), Image.LANCZOS)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    top.save(OUT, quality=92)
    print("ok", OUT)


if __name__ == "__main__":
    main()
