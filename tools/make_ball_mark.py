"""Marquage de la balle : trait d'alignement et numéro, pour la voir rouler (projection équirectangulaire).
python3 tools/make_ball_mark.py police.ttf -> assets/balle/ball_mark.png
Le trait suit l'équateur de la SphereMesh : la balle est posée l'axe Y à l'horizontale, le trait vers la cible."""
import sys

from PIL import Image, ImageDraw, ImageFont

W, H, S = 1024, 512, 2
INK, RED = (24, 34, 74), (206, 38, 32)
im = Image.new("RGB", (W * S, H * S), (255, 255, 255))
d = ImageDraw.Draw(im)
font = ImageFont.truetype(sys.argv[1], 62 * S)
mid = H * S // 2


def deg(a):
    return int(a / 360 * W * S)


for k, name in ((0, "GOLFPRO"), (180, "GOLFPRO")):
    # Un trait de 116° avec deux filets, sur chaque face
    a, b = deg(k + 32), deg(k + 148)
    d.rectangle([a, mid - 9 * S, b, mid + 9 * S], fill=INK)
    for side in (-1, 1):
        y = mid + side * 20 * S
        d.rectangle([a + deg(8), y - 3 * S, b - deg(8), y + 3 * S], fill=RED)
    # Le nom au-dessus, le numéro au-dessous
    d.text((deg(k + 90), mid - 62 * S), name, font=font, fill=INK, anchor="mm")
    d.text((deg(k + 90), mid + 64 * S), "1", font=font, fill=RED, anchor="mm")
im.resize((W, H), Image.LANCZOS).save("assets/balle/ball_mark.png")

# Quand la balle tourne trop vite pour l'écran, on voit une traînée : chaque ligne devient sa moyenne.
import numpy as np

rows = np.asarray(Image.open("assets/balle/ball_mark.png")).astype(float).mean(1, keepdims=True).repeat(4, 1)
Image.fromarray(rows.round().astype(np.uint8)).save("assets/balle/ball_mark_blur.png")
