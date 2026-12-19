"""Rend dans Blender (Cycles) les icônes 3D de l'interface et la balle de l'effet (assets/ui/icone_*.png,
assets/ui/balle_effet.png). Formes simples, couleurs franches, vernis brillant (style jeux mobiles).

  /opt/bvenv/bin/python tools/interface/rendu_icones.py <studio.hdr> [noms...]
"""
import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector, Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from rendu_boutons import srgb, matiere, scene_vide, SORTIE, rendre  # noqa: E402

PX = 160


def scene(hdr, px=PX, samples=40):
    sc = scene_vide(hdr, px, px, samples)
    cd = bpy.data.cameras.new("cam")
    cd.lens = 70
    co = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(co)
    sc.camera = co
    co.location = (0.0, -9.0, 4.2)
    direction = Vector((0, 0, 0.0)) - co.location
    co.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    # contre-jour : liseré clair
    ld = bpy.data.lights.new("contre", "AREA")
    ld.energy = 500
    ld.size = 3
    lo = bpy.data.objects.new("contre", ld)
    lo.location = (-3, 5, 4)
    lo.rotation_euler = (Vector((0, 0, 0)) - lo.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(lo)
    return sc


def cadrer(sc, objs, marge=0.86):
    """Place la caméra pour que les objets remplissent l'image."""
    pts = []
    for o in objs:
        dg = bpy.context.evaluated_depsgraph_get()
        oe = o.evaluated_get(dg)
        for c in oe.bound_box:
            pts.append(oe.matrix_world @ Vector(c))
    lo_ = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    ctr = (lo_ + hi) * 0.5
    rad = (hi - lo_).length * 0.5
    cam = sc.camera
    d = Vector((0.0, -9.0, 4.2)).normalized()
    fov = 2 * math.atan(18.0 / cam.data.lens)
    dist = rad * marge / math.sin(fov * 0.5)
    cam.location = ctr + d * dist
    cam.rotation_euler = (ctr - cam.location).to_track_quat("-Z", "Y").to_euler()


def lisse(o, sub=2):
    for p in o.data.polygons:
        p.use_smooth = True
    if sub:
        m = o.modifiers.new("sub", "SUBSURF")
        m.levels = sub
        m.render_levels = sub
    return o


def obj_bm(nom, bm, mat):
    me = bpy.data.meshes.new(nom)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(nom, me)
    bpy.context.scene.collection.objects.link(o)
    o.data.materials.append(mat)
    return o


def cylindre(nom, r, h, mat, loc=(0, 0, 0), seg=40, rot=None):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=h, vertices=seg, location=loc)
    o = bpy.context.active_object
    o.name = nom
    if rot:
        o.rotation_euler = rot
    o.data.materials.append(mat)
    b = o.modifiers.new("b", "BEVEL")
    b.width = min(r, h) * 0.15
    b.segments = 4
    for p in o.data.polygons:
        p.use_smooth = True
    o.modifiers.new("wn", "WEIGHTED_NORMAL")
    return o


def boite(nom, sx, sy, sz, mat, loc=(0, 0, 0), bev=0.08, rot=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.active_object
    o.name = nom
    o.scale = (sx, sy, sz)
    if rot:
        o.rotation_euler = rot
    bpy.ops.object.transform_apply(scale=True)
    o.data.materials.append(mat)
    b = o.modifiers.new("b", "BEVEL")
    b.width = bev
    b.segments = 4
    for p in o.data.polygons:
        p.use_smooth = True
    o.modifiers.new("wn", "WEIGHTED_NORMAL")
    return o


def tour(nom, profil, mat, seg=48):
    """Objet de révolution autour de Z à partir d'un profil [(r, z), ...]."""
    bm = bmesh.new()
    vs = [bm.verts.new((r, 0, z)) for r, z in profil]
    for a, b in zip(vs, vs[1:]):
        bm.edges.new((a, b))
    bmesh.ops.spin(bm, geom=bm.verts[:] + bm.edges[:], cent=(0, 0, 0), axis=(0, 0, 1), angle=math.tau, steps=seg)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    o = obj_bm(nom, bm, mat)
    for p in o.data.polygons:
        p.use_smooth = True
    return o


def balle_matiere(nom="balle"):
    m = bpy.data.materials.new(nom)
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = srgb("#f7f8fa")
    p.inputs["Roughness"].default_value = 0.35
    p.inputs["Coat Weight"].default_value = 0.6
    p.inputs["Coat Roughness"].default_value = 0.1
    vor = nt.nodes.new("ShaderNodeTexVoronoi")
    vor.feature = "F1"
    vor.inputs["Scale"].default_value = 15.0
    vor.inputs["Randomness"].default_value = 0.35
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.interpolation_type = "SMOOTHSTEP"
    mr.inputs["From Min"].default_value = 0.0
    mr.inputs["From Max"].default_value = 0.5
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.6
    bump.inputs["Distance"].default_value = 0.03
    co = nt.nodes.new("ShaderNodeTexCoord")
    nt.links.new(co.outputs["Object"], vor.inputs["Vector"])
    nt.links.new(vor.outputs["Distance"], mr.inputs["Value"])
    nt.links.new(mr.outputs["Result"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], p.inputs["Normal"])
    return m


def sphere(nom, r, mat, loc=(0, 0, 0), sub=3):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=48, ring_count=24)
    o = bpy.context.active_object
    o.name = nom
    o.data.materials.append(mat)
    for p in o.data.polygons:
        p.use_smooth = True
    return o


