"""GolfPro : textures de détail du sol (raccordables), générées par bruit filtré (numpy).

Luminance relative (moyenne 0,5) : le shader multiplie la couleur de la surface par 2 × texture, ce qui
garde la teinte choisie dans le shader et n'ajoute que le grain.
  assets/sol/herbe_fine.png  : allée, green, départ (grain fin, très léger, brins couchés)
  assets/sol/herbe_rough.png : rough (touffes, brins, trous d'ombre)
  assets/sol/sable.png       : sable (grain, petites vagues de râteau)
  assets/sol/taches.png      : grandes taches douces (variation de couleur à l'échelle de 10-40 m)

    python tools/make_ground_textures.py
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "assets", "sol")
N = 512
rng = np.random.default_rng(7)


def noise(n, lo, hi, aniso=(1.0, 1.0)):
    """Bruit raccordable : fréquences entre lo et hi (cycles par image), étiré selon aniso."""
    f = np.fft.fftfreq(n) * n
    fx, fy = np.meshgrid(f * aniso[0], f * aniso[1])
    r = np.sqrt(fx * fx + fy * fy)
    band = np.exp(-((np.log(np.maximum(r, 1e-3)) - np.log(np.sqrt(lo * hi))) ** 2) / (2 * (np.log(hi / lo) / 2.5) ** 2))
    spec = (rng.normal(size=(n, n)) + 1j * rng.normal(size=(n, n))) * band
    a = np.real(np.fft.ifft2(spec))
    return (a - a.mean()) / (a.std() + 1e-9)


def save(a, name, mode="L"):
    os.makedirs(OUT, exist_ok=True)
    img = Image.fromarray(np.clip(a * 255 + 0.5, 0, 255).astype(np.uint8), mode)
    img.save(os.path.join(OUT, name))
    print("ok", name)


def main():
    # Herbe fine : brins couchés (bruit étiré), grain très fin, quelques taches
    fine = 0.5 + 0.06 * noise(N, 60, 200, (1.0, 0.35)) + 0.035 * noise(N, 150, 250) + 0.03 * noise(N, 6, 20)
    save(fine, "herbe_fine.png")
    # Rough : touffes (bruit moyen), brins (bruit fin étiré), creux d'ombre entre les touffes
    tuft = noise(N, 18, 45)
    blades = noise(N, 90, 220, (1.0, 0.25))
    rough = 0.5 + 0.11 * tuft + 0.07 * blades + 0.04 * noise(N, 150, 250)
    rough -= 0.08 * np.clip(-tuft - 0.8, 0, 2) # trous d'ombre
    save(rough, "herbe_rough.png")
    # Sable : grain, petites vagues de râteau
    y = np.arange(N)[:, None] / N
    x = np.arange(N)[None, :] / N
    rake = np.sin(2 * np.pi * (y * 24 + 0.6 * noise(N, 1.5, 4) * 0.15))
    sand = 0.5 + 0.05 * noise(N, 120, 250) + 0.025 * rake + 0.03 * noise(N, 8, 24)
    save(sand, "sable.png")
    # Taches à grande échelle (couleur de l'herbe qui varie doucement)
    save(0.5 + 0.18 * noise(N, 2, 7), "taches.png")
    # Le jeu lit les quatre d'un coup : R herbe fine, V rough, B sable, A taches (assets/sol/detail.png)
    from PIL import Image
    ch = [Image.open(os.path.join(OUT, n)).convert("L") for n in ("herbe_fine.png", "herbe_rough.png", "sable.png", "taches.png")]
    Image.merge("RGBA", ch).save(os.path.join(OUT, "detail.png"))
    for n in ("herbe_fine.png", "herbe_rough.png", "sable.png", "taches.png"):
        os.remove(os.path.join(OUT, n))


if __name__ == "__main__":
    main()
