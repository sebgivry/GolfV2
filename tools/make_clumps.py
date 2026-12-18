"""GolfPro : bouquets de feuillage pré-rendus (Blender, Cycles).

Chaque bouquet : 70 à 95 rameaux photographiés (sources/leaves_*.png) disposés en boule bosselée,
rendus de face avec l'occlusion ambiante (le creux du bouquet est plus sombre) et leurs normales.
Le jeu pose ces images sur des panneaux face à la caméra pour former la couronne : un arbre plein
et doux, en quelques dizaines d'images au lieu de centaines de feuilles.

Sortie : assets/arbres/feuillage.png (couleur × ombre interne, alpha) et feuillage_n.png (normale,
repère de la caméra : x à droite, y en haut, z vers la caméra) ; une rangée de 4 variantes par feuillage.

    pip install bpy pillow numpy ; python tools/make_clumps.py
"""
import math
import os
import random

import bpy
import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC = os.path.join(ROOT, "tools", "sources")
OUT = os.path.join(ROOT, "assets", "arbres")
TILE = 512
NAMES = ["pine", "oak", "ash", "aspen"]


def reset(mode):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 32
    sc.cycles.use_denoising = False
    sc.render.film_transparent = True
    sc.render.resolution_x = TILE
    sc.render.resolution_y = TILE
    sc.render.resolution_percentage = 100
    sc.view_settings.view_transform = "Standard" if mode == "col" else "Raw"
    sc.world = bpy.data.worlds.new("w")
    return sc


def leaf_material(name, mode):
    """mode 'col' : couleur du rameau × occlusion ambiante, sans lumière ; 'nrm' : normale (repère caméra)."""
    img = bpy.data.images.load(os.path.join(SRC, "leaves_%s.png" % name))
    m = bpy.data.materials.new("leaf")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    em = nt.nodes.new("ShaderNodeEmission")
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    if mode == "col":
        ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
        ao.inputs["Distance"].default_value = 0.35
        ao.samples = 16
        mr = nt.nodes.new("ShaderNodeMapRange")
        mr.inputs["To Min"].default_value = 0.45 # ombre interne : 0,45 au fond du bouquet, 1 dehors
        mr.inputs["To Max"].default_value = 1.0
        mul = nt.nodes.new("ShaderNodeVectorMath")
        mul.operation = "MULTIPLY"
        nt.links.new(ao.outputs["AO"], mr.inputs["Value"])
        nt.links.new(tex.outputs["Color"], mul.inputs[0])
        nt.links.new(mr.outputs["Result"], mul.inputs[1])
        nt.links.new(mul.outputs["Vector"], em.inputs["Color"])
    else:
        geo = nt.nodes.new("ShaderNodeNewGeometry")
        vt = nt.nodes.new("ShaderNodeVectorTransform")
        vt.vector_type = "NORMAL"
        vt.convert_from = "WORLD"
        vt.convert_to = "CAMERA"
        ma = nt.nodes.new("ShaderNodeVectorMath")
        ma.operation = "MULTIPLY_ADD"
        ma.inputs[1].default_value = (0.5, 0.5, -0.5) # caméra Blender : -z vers l'avant -> z vers la caméra
        ma.inputs[2].default_value = (0.5, 0.5, 0.5)
        nt.links.new(geo.outputs["Normal"], vt.inputs["Vector"])
        nt.links.new(vt.outputs["Vector"], ma.inputs[0])
        nt.links.new(ma.outputs["Vector"], em.inputs["Color"])
    nt.links.new(tex.outputs["Alpha"], mix.inputs[0])
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    return m


