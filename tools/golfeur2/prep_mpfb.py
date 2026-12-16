# Prépare le golfeur MPFB (MakeHuman, CC0) pour build_swing.py :
# formes figées, aides et peau cachée retirées, os renommés comme Quaternius, export GLB.
# python3 -I prep_mpfb.py -- humain.blend sortie.glb
import bpy, sys
from mathutils import Vector
a = sys.argv[sys.argv.index('--') + 1:]
bpy.ops.wm.open_mainfile(filepath=a[0])
A = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
bones = {b.name for b in A.data.bones}
for o in [o for o in bpy.data.objects if o.type == 'MESH']:
    bpy.context.view_layer.objects.active = o
    for s in bpy.context.view_layer.objects: s.select_set(s == o)
    if o.data.shape_keys:
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    for m in list(o.modifiers):
        if m.type != 'ARMATURE':
            bpy.ops.object.modifier_apply(modifier=m.name)
    for g in list(o.vertex_groups):
        if g.name not in bones: o.vertex_groups.remove(g)
REN = {'pelvis': 'Body', 'spine_01': 'Abdomen', 'spine_02': 'Torso', 'spine_03': 'Chest', 'neck_01': 'Neck', 'head': 'Head'}
for s, S in (('l', 'L'), ('r', 'R')):
    REN.update({f'clavicle_{s}': f'Shoulder.{S}', f'upperarm_{s}': f'UpperArm.{S}', f'lowerarm_{s}': f'LowerArm.{S}',
                f'hand_{s}': f'Wrist.{S}', f'thigh_{s}': f'UpperLeg.{S}', f'calf_{s}': f'LowerLeg.{S}',
                f'foot_{s}': f'Foot.{S}', f'ball_{s}': f'Toe.{S}'})
    for f, F in (('index', 'Index'), ('middle', 'Middle'), ('ring', 'Ring'), ('pinky', 'Pinky'), ('thumb', 'Thumb')):
        for k in (1, 2, 3): REN[f'{f}_0{k}_{s}'] = f'{F}{k}.{S}'
for b in A.data.bones:
    if b.name in REN: b.name = REN[b.name]
bpy.context.view_layer.objects.active = A
bpy.ops.object.mode_set(mode='EDIT')
eb = A.data.edit_bones
h = eb.new('Hips'); h.head = eb['Body'].head.copy(); h.tail = eb['Abdomen'].head.copy(); h.roll = eb['Body'].roll
if (h.tail - h.head).length < 0.02: h.tail = h.head + Vector((0, 0, 0.08))
h.parent = eb['Body']; eb['Abdomen'].parent = h; eb['Abdomen'].use_connect = False
bpy.ops.object.mode_set(mode='OBJECT')
names = {'Human': 'Golfeur_Corps', 'Human.high-poly': 'Yeux', 'Human.eyebrow001': 'Sourcils',
         'Human.eyelashes01': 'Cils', 'Human.short02': 'Cheveux', 'Human.male_casualsuit04': 'Chandail',
         'Human.shoes01': 'Souliers'}
for o in bpy.data.objects:
    if o.name in names: o.name = names[o.name]
A.name = 'Golfeur'
for m in bpy.data.materials:
    if m.name.endswith(('eyebrow001', 'eyelashes01', 'short02')):
        m.blend_method = 'HASHED' if hasattr(m, 'blend_method') else None
# ---- vêtements de golf : chandail et pantalon unis (couleurs choisies dans le jeu), plis gardés (carte de relief)
import os
from PIL import Image, ImageOps, ImageEnhance
def plain(name, color, normal_img):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; bsdf = nt.nodes['Principled BSDF']
    bsdf.inputs['Base Color'].default_value = color; bsdf.inputs['Roughness'].default_value = 0.85
    if normal_img is not None:
        t = nt.nodes.new('ShaderNodeTexImage'); t.image = normal_img; t.image.colorspace_settings.name = 'Non-Color'
        nm = nt.nodes.new('ShaderNodeNormalMap'); nt.links.new(t.outputs[0], nm.inputs['Color']); nt.links.new(nm.outputs[0], bsdf.inputs['Normal'])
    return m
suit = bpy.data.objects['Chandail']
nimg = None
for n in suit.material_slots[0].material.node_tree.nodes:
    if n.type == 'TEX_IMAGE' and 'normal' in n.image.name: nimg = n.image
mp = plain('Polo', (0.75, 0.12, 0.12, 1), nimg); mt = plain('Pantalon', (0.06, 0.08, 0.16, 1), nimg)
suit.data.materials.clear(); suit.data.materials.append(mp); suit.data.materials.append(mt)
uv = suit.data.uv_layers.active.data
for p in suit.data.polygons:
    v = sum(uv[i].uv.y for i in p.loop_indices) / p.loop_total
    p.material_index = 0 if v > 0.5 else 1
# souliers de cuir blanc (le cuir brun d'origine pâli, sans marque)
sh = bpy.data.objects['Souliers'].material_slots[0].material
for n in sh.node_tree.nodes:
    if n.type == 'TEX_IMAGE':
        src = bpy.path.abspath(n.image.filepath)
        im = Image.open(src).convert('RGB'); g = ImageOps.grayscale(im)
        g = ImageOps.autocontrast(g, cutoff=2).point(lambda x: int(150 + x * 0.42))
        out = '/tmp/mp/souliers_blancs.png'; g.convert('RGB').save(out)
        n.image = bpy.data.images.load(out); break
for b in A.data.bones: print('BONE', b.name, tuple(round(x, 3) for x in b.head_local), b.parent and b.parent.name)
bpy.ops.export_scene.gltf(filepath=a[1], export_format='GLB', export_yup=True)
