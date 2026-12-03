"""Native Blender source QA for the walking and whip Actions; no writes to any blend.

blender -b --factory-startup --disable-autoexec --python-exit-code 7 --python <this file> --
  <v004 reference> <v005 model> <v005 animation or archived copy> <v006 animation> <report.json>
Optional --negative-peak removes the only reel-length curve from a temporary copy in memory.
Optional --negative-root inserts a forbidden root channel in memory.
"""
from pathlib import Path
import importlib.util
import json
import math
import sys

import bpy
import numpy as np

sys.dont_write_bytecode=True
args=sys.argv[sys.argv.index('--')+1:]
legacy, model, idle_src, master, report = map(Path,args[:5])
base_path=Path(__file__).with_name('verify_crt_lasher_skinning.py')
if '--static-qa' in args:
    base_path=Path(args[args.index('--static-qa')+1])
spec=importlib.util.spec_from_file_location('skin_qa',base_path)
qa=importlib.util.module_from_spec(spec); spec.loader.exec_module(qa)
check=qa.check
CABLES=qa.CABLES
SUPPORT=(0,2,3,4,5)
REEL='pose.bones["Cable_lash_02.R"].scale'
SIGNATURE='468035ff2c023b712527e02736e6b2013e2f484cfb6378ae697da57bf3866ad6'
IDLE_SHA='d17141654cc2c2824a0d530e84f347d36fd4f1447dd5e2df55e8f16a5db03578'
MODEL_SHA='6beb9dd92544792071af999ae3a50ade316043d0725657199e3279a5d4aeaa3d'


def geom_legacy(s,f):
    d=qa.set_frame(s,f)
    o=s.objects['线足_02_攻击鞭']
    v=qa.points(o,d)
    return v[-8:].mean(0)


def curves(a):
    return { (f.data_path,int(f.array_index)):{
        'points':tuple((tuple(k.co),tuple(k.handle_left),tuple(k.handle_right),k.interpolation,k.handle_left_type,k.handle_right_type,k.easing) for k in f.keyframe_points),
        'mods':tuple((m.type, getattr(m,'mode_before',None),getattr(m,'mode_after',None)) for m in f.modifiers),
        'extrapolation':f.extrapolation} for f in a.fcurves }


def pose(s,rig,rec,f):
    rd, v=qa.evaluate(s,rig,rec,f)
    m={b.name:np.asarray(b.matrix,dtype=float) for b in rd.pose.bones}
    return rd,v,m


def shdr(s):
    tree=s.objects['CRT_Lasher_Screen'].active_material.node_tree
    group=next(n.node_tree for n in tree.nodes if n.type=='GROUP')
    return tuple(float(x) for x in (
        tree.nodes['时钟'].outputs[0].default_value,
        tree.nodes['Idle interference phase'].outputs[0].default_value,
        group.nodes['Value'].outputs[0].default_value,
        group.nodes['Math'].inputs[0].default_value))


def read_idle(rec):
    check(qa.digest(idle_src)==IDLE_SHA,'immutable v005 idle baseline')
    s=qa.load(idle_src); rig=s.objects['CRT_Lasher_Rig']; a=rig.animation_data.action
    source_curves=curves(a)
    old={}
    for f in [1,1.5,13,24.25,31.75,32,33,34.25,35,47,60.75,61]:
        _, v, m=pose(s,rig,rec,f)
        old[f]=(v,m,shdr(s))
    return source_curves,old


def switch(rig,a):
    ad=rig.animation_data
    ad.use_nla=False
    ad.action=a
    ad.action_slot=a.slots[0]


def pose_diff(a,b):
    return max(qa.maxdist(a[n],b[n]) for n in a)