# ------------------------------------------------------------------------ icônes

def ic_drapeau():
    blanc = matiere("blanc", "#f3f5fa", 0.3, 0.5)
    rouge = matiere("rouge", "#ef3b35", 0.35, 0.6)
    vert = matiere("vert", "#45c35a", 0.35, 0.5)
    sol = cylindre("green", 1.25, 0.22, vert, loc=(0, 0, -0.11))
    trou = cylindre("trou", 0.2, 0.05, matiere("noir", "#10151c", 0.6, 0.0), loc=(0.15, -0.2, 0.0))
    mat_ = cylindre("mat", 0.06, 2.7, blanc, loc=(0.15, -0.2, 1.35))
    # drapeau ondulé
    bm = bmesh.new()
    nx, ny = 16, 6
    grid = []
    for j in range(ny + 1):
        row = []
        for i in range(nx + 1):
            u, v = i / nx, j / ny
            x = 0.2 + u * 1.3
            y = -0.2 + math.sin(u * 5.0) * 0.14 * u
            z = 2.65 - v * 0.85 + u * 0.05
            row.append(bm.verts.new((x, y, z)))
        grid.append(row)
    for j in range(ny):
        for i in range(nx):
            bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
    fl = obj_bm("drapeau", bm, rouge)
    s = fl.modifiers.new("s", "SOLIDIFY")
    s.thickness = 0.06
    for p in fl.data.polygons:
        p.use_smooth = True
    return [sol, trou, mat_, fl]


def ic_trophee():
    oro = matiere("or", "#ffbf1f", 0.22, 0.6, metal=0.85)
    bois = matiere("socle", "#3b2a5e", 0.4, 0.5)
    coupe = tour("coupe", [(0.0, 1.0), (0.32, 1.0), (0.42, 1.25), (0.85, 1.75), (1.05, 2.55), (1.08, 2.62),
                           (0.98, 2.6), (0.8, 1.9), (0.3, 1.38), (0.0, 1.35)], oro)
    lisse(coupe, 1)
    pied = tour("pied", [(0.0, 0.42), (0.18, 0.42), (0.16, 0.8), (0.26, 1.02), (0.0, 1.05)], oro)
    lisse(pied, 1)
    base = tour("base", [(0.0, 0.25), (0.62, 0.25), (0.6, 0.45), (0.0, 0.45)], oro)
    socle = boite("socle", 1.5, 1.1, 0.5, bois, loc=(0, 0, 0.0), bev=0.1)
    anses = []
    for sx in (-1, 1):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.36, minor_radius=0.08, location=(sx * 1.0, 0, 2.0),
                                         rotation=(math.pi / 2, 0, 0))
        t = bpy.context.active_object
        t.data.materials.append(oro)
        for p in t.data.polygons:
            p.use_smooth = True
        anses.append(t)
    etoile = etoile_obj("etoile", 0.28, matiere("blanc", "#ffffff", 0.3, 0.6, emis=0.3), loc=(0, -1.0, 1.95))
    etoile.rotation_euler = (math.radians(80), 0, 0)
    return [coupe, pied, base, socle, etoile] + anses


def etoile_obj(nom, r, mat, loc=(0, 0, 0)):
    bm = bmesh.new()
    pts = []
    for i in range(10):
        a = math.pi / 2 + i * math.pi / 5
        rr = r if i % 2 == 0 else r * 0.45
        pts.append(bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, 0)))
    f = bm.faces.new(pts)
    ext = bmesh.ops.extrude_face_region(bm, geom=[f])
    for v in [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]:
        v.co.z += 0.08
    o = obj_bm(nom, bm, mat)
    o.location = loc
    return o


