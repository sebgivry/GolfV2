"""Abords modelés du départ : buttes arrondies de chaque côté, qui encadrent le coup.

sculpter_relief.py les ajoute au relief. Pour un trou déjà sculpté, on les ajoute une seule fois avec :
    PROJET=<dossier du projet> TROU=2 blender --background --factory-startup --python tools/blender/abords.py
(numpy et Blender seulement). Le plateau de départ et tout ce qui est à moins de 4,8 m de l'axe ne bougent pas.
Ajoute aussi les vallons : buttes allongées dans le rough qui bordent l'allée (placées d'après la carte du trou).
Chaque étape laisse sa marque dans course.json et n'est jamais appliquée deux fois.
"""
import json
import os

import numpy as np

# trou : [(x, y, demi-largeur, demi-longueur, hauteur en m)], repère du trou
BUTTES = {1: [(-10.5, 14.0, 5.2, 10.0, 0.9), (-13.0, 29.0, 6.0, 9.0, 0.7),
              (10.8, 13.0, 5.2, 10.0, 0.9), (12.5, -2.0, 5.0, 7.0, 0.6)],
          2: [(-10.0, 13.0, 5.0, 10.0, 0.95), (-12.5, 24.0, 6.0, 8.0, 0.7),
              (10.6, 15.0, 5.2, 10.0, 0.85), (12.0, -1.0, 5.0, 7.0, 0.6)]}
PARCOURS = os.environ.get('PARCOURS', 'longchamp')
MARQUE = 'tools/blender/abords.py'


def buttes(n, lx, ly):
    """Hauteur ajoutée (m) aux points (lx, ly)."""
    z = np.zeros_like(lx, dtype=float)
    # Trous sans liste : buttes du trou 1 (impair) ou 2 (pair), mêmes places par rapport au départ
    for x, y, rx, ry, h in BUTTES.get(n, BUTTES[2 - n % 2]):
        r2 = ((lx - x) / rx) ** 2 + ((ly - y) / ry) ** 2
        z = np.maximum(z, h * np.clip(1.0 - r2, 0.0, 1.0) ** 2)
    return z


def lire_carte(projet, h):
    """Distances signées (m, < 0 dedans) : allée, sable, eau, autres greens. Lignes = y croissants."""
    import bpy
    c = h['carte']
    img = bpy.data.images.load(os.path.join(projet, 'data', PARCOURS, c['image']))
    img.colorspace_settings.name = 'Non-Color'
    img.alpha_mode = 'CHANNEL_PACKED'
    nx, ny = img.size
    px = np.empty(nx * ny * 4, np.float32)
    img.pixels.foreach_get(px)
    return (px.reshape(ny, nx, 4)[::-1] * 255.0 - 128.0) / c['echelle'], c


def vallons(projet, h, n, lx, ly):
    """Buttes allongées dans le rough, le long de l'allée : elles la bordent et lui donnent du relief. Placées
    d'après la carte ; l'allée, les greens, les fosses et les berges ne bougent pas. Hauteur en m."""
    sd, c = lire_carte(projet, h)
    fw, sable, eau, autres = (sd[..., k] for k in range(4))
    gy, gx = np.gradient(fw, c['res'])
    jj, ii = np.mgrid[0:fw.shape[0], 0:fw.shape[1]]
    x, y = c['x0'] + (ii + 0.5) * c['res'], c['y0'] + (jj + 0.5) * c['res']
    g = h['green']
    dg = np.hypot(x - g['cx'], y - g['cy'])
    libre = (np.abs(fw - 7.0) < 0.5) & (eau > 8) & (sable > 7) & (autres > 8) & (dg > 36) & (y > 36)
    cand = np.argwhere(libre)
    rng = np.random.default_rng(100 + n)
    rng.shuffle(cand)
    choix = []
    z = np.zeros_like(lx, dtype=float)
    for j, i in cand:
        px, py = x[j, i], y[j, i]
        if any(np.hypot(px - a, py - b) < 21 for a, b in choix):
            continue
        choix.append((px, py))
        d = np.array([gx[j, i], gy[j, i]])
        d /= max(np.hypot(*d), 1e-6)
        u = (lx - px) * d[0] + (ly - py) * d[1]
        v = -(lx - px) * d[1] + (ly - py) * d[0]
        ht, lo = rng.uniform(0.55, 1.0), rng.uniform(8.0, 11.5)
        z = np.maximum(z, ht * np.clip(1.0 - (u / 5.6) ** 2 - (v / lo) ** 2, 0.0, 1.0) ** 2)

    def au(a):  # valeur de la carte aux points du relief
        q = np.clip(((lx - c['x0']) / c['res'] - 0.5).round().astype(int), 0, a.shape[1] - 1)
        p = np.clip(((ly - c['y0']) / c['res'] - 0.5).round().astype(int), 0, a.shape[0] - 1)
        return a[p, q]

    def monte(a, e0, e1):
        t = np.clip((a - e0) / (e1 - e0), 0, 1)
        return t * t * (3 - 2 * t)
    z *= monte(au(fw), 1.2, 3.2) * monte(au(eau), 3.0, 6.0) * monte(au(sable), 1.5, 4.0) * monte(au(autres), 3.0, 6.0) * monte(au(dg), 28.0, 34.0)
    print('%d buttes le long de l\'allée' % len(choix))
    return z


