"""Sector 07 TX-07 fictional armored vehicle scenery asset.
Run: blender -b --python generate.py
Original external visual geometry only. No functional components or internals.
"""
import bpy, math, random, os, json, sys
from pathlib import Path
from mathutils import Vector
from math import sin,cos,pi
OUT=Path(__file__).resolve().parent
(OUT/'models').mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
rng=random.Random(70154)
sys.path.insert(0,str(OUT))
from animate_glb import add_clips
wheel_pivots=[]
plate_records=[]
def pivot(name,loc,parent=None):
    obj=bpy.data.objects.new(name,None)
    scene.collection.objects.link(obj)
    obj.location=loc
    obj.empty_display_type='PLAIN_AXES'
    if parent is not None:obj.parent=parent
    return obj
def parent_keep_world(obj,parent):
    bpy.context.view_layer.update()
    world=obj.matrix_world.copy()
    obj.parent=parent
    obj.matrix_world=world
def group_since(before,parent):
    for obj in set(scene.objects)-before:
        if obj.type=='MESH' and obj.parent is None:
            parent_keep_world(obj,parent)
root=pivot('VehicleRoot',(0,0,0))
chassis=pivot('Chassis',(0,0,0),root)
turret_pivot=pivot('TurretYaw',(0,.10,2.115),root)
tube_pivot=pivot('TubeElevation',(0,1.25,.535),turret_pivot)

# Original industrial game palette: subdued olive and aged steel.
def material(name, rgb, metal, rough, wear=1.0):
    m=bpy.data.materials.new(name);m.use_nodes=True
    tree=m.node_tree;b=tree.nodes.get('Principled BSDF')
    b.inputs['Metallic'].default_value=metal;b.inputs['Roughness'].default_value=rough
    n=128;im=bpy.data.images.new(name+' - baked finish',width=n,height=n,alpha=False)
    rr=random.Random(name)
    # Mottled anodized / painted surface with fine specks and scuffs.
    values=[]
    for y in range(n):
        for x in range(n):
            coarse=(sin(x*.19+y*.11)+cos(y*.25-x*.09))*.025*wear
            speck=rr.gauss(0,.019)*wear
            chip=rr.random()<.012*wear
            c=[max(0,min(1,k+coarse+speck+(rr.uniform(.06,.15) if chip else 0))) for k in rgb]
            values.extend((*c,1))
    im.pixels.foreach_set(values);im.update()
    # Use embedded JPEGs for small, mobile-friendly GLB.
    im.file_format='JPEG';im.filepath_raw=str(OUT/(name.replace(' ','_')+'.jpg'));im.save();im.pack()
    t=tree.nodes.new('ShaderNodeTexImage');t.image=im;t.interpolation='Linear'
    tree.links.new(t.outputs['Color'],b.inputs['Base Color'])
    return m
olive=material('Olive worn armor',(.29,.34,.26),.27,.76,1.2)
sage=material('Faded sage panels',(.38,.41,.32),.24,.75,1.1)
dark=material('Graphite cast metal',(.15,.17,.17),.52,.65,1)
steel=material('Scuffed steel',(.35,.38,.38),.66,.52,1)
track=material('Dirty track steel',(.20,.21,.20),.42,.85,1.5)
rubber=material('Weathered rubber',(.09,.10,.10),.03,.93,.7)
ochre=material('Old ochre enamel',(.58,.39,.17),.20,.69,1)
ivory=material('Painted stencil ivory',(.72,.70,.56),.05,.79,.4)
teal=material('Slate teal glass',(.16,.30,.31),.37,.34,.3)
red=material('Dull red marker',(.40,.13,.10),.10,.48,.35)
canvas=material('Canvas stowage',(.27,.27,.21),.0,.92,1.4)

def assign(o,name,mat):
    o.name=name;o.data.materials.append(mat);return o