def ic_engrenage():
    acier = matiere("acier", "#a9bddf", 0.25, 0.5, metal=0.7)
    bm = bmesh.new()
    n = 10
    m = n * 4
    ext, inn = [], []
    for i in range(m):
        a = (i + 0.5) / m * math.tau
        r = 1.0 if i % 4 in (1, 2) else 0.76
        ext.append(bm.verts.new((math.cos(a) * r, math.sin(a) * r, 0)))
        inn.append(bm.verts.new((math.cos(a) * 0.34, math.sin(a) * 0.34, 0)))
    for i in range(m):
        j = (i + 1) % m
        bm.faces.new((inn[i], inn[j], ext[j], ext[i]))
    g = obj_bm("engrenage", bm, acier)
    so = g.modifiers.new("ep", "SOLIDIFY")
    so.thickness = 0.36
    so.offset = 0
    b = g.modifiers.new("b", "BEVEL")
    b.width = 0.045
    b.segments = 3
    b.limit_method = "ANGLE"
    g.rotation_euler = (math.radians(58), 0, math.radians(8))
    for p in g.data.polygons:
        p.use_smooth = True
    g.modifiers.new("wn", "WEIGHTED_NORMAL")
    return [g]


def ic_accueil():
    mur = matiere("mur", "#f6efe0", 0.4, 0.4)
    toit = matiere("toit", "#ef4b3f", 0.3, 0.6)
    porte = matiere("porte", "#2f7ff5", 0.3, 0.6)
    m = boite("mur", 1.8, 1.4, 1.3, mur, loc=(0, 0, 0.65), bev=0.06)
    bm = bmesh.new()
    a = [bm.verts.new(p) for p in [(-1.1, -0.85, 1.25), (1.1, -0.85, 1.25), (0, -0.85, 2.25)]]
    b = [bm.verts.new(p) for p in [(-1.1, 0.85, 1.25), (1.1, 0.85, 1.25), (0, 0.85, 2.25)]]
    bm.faces.new(a[::-1])
    bm.faces.new(b)
    for i in range(3):
        j = (i + 1) % 3
        bm.faces.new((a[i], a[j], b[j], b[i]))
    t = obj_bm("toit", bm, toit)
    bv = t.modifiers.new("b", "BEVEL")
    bv.width = 0.06
    bv.segments = 3
    p = boite("porte", 0.45, 0.1, 0.75, porte, loc=(0, -0.7, 0.4), bev=0.05)
    f = boite("fenetre", 0.4, 0.1, 0.35, porte, loc=(0.55, -0.7, 0.85), bev=0.04)
    for o in (m, t, p, f):
        o.rotation_euler = (0, 0, math.radians(-18))
    return [m, t, p, f]


def ic_sac():
    rouge = matiere("sac", "#2f7ff5", 0.35, 0.6)
    blanc = matiere("bande", "#f3f5fa", 0.3, 0.5)
    acier = matiere("acier", "#c9d4e6", 0.2, 0.5, metal=0.8)
    noir = matiere("poignee", "#1d2433", 0.5, 0.2)
    s = cylindre("sac", 0.62, 2.4, rouge, loc=(0, 0, 1.2))
    b1 = cylindre("bande", 0.64, 0.18, blanc, loc=(0, 0, 2.2))
    b2 = cylindre("bande2", 0.64, 0.18, blanc, loc=(0, 0, 0.35))
    poche = boite("poche", 0.6, 0.4, 1.1, blanc, loc=(0, -0.55, 1.2), bev=0.15)
    objs = [s, b1, b2, poche]
    for k, (x, y, h) in enumerate([(-0.3, 0.05, 1.0), (0.05, 0.15, 1.3), (0.33, -0.05, 0.85)]):
        c = cylindre("manche%d" % k, 0.12, h, noir, loc=(x, y, 2.4 + h / 2))
        objs.append(c)
    for o in objs:
        o.location.rotate(Matrix.Rotation(math.radians(-12), 4, "Y"))
        o.rotation_euler.y = math.radians(-12)
    return objs


def ic_carte():
    blanc = matiere("papier", "#f8f9fc", 0.5, 0.3)
    bleu = matiere("ligne", "#2f7ff5", 0.4, 0.3)
    jaune = matiere("crayon", "#ffc52a", 0.3, 0.6)
    c = boite("carte", 2.0, 2.4, 0.1, blanc, loc=(0, 0, 0), bev=0.04)
    objs = [c]
    for i in range(4):
        objs.append(boite("l%d" % i, 1.6, 0.06, 0.02, bleu, loc=(0, 0.75 - i * 0.45, 0.06), bev=0.01))
    for i in range(3):
        objs.append(boite("c%d" % i, 0.06, 1.8, 0.02, bleu, loc=(-0.4 + i * 0.5, -0.0, 0.06), bev=0.01))
    cr = cylindre("crayon", 0.11, 2.2, jaune, loc=(0.4, -0.2, 0.25), rot=(0, math.radians(90), math.radians(35)))
    objs.append(cr)
    for o in objs:
        o.location.rotate(Matrix.Rotation(math.radians(55), 4, "X"))
        o.rotation_euler.x += math.radians(55)
    return objs


