# Convertit des images EXR (sortie de make_trees.py) en tableaux numpy float16 (.npy), lisibles sans Blender.
import bpy, sys, numpy as np
for p in sys.argv[1:]:
    im = bpy.data.images.load(p)
    w, h = im.size
    a = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(a)
    np.save(p[:-4] + '.npy', a.reshape(h, w, 4)[::-1].astype(np.float16))
    bpy.data.images.remove(im)
