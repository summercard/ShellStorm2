"""Blender-only acceptance for the CRT Lasher model and idle source pair.

blender -b --factory-startup --disable-autoexec --python-exit-code 7 \
  --python scripts/blender/verify_crt_lasher_skinning.py -- <v004-original> <v005-model> <v005-animation> <report.json>
Add --negative-weight or --negative-object-track for an in-memory regression that must fail.
This v005 source gate never saves a blend and does not validate Godot integration.
"""
import hashlib
import json
from pathlib import Path
import sys

import bpy
import numpy as np
from mathutils.bvhtree import BVHTree
from mathutils import Matrix, Vector

BONES = [
    ['Cable_front_%02d.L' % i for i in range(1, 6)],
    ['Cable_lash_%02d.R' % i for i in range(1, 6)],
    ['Cable_side_%02d.R' % i for i in range(1, 6)],
    ['Cable_rear_%02d.R' % i for i in range(1, 6)],
    ['Cable_rear_%02d.L' % i for i in range(1, 6)],
    ['Cable_side_%02d.L' % i for i in range(1, 6)],
]
SOURCE_HASH = 'ef01ac08c7ed25821db33a37d333cbf6d378fdc863755366d4bb7c48831f034a'
CABLES = tuple(f'CRT_Lasher_Cable_{i:02d}' for i in range(1, 7))
HARD = ('CRT_Lasher_Housing', 'CRT_Lasher_Screen', 'CRT_Lasher_LED', 'CRT_Lasher_RearLead')
SOCKETS = 'CRT_Lasher_CableSockets'
SAMPLES = 241
SUPPORT = [0,2,4]


class QA:
    checks = 0

    def check(self, value, label):
        if not value:
            raise AssertionError(label)
        self.checks += 1


qa = QA()
check = qa.check


def load(path, scene=None):
    check(bpy.ops.wm.open_mainfile(filepath=str(path), load_ui=False)=={'FINISHED'},path.name)
    s = bpy.data.scenes[scene] if scene else bpy.context.scene
    bpy.context.window.scene = s
    bpy.context.window.view_layer = s.view_layers[0]
    s.frame_set(1)
    bpy.context.view_layer.update()
    return s


def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def mesh_points(mesh):
    x = np.empty(len(mesh.vertices)*3,dtype=np.float32)
    mesh.vertices.foreach_get('co',x)
    return x.reshape(-1,3).astype(np.float64)


def points(obj, deps):
    e = obj.evaluated_get(deps)
    t = np.asarray(e.matrix_world, dtype=np.float64)
    return mesh_points(e.data)@t[:3,:3].T+t[:3,3]


def uvs(mesh):
    out = {}
    for layer in mesh.uv_layers:
        xy = np.empty(len(layer.data)*2,dtype=np.float32)
        layer.data.foreach_get('uv',xy)
        out[layer.name] = {'uv':xy.reshape(-1,2),'render':layer.active_render}
    return out


def topology(mesh):
    return [(tuple(p.vertices), p.material_index, p.use_smooth) for p in mesh.polygons]


def snapshot(o, deps):
    return {'xyz':points(o,deps), 'uv':uvs(o.data), 'active':o.data.uv_layers.active.name,
            'materials':tuple(s.material.name for s in o.material_slots),'topology':topology(o.data)}


def skeleton(rig):
    b=[(x.name,x.parent.name if x.parent else None,[[round(v,7) for v in row] for row in x.matrix_local]) for x in rig.data.bones]
    return hashlib.sha256(json.dumps(b, separators=(',', ':'), ensure_ascii=True).encode()).hexdigest()


def maxdist(x,y):
    return float(np.linalg.norm(x-y,axis=-1).max())


def signed_uv(poly):
    return float(np.sum(poly[:,0]*np.roll(poly[:,1],-1)-poly[:,1]*np.roll(poly[:,0],-1)))


def set_frame(s, f):
    i=int(f); s.frame_set(i,subframe=float(f-i)); bpy.context.view_layer.update()
    return bpy.context.evaluated_depsgraph_get()


