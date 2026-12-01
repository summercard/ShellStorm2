"""Editable mechanical reward chest. Execute main('build', staging) from Blender; export only from a reopened derivative."""
import bpy
import bmesh
import json
import math
from pathlib import Path
from mathutils import Vector, Quaternion, Matrix, Euler

FPS = 60
ASSET_VERSION = 'v004'
DURATION = {'land': .4, 'open': .97, 'mimic_transform': 1.4, 'mimic_idle': 1.8, 'mimic_walk': 1.0,
            'mimic_shoot_lr': 1.2, 'mimic_pounce': .55, 'mimic_swallow': .30,
            'mimic_chew': .8, 'mimic_spit': .52, 'mimic_recover': .36,
            'mimic_hit': .44, 'mimic_death': 1.25}
NAMES = dict(shell='Shell', armor='Armor', emitter='Emitter', steel='Steel',
             inner='Inner', teeth='Teeth', open='OpenGlow')
SKINS = {
    'normal': ('203659', '086DDE', '08DEFF'),
    'advanced': ('481C32', 'D8383A', 'FFB83D'),
    'rescue': ('A8B7C8', '697D95', 'DCF7FF'),
}
EVENTS = {'open': [(0.59,'old_burst')], 'mimic_shoot_lr': [(.25,'muzzle_l'),(.77,'muzzle_r')],
          'mimic_pounce': [(.42,'grab_window')], 'mimic_swallow': [(.12,'mouth_close')],
          'mimic_spit': [(.25,'release_window')]}


def linear_hex(hexstr):
    def c(v):
        v = v / 255
        return v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4
    return tuple(c(int(hexstr[i:i+2], 16)) for i in (0, 2, 4)) + (1,)


def make_mat(role, hexstr, metal=.14, rough=.31, coat=.20, emit=0.):
    name = 'SS2_Mimic_' + NAMES.get(role, role)
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.diffuse_color = linear_hex(hexstr)
    mat.use_nodes = True
    p = next(node for node in mat.node_tree.nodes if node.type == 'BSDF_PRINCIPLED')
    for key, value in {'Base Color': mat.diffuse_color, 'Metallic': metal, 'Roughness': rough,
                       'Coat Weight': coat, 'Coat Roughness': .25,
                       'Emission Color': mat.diffuse_color, 'Emission Strength': emit}.items():
        p.inputs[key].default_value = value
    return mat


def output_materials():
    return {m for ob in output() if ob.type=='MESH' for m in ob.data.materials if m}


def apply_skin(skin):
    for role, shade in zip(('shell','armor','emitter','open'), (*SKINS[skin], SKINS[skin][2])):
        mat = next(mat for mat in output_materials() if mat.name.split('.')[0] == 'SS2_Mimic_' + NAMES[role])
        mat.diffuse_color = linear_hex(shade)
        p = next(node for node in mat.node_tree.nodes if node.type == 'BSDF_PRINCIPLED')
        assert p is not None
        p.inputs['Base Color'].default_value = mat.diffuse_color
        p.inputs['Emission Color'].default_value = mat.diffuse_color


