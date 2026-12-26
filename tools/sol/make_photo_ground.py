"""GolfV2 : textures photo du sol, tirées de scans Poly Haven (CC0), pour le shader du terrain.

Les scans gardent leur relief et leur grain (brins, touffes, grains de sable), mais pas leur couleur :
la teinte de chaque surface reste celle de la palette (game/world/look.gdshaderinc), choisie pour que
l'allée, le rough et le green se distinguent bien. On garde donc, pour chaque scan, le rapport entre la
luminance d'un pixel et la luminance moyenne autour de lui (passe-haut), codé autour de 0,5 :
    valeur 0,5 = couleur de la palette, 0,25 = deux fois plus sombre, 0,75 = 1,5 fois plus clair.
Le passe-haut est fait par FFT (images raccordables : le résultat reste raccordable).

  assets/sol/photo_sol.png       R gazon ras (leafy_grass), V rough (sparse_grass, luminance),
                                 B sable (sand_01), A touffes du rough (sparse_grass, part verte)
  assets/sol/photo_normales.png  RG normale du gazon ras, BA normale du rough (OpenGL, 0,5 = plat)

Les scans font 2 m (herbes) et 1,5 m (sable) de côté ; ils sont réduits à 1024 px.

    python tools/sol/make_photo_ground.py      (télécharge les scans 2K de Poly Haven, ~25 Mo)
"""
import io
import json
import os
import subprocess
import sys

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "sol")
CACHE = os.path.join(os.environ.get("TMPDIR", "/tmp"), "golfv2_sol")
N = 1024
SCANS = {"gazon": "leafy_grass", "rough": "sparse_grass", "sable": "sand_01"}


def fetch(asset: str, kind: str) -> Image.Image:
    """Image 2K d'un scan Poly Haven (curl : l'API refuse urllib)."""
    os.makedirs(CACHE, exist_ok=True)
    path = os.path.join(CACHE, f"{asset}_{kind}_2k.jpg")
    if not os.path.exists(path):
        info = json.loads(subprocess.check_output(["curl", "-sSL", f"https://api.polyhaven.com/files/{asset}"]))
        url = info[kind]["2k"]["jpg"]["url"]
        subprocess.check_call(["curl", "-sSL", "-o", path, url])
    return Image.open(path)


def rgb(img: Image.Image) -> np.ndarray:
    return np.asarray(img.convert("RGB").resize((N, N), Image.LANCZOS)).astype(np.float32) / 255.0


def blur(a: np.ndarray, sigma_px: float) -> np.ndarray:
    """Flou gaussien raccordable (FFT)."""
    f = np.fft.fftfreq(a.shape[0])
    fx, fy = np.meshgrid(f, f)
    g = np.exp(-2.0 * (np.pi * sigma_px) ** 2 * (fx * fx + fy * fy))
    return np.real(np.fft.ifft2(np.fft.fft2(a) * g))


def highpass(a: np.ndarray, contrast: float, sigma_px: float = 40.0) -> np.ndarray:
    """Rapport au voisinage (passe-haut multiplicatif), contraste réglé, codé autour de 0,5."""
    r = a / np.maximum(blur(a, sigma_px), 1e-3)
    r = 1.0 + (r - 1.0) * contrast
    return np.clip(r * 0.5, 0.0, 1.0)


def lum(c: np.ndarray) -> np.ndarray:
    return c @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)


def u8(a: np.ndarray) -> np.ndarray:
    return np.clip(a * 255.0 + 0.5, 0, 255).astype(np.uint8)


def normal_xy(img: Image.Image, strength: float) -> np.ndarray:
    """XY de la normale (OpenGL), sans les grandes ondulations du scan, recodés autour de 0,5."""
    n = rgb(img) * 2.0 - 1.0
    xy = n[..., :2] - np.stack([blur(n[..., 0], 60.0), blur(n[..., 1], 60.0)], -1)
    return np.clip(xy * strength * 0.5 + 0.5, 0.0, 1.0)


def main() -> None:
    gazon = rgb(fetch(SCANS["gazon"], "Diffuse"))
    rough = rgb(fetch(SCANS["rough"], "Diffuse"))
    sable = rgb(fetch(SCANS["sable"], "Diffuse"))
    # Part verte du rough : là où il y a des brins verts (touffes), pas la terre entre eux
    vert = np.clip(rough[..., 1] - 0.5 * (rough[..., 0] + rough[..., 2]), 0.0, 1.0) + 0.05
    chans = [
        highpass(lum(gazon), 0.6),
        highpass(lum(rough), 0.55),
        highpass(lum(sable), 0.9),
        highpass(vert, 0.3),
    ]
    os.makedirs(OUT, exist_ok=True)
    Image.fromarray(np.stack([u8(c) for c in chans], -1), "RGBA").save(os.path.join(OUT, "photo_sol.png"))
    ng = normal_xy(fetch(SCANS["gazon"], "nor_gl"), 1.0)
    nr = normal_xy(fetch(SCANS["rough"], "nor_gl"), 1.0)
    Image.fromarray(u8(np.concatenate([ng, nr], -1)), "RGBA").save(os.path.join(OUT, "photo_normales.png"))
    for c, name in zip(chans, "RVBA"):
        print(f"{name} moyenne {c.mean():.3f}  écart {c.std():.3f}")
    print("ok", OUT)


if __name__ == "__main__":
    sys.exit(main())
