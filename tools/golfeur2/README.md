# Golfeur animé de GolfPro (2e version)

Le golfeur est **purement visuel** : la physique et les talents ne dépendent jamais de lui.

## D'où il vient

| Élément | Source | Licence |
|---|---|---|
| Corps, peau, yeux, cheveux, vêtements, squelette | MakeHuman, généré avec MPFB 2 (`sources/makehuman/`) | CC0 1.0 (domaine public) |
| 2e version (gardée dans l'historique Git) | « Universal Base Characters » de Quaternius | CC0 1.0 |
| Ancienne base (1re version, gardée pour mémoire) | « Ultimate Modular Men/Women » de Quaternius (`sources/quaternius_*.glb`) | CC0 1.0 |
| Élan (depuis la version 144) | Animation « Golf Drive » de Mixamo (Adobe), téléchargée par Sébastien ; les FBX ne sont pas dans le dépôt (licence : utilisation libre dans le jeu, pas de redistribution des fichiers bruts). Ils sont dans les fichiers du projet. | Gratuite, sans redevance |
| Ancien élan | Base de capture de mouvement de Carnegie Mellon (CMU), sujet 64 (golf), essai 5, conversion BVH de B. Hahne (`sources/cmu_64_05_elan.bvh`) | Utilisation libre (voir `sources/LISEZMOI-CMU-BVH.txt`) |

## Fabrication avec Mixamo (actuelle)

```
GOLFEUR_RIG=mixamo python3 -I build_mpfb.py -- /tmp/hm.blend
python3 polo_tex.py sources/makehuman/clothes/male_casualsuit04/male_casualsuit04_diffuse.png /tmp/mp/polo.png
GOLFEUR_RIG=mixamo python3 -I prep_mpfb.py -- /tmp/hm.blend /tmp/golfeur_mx.glb      # écrit aussi /tmp/golfeur_mx.blend
python3 -I retarget_mixamo.py -- /tmp/golfeur_mx.blend "Golf Drive (3).fbx" /tmp/elan.blend /tmp/elan.json
python3 -I export.py -- /tmp/elan.blend ../../assets/golfeur/golfeur.glb
cp /tmp/elan.json ../../assets/golfeur/golfeur_elan.json
```

`retarget_mixamo.py` met d'abord le golfeur dans la pose de repos de Mixamo (bras en T), puis copie l'orientation
de chaque os image par image : le corps, les bras, les poignets et les doigts viennent tels quels de l'animation.
Le bâton est tenu rigidement dans les poings (sa direction est fixée dans le repère des mains à l'adresse) ;
les poings sont joints sur la poignée par une petite IK des bras, car les proportions du golfeur écartent un peu
les mains. Départ, sommet et impact (tête du bâton au plus bas) sont trouvés automatiquement.

## Fabrication (ancienne, élan CMU) (Blender en module Python : `pip install bpy`)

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

## Adaptation à chaque bâton (dans le jeu, `golfer_body.gd`)

L'animation est cuite avec un bâton de 0,93 m. Pour chaque bâton, le jeu calcule une fois (au changement de
bâton, environ 5 ms) puis applique à chaque image, sans toucher au bâton dans les poings :

- **prise** : les doigts se referment autour du manche et chaque poing glisse sur la poignée (petite IK du bras) ;
  la main gauche en haut, à 4,5 cm du bout ;
- **posture** : le buste se redresse (bois 1, jusqu'à environ 9°) ou se penche (cocheurs) pour que la semelle
  touche le sol à l'adresse ; à l'impact il plonge au plus de 6° de plus, le reste par le lie ;
- **lie** : bâton un peu plus à plat pour les bois, plus droit pour le fer droit ;
- **poignets** : à l'adresse, le manche s'incline de quelques degrés dans la ligne de jeu pour poser la face
  derrière la balle (le golfeur ne glisse plus que de 0 à 3 cm pendant la descente) ;
- **pieds** : stance plus large au bois 1 (surtout le pied arrière), plus serré aux cocheurs.

## Vérifier

```
godot --headless --path golfpro --script res://tools/golfeur2/verif.gd          # la tête du bâton frappe la balle
xvfb-run godot --path golfpro --script res://tools/golfeur2/sequence.gd -- /tmp/sequence.png 1   # images de l'élan
xvfb-run godot --path . --script res://tools/golfeur2/batons.gd -- /tmp/batons.png 1,5,8,13,0 [mains|mains2]   # planche par bâton
```
