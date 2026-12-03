"""Read-only Blender QA. Order: old v004, rig v005, actions v006, actions v007,
FX source, report.json; then --static-qa /path/to/verify_crt_lasher_skinning.py, optionally
--measure for diagnostics or --negative-root / --negative-fragments in-memory only.
"""
from pathlib import Path
from collections import Counter
import importlib.util
import json
from itertools import combinations
import os
import sys
import bpy
import numpy as np

sys.dont_write_bytecode=True
args=sys.argv[sys.argv.index('--')+1:]
old,model,prior,current,fx_path,report=map(Path,args[:6])
if '--static-qa' in args:
    static=Path(args[args.index('--static-qa')+1])
else:
    static=Path(__file__).with_name('verify_crt_lasher_skinning.py')

def script(name,path):
    spec=importlib.util.spec_from_file_location(name,path)
    mod=importlib.util.module_from_spec(spec); spec.loader.exec_module(mod); return mod
qa=script('static_qa',static)
# Import the stable comparison helpers only: this read-only script supplies its own arguments.
prev=sys.argv[:]
sys.argv[sys.argv.index('--')+1:]=list(map(str,(old,model,prior,current,report)))+['--static-qa',str(static)]
act=script('act_qa',static.with_name('verify_crt_lasher_move_attack.py'))
sys.argv[:]=prev
check=qa.check
NEW={'hurt':(117,129), 'death':(133,169), 'crt_off':(177,189), 'crt_boot':(192,228), 'death_unpowered':(233,256)}

def remap_archived_images():
    # v006 retains its original relative paths byte-for-byte in project backup.
    # Resolve them in memory against its former parent (the current animation folder).
    archived_dir = prior.resolve().parent
    original_dir = current.resolve().parent
    if archived_dir == original_dir:
        return
    for im in bpy.data.images:
        if im.source != 'FILE' or not im.filepath.startswith('//'):
            continue
        path = (original_dir / im.filepath[2:]).resolve()
        check(path.is_file(), ('archived texture resolves from original path', im.name, str(path)))
        im.filepath = '//' + os.path.relpath(path, archived_dir).replace(os.sep, '/')
        if not im.packed_file:
            im.reload()


def world(s,rec,f):
    d=qa.set_frame(s,f)
    return {n:qa.points(s.objects[n],d) for n in rec}
def palette_strengths(s):
    out=[]
    for o in s.objects:
        if o.type!='MESH' or not o.get('mesh_role'):continue
        for m in o.data.materials:
            for n in m.node_tree.nodes:
                if n.type=='BSDF_PRINCIPLED':
                    v=n.inputs['Emission Strength']; color=n.inputs['Emission Color']
                elif n.type=='EMISSION':v=n.inputs['Strength']; color=n.inputs['Color']
                else:continue
                if (not v.is_linked and abs(float(v.default_value))<1e-7): continue
                if not color.is_linked and max(color.default_value[:3])<.00001:continue
                out.append((o.name,m.name,n.name,float(v.default_value),bool(v.is_linked)))
    return sorted(set(out))
def loss(s,rig,f):
    d=qa.set_frame(s,f)
    t=s.objects['CRT_Lasher_Screen'].active_material.node_tree
    return (float(rig.evaluated_get(d)['screen_atlas_slot']),float(t.nodes['Principled BSDF'].inputs['Emission Strength'].default_value))
def bbox(p):return p.min(axis=0),p.max(axis=0)
def val_m(x):return [float(q) for q in x]

