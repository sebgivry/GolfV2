"""Rend dans Blender (Cycles) les habillages en relief de l'interface : boutons, panneaux, disque
FRAPPER, balle d'effet et icônes 3D. Les images vont dans assets/ui/ (PNG transparents).

  /opt/bvenv/bin/python tools/interface/rendu_boutons.py <studio.hdr> [noms...]

Le studio : HDRI « studio_small_09 » de Poly Haven (CC0), téléchargé à part (il n'est pas dans le dépôt).
Les boutons et panneaux sont vus de dessus (caméra orthographique), pour être étirés en 9 tranches
dans Godot (StyleBoxTexture) : seules les bandes du milieu s'étirent.
"""
import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector

ICI = os.path.dirname(os.path.abspath(__file__))
SORTIE = os.path.normpath(os.path.join(ICI, "..", "..", "assets", "ui"))


def srgb(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c] + [1.0]


def scene_vide(hdr, px_w, px_h, samples=48):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    sc.render.resolution_x = px_w
    sc.render.resolution_y = px_h
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    w = bpy.data.worlds.new("studio")
    sc.world = w
    w.use_nodes = True
    nt = w.node_tree
    env = nt.nodes.new("ShaderNodeTexEnvironment")
    env.image = bpy.data.images.load(hdr)
    mapping = nt.nodes.new("ShaderNodeMapping")
    coord = nt.nodes.new("ShaderNodeTexCoord")
    nt.links.new(coord.outputs["Generated"], mapping.inputs["Vector"])
    nt.links.new(mapping.outputs["Vector"], env.inputs["Vector"])
    mapping.inputs["Rotation"].default_value = (0.0, 0.0, math.radians(90))
    bg = nt.nodes["Background"]
    bg.inputs["Strength"].default_value = 0.9
    nt.links.new(env.outputs["Color"], bg.inputs["Color"])
    # Lumière principale : du haut de l'écran, un peu de face (reflet en haut des boutons)
    ld = bpy.data.lights.new("cle", "AREA")
    ld.energy = 900
    ld.size = 6
    lo = bpy.data.objects.new("cle", ld)
    lo.location = (0.0, 6.0, 8.0)
    lo.rotation_euler = (math.radians(-35), 0, 0)
    sc.collection.objects.link(lo)
    return sc


def camera_dessus(sc, larg, haut):
    cd = bpy.data.cameras.new("cam")
    cd.type = "ORTHO"
    cd.ortho_scale = max(larg, haut)
    co = bpy.data.objects.new("cam", cd)
    co.location = (0, 0, 20)
    sc.collection.objects.link(co)
    sc.camera = co
    return co


def matiere(nom, couleur, rugo=0.32, vernis=0.6, metal=0.0, emis=0.0):
    m = bpy.data.materials.new(nom)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = srgb(couleur) if isinstance(couleur, str) else couleur
    p.inputs["Roughness"].default_value = rugo
    p.inputs["Metallic"].default_value = metal
    p.inputs["Coat Weight"].default_value = vernis
    p.inputs["Coat Roughness"].default_value = 0.08
    if emis > 0:
        p.inputs["Emission Color"].default_value = srgb(couleur) if isinstance(couleur, str) else couleur
        p.inputs["Emission Strength"].default_value = emis
    return m


def matiere_degrade(nom, haut_c, bas_c, y0, y1, rugo=0.3, vernis=0.7):
    """Dessus de bouton : plus clair en haut, plus foncé en bas (selon la hauteur dans l'image)."""
    m = bpy.data.materials.new(nom)
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    co = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = y0
    mr.inputs["From Max"].default_value = y1
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = srgb(bas_c)
    ramp.color_ramp.elements[1].color = srgb(haut_c)
    nt.links.new(co.outputs["Object"], sep.inputs["Vector"])
    nt.links.new(sep.outputs["Y"], mr.inputs["Value"])
    nt.links.new(mr.outputs["Result"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], p.inputs["Base Color"])
    p.inputs["Roughness"].default_value = rugo
    p.inputs["Coat Weight"].default_value = vernis
    p.inputs["Coat Roughness"].default_value = 0.06
    return m