class Kit:
    def __init__(self, scene, group):
        self.scene, self.group = scene, group
        self.parts, self.closed, self.live = {}, {}, {}
        self.m = {
            'shell': make_mat('shell','203659', .21, .33, .27),
            'armor': make_mat('armor','086DDE', .22, .27, .45),
            'emitter': make_mat('emitter','08DEFF', .06, .29, .24, 2.0),
            'open': make_mat('open','08DEFF', .1, .3, .1, 1.9),
            'steel': make_mat('steel','556682', .53, .3, .18),
            'inner': make_mat('inner','121825', .01, .41, .08),
            'teeth': make_mat('teeth','F2E1C7', .08, .30, .25),
        }

    def adopt(self, ob, name, p, co):
        ob.name = name
        if self.group not in ob.users_collection:
            self.group.objects.link(ob)
        for coll in list(ob.users_collection):
            if coll != self.group:
                coll.objects.unlink(ob)
        ob.parent = p
        ob.location = co
        return ob

    def rig(self, name, p=None, co=(0,0,0), live=None, rot=(0,0,0), lr=None, sf=1., sl=1.):
        ob = bpy.data.objects.new(name, None)
        self.group.objects.link(ob)
        ob.parent = p
        ob.empty_display_type = 'PLAIN_AXES'
        ob.empty_display_size = .07
        self.parts[name] = ob
        self.closed[name] = (co, rot, (sf,)*3)
        self.live[name] = (live if live is not None else co, lr if lr is not None else rot, (sl,)*3)
        self.set(ob, self.closed[name])
        return ob

    @staticmethod
    def set(ob, t):
        ob.location, ob.rotation_euler, ob.scale = t[0], tuple(map(math.radians,t[1])), t[2]

    def mesh(self,name,vertices,faces,p,co,role,bevel=0.,segments=3):
        data = bpy.data.meshes.new(name)
        data.from_pydata(vertices,[],faces)
        data.update()
        bm=bmesh.new(); bm.from_mesh(data)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(data); bm.free()
        ob = bpy.data.objects.new(name,data)
        self.group.objects.link(ob)
        self.adopt(ob,name,p,co)
        data.materials.append(self.m[role])
        for face in data.polygons:
            face.use_smooth = True
        if bevel > 0:
            b = ob.modifiers.new('Production radii','BEVEL')
            b.width, b.segments, b.limit_method = bevel, segments, 'ANGLE'
            b.angle_limit = .20
            b.harden_normals = True
        return ob

    def box(self,name,d,co,role,p=None,b=.035,s=3):
        hx,hy,hz = [v/2 for v in d]
        v=[(-hx,-hy,-hz),(hx,-hy,-hz),(hx,hy,-hz),(-hx,hy,-hz),
           (-hx,-hy,hz),(hx,-hy,hz),(hx,hy,hz),(-hx,hy,hz)]
        return self.mesh(name,v,[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],p,co,role,b,s)

    def profile(self,name,w,section,p,co,role,b=.035,s=3):
        n=len(section)
        v=[(x,y,z) for x in (-w/2,w/2) for y,z in section]
        f=[tuple(reversed(range(n))),tuple(range(n,n*2))]
        f.extend((i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n))
        return self.mesh(name,v,f,p,co,role,b,s)

    def ring_box(self,name,stages,p,role,solid=False,b=.018,seg=3):
        # Rounded rectangle rings: x/y half spans, radius, and height.
        verts=[]
        for hx,hy,r,z in stages:
            for sx,sy,angle in ((1,1,0),(-1,1,90),(-1,-1,180),(1,-1,270)):
                for j in range(5):
                    t=math.radians(angle+j*22.5)
                    verts.append((sx*(hx-r)+r*math.cos(t),sy*(hy-r)+r*math.sin(t),z))
        n=20
        fs=[(k*n+i,k*n+(i+1)%n,(k+1)%len(stages)*n+(i+1)%n,(k+1)%len(stages)*n+i)
            for k in range(len(stages)-(1 if solid else 0)) for i in range(n)]
        if solid:
            fs += [tuple(reversed(range(n))),tuple(range(len(verts)-n,len(verts)))]
        return self.mesh(name,verts,fs,p,(0,0,0),role,b,seg)

    def tube(self,name,co,p,ro,ri,d,role,axis='Y',b=.008,segments=16):
        v=[]
        for radius,z in ((ro,-d/2),(ro,d/2),(ri,d/2),(ri,-d/2)):
            for i in range(segments):
                a=math.tau*i/segments
                x,y=radius*math.cos(a),radius*math.sin(a)
                v.append((x,-z,y) if axis=='Y' else (z,x,y) if axis=='X' else (x,y,z))
        n=segments
        f=[(k*n+i,k*n+(i+1)%n,((k+1)%4)*n+(i+1)%n,((k+1)%4)*n+i)
           for i in range(n) for k in range(4)]
        return self.mesh(name,v,f,p,co,role,b,2)

    def tooth(self,name,p,co,w,h,d,direction):
        # Rectangular bite face with a slight taper; its root is sunk into its own jaw cassette.
        embed=.027
        verts=[]
        for height, width, depth in ((-embed,w,d),(h,w*.90,d*.89)):
            verts.extend((x*width*.5,y*depth*.5,height*direction)
                         for x,y in ((-1,-1),(1,-1),(1,1),(-1,1)))
        return self.mesh(name,verts,[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),
            (2,3,7,6),(3,0,4,7)],p,co,'teeth',.017,3)

    def jaw_dentures(self, p, upper):
        tag='Upper' if upper else 'Lower'
        direction=-1 if upper else 1
        # Full-width jaw Cassette follows the same rigid part as every tooth. The rear tongue
        # overlaps the lid liner (upper) or the front bowl gasket (lower) in the deployed pose.
        self.box(tag+'_JawCassette',(1.149,.209,.065),(0,.009,-direction*.016),'inner',p,.024)
        self.box(tag+'_JawContact',(1.084,.182,.052),(0,.051,-direction*.041),'steel',p,.016)
        for i,x in enumerate((-.455,-.228,0,.228,.455)):
            edge=(abs(x)/.455)**1.7
            h=([.123,.145,.120,.145,.123] if upper else [.115,.136,.111,.136,.115])[i]
            self.tooth('%s_Tooth_%02d'%(tag,i),p,(x,.036*edge,0),.177 if upper else .169,h,.148,direction)

    def build(self):
        root=self.rig('ChestVisual')
        body=self.rig('BodyServo',root,live=(0,0,.385))
        self.ring_box('ChestBody_Bowl',[(.532,.475,.115,.035),(.589,.535,.11,.12),(.694,.651,.107,.50),
            (.708,.657,.107,.55),(.608,.557,.080,.55),(.469,.409,.098,.20)],body,'shell',True)
        self.ring_box('Thorax_Liner',[(.486,.427,.105,.19),(.596,.540,.09,.52),(.575,.518,.08,.52),
            (.457,.392,.08,.215)],body,'inner',False,.009)
        self.ring_box('Seam_Light',[(.695,.645,.104,.54),(.716,.662,.105,.563),(.716,.662,.105,.604),
            (.671,.616,.085,.608),(.671,.616,.085,.547)],body,'emitter',False,.012)
        self.ring_box('Mouth_LowerGasket',[(.664,.615,.09,.597),(.695,.642,.105,.628),(.602,.545,.08,.628),
            (.594,.532,.092,.589)],body,'inner',False,.009)
        self.box('Front_Recess',(.86,.068,.29),(0,-.57,.292),'inner',body,.026).rotation_euler.x=math.radians(-15)
        self.box('Front_Inset',(.826,.063,.254),(0,-.583,.292),'shell',body,.034).rotation_euler.x=math.radians(-15)
        self.box('Rear_ServiceInset',(.73,.047,.242),(0,.577,.31),'inner',body,.02).rotation_euler.x=math.radians(15)
        tray=self.rig('FalseFloor',body,(0,0,.549),live=(0,0,.29))
        self.box('Reward_Tray',(1.155,1.044,.035),(0,0,0),'inner',tray,.016)
        self.box('ChestGlow',(.88,.69,.014),(0,0,.02),'open',tray,.007)
        # Leave a readable mouth aperture after the snap-open peak, not a near-closed lid.
        lid=self.rig('LidPivot',body,(0,.652,.633),lr=(-44,0,0))
        # The face of the model is Blender -Y / game +Z.
        sec=[(-1.309,.01),(-1.309,.275),(-1.232,.407),(-1.105,.515),(-.975,.541),
             (-.29,.541),(-.145,.498),(-.047,.36),(.012,.154),(.012,.015),(-.07,-.02),(-1.225,-.02)]
        self.profile('Lid_DomedShell',1.371,sec,lid,(0,0,0),'shell',.073,4)
        self.box('Lid_Recess',(.734,.630,.045),(0,-.627,.523),'inner',lid,.022)
        self.box('Lid_Inset',(.688,.594,.031),(0,-.627,.537),'shell',lid,.014)
        self.box('Upper_MouthLiner',(1.16,1.13,.050),(0,-.650,-.025),'inner',lid,.026)
        for side,tag in ((1,'L'),(-1,'R')):
            guard=self.rig('Carapace_'+tag,lid,(side*.516,0,0),live=(side*.561,0,.021),lr=(0,side*-4,side*3))
            self.profile('Cap_Armor_'+tag,.418,[(y-.012,z+.006) for y,z in sec],guard,(0,0,0),'armor',.071,5)
            panel=self.box('Side_Lid_Recess_'+tag,(.033,.72,.24),(side*.680,-.635,.245),'inner',lid,.016)
            panel=self.box('Side_Lid_Panel_'+tag,(.028,.68,.205),(side*.701,-.635,.24),'shell',lid,.014)
            panel.rotation_euler.x=math.radians(8)
            self.tube('Hinge_'+tag,(side*.607,.589,.582),body,.099,.045,.120,'steel','X')
        lock=self.rig('LockLatch',lid,(0,-1.297,.015),live=(0,-1.292,.090),lr=(6,0,0))
        self.box('Lock_Clasp',(.285,.113,.267),(0,-.011,.118),'armor',lock,.048,4)
        self.box('Lock_Bezel',(.474,.102,.256),(0,-.046,-.010),'shell',lock,.047,4)
        self.box('Lock_BlackGasket',(.384,.041,.173),(0,-.092,-.010),'inner',lock,.021,3)
        self.box('Lock_Indicator',(.340,.026,.125),(0,-.119,-.010),'emitter',lock,.012,4)
        self.box('Lock_UnderCatch',(.259,.075,.121),(0,-.006,-.135),'armor',lock,.029,3)
        tu=self.rig('UpperTeeth',lid,(0,-.87,.084),live=(0,-1.196,-.047),rot=(84,0,0),lr=(0,0,0),sf=.83)
        tl=self.rig('LowerTeeth',body,(0,-.424,.428),live=(0,-.526,.633),rot=(-82,0,0),lr=(0,0,0),sf=.82)
        self.jaw_dentures(tu,upper=True)
        self.jaw_dentures(tl,upper=False)
        self.rig('MouthSocket',body,(0,-.50,.61),live=(0,-.71,.79))
        for side,tag in ((1,'L'),(-1,'R')):
            # Stocky hinged sides. Cannon and knee pieces occupy the central cavity in the disguise.
            foot=self.rig('Foot_'+tag,root,(side*.495,-.357,.063),live=(side*.495,-.157,.077),lr=(0,0,side*9))
            self.profile('Boot_Housing_'+tag,.359,[(-.251,-.062),(.178,-.062),(.198,.046),(.094,.225),(-.146,.202),(-.24,.108)],foot,(0,0,0),'shell',.037,4)
            self.profile('Boot_Toe_'+tag,.385,[(-.261,-.062),(-.059,-.062),(-.018,.128),(-.06,.17),(-.193,.151),(-.248,.065)],foot,(0,0,0),'armor',.026,4)
            self.box('Boot_Notch_'+tag,(.061,.015,.052),(0,-.256,-.017),'inner',foot,.006,2)
            self.box('RearPad_'+tag,(.252,.185,.177),(side*.495,.411,.131),'armor',body,.055,4)
            leg=self.rig('Leg_'+tag,body,(side*.402,.08,.22),live=(side*.424,.002,-.002),rot=(77,side*27,0),lr=(0,-side*14,0),sf=.72)
            self.box('Leg_Upper_'+tag,(.245,.295,.242),(0,.015,-.019),'shell',leg,.047,3)
            self.box('Leg_Slider_'+tag,(.172,.183,.217),(0,-.025,-.147),'steel',leg,.033,3)
            self.tube('Knee_Boss_'+tag,(side*.095,-.138,-.198),leg,.126,.030,.117,'inner','Y',.013)
            self.tube('Knee_Ring_'+tag,(side*.095,-.203,-.198),leg,.086,.013,.039,'armor','Y',.009)
            self.tube('Knee_Indicator_'+tag,(side*.095,-.227,-.198),leg,.060,.006,.015,'emitter','Y',.005)
            self.box('Knee_Slider_'+tag,(.157,.190,.093),(side*.082,-.016,-.237),'steel',leg,.025,3)
            shoulder=self.rig('Shoulder_'+tag,body,(side*.378,side*.132,.302),live=(side*1.032,-.017,.515),rot=(3,0,-side*88),lr=(0,0,side*7),sf=.63)
            # The gun pod remains outboard; only the articulating carriage meets the bowl.
            self.box('Rail_Carriage_'+tag,(.417,.157,.150),(-side*.191,.044,-.012),'steel',shoulder,.025,3)
            self.box('Rail_Seat_'+tag,(.126,.213,.194),(-side*.332,.032,-.011),'shell',shoulder,.027,3)
            self.tube('Rail_Pivot_'+tag,(-side*.260,-.048,-.010),shoulder,.085,.013,.046,'inner','Y',.005)
            self.tube('Rail_Diode_'+tag,(-side*.260,-.076,-.010),shoulder,.051,.017,.022,'emitter','Y',.004)
            self.box('Shoulder_Casing_'+tag,(.464,.539,.487),(0,-.102,0),'shell',shoulder,.081,4)
            self.box('Cannon_Collar_'+tag,(.432,.254,.420),(0,-.352,0),'armor',shoulder,.063,4)
            self.box('Cannon_SideInsert_'+tag,(.125,.051,.127),(side*.129,-.481,.06),'inner',shoulder,.016,3)
            self.box('Cannon_SideSignal_'+tag,(.081,.018,.073),(side*.129,-.511,.06),'emitter',shoulder,.012,3)
            recoil=self.rig('Recoil_'+tag,shoulder)
            self.tube('Cannon_Drive_'+tag,(0,-.524,-.011),recoil,.197,.113,.116,'inner','Y',.014,24)
            self.tube('Cannon_PulseRing_'+tag,(0,-.586,-.011),recoil,.172,.148,.025,'emitter','Y',.004,24)
            g=self.rig('BarrelRotor_'+tag,recoil,(0,-.575,-.011))
            for i,(x,z) in enumerate(((0,.087),(-.078,-.049),(.078,-.049))):
                self.tube('PulseBarrel_%s_%d'%(tag,i),(x,-.119,z),g,.079,.051,.238,'steel','Y',.008)
                self.tube('PulseMuzzle_%s_%d'%(tag,i),(x,-.237,z),g,.081,.048,.032,'steel','Y',.005)
                self.tube('PulseBore_%s_%d'%(tag,i),(x,-.103,z),g,.052,.009,.014,'inner','Y',.002)
            self.rig('Muzzle_'+tag,recoil,(0,-.84,-.011))
        return root

    def animation(self, clip, state, rows, end=None, absolute=False):
        # A full pose on each boundary makes clips composable independently of previous playback.
        end = round(1 + FPS * DURATION[clip], 5) if end is None else end
        for name,ob in self.parts.items():
            data=ob.animation_data_create()
            action=bpy.data.actions.new(clip+'__'+name)
            data.action=action
            base=state[name]
            keys=dict(rows.get(name,{}))
            if not keys:
                keys[1]=keys[end]=base if absolute else ()
            elif 1 not in keys or end not in keys:
                raise ValueError((clip,name,tuple(keys),end))
            for frame,delta in sorted(keys.items()):
                if absolute:
                    pose=delta
                else:
                    off, rot, scale=(list(delta)+[(),(),()])[:3]
                    pose=tuple(tuple(a+b for a,b in zip(values, offset or (0,0,0)))
                               for values,offset in zip(base,(off,rot,scale)))
                self.set(ob,pose)
                for prop in ('location','rotation_euler','scale'):
                    ob.keyframe_insert(data_path=prop,frame=frame,group=name)
            for curve in action.layers[0].strips[0].channelbag(data.action_slot).fcurves:
                for k in curve.keyframe_points:
                    k.interpolation='LINEAR' if clip in ('open','land') else 'BEZIER'
                    k.handle_left_type=k.handle_right_type='AUTO_CLAMPED'
            slot=data.action_slot
            data.action=None
            track=data.nla_tracks.new(); track.name=clip
            strip=track.strips.new(clip,1,action)
            strip.action_slot=slot
            strip.extrapolation='NOTHING'
            track.mute=True
        for name,ob in self.parts.items():
            self.set(ob,self.closed[name])

    def animate(self):
        def xyz(x=0,y=0,z=0): return (x,y,z)
        def d(x=0,y=0,z=0,rx=0,ry=0,rz=0): return (xyz(x,y,z),xyz(rx,ry,rz))
        C,M=self.closed,self.live
        D=()
        self.animation('land',C,{'ChestVisual':{1:(xyz(z=.24),(),(-.16,-.16,-.16)),
                       10:(xyz(z=.02),(),(.03,.03,-.04)),16:(xyz(),(),(.05,.05,-.04)),25:D}})
        # Production Tween is preserved in-engine. Sample its continuous curves for the DCC preview.
        def lerp(a,b,t): return a+(b-a)*t
        def sine(t): return .5-.5*math.cos(math.pi*t)
        def back(t): return 1+2.70158*(t-1)**3+1.70158*(t-1)**2
        def sample(t, knots):
            if t<=knots[0][0]: return knots[0][1]
            for (a,x,_),(b,y,f) in zip(knots,knots[1:]):
                if t<=b: return lerp(x,y,f((t-a)/(b-a)))
            return knots[-1][1]
        lin=lambda v:v
        out=lambda v:math.sin(v*math.pi/2)
        k=lambda t,a,b,c,e: sample(t,[(0,1,lin),(.47,1,lin),(.59,a,out),(.667,b,lin),(.835,c,lin),(.97,e,lin)])
        roll=[(0,0,lin),(.105,-3.8,sine),(.210,3.8,sine),(.315,-3.8,sine),(.42,3.8,sine),(.47,0,sine)]
        hinge=[(0,0,lin),(.47,0,lin),(.59,3,out),(.73,-122,back),(.898,-104,back)]
        hop=[(0,0,lin),(.59,0,lin),(.667,.055,lambda v:1-(1-v)**2),(.835,0,lambda v:v*v)]
        frames=sorted({1+i for i in range(59)} | {59.2,1+.59*FPS,1+.73*FPS,1+.898*FPS,1+.667*FPS,1+.835*FPS})
        self.animation('open',C,{
            'ChestVisual':{f:(xyz(z=sample((f-1)/FPS,hop)),(0,sample((f-1)/FPS,roll),0),
                              (k((f-1)/FPS,1.035,1.02,1,1),k((f-1)/FPS,1.035,1.02,1,1),k((f-1)/FPS,.94,.975,1,1))) for f in frames},
            'LidPivot':{f:(C['LidPivot'][0],(sample((f-1)/FPS,hinge),0,0),(1,1,1)) for f in frames},
        },absolute=True)
        def mix(name,t,co=(0,0,0),rot=(0,0,0)):
            return tuple(tuple(lerp(a,b,t)+c for a,b,c in zip(x,y,e)) for x,y,e in zip(C[name],M[name],(co,rot,(0,0,0))))
        trans={name:{1:C[name],85:M[name]} for name in self.parts}
        def key(name,f,w,co=(0,0,0),rot=(0,0,0)):
            trans[name][f]=mix(name,w,co,rot)
        # 60 fps: arms finish at frame 32; the body stands 33–60; jaw snaps 66–72.
        for f,w,co,rot in [(7,0,(0,0,0),(0,-2.2,1)),(13,0,(0,0,0),(0,1.8,-1)),(24,0,(0,0,0),(0,0,0)),
                           (51,1,(0,0,.036),(-3,-1,0)),(60,1,(0,0,0),(1,1,0)),
                           (66,1,(0,0,0),(2,0,0)),(71,1,(0,0,.021),(-6,-2,0)),(79,1,(0,0,0),(1,0,0))]:
            key('ChestVisual',f,w,co,rot)
        for name,seq in {
            'LockLatch':[(30,0),(58,.18),(65,.3),(70,1.14),(77,.97)],
            'BodyServo':[(33,0),(43,.23),(53,1.06),(60,1),(66,1),(71,1.07),(79,1)],
            'LidPivot':[(64,0),(66,-.04),(72,1.55),(75,1.40),(81,1.04)],
            'UpperTeeth':[(65,0),(68,.45),(72,1.05),(79,1)],'LowerTeeth':[(65,0),(69,.65),(73,1.08),(79,1)],
            'MouthSocket':[(64,0),(72,1)],'FalseFloor':[(65,0),(70,.8),(74,1.07),(81,1)],
        }.items():
            for f,w in seq:key(name,f,w)
        for side,tag,i in ((1,'L',0),(-1,'R',3)):
            for f,w in [(8,0),(18,.95),(26,1.14),(37,1)]: key('Carapace_'+tag,f+i,w)
            for f,w,co,rot in [(9,0,(0,0,0),(0,0,0)),(16,.36,(0,.028,.052),(0,0,side*5)),
                                (23,.84,(0,0,.060),(4,0,side*5)),(29,1.09,(0,-.025,.020),(-5,0,-side*6)),
                                (34,1,(0,0,0),(2,0,side*2)),(42,1,(0,0,0),(0,0,0))]:key('Shoulder_'+tag,f+i,w,co,rot)
            for f,w in [(34,0),(41,.36),(52,1.12),(58,.98),(63,1)]:key('Leg_'+tag,f+i,w)
            for f,w,co,rot in [(34,0,(0,0,0),(0,0,0)),(43,.45,(side*.035,.04,.085),(-15,0,0)),
                                (52,1,(side*.034,0,.05),(7,0,0)),(57,1,(0,0,0),(-2,0,0)),
                                (63,1,(0,0,0),(0,0,0))]:key('Foot_'+tag,f+i,w,co,rot)
            for f,r in [(16,0),(27,46),(34,-8),(42,0)]:key('BarrelRotor_'+tag,f+i,1,rot=(0,r,0))
        self.animation('mimic_transform',C,trans,absolute=True)
        # Flat shelves give each mechanical impact a distinct stop before the next motion.
        self.retime_transform()
        self.animation('mimic_idle',M,{'BodyServo':{1:D,28:d(z=.023),55:D,82:d(z=.018),109:D},
            'LidPivot':{1:D,33:d(rx=-3),63:d(rx=2),109:D},
            'Shoulder_L':{1:D,38:d(rz=-3),76:d(rz=2),109:D},'Shoulder_R':{1:D,30:d(rz=2),74:d(rz=-3),109:D}})
        # 60 fps in-place gait: opposing swing and planted return, with a rigid knee follow-through.
        # Runtime advances one full cycle per 1.24 m of actual horizontal travel.
        walk={
            'BodyServo':{1:d(x=.023,z=.012,ry=3),8:d(z=-.020),16:d(x=-.027,z=.042,ry=-4),
                         23:d(x=-.046,z=.020,ry=-4),31:d(x=-.023,z=.012,ry=-3),38:d(z=-.020),
                         46:d(x=.027,z=.042,ry=4),53:d(x=.046,z=.020,ry=4),61:d(x=.023,z=.012,ry=3)},
            'LidPivot':{1:D,16:d(rx=-3),31:D,46:d(rx=-3),61:D},
        }
        foot=[d(y=-.31),d(y=-.165),d(y=0),d(y=.165),d(y=.31),d(y=.19,z=.065,rx=-17),
              d(y=0,z=.17,rx=-5),d(y=-.21,z=.095,rx=11)]
        knee=[d(rx=25),d(rx=14),D,d(rx=-13),d(rx=-22),d(rx=-22,z=.086),d(rx=7,z=.095),d(rx=26,z=.048)]
        for side,tag,shift in ((1,'L',0),(-1,'R',4)):
            for prefix,poses in [('Foot_',foot),('Leg_',knee)]:
                walk[prefix+tag]={1+7.5*i:poses[(i+shift)%8] for i in range(9)}
            walk['Shoulder_'+tag]={1:d(rx=side*9),16:d(rz=side*3),31:d(rx=-side*9),46:d(rz=-side*2),61:d(rx=side*9)}
        self.animation('mimic_walk',M,walk)
        shot={'BodyServo':{1:D,12:d(ry=4,rz=10),16:d(y=.067,ry=-7,rz=-9),23:d(ry=4,rz=3),
            37:d(ry=-2,rz=-7),47:d(y=.073,ry=8,rz=9),54:d(ry=-4,rz=-3),65:d(ry=1),73:D},
            'LidPivot':{1:D,16:d(rx=-12),22:d(rx=6),34:D,47:d(rx=-13),54:d(rx=5),66:d(rx=-2),73:D}}
        for side,tag,i in ((1,'L',0),(-1,'R',31)):
            shot['Shoulder_'+tag]={1:D,5+i:d(rx=-4,rz=side*2),13+i:d(rx=3),16+i:d(y=.09,rx=-11,rz=-side*8),
                                    21+i:d(y=-.019,rx=5,rz=side*4),29+i:d(rx=-3),36+i:D,73:D}
            shot['Recoil_'+tag]={1:D,13+i:D,16+i:d(y=.117),19+i:d(y=.028),22+i:d(y=-.024),28+i:D,73:D}
            shot['BarrelRotor_'+tag]={1:D,9+i:D,15+i:d(ry=90),20+i:d(ry=120),73:d(ry=120)}
        self.animation('mimic_shoot_lr',M,shot)
        grab={'ChestVisual':d(y=-.22,z=.04,rx=14),'LidPivot':d(rx=-39),'BodyServo':d(y=-.041,z=.006),
              'Shoulder_L':d(rx=-22,rz=-17),'Shoulder_R':d(rx=-19,rz=16),'Foot_L':d(y=-.15,rx=-4),'Foot_R':d(y=.13,rx=7)}
        self.animation('mimic_pounce',M,{n:{1:D,10:({'ChestVisual':d(y=.065,z=-.032,rx=-12),
             'LidPivot':d(rx=19),'BodyServo':d(z=-.052),'Shoulder_L':d(rx=14),'Shoulder_R':d(rx=15)}.get(n,D)),
             21:({'ChestVisual':d(y=-.162,z=.229,rx=10),'LidPivot':d(rx=-46),'BodyServo':d(z=-.015),
             'Foot_L':d(y=-.13,rx=24),'Foot_R':d(y=.116,rx=-22)}.get(n,v)),26:v,34:v} for n,v in grab.items()})
        gulp={'ChestVisual':d(rx=-2),'LidPivot':d(rx=27),'BodyServo':d(z=-.024),
              'Shoulder_L':d(ry=-4,rz=5),'Shoulder_R':d(ry=4,rz=-5)}
        self.animation('mimic_swallow',M,{n:{1:grab.get(n,D),5:grab.get(n,D),10:(d(rx=31) if n=='LidPivot' else gulp.get(n,D)),
             14:(d(rx=18) if n=='LidPivot' else gulp.get(n,D)),19:gulp.get(n,D)} for n in set(grab)|set(gulp)})
        self.animation('mimic_chew',M,{
            'ChestVisual':{1:gulp['ChestVisual'],7:d(z=.015,rx=7,ry=10),15:d(rx=-5,ry=-8),22:d(z=.024,rx=4,ry=10),
                            29:d(rx=-5,ry=-10),36:d(z=.015,rx=5,ry=6),42:d(rx=-3,ry=-3),49:gulp['ChestVisual']},
            'LidPivot':{1:gulp['LidPivot'],5:d(rx=15),9:d(rx=28),14:d(rx=18),18:d(rx=27),23:d(rx=17),
                        27:d(rx=28),31:d(rx=15),35:d(rx=29),40:d(rx=20),45:d(rx=28),49:gulp['LidPivot']},
            'BodyServo':{1:gulp['BodyServo'],7:d(z=.038,rz=5),15:d(z=-.034,rz=-6),23:d(z=.034,rz=6),
                         30:d(z=-.028,rz=-7),37:d(z=.019,rz=5),44:d(z=-.031,rz=-2),49:gulp['BodyServo']},
            **{n:{1:gulp[n],9:d(rx=8,ry=sg*13),19:d(rx=-5,ry=-sg*11),29:d(rx=7,ry=sg*14),39:d(rx=-4,ry=-sg*8),49:gulp[n]}
               for n,sg in (('Shoulder_L',1),('Shoulder_R',-1))}})
        spit={'ChestVisual':d(y=-.04,z=.01,rx=5),'LidPivot':d(rx=-13),'BodyServo':d(y=.019,z=-.04),
              'Shoulder_L':d(rx=5,ry=-5),'Shoulder_R':d(rx=6,ry=5)}
        self.animation('mimic_spit',M,{n:{1:gulp[n],8:({'ChestVisual':d(y=.059,rx=-13),'LidPivot':d(rx=30),
            'BodyServo':d(y=.04,z=-.029)}.get(n, d(rx=-9))),16:({'ChestVisual':d(y=-.165,z=.055,rx=16),
            'LidPivot':d(rx=-51),'BodyServo':d(y=-.086,z=.02)}.get(n,d(rx=15))),23:(d(rx=-25) if n=='LidPivot' else v),32.2:v}
            for n,v in spit.items()})
        self.animation('mimic_recover',M,{n:{1:v,7:(d(rx=8) if n=='LidPivot' else v),15:(d(rx=-4) if n=='LidPivot' else D),22.6:D} for n,v in spit.items()})
        self.animation('mimic_hit',M,{'BodyServo':{1:D,5:d(y=.085,rx=-11,ry=-13,rz=10),
           10:d(y=-.026,rx=5,ry=6,rz=-4),16:d(rx=-4,ry=-3),22:d(rx=2),27.4:D},
           'LidPivot':{1:D,6:d(rx=-25),12:d(rx=11),17:d(rx=-7),22:d(rx=3),27.4:D},
           'Shoulder_L':{1:D,5:d(y=.048,rx=-17,rz=-13),11:d(rx=7,rz=6),18:d(rx=-5),27.4:D},
           'Shoulder_R':{1:D,8:d(y=.029,rx=-13,rz=10),14:d(rx=8,rz=-5),21:d(rx=-4),27.4:D},
           'LockLatch':{1:D,8:d(rx=-13),14:d(rx=7),19:d(rx=-4),27.4:D}})
        death={
            'ChestVisual':{1:D,7:d(z=.037,rx=-6,ry=4),19:d(z=.025),39:d(),76:D},
            'BodyServo':{1:D,10:d(y=.05,z=.071,rx=-11,ry=8),23:d(y=.11,z=.11,rx=13,ry=-10),
                         44:d(y=.29,z=-.294,rx=21,ry=-10,rz=14),53:d(y=.33,z=-.289,rx=16,ry=-8,rz=15),76:d(y=.36,z=-.30,rx=19,ry=-8,rz=16)},
            'LidPivot':{1:D,8:d(rx=-22),17:d(y=.03,z=.08,rx=-44),27:d(x=-.22,y=.22,z=.47,rx=-78,ry=-25,rz=21),
                        47:d(x=-.43,y=.33,z=.037,rx=-113,ry=-19,rz=23),55:d(x=-.49,y=.39,z=.085,rx=-118,ry=-23,rz=34),
                        76:d(x=-.53,y=.43,z=.015,rx=-115,ry=-21,rz=33)},
            'LockLatch':{1:D,8:d(rx=14),28:d(y=-.28,z=.14,rx=60,rz=17),51:d(y=-.31,z=.14,rx=85,rz=44),76:d(y=-.33,z=.13,rx=88,rz=47)},
        }
        for side,tag,i in ((1,'L',0),(-1,'R',4)):
            death['Shoulder_'+tag]={1:D,8+i:d(x=side*.07,rx=17,rz=side*16),21+i:d(x=side*.44,y=-.11,z=.25,rx=48,ry=-side*35,rz=side*32),
                42+i:d(x=side*.55,y=-.34,z=-.31,rx=66,ry=side*35,rz=-side*20),50+i:d(x=side*.66,y=-.37,z=-.28,rx=63,ry=side*30,rz=-side*20),
                76:d(x=side*.71,y=-.45,z=-.35,rx=70,ry=side*31,rz=-side*18)}
            death['Foot_'+tag]={1:D,13+i:d(rx=11),28+i:d(x=side*.21,y=-.17,z=.19,rx=36,ry=-side*26),
                                46+i:d(x=side*.35,y=-.49,z=.085,rx=65,ry=-side*35,rz=side*13),76:d(x=side*.37,y=-.52,z=.05,rx=53,ry=-side*31,rz=side*31)}
            death['Leg_'+tag]={1:D,14+i:d(rx=16),24+i:d(x=side*.21,y=.16,z=.23,rx=52,rz=side*36),
                               53+i:d(x=side*.26,y=.04,z=.13,rx=66,ry=side*42,rz=side*35),76:d(x=side*.28,y=.04,z=.11,rx=70,ry=side*44,rz=side*35)}
            death['Carapace_'+tag]={1:D,19+i:d(z=.02,ry=side*11),34+i:d(x=side*.12,z=.15,rx=-33,ry=side*26),76:d(x=side*.17,z=.20,rx=-48,ry=side*37)}
        self.animation('mimic_death',M,death)
        self.ground_debris()

    def retime_transform(self):
        # (output frame, original frame). A repeated source frame is a true hold on every part.
        knots=((1,1),(28,32),(34,32),(54,60),(61,60),(64,66),(70,72),(76,72),(85,85))
        samples=[]
        for f in range(1,86):
            a,x,b,y=next((a,x,b,y) for (a,x),(b,y) in zip(knots,knots[1:]) if a<=f<=b)
            samples.append(x+(y-x)*((f-a)/(b-a)))
        for ob in self.parts.values():
            strip=ob.animation_data.nla_tracks['mimic_transform'].strips[0]
            for curve in strip.action.layers[0].strips[0].channelbag(strip.action_slot).fcurves:
                values=[curve.evaluate(f) for f in samples]
                curve.keyframe_points.clear()
                curve.keyframe_points.add(len(values))
                for frame,(point,value) in enumerate(zip(curve.keyframe_points,values),1):
                    point.co=(frame,value); point.interpolation='LINEAR'
                curve.update()
            strip.action.update_tag()
        self.scene['mimic_transform_hold_frames_json']=json.dumps([[28,34],[54,61],[70,76]])

    def ground_debris(self):
        # A piece includes its rigid details, but not its independently detached descendants.
        contacts={'BodyServo':(46,.038),'LidPivot':(51,.065),'LockLatch':(60,.028),
                  'Shoulder_L':(47,.058),'Shoulder_R':(51,.058),
                  'Leg_L':(52,.035),'Leg_R':(55,.035),'Foot_L':(47,.043),'Foot_R':(50,.043),
                  'Carapace_L':(57,.032),'Carapace_R':(60,.032)}
        roots={self.parts[n]:n for n in contacts}
        members={n:[] for n in contacts}
        base_depsgraph=bpy.context.evaluated_depsgraph_get()
        for ob in self.group.objects:
            if ob.type!='MESH': continue
            parent=ob.parent
            while parent and parent not in roots: parent=parent.parent
            if parent:
                ev=ob.evaluated_get(base_depsgraph)
                # Only convex support points are needed; retain all evaluated vertices for exact bevel contact.
                members[roots[parent]].append((ob,[v.co.copy() for v in ev.data.vertices]))
        ancestors={}
        for n in contacts:
            parent=self.parts[n].parent
            while parent and parent not in roots: parent=parent.parent
            ancestors[n]=roots.get(parent)
        curves={}
        for ob in self.parts.values():
            strip=ob.animation_data.nla_tracks['mimic_death'].strips[0]
            bag=strip.action.layers[0].strips[0].channelbag(strip.action_slot)
            curves[ob]={(c.data_path,c.array_index):c for c in bag.fcurves}
        bpy.context.view_layer.update()
        basis={ob:ob.matrix_basis.copy() for ob in self.group.objects if ob not in curves}

        def support_at(f):
            mats={}
            def world(ob):
                if ob not in mats:
                    if ob in curves:
                        c=curves[ob]
                        loc,rot,scale=(tuple(c[(path,i)].evaluate(f) for i in range(3))
                                       for path in ('location','rotation_euler','scale'))
                        local=Matrix.LocRotScale(loc,Euler(rot),scale)
                    else:
                        local=basis[ob]
                    mats[ob]=world(ob.parent) @ local if ob.parent else local
                return mats[ob]
            heights={n:min(min(row[0]*v.x+row[1]*v.y+row[2]*v.z+row[3] for v in vs)
                           for ob,vs in ms for row in [world(ob)[2]]) for n,ms in members.items()}
            return heights, world

        poses={n:[] for n in contacts}
        for f in range(1,77):
            heights,world=support_at(f)
            z_adjust={}
            for n,(impact,bounce) in contacts.items():
                z=heights[n]
                if f>=impact:
                    q=f-impact
                    target=(bounce*math.sin(math.pi*q/9) if q<9 else
                            bounce*.22*math.sin(math.pi*(q-9)/6) if q<15 else 0)
                    z_adjust[n]=.001+target-z
                else:
                    w=max(0,(f-(impact-10))/10)
                    w=w*w*(3-2*w)
                    z_adjust[n]=max(-z,w*(.001-z)) if f>1 else 0.0
            for n in contacts:
                ob=self.parts[n]
                parent_delta=z_adjust.get(ancestors[n],0.0)
                dq=world(ob.parent).to_3x3().inverted() @ Vector((0,0,z_adjust[n]-parent_delta))
                before=Vector(tuple(curves[ob][('location',i)].evaluate(f) for i in range(3)))
                poses[n].append(before+dq)
        for n,locs in poses.items():
            ob=self.parts[n]
            strip=ob.animation_data.nla_tracks['mimic_death'].strips[0]
            for (path,axis),curve in curves[ob].items():
                if path!='location': continue
                curve.keyframe_points.clear()
                curve.keyframe_points.add(len(locs))
                for i,point in enumerate(curve.keyframe_points):
                    point.co=(i+1,locs[i][axis]); point.interpolation='LINEAR'
                curve.update()
            strip.action.update_tag()
        support,_=support_at(76)
        assert all(abs(z-.001)<.00035 for z in support.values()),support
        self.scene['mimic_death_landing_json']=json.dumps(support)