def bevel(o,w,seg=1):
    if w<=0:return o
    mod=o.modifiers.new('Edge bevel','BEVEL');mod.width=w;mod.segments=seg;mod.limit_method='ANGLE'
    mod=o.modifiers.new('Weighted normals','WEIGHTED_NORMAL')
    return o

def box(name,loc,dim,mat,b=.035,rot=(0,0,0)):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc);o=bpy.context.object
    o.dimensions=dim;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    o.rotation_euler=rot;assign(o,name,mat);bevel(o,b);return o

def cylinder(name,loc,r,h,mat,vert=24,rot=(0,0,0),b=.015):
    vert=min(vert,24)
    if r<.07:b=0
    bpy.ops.mesh.primitive_cylinder_add(vertices=vert,radius=r,depth=h,location=loc,rotation=rot)
    o=bpy.context.object;assign(o,name,mat)
    for p in o.data.polygons:
        if len(p.vertices)==4:p.use_smooth=True
    bevel(o,b);return o

def between(name,a,b,r,mat,r2=None,verts=20):
    a,b=Vector(a),Vector(b);d=b-a
    bpy.ops.mesh.primitive_cone_add(vertices=verts,radius1=r,radius2=r if r2 is None else r2,depth=d.length,location=(a+b)*.5)
    o=bpy.context.object;o.rotation_euler=d.to_track_quat('Z','Y').to_euler();assign(o,name,mat)
    for p in o.data.polygons:
        if len(p.vertices)==4:p.use_smooth=True
    bevel(o,.012);return o

def mesh_shape(name,v,f,mat,b=.025):
    me=bpy.data.meshes.new(name);me.from_pydata(v,[],f);me.update()
    o=bpy.data.objects.new(name,me);scene.collection.objects.link(o);assign(o,name,mat)
    # Per-face projected UVs, independent of real-world engineering dimensions.
    uv=me.uv_layers.new(name='UVMap')
    for poly in me.polygons:
        norm=poly.normal;drop=max(range(3),key=lambda i:abs(norm[i]));axes=[i for i in range(3) if i!=drop]
        for li in poly.loop_indices:
            pos=me.vertices[me.loops[li].vertex_index].co
            uv.data[li].uv=(pos[axes[0]]*.39,pos[axes[1]]*.39)
    bevel(o,b)
    return o

def hull(name,profile,half,mat):
    # longitudinal side profile, extruded across the width
    n=len(profile);v=[(x,y,z) for x in [-half,half] for y,z in profile]
    f=[tuple(reversed(range(n))),tuple(range(n,n*2))]
    f += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    o=mesh_shape(name,v,f,mat,.045)
    # Correct winding outward.
    bpy.context.view_layer.objects.active=o;o.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT');bpy.ops.mesh.select_all(action='SELECT');bpy.ops.mesh.normals_make_consistent(inside=False);bpy.ops.object.mode_set(mode='OBJECT');o.select_set(False)
    return o

def linked(template,name,loc,rot=(0,0,0)):
    o=template.copy();o.data=template.data;scene.collection.objects.link(o);o.name=name;o.location=loc;o.rotation_euler=rot;return o

def apply_modifiers(o):
    bpy.context.view_layer.objects.active=o
    for mod in list(o.modifiers):
        try:bpy.ops.object.modifier_apply(modifier=mod.name)
        except RuntimeError:pass