def ic_golfeur():
    peau = matiere("peau", "#f1c49a", 0.45, 0.2)
    chandail = matiere("chandail", "#ef4b3f", 0.4, 0.4)
    casq = matiere("casquette", "#2f7ff5", 0.35, 0.5)
    corps = tour("corps", [(0.0, 0.0), (1.2, 0.0), (1.25, 0.4), (1.1, 0.95), (0.6, 1.25), (0.0, 1.3)], chandail)
    lisse(corps, 1)
    tete = sphere("tete", 0.72, peau, loc=(0, 0, 2.0))
    cas = tour("casquette", [(0.0, 2.75), (0.5, 2.68), (0.72, 2.35), (0.76, 2.2), (0.0, 2.2)], casq)
    lisse(cas, 1)
    vis = boite("visiere", 0.9, 0.7, 0.06, casq, loc=(0, -0.7, 2.24), bev=0.03)
    return [corps, tete, cas, vis]


def ic_jouer():
    vert = matiere("vert", "#43d16a", 0.3, 0.7)
    bm = bmesh.new()
    pts = [bm.verts.new(p) for p in [(-0.7, 0, -1.0), (1.05, 0, 0), (-0.7, 0, 1.0)]]
    f = bm.faces.new(pts)
    ext = bmesh.ops.extrude_face_region(bm, geom=[f])
    for v in [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]:
        v.co.y += 0.5
    o = obj_bm("jouer", bm, vert)
    b = o.modifiers.new("b", "BEVEL")
    b.width = 0.14
    b.segments = 5
    return [o]


def ic_aide():
    bleu = matiere("bleu", "#2f7ff5", 0.3, 0.7)
    s = sphere("bulle", 1.0, bleu)
    bpy.ops.object.text_add(location=(0, -0.92, -0.42))
    t = bpy.context.active_object
    t.data.body = "?"
    t.data.size = 1.25
    t.data.extrude = 0.08
    t.data.align_x = "CENTER"
    t.data.bevel_depth = 0.02
    t.rotation_euler = (math.radians(90), 0, 0)
    t.data.materials.append(matiere("blanc", "#ffffff", 0.3, 0.5))
    return [s, t]


def ic_balle():
    s = sphere("balle", 1.0, balle_matiere(), loc=(0, 0, 1.0))
    tee = tour("tee", [(0.0, -0.9), (0.06, -0.8), (0.1, 0.4), (0.38, 0.78), (0.4, 0.86), (0.0, 0.82)],
               matiere("tee", "#ffc52a", 0.35, 0.5))
    return [s, tee]


ICONES = {
    "drapeau": ic_drapeau, "trophee": ic_trophee, "reglages": ic_engrenage, "accueil": ic_accueil,
    "sac": ic_sac, "carte": ic_carte, "golfeur": ic_golfeur, "jouer": ic_jouer, "aide": ic_aide,
    "balle": ic_balle,
}


def balle_effet(hdr):
    """La grosse balle de l'écran d'effet : vue de face, alvéoles, éclairée du haut à gauche."""
    sc = scene_vide(hdr, 400, 400, 64)
    cd = bpy.data.cameras.new("cam")
    cd.type = "ORTHO"
    cd.ortho_scale = 2.0
    co = bpy.data.objects.new("cam", cd)
    co.location = (0, -10, 0)
    co.rotation_euler = (math.radians(90), 0, 0)
    sc.collection.objects.link(co)
    sc.camera = co
    for o in list(sc.objects):
        if o.type == "LIGHT":
            o.location = (-4, -6, 6)
            o.rotation_euler = (Vector((0, 0, 0)) - o.location).to_track_quat("-Z", "Y").to_euler()
    sphere("balle", 0.97, balle_matiere())
    rendre(sc, "balle_effet")


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    hdr = args[0]
    quoi = set(args[1:])
    for nom, f in ICONES.items():
        if quoi and nom not in quoi:
            continue
        sc = scene(hdr)
        objs = f()
        bpy.context.view_layer.update()
        cadrer(sc, objs)
        rendre(sc, "icone_" + nom)
    if not quoi or "balle_effet" in quoi:
        balle_effet(hdr)


if __name__ == "__main__":
    main()
