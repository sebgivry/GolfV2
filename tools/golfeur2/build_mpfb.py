import bpy, sys, importlib, os
bpy.ops.preferences.addon_enable(module="bl_ext.user_default.mpfb")
P="bl_ext.user_default.mpfb.services."
HS=importlib.import_module(P+"humanservice").HumanService
U="/root/.config/blender/5.3/extensions/.user/user_default/mpfb/data/"
argv=sys.argv[sys.argv.index("--")+1:]
out=argv[0]
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
macro={"gender":1.0,"age":0.45,"muscle":0.62,"weight":0.5,"proportions":0.75,"height":0.55,
       "cupsize":0.5,"firmness":0.5,"race":{"asian":0.0,"caucasian":1.0,"african":0.0}}
bm=HS.create_human(macro_detail_dict=macro, scale=0.1)
HS.set_character_skin(U+"skins/young_caucasian_male/young_caucasian_male.mhmat", bm, skin_type="GAMEENGINE")
TS=importlib.import_module(P+"targetservice").TargetService
T=os.path.dirname(importlib.import_module("bl_ext.user_default.mpfb").__file__)+"/data/targets/"
# bras athlétiques : épaules, biceps et avant-bras plus marqués
for sd in "lr":
    for t,w in (("upperarm-muscle-incr",0.7),("upperarm-shoulder-muscle-incr",0.55),("lowerarm-muscle-incr",0.75),("upperarm-fat-decr",0.3)):
        TS.load_target(bm,T+f"arms/{sd}-{t}.target.gz",weight=w)
rig=HS.add_builtin_rig(bm,os.environ.get("GOLFEUR_RIG","game_engine"))
def add(p,t,mt="GAMEENGINE"):
    try:
        o=HS.add_mhclo_asset(U+p,bm,asset_type=t,subdiv_levels=0,material_type=mt)
        print("ADDED",p,o.name if o else None)
    except Exception as e:
        import traceback; traceback.print_exc()
add("eyes/high-poly/high-poly.mhclo","Eyes")
add("eyebrows/eyebrow001/eyebrow001.mhclo","Eyebrows")
add("eyelashes/eyelashes01/eyelashes01.mhclo","Eyelashes")
add("hair/short02/short02.mhclo","Hair")
add("clothes/male_casualsuit04/male_casualsuit04.mhclo","Clothes")
add("clothes/shoes01/shoes01.mhclo","Clothes")
print("RIG",rig and rig.name, rig and len(rig.data.bones))
for o in bpy.data.objects: print(o.name,o.type,o.parent and o.parent.name, len(o.data.polygons) if o.type=='MESH' else '', o.type=='MESH' and o.data.shape_keys and len(o.data.shape_keys.key_blocks))
bpy.ops.wm.save_as_mainfile(filepath=out)
