"""Generate game-specific locomotion and decimated skinned geometry from V08 .blend.
Usage: blender -b source.blend -t 4 --python tools/character/prepare_v08.py -- /tmp/character-build
The source art is NOT modified. pack_v08.py subsequently batches and packs the assets.
"""
import bpy, math, sys, json, os
from pathlib import Path
from mathutils import Vector, Quaternion
import numpy as np
V=Vector;TAU=math.tau
rig=bpy.data.objects['Postgres_Rig']; arm=rig.data; S=bpy.context.scene
out=Path(sys.argv[sys.argv.index('--')+1]);out.mkdir(parents=True,exist_ok=True)
def smooth(t):t=max(0,min(1,t));return t*t*(3-2*t)
def mix(a,b,t):return a*(1-t)+b*t
fingers={side:{digit:list(range(3 if digit=='Thumb' else 4)) for digit in ['Thumb','Index','Middle','Ring','Little']} for side in ['L','R']}
names=[b.name for b in arm.bones];rest={b.name:(b.head_local.copy(),b.tail_local.copy(),b.matrix_local.to_quaternion(),b.parent.name if b.parent else None) for b in arm.bones}
local={n:(rest[rest[n][3]][2].inverted()@(rest[n][0]-rest[rest[n][3]][0]),rest[rest[n][3]][2].inverted()@rest[n][2]) if rest[n][3] else (rest[n][0],rest[n][2]) for n in names}
def qrot(x=0,y=0,z=0):return Quaternion((0,0,1),math.radians(z))@Quaternion((0,1,0),math.radians(y))@Quaternion((1,0,0),math.radians(x))
class Pose:
 def __init__(self):self.rot={n:Quaternion() for n in names};self.loc={n:V((0,0,0)) for n in names};self.cache={}
 def fk(self,n):
  if n in self.cache:return self.cache[n]
  p=rest[n][3];a,b=local[n]
  if p:h,Q=self.fk(p);h=h+Q@(a+b@self.loc[n]);Q=Q@b@self.rot[n]
  else:h=a+b@self.loc[n];Q=b@self.rot[n]
  self.cache[n]=(h,Q);return h,Q
 def setrot(self,n,q):self.rot[n]=q;self.cache.clear()
 def relative(self,n,x=0,y=0,z=0):
  Q=rest[n][2];self.setrot(n,Q.inverted()@qrot(x,y,z)@Q)
 def worldrot(self,n,Q):
  p=rest[n][3];base=(self.fk(p)[1]@local[n][1]) if p else local[n][1];self.setrot(n,base.inverted()@Q)
 def shift(self,n,delta):self.loc[n]=rest[n][2].inverted()@V(delta);self.cache.clear()
 def aim(self,n,target):
  h,Q=self.fk(n);d=(target-h).normalized();cur=Q@V((0,1,0));self.worldrot(n,cur.rotation_difference(d)@Q)
 def ik(self,upper,lower,target,pole):
  H=self.fk(upper)[0];a=(rest[upper][1]-rest[upper][0]).length;b=(rest[lower][1]-rest[lower][0]).length
  d=target-H;dist=max(abs(a-b)+.0001,min(a+b-.0001,d.length));e=d.normalized()
  v=V(pole);v=(v-e*v.dot(e)).normalized()
  if v.length<.001:v=V((1,0,0))
  x=(a*a-b*b+dist*dist)/(2*dist);y=math.sqrt(max(0,a*a-x*x));K=H+e*x+v*y;T=H+e*dist
  self.aim(upper,K);self.aim(lower,T);return T
 def hand(self,side,target,dir=None,palm=None,pole=None):
  sg=-1 if side=='L' else 1;self.ik('UpperArm.'+side,'Forearm.'+side,V(target),pole if pole is not None else (sg,.2,-.65))
  if dir is not None:
   n='Hand.'+side;Q0=rest[n][2];old=Q0@V((0,1,0));d=V(dir).normalized();Q=old.rotation_difference(d)@Q0
   if palm is not None:
    P=Q@(Q0.inverted()@V((-sg,0,0)));P=(P-d*P.dot(d)).normalized();p=V(palm);p=(p-d*p.dot(d)).normalized()
    if p.length>.001 and P.length>.001:Q=Quaternion(d,math.atan2(d.dot(P.cross(p)),P.dot(p)))@Q
   self.worldrot(n,Q)
 def leg(self,side,target,orient=None,pole=(0,-1,0)):
  self.ik('Thigh.'+side,'Shin.'+side,V(target),pole);self.worldrot('Foot.'+side,orient if orient is not None else rest['Foot.'+side][2])
 def curl(self,side,amount,thumb=None,spread=0):
  sg=-1 if side=='L' else 1
  for digit in fingers[side]:
   count=len(fingers[side][digit])-1
   for j in range(1,count+1):
    n=f'{digit}.{j:02}.{side}'
    if digit=='Thumb':
     f=amount if thumb is None else thumb;self.relative(n,(-18 if j==1 else -6)*f,sg*(22 if j==1 else 38)*f,0)
    else:self.relative(n,spread*({'Index':-1,'Middle':-.25,'Ring':.4,'Little':1}[digit]) if j==1 else 0,sg*(65 if j==1 else 80 if j==2 else 52)*amount,0)