def is_identity(m):
    return np.max(np.abs(np.asarray(m)-np.eye(4)))<1e-7


def read_source(path):
    check(digest(path)==SOURCE_HASH,'v004 identical to the frozen legacy source')
    s=load(path,'甩线怪 · CRT LASHER')
    d=bpy.context.evaluated_depsgraph_get()
    names=('CRT_唯一机壳_黑灰','CRT_唯一弧屏_琥珀眼','CRT_状态灯','CRT_后壳短线')
    legs=sorted([o for o in s.objects if o.get('leg_index',-1)>=0], key=lambda o:o['leg_index'])
    obs=[s.objects[n] for n in names]+legs
    check(len(legs)==6 and len(obs)==10,'legacy one screen and six cables')
    check(sum(1 for o in s.objects if 'fragment_kind' in o)==39,'legacy 39-fragment source remains')
    check(not any(o.type=='ARMATURE' for o in s.objects) and all(o.data.shape_keys for o in legs),'legacy has no rig; cable shapes are morphs')
    return {n:snapshot(o,d) for n,o in zip(HARD+CABLES,obs)}


def verify_static(s, expected, role, inject=False):
    d=bpy.context.evaluated_depsgraph_get()
    rig=s.objects['CRT_Lasher_Rig']
    check(s.get('master_role')==role and s.get('asset_id')=='ENM-CRT-LASHER' and s.get('root_forward')=='-Y',f'{role}: metadata / axis')
    check(s.unit_settings.system=='METRIC' and s.unit_settings.scale_length==1. and (s.render.fps,s.render.fps_base)==(24,1.) and is_identity(rig.matrix_world),f'{role}: meters and unit transforms')
    check(len(bpy.data.scenes)==1 and not bpy.data.libraries, f'{role}: independent source')
    check({o.name for o in s.objects if o.type=='ARMATURE'}=={rig.name},f'{role} single rig')
    check(rig.get('skeleton_id')=='SKEL-CRT-LASHER-001' and skeleton(rig)==s['skeleton_signature'],f'{role}: skeleton signature')
    bones=rig.data.bones
    check(set(bones.keys())=={'Root','Body',*sum(BONES,[])},'32 exact bones')
    check(bones['Root'].parent is None and bones['Root'].head_local.length<1e-6 and not bones['Root'].use_deform and bones['Body'].parent==bones['Root'] and bones['Body'].use_deform,'Root / Body contracts')
    check(all(not p.constraints for p in rig.pose.bones), 'direct portable FK without constraints')
    check(all(len(o.users_collection)==1 for o in s.objects),f'{role}: collection ownership')
    check(not s.collection.children['90_展示_相机灯光与地面'].get('export',True),f'{role}: studio excluded from export')
    check(set(s.collection.children['01_模型_蒙皮'].objects.keys())==set(expected)|{SOCKETS},f'{role}: ten original skins and one grouped socket mesh')
    imgs=[i for i in bpy.data.images if i.source=='FILE']
    check(len(imgs)==2,'one palette and one atlas')
    for i in imgs:
        check(i.filepath.startswith('//') and Path(bpy.path.abspath(i.filepath)).is_file(),('relative texture dependency',i.name,i.filepath))
        check((tuple(i.size)==(512,512) and '色盘' in i.name) if not i.packed_file else (tuple(i.size)==(1920,1080) and 'amber' in i.name),('palette / amber atlas contract',i.name))
    metrics={'verts':0,'tris':0,'unweighted':0,'weight_sum_error':0.,'influences_max':0,'mixed_vertices':0,'color_uv_faces':0,'max_bind_delta_m':0.,'skeleton_signature':skeleton(rig)}
    records={}
    if inject:
        o=s.objects[CABLES[0]]
        for g in o.vertex_groups:
            g.remove([0])
    for n in (*expected,SOCKETS):
        old=expected.get(n)
        o=s.objects[n]
        me=o.data; me.calc_loop_triangles()
        m,t=(o.modifiers[0],o.data.loop_triangles) if o.modifiers else (None,())
        check(o.type=='MESH' and o.parent==rig and o.parent_type=='OBJECT' and is_identity(o.matrix_basis) and is_identity(o.matrix_parent_inverse), f'{n}: transform / parent')
        check(o.animation_data is None and me.shape_keys is None, f'{n}: neither object animation nor shape keys')
        check(len(o.modifiers)==1 and m.type=='ARMATURE' and m.object==rig and m.use_vertex_groups and not m.use_bone_envelopes and not m.use_deform_preserve_volume and m.show_viewport and m.show_render, f'{n}: single LBS skin modifier active')
        uv=uvs(me)
        if old:
            check(topology(me)==old['topology'] and tuple(x.material.name for x in o.material_slots)==old['materials'], f'{n}: same topology and materials')
            check(me.uv_layers.active.name==old['active'] and set(uv)==set(old['uv']) and all(np.array_equal(u['uv'],old['uv'][k]['uv']) and u['render']==old['uv'][k]['render'] for k,u in uv.items()),f'{n}: source UVs / active layer unchanged')
        else:
            check(n==SOCKETS and len(me.vertices)==6*32 and len(t)==6*60 and o['socket_count']==6 and set(uv)=={'PaletteUV'} and uv['PaletteUV']['render'] and me.uv_layers.active.name=='PaletteUV','six low-segment sockets / palette UV')
            check(all(x.material in s.objects[HARD[0]].data.materials.values() for x in o.material_slots),'socket materials reused from chassis')
        if n!='CRT_Lasher_Screen':
            pp=uv['PaletteUV']['uv']
            for p in me.polygons:
                a=pp[list(p.loop_indices)]; cells=np.floor(a*10); safe=(a*10)%1
                check(abs(signed_uv(a))>1e-7 and np.all(cells==cells[0]) and np.all((safe>.12)&(safe<.88)),(n,p.index,'PaletteUV area and cell'))
                metrics['color_uv_faces']+=1
            for slot in o.material_slots:
                tree=slot.material.node_tree
                images=[i for i in tree.nodes if i.type=='TEX_IMAGE' and i.image and '色盘' in i.image.name]
                check(len(images)==1 and images[0].interpolation=='Closest' and images[0].inputs['Vector'].is_linked and images[0].inputs['Vector'].links[0].from_node.uv_map=='PaletteUV',(n,slot.material.name,'sample PaletteUV with Closest'))
        if n in CABLES:
            j=CABLES.index(n); grp=BONES[j]
            check(o['cable_index']==j and bool(o['attack_cable'])==(j==1),'cable semantics / right-front whip')
            center=mesh_points(me).reshape(-1,8,3).mean(1)
            last=None
            for seq,b in enumerate([bones[g] for g in grp]):
                a, z = (0,5,12,19,25,30)[seq:seq+2]
                check(b.use_deform and b.parent== (last or bones['Body']) and b.use_connect==(seq>0) and b.length>0.04, f'{b.name}: connected hierarchy and length')
                check(np.linalg.norm(np.asarray(b.head_local)-center[a])<5e-6 and np.linalg.norm(np.asarray(b.tail_local)-center[z])<5e-6, f'{b.name}: centered within original cable rings')
                last=b
        else:
            grp=['Body']
        check(set(g.name for g in o.vertex_groups)==set(grp),(n,'exact deform group set'))
        w=np.zeros((len(me.vertices),len(grp)))
        for v in me.vertices:
            ws=v.groups
            check(1<=len(ws)<=2,(n,v.index,'unweighted vertex or >2 influences'))
            metrics['influences_max']=max(metrics['influences_max'],len(ws)); metrics['mixed_vertices']+=int(len(ws)>1)
            for weight in ws:
                k=grp.index(o.vertex_groups[weight.group].name)
                check(0.<weight.weight<=1.,(n,v.index,'weight out of range'))
                w[v.index,k]=weight.weight
        error=float(np.abs(w.sum(axis=1)-1.).max()); metrics['weight_sum_error']=max(error,metrics['weight_sum_error'])
        check(error<1e-6 and np.all(w.max(axis=0)>.5),(n,'normalized and all assigned bones contribute'))
        if n in CABLES:
            rings=w.reshape(-1,8,len(grp))
            check(np.all(rings==rings[:,:1,:]),(n,'uniform across each cable cross-section'))
            check(any(np.count_nonzero(x)==2 for x in rings[:,0]),(n,'not a rigid segmented prop'))
            indices = [np.flatnonzero(x) for x in rings[:,0]]
            check(all(len(g)==1 or len(g)==2 and g[1]-g[0]==1 for g in indices), (n,'only adjacent weights'))
        else:
            check(np.all(w==1.),(n,'rigid chassis weights'))
        base=mesh_points(me)
        if old:
            bind_error=maxdist(base,old['xyz']); metrics['max_bind_delta_m']=max(metrics['max_bind_delta_m'], bind_error)
            check(bind_error<2e-6, (n,'world-space bind shape vs v004',bind_error))
        if role=='model':
            check(maxdist(points(o,d),base)<2e-6,(n,'native rest skin equals base mesh'))
        metrics['verts']+=len(base); metrics['tris']+=len(t)
        records[n]={'verts':base,'weights':w,'bones':grp,'triangles':np.array([x.vertices[:] for x in t],dtype=np.int32)}
    check((metrics['verts'],metrics['tris'])==(4369,8112), '4177 / 7752 original geometry plus 192 / 360 socket geometry only')
    all_v=np.concatenate([r['verts'] for r in records.values()]); wh=(all_v.max(axis=0)-all_v.min(axis=0))
    metrics['bind_size_m']=wh.tolist(); metrics['bind_lowest_z_m']=float(all_v[:,2].min())
    check(np.allclose(wh,[1.8295,1.6843,1.9971],atol=0.00012),('authored nominal bounds incl. new sockets',wh.tolist()))
    metrics['socket_fit_at_bind_pairs']=socket_fit({n:r['verts'] for n,r in records.items()},records)
    check(all(a>0 and b>0 and c==0 for a,b,c in metrics['socket_fit_at_bind_pairs']),('housing/socket/wire surface fit at bind pose',metrics['socket_fit_at_bind_pairs']))
    return rig,metrics,records


