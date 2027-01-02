# Golfeur « rond » (style dessin)

Personnage original, modelé par formules (champs de distance et unions douces) : grosse tête, casquette à fanion,
polo corail, gant blanc à la main gauche seulement. Aucune ressource externe pour les formes. Le golfeur reste
**purement visuel** : la physique et les talents ne dépendent jamais de lui.

```
blender --background --factory-startup --python build_rond.py -- source.glb golfeur_rond.blend entier.glb ../../assets/golfeur/golfeur_elan.json
blender --background golfeur_rond.blend --python apercu.py -- apercu.png T tete     # images de contrôle
godot --path . --script res://tools/golfeur3/capture.gd -- elan.png 1                # élan dans le jeu
godot --headless --path . --script res://tools/golfeur2/verif.gd                     # le bâton touche la balle
```

`source.glb` (et `source_elan.json` à côté) est **l'ancien** golfeur, celui de `tools/golfeur2` (commit ec1f003,
`assets/golfeur/golfeur.glb` et `golfeur_elan.json`) : on y prend le squelette et l'élan Mixamo. Ne pas donner la
sortie de ce script comme source, les proportions seraient réduites deux fois.

- **Proportions** : `K_LEG`, `K_SPINE`, `K_ARM`, `K_HAND` en haut du script. L'élan est recuit : pieds plantés,
  poings joints sur la poignée. Les noms d'os ne changent pas, donc l'adaptation aux bâtons de `golfer_body.gd` marche.
- **Couleurs** : chaque pièce vise une case de la palette 8 x 4 (`PAL` dans `pieces.py`, `PALETTE` dans
  `game/golfer_look.gd`, même ordre). En jeu : changer `GolferLook.colors` ou `styles`, puis `GolferBody.dress(look)`.
- **Ombrage** : creux et joues rosées peints par sommet, aucune image à charger.
- **Budget** : dernier nombre de chaque appel à `mesh(...)` = triangles de la pièce (environ 38 000 en tout ;
  Godot fabrique les versions allégées pour la distance).

## Garde-robe (« Mon golfeur »)

`build_rond.py` donne le golfeur entier ; `pieces.py` le découpe en un corps (`golfeur.glb`, squelette et élan intacts) et
des pièces de tête interchangeables (`pieces.glb`), et modèle les autres coiffures, chapeaux, visages, barbes et lunettes.

```
pip install bpy scikit-image scipy
git show c67d7c8:assets/golfeur/golfeur.glb > /tmp/entier.glb      # ou la sortie de build_rond.py
python3 pieces.py /tmp/entier.glb ../../assets/golfeur/golfeur.glb ../../assets/golfeur/pieces.glb
xvfb-run godot --path . --script res://tools/golfeur3/garde_robe.gd -- planche.png coiffure cote   # contrôle
```

- Ajouter un style : une pièce dans `pieces.py` (`add(...)`), puis une ligne dans `GolferLook.STYLES`.
- Chaque coiffure a deux versions : complète, et `_bas` (plaquée sous un chapeau).