def activate(scene, clip=None, frame=1):
    if clip is not None:
        for ob in scene.objects:
            if ob.animation_data:
                for tr in ob.animation_data.nla_tracks:
                    tr.mute=tr.name != clip
        scene.frame_end=round(1+FPS*DURATION[clip])
        scene.timeline_markers.clear()
        for t,name in EVENTS.get(clip,[]):
            scene.timeline_markers.new(name,frame=round(1+t*FPS))
    scene.frame_set(int(frame),subframe=frame-int(frame))


def studio(scene, root):
    studio=bpy.data.collections.new('90_展示与验收_灯光相机')
    root.children.link(studio)
    def put(obj):
        studio.objects.link(obj)
        return obj
    def light(name,loc,watts,color,sz,target):
        l=bpy.data.lights.new(name,'AREA'); l.energy=watts; l.shape='DISK'; l.size=sz; l.color=color
        ob=put(bpy.data.objects.new(name,l)); ob.location=loc
        ob.rotation_euler=(Vector(target)-ob.location).to_track_quat('-Z','Y').to_euler()
    light('Key_Softbox',(3.6,-4.0,5.1),480,(.79,.90,1.),4,(0,0,.68))
    light('Fill_Softbox',(-3,-3.3,2.0),215,(.70,.77,1.),3,(0,0,.58))
    light('Rim_Softbox',(1.4,2.75,3.9),640,(.66,.88,1.),3,(0,0,.66))
    light('Warm_Bounce',(0,-3.9,.76),58,(1.,.81,.65),2,(0,0,.7))
    camera=put(bpy.data.objects.new('Camera_Hero',bpy.data.cameras.new('Camera_Hero')))
    camera.data.type='ORTHO'; camera.data.ortho_scale=2.47
    camera.location=(2.63,-5.52,3.05)
    camera.rotation_euler=(Vector((0,0,.66))-camera.location).to_track_quat('-Z','Y').to_euler()
    scene.camera=camera
    floor=bpy.data.meshes.new('Stage'); floor.from_pydata([(-200,-200,0),(200,-200,0),(200,200,0),(-200,200,0)],[],[(0,1,2,3)])
    stage=put(bpy.data.objects.new('Stage',floor)); stage.location.z=-.017
    floor.materials.append(make_mat('Studio','343E58',0,.86,0))
    scene.world=bpy.data.worlds.new('Studio World'); scene.world.use_nodes=True
    bg = next(node for node in scene.world.node_tree.nodes if node.type == 'BACKGROUND')
    bg.inputs['Color'].default_value=(.16,.21,.33,1)
    bg.inputs['Strength'].default_value=.4
    scene.render.engine='CYCLES'; scene.cycles.samples=20; scene.cycles.use_denoising=True
    scene.render.resolution_x=740; scene.render.resolution_y=740; scene.render.resolution_percentage=100
    scene.view_settings.view_transform='AgX'
    scene.view_settings.look='AgX - Medium High Contrast'
    scene.render.image_settings.file_format='PNG'


