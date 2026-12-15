# Prépare le golfeur à partir d'un « Universal Base Character » de Quaternius (CC0) :
# os renommés comme le squelette de build_swing.py, cheveux, vêtements de golf ajustés au corps.
# python3 -I prep_ubc.py -- corps.gltf cheveux.gltf sortie.glb
import bpy, bmesh, sys, math
from mathutils import Vector

args = sys.argv[sys.argv.index('--') + 1:]
BODY, HAIR, OUT = args[0], args[1], args[2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=BODY)
A = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=HAIR)
for o in list(bpy.data.objects):
    if o.name.startswith('Icosphere'):
        bpy.data.objects.remove(o)
hair_objs = [o for o in bpy.data.objects if o not in before and o.type == 'MESH']
for o in [o for o in bpy.data.objects if o not in before and o.type == 'ARMATURE']:
    for h in hair_objs:
        mw = h.matrix_world.copy(); h.parent = A; h.matrix_world = mw
        for m in h.modifiers:
            if m.type == 'ARMATURE': m.object = A
    bpy.data.objects.remove(o)
if A.animation_data:
    A.animation_data.action = None
    for tr in list(A.animation_data.nla_tracks): A.animation_data.nla_tracks.remove(tr)
for pb in A.pose.bones: pb.matrix_basis.identity()

# ---- noms d'os
REN = {'root': 'Root', 'pelvis': 'Body', 'spine_01': 'Abdomen', 'spine_02': 'Torso', 'spine_03': 'Chest',
       'neck_01': 'Neck', 'Head': 'Head'}
for s, S in (('l', 'L'), ('r', 'R')):
    REN.update({f'clavicle_{s}': f'Shoulder.{S}', f'upperarm_{s}': f'UpperArm.{S}', f'lowerarm_{s}': f'LowerArm.{S}',
                f'hand_{s}': f'Wrist.{S}', f'thigh_{s}': f'UpperLeg.{S}', f'calf_{s}': f'LowerLeg.{S}',
                f'foot_{s}': f'Foot.{S}', f'ball_{s}': f'Toe.{S}', f'ball_leaf_{s}': f'ToeEnd.{S}'})
    for f, F in (('index', 'Index'), ('middle', 'Middle'), ('ring', 'Ring'), ('pinky', 'Pinky'), ('thumb', 'Thumb')):
        for k in (1, 2, 3):
            REN[f'{f}_0{k}_{s}'] = f'{F}{k}.{S}'
        REN[f'{f}_04_leaf_{s}'] = f'{F}4.{S}'
for b in A.data.bones:
    if b.name in REN: b.name = REN[b.name]
# un os « Hips » (parent du dos) distinct du bassin « Body » (parent des jambes), comme Quaternius
bpy.context.view_layer.objects.active = A
bpy.ops.object.mode_set(mode='EDIT')
eb = A.data.edit_bones
h = eb.new('Hips'); h.head = eb['Body'].head.copy(); h.tail = eb['Abdomen'].head.copy(); h.roll = eb['Body'].roll
if (h.tail - h.head).length < 0.02: h.tail = h.head + Vector((0, 0, 0.08))
h.parent = eb['Body']; eb['Abdomen'].parent = h; eb['Abdomen'].use_connect = False
bpy.ops.object.mode_set(mode='OBJECT')

body = [o for o in bpy.data.objects if o.type == 'MESH' and o.name.startswith('Regular') or o.name.startswith('Superhero')][0]
B = lambda n: A.data.bones[n]
z_neck = B('Neck').head_local.z
z_belt = B('Body').head_local.z + 0.05      # haut du pantalon
z_hem = z_belt - 0.02                        # bas du polo (par-dessus le pantalon)
z_ankle = B('Foot.L').head_local.z + 0.035
sh_x = B('UpperArm.L').head_local.x
sleeve_x = sh_x + (B('LowerArm.L').head_local.x - sh_x) * 0.45  # manches courtes

