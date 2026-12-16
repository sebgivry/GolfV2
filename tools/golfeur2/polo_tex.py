# Texture du polo (en gris, teintée dans le jeu) : maille piquée, bords côtelés, patte boutonnée.
# python3 polo_tex.py diffuse_chandail_makehuman.png sortie.png
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
src = np.asarray(Image.open(sys.argv[1]).convert('RGB')).astype(int)
H, W, _ = src.shape
r, g, b = src[..., 0], src[..., 1], src[..., 2]
yy, xx = np.mgrid[0:H, 0:W]
out = np.full((H, W), 232.0)
# maille piquée : petits creux réguliers
out -= 10 * ((((xx // 3) + (yy // 3)) % 2 == 0) & (xx % 3 == 1) & (yy % 3 == 1))
trim = ((r > 180) & (g > 80) & (g < 190) & (b < 90)) | ((b > 100) & (r < 40) & (g < 70))
trim &= yy < int(0.40 * H)
# le logo MakeHuman du devant n'est pas un bord : on l'efface
logo = ((xx / W - 0.5585) ** 2 + (yy / H - 0.135) ** 2 < 0.105 ** 2) & (yy > 0.078 * H)
trim &= ~logo
trim = np.asarray(Image.fromarray((trim * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(5)).filter(ImageFilter.MaxFilter(9))) > 0
rib = 205 + 14 * ((xx // 3) % 2)  # côtes verticales
out = np.where(trim, rib, out)
img = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8)).convert('RGB')
d = ImageDraw.Draw(img)
cx, top = 0.5585 * W, 0.063 * H
pw, ph = 0.017 * W, 0.085 * H
d.rectangle([cx - pw, top, cx + pw, top + ph], fill=(224, 224, 224))
for x0 in (cx - pw, cx + pw):
    d.line([x0, top, x0, top + ph], fill=(150, 150, 150), width=4)
d.line([cx - pw, top + ph, cx + pw, top + ph], fill=(150, 150, 150), width=4)
for k in (0.32, 0.68):
    y, rr = top + ph * k, 0.0065 * W
    d.ellipse([cx - rr, y - rr, cx + rr, y + rr], fill=(250, 250, 248), outline=(140, 140, 140), width=3)
    for dx in (-0.25, 0.25):
        d.ellipse([cx + dx * rr * 1.6 - 3, y - 3, cx + dx * rr * 1.6 + 3, y + 3], fill=(170, 170, 170))
img.resize((1024, 1024), Image.LANCZOS).save(sys.argv[2])
