"""Reopen per-ID Blender packages and their independently saved production meshes.
Usage: blender -b --factory-startup --disable-autoexec --python export.py -- <v024> <new staging dir> <S2 scripts> <catalog>.
"""
import bpy, bmesh, json, sys, hashlib, struct, math
from pathlib import Path
from mathutils import Vector
sys.dont_write_bytecode=True
src,dst,forms,catalog=map(Path,sys.argv[sys.argv.index('--')+1:])
rows=json.loads(catalog.read_text('utf8'))['components']
dst.mkdir(parents=True,exist_ok=True)
sys.argv[sys.argv.index('--')+2]=str(dst/'unused.blend')
sys.path.insert(0,str(forms));import form as f
D=bpy.data
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def open_file(p):
    assert bpy.ops.wm.open_mainfile(filepath=str(p),load_ui=False,use_scripts=False)=={'FINISHED'}
    bpy.context.preferences.filepaths.save_version=0
    bpy.context.view_layer.update()
def save_at(p):
    p.parent.mkdir(exist_ok=True,parents=True)
    assert bpy.ops.wm.save_as_mainfile(filepath=str(p),compress=True,relative_remap=False,check_existing=False)=={'FINISHED'}
def augment(n):
    # Active S1 furniture has six further interfaces. Keep their heights and bearing points.
    g=f.Piece(n); B=g.block; A=g.round
    if n==43:
        f.feet(g,1.14,.325,.531,.039);B(0,0,.501,1.24,.416,.235,'rib')
        B(0,0,.736,1.263,.454,.029,'gold');B(0,0,.765,1.34,.4925,.085,'wood')
        for s in (-1,1):
            B(s*.304,-.218,.532,.57,.026,.168,'wood');B(s*.304,-.238,.608,.113,.015,.025,'gold')
        B(0,0,.134,1.186,.358,.046,'wood')
    if n==44:
        g.turn(0,0,0,[(0,.259),(.056,.259),(.084,.196),(.16,.11),(.436,.065),(.503,.154),(.55,.274)],['rib','gold','wood','wood','rib','gold'],10)
        g.turn(0,0,.55,[(0,.29),(.024,.31463),(.055,.31463),(.09463,.298)],['wood','gold','wood'],16)
    if n==45:
        f.feet(g,1.267,.29,.292,.044);B(0,0,.268,1.429,.386,.081,'rib');B(0,0,.349,1.48,.408,.031,'gold');A(0,0,.38,1.5,.45,.19,'tuft',.069,.049,steps=3,smooth=True)
    if n==46:
        B(0,0,.147,1.05,.65,.062,'gold');B(0,0,.209,1.005,.61,.054,'velvet')
        for s in (-1,1):
            for a in (-1,1):
                g.turn(s*.392,a*.248,.086,[(-.036,.086),(.036,.086)],'rubber',12,1,(90,0,0));B(s*.392,a*.213,.086,.092,.028,.075,'iron')
            g.rod((s*.462,0,.21),(s*.462,0,1.31),.037,'gold');g.rod((s*.462,0,1.31),(s*.266,0,1.57),.037,'gold');g.ball(s*.462,0,1.31,(.051,.051,.051),'gold')
        g.rod((-.28,0,1.57),(.28,0,1.57),.039);g.ball(0,0,1.608,(.064,.064,.06158),'gold')
        for z,w,k in [(.263,.82,'wood'),(.586,.706,'rib')]:
            A(0,0,z,w,.458,.323,k,.034,.015)
            for a in [-1,1]:B(w*a*.295,-.233,z+.014,.044,.019,.298,'gold')
    if n==47:
        B(0,0,0,5.48,1.218,.109,'rib');B(0,0,.109,5.273,1.04,1.017,'wood');B(0,0,1.126,5.45,1.17,.032,'gold');A(0,0,1.158,5.58029,1.3175,.10883,'stone',.142,.018)
        for s in (-1,1):
            for x in (-2,-1,0,1,2):
                B(x,s*.538,.196,.914,.059,.836,'rib');B(x,s*.578,.243,.827,.028,.742,'wood');B(x,s*.596,.906,.323,.019,.035,'gold')
            B(s*2.582,0,.109,.159,1.133,1.017,'rib')
    if n==48:B(0,0,0,3,1.5,.024,'cord',face={1:'rug'},uv={1:f.rect()})
    return g.create()
