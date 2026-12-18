# Finition des trous dans Blender

Un trou « fini dans Blender » garde la physique, les contrôles et le putting du jeu. Blender lui ajoute :

1. **Un relief sculpté** (`sculpter_relief.py`) : LiDAR à 1 m au lieu de 2 m, surfaces tondues lissées
   (la balle roule proprement), plateau de départ de niveau. Il remplace `data/longchamp/trou_NN_relief.bin` :
   la physique et l'affichage lisent le même relief. Le green n'est pas touché.
2. **Le sol et la lumière cuits** (`cuire_trou.py`) dans `assets/parcours/trou_NN/` :
   `sol.png` (grain et nuances des textures photo, 25 cm), `lumiere.png` (ombres des arbres et part du ciel
   précalculées par Cycles, 25 cm), `cuisson.json` (emprise et réglages du rendu du trou).
3. **Le gazon de près** (`gazon.py`, commun à tous les trous) : `assets/sol/gazon.png`.

Sans dossier `assets/parcours/trou_NN/`, un trou garde l'ancien sol peint par le shader.

## Refaire un trou

```sh
pip install bpy==5.3.1 pillow scipy          # Blender 5.3 en module Python (ou Blender installé)
python tools/blender/sculpter_relief.py 2
godot --headless --path . --script res://tools/blender/hauteurs.gd -- 2 /tmp/cuis/trou_02
python tools/blender/cuire_trou.py 2 /tmp/cuis/trou_02      # ~3 min sur 4 cœurs ; --rapide pour un essai
godot --headless --path . --import
```

`cuire_trou.py` enregistre aussi la scène, `/tmp/cuis/trou_02.blend`, à ouvrir dans Blender pour retoucher à la
main : le matériau « Sol » a un nœud par couche (couleur, texture, échelle, force de la photo).
Les textures Poly Haven sont téléchargées au premier lancement dans `tools/blender/textures/` (hors du dépôt).