def matiere_reflet(nom, y0, y1, force=0.55):
    """Reflet brillant : blanc qui s'efface vers le bas."""
    m = bpy.data.materials.new(nom)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = 1.0
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    co = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = y0
    mr.inputs["From Max"].default_value = y1
    mr.inputs["To Max"].default_value = force
    nt.links.new(co.outputs["Object"], sep.inputs["Vector"])
    nt.links.new(sep.outputs["Y"], mr.inputs["Value"])
    nt.links.new(mr.outputs["Result"], mix.inputs["Fac"])
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    return m


def dalle(nom, larg, haut, rayon, epais, arrondi, mat, z=0.0, dy=0.0):
    """Rectangle arrondi en relief : coins de rayon `rayon`, bord du dessus arrondi de `arrondi`."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= larg
        v.co.y *= haut
        v.co.z = (v.co.z + 0.5) * epais + z - epais
        v.co.y += dy
    me = bpy.data.meshes.new(nom)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(nom, me)
    bpy.context.scene.collection.objects.link(ob)
    # 1) coins (arêtes verticales) : grand rayon
    att = me.attributes.new("bevel_weight_edge", "FLOAT", "EDGE")
    for e in me.edges:
        a, b = me.vertices[e.vertices[0]].co, me.vertices[e.vertices[1]].co
        att.data[e.index].value = 1.0 if abs(a.x - b.x) < 1e-6 and abs(a.y - b.y) < 1e-6 else 0.0
    mod = ob.modifiers.new("coins", "BEVEL")
    mod.limit_method = "WEIGHT"
    mod.width = min(rayon, larg * 0.5 - 1e-3, haut * 0.5 - 1e-3)
    mod.segments = 24
    mod2 = ob.modifiers.new("bord", "BEVEL")
    mod2.limit_method = "ANGLE"
    mod2.angle_limit = math.radians(60)
    mod2.width = arrondi
    mod2.segments = 10
    mod2.profile = 0.5
    ob.data.materials.append(mat)
    for p in ob.data.polygons:
        p.use_smooth = True
    ob.modifiers.new("lisse", "WEIGHTED_NORMAL")
    return ob


def sol_ombre(sc, taille=40):
    bpy.ops.mesh.primitive_plane_add(size=taille, location=(0, 0, -3.0))
    pl = bpy.context.active_object
    pl.is_shadow_catcher = True
    return pl


def rendre(sc, nom):
    os.makedirs(SORTIE, exist_ok=True)
    sc.render.filepath = os.path.join(SORTIE, nom + ".png")
    bpy.ops.render.render(write_still=True)
    print("rendu", nom)


# ------------------------------------------------------------------ boutons et panneaux
# Un pixel = 0,01 unité. Image 320 x 220 pour un bouton 280 x 150 (marges pour l'ombre).
BOUTONS = {  # ppu 60 : bouton 168 x 90 px, rond 90 px, coins de 30 px
    # nom : (couleur du dessus, couleur du rebord, vernis, rugosité)
    "bouton_vert": ("#43d16a", "#1c7a36", 0.7, 0.3),
    "bouton_or": ("#ffcb2e", "#b9780a", 0.7, 0.3),
    "bouton_bleu": ("#3a8cff", "#1a48a8", 0.7, 0.3),
    "bouton_rouge": ("#f0503f", "#9c2219", 0.7, 0.3),
    "bouton_verre": ("#17367a", "#081a42", 0.5, 0.35),
    "bouton_blanc": ("#f4f7ff", "#9aa8c8", 0.6, 0.3),
}


def eclaircir(h, k):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) for i in (0, 2, 4)]
    c = [max(0, min(255, int(x + (255 - x) * k if k > 0 else x * (1 + k)))) for x in c]
    return "#%02x%02x%02x" % tuple(c)


def bouton(hdr, nom, dessus, rebord, vernis, rugo, enfonce=False, L=2.8, H=1.5, R=0.5, ppu=60, reflet=0.42, prof=0.13):
    """Bouton en relief vu de dessus. L, H, R en unités; ppu = pixels par unité dans l'image."""
    m = 0.4
    sc = scene_vide(hdr, int((L + m) * ppu), int((H + m) * ppu))
    camera_dessus(sc, L + m, H + m)
    prof = prof * 0.4 if enfonce else prof
    dalle("contour", L + 0.06, H + 0.06, R + 0.03, 0.3, 0.05, matiere("contour", eclaircir(rebord, -0.45), 0.6, 0.0),
          z=-0.08, dy=-prof)
    dalle("rebord", L, H, R, 0.3, 0.08, matiere("rebord", rebord, 0.5, 0.2), z=-0.06, dy=-prof)
    dy = -prof * 0.6 if enfonce else 0.0
    top = matiere_degrade("dessus", eclaircir(dessus, 0.18), eclaircir(dessus, -0.12), -H * 0.5 + dy, H * 0.5 + dy, rugo, vernis)
    dalle("dessus", L, H - 0.03, R, 0.3, min(0.14, R * 0.4), top, z=0.0, dy=dy)
    if reflet > 0:
        r = dalle("reflet", L - 2 * R * 0.3, H * 0.42, R * 0.6, 0.01, 0.0,
                  matiere_reflet("reflet", H * 0.02 + dy, H * 0.42 + dy, reflet), z=0.0105, dy=H * 0.24 + dy)
        r.visible_shadow = False
    rendre(sc, nom.replace("_p", "_bas_p") if enfonce and nom.endswith("_p") else nom + ("_bas" if enfonce else ""))


