"""Relief à 1 m d'un trou qui n'a encore que le relief à 2 m, sans les données LiDAR d'origine.

    PROJET=<dossier du projet> TROU=1 blender --background --factory-startup --python-exit-code 3 --python tools/blender/affiner_relief.py

Même but que sculpter_relief.py (qui, lui, repart du LiDAR) : mêmes altitudes aux points d'origine dans le rough, surfaces
tondues lissées (la balle roule proprement), plateau de départ de niveau. Le green n'est pas touché (core/course.gd pose
son propre relief). Appliqué une seule fois par trou (marque « affine » dans course.json) ; lancer ensuite abords.py.
"""
import json
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import abords  # noqa: E402

TEE_HALF, TEE_RAISE, TEE_BANK = (4.0, 6.0), 0.25, 3.0


def lire(fichier):
    img = bpy.data.images.load(fichier)
    img.colorspace_settings.name = 'Non-Color'
    nx, ny = img.size
    px = np.empty(nx * ny * img.channels, np.float32)
    img.pixels.foreach_get(px)
    a = np.round(px.reshape(ny, nx, img.channels)[::-1, :, :3] * 255).astype(np.int64)
    return a[..., 0] * 256 + a[..., 1]


def doubler(h, ax):
    """Catmull-Rom (comme core/course_map.gd) : un point entre deux, les points d'origine sont gardés."""
    h = np.moveaxis(h, ax, 0)
    p = np.concatenate([h[:1], h, h[-1:]])
    mil = (-p[:-3] + 9 * p[1:-2] + 9 * p[2:-1] - p[3:]) / 16
    out = np.empty((2 * len(h) - 1,) + h.shape[1:])
    out[::2], out[1::2] = h, mil
    return np.moveaxis(out, 0, ax)


def monte(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def flou(a, s):
    r = int(3 * s + 1)
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / s) ** 2)
    k /= k.sum()
    for ax in (0, 1):
        p = np.pad(a, [(r, r) if i == ax else (0, 0) for i in (0, 1)], 'edge')
        a = sum(w * np.take(p, np.arange(i, i + a.shape[ax]), ax) for i, w in enumerate(k))
    return a


def main(projet, n):
    data = os.path.join(projet, 'data', 'longchamp')
    chemin = os.path.join(data, 'course.json')
    with open(chemin, encoding='utf-8') as f:
        d = json.load(f)
    h = d['trous'][n - 1]
    r = h['relief']
    if r['pas'] != 2.0:
        raise SystemExit('trou %d : relief déjà à %s m' % (n, r['pas']))
    fichier = os.path.join(data, r['image'])
    z0 = r['min'] + lire(fichier) * 0.01
    assert z0.shape == (r['ny'], r['nx'])
    z = doubler(doubler(z0, 0), 1)
    ny, nx = z.shape
    jj, ii = np.mgrid[0:ny, 0:nx]
    lx, ly = r['x0'] + ii, r['y0'] + jj
    sd, c = abords.lire_carte(projet, h)

    def carte(a):
        q = np.clip(((lx - c['x0']) / c['res'] - 0.5).round().astype(int), 0, a.shape[1] - 1)
        p = np.clip(((ly - c['y0']) / c['res'] - 0.5).round().astype(int), 0, a.shape[0] - 1)
        dedans = (lx >= c['x0']) & (ly >= c['y0']) & (lx <= c['x0'] + c['nx'] * c['res']) & (ly <= c['y0'] + c['ny'] * c['res'])
        return np.where(dedans, a[p, q], 16.0)
    tondu = 1.0 - monte(-1.0, 4.0, np.minimum(carte(sd[..., 0]) - 1.7, carte(sd[..., 3]) - 1.5))
    # Rien de lissé dans les fosses ni dans l'eau
    tondu *= monte(0.5, 4.0, carte(sd[..., 1])) * monte(1.0, 5.0, carte(sd[..., 2]))
    z += (flou(z, 2.6) - z) * flou(tondu, 1.0)
    dx, dy = np.abs(lx) - TEE_HALF[0], np.abs(ly) - TEE_HALF[1]
    bord = np.hypot(np.maximum(dx, 0), np.maximum(dy, 0)) + np.minimum(np.maximum(dx, dy), 0)
    niveau = float(z[bord <= 0].mean()) + TEE_RAISE
    z += (niveau - z) * (1.0 - monte(0.0, TEE_BANK, bord))
    lo = float(np.floor(z.min() * 100) / 100)
    q = np.round((z - lo) * 100).astype(np.int64)
    out = bpy.data.images.new('relief', nx, ny, alpha=False)
    out.colorspace_settings.name = 'Non-Color'
    px = np.zeros((ny, nx, 4), np.float32)
    px[..., 0], px[..., 1], px[..., 3] = (q >> 8) / 255.0, (q & 255) / 255.0, 1.0
    out.pixels.foreach_set(px[::-1].ravel())
    out.file_format = 'PNG'
    tmp = fichier + '.tmp.png'
    out.filepath_raw = tmp
    out.save()
    assert np.array_equal(lire(tmp), q), 'relecture différente'
    os.replace(tmp, fichier)
    h['relief'] = {'x0': r['x0'], 'y0': r['y0'], 'pas': 1.0, 'nx': nx, 'ny': ny, 'image': r['image'], 'min': lo,
                   'affine': 'tools/blender/affiner_relief.py'}
    with open(chemin, 'w', encoding='utf-8') as f:
        json.dump(d, f, separators=(',', ':'))
    e = np.abs(z[::2, ::2] - z0)
    print('écrit trou %d : %dx%d à 1 m, départ à %+.2f m, écart moyen %.3f m, au plus %.2f m' % (n, nx, ny, niveau, e.mean(), e.max()))


if __name__ == '__main__':
    main(os.environ['PROJET'], int(os.environ['TROU']))