me = body.data
neck_c = B('Neck').head_local
vg = {g.index: g.name for g in body.vertex_groups}


def region(v):
    co = v.co
    x = abs(co.x)
    on_arm = x > sh_x - 0.02 and co.z > z_neck - 0.35
    if co.z < z_ankle + 0.025 and not on_arm:
        return 'shoes' if co.z < z_ankle + 0.025 else None
    if on_arm:
        return 'polo' if x < sleeve_x + 0.06 else None
    nr = math.hypot(co.x - neck_c.x, co.y - neck_c.y)
    if co.z > z_neck + 0.06:
        return None
    if co.z >= z_hem - 0.06:
        return 'polo'
    return 'pants'


vreg = [region(v) for v in me.vertices]
# un vêtement couvre une face si tous ses sommets y sont (le polo descend sur le pantalon)
faces = {'polo': [], 'pants': [], 'shoes': []}
for p in me.polygons:
    rs = [vreg[i] for i in p.vertices]
    for k in faces:
        if k == 'polo' and all(r == 'polo' for r in rs): faces[k].append(p.index)
        if k == 'pants' and all(me.vertices[i].co.z < z_hem + 0.1 for i in p.vertices) and all(r in ('pants', 'polo') or (r == 'shoes' and me.vertices[i].co.z > z_ankle - 0.01) for r, i in zip(rs, p.vertices)) and all(me.vertices[i].co.z < z_belt + 0.01 for i in p.vertices) \
                and all(abs(me.vertices[i].co.x) < sh_x - 0.02 for i in p.vertices): faces[k].append(p.index)
        if k == 'shoes' and all(r == 'shoes' for r in rs): faces[k].append(p.index)


def make_cloth(name, fidx, offset, smooth_it, mat_name, color):
    o = body.copy(); o.data = body.data.copy(); o.name = 'Golfeur_' + name
    bpy.context.collection.objects.link(o)
    bm = bmesh.new(); bm.from_mesh(o.data)
    keep = set(fidx)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in keep], context='FACES')
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)  # coutures d'UV : sinon le tissu se fend
    # tissu : on efface les muscles (lissage), puis on écarte le vêtement du corps
    for it in range(smooth_it):
        bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if not v.is_boundary], factor=0.6,
                              use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * offset
    bm.to_mesh(o.data); bm.free()
    o.data.materials.clear()
    m = bpy.data.materials.new(mat_name); m.use_nodes = True
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = color
    m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 0.8
    o.data.materials.append(m)
    for p in o.data.polygons: p.use_smooth = True; p.material_index = 0
    return o


polo = make_cloth('Polo', faces['polo'], 0.024, 6, 'Polo_Principal', (0.78, 0.12, 0.14, 1))
pants = make_cloth('Pantalon', faces['pants'], 0.014, 12, 'Pantalon_Principal', (0.12, 0.17, 0.28, 1))
shoes = make_cloth('Souliers', faces['shoes'], 0.012, 10, 'Souliers_Principal', (0.95, 0.95, 0.93, 1))

# ceinture : bande du haut du pantalon
bmat = bpy.data.materials.new('Ceinture_Accent'); bmat.use_nodes = True
bmat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.08, 0.06, 0.05, 1)
pants.data.materials.append(bmat)
# (le polo est porté par-dessus : la ceinture ne se voit pas, elle reste pour un polo rentré plus tard)