def panneau(hdr, nom, couleur, rebord, ppu=60):
    L, R = 2.2, 0.55
    sc = scene_vide(hdr, int((L + 0.3) * ppu), int((L + 0.3) * ppu), 40)
    camera_dessus(sc, L + 0.3, L + 0.3)
    dalle("contour", L + 0.04, L + 0.04, R + 0.02, 0.2, 0.04, matiere("contour", eclaircir(rebord, -0.5), 0.6, 0.0), z=-0.05, dy=-0.06)
    dalle("rebord", L, L, R, 0.2, 0.04, matiere("rebord", rebord, 0.4, 0.2), z=-0.04, dy=-0.06)
    top = matiere_degrade("dessus", eclaircir(couleur, 0.1), eclaircir(couleur, -0.1), -L / 2, L / 2, 0.45, 0.3)
    dalle("dessus", L - 0.04, L - 0.04, R - 0.02, 0.2, 0.08, top, z=0.0, dy=0.0)
    rendre(sc, nom)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    hdr = args[0]
    quoi = set(args[1:])
    tout = not quoi
    for nom, (d, r, v, g) in BOUTONS.items():
        refl = 0.16 if nom == "bouton_verre" else 0.42
        for enf in (False, True):
            if tout or nom in quoi:
                bouton(hdr, nom, d, r, v, g, enf, reflet=refl)
            pn = nom + "_p"
            if tout or pn in quoi or nom in quoi:
                bouton(hdr, pn, d, r, v, g, enf, ppu=40, reflet=refl)
            rn = nom.replace("bouton", "rond")
            if tout or rn in quoi:
                bouton(hdr, rn, d, r, v, g, enf, L=1.5, H=1.5, R=0.75, reflet=refl, prof=0.1)
    if tout or "disque" in quoi:
        for enf in (False, True):
            bouton(hdr, "disque_or", "#ffc52a", "#a86a06", 0.8, 0.25, enf, L=2.0, H=2.0, R=1.0, ppu=110, reflet=0.5, prof=0.1)
    if tout or "panneau" in quoi:
        panneau(hdr, "panneau", "#0f2a63", "#04102b")
        panneau(hdr, "panneau_clair", "#22509e", "#0a1d45")
        panneau(hdr, "panneau_blanc", "#eef3fc", "#8d9cbd")


if __name__ == "__main__":
    main()
