import bpy, os, sys, json, math, hashlib, traceback
from pathlib import Path
from mathutils import Vector, Matrix, Euler

ROOT = Path(r'I:/工作项目/shellstrom2/ShellStorm2')
OUT = ROOT.parent / 'ShellStorm2-work/outputs/2026-12-01_crt_wake'
FPS = 24
OFF_END = 13
BOOT_END = 37

def arg_after(flag):
    a=sys.argv
    return a[a.index(flag)+1] if flag in a else None

def mat_simple(name, rgba, emission=0.0, metallic=0.0, rough=.45):
    m=bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes=True
    n=m.node_tree.nodes
    bs=next((x for x in n if x.type=='BSDF_PRINCIPLED'),None)
    if bs is None:
        n.clear(); out=n.new('ShaderNodeOutputMaterial'); bs=n.new('ShaderNodeBsdfPrincipled'); m.node_tree.links.new(bs.outputs['BSDF'],out.inputs['Surface'])
    bs.inputs['Base Color'].default_value=rgba
    bs.inputs['Roughness'].default_value=rough
    bs.inputs['Metallic'].default_value=metallic
    bs.inputs['Emission Color'].default_value=rgba
    bs.inputs['Emission Strength'].default_value=emission
    m.diffuse_color=rgba
    return m

def static_material(name):
    m=bpy.data.materials.get(name)
    if m: return m
    m=bpy.data.materials.new(name);m.use_nodes=True
    n=m.node_tree.nodes; l=m.node_tree.links; bs=next(x for x in n if x.type=='BSDF_PRINCIPLED')
    img=bpy.data.images.new(name+'_atlas',width=64,height=32,alpha=False)
    px=[]
    seed=137
    for y in range(32):
        for x in range(64):
            seed=(seed*1103515245+12345)&0x7fffffff
            v=0.045 + (seed%41)/1000.0
            if y in (3,4,12,13,22,23,29): v+=.065
            if (x+y*3)%19==0: v+=.08
            px.extend((v*.55,v*.82,v,1.0))
    img.pixels=px; img.pack()
    tex=n.new('ShaderNodeTexImage');tex.image=img;tex.interpolation='Closest'
    l.new(tex.outputs['Color'],bs.inputs['Base Color']);l.new(tex.outputs['Color'],bs.inputs['Emission Color'])
    bs.inputs['Emission Strength'].default_value=.8;bs.inputs['Roughness'].default_value=.35
    return m

def eye_material(src_obj, name, tint):
    srcmat=src_obj.data.materials[0] if src_obj.data.materials else None
    if srcmat:
        m=srcmat.copy();m.name=name; m.animation_data_clear()
        for n in m.node_tree.nodes:
            if n.type=='GROUP' and n.node_tree: n.node_tree.animation_data_clear()
        return m
    return mat_simple(name,tint,2.6,.05,.2)

def descendants(scene, root):
    out=[]
    for o in scene.objects:
        p=o
        while p and p != root: p=p.parent
        if p == root and o.type=='MESH': out.append(o)
    return out

def is_fragment_or_preview(o):
    n=o.name
    return any(x in n for x in ('碎片','预演','熄屏','火花','弧光','子弹','弹','爆火','爆炸'))

def is_screen(o):
    n=o.name
    return any(x in n for x in ('弧屏','换屏')) or 'screen_id' in o.keys()

def is_cable(o):
    n=o.name
    return any(x in n for x in ('线足','触手','线束','后壳接线','后壳短线'))

def baked_mesh(o, deps):
    eo=o.evaluated_get(deps)
    me=bpy.data.meshes.new_from_object(eo, depsgraph=deps, preserve_all_data_layers=True)
    return me

def fcurve(action,path,index,points):
    fc=action.fcurves.new(data_path=path,index=index)
    for f,v in points:
        k=fc.keyframe_points.insert(f,v,options={'FAST'})
        k.interpolation='LINEAR'
    fc.update(); return fc

def add_track(obj, clip, end, channels):
    if obj.animation_data is None: obj.animation_data_create()
    tr=obj.animation_data.nla_tracks.new();tr.name=clip
    act=bpy.data.actions.new(obj.name+'__'+clip)
    slot=act.slots.new(id_type='OBJECT', name=obj.name)
    st=tr.strips.new(clip,1,act);st.action_slot=slot;st.action_frame_start=1;st.action_frame_end=end;st.frame_start=1;st.frame_end=end;st.extrapolation='NOTHING'
    for path, vals in channels:
        if isinstance(vals[0][1],(tuple,list)):
            for i in range(len(vals[0][1])): fcurve(act,path,i,[(f,v[i]) for f,v in vals])
        else: fcurve(act,path,0,vals)
    return act