# In-place gait, measured in source units (7.68 = 1.78 m).
# A planted ankle must travel backwards at the world movement speed.
# Aim forward in Blender -Y (glTF +Z).
S.render.fps=30
def gait(t,run):
 p=Pose();u=TAU*t;duty=.43 if run else .60
 # Cycle 1.0s walk at 1.65 m/s, .70s run at 3.6 m/s.
 # Travel 0.99/1.08m per stance. Shorten slightly for the rig's leg reach.
 A=1.82 if run else 1.58
 phase=t%.5
 flight=math.sin(math.pi*(phase-duty)/(.5-duty)) if run and phase>duty else 0
 p.shift('Hips',(0,.025,-(.40 if run else .28)+(.24*flight if run else .06*(1-math.cos(2*u)))))
 p.relative('Spine',4 if run else 0);p.relative('Chest',10 if run else 3,1.3*math.sin(u),-4*math.sin(u));p.relative('Head',-10 if run else -2,0,2*math.sin(u))
 for side,f,sg in [('L',t,-1),('R',(t+.5)%1,1)]:
  ankle=rest['Foot.'+side][0]
  if f<duty:y=mix(-A,A,f/duty);lift=0
  else:v=(f-duty)/(1-duty);y=mix(A,-A,smooth(v));lift=(.78 if run else .40)*math.sin(math.pi*v)
  p.leg(side,ankle+V((0,y,lift)))
  s=math.cos(TAU*f)
  # Elbows bent during running; forward-biased arm pump enters lower view at peak.
  p.relative('UpperArm.'+side,(33 if run else 19)*s-(20 if run else 0),sg*4,0)
  p.relative('Forearm.'+side,-(86 if run else 12)-7*max(0,-s))
  p.curl(side,.50 if run else .18,spread=1)
 p.relative('Sash',8*math.sin(u),3*math.sin(u))
 return p
def reach(t):
 p=Pose();a=math.sin(math.pi*t)**1.4
 p.relative('Chest',5*a,0,-4*a)
 for side in ['L','R']:
  p.relative('UpperArm.'+side,-(64 if side=='R' else 7)*a,0,0)
  p.relative('Forearm.'+side,-(23 if side=='R' else 9)*a)
  p.curl(side,.18 if side=='L' else .18+.2*a)
 return p
for name,frames,fn in [('Walk',30,lambda t:gait(t,False)),('Run',21,lambda t:gait(t,True)),('Reach',24,reach)]:
 if name in bpy.data.actions:bpy.data.actions.remove(bpy.data.actions[name])
 act=bpy.data.actions.new(name);act.use_fake_user=True;rig.animation_data.action=act
 for f in range(1,frames+2):
  p=fn((f-1)/frames)
  for b in rig.pose.bones:
   b.rotation_mode='QUATERNION';b.rotation_quaternion=p.rot[b.name];b.location=p.loc[b.name]
   b.keyframe_insert('rotation_quaternion',frame=f,group=b.name)
   if b.name in ('Root','Hips'):b.keyframe_insert('location',frame=f,group=b.name)
 for fc in act.fcurves:
  for k in fc.keyframe_points:k.interpolation='LINEAR'
 rig.animation_data.action=None
for b in rig.pose.bones:b.rotation_quaternion=Quaternion();b.location=V((0,0,0))
S.frame_set(1);bpy.context.view_layer.update()
# Export only requested locomotion/door clips in the mobile build. Original ten clips
# remain in the untouched artist source and Sites master.
for act in list(bpy.data.actions):
 if act.name not in ('Idle','Walk','Run','Reach'):bpy.data.actions.remove(act)
meshes=[o for o in rig.children_recursive if o.type=='MESH']
# Preserve more detail on the fingers, forearms, sleeves, face, and shoes; reduce
# tessellation on repeated metal hardware and large mostly-flat lofts.
# Each pass goes from original rest mesh, never cascaded simplification.
original={o:o.data for o in meshes}
def ratio_for(o,base):
 g=int(o.name[:2]);n=len(o.data.polygons)
 factor=1.4 if g in (4,5,6,7,8,9,1,23,25) else .62 if g in (15,26,28,30,31,32,33) else 1.0
 # Preserve small features with a low per-object triangle floor.
 return min(1,max(base*factor,18/max(1,n*2)))
for tier,base in [('low',.016),('medium',.035),('high',.070)]:
 for o in meshes:
  o.data=original[o].copy()
  bpy.context.view_layer.objects.active=o
  mod=o.modifiers.new('Mobile topology reduction','DECIMATE');mod.ratio=ratio_for(o,base);mod.use_collapse_triangulate=True
  # Apply only decimation, not skin deformation.
  bpy.ops.object.modifier_move_up(modifier=mod.name) if o.modifiers[0]!=mod else None
  bpy.ops.object.modifier_apply(modifier=mod.name)
  # Decimate can leave zero-weight vertices on very small mixed-influence pieces.
  # Normalize surviving original bone influences or fail rather than invent one.
  for v in o.data.vertices:
   if not any(g.weight>1e-7 for g in v.groups):raise RuntimeError(f'Unweighted vertex {o.name}')
 count=sum(len(o.data.loop_triangles) for o in meshes)
 print('export',tier,flush=True)
 bpy.ops.export_scene.gltf(filepath=str(out/f'{tier}.glb'),export_format='GLB',export_apply=False,export_texcoords=True,export_normals=True,export_materials='EXPORT',export_yup=True,export_skins=True,export_animations=True,export_animation_mode='ACTIONS',export_force_sampling=True,export_rest_position_armature=True,export_optimize_animation_size=True)
 for o in meshes:
  old=o.data;o.data=original[o];bpy.data.meshes.remove(old)
 print('EXPORTED',tier,flush=True)