def render_tracks(s,rig,rec,clip,frames):
    inv={b.name:np.asarray(b.matrix_local.inverted(),dtype=float) for b in rig.data.bones}
    rest_root=np.asarray(rig.data.bones['Root'].matrix_local,dtype=float)
    refarea={n:qa.surface_metrics(rec[n]['verts'],rec[n]['triangles']) for n in CABLES}
    yaws=[]; body_pos=[]; tips=[]; soles=[]; tip_soles=[]; scales=[]; contacts=[]
    minimum={'floor_z':(10.,None,None),'area_ratio':(10.,None,None),'determinant':(10.,None,None),'ring_radius_ratio':(10.,None,None)}
    maximum={'area_ratio':(0.,None,None),'ring_radius_ratio':(0.,None,None)}
    extrema_by_cable={n:[99.,0.,99.,99.,0.] for n in CABLES}
    bad=[]; root=0.; skin_error=0.; rigid_scale_err=0.; socket_min=999; band_clear_min=10.; extent=[]
    held=[]
    for f in frames:
        rd,v,m=pose(s,rig,rec,f)
        root=max(root,float(np.max(np.abs(m['Root']-rest_root))),float(np.max(np.abs(np.asarray(rd.matrix_world)-np.eye(4)))))
        body_pos.append(m['Body'][:3,3].tolist()); yaws.append(math.degrees(math.atan2(m['Body'][1,2],m['Body'][0,2])))
        scale=[]
        trees=[]
        for pb in rd.pose.bones:
            sc=np.asarray(pb.scale,dtype=float)
            if pb.name=='Cable_lash_02.R' and clip=='attack':
                rigid_scale_err=max(rigid_scale_err,abs(sc[0]-1.),abs(sc[2]-1.)); scale.append(sc[1])
            else:
                rigid_scale_err=max(rigid_scale_err,float(np.max(np.abs(sc-1.))))
        scales.append(scale[0] if scale else 1.)
        soles.append([float(v[n][:,2].min()) for n in CABLES]); tip_soles.append([float(v[n][-48:,2].min()) for n in CABLES])
        tips.append([v[n][-8:].mean(0) for n in CABLES]); extent.append(float(-v[CABLES[1]][:,1].min()))
        for n,r in rec.items():
            transformed=[m[b]@inv[b] for b in r['bones']]
            predicted=sum((r['verts']@a[:3,:3].T+a[:3,3])*r['weights'][:,i,None] for i,a in enumerate(transformed))
            skin_error=max(skin_error,qa.maxdist(v[n],predicted))
            if n not in CABLES:
                continue
            trees.append(qa.tree(v[n],r['triangles']))
            a=qa.surface_metrics(v[n],r['triangles'])/refarea[n]
            t=sum(r['weights'][:,i,None,None]*x[None,:3,:3] for i,x in enumerate(transformed))
            det=np.linalg.det(t)
            ring=v[n].reshape(31,8,3); ring0=r['verts'].reshape(31,8,3)
            # Axis length can increase only on the reel; check the separate ring size metric.
            rad=np.linalg.norm(ring-ring.mean(1,keepdims=True),axis=-1).mean(1)
            rad0=np.linalg.norm(ring0-ring0.mean(1,keepdims=True),axis=-1).mean(1)
            bounds={'floor_z':v[n][:,2], 'area_ratio':a, 'determinant':det, 'ring_radius_ratio':rad/rad0}
            for k,x in bounds.items():
                low=float(x.min()); high=float(x.max())
                if low<minimum[k][0]: minimum[k]=(low,f,n,int(x.argmin()))
                if k in maximum and high>maximum[k][0]: maximum[k]=(high,f,n,int(x.argmax()))
            ex=extrema_by_cable[n]
            extrema_by_cable[n]=[min(ex[0],float(a.min())),max(ex[1],float(a.max())),min(ex[2],float(det.min())),min(ex[3],float((rad/rad0).min())),max(ex[4],float((rad/rad0).max()))]
        if round((f-frames[0])*4)%2==0: # half-frame BVH, quarter-frame all other pose checks
            fit=qa.socket_fit(v,rec,trees)
            socket_min=min(socket_min,min(min(p[:2]) for p in fit))
            mismatches=[i+1 for i,(a,b,c) in enumerate(fit) if a==0 or b==0 or c>0]
            pairs=[]
            for i in range(6):
                for j in range(i+1,6):
                    hit=trees[i].overlap(trees[j])
                    if hit: pairs.append((i+1,j+1,len(hit)))
            # Contact at the bottom collar is intentional; the distal visible cable must not pass through the CRT or rear lead.
            housing=qa.tree(v[qa.HARD[0]],rec[qa.HARD[0]]['triangles'])
            far=[]
            for i,n in enumerate(CABLES):
                idx=rec[n]['triangles']; outer=idx[idx.min(axis=1)>=8*6]
                hit=qa.tree(v[n],outer).overlap(housing)
                if hit: far.append((i+1,len(hit)))
            if mismatches or pairs or far:
                bad.append({'frame':f,'broken_sockets':mismatches,'cable_pairs':pairs,'distal_housing':far})
        held.append((v,m))
    data={'samples':len(frames),'root_matrix_delta':root,'native_skin_error_m':skin_error,'non_reel_scale_delta':float(rigid_scale_err),
          'height_m':[min(x[2] for x in body_pos),max(x[2] for x in body_pos)],'body_yaw_degrees':float(np.ptp(np.unwrap(np.radians(yaws)))*180./np.pi),
          'min':minimum, 'max':maximum, 'geom_by_cable':extrema_by_cable,
          'socket_min_pairs':socket_min,'contact_faults':bad[:14],'contact_fault_count':len(bad),
          'reel_scale_peak':float(max(scales))}
    return data, np.asarray(tips),np.asarray(soles),np.asarray(tip_soles),np.asarray(extent),held,np.asarray(scales)


