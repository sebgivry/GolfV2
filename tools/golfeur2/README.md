# Golfeur animé de GolfPro (2e version)

Le golfeur est **purement visuel** : la physique et les talents ne dépendent jamais de lui.

## D'où il vient

| Élément | Source | Licence |
|---|---|---|
| Corps, peau, yeux, cheveux, vêtements, squelette | MakeHuman, généré avec MPFB 2 (`sources/makehuman/`) | CC0 1.0 (domaine public) |
| 2e version (gardée dans l'historique Git) | « Universal Base Characters » de Quaternius | CC0 1.0 |
| Ancienne base (1re version, gardée pour mémoire) | « Ultimate Modular Men/Women » de Quaternius (`sources/quaternius_*.glb`) | CC0 1.0 |
| Élan | Base de capture de mouvement de Carnegie Mellon (CMU), sujet 64 (golf), essai 5, conversion BVH de B. Hahne (`sources/cmu_64_05_elan.bvh`) | Utilisation libre (voir `sources/LISEZMOI-CMU-BVH.txt`) |

## Fabrication (Blender en module Python : `pip install bpy`)

Installer MPFB 2 dans Blender-module (`pip install bpy`) : copier `src/mpfb` de
github.com/makehumancommunity/mpfb2 dans `~/.config/blender/<version>/extensions/user_default/`, puis copier
les dossiers de `sources/makehuman/` dans `~/.config/blender/<version>/extensions/.user/user_default/mpfb/data/`.

```
python3 -I build_mpfb.py -- /tmp/humain.blend          # personnage MakeHuman : morphologie, peau, yeux, cheveux, vêtements, squelette
python3 polo_tex.py sources/makehuman/clothes/male_casualsuit04/male_casualsuit04_diffuse.png /tmp/mp/polo.png
python3 -I prep_mpfb.py -- /tmp/humain.blend /tmp/mpfb_golfeur.glb   # lit /tmp/mp/polo.png (ou GOLFEUR_POLO_TEX)
GOLFEUR_RAW=1 GOLFEUR_HAND=1.0 python3 -I build_swing.py -- /tmp/mpfb_golfeur.glb sources/cmu_64_05_elan.bvh /tmp/elan.blend 60 360 1.0 1.0 0.09
python3 -I export.py -- /tmp/elan.blend ../../assets/golfeur/golfeur.glb
cp /tmp/elan.json ../../assets/golfeur/golfeur_elan.json
```

`build_mpfb.py` règle la morphologie (curseurs MakeHuman : sexe, âge, muscle, poids, taille, proportions) et habille
le personnage. `prep_mpfb.py` fige ces formes, retire la peau cachée sous les vêtements, renomme les os et rend
le pantalon uni et le chandail en polo (col rabattu ouvert devant, patte à deux boutons, bords côtelés,
maille piquée : texture en gris faite par `polo_tex.py`) : leurs couleurs (`shirt_color`, `pants_color` dans `golfer_body.gd`) se
choisissent dans le jeu. Les souliers de cuir sont pâlis en blanc, sans marque.

`build_swing.py` fait tout, une fois pour toutes (rien n'est calculé dans le jeu) :

1. **Style** : avec `GOLFEUR_RAW=1` (base UBC) le maillage est gardé tel quel (environ 14 000 triangles en tout) ;
   sans, il est adouci (ancienne base Quaternius).
2. **Transfert de l'élan** : chaque os suit l'orientation de l'os correspondant de la capture.
   Posture corrigée (buste plus penché, hanches en arrière, genoux fléchis), pieds plantés (IK des jambes).
3. **Bâton** : un os `Club` est ajouté. Le bâton tourne dans le plan d'élan avec la cassure des poignets
   (armée à la montée, relâchée tard à la descente), et les mains sont posées sur la poignée (IK des bras).
   À l'impact, la semelle touche le sol au même endroit qu'à l'adresse.
4. **Rythme** : montée au naturel, descente 40 % plus vive, cuite à 30 images/s.

`golfeur_elan.json` donne au jeu le moment de l'impact et la position de la balle.

## Vérifier

```
godot --headless --path golfpro --script res://tools/golfeur2/verif.gd          # la tête du bâton frappe la balle
xvfb-run godot --path golfpro --script res://tools/golfeur2/sequence.gd -- /tmp/sequence.png 1   # images de l'élan
```