# Tank-like silhouette, hull forward = +Y. Layered armor volumes.
hull('Lower hull exterior',[(-2.75,.52),(2.52,.52),(3.02,1.02),(2.74,1.46),(-2.93,1.46),(-3.12,1.08)],1.28,dark)
hull('Main sloped hull exterior',[(-3.05,1.25),(2.98,1.25),(3.28,1.53),(2.54,2.02),(-2.58,2.02),(-3.06,1.83)],1.47,olive)
box('Upper deck', (0,.08,2.015),(2.7,4.95,.12),sage,.045)
# Angled glacis as visual panel.
hull('Front armor face',[(2.57,1.99),(3.23,1.55),(3.26,1.60),(2.63,2.04)],1.40,sage)
for s in [-1,1]:
    box('Long fender', (s*1.53,.05,1.77),(.85,5.78,.12),olive,.045)
    # Panel seams split the side apron, with bevel highlights.
    for j in range(6):
        y=-2.41+j*.96
        box('Side armor panel', (s*1.92,y,1.47),(.16,.925,.52),sage if j in (1,4) else olive,.055)
        box('Panel bottom bevel', (s*1.922,y,1.228),(.18,.87,.075),dark,.018)
        for dy in [-.32,.32]:
            cylinder('Exterior rivet', (s*2.015,y+dy,1.66),.045,.025,steel,12,(0,pi/2,0),.006)
    # Front/rear fender tips, storage rails.
    box('Forward mud guard',(s*1.56,2.91,1.65),(.78,.50,.13),olive,.05,(.25,0,0))
    box('Rear mud guard',(s*1.56,-2.93,1.59),(.78,.52,.13),olive,.045,(-.27,0,0))
    box('Equipment box',(s*1.36,-2.16,2.04),(.61,.80,.30),dark,.055)
    box('Equipment box lid',(s*1.36,-2.16,2.21),(.66,.84,.08),sage,.025)
    for y in [-2.37,-1.95]:
        box('Box strap',(s*1.36,y,2.265),(.64,.065,.025),steel,.008)
# Tracks: visual belt geometry and shared decorative tread blocks.
for s in [-1,1]:
    x=s*1.55
    # Solid outer belt; wheel/track silhouettes have no physical mechanism.
    # Stadium cross section with finite thickness and distinct flat contact faces.
    profile=[]
    for center,angles in [(2.40,[-pi/2+i*pi/24 for i in range(25)]),(-2.40,[pi/2+i*pi/24 for i in range(25)])]:
        for a in angles:profile.append((center+.73*cos(a),.83+.73*sin(a)))
    # Two contours as a closed decorative band.
    inner=[]
    for center,angles in [(2.40,[-pi/2+i*pi/24 for i in range(25)]),(-2.40,[pi/2+i*pi/24 for i in range(25)])]:
        for a in angles:inner.append((center+.60*cos(a),.83+.60*sin(a)))
    N=len(profile);v=[(x+d,y,z) for d,cont in [(-.39,profile),(.39,profile),(-.39,inner),(.39,inner)] for y,z in cont]
    f=[]
    for i in range(N):
        j=(i+1)%N
        f.extend([(i,j,j+N,i+N),(2*N+i,3*N+i,3*N+j,2*N+j),(i,2*N+i,2*N+j,j),(N+i,N+j,3*N+j,3*N+i)])
    belt=mesh_shape('Continuous visual tread belt',v,f,track,.012)
    bpy.context.view_layer.objects.active=belt;belt.select_set(True);bpy.ops.object.mode_set(mode='EDIT');bpy.ops.mesh.select_all(action='SELECT');bpy.ops.mesh.normals_make_consistent(inside=False);bpy.ops.object.mode_set(mode='OBJECT');belt.select_set(False)
    # Contact pads distributed along the loop; shared render meshes.
    pad=box('Track pad template',(0,0,0),(.86,.145,.082),track,.008);apply_modifiers(pad)
    bar=box('Track lip template',(0,0,0),(.73,.045,.034),steel,0,);apply_modifiers(bar)
    loop=[]
    for j in range(32):loop.append((-2.4+j*4.8/32,.10,0))
    for j in range(15):
        a=-pi/2+j*pi/15;loop.append((2.4+.73*cos(a),.83+.73*sin(a),a+pi/2))
    for j in range(32):loop.append((2.4-j*4.8/32,1.56,pi))
    for j in range(15):
        a=pi/2+j*pi/15;loop.append((-2.4+.73*cos(a),.83+.73*sin(a),a+pi/2))
    for i,(y,z,a) in enumerate(loop):
        name=f'Tread_{"L" if s<0 else "R"}_{i:03d}'
        obj=linked(pad,name,(x,y,z),(a,0,0))
        parent_keep_world(obj,chassis)
        plate_records.append((name,x,i,False,loop))
        if i%3==0:
            name=f'TreadEdge_{"L" if s<0 else "R"}_{i:03d}'
            obj=linked(bar,name,(x,y-.01*sin(a),z-.036*cos(a)),(a,0,0))
            parent_keep_world(obj,chassis)
            plate_records.append((name,x,i,True,loop))
    bpy.data.objects.remove(pad,do_unlink=True);bpy.data.objects.remove(bar,do_unlink=True)
    # Repeated visible road-wheel faces, rubber outer trim and hubs.
    for j in range(6):
        y=-2.05+j*.82
        wheel=pivot(f'Wheel_{"L" if s<0 else "R"}_{j+1:02d}',(x,y,.76),chassis)
        wheel_pivots.append(wheel.name)
        before=set(scene.objects)
        cylinder('Road wheel rubber', (x,y,.76),.575,.55,rubber,24,(0,pi/2,0),.02)
        cylinder('Cast road wheel', (x+s*.26,y,.76),.474,.11,olive,24,(0,pi/2,0),.012)
        cylinder('Wheel inset', (x+s*.33,y,.76),.345,.045,dark,16,(0,pi/2,0),0)
        cylinder('Wheel hub cap', (x+s*.363,y,.76),.19,.09,sage,16,(0,pi/2,0),.008)
        for k in range(5):
            a=2*pi*k/5
            cylinder('Decorative hub bolt',(x+s*.412,y+.255*cos(a),.76+.255*sin(a)),.042,.027,steel,6,(0,pi/2,0),0)
        group_since(before,wheel)
    for j,y in enumerate([-2.47,2.47]):
        wheel=pivot(f'EndWheel_{"L" if s<0 else "R"}_{j+1:02d}',(x,y,.93),chassis)
        wheel_pivots.append(wheel.name)
        before=set(scene.objects)
        cylinder('End wheel' ,(x,y,.93),.48,.60,dark,32,(0,pi/2,0),.026)
        cylinder('End wheel face',(x+s*.30,y,.93),.37,.09,steel,24,(0,pi/2,0),.016)
        cylinder('End center cap',(x+s*.355,y,.93),.20,.085,olive,20,(0,pi/2,0),.013)
        group_since(before,wheel)
