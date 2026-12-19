# Finition des trous dans Blender

Un trou « fini dans Blender » garde la physique, les contrôles et le putting du jeu. Blender lui ajoute :

1. **Un relief sculpté** (`sculpter_relief.py`) : LiDAR à 1 m au lieu de 2 m, surfaces tondues lissées
   (la balle roule proprement), plateau de départ de niveau. Il remplace `data/longchamp/trou_NN_relief.bin` :
   la physique et l'affichage lisent le même relief. Le green n'est pas touché.
2. **Le sol et la lumière cuits** (`cuire_trou.py`) dans `assets/parcours/trou_NN/` :
   `sol.png` (grain et nuances des textures photo, 25 cm), `lumiere.png` (ombres des arbres et part du ciel
   précalculées par Cycles, 25 cm), `cuisson.json` (emprise et réglages du rendu du trou).

Sans dossier `assets/parcours/trou_NN/`, un trou garde l'ancien sol peint par le shader.

## Refaire un trou

```sh
pip install bpy==5.3.1 pillow scipy          # Blender 5.3 en module Python (ou Blender installé)
python tools/blender/sculpter_relief.py 2
godot --headless --path . --script res://tools/blender/hauteurs.gd -- 2 /tmp/cuis/trou_02 dessin
python tools/blender/cuire_trou.py 2 /tmp/cuis/trou_02      # ~3 min sur 4 cœurs ; --rapide pour un essai
godot --headless --path . --import
```

`cuire_trou.py` enregistre aussi la scène, `/tmp/cuis/trou_02.blend`, à ouvrir dans Blender pour retoucher à la
main : le matériau « Sol » a un nœud par couche (couleur, texture, échelle, force de la photo).
Les textures Poly Haven sont téléchargées au premier lancement dans `tools/blender/textures/` (hors du dépôt).

## Style « dessin » (trous 2 et 3)

Avec l'argument `dessin`, `hauteurs.gd` place les arbres sculptés et `cuire_trou.py` écrit
`"style": "vif"` dans `cuisson.json`. Le jeu passe alors ce trou en allure « dessin » : gazon propre aux couleurs
franches, ombres claires et bleutées, halo et lumière chaude (`game/world/golf_world.gd`, `_set_style`), arbres
sculptés à la place des modèles photo, berges garnies et eau calme.

Tout est modelé par des scripts, sans ressource externe, peint par sommet, sans transparence. Avec Blender
installé (toujours en arrière-plan : `--background --factory-startup`, variable `PROJET` = dossier du projet) :

| Script | Produit | Utilisé par |
|---|---|---|
| `arbres.py` | `objets/arbres.glb` (8 modèles, 3 niveaux de détail), `objets/feuilles.png` (grain) | `forest.gd`, `tree_dessin*.gdshader` |
| `berges.py` | `objets/berges.glb` (roseaux, pierres, herbes, nénuphars) | `bank_props.gd` |
| `objets_depart.py` | `objets/depart_02.glb` | `tee_props.gd` |
| `abords.py` (`TROU`) | buttes du départ et le long de l'allée, dans le relief partagé avec la physique | `data/longchamp/` |
| `cuire_lumiere.py` (`PREFIXE`) | `lumiere.png` seulement, en quelques secondes sur carte graphique | `terrain.gdshader` |

Après un changement d'arbres ou de relief : `hauteurs.gd … dessin`, puis `cuire_lumiere.py`, puis `--import`.