def key_scale(obj, clip, end, base, vals):
    return add_track(obj,clip,end,[('scale',[(f,(base[0]*v,base[1]*v,base[2]*v)) for f,v in vals])])

def key_rig(rig, clip, end, locs, rots=None):
    chans=[('location',locs)]
    if rots: chans.append(('rotation_euler',rots))
    return add_track(rig,clip,end,chans)

def make_dup(src, coll, rig, deps, name, material=None, offset=0.0):
    me=baked_mesh(src,deps)
    o=bpy.data.objects.new(name,me);coll.objects.link(o);o.animation_data_clear();o.parent=rig
    o.matrix_world=src.matrix_world.copy()
    if offset:
        o.matrix_world.translation += o.matrix_world.to_3x3() @ Vector((0,-offset,0))
    if material:
        o.data.materials.clear();o.data.materials.append(material)
    return o

def build_variant(scene, logical, export_path, variant_label):
    scene.frame_set(1);bpy.context.view_layer.update();deps=bpy.context.evaluated_depsgraph_get()
    root=next((o for o in scene.objects if o.name.startswith('ROOT_')),None)
    if root is None: raise RuntimeError('ROOT not found '+scene.name)
    src=[o for o in descendants(scene,root) if not is_fragment_or_preview(o)]
    if not src: raise RuntimeError('no source geometry '+scene.name)
    cname='WAKE_EXPORT_'+logical
    old=bpy.data.collections.get(cname)
    if old:
        for o in list(old.objects): bpy.data.objects.remove(o,do_unlink=True)
        for s in list(bpy.data.scenes):
            if old.name in s.collection.children: s.collection.children.unlink(old)
        bpy.data.collections.remove(old)
    coll=bpy.data.collections.new(cname);scene.collection.children.link(coll)
    bpy.context.window.scene=scene
    rig=bpy.data.objects.new('WAKE_RIG_'+logical,None);coll.objects.link(rig);rig.empty_display_type='PLAIN_AXES';rig.empty_display_size=.2
    rig['logical_id']=logical;rig['clip_fps']=FPS;rig['clips']='crt_off,crt_boot';rig['mechanism']='NLA object transforms plus baked screen overlay scales'
    base=[];screens=[];cables=[]
    for i,o in enumerate(src):
        d=make_dup(o,coll,rig,deps,'SRC_'+logical+'_'+str(i)+'_'+o.name)
        base.append(d)
        if is_screen(o): screens.append((d,o,i))
        if is_cable(o): cables.append(d)
    black=mat_simple('CRT_WAKE_BLACK',(0.0015,0.002,0.003,1),0.0,.18,.36)
    stat=static_material('CRT_WAKE_LOCAL_STATIC')
    tint=(1.0,.28,.035,1) if logical=='crt_lasher' else ((1.0,.82,.06,1) if logical=='crt_shooter' else ((.7,.75,.8,1) if logical=='crt_orb' else ((.95,.18,.12,1) if variant_label=='A' else ((.18,1.0,.35,1) if variant_label=='B' else (.18,.55,1.0,1)))))
    for d,o,i in screens:
        d.data.materials.clear();d.data.materials.append(black)
        eye=eye_material(o,'CRT_WAKE_EYE_'+logical+'_'+str(i),tint)
        e=make_dup(o,coll,rig,deps,'EYE_'+logical+'_'+str(i),eye,.0025)
        st=make_dup(o,coll,rig,deps,'STATIC_'+logical+'_'+str(i),stat,.0015)
        e['wake_role']='eyes';st['wake_role']='localized_static';d['wake_role']='black_off'
        screens[i-sum(1 for _,_,j in screens if j<i)] if False else None
        base_scale=e.scale.copy(); static_scale=st.scale.copy(); black_scale=d.scale.copy()
        # off is a static black hold; boot uses the same source screen geometry for static and eye layers.
        key_scale(d,'crt_off',OFF_END,black_scale,[(1,1),(OFF_END,1)])
        key_scale(st,'crt_off',OFF_END,static_scale,[(1,.0001),(OFF_END,.0001)])
        key_scale(e,'crt_off',OFF_END,base_scale,[(1,.0001),(OFF_END,.0001)])
        start=14+(len(screens)%3)
        # Use source index for deterministic staggering, not list order.
        start=14+(i%3)
        key_scale(d,'crt_boot',BOOT_END,black_scale,[(1,1),(3,1),(4,.0001),(BOOT_END,.0001)])
        key_scale(st,'crt_boot',BOOT_END,static_scale,[(1,.0001),(3,.0001),(4,1),(start,1),(start+1,.0001),(BOOT_END,.0001)])
        key_scale(e,'crt_boot',BOOT_END,base_scale,[(1,.0001),(max(1,start-1),.0001),(start,1),(BOOT_END,1)])
    # Off: single CRT rests on shell and tucks feet. Multi-screen piles remain aligned and only lower as a unit.
    lower=-.20 if logical in ('crt_lasher','crt_shooter') else -.15
    key_rig(rig,'crt_off',OFF_END,[(1,(0,0,lower)),(OFF_END,(0,0,lower))],[(1,(0,0,0)),(OFF_END,(0,0,0))])
    key_rig(rig,'crt_boot',BOOT_END,[(1,(0,0,lower)),(18,(0,0,lower)),(28,(0,0,-.045)),(BOOT_END,(0,0,0))],[(1,(0,0,0)),(18,(0,0,0)),(28,(0,0,0.012)),(BOOT_END,(0,0,0))])
    for c in cables:
        b=c.scale.copy();factor=.38 if logical in ('crt_lasher','crt_shooter') else .55
        key_scale(c,'crt_off',OFF_END,b,[(1,factor),(OFF_END,factor)])
        key_scale(c,'crt_boot',BOOT_END,b,[(1,factor),(18,factor),(28,.82),(BOOT_END,1.0)])
    scene['wake_clips_json']=json.dumps({'crt_off':{'frames':[1,OFF_END],'seconds':.5,'loop':True},'crt_boot':{'frames':[1,BOOT_END],'seconds':1.5,'loop':False}},ensure_ascii=False)
    scene['wake_export_logical_id']=logical;scene['wake_export_geometry']='baked evaluated frame-1 source mesh copies';scene['wake_export_variant']=variant_label
    for fr,label in ((1,'wake start'),(3,'static 0.10s'),(14,'eyes 0.55s'),(18,'lift 0.70s'),(37,'idle first pose 1.50s')):
        try: scene.timeline_markers.new(label,frame=fr)
        except: pass
    export_path.parent.mkdir(parents=True,exist_ok=True)
    for o in list(bpy.context.selected_objects): o.select_set(False)
    for o in coll.objects: o.select_set(True)
    bpy.context.view_layer.objects.active=rig
    bpy.ops.export_scene.gltf(filepath=str(export_path),export_format='GLB',use_selection=True,export_animations=True,export_animation_mode='ACTIONS',export_apply=True,export_materials='EXPORT',export_image_format='AUTO',export_keep_originals=False)
    return {'logical_id':logical,'variant':variant_label,'source_meshes':len(src),'screens':len(screens),'cables':len(cables),'glb':str(export_path),'scene':scene.name}