def clump(mat, seed, cone):
    """Rameaux posés à plat sur une boule bosselée (face vers l'extérieur, un peu inclinés) : vu de
    n'importe quel côté, le bouquet est plein, comme une touffe de feuillage."""
    rnd = random.Random(seed)
    verts, faces, uvs = [], [], []
    for _ in range(rnd.randint(110, 140)):
        while True:
            d = np.array([rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)])
            if 0.05 < np.linalg.norm(d) <= 1.0:
                break
        d /= np.linalg.norm(d)
        shell = rnd.uniform(0.35, 0.8) ** 0.6 # surtout près de la surface
        bump = 1.0 + 0.12 * math.sin(d[0] * 5 + seed) * math.sin(d[2] * 4 + seed * 0.7)
        p = d * shell * bump * 0.75
        p[2] *= 0.78
        if cone:
            p[2] = p[2] * 0.7 - 0.05
        # Tige dans le plan tangent (un peu vers le bas, comme un rameau qui retombe), normale ≈ d
        t = np.cross(d, np.array([rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)]))
        if np.linalg.norm(t) < 1e-3:
            continue
        t /= np.linalg.norm(t)
        t = t + d * rnd.uniform(-0.35, 0.6) + np.array([0, 0, -0.25 if cone else -0.1])
        t /= np.linalg.norm(t)
        side = np.cross(d, t)
        side /= max(np.linalg.norm(side), 1e-6)
        size = rnd.uniform(0.4, 0.58)
        base = p - t * size * 0.45
        w = size * 0.5
        quad = [base - side * w, base + side * w, base + side * w + t * size, base - side * w + t * size]
        k = len(verts)
        verts += [tuple(v) for v in quad]
        faces.append((k, k + 1, k + 2, k + 3))
        uvs += [(0, 0), (1, 0), (1, 1), (0, 1)]
    me = bpy.data.meshes.new("clump")
    me.from_pydata(verts, [], faces)
    uvl = me.uv_layers.new()
    for loop in me.loops:
        uvl.data[loop.index].uv = uvs[loop.vertex_index]
    ob = bpy.data.objects.new("clump", me)
    ob.data.materials.append(mat)
    bpy.context.scene.collection.objects.link(ob)


def camera(sc):
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam.ortho_scale = 1.9
    ob = bpy.data.objects.new("cam", cam)
    ob.location = (0, -6, 0)
    ob.rotation_euler = (math.pi / 2, 0, 0)
    sc.collection.objects.link(ob)
    sc.camera = ob


def recolor(rgba, hue_deg):
    """Feuillage d'automne (tremble) -> vert d'été : même clarté, teinte changée."""
    im = Image.fromarray(rgba, "RGBA")
    h, s, v = im.convert("RGB").convert("HSV").split()
    h = h.point(lambda _: int(hue_deg / 360 * 255))
    s = s.point(lambda x: int(x * 0.85))
    rgb = Image.merge("HSV", (h, s, v)).convert("RGB")
    out = np.asarray(rgb.convert("RGBA")).copy()
    out[..., 3] = rgba[..., 3]
    return out


def main():
    """Atlas assets/arbres/feuillage.png (couleur) et feuillage_n.png (normales) : une rangée de
    4 variantes par feuillage, dans l'ordre de NAMES (game/world/forest.gd, ROW_*)."""
    os.makedirs(OUT, exist_ok=True)
    os.makedirs("/tmp/clumps", exist_ok=True)
    atl = {m: np.zeros((TILE * 4, TILE * 4, 4), np.uint8) for m in ("col", "nrm")}
    for r, name in enumerate(NAMES):
        for v in range(4):
            for mode in ("col", "nrm"):
                sc = reset(mode)
                camera(sc)
                clump(leaf_material(name, mode), 100 + v * 31 + ["oak", "ash", "aspen", "pine"].index(name) * 7, name == "pine")
                path = "/tmp/clumps/%s_%d_%s.png" % (name, v, mode)
                sc.render.filepath = path
                sc.render.image_settings.file_format = "PNG"
                sc.render.image_settings.color_mode = "RGBA"
                bpy.ops.render.render(write_still=True)
                tile = np.asarray(Image.open(path).convert("RGBA"))
                if mode == "col" and name == "aspen":
                    tile = recolor(tile, 75)
                atl[mode][r * TILE:(r + 1) * TILE, v * TILE:(v + 1) * TILE] = tile
        print("ok", name, flush=True)
    # Creux du bouquet presque noirs : remontés vers un vert sombre (pas de trous noirs dans la couronne)
    col = atl["col"].astype(np.float32)
    lum = col[..., :3].mean(-1)
    w = (np.clip((40 - lum) / 40, 0, 1) * (col[..., 3] > 0))[..., None]
    col[..., :3] = col[..., :3] * (1 - w) + np.maximum(col[..., :3], np.array([38, 58, 22], np.float32)) * w
    atl["col"] = col.astype(np.uint8)
    Image.fromarray(atl["col"], "RGBA").save(os.path.join(OUT, "feuillage.png"))
    Image.fromarray(atl["nrm"], "RGBA").save(os.path.join(OUT, "feuillage_n.png"))


if __name__ == "__main__":
    main()
