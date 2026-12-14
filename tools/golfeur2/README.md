# Golfeur animé de GolfPro (2e version)

Le golfeur est **purement visuel** : la physique et les talents ne dépendent jamais de lui.

## D'où il vient

| Élément | Source | Licence |
|---|---|---|
| Corps, vêtements, squelette | « Ultimate Modular Men/Women » de Quaternius (`sources/quaternius_*.glb`) | CC0 1.0 (domaine public) |
| Élan | Base de capture de mouvement de Carnegie Mellon (CMU), sujet 64 (golf), essai 5, conversion BVH de B. Hahne (`sources/cmu_64_05_elan.bvh`) | Utilisation libre (voir `sources/LISEZMOI-CMU-BVH.txt`) |

## Fabrication (Blender en module Python : `pip install bpy`)

```
python3 -I build_swing.py -- sources/quaternius_homme_casual2.glb sources/cmu_64_05_elan.bvh /tmp/elan.blend 60 360
python3 -I export.py -- /tmp/elan.blend ../../assets/golfeur/golfeur.glb
cp /tmp/elan.json ../../assets/golfeur/golfeur_elan.json
```

`build_swing.py` fait tout, une fois pour toutes (rien n'est calculé dans le jeu) :

1. **Style** : maillage adouci (sommets soudés, subdivision puis allègement à environ 14 000 triangles),
   tête agrandie (×1,3) et mains un peu plus grosses (×1,15).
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
