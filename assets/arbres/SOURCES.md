# Arbres : sources

Modèles 3D de [Poly Haven](https://polyhaven.com), licence CC0 (domaine public) :
- `feuillu` : jacaranda_tree
- `tremble` : tree_small_02
- `sapin_a`, `sapin_b`, `sapin_c` : fir_tree_01 (ses 3 arbres)

Allégés par `tools/arbres/make_trees.py` (Blender, bpy), puis `exr2npy.py` et `assemble.py` :
bois réduit à environ 1 200 triangles, feuillage en cartes (atlas `feuilles_*.png`), images
lointaines vues de 8 côtés (`loin.png`, `loin_n.png`), écorces (`ecorce_*.jpg`), maillages (`modeles.json`).
`feuillage.png` sert encore aux arbustes.
