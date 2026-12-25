# GolfV2

Jeu de golf sur cellulaire (Godot 4.7, rendu « Mobile »), parcours de Longchamp (Sherbrooke) recréé à partir
du LiDAR du Québec et d'OpenStreetMap. C'est la suite de **GolfPro** (dossier `golfpro/` de l'ancien dépôt
`golf-realiste`), reprise ici comme racine du projet, avec son historique Git. L'ancien jeu « Golf réaliste »
et ses doublons ne sont pas repris.

## Organisation

| Dossier | Contenu | Statut pour la refonte |
|---|---|---|
| `core/` | Physique du vol et du putt, frappes avancées (effet, trajectoire, tracé d'élan), trou, parcours, scores | **À garder intact** |
| `data/longchamp/` | Les 18 trous (carte des surfaces, relief, pentes des greens, ombres), générés par `tools/longchamp/` | À garder |
| `game/` | Scène principale, menus, HUD, barre de puissance, vent, encart d'impact | Menus et HUD à refaire |
| `game/world/` | Monde 3D : terrain, forêt, herbe, eau, ciel, golfeur, caméras | Golfeur, élan, caméras, eau, ciel à garder ; arbres, sol, éclairage à refaire |
| `assets/` | Golfeur (MakeHuman + élan), feuillage, balle, grain du sol | |
| `audio/` | Musique (`tools/make_audio.py`), bruitages et ambiance (`tools/make_sfx.py`) | |
| `tests/` | Tests sans affichage de la physique, du putting et du parcours | |
| `tools/` | Outils hors du jeu (exclus de l'APK) : golfeur et élan (Blender), feuillage, textures, captures de rendu, parcours Longchamp | |
| `signature/` | Clé de **debug** des APK d'essai (publique) | |

## Lancer

```sh
godot --headless --path . --import            # première fois
godot --headless --path . --script res://tests/run_tests.gd   # tests
XDG_DATA_HOME=$(mktemp -d) godot --headless --path . --script res://tests/run_menu.gd   # menu, reprise, records
godot --path .                                # jouer sur l'ordinateur
```

## APK d'essai

Chaque envoi sur une branche `claude/**` ou `main` fabrique un APK (workflow « APK Android ») et le publie
dans la version GitHub **essai-telephone** de ce dépôt. Même paquet (`com.golfpro.jeu`) et même clé que
l'ancien GolfPro : il s'installe par-dessus.

## Crédits

Voir [CREDITS.md](CREDITS.md). L'affichage « © contributeurs OpenStreetMap » est obligatoire là où le parcours
est présenté.