# Faceted turret: tapered asymmetric exterior armor.
def turret():
    rings=[
        ([(-.93,-1.23),(.93,-1.23),(1.27,-.67),(1.29,.54),(.80,1.29),(-.80,1.29),(-1.29,.54),(-1.27,-.67)],2.13),
        ([(-1.06,-1.20),(1.06,-1.20),(1.43,-.69),(1.46,.56),(.91,1.22),(-.91,1.22),(-1.46,.56),(-1.43,-.69)],2.50),
        ([(-.76,-.94),(.76,-.94),(1.03,-.51),(1.04,.47),(.68,.98),(-.68,.98),(-1.04,.47),(-1.03,-.51)],3.04)]
    v=[(x,y+.12,z) for poly,z in rings for x,y in poly];n=8
    f=[tuple(reversed(range(n))),tuple(range(16,24))]
    for j in range(2):
        for i in range(n):f.append((j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i))
    o=mesh_shape('Faceted turret exterior',v,f,olive,.055)
    return o
cylinder('Turret base silhouette',(0,.10,2.115),1.09,.20,dark,48,b=.025)
before_turret=set(scene.objects)
turret()
# Closed silhouette of the iconic projecting turret tube. Entirely cosmetic,
# not a model of a real weapon or internal assembly.
box('Turret front face',(0,1.28,2.53),(1.10,.30,.66),dark,.12)
before_tube=set(scene.objects)
between('Solid exterior tube',(0,1.35,2.65),(0,4.48,2.65),.18,olive,.12,32)
between('Exterior end band',(0,4.29,2.65),(0,4.55,2.65),.17,dark,.16,24)
between('Closed end face',(0,4.54,2.65),(0,4.57,2.65),.14,steel,.14,24)
group_since(before_tube,tube_pivot)
# Surface panels, closed hatch silhouettes, viewport lenses.
cylinder('Commander hatch exterior',(-.47,-.29,3.10),.39,.12,sage,32,b=.035)
cylinder('Hatch raised center',(-.47,-.29,3.18),.31,.08,olive,32,b=.025)
box('Additional deck hatch',(.45,-.35,3.095),(.70,.66,.11),sage,.07)
for s in [-1,1]:
    box('Turret side armor plate',(s*1.255,.04,2.69),(.20,1.00,.32),sage,.06,(0,s*.35,0))
    box('Turret stowage panel',(s*.80,-1.04,2.77),(.47,.33,.28),dark,.04)
    box('Lens casing',(s*.63,.74,2.98),(.30,.27,.20),dark,.045)
    box('Reflective lens',(s*.63,.89,2.98),(.21,.038,.13),teal,.008)