def main():
    target=arg_after('--target'); family=arg_after('--family')
    if not target or not family: raise RuntimeError('usage --target path --family family')
    target=Path(target); family=str(family)
    source=Path(bpy.data.filepath)
    result=[]
    if family=='interferer':
        variants=[('A','interferer_a'),('B','interferer_b'),('C','interferer_c')]
        for v,logical in variants:
            scene=next(s for s in bpy.data.scenes if s.name.startswith(v+' ·'))
            path=ROOT/f'assets/art/enemies/normal_enemy_3d/interferer/components/enm_{logical}_wake.glb'
            result.append(build_variant(scene,logical,path,v))
    else:
        scene=bpy.context.scene
        path=ROOT/f'assets/art/enemies/normal_enemy_3d/{family}/components/enm_{family}_wake.glb'
        result.append(build_variant(scene,family,path,''))
    bpy.ops.wm.save_as_mainfile(filepath=str(target),relative_remap=False,compress=True)
    report={'source':str(source),'target':str(target),'results':result,'clips':{'crt_off':{'frames':[1,13],'seconds':.5},'crt_boot':{'frames':[1,37],'seconds':1.5}},'mechanism':'NLA_TRACKS; all wake clips use exact track names crt_off and crt_boot; screen layers are baked source screen geometry with scale animation'}
    (OUT/(family+'_build.json')).write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
    print('WAKE_BUILD_OK',json.dumps(report,ensure_ascii=False))

try: main()
except Exception:
    traceback.print_exc();raise