def move_checks(s,rig,rec,a):
    switch(rig,a)
    frames=(np.linspace(65,89,97)).tolist()
    d,tips,soles,tip_sole,extent,v,sc=render_tracks(s,rig,rec,'move', frames)
    seam=pose_diff(v[0][0],v[-1][0]); repeat=0.
    for i,f in enumerate(frames):
        _,next_v,_=pose(s,rig,rec,f+24)
        repeat=max(repeat,pose_diff(v[i][0],next_v))
    _,after,_=pose(s,rig,rec,65.01); _,before,_=pose(s,rig,rec,88.99)
    seam_speed=max(qa.maxdist(after[n]-v[0][0][n], v[-1][0][n]-before[n]) for n in v[0][0])*2400.
    # Count actual low terminal geometry, not a cable somewhere near the ground.
    support=np.sum(tip_sole<=.020,axis=1)
    hmax=tip_sole.max(axis=0)
    stride=np.ptp(tips[:,:,1],axis=0)
    speed_y=np.diff(tips[:,:,1],axis=0)*96.
    backwards=np.sum(speed_y>0.045,axis=0).tolist()
    peak=[round(frames[int(i)],2) for i in tip_sole.argmax(0)]
    d.update(seam_m=seam,repeat_m=repeat,seam_speed_delta_m_s=seam_speed, minimum_ground_support=int(support.min()),
             peak_swing_tip_sole_m=hmax.tolist(), step_range_forward_m=stride.tolist(), backwards_support_samples=backwards,
             peak_swing_frames=peak, two_cycle_samples=194)
    return d


def attack_checks(s,rig,rec,a,idle,old_tips):
    switch(rig,a)
    frames=(np.linspace(93,113,81)).tolist()
    d,tips,soles,tip_sole,extent,v,sc=render_tracks(s,rig,rec,'attack',frames)
    radius=np.linalg.norm(tips[:,1,:2],axis=1)
    sector=np.degrees(np.arctan2(tips[:,1,0],-tips[:,1,1]))
    b=int(radius.argmax()); k=lambda f:int(round((f-93)*4))
    _,ba,_=pose(s,rig,rec,90); _,af,_=pose(s,rig,rec,117)
    ids=range(k(97),k(110)+1)
    spread=np.ptp(tips[list(ids)][:,SUPPORT,:2],axis=0)
    d.update(tip_peak_m=float(radius[b]),tip_peak_frame=frames[b],tip_peak_deg=float(sector[b]),peak_forward_vertex_m=float(extent.max()),
             reference_frame_105=dict(reach_m=float(radius[k(105)]),angle_deg=float(sector[k(105)]),xyz=tips[k(105),1].tolist(),
                 v004_reach=float(np.linalg.norm(old_tips[105][:2])),v004_angle_deg=float(math.degrees(math.atan2(old_tips[105][0],-old_tips[105][1])))),
             pose_keys_by_frame={f:{'x':float(tips[k(f),1,0]),'y':float(tips[k(f),1,1]),'z':float(tips[k(f),1,2]),'r':float(radius[k(f)]),'a':float(sector[k(f)]),'scale':float(sc[k(f)])} for f in (93,99,101,103,104,104.5,105,105.5,106,107,109,113)},
             active_sector_max_deg=float(np.abs(sector[(np.asarray(frames)>=104.25)&(radius>=1.25)]).max(initial=0)),
             retreat_2_frames_m=float(radius[k(105)]-radius[k(107)]), one_shot_hold_error_m=max(pose_diff(ba,v[0][0]),pose_diff(af,v[-1][0])),
             rest_in_out_error_m=max(pose_diff(idle,v[0][0]),pose_diff(idle,v[-1][0])),
             support_highest_sole_m=float(np.max(tip_sole[list(ids)][:,SUPPORT])),support_lateral_range_m=float(np.max(spread)),
             supporting_tips=[i+1 for i in SUPPORT],
             wind_raise_m=float(tips[k(103),1,2]-tips[k(93),1,2]))
    return d