def tree(verts, tris):
    return BVHTree.FromPolygons([Vector(x) for x in verts],tris.tolist(),all_triangles=True,epsilon=0.0)


def socket_fit(geom,rec,cable_trees=None):
    housing=tree(geom[HARD[0]],rec[HARD[0]]['triangles'])
    sockets=geom[SOCKETS]; idx=rec[SOCKETS]['triangles']
    cable_trees = cable_trees or [tree(geom[k],rec[k]['triangles']) for k in CABLES]
    pair_counts=[]
    for i in range(6):
        start=i*32; sl=idx[(idx[:,0]>=start)&(idx[:,0]<start+32)]-start
        seat=tree(sockets[start:start+32],sl)
        pair_counts.append((len(seat.overlap(housing)),len(seat.overlap(cable_trees[i])),
                            sum(len(seat.overlap(other)) for j,other in enumerate(cable_trees) if j!=i)))
    return pair_counts


def surface_metrics(ref, triangles):
    t=ref[triangles]; a=t[:,1]-t[:,0]; b=t[:,2]-t[:,0]
    area=np.linalg.norm(np.cross(a,b),axis=1)
    return area


def evaluate(s,rig,rec,frame):
    d=set_frame(s,frame)
    re=rig.evaluated_get(d)
    return re,{n:points(s.objects[n],d) for n in rec}