def output(scene=None):
    return list((scene or bpy.context.scene).collection.children['SS2_机械拟态宝箱'].children['02_游戏输出_机械分件'].all_objects)


def triangle_count(objs):
    dg=bpy.context.evaluated_depsgraph_get()
    total=0
    for ob in objs:
        if ob.type=='MESH':
            mesh=ob.evaluated_get(dg).data
            mesh.calc_loop_triangles()
            total+=len(mesh.loop_triangles)
    return total


def select_output():
    bpy.ops.object.select_all(action='DESELECT')
    for ob in output(): ob.select_set(True)
    bpy.context.view_layer.objects.active=bpy.data.objects['ChestVisual']


def render(scene, folder, name, clip=None, frame=1, monster=False):
    if clip is not None: activate(scene,clip,frame)
    cam=scene.camera
    cam.data.ortho_scale=4.35 if clip=='mimic_death' else 3.36 if monster else 2.85 if clip=='open' else 2.04
    focus=Vector((0,-.05,.89 if monster else 1.00 if clip=='open' else .60))
    cam.location=(2.75,-5.60,2.89) if monster else (2.63,-5.52,3.01)
    cam.rotation_euler=(focus-cam.location).to_track_quat('-Z','Y').to_euler()
    scene.render.filepath=str(folder/(name+'.png'))
    bpy.ops.render.render(write_still=True)


