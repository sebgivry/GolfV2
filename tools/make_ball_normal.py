"""Carte de normales des alvéoles de la balle (projection équirectangulaire, comme la SphereMesh de Godot).
python3 tools/make_ball_normal.py -> assets/balle/ball_normal.png
Alvéoles réparties sur la sphère (spirale de Fibonacci, 332 alvéoles comme une vraie balle)."""
import numpy as np
from PIL import Image

W, H, N = 1024, 512, 332
i = np.arange(N) + 0.5
phi = np.arccos(1 - 2 * i / N)
theta = np.pi * (1 + 5 ** 0.5) * i
cent = np.stack([np.cos(theta) * np.sin(phi), np.cos(phi), np.sin(theta) * np.sin(phi)], 1)
r = 0.9 * np.sqrt(4 * np.pi / N) / 2  # rayon angulaire d'une alvéole
u = (np.arange(W) + 0.5) / W
v = (np.arange(H) + 0.5) / H
uu, vv = np.meshgrid(u, v)
lon = uu * 2 * np.pi
lat = vv * np.pi
dirs = np.stack([np.cos(lon) * np.sin(lat), np.cos(lat), np.sin(lon) * np.sin(lat)], -1).reshape(-1, 3)
best = np.full(len(dirs), np.pi)
for k in range(0, N, 32):
    ang = np.arccos(np.clip(dirs @ cent[k:k + 32].T, -1, 1))
    best = np.minimum(best, ang.min(1))
x = np.clip(best / r, 0, 1)
h = -(1 - x * x) ** 1.5  # creux en bol, bord adouci
h = h.reshape(H, W)
# Gradients en mètres-équivalents : du/dx dépend de la latitude (sin)
s = np.sin(lat).clip(0.05, 1)
dhu = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * 2 * np.pi / W) / s
dhv = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / (2 * np.pi / H)
dhv[0] = dhv[-1] = 0
k = 0.035
n = np.stack([-dhu * k, -dhv * k, np.ones_like(h)], -1)
n /= np.linalg.norm(n, axis=-1, keepdims=True)
img = ((n * 0.5 + 0.5) * 255).astype(np.uint8)
Image.fromarray(img).save("assets/balle/ball_normal.png")
print("ok", img.shape)