for row in rows[42:]:
    n=int(row['no']);f.SPEC[n]=row;me=augment(n);ob=D.objects.new(row['slug'],me);ob['part']='A';ob['no']=n;bpy.context.scene.collection.objects.link(ob);bpy.context.view_layer.update();save_at(dst/row['relative_source']);D.objects.remove(ob,do_unlink=True)

def specialize(o,n):
    # The authored interaction requires a real 1.16677 m planter (not a floating hitbox).
    # Keep the S2 rose silhouette; raise it on a porcelain and brass pedestal.
    if n not in (35,21,43):return
    f.tex=D.images['albedo.png'];f.mats.clear();g=f.Piece(n)
    if n==43:
        old=f.profile_leg
        def low_leg(piece,x,y,z,h,r):
            piece.turn(x,y,z,[(0,r*.9),(.08*h,r),(.79*h,1.34*r),(h,r)],['gold','rib','wood'],5)
        f.profile_leg=low_leg
        o.data=augment(n);f.profile_leg=old
        return
    if n==21:
        g.turn(0,0,0,[(0,.154),(.04,.158),(.08,.065),(.18,.029),(.404,.025),(.44,.076)],'gold',8)
        g.turn(0,0,.416,[(0,.197),(.018,.203),(.27,.105),(.289,.101)],['gold','amber','gold'],12,smooth=False)
        for j in range(4):
            c=math.cos(j*math.pi/2);s=math.sin(j*math.pi/2);g.rod((.201*c,.201*s,.434),(.102*c,.102*s,.695),.005,'gold',4)
        g.turn(0,0,.704,[(0,.073),(.011,.057)],'ivory',8);o.data=g.create();return
    g.turn(0,0,0,[(0,.178),(.039,.183),(.074,.142),(.163,.074),(.461,.063),(.548,.16),(.583,.167),(.61177,.145)],['gold','rib','gold','china','china','gold','gold'],10)
    g.turn(0,0,.61177,[(0,.114),(.038,.132),(.139,.149),(.191,.079),(.224,.076),(.24,.09)],['gold','plant','plant','gold','gold'],10)
    for i in range(8):
        angle=i*2.4;r=.153 if i else 0;x=r*math.cos(angle);y=r*math.sin(angle);z=.61177+.392+.038*math.sin(angle*3)+(.078 if not i else 0)
        g.rod((0,0,.81077),(x,y,z),.009,'plant',4)
        g.turn(x,y,z,[(-.076,.025),(-.012,.088),(.058,.072),(.085,.031)],'velvet',6)
    o.data=g.create()

def optimize(o,n):
    m=o.data; bm=bmesh.new();bm.from_mesh(m);bm.faces.ensure_lookup_table();coplanar=[]
    # Cull only planar faces whose entire outer cross-section is buried in another solid cuboid.
    vr=json.loads(m.get('part_ranges','[]')); boxes=[];part={}
    for i,(a,b) in enumerate(vr):
        for v in range(a,b):part[v]=i
        if b-a!=8:continue
        pts=[m.vertices[j].co for j in range(a,b)]
        lo=[min(v[k]for v in pts)for k in range(3)];hi=[max(v[k]for v in pts)for k in range(3)]
        if len(set(tuple(0 if abs(v[k]-lo[k])<1e-6 else (1 if abs(v[k]-hi[k])<1e-6 else 2) for k in range(3))for v in pts))==8 and all(all(min(abs(v[k]-hi[k]),abs(v[k]-lo[k]))<1e-6 for k in range(3)) for v in pts):boxes.append((i,lo,hi))
    kill=[]
    for face in bm.faces:
        vs=[v.co for v in face.verts];axis=max(range(3),key=lambda k:abs(face.normal[k]));s=face.normal[axis];a=part[face.verts[0].index];z=vs[0][axis]
        if abs(s)<.999999 or any(abs(v[axis]-z)>.000001 for v in vs):continue
        low=[min(v[k] for v in vs)for k in range(3)];high=[max(v[k] for v in vs)for k in range(3)]
        buried=any(i!=a and l[axis]<z+s*.000005<h[axis] and all(l[k]-.0000003<=low[k] and h[k]+.0000003>=high[k]for k in range(3))for i,l,h in boxes)
        # Shelf backs & undersides of thin gilding pressed into the wood are also internal.
        strip=n==16 and a>=9 and (a-9)%29>=2 and ((a-9)%29-2)%3!=0
        if buried or (strip and face.normal.y>-.99) or (n in [1,2,3,23,24,40,48] and s<-.999999 and axis==2 and z<.000001):kill.append(face)
    if kill:bmesh.ops.delete(bm,geom=kill,context='FACES')
    ng=[face for face in bm.faces if len(face.verts)>4]
    if ng:bmesh.ops.triangulate(bm,faces=ng,ngon_method='EAR_CLIP')
    if kill or ng:bm.to_mesh(m)
    bm.free();m.update();m.calc_loop_triangles();m.calc_tangents(uvmap='AtlasUV')
    assert all(math.isfinite(sum(l.tangent))and l.tangent.length>.98 for l in m.loops),o.name
    if 'part_ranges' in m:del m['part_ranges']
    return len(kill)
