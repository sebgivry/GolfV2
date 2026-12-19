"""Abords modelés du départ : buttes arrondies de chaque côté, qui encadrent le coup.

sculpter_relief.py les ajoute au relief. Pour un trou déjà sculpté, on les ajoute une seule fois avec :
    PROJET=<dossier du projet> TROU=2 blender --background --factory-startup --python tools/blender/abords.py
(numpy et Blender seulement). Le plateau de départ et tout ce qui est à moins de 4,8 m de l'axe ne bougent pas.
"""
import json
import os

import numpy as np

# trou : [(x, y, demi-largeur, demi-longueur, hauteur en m)], repère du trou
BUTTES = {2: [(-10.0, 13.0, 5.0, 10.0, 0.95), (-12.5, 24.0, 6.0, 8.0, 0.7),
              (10.6, 15.0, 5.2, 10.0, 0.85), (12.0, -1.0, 5.0, 7.0, 0.6)]}
MARQUE = 'tools/blender/abords.py'


def buttes(n, lx, ly):
    """Hauteur ajoutée (m) aux points (lx, ly)."""
    z = np.zeros_like(lx, dtype=float)
    for x, y, rx, ry, h in BUTTES.get(n, []):
        r2 = ((lx - x) / rx) ** 2 + ((ly - y) / ry) ** 2
        z = np.maximum(z, h * np.clip(1.0 - r2, 0.0, 1.0) ** 2)
    return z


def retoucher(projet, n):
    import bpy
    data = os.path.join(projet, 'data', 'longchamp')
    chemin = os.path.join(data, 'course.json')
    with open(chemin) as f:
        d = json.load(f)
    r = d['trous'][n - 1]['relief']
    if r.get('abords'):
        raise SystemExit('trou %d : abords déjà modelés' % n)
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
    dz = np.round(buttes(n, r['x0'] + ii * r['pas'], r['y0'] + jj * r['pas']) * 100).astype(np.int64)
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
    r['abords'] = MARQUE
    with open(chemin, 'w') as f:
        json.dump(d, f, separators=(',', ':'))
    print('trou %d : %d points relevés, au plus %.2f m' % (n, int((dz > 0).sum()), dz.max() / 100))


if __name__ == '__main__':
    retoucher(os.environ['PROJET'], int(os.environ.get('TROU', '2')))