def main():
    pre=qa.read_source(old)
    s=qa.load(old,'甩线怪 · CRT LASHER'); d=qa.set_frame(s,138.)
    old_names={o.name for o in s.objects if o.type=='MESH' and o.get('fragment_kind')}
    old_counts={o.name:(len(o.data.vertices),len(o.data.polygons),o.get('fragment_kind')) for o in s.objects if o.name in old_names}
    check(len(old_names)==39,'39 literal old precut meshes')
    s=qa.load(model); _,ms,rec=qa.verify_static(s,pre,'model')
    check(qa.digest(prior)=='3632fcfc9154f09685ceb907f61e0f15d0a3c6869a472934b9352b547dc0e38b', 'immutable v006 comparison source')
    s=qa.load(prior); remap_archived_images(); qa.verify_static(s,pre,'animation')
    prior_data={n:act.curves(a) for n,a in bpy.data.actions.items()}
    prior_samples={f:(world(s,rec,f),act.shdr(s)) for f in (1.,20.,33.,60.75,61.,65.,71.5,89.,93.,101.,105.,113.)}
    s=qa.load(current); rig,cs,crec=qa.verify_static(s,pre,'animation')
    check(ms['skeleton_signature']==cs['skeleton_signature'], 'frozen v005 rig signature')
    check(all(a.use_fake_user and a.asset_data is not None for a in bpy.data.actions),'editable actions retained as assets')
    check(set(bpy.data.actions.keys())==set(prior_data)|set(NEW),'all 8 independent pose actions')
    check(set(s.objects.keys())==set(rec)|{rig.name}|set(s.collection.children['90_展示_相机灯光与地面'].objects.keys()),'no visual FX in the actor source')
    for name,curves in prior_data.items():check(act.curves(bpy.data.actions[name])==curves,(name,'legacy keys, interpolation, modifiers identical'))
    old_sample_error=0.
    for f,(a,z) in prior_samples.items():
        b=world(s,rec,f); old_sample_error=max(old_sample_error,max(qa.maxdist(a[n],b[n]) for n in a))
        check(max(abs(x-y) for x,y in zip(act.shdr(s),z))<2e-6,('CRT scan preserved',f))
    check(old_sample_error<2.e-6,('prior world vertices unchanged',old_sample_error))
    if '--negative-root' in args:
        act.switch(rig,bpy.data.actions['hurt']); rig.pose.bones['Root'].location.x=.1
        rig.pose.bones['Root'].keyframe_insert('location',index=0,frame=119.)
    digs={}; poses={}; summary={}; errors=[]
    def insist(c,message):
        if '--measure' in args and not c:
            errors.append(message); return
        check(c,message)
    for n,(a,b) in NEW.items():
        ac=bpy.data.actions[n]
        check(list(ac.frame_range)==[a,b] and ac.use_cyclic==(n=='crt_off'),(n,'range/loop'))
        for f in ac.fcurves:
            check(f.data_path.startswith('pose.bones[') and '"Root"' not in f.data_path and not f.data_path.endswith('.scale') or f.data_path=='["screen_atlas_slot"]',(n,'no Root, object or shape channels',f.data_path))
        act.switch(rig,ac)
        frames=np.linspace(a,b,4*(b-a)+1).tolist()
        dt,_,soles,_,_,held,_=act.render_tracks(s,rig,crec,n,frames)
        yes=[(f,p) for f,(p,m) in zip(frames,held)]
        hm=[float(p[qa.HARD[0]][:,2].min()) for _,p in yes]
        all_min=min(float(np.concatenate(list(p.values()))[:,2].min()) for _,p in yes)
        dt.update(min_all_z_m=all_min, min_cabinet_z_m=min(hm), max_cabinet_z_m=max(hm), grounded_sole_min_count=int((soles<.035).sum(1).min()))
        print('ACTION_DIAGNOSTICS',n,json.dumps({k:dt[k] for k in ('min_all_z_m','min','max','socket_min_pairs','contact_fault_count','contact_faults','grounded_sole_min_count')},ensure_ascii=False),flush=True)
        insist(dt['root_matrix_delta']<1e-7 and dt['non_reel_scale_delta']<1e-6 and dt['native_skin_error_m']<1.e-6,(n,'native pose, rigid scale and root'))
        insist(all_min>=-.001,(n,'no ground penetration',all_min))
        insist(dt['min']['determinant'][0]>.38 and dt['min']['area_ratio'][0]>.26 and dt['max']['area_ratio'][0]<2.1,(n,'no cable folding or section collapse',dt['min'],dt['max']))
        # An apparent pass in a low frame can hide cross-cable clipping. Inspect it separately.
        insist(dt['contact_fault_count']==0 and dt['socket_min_pairs']>0,(n,'collars, cable overlap and housing collision',dt['contact_fault_count'],dt['contact_faults'][:4]))
        poses[n]={a:held[0][0],b:held[-1][0]}
        if n=='death':
            poses[n][138]=held[20][0]
            dif=act.pose_diff(poses[n][138],poses[n][169]); insist(dif<1.e-6,('death holds bone pose after external handoff',dif))
        ds=[(f,*loss(s,rig,f)) for f in sorted({*map(int,range(a,b+1)),a,b})]
        dt['screen_keys_seen']=list(dict.fromkeys((v[1],v[2]) for v in ds)); dt['screen_by_frame']=[list(q) for q in ds]
        if n in {'crt_off','death_unpowered'}:
            insist(all(q[1:]==(3.,0.) for q in ds),(n,'dark throughout'))
        if n=='death':insist(loss(s,rig,138.)==(3.,0.),('dark death handoff',loss(s,rig,138)))
        if n=='crt_boot':insist(ds[0][1:]==(3.,0.) and ds[-1][1]==0. and any(q[1]==2. for q in ds),(n,'power sequence off, local static, eye'))
        if n=='hurt':insist(ds[0][1]==ds[-1][1]==0. and any(q[1]==2. for q in ds),(n,'signal drops out only briefly'))
        summary[n]=dt
    for a,b,n in [(poses['crt_off'][177],poses['crt_off'][189],'off holds'),(poses['crt_off'][177],poses['crt_boot'][192],'off to boot'),(poses['crt_boot'][228],prior_samples[1.][0],'boot to idle'),(poses['hurt'][117],prior_samples[1.][0],'idle to hurt'),(poses['hurt'][129],prior_samples[1.][0],'hurt to idle'),(poses['death'][133],prior_samples[1.][0],'idle to death'),(poses['crt_off'][177],poses['death_unpowered'][233],'off to dark collapse')]:
        delta=act.pose_diff(a,b); insist(delta<2e-6,(n,'same evaluated edge pose',delta)); digs[n]=delta
    # A grounded, load-bearing low pose with intact cable collars; the cabinet
    # itself stays just above the six cables instead of intersecting them.
    insist(.0<=summary['crt_off']['min_cabinet_z_m']<.113 and summary['crt_off']['grounded_sole_min_count']==6 and
           summary['crt_boot']['max_cabinet_z_m']-summary['crt_boot']['min_cabinet_z_m']>.26,
           ('off/boot cabinet rise',summary['crt_off']['min_cabinet_z_m'],summary['crt_boot']['max_cabinet_z_m']))
    act.switch(rig,bpy.data.actions['crt_off']); qa.set_frame(s,177.)
    report_powers=palette_strengths(s)
    check(not report_powers,('all visible material emissions off',report_powers))
    print('OFF_POWER_PROBE',report_powers,flush=True)
    fx=qa.load(fx_path); check(len(bpy.data.scenes)==1 and not bpy.data.libraries,'standalone debris file')
    coll=fx.collection.children['02_破碎特效_四大两小']; root=coll.objects['VFX_CRT_Lasher_Break']
    parts=sorted((o for o in coll.objects if o.type=='MESH'),key=lambda o:o.name)
    if '--negative-fragments' in args:
        clone=parts[0].copy(); coll.objects.link(clone); parts.append(clone)
    check(len(parts)==6 and len(coll.objects)==7 and all(p.parent==root for p in parts),'six objects exactly; single centered root')
    check(Counter(p['size_class'] for p in parts)=={'large':4,'small':2},'exact four-large two-small split')
    check(qa.is_identity(root.matrix_world) and (fx.render.fps,fx.render.fps_base)==(24,1.) and (fx.frame_start,fx.frame_end)==(1,32),'FX zero-root, frames, timebase')
    check(all(not o.rigid_body and not o.modifiers and not o.data.shape_keys for o in parts),'deterministic visual-only rigid pieces')
    check(all({c.data_path for c in o.animation_data.action.fcurves}=={'location','rotation_quaternion'} for o in parts),'independent keyed trajectories')
    check(Counter(k for o in parts for k in o['legacy_parts'].split('|'))==Counter(old_names),'all 39 precut sources used exactly once')
    d=qa.set_frame(fx,1.); first={o.name:qa.points(o,d) for o in parts}; vox={}; labels={}
    for o in parts:
        o.data.calc_loop_triangles(); labels[o.name]=np.array([x.vertices[:] for x in o.data.loop_triangles],dtype=np.int32)
        span=float(np.linalg.norm(np.ptp(first[o.name],axis=0)))
        check(span>=1.0 if o['size_class']=='large' else span<.53,('clear large/small silhouette sizes',o.name,span))
        total=sum(old_counts[k][0] for k in o['legacy_parts'].split('|'))
        check(len(o.data.vertices)>=total,('legacy geometry or attached sockets are present',o.name))
        vox[o.name]={'size_class':o['size_class'],'triangles':len(labels[o.name]),'source_mesh_count':o['legacy_piece_count'],
                     'diagonal_m':span,'first_impact_scene_frame':float(o['impact_frame_local']),
                     'settled_scene_frame':float(o['settled_frame_local']),'min_z_m':10.,'apex_min_z_m':0.0,'end_z_m':None}
    link=next(i for i in bpy.data.images if i.source=='FILE'); check(link.filepath.startswith('//') and Path(bpy.path.abspath(link.filepath)).is_file(),'relocatable shared source palette')
    d=qa.set_frame(fx,32.); finish={o.name:qa.points(o,d) for o in parts}
    d=qa.set_frame(fx,31.); end_hold=max(qa.maxdist(finish[o.name],qa.points(o,d)) for o in parts)
    insist(end_hold<2.e-6,('settled visual stays still',end_hold))
    all_contacts=[]; bottoms={o.name:[] for o in parts}
    for f in np.linspace(1,32,125):
        d=qa.set_frame(fx,f); pp={o.name:qa.points(o,d) for o in parts}
        for n,p in pp.items():
            low=float(p[:,2].min()); bottoms[n].append((float(f),low)); vox[n]['min_z_m']=min(vox[n]['min_z_m'],low); vox[n]['apex_min_z_m']=max(vox[n]['apex_min_z_m'],low)
        if f>=9. and f*2==int(f*2):
            trees={n:qa.tree(p,labels[n]) for n,p in pp.items()}
            pairs=[(a,b,len(h)) for a,b in combinations(trees,2) if (h:=trees[a].overlap(trees[b]))]
            if pairs:all_contacts.append((float(f),pairs))
    for n,entry in vox.items():
        entry['end_z_m']=float(finish[n][:,2].min())
        entry['end_center_m']=val_m(finish[n].mean(axis=0))
        entry['travel_center_m']=float(np.linalg.norm((first[n].mean(0)-finish[n].mean(0))[:2]))
        t=entry['first_impact_scene_frame']; entry['impact_z_m']=dict(bottoms[n])[t]
        insist(entry['min_z_m']>=-.001 and .0<=entry['end_z_m']<.006 and 0.<=entry['impact_z_m']<.006,(n,'hits and rests on actual ground',entry))
        insist(entry['travel_center_m']>.5 and entry['apex_min_z_m']>.17,(n,'nontrivial toss and fall',entry))
    insist(not all_contacts,('no fragments intersect once separating',all_contacts[:6]))
    land=[p['first_impact_scene_frame'] for p in vox.values()]
    check(len(set(land))==6 and max(land[:4])-min(land[4:])>=8.,('staggered landings',land))
    body=poses['death'][138]
    m=np.concatenate(list(first.values())); hh=np.concatenate(list(body.values()))
    bb=np.max(np.abs(np.array(bbox(m))-np.array(bbox(hh))))
    insist(bb<.06,('first debris silhouette vs live model bounds',float(bb)))
    output=dict(files={p.name:qa.digest(p) for p in (old,model,prior,current,fx_path)},static=cs,
        prior_pose_delta_m=old_sample_error,state_edges_m=digs,actions=summary,off_still_emission_slots=report_powers,
        effect=dict(pieces=vox,handoff_aabb_max_error_m=float(bb),final_hold_error_m=end_hold,
                    post_separation_contact_count=len(all_contacts),post_separation_contacts=all_contacts[:8]),
        assertions=qa.qa.checks,diagnostic_errors=errors)
    report.write_text(json.dumps(output,indent=2,ensure_ascii=False),encoding='utf-8')
    print('CRT_LASHER_STATES_DEBRIS_QA',qa.qa.checks,'PROBLEMS',len(errors),'FX_CONTACTS',len(all_contacts),flush=True)

if __name__=='__main__':main()