def objects():return sorted([o for o in bpy.context.scene.objects if o.type=='MESH'],key=lambda x:x.get('part','A'))
def inspect(obs):
    pts=[o.matrix_world@v.co for o in obs for v in o.data.vertices];low=[min(v[i] for v in pts)for i in range(3)];high=[max(v[i] for v in pts)for i in range(3)]
    return dict(tris=sum(len(o.data.loop_triangles)for o in obs),bounds=[[round(x,6)for x in a]for a in (low,high)],surfaces=sum(len(o.data.materials)for o in obs))
for row in rows:
    n=int(row['no']);k=row['slug'];source=(src if n<=42 else dst)/row['relative_source'];before=sha(source)
    if n<=42:assert before==row['source_sha256']
    open_file(source);a=inspect(objects());count=0
    for o in objects():
        specialize(o,n)
        if n==35:row['interface_restore']='functional tall vase; S2 body 0.555m raised on a 0.61177m turned plinth'
        count+=optimize(o,n);o.name='Part_'+o['part'];o.data.name='Visual_'+o['part']
        # Keep a single regular surface, distinguishing only emissive details.
        m=o.data;orig=[t.name.split('/')[-1].strip().split('.')[0] for t in m.materials];kinds=[s if s in ('Warm','Ember','Cold') else 'Base' for s in orig];order=list(dict.fromkeys(kinds));idx=[order.index(kinds[t.material_index])for t in m.polygons];old=list(m.materials);m.materials.clear()
        for key in order:m.materials.append(old[kinds.index(key)])
        m.polygons.foreach_set('material_index',idx);o['surface_roles']='|'.join(order)
    opt=dst/'optimized'/(k+'_optimized_v024.blend');save_at(opt);open_file(opt);obs=objects();b=inspect(obs)
    delta=max(abs(i-j) for u,v in zip(a['bounds'],b['bounds'])for i,j in zip(u,v))
    assert (delta<=.00001 or (n==21 and delta<.003) or (n==35 and abs(b['bounds'][1][2]-1.16677)<.001)) and b['tris']<=a['tris'],(k,a,b)
    roles={}
    for o in obs:
        roles[o.name]=o['surface_roles'].split('|');m=o.data;ids=[t.material_index for t in m.polygons];m.materials.clear()
        for key in roles[o.name]:
            mat=D.materials.get('Manor_'+key) or D.materials.new('Manor_'+key);m.materials.append(mat)
        m.polygons.foreach_set('material_index',ids)
    gp=dst/'glb'/(k+'.glb');gp.parent.mkdir(exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(gp),export_format='GLB',export_image_format='NONE',export_materials='EXPORT',export_yup=True,export_texcoords=True,export_normals=True,export_tangents=True,export_animations=False,export_skins=False,export_cameras=False,export_lights=False,export_extras=False,export_attributes=False,export_vertex_color='NONE',use_active_scene=True)
    raw=gp.read_bytes();g=json.loads(raw[20:20+struct.unpack_from('<I',raw,12)[0]]);assert not any(g.get(t)for t in ('images','textures','skins','animations','cameras'))
    ps=[p for mesh in g['meshes'] for p in mesh['primitives']];assert all({'POSITION','NORMAL','TANGENT','TEXCOORD_0'}<=set(q['attributes'])for q in ps)
    assert b['tris']==sum(g['accessors'][q['indices']]['count']//3 for q in ps) and before==sha(source)
    row.update(dict(before=a,after=b,faces_removed=count,source_sha256=before,optimized_sha256=sha(opt),glb_sha256=sha(gp),surface_roles=roles,version='v024',stage='S3_export'))
    print('EXPORTED',n,k,a['tris'],b['tris'],roles,flush=True)
(dst/'export.json').write_text(json.dumps(dict(components=rows),ensure_ascii=False,indent=2),'utf8')