def retoucher(projet, n):
    import bpy
    data = os.path.join(projet, 'data', PARCOURS)
    chemin = os.path.join(data, 'course.json')
    with open(chemin) as f:
        d = json.load(f)
    h = d['trous'][n - 1]
    r = h['relief']
    faire = [m for m in ('abords', 'vallons') if not r.get(m)]
    if not faire:
        raise SystemExit('trou %d : abords et vallons déjà modelés' % n)
    fichier = os.path.join(data, r['image'])
    img = bpy.data.images.load(fichier)
    img.colorspace_settings.name = 'Non-Color'
    nx, ny = img.size
    assert (nx, ny) == (r['nx'], r['ny']) and r['pas'] == 1.0
    px = np.empty(nx * ny * img.channels, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(ny, nx, img.channels)
    rgb = np.round(px[::-1, :, :3] * 255).astype(np.int64)  # Blender compte les lignes du bas
    q = rgb[..., 0] * 256 + rgb[..., 1]
    jj, ii = np.mgrid[0:ny, 0:nx]
    lx, ly = r['x0'] + ii * r['pas'], r['y0'] + jj * r['pas']
    z = np.zeros(q.shape)
    if 'abords' in faire:
        z += buttes(n, lx, ly)
    if 'vallons' in faire:
        z += vallons(projet, h, n, lx, ly)
    dz = np.round(z * 100).astype(np.int64)
    q2 = q + dz
    assert q2.min() >= 0 and q2.max() <= 65535
    out = bpy.data.images.new('relief', nx, ny, alpha=False)
    out.colorspace_settings.name = 'Non-Color'
    p = np.zeros((ny, nx, 4), np.float32)
    p[..., 0], p[..., 1], p[..., 3] = (q2 >> 8) / 255.0, (q2 & 255) / 255.0, 1.0
    out.pixels.foreach_set(p[::-1].ravel())
    out.file_format = 'PNG'
    tmp = fichier + '.tmp.png'
    out.filepath_raw = tmp
    out.save()
    # Relecture : le fichier écrit doit redonner exactement les altitudes voulues
    v = bpy.data.images.load(tmp)
    v.colorspace_settings.name = 'Non-Color'
    b = np.empty(nx * ny * v.channels, np.float32)
    v.pixels.foreach_get(b)
    b = np.round(b.reshape(ny, nx, v.channels)[::-1, :, :3] * 255).astype(np.int64)
    assert np.array_equal(b[..., 0] * 256 + b[..., 1], q2), 'relecture différente'
    os.replace(tmp, fichier)
    for m in faire:
        r[m] = MARQUE
    with open(chemin, 'w') as f:
        json.dump(d, f, separators=(',', ':'))
    print('trou %d : %d points relevés, au plus %.2f m' % (n, int((dz > 0).sum()), dz.max() / 100))


if __name__ == '__main__':
    retoucher(os.environ['PROJET'], int(os.environ.get('TROU', '2')))
