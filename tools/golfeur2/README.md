# Golfeur animé de GolfPro (2e version)

Le golfeur est **purement visuel** : la physique et les talents ne dépendent jamais de lui.

## D'où il vient

| Élément | Source | Licence |
|---|---|---|
| Corps, visage, cheveux, squelette | « Universal Base Characters » (Regular_Male) et coiffure Hair_SimpleParted de Quaternius (`sources/ubc/`) | CC0 1.0 (domaine public) |
| Ancienne base (1re version, gardée pour mémoire) | « Ultimate Modular Men/Women » de Quaternius (`sources/quaternius_*.glb`) | CC0 1.0 |
| Élan | Base de capture de mouvement de Carnegie Mellon (CMU), sujet 64 (golf), essai 5, conversion BVH de B. Hahne (`sources/cmu_64_05_elan.bvh`) | Utilisation libre (voir `sources/LISEZMOI-CMU-BVH.txt`) |

## Fabrication (Blender en module Python : `pip install bpy`)

```
python3 -I prep_ubc.py -- sources/ubc/Regular_Male_FullBody.gltf sources/ubc/hair.gltf /tmp/ubc_golfeur.glb
GOLFEUR_RAW=1 GOLFEUR_HAND=1.0 python3 -I build_swing.py -- /tmp/ubc_golfeur.glb sources/cmu_64_05_elan.bvh /tmp/elan.blend 60 360 1.0 1.0 0.09
python3 -I export.py -- /tmp/elan.blend ../../assets/golfeur/golfeur.glb
cp /tmp/elan.json ../../assets/golfeur/golfeur_elan.json
```

`prep_ubc.py` renomme les os du personnage (style Unreal) en noms Quaternius, ajoute la coiffure et
fabrique les vêtements à partir du corps lui-même (polo, pantalon, souliers : faces du corps copiées,
lissées, décollées le long des normales, coupées net à l'ourlet et aux manches, col extrudé). La peau
cachée sous les vêtements est retirée. Les couleurs des vêtements et des cheveux sont des teintes
unies, faciles à changer dans le futur créateur de personnage.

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
