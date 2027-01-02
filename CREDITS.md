# Crédits et licences des ressources

Le code du jeu est original. Les ressources ci-dessous viennent de tiers, sous des licences qui permettent un usage commercial.

## Golfeur

| Fichiers | Source | Licence |
|---|---|---|
| `assets/golfeur/` (personnage au style « dessin ») | Création originale, modelée par `tools/golfeur3/build_rond.py` et `pieces.py` (garde-robe) | Aucune ressource externe |
| Squelette du golfeur (et ancien personnage) | MakeHuman (<http://www.makehumancommunity.org>), généré avec MPFB 2 | CC0 1.0 (domaine public) |
| `assets/golfeur/golfeur.glb` (élan actuel) | Animation « Golf Drive » de Mixamo (Adobe), reciblée sur le golfeur ; les FBX bruts ne sont pas dans le dépôt (pas de redistribution) | Gratuite, sans redevance, dans le jeu |
| `assets/golfeur/golfeur.glb` (ancien élan) | Base de capture de mouvement de Carnegie Mellon University (<http://mocap.cs.cmu.edu>), sujet 64, conversion BVH de Bruce Hahne | Utilisation libre |

The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217.

Le golfeur est fabriqué par `tools/golfeur3/build_rond.py` (voir le `README.md` de ce dossier) ; l'élan vient de `tools/golfeur2`.

## Arbres

| Fichiers | Source | Licence |
|---|---|---|
| `assets/arbres/` (modèles allégés, écorces, cartes de feuillage, images lointaines; voir `assets/arbres/SOURCES.md`) | Poly Haven (<https://polyhaven.com>) : jacaranda_tree, tree_small_02, fir_tree_01 | CC0 1.0 (domaine public) |
| `assets/parcours/objets/` (arbres, objets du départ et berges des trous au style « dessin ») | Création originale, modelée par les scripts de `tools/blender/` (`arbres.py`, `objets_depart.py`, `berges.py`) | Aucune ressource externe |

## Sol (grain photo)

| Fichiers | Source | Licence |
|---|---|---|
| `assets/ciel/ciel.jpg` (moitié haute du panorama, `tools/ciel/make_sky.py`) | Poly Haven : kloofendal_48d_partly_cloudy_puresky (Greg Zaal, Jarod Guest) | CC0 1.0 (domaine public) |
| `assets/sol/photo_sol.png`, `assets/sol/photo_normales.png` (grain et relief seulement, fabriqués par `tools/sol/make_photo_ground.py`) | Poly Haven (<https://polyhaven.com>) : leafy_grass (Charlotte Baglioni), sparse_grass (Amal Kumar), sand_01 (Rob Tuytel) | CC0 1.0 (domaine public) |

## Feuillage des arbustes

| Fichiers | Source | Licence |
|---|---|---|
| `tools/sources/leaves_*.png` (rameaux photographiés, rendus en bouquets dans `assets/arbres/feuillage.png` par `tools/make_clumps.py`) | ez-tree, Daniel Greenheck (<https://github.com/dgreenheck/ez-tree>, paquet npm `@dgreenheck/ez-tree`) | MIT, voir ci-dessous |

Licence MIT d'ez-tree :

```
MIT License

Copyright (c) 2024 Daniel Greenheck

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Police des menus

| Fichiers | Source | Licence |
|---|---|---|
| `assets/police/Barlow*.ttf` (Barlow et Barlow Condensed) | The Barlow Project Authors (<https://github.com/jpt/barlow>), via Google Fonts | SIL Open Font License 1.1 (`assets/police/OFL.txt`) |

Les plans illustrés des trous (`assets/menu/longchamp/trou_NN.jpg`) sont dessinés par `tools/menu/plans_trous.py` à partir
des données du parcours (`data/longchamp/`, voir plus bas) : mêmes licences que ces données.

## Sons et musique

Musique : synthétisée par `tools/make_audio.py`, aucune ressource externe.

Bruitages et ambiance : montés par `tools/make_sfx.py` à partir d'enregistrements du domaine public
(CC0, aucune attribution exigée) et d'un peu de synthèse (sortie de sable, poteau).

| Source (CC0) | Sert à |
| --- | --- |
| Freesound 593483, Scottrex05 (driver) ; 75206, 75208, 75212, zolopher | Bois 1 |
| Freesound 75213, 75215, 75217, zolopher | Bois d'allée |
| Freesound 622414, 622415, fluctuating_frequency | Hybride, contact raté |
| Freesound 75205, 75210, 75214, 75218, zolopher | Fers |
| Freesound 402994, Mikes-MultiMedia | Cocheurs |
| Freesound 119451, lmbubec | Fer droit |
| Freesound 593482, Scottrex05 (balle dans un trou) | Coupe |
| Freesound 595067, JaredPaulOW | Sifflement de l'élan |
| « Impact Sounds » de Kenney (kenney.nl) : gazon, neige, bois, métal, chocs sourds | Rebonds, sable, tronc, poteau, clic |
| Freesound 174797, toiletrolltube (pierres dans un bain) | Balle dans l'eau |
| Freesound 218304, MentalSanityOff (pas dans les feuilles) | Balle dans un arbre |
| Freesound 187769, dwareing ; 181132 et 223127, keweldog ; 122616, urupin | Oiseaux |
| Freesound 117504, klangfabrik | Vent |

Les frappes, la coupe et l'élan viennent des préécoutes publiques de Freesound (page de chaque son vérifiée
CC0 le 2 janvier 2027). Le bâton exact n'est indiqué que pour 593483 (driver) et 119451 (petite tape) : les
autres sont classés d'après leur timbre. Les autres extraits Freesound ont été pris dans la copie du jeu de données ESC-50 (K. J. Piczak), dont le fichier
LICENSE indique la licence de chaque extrait ; seuls des extraits marqués CC0 sont utilisés.

## Icônes de l'interface

- `assets/icones/*.png` : [Lucide](https://lucide.dev), licence ISC (`assets/icones/LICENCE-lucide.txt`), converties en
  images blanches de 96 px.

## Parcours Longchamp (Sherbrooke)

- **Greens, drapeaux, fosses de sable, étangs, ruisseaux, arbres, boisés et limites du club** :
  © contributeurs [OpenStreetMap](https://www.openstreetmap.org/copyright), licence
  [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/). Le jeu doit afficher « © contributeurs
  OpenStreetMap » là où le parcours est présenté. Les données dérivées (`data/longchamp/`) restent sous ODbL.
- **Couloirs des trous, arbres, relief du club et pentes des greens** : LiDAR du Québec, ministère des Ressources
  naturelles et des Forêts, licence [CC-BY 4.0](https://www.donneesquebec.ca/recherche/dataset/produits-derives-de-base-du-lidar)
  (hauteur de canopée, service WMS geoegl.msp.gouv.qc.ca; modèle numérique de terrain à 1 m, feuillet 21E05NO,
  diffusion.mffp.gouv.qc.ca; modèle de hauteur de canopée à 1 m du même feuillet pour les arbres, un par un).
  Le contour des greens d'OpenStreetMap est recalé sur le plateau du green que montre
  le modèle de terrain.
- **Horizon (montagnes autour de Sherbrooke)** : SRTM 90 m (NASA/USGS, domaine public), obtenu par
  [OpenTopoData](https://www.opentopodata.org/).
- **Normales et distances** : carte de pointage publique du club.
- **Départs et allées** : absents d'OpenStreetMap. Les départs sont placés sur les vrais tertres que montre le
  modèle de terrain du LiDAR (petits plateaux plats et surélevés); les allées suivent les couloirs sans arbres
  du LiDAR (`tools/longchamp/build_longchamp.py`, doglegs compris). Les fosses de sable d'OSM sont recalées sur
  leur creux dans le LiDAR quand les deux concordent.
- Aucune image satellite (Google Maps ou autre) n'a été utilisée.
- Avant de publier le jeu avec le nom du club, il faut l'accord du Golf et Académie Longchamp.

## Terrain Val-Pinède

Terrain imaginaire dont le tracé et le relief viennent de données ouvertes (`tools/parcours/construire.py`).

- **Tracé, allées, greens, fosses, départs, eau** : © contributeurs [OpenStreetMap](https://www.openstreetmap.org/copyright),
  licence [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/). Les données dérivées (`data/val_pinede/`) restent sous ODbL.
- **Relief, pentes des greens, arbres** : U.S. Geological Survey, 3D Elevation Program, domaine public.
- **Horizon** : SRTM 90 m (NASA/USGS, domaine public), par [OpenTopoData](https://www.opentopodata.org/).
- **Grands pins et buissons en fleurs** (`arbres_sud.glb`) : création originale (`tools/blender/arbres.py`).
- Aucune image satellite n'a été utilisée.

## Sol des trous finis dans Blender

| Fichiers | Source | Licence |
|---|---|---|
| `assets/parcours/trou_NN/sol.png` (grain et nuances du sol, cuits par `tools/blender/cuire_trou.py`) | Textures Poly Haven (<https://polyhaven.com>) : leafy_grass, sparse_grass, forest_leaves_02, coast_sand_01, forrest_ground_01 | CC0 1.0 (domaine public) |