# Roof grips as solid decorative curves; stowed canvas and rear grilles.
for x in [-.62,.45]:
    for y in [-.55]:
        between('Hatch grab outline',(x-.16,y,3.19),(x-.16,y,3.27),.029,steel,verts=12)
        between('Hatch grab outline',(x+.16,y,3.19),(x+.16,y,3.27),.029,steel,verts=12)
        between('Hatch grab outline',(x-.16,y,3.27),(x+.16,y,3.27),.029,steel,verts=12)
group_since(before_turret,turret_pivot)
for s in [-1,1]:
    box('Engine deck panel',(s*.65,-1.90,2.11),(1.05,1.15,.09),dark,.035)
    for k in range(10):box('Decorative grille slat',(s*.65,-2.39+k*.105,2.175),(.98,.047,.045),steel,.010)
    box('Rear marker mount',(s*1.35,-3.07,1.60),(.26,.12,.20),dark,.03)
    box('Rear red marker',(s*1.35,-3.145,1.60),(.16,.035,.10),red,.012)
    box('Front light casing',(s*1.26,2.72,1.98),(.32,.37,.27),dark,.045)
    box('Front lens',(s*1.26,2.93,1.99),(.23,.06,.18),ivory,.025)
# Antenna silhouette and bundled canvas stowage.
before_stow=set(scene.objects)
between('Flexible antenna visual',(-1.0,-.62,2.84),(-1.12,-.71,3.76),.019,dark,verts=10)
box('Stowed canvas pack',(0,-1.22,2.78),(1.30,.38,.37),canvas,.13)
for x in [-.42,.42]:box('Canvas strap',(x,-1.22,2.80),(.075,.40,.40),dark,.035)
group_since(before_stow,turret_pivot)
# Chunky painted identification bands and stencil glyphs as mesh artwork.
for s in [-1,1]:
    box('Identification stripe',(s*2.012,-.48,1.50),(.012,.63,.075),ochre,.006)
    parent_keep_world(box('Identification flank',(s*1.38,-.16,2.68),(.02,.56,.12),ochre,.006,(0,s*.35,0)),turret_pivot)
# Physical mesh text, kept minimal and fictional.
def text_mesh(label,loc,rotation,size):
    cu=bpy.data.curves.new(label,'FONT');cu.body=label;cu.align_x='CENTER';cu.align_y='CENTER';cu.size=size;cu.resolution_u=2
    o=bpy.data.objects.new('Painted stencil '+label,cu);scene.collection.objects.link(o);o.location=loc;o.rotation_euler=rotation;cu.materials.append(ivory)
    bpy.context.view_layer.objects.active=o;o.select_set(True);bpy.ops.object.convert(target='MESH');o.select_set(False)
