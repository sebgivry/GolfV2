# Arbres stylisés : sources

Modèles « Ultimate Stylized Nature » de [Quaternius](https://quaternius.com), licence CC0 (domaine public),
récupérés depuis le dépôt public github.com/walterpalladino/godot-quaternius-ultimate-stylized-nature :
- `feuillu` : NormalTree_1, `feuillu_b` : NormalTree_3, `erable` : MapleTree_1 (automne)
- `tremble` : BirchTree_2
- `sapin_a`, `sapin_b`, `sapin_c` : PineTree_1, PineTree_2, PineTree_4
- `buisson` : Bush_Large

Couleurs du feuillage ramenées vers des verts plus profonds (textures retouchées avant le rendu), puis
allégés par `tools/arbres/make_trees.py` (FBX ; textures dans ARBRES_TEX), `exr2npy.py` et `assemble.py`,
comme les arbres photo de `assets/arbres/`. Servent aux trous au style « dessin ».