def verify_idle(s,rig,rec):
    a=rig.animation_data.action
    paths=[f.data_path for f in a.fcurves]
    check(len(bpy.data.actions)==1 and a.name=='idle' and a.use_cyclic and tuple(a.frame_range)==(1.,61.) and a.asset_data is not None,'one editable cyclic idle Action')
    check(len(paths)==128 and len(rig.animation_data.nla_tracks)==0 and len(rig.animation_data.drivers)==0,'one pose action, no secondary animation owner')
    check(all(p=='["screen_atlas_slot"]' or p.startswith('pose.bones[') for p in paths) and all('Root' not in p and not p.endswith('.scale') for p in paths),'no object, root or scale keyframes')
    check(s.use_preview_range and (s.frame_preview_start,s.frame_preview_end)==(1,60) and (s.frame_start,s.frame_end)==(1,61), 'explicit duplicated seam vs playback range')
    cycle_error=0.; blend_error=0.; root_drift=0.; rig_drift=0.; stretch=0.; local_area_min=1.; local_area_max=1.; min_det=1.; rigid_error=0.
    soles=[]; tips=[]; body=[]; blink=[]; bad_crossings=[]
    area_extreme={n:{'min':(1.,0.,[]),'max':(1.,0.,[])} for n in CABLES}
    socket_min=np.full((6,2),100000,dtype=int); socket_wrong=0
    reference=[]
    bones_inv={b.name:np.asarray(b.matrix_local.inverted(),dtype=np.float64) for b in rig.data.bones}
    root_m=np.asarray(rig.data.bones['Root'].matrix_local)
    ref_areas={n:surface_metrics(rec[n]['verts'],rec[n]['triangles']) for n in CABLES}
    for k in range(SAMPLES):
        f=1.+k*.25
        re, geom=evaluate(s,rig,rec,f)
        root_drift=max(root_drift,float(np.max(np.abs(np.asarray(re.pose.bones['Root'].matrix)-root_m))))
        rig_drift=max(rig_drift,float(np.max(np.abs(np.asarray(re.matrix_world)-np.eye(4)))))
        deform={p.name: np.asarray(p.matrix,dtype=np.float64) @ bones_inv[p.name] for p in re.pose.bones}
        for p in re.pose.bones:
            stretch=max(stretch,float(np.max(np.abs(np.asarray(p.matrix_basis.to_scale())-1.))))
        body.append((tuple(re.pose.bones['Body'].matrix.translation),tuple(re.pose.bones['Body'].matrix.to_quaternion())))
        blink.append(float(re['screen_atlas_slot']))
        floor=[]; end=[]; trees=[]
        for n,r in rec.items():
            v=geom[n]
            mats=[deform[b] for b in r['bones']]
            predicted=sum((r['verts']@m[:3,:3].T+m[:3,3])*r['weights'][:,i,None] for i,m in enumerate(mats))
            delta=maxdist(v,predicted)
            blend_error=max(blend_error,delta)
            if n not in CABLES:
                rigid_error=max(rigid_error,delta)
                continue
            floor.append(float(v[:,2].min())); end.append(v[-8:].mean(axis=0))
            wmat=sum(r['weights'][:,i,None,None]*m[None,:3,:3] for i,m in enumerate(mats))
            det=np.linalg.det(wmat)
            min_det=min(min_det,float(det.min()))
            area=surface_metrics(v,r['triangles'])/ref_areas[n]
            imin=int(area.argmin()); imax=int(area.argmax())
            if area[imin]<area_extreme[n]['min'][0]:
                area_extreme[n]['min']=(float(area[imin]),f,r['triangles'][imin].tolist())
            if area[imax]>area_extreme[n]['max'][0]:
                area_extreme[n]['max']=(float(area[imax]),f,r['triangles'][imax].tolist())
            local_area_min=min(local_area_min,float(area.min())); local_area_max=max(local_area_max,float(area.max()))
            # Independent BVH check for intersections between different moving cables.
            trees.append(tree(v,r['triangles']))
        fit=np.asarray(socket_fit(geom,rec,trees))
        socket_min=np.minimum(socket_min,fit[:,:2]); socket_wrong+=int(fit[:,2].sum())
        overlaps=[]
        for i in range(6):
            for j in range(i+1,6):
                cross=trees[i].overlap(trees[j])
                if cross:
                    overlaps.append((i+1,j+1,len(cross)))
        if overlaps:
            bad_crossings.append((f,overlaps))
        soles.append(floor); tips.append(end)
        reference.append(geom)
    for k,g in enumerate(reference):
        _, g1=evaluate(s,rig,rec,61.+k*.25)
        cycle_error=max(cycle_error,max(maxdist(g[n],g1[n]) for n in rec))
    seam=max(maxdist(reference[0][n],reference[-1][n]) for n in rec)
    # Use the true analytic derivative via small one-sided samples, not one whole frame.
    _, after=evaluate(s,rig,rec,1.01); _, before=evaluate(s,rig,rec,60.99)
    seam_speed=max(float(np.linalg.norm((after[n]-reference[0][n])-(reference[-1][n]-before[n]),axis=1).max())*2400. for n in rec)
    soles=np.array(soles); tips=np.array(tips); bodypos=np.array([x[0] for x in body]); bodyq=np.array([x[1] for x in body]);
    tip_motion=np.linalg.norm(tips-tips[:1],axis=2).max(0)
    contact_drift=np.linalg.norm(tips[:,:,:2]-tips[:1,:,:2],axis=2).max(0)
    bangle=np.degrees(2.*np.arccos(np.clip(np.abs(bodyq@bodyq[0]),0.,1.)))
    data={'samples':SAMPLES,'two_cycle_samples':SAMPLES*2,'min_det':min_det,'min_area_ratio':local_area_min,'max_area_ratio':local_area_max,
          'rigid_error_m':rigid_error,'skin_evaluation_max_error_m':blend_error,'root_matrix_drift':root_drift,'rig_object_drift':rig_drift,
          'scale_max_delta':stretch,'loop_seam_m':seam,'repeat_max_error_m':cycle_error,'seam_speed_delta_m_s':seam_speed,
          'lowest_cable_z_m':float(soles.min()),'sole_min_by_cable_m':soles.min(0).tolist(),'sole_max_by_cable_m':soles.max(0).tolist(),
          'support_tip_max_xy_drift_m':max(float(contact_drift[i]) for i in SUPPORT),'tip_movement_m':tip_motion.tolist(),
          'body_vertical_range_m':float(np.ptp(bodypos[:,2])),'body_max_tilt_deg':float(np.max(bangle)),
          'cross_cable_overlap_samples':len(bad_crossings),'cross_cable_overlap_first':bad_crossings[:2], 'area_by_cable':area_extreme,
          'socket_min_contact_pairs':socket_min.tolist(), 'socket_wrong_cable_pairs':socket_wrong,
          'blink_open_frames': [1,35,61], 'blink_closed_frames':[32,33,34]}
    print('IDLE_METRICS',json.dumps(data))
    check(root_drift<1e-7 and rig_drift<1e-7 and stretch<1e-5,'no root motion or bone scaling')
    check(blend_error<6e-6 and rigid_error<4e-6,'Blender evaluated LBS; metal does not deform')
    check(seam<1e-6 and cycle_error<3e-6 and seam_speed<.02,'pose/velocity continuous at seam and repeats')
    check(math_isfinite(data) and soles.min()>=-1.e-5 and soles[:,SUPPORT].max()<.008 and data['support_tip_max_xy_drift_m']<.002, 'no puncture, three stable support tips')
    check(not bad_crossings,'no intersection between different cable skins in sampled poses')
    check(socket_min.min()>0 and socket_wrong==0, ('six seats remain attached exclusively to their matching wires and shell',socket_min.tolist(),socket_wrong))
    check(min_det>.81 and local_area_min>.68 and local_area_max<1.45,'no inverted skin Jacobian or excessive area compression/expansion')
    check(all(tip_motion[i]>.019 for i in (1,3,5)) and .021<data['body_vertical_range_m']<.045 and 1.3<data['body_max_tilt_deg']<4.,'subtle, measurable movement')
    check(all(blink[4*(f-1)]==val for f,val in [(1,0.),(31,0.),(32,1.),(33,1.),(34,1.),(35,0.),(61,0.)]),'blink is isolated to three frames')
    mat=s.objects['CRT_Lasher_Screen'].active_material
    group=next(n.node_tree for n in mat.node_tree.nodes if n.type=='GROUP')
    effective=[]
    for f in [1,33,61,93,121]:
        dg=set_frame(s,f)
        # Locally attached shader driver is valid and the atlas socket receives the intended slot.
        assert all(fc.driver.is_valid for fc in group.animation_data.drivers)
        effective.append(float(group.nodes['Math'].inputs[0].default_value))
    check(np.allclose(effective,[0.,1./11.,0.,1./11.,0.],atol=2e-6), ('CRT shader seam and blink property linkage',effective))
    # Prove the skin itself moves the cable independently; no old morph or object transform can mask a detached FK joint.
    mod=s.objects[CABLES[1]].modifiers[0]; mod.show_viewport=False
    _, disabled=evaluate(s,rig,rec,31.)
    check(maxdist(disabled[CABLES[1]],rec[CABLES[1]]['verts'])<1e-7 and maxdist(disabled[CABLES[1]],reference[120][CABLES[1]])>.015, 'deformation disappears with Armature disabled (in-memory negative)')
    mod.show_viewport=True
    rig.animation_data.action=None
    for pb in rig.pose.bones:
        pb.matrix_basis=Matrix.Identity(4)
    j=rig.pose.bones[BONES[1][2]]
    j.rotation_quaternion=(0.984807753,0,0,0.173648178)  # 20 degrees about local Z
    _,ext=evaluate(s,rig,rec,1.)
    squeeze=surface_metrics(ext[CABLES[1]],rec[CABLES[1]]['triangles'])/ref_areas[CABLES[1]]
    other=max(maxdist(ext[n],rec[n]['verts']) for n in rec if n!=CABLES[1])
    bend=maxdist(ext[CABLES[1]],rec[CABLES[1]]['verts'])
    check(bend>.07 and bend<.28 and other<2e-6 and squeeze.min()>.50 and squeeze.max()<1.55, 'isolated 20 degree right-front cable bend, no cross-binding')
    data['single_joint_probe']={'rotation_deg':20,'cable_max_delta_m':bend,'other_max_delta_m':other,'area_ratio':[float(squeeze.min()),float(squeeze.max())]}
    return data