# rotate text plane (local +Z normal) to side faces
text_mesh('S-07',(2.020,.55,1.49),(pi/2,0,pi/2),.20)
text_mesh('S-07',(-2.020,.55,1.49),(pi/2,0,-pi/2),.20)
text_mesh('154',(0,-3.15,1.65),(pi/2,0,0),.22)
for obj in list(scene.objects):
    if obj.type=='MESH' and obj.parent is None:parent_keep_world(obj,chassis)
# Merge parts only within the same rigid pivot and material.
# This keeps the GLB compact while retaining distinct material surfaces.
bpy.ops.object.select_all(action='DESELECT')
for o in list(scene.objects):
    if o.type=='MESH' and o.data.users==1:
        apply_modifiers(o)
groups={}
for o in list(scene.objects):
    if o.type=='MESH' and o.data.users==1 and len(o.data.materials)==1:
        groups.setdefault((o.parent.name,o.data.materials[0].name),[]).append(o)
for (parent_name,label),objs in groups.items():
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:o.select_set(True)
    bpy.context.view_layer.objects.active=objs[0]
    if len(objs)>1:bpy.ops.object.join()
    bpy.context.object.name=parent_name+' / '+label
# Report extent and triangles and export. Blender->glTF conversion uses Y up.
objects=[o for o in scene.objects if o.type=='MESH']
pts=[o.matrix_world @ Vector(v) for o in objects for v in o.bound_box]
mins=[min(v[i] for v in pts) for i in range(3)];maxs=[max(v[i] for v in pts) for i in range(3)]
ext=[round(maxs[i]-mins[i],3) for i in [0,2,1]]
root.location.z-=mins[2]
bpy.context.view_layer.update()
triangles=sum(len(o.data.loop_triangles) for o in objects)
target=OUT/'models'/'154_sector07_tank.glb'
bpy.ops.export_scene.gltf(filepath=str(target),export_format='GLB',export_image_format='AUTO',export_materials='EXPORT',export_animations=False,export_yup=True,export_apply=False)
clips=add_clips(target,wheel_pivots,plate_records)
print('EXPORTED',target,ext,triangles,target.stat().st_size,clips)
(OUT/'catalog.json').write_text(json.dumps([{"name":"154 · Sector 07 armored tank","category":"Vehicles","dimensions":ext,"animations":clips,"path":"res://preview/tank/models/154_sector07_tank.glb"}],indent=2)+'\n')

# Optional render from the exact exported mesh. Not included in the viewer.
if '--render-preview' in sys.argv:
    scene.render.engine='CYCLES';scene.cycles.samples=24;scene.cycles.use_denoising=False
    scene.render.resolution_x=1200;scene.render.resolution_y=820;scene.render.resolution_percentage=100
    scene.world=bpy.data.worlds.new('Studio');scene.world.use_nodes=True
    scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.22,.28,.32,1)
    scene.world.node_tree.nodes['Background'].inputs[1].default_value=.65
    floor=bpy.data.materials.new('Floor');floor.diffuse_color=(.11,.12,.13,1)
    box('Render floor',(0,0,-.09),(200,200,.17),floor,0)
    def light(name,loc,energy,size,color):
        data=bpy.data.lights.new(name,'AREA');data.energy=energy;data.shape='DISK';data.size=size;data.color=color
        o=bpy.data.objects.new(name,data);scene.collection.objects.link(o);o.location=loc;o.rotation_euler=(Vector((0,0,1.5))-o.location).to_track_quat('-Z','Y').to_euler()
    light('Warm key',(6,4,9),2100,7,(1,.87,.70));light('Sky rim',(-5,-5,7),2400,7,(.62,.84,1));light('Fill',(7,-3,4),1300,6,(.87,.94,1))
    bpy.ops.object.camera_add(location=(9,12,6.2));cam=bpy.context.object;cam.rotation_euler=(Vector((0,.45,1.65))-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='ORTHO';cam.data.ortho_scale=10.7;scene.camera=cam
    scene.view_settings.view_transform='AgX';scene.render.image_settings.file_format='PNG';scene.render.filepath=str(OUT/'preview.png')
    bpy.ops.render.render(write_still=True)
