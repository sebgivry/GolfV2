import bpy,sys
args=sys.argv[sys.argv.index('--')+1:]
bpy.ops.wm.open_mainfile(filepath=args[0])
sc=bpy.context.scene
for o in list(bpy.data.objects):
    if o.type not in ('MESH','ARMATURE') or o.name.startswith('Icosphere'): bpy.data.objects.remove(o)
T=[o for o in bpy.data.objects if o.type=='ARMATURE'][0]
T.animation_data.action.use_fake_user=True
# textures allégées pour le téléphone
for img in bpy.data.images:
    if img.size[0] > 1024:
        img.scale(1024, 1024)
bpy.ops.export_scene.gltf(filepath=args[1],export_format='GLB',export_animations=True,export_animation_mode='ACTIONS',
    export_force_sampling=True,export_frame_range=False,export_optimize_animation_size=True,export_apply=False,
    export_skins=True,export_morph=False,export_yup=True,export_materials='EXPORT',export_image_format='AUTO')