def gate_common(d,clip):
    check(d['root_matrix_delta']<1e-7 and d['non_reel_scale_delta']<1e-6 and d['native_skin_error_m']<8e-6,(clip,'static Root, geometry driven only by skin'))
    check(d['min']['floor_z'][0]>=-2e-4,(clip,'cable floor penetration',d['min']['floor_z']))
    check(d['contact_fault_count']==0 and d['socket_min_pairs']>0,(clip,'source cables/socket/housing collision',d['contact_faults']))
    if clip=='move':
        check(d['min']['determinant'][0]>.73 and d['min']['area_ratio'][0]>.53 and d['max']['area_ratio'][0]<1.60,(clip,'minimum deformation quality'))
    else:
        # The right reel may extend in length, but do not accept segment collapse or pipe-like ringing.
        check(d['min']['determinant'][0]>.21 and d['min']['area_ratio'][0]>.32 and d['max']['area_ratio'][0]<3.25,(clip,'whip deformation quality'))
        for n in CABLES:
            b=d['geom_by_cable'][n]
            if n!=CABLES[1]: check(b[0]>.53 and b[1]<1.75 and b[2]>.70,(n,'support has bounded skin strain', b))


def main():
    expected=qa.read_source(legacy)
    old_scene=bpy.data.scenes['甩线怪 · CRT LASHER']
    old_tips={f:geom_legacy(old_scene,f) for f in (103,104,105,107)}
    s=qa.load(model); rig,m,rec=qa.verify_static(s,expected,'model')
    check(qa.digest(model)==MODEL_SHA,'immutable v005 model hash')
    idle_curves,idle_old=read_idle(rec)
    s=qa.load(master); rig,ms,new=qa.verify_static(s,expected,'animation')
    check((master.parent/s['model_master'].removeprefix('//')).resolve()==model.resolve(),'correct model relative reference')
    check(m['skeleton_signature']==ms['skeleton_signature']==SIGNATURE and all(np.array_equal(rec[n][k],new[n][k]) for n in rec for k in ('weights','verts','triangles')),'model and animation share identical rest skeleton and skin')
    if '--negative-root' in args:
        switch(rig,bpy.data.actions['move'])
        rig.pose.bones['Root'].keyframe_insert(data_path='location',frame=65)
    check(set(bpy.data.actions.keys())=={'idle','move','attack'}, 'three unique actions, no morph/legacy object actions')
    ad=rig.animation_data
    if not '--negative-root' in args:
        check(ad.action is None and ad.use_nla and len(ad.nla_tracks)==1,'canonical actions referenced once by NLA preview')
        check([(st.action.name,st.frame_start,st.frame_end) for st in ad.nla_tracks[0].strips]==[('idle',1.,61.),('move',65.,89.),('attack',93.,113.)], 'no remapped frame range in preview')
    check(s.render.fps==24 and s.render.fps_base==1. and (s.frame_start,s.frame_end)==(1,113) and s.use_preview_range and (s.frame_preview_start,s.frame_preview_end)==(65,88), '24 fps, default move preview does not duplicate seam')
    check(any(m.frame==105 for m in s.timeline_markers),'timeline records pose sample frame (not event)')
    port={}
    for name, a,b,loop in [('idle',1.,61.,True),('move',65.,89.,True),('attack',93.,113.,False)]:
        ac=bpy.data.actions[name]
        check(tuple(ac.frame_range)==(a,b) and ac.use_cyclic==loop and ac.use_fake_user and ac.asset_data is not None, (name,'editable action, range and loop policy'))
        port[name]=ac
        for fc in ac.fcurves:
            x=fc.data_path
            check((x=='["screen_atlas_slot"]' or x.startswith('pose.bones[')) and '"Root"' not in x, (name,'no object or Root channels',x))
            if x.endswith('.scale'):
                check(name=='attack' and x==REEL and fc.array_index==1,(name,'sole permitted longitudinal reel axis',x))
            check(any(mo.type=='CYCLES' for mo in fc.modifiers)==loop,(name,'loop F-curve modifier',x))
    check(port['attack'].get('pose_reference_frame')==105 and port['attack'].get('not_a_gameplay_event')==True,'no gameplay event authority')
    check(idle_curves==curves(port['idle']), 'v005 idle channels, values, handles and extrapolation identical')
    idle_delta=0.; shader_delta=0.
    for f,(ov,om,os) in idle_old.items():
        _,v,mats=pose(s,rig,rec,f)
        idle_delta=max(idle_delta,pose_diff(ov,v)); shader_delta=max(shader_delta,max(abs(a-b) for a,b in zip(os,shdr(s))))
    check(idle_delta<2e-6 and shader_delta<1e-6, ('v005 idle playback unchanged',idle_delta,shader_delta))
    samples=[65.,70.25,76.5,88.75,89.,93.,102.75,104.5,105.,107.,112.75,113.]
    nlas={f:pose(s,rig,rec,f)[1] for f in samples}
    sh1=shdr(s); qa.set_frame(s,65); sa=shdr(s); qa.set_frame(s,89); sb=shdr(s)
    check(abs((sb[0]-sa[0])/(2.*math.pi) - 5.)<1.e-5 and max(abs(a-b) for a,b in zip(sa[1:],sb[1:]))<2e-6,'screen also loops across move seam')
    for f in samples:
        switch(rig,port['move'] if f<=89. else port['attack'])
        p=pose(s,rig,rec,f)[1]
        check(pose_diff(nlas[f],p)<3e-6,('native NLA preview matches direct Action',f))
    if '--negative-peak' in args:
        a=port['attack']; fc=a.fcurves.find(REEL,index=1)
        a.fcurves.remove(fc)
        rig.pose.bones['Cable_lash_02.R'].scale=(1.,1.,1.)
    md=move_checks(s,rig,rec,port['move'])
    at=attack_checks(s,rig,rec,port['attack'],idle_old[1][0],old_tips)
    out={'blender':bpy.app.version_string,'model_signature':SIGNATURE,'idle_exact_fcurves':True,'idle_max_mesh_delta_m':idle_delta,
         'idle_shader_delta':shader_delta,'static':ms,'move':md,'attack':at,'files':{p.name:qa.digest(p) for p in (legacy,model,idle_src,master)}}
    print('WALK_METRICS',json.dumps(md));print('ATTACK_METRICS',json.dumps(at))
    r=at['reference_frame_105']
    check(1.88<r['reach_m']<=1.95 and 5.<r['angle_deg']<19. and abs(r['reach_m']-r['v004_reach'])<.045 and abs(r['angle_deg']-r['v004_angle_deg'])<5., ('frame_105_reach_and_heading',r))
    gate_common(md,'move'); gate_common(at,'attack')
    check(md['seam_m']<1e-6 and md['repeat_m']<5e-6 and md['seam_speed_delta_m_s']<.12,'movement loops poses and velocities smoothly')
    check(md['minimum_ground_support']>=3 and min(md['peak_swing_tip_sole_m'])>.070 and min(md['step_range_forward_m'])>.111 and min(md['backwards_support_samples'])>=43 and md['body_yaw_degrees']>10.,'six meaningful forward recovery swings and alternating support')
    check(at['active_sector_max_deg']<24. and at['tip_peak_m']<=1.951 and abs(at['tip_peak_frame']-105.)<=.25,'strike peak lives inside the visual design sector')
    check(at['wind_raise_m']>.40 and at['retreat_2_frames_m']>.49 and at['pose_keys_by_frame'][104]['r'] < 1.24 and at['pose_keys_by_frame'][106]['r']<1.69,'wind-up, two-frame release, immediate recovery')
    check(at['support_highest_sole_m']<.014 and at['support_lateral_range_m']<.006 and at['reel_scale_peak']<=2.25, 'five planted attack supports and bounded reel')
    check(at['one_shot_hold_error_m']<2e-6 and at['rest_in_out_error_m']<2e-6,'single-shot attack boundaries exactly match idle')
    out['assertions']=qa.qa.checks
    report.write_text(json.dumps(out,indent=2,ensure_ascii=True)+'\n',encoding='utf-8')
    print('CRT_LASHER_MOVE_ATTACK_QA_OK',out['assertions'])

if __name__=='__main__':
    main()
