# Assemble les sorties de make_trees.py en ressources du jeu (assets/arbres/) :
#   modeles.json             maillages (bois + cartes de feuillage) de chaque arbre, repère Godot (y en haut)
#   feuilles_<nom>.png       atlas des cartes : couleur (sRGB) + transparence
#   feuilles_<nom>_n.png     normales des cartes (repère de la carte)
#   loin.png, loin_n.png     images lointaines : une rangée par arbre, 8 vues
#   ecorce_<nom>.jpg         écorce
# Les .exr doivent d'abord passer par exr2npy.py (Blender).
#   python3 assemble.py <dossier make_trees> <assets/arbres> nom1 nom2 ...
import sys, os, json
import numpy as np
from PIL import Image

src, dst = sys.argv[1], sys.argv[2]
names = sys.argv[3:]
LEAF = 1024
FAR = 256
VIEWS = 8


def srgb(x):
    x = np.clip(x, 0.0, 1.0)
    return np.where(x <= 0.0031308, 12.92 * x, 1.055 * np.power(x, 1 / 2.4) - 0.055)


def bleed(rgb, a, passes=6):
    """Couleur étalée sous les zones transparentes (pas de liseré sombre une fois l'image réduite)."""
    rgb = rgb.copy()
    known = a > 0.5
    for _ in range(passes):
        acc = np.zeros_like(rgb); cnt = np.zeros(a.shape, np.float32)
        for dy in (-2, 0, 2):
            for dx in (-2, 0, 2):
                k = np.roll(np.roll(known, dy, 0), dx, 1)
                acc += np.roll(np.roll(rgb, dy, 0), dx, 1) * k[..., None]
                cnt += k
        fill = (~known) & (cnt > 0)
        rgb[fill] = acc[fill] / cnt[fill][:, None]
        known = known | fill
    mean = rgb[a > 0.5].mean(0) if (a > 0.5).any() else np.array([0.2, 0.3, 0.1])
    rgb[~known] = mean
    return rgb


def shrink(img, size):
    return np.asarray(Image.fromarray(img).resize((size, size), Image.LANCZOS))


def b2g(v):
    """Repère Blender (z en haut) -> Godot (y en haut)."""
    v = np.asarray(v, np.float32)
    return np.stack([v[..., 0], v[..., 2], -v[..., 1]], -1)


def r(a, n=3):
    return np.round(np.asarray(a, np.float64), n).ravel().tolist()