# col du polo : la bordure du cou monte et s'ouvre un peu
bm = bmesh.new(); bm.from_mesh(polo.data)
neck_edges = [e for e in bm.edges if e.is_boundary and all(v.co.z > z_neck - 0.1 and math.hypot(v.co.x - neck_c.x, v.co.y - neck_c.y) < 0.11 for v in e.verts)]
# bords nets : bas du polo et manches coupés droit (plans)
def cut(co, no):
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    r = bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=co, plane_no=no, clear_outer=True)
cut(Vector((0, 0, z_hem)), Vector((0, 0, -1)))
cut(Vector((sleeve_x, 0, 0)), Vector((1, 0, 0)))
cut(Vector((-sleeve_x, 0, 0)), Vector((-1, 0, 0)))
# encolure : autour du cou seulement, sous un plan incliné (plus bas devant); bord posé sur le plan
P0 = Vector((neck_c.x, neck_c.y, z_neck - 0.04)); NP = Vector((0, 0.45, 1)).normalized()
nrf = lambda co: math.hypot(co.x - neck_c.x, co.y - neck_c.y)
bm.faces.ensure_lookup_table()
bmesh.ops.delete(bm, geom=[f for f in bm.faces if (f.calc_center_median() - P0).dot(NP) > 0 and nrf(f.calc_center_median()) < 0.11], context='FACES')
for v in bm.verts:
    if v.is_boundary and nrf(v.co) < 0.13 and v.co.z > z_neck - 0.2:
        v.co.z = P0.z - NP.y * (v.co.y - P0.y) / NP.z
bm.edges.ensure_lookup_table()
neck_edges = [e for e in bm.edges if e.is_boundary and all(v.co.z > z_neck - 0.1 and math.hypot(v.co.x - neck_c.x, v.co.y - neck_c.y) < 0.11 for v in e.verts)]
ret = bmesh.ops.extrude_edge_only(bm, edges=neck_edges)
nv = [g for g in ret['geom'] if isinstance(g, bmesh.types.BMVert)]
for v in nv:
    out = Vector((v.co.x - neck_c.x, v.co.y - neck_c.y, 0)).normalized()
    v.co += Vector((0, 0, 0.024)) + out * 0.014
bm.to_mesh(polo.data); bm.free()
for p in polo.data.polygons: p.use_smooth = True

# bas du pantalon net
for v in pants.data.vertices:
    if v.co.z < z_ankle + 0.03: v.co.z = max(v.co.z, z_ankle - 0.005)
# semelle à plat
for v in shoes.data.vertices:
    if v.co.z < 0.02: v.co.z = 0.0

# le corps sous les vêtements disparaît (moins de triangles, rien ne traverse pendant l'élan)
NPL = Vector((0, 0.45, 1)).normalized()
def under_polo(p):
    return all(abs(me.vertices[i].co.x) < sleeve_x - 0.004 and me.vertices[i].co.z > z_hem + 0.004
               and ((me.vertices[i].co - Vector((neck_c.x, neck_c.y, z_neck - 0.04))).dot(NPL) < 0
                    or math.hypot(me.vertices[i].co.x - neck_c.x, me.vertices[i].co.y - neck_c.y) > 0.11) for i in p.vertices)
covered = {f for f in faces['polo'] if under_polo(me.polygons[f])} | set(faces['pants']) | set(faces['shoes'])
# on garde la peau du haut de la poitrine et du cou (visible dans l'encolure)
for p in me.polygons:
    c = p.center
    if (c - Vector((neck_c.x, neck_c.y, z_neck - 0.09))).dot(Vector((0, 0.45, 1)).normalized()) > 0 \
            and math.hypot(c.x - neck_c.x, c.y - neck_c.y) < 0.085:
        covered.discard(p.index)
bm = bmesh.new(); bm.from_mesh(body.data); bm.faces.ensure_lookup_table()
bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index in covered], context='FACES')
bm.to_mesh(body.data); bm.free()
body.name = 'Golfeur_Corps'
for h in hair_objs: h.name = 'Golfeur_Cheveux'
for o in bpy.data.objects:
    if o.type == 'MESH': print(o.name, len(o.data.polygons))
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_animations=False, export_skins=True,
                          export_yup=True, export_image_format='AUTO')
bpy.ops.wm.save_as_mainfile(filepath=OUT.replace('.glb', '.blend'))