def main(mode, directory):
    folder=Path(directory)
    assert folder.is_dir(),folder
    scene=bpy.context.scene
    source=folder/f'prp_reward_chest_mimic_source_{ASSET_VERSION}.blend'
    optim=folder/f'prp_reward_chest_mimic_optimized_{ASSET_VERSION}.blend'
    if mode=='build':
        # A dedicated scene protects the file that was open when the command arrived.
        old=bpy.data.scenes.get('SS2_Chest_Workshop')
        if old is not None:
            raise RuntimeError('Open the session backup before rebuilding this workshop')
        scene=bpy.data.scenes.new('SS2_Chest_Workshop')
        bpy.context.window.scene=scene
        scene.unit_settings.system='METRIC'
        scene.render.fps=FPS
        root=bpy.data.collections.new('SS2_机械拟态宝箱'); scene.collection.children.link(root)
        game=bpy.data.collections.new('02_游戏输出_机械分件'); root.children.link(game)
        kit=Kit(scene,game); kit.build(); kit.animate(); studio(scene,root)
        scene['asset_version']=ASSET_VERSION; scene['variation']='normal 1.00 | advanced 1.20 | rescue 1.00'
        scene['clip_durations_json']=json.dumps(DURATION)
        scene['clip_events_json']=json.dumps(EVENTS)
        scene['preview_help']='At each controller, only enable the NLA lane named for the desired clip. For all controllers use activate(scene, clip).'
        text=bpy.data.texts.new('SS2_Clip_Preview.py')
        text.write('''import bpy\nCLIP = 'mimic_transform'  # Select one named NLA clip from the list below.\nscene = bpy.context.scene\nfor ob in scene.objects:\n    if ob.animation_data:\n        for track in ob.animation_data.nla_tracks:\n            track.mute = track.name != CLIP\nimport json\ndurations = json.loads(scene['clip_durations_json'])\nevents = json.loads(scene['clip_events_json'])\nscene.frame_start = 1\nscene.frame_end = round(1 + scene.render.fps * durations[CLIP])\nscene.timeline_markers.clear()\nfor t, name in events.get(CLIP, []):\n    scene.timeline_markers.new(name, frame=round(1 + scene.render.fps * t))\nscene.frame_set(1)\nprint(list(durations))\n''')
        activate(scene,'mimic_transform',1)
        select_output()
        for area in bpy.context.screen.areas:
            if area.type=='VIEW_3D':
                v=area.spaces.active
                v.overlay.show_overlays=False
                v.shading.color_type='MATERIAL'
                v.region_3d.view_location=(0,0,.63)
                v.region_3d.view_distance=2.97
                v.region_3d.view_rotation=scene.camera.rotation_euler.to_quaternion()
                v.region_3d.view_perspective='ORTHO'
        bpy.ops.wm.save_as_mainfile(filepath=str(source), compress=True)
        print('CHEST_SOURCE',len(output()),triangle_count(output()),source)
    elif mode=='optimize':
        assert Path(bpy.data.filepath)==source
        activate(scene,'mimic_transform',1)
        objs=output(); before=triangle_count(objs); stats=dict(degenerate_faces=0,loose_vertices=0,bevel_segments_reduced=0)
        for mat in output_materials():
            canonical=mat.name.split('.')[0]
            old=bpy.data.materials.get(canonical)
            if old and old!=mat:
                old.name=canonical+'_unused'
            mat.name=canonical
        for ob in objs:
            if ob.type!='MESH': continue
            # Preserve hero silhouette radii. Reduce bevel subdivisions only on small hidden/internal details.
            for m in ob.modifiers:
                if m.type=='BEVEL' and m.segments>2 and m.width<=.017:
                    stats['bevel_segments_reduced']+=m.segments-2; m.segments=2
            bpy.context.view_layer.objects.active=ob
            for m in list(ob.modifiers): bpy.ops.object.modifier_apply(modifier=m.name)
            bm=bmesh.new(); bm.from_mesh(ob.data)
            deg=[f for f in bm.faces if f.calc_area()<1e-12]
            if deg: bmesh.ops.delete(bm,geom=deg,context='FACES_ONLY')
            loose=[v for v in bm.verts if not v.link_faces]
            stats['degenerate_faces']+=len(deg); stats['loose_vertices']+=len(loose)
            if loose: bmesh.ops.delete(bm,geom=loose,context='VERTS')
            bmesh.ops.triangulate(bm,faces=list(bm.faces)); bm.to_mesh(ob.data); bm.free()
        stats.update(triangles_before=before,triangles_after=triangle_count(objs))
        scene['optimization_json']=json.dumps(stats)
        bpy.ops.wm.save_as_mainfile(filepath=str(optim), compress=True)
        print('CHEST_OPTIMIZED',stats)
    elif mode in ('export_normal','export_advanced','preview'):
        assert Path(bpy.data.filepath)==optim
        if mode=='preview':
            apply_skin('normal'); render(scene,folder,'01_normal_closed','mimic_transform',1)
            render(scene,folder,'02_transform_mid','mimic_transform',40,True)
            render(scene,folder,'03_mimic_ready','mimic_transform',85,True)
            render(scene,folder,'04_normal_open','open',59)
            apply_skin('advanced'); render(scene,folder,'05_advanced_closed','mimic_transform',1)
            apply_skin('rescue'); render(scene,folder,'06_rescue_closed','mimic_transform',1)
            apply_skin('normal'); render(scene,folder,'07_left_pulse','mimic_shoot_lr',16,True)
            render(scene,folder,'08_pounce','mimic_pounce',21,True)
            render(scene,folder,'09_death','mimic_death',76,True)
            return
        select_output()
        activate(scene,'mimic_transform',1)
        rest={ob.name:(ob.location.copy(),ob.rotation_euler.copy(),ob.scale.copy()) for ob in output()}
        for ob in output():
            if ob.animation_data:
                for tr in ob.animation_data.nla_tracks: tr.mute=True
        scene.frame_set(1)
        for ob in output():
            ob.location,ob.rotation_euler,ob.scale=rest[ob.name]
        for skin in (mode.removeprefix('export_'),):
            factor=1.2 if skin=='advanced' else 1.
            apply_skin(skin)
            if factor!=1:
                for ob in output():
                    ob.location*=factor
                    if ob.type=='MESH':
                        for v in ob.data.vertices: v.co*=factor
                    if ob.animation_data:
                        for tr in ob.animation_data.nla_tracks:
                            strip=tr.strips[0]
                            for cv in strip.action.layers[0].strips[0].channelbag(strip.action_slot).fcurves:
                                if cv.data_path=='location':
                                    for key in cv.keyframe_points:
                                        key.co.y*=factor; key.handle_left.y*=factor; key.handle_right.y*=factor
            glb=folder/('prp_reward_chest_'+skin+'_visual_top3d.glb')
            bpy.ops.export_scene.gltf(filepath=str(glb), export_format='GLB',use_selection=True,use_active_scene=True,export_yup=True,
                export_animations=True,export_animation_mode='NLA_TRACKS',export_merge_animation='NLA_TRACK',
                export_image_format='NONE',export_lights=False,export_cameras=False,export_extras=True,
                export_force_sampling=True, export_optimize_animation_size=True, export_anim_slide_to_zero=True,
                export_bake_animation=False)
            print('CHEST_EXPORTED',skin,glb)
        print('CHEST_EXPORT_STATS',scene['optimization_json'])
    else:
        raise ValueError(mode)


if globals().get('__name__')=='__main__':
    import sys
    args=sys.argv[sys.argv.index('--')+1:]
    main(*args)