out = dict(variants=[], far_views=VIEWS)
far_rows, far_rows_n = [], []
for row, name in enumerate(names):
    d = json.load(open(os.path.join(src, name + '.json')))
    # --- atlas des cartes ---
    a = np.load(os.path.join(src, name + '_feuilles.npy')).astype(np.float32)
    al = np.clip(a[..., 3], 0, 1)
    col = np.where(al[..., None] > 0.01, a[..., :3] / np.maximum(al[..., None], 1e-3), 0.0)
    col = bleed(srgb(col), al)
    rgba = np.concatenate([col, al[..., None]], -1)
    rgba8 = (np.clip(rgba, 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(rgba8, 'RGBA').resize((LEAF, LEAF), Image.LANCZOS).save(os.path.join(dst, 'feuilles_%s.png' % name))
    n = np.load(os.path.join(src, name + '_feuilles_n.npy')).astype(np.float32)
    nn = np.where(al[..., None] > 0.01, n[..., :3] / np.maximum(al[..., None], 1e-3), np.array([0, 0, 1.0]))
    nn /= np.linalg.norm(nn, axis=-1, keepdims=True) + 1e-6
    nn = bleed(nn, al)
    n8 = (np.clip(nn * 0.5 + 0.5, 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(n8, 'RGB').resize((LEAF // 2, LEAF // 2), Image.LANCZOS).save(os.path.join(dst, 'feuilles_%s_n.png' % name))
    # --- images lointaines ---
    tiles, tiles_n = [], []
    for v in range(VIEWS):
        f = np.load(os.path.join(src, '%s_loin_%d.npy' % (name, v))).astype(np.float32)
        fa = np.clip(f[..., 3], 0, 1)
        fc = np.where(fa[..., None] > 0.01, f[..., :3] / np.maximum(fa[..., None], 1e-3), 0.0)
        fc = bleed(srgb(fc), fa, 10)
        t = (np.clip(np.concatenate([fc, fa[..., None]], -1), 0, 1) * 255 + 0.5).astype(np.uint8)
        tiles.append(np.asarray(Image.fromarray(t, 'RGBA').resize((FAR, FAR), Image.LANCZOS)))
        g = np.load(os.path.join(src, '%s_loin_n_%d.npy' % (name, v))).astype(np.float32)
        gn = np.where(fa[..., None] > 0.01, g[..., :3] / np.maximum(fa[..., None], 1e-3), np.array([0, 0, 1.0]))
        gn = b2g(gn)  # normales du modèle -> repère Godot
        gn /= np.linalg.norm(gn, axis=-1, keepdims=True) + 1e-6
        gn = bleed(gn, fa, 10)
        tn = (np.clip(gn * 0.5 + 0.5, 0, 1) * 255 + 0.5).astype(np.uint8)
        tiles_n.append(np.asarray(Image.fromarray(tn, 'RGB').resize((FAR // 2, FAR // 2), Image.LANCZOS)))
    far_rows.append(np.concatenate(tiles, 1)); far_rows_n.append(np.concatenate(tiles_n, 1))
    # --- écorce ---
    bark = Image.open(d['bark'] if os.path.isabs(d['bark']) else os.path.join(src, d['bark'])).convert('RGB')
    bark.resize((512, 512), Image.LANCZOS).save(os.path.join(dst, 'ecorce_%s.jpg' % name), quality=88)
    # --- maillages ---
    cv = b2g(d['cards']['v']); cn = b2g(d['cards']['n']); cc = d['cards']['c']
    cdir = b2g(np.asarray(cc)[:, :3])
    # tangente (axe horizontal de la carte) : du 1er au 2e coin de chaque quad
    quads = cv.reshape(-1, 6, 3)
    tang = quads[:, 1] - quads[:, 0]
    tang /= np.linalg.norm(tang, axis=-1, keepdims=True) + 1e-6
    tang = np.repeat(tang, 6, 0)
    if not d['wood']['v']:  # buisson : pas de bois, un triangle vide (une surface ne peut pas être vide)
        d['wood'] = dict(v=[[0, 0, 0]] * 3, n=[[0, 0, 1]] * 3, uv=[[0, 0]] * 3)
    wv = b2g(d['wood']['v']); wn = b2g(d['wood']['n'])
    cr = b2g(np.asarray(d['crown_r'])); cr = np.abs(cr)
    out['variants'].append(dict(
        name=name, height=round(d['height'], 3), frame=round(d['frame'], 3),
        crown_c=r(b2g(np.asarray(d['crown_c']))), crown_r=r(cr),
        wood=dict(v=r(wv), n=r(wn, 2), uv=r(d['wood']['uv'])),
        cards=dict(v=r(cv), n=r(cn, 2), t=r(tang, 2), uv=r(d['cards']['uv'], 4),
                   c=r(np.concatenate([cdir, np.asarray(cc)[:, 3:4]], -1), 2))))
    print(name, 'bois', len(wv) // 3, 'tri ; cartes', len(cv) // 6)

Image.fromarray(np.concatenate(far_rows, 0), 'RGBA').save(os.path.join(dst, 'loin.png'))
Image.fromarray(np.concatenate(far_rows_n, 0), 'RGB').save(os.path.join(dst, 'loin_n.png'))
json.dump(out, open(os.path.join(dst, 'modeles.json'), 'w'), separators=(',', ':'))
print('ok', os.path.getsize(os.path.join(dst, 'modeles.json')) // 1024, 'Ko')