def math_isfinite(values):
    return all(np.isfinite(x) for x in values.values() if isinstance(x,float))


def main():
    opts=sys.argv[sys.argv.index('--')+1:]
    legacy,model,animation,report=(Path(p) for p in opts[:4])
    expected=read_source(legacy)
    s=load(model)
    rig, m, rec=verify_static(s,expected,'model','--negative-weight' in opts)
    check(rig.animation_data is None and not bpy.data.actions, 'model master has no action data')
    s=load(animation)
    check((animation.parent/s['model_master'].removeprefix('//')).resolve()==model.resolve(),'animation authoring link resolves to the verified model master')
    if '--negative-object-track' in opts:
        o=s.objects[HARD[0]]
        o.keyframe_insert(data_path='location',frame=1)
    rig, a, other=verify_static(s,expected,'animation')
    check(m['skeleton_signature']==a['skeleton_signature'] and all(np.array_equal(rec[n]['weights'],other[n]['weights']) for n in rec), 'identical static rigs and weights between the two files')
    idle=verify_idle(s,rig,other)
    out={'blender':bpy.app.version_string,'static_checks':m,'idle':idle,'checks':qa.checks,
         'files': [{"path":p.name,"sha256":digest(p),"bytes":p.stat().st_size} for p in (legacy,model,animation)]}
    report.write_text(json.dumps(out,indent=2)+'\n',encoding='utf-8')
    print('CRT_LASHER_SKIN_QA_OK',qa.checks, 'exit=0')


if __name__=='__main__':
    main()
