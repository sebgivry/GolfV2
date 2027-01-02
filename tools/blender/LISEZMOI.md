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

## Style « dessin » (trous 1, 2 et 3)

`"style": "vif"` dans `cuisson.json` passe un trou en allure « dessin » (`game/world/golf_world.gd`, `_set_style`) :
gazon, green et sable peints, ciel peint, arbres sculptés, flore et petites bêtes, berges garnies, halo et lumière chaude.
Tout est fait par des scripts, sans ressource externe, sans transparence. Avec Blender installé (toujours
`--background --factory-startup`, variable `PROJET` = dossier du projet) :

### Communs à tous les trous

| Script | Produit | Utilisé par |
|---|---|---|
| `grains.py` | `objets/grain_*.png` (écorce et feuillage de chaque arbre ; pierre et bois), `objets/feuilles.png` (arbres lointains). Importer avec mipmaps | `tree_models.gd`, `tee_props.gd`, `bank_props.gd` |
| `arbres.py` | `objets/arbres.glb` (8 modèles, 3 niveaux qui glissent l'un vers l'autre) | `tree_models.gd`, `forest.gd`, `tree_dessin*.gdshader` |
| `flore.py` | `objets/flore.glb` (herbes, fleurs, fougères, souches, canard, papillon, oiseau) | `flore.gd`, `flore.gdshader`, `vie.gdshader` |
| `berges.py` | `objets/berges.glb` (roseaux, pierres, nénuphars) | `bank_props.gd` |
| `sol_dessin.py` | `assets/sol/dessin_sol.png`, `dessin_normales.png` | `terrain.gdshader` |
| `ciel_dessin.py` | `assets/ciel/nuages_dessin.png` (carte graphique, 40 s) | `sky_dessin.gdshader` |

### Passer un trou NN dans ce style

1. Relief à 1 m, une seule fois : `sculpter_relief.py` si on a le LiDAR, sinon `affiner_relief.py` (`TROU`).
2. `abords.py` (`TROU`), une seule fois : buttes du départ (liste `BUTTES`, par trou) et le long de l'allée.
3. `assets/parcours/trou_NN/cuisson.json` (emprise de la carte du trou, `"style": "vif"`) et `sol.png` (un gris 128 uni suffit).
4. `objets_depart.py` (`TROU`) : `objets/depart_NN.glb`. Placement dans `DISPOSITION` ; un trou sans liste reprend celle du trou 1 ou 2.
5. `godot --headless --path . --script res://tools/blender/hauteurs.gd -- NN <prefixe> dessin`
6. `cuire_lumiere.py` (`PREFIXE`) : `lumiere.png`.
7. `godot --headless --path . --script res://tools/blender/semer_flore.gd -- NN` : `data/longchamp/trou_NN_flore.bin`.
8. `godot --headless --path . --import`

Après un changement d'arbres ou de relief : étapes 5 à 8.

### Contrôler

`tools/rendu/vues.gd` (captures), `fps_depart.gd` (triangles et temps GPU), `survol.gd` (cherche les sauts d'image
pendant le survol du green au départ).
