"""Pack decimated V08 exports into two skinned draw batches and padded PBR atlases.
Usage: python3 tools/character/pack_v08.py /tmp/character-build game/character
Requires numpy + Pillow. Retains inverse binds, all animation channels and joint weights.
"""
import copy, io, json, math, struct, sys, hashlib
from pathlib import Path
import numpy as np
from PIL import Image
ROOT=Path(sys.argv[1]); DEST=Path(sys.argv[2]); DEST.mkdir(parents=True,exist_ok=True)
def read_glb(path):
 b=path.read_bytes(); n=struct.unpack_from('<I',b,12)[0]; return json.loads(b[20:20+n]),b[28+n:]
class Reader:
 def __init__(self,g,b):self.g=g;self.b=b
 def view(self,i):
  v=self.g['bufferViews'][i];p=v.get('byteOffset',0);return self.b[p:p+v['byteLength']]
 def acc(self,i):
  a=self.g['accessors'][i];v=self.g['bufferViews'][a['bufferView']];t={5126:'<f4',5125:'<u4',5123:'<u2',5121:'u1'}[a['componentType']]
  n={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']];assert not v.get('byteStride') and 'sparse' not in a
  return np.frombuffer(self.view(a['bufferView']),dtype=t,count=a['count']*n,offset=a.get('byteOffset',0)).reshape(-1,n)
class Writer:
 def __init__(self):self.g={'asset':{'version':'2.0','generator':'Postgres V08 mobile asset pipeline'},'accessors':[],'bufferViews':[]};self.b=bytearray()
 def acc(self,a,typ,component,target=None,bounds=False):
  a=np.ascontiguousarray(a,dtype={5126:'<f4',5125:'<u4',5123:'<u2'}[component]);self.b.extend(b'\0'*(-len(self.b)%4));i=len(self.g['bufferViews']);v={'buffer':0,'byteOffset':len(self.b),'byteLength':a.nbytes}
  if target:v['target']=target
  self.g['bufferViews'].append(v);self.b.extend(a.tobytes());info={'bufferView':i,'componentType':component,'count':len(a),'type':typ}
  if bounds:info.update(min=a.min(0).reshape(-1).tolist(),max=a.max(0).reshape(-1).tolist())
  self.g['accessors'].append(info);return len(self.g['accessors'])-1
 def save(self,path):
  self.b.extend(b'\0'*(-len(self.b)%4));self.g['buffers']=[{'byteLength':len(self.b)}]; j=json.dumps(self.g,separators=(',',':')).encode();j+=b' '*(-len(j)%4)
  path.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(j)+len(self.b))+struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(self.b),b'BIN\0')+self.b)
# Atlas: padded per-material rectangles, including repeated UVs. No modulo at
# vertices (which would break triangles spanning repeat boundaries).
def atlas(r,size,tier):
 g=r.g; mats=g['materials']; used={}; extent={}
 for node in g['nodes']:
  if 'mesh' not in node:continue
  for p in g['meshes'][node['mesh']]['primitives']:
   m=p['material'];uv=r.acc(p['attributes']['TEXCOORD_0']) if 'TEXCOORD_0' in p['attributes'] else np.zeros((1,2)); lo=np.minimum(0,np.floor(uv.min(0)+1e-5)).astype(int);hi=np.maximum(1,np.ceil(uv.max(0)-1e-5)).astype(int)
   if m in extent:lo=np.minimum(lo,extent[m][0]);hi=np.maximum(hi,extent[m][1])
   extent[m]=(lo,hi)
   used.setdefault(m,set()).add(int(node['name'][:2]))
 source={}
 for m,groups in used.items():
  mt=mats[m]['pbrMetallicRoughness']; factor=mt.get('baseColorFactor',[1,1,1,1]);tex=mt.get('baseColorTexture')
  # V08 projection patches used emission-only because they contained painted
  # highlights. Treat as albedo in the game so street lights affect the skin.
  if not tex and mats[m].get('emissiveTexture'):
   tex=mats[m]['emissiveTexture'];factor=mats[m].get('emissiveFactor',[1,1,1])+[1];mt['baseColorTexture']=tex;mt['metallicFactor']=0;mt['roughnessFactor']=.83
  if tex:
   im=Image.open(io.BytesIO(r.view(g['images'][g['textures'][tex['index']]['source']]['bufferView']))).convert('RGB')
   if factor[:3]!=[1,1,1]:
    pix=np.array(im,dtype=np.float32)/255.;lin=np.where(pix<=.04045,pix/12.92,((pix+.055)/1.055)**2.4)*np.array(factor[:3]);rgb=np.where(lin<=.0031308,lin*12.92,1.055*lin**(1/2.4)-.055)
    im=Image.fromarray(np.uint8(np.clip(rgb*255,0,255)))
  else:
   rgb=[round(255*(v*12.92 if v<=.0031308 else 1.055*v**(1/2.4)-.055)) for v in factor[:3]];im=Image.new('RGB',(16,16),tuple(rgb))
  assert not any(k in mats[m] for k in ('normalTexture','occlusionTexture'))
  assert 'metallicRoughnessTexture' not in mt
  source[m]=(im,mt.get('roughnessFactor',1),mt.get('metallicFactor',0),groups)
 pad=8 if size>=2048 else 4
 # Guillotine free-rectangle pack, sorted biggest first; prioritize visible hands.
 def pack(scale):
  items=[]
  for m,(im,rough,metal,groups) in source.items():
   rep=extent[m][1]-extent[m][0];priority=1.25 if any(x in groups for x in [3,4,5,6,7,8,9,11,12]) else 1
   w=max(8,round(min(im.width,1024)*scale*priority));h=max(8,round(min(im.height,1024)*scale*priority))
   if not mats[m]['pbrMetallicRoughness'].get('baseColorTexture'):w=h=8
   items.append((m,w,h,w*rep[0]+2*pad,h*rep[1]+2*pad))
  free=[(0,0,size,size)];layout={}
  for m,w,h,W,H in sorted(items,key=lambda i:max(i[3],i[4])*100000+i[3]*i[4],reverse=True):
   candidates=[(min(f[2]-W,f[3]-H),f[2]*f[3]-W*H,i) for i,f in enumerate(free) if f[2]>=W and f[3]>=H]
   if not candidates:return
   _,_,i=min(candidates);x,y,a,b=free.pop(i)
   # split along larger leftover dimension with no overlap.
   if a-W>b-H:free.extend([(x+W,y,a-W,b),(x,y+H,W,b-H)])
   else:free.extend([(x,y+H,a,b-H),(x+W,y,a-W,H)])
   free=[f for f in free if f[2]>0 and f[3]>0];layout[m]=(x+pad,y+pad,w,h)
  return layout
 for scale in np.linspace(size/3072,.10,35):
  layout=pack(float(scale))
  if layout:break
 else:raise RuntimeError('Atlas cannot be packed')
 RGB=Image.new('RGB',(size,size));ORM=Image.new('RGB',(size,size),(255,230,0))
 for m,(x,y,w,h) in layout.items():
  im,rough,metal,_=source[m];rep=extent[m][1]-extent[m][0]
  ar=np.tile(np.array(im.resize((w,h),Image.Resampling.LANCZOS)),(rep[1],rep[0],1))
  ar=np.pad(ar,((pad,pad),(pad,pad),(0,0)),mode='edge');RGB.paste(Image.fromarray(ar),(x-pad,y-pad))
  ORM.paste((255,round(rough*255),round(metal*255)),(x-pad,y-pad,x-pad+ar.shape[1],y-pad+ar.shape[0]))
 for im,name in [(RGB,'albedo'),(ORM,'orm')]:im.save(DEST/f'explorer_{tier}_{name}.png',optimize=True)
 return layout,extent
HEAD_GROUPS={1,2,18,20,21,22,23,24,25}
stats={}
for tier,size in [('low',1024),('medium',2048),('high',4096)]:
 g,b=read_glb(ROOT/f'{tier}.glb');r=Reader(g,b);o=Writer();out=o.g;layout,extent=atlas(r,size,tier)
 skin=g['skins'][0];parent={c:i for i,n in enumerate(g['nodes']) for c in n.get('children',[])}
 keep=set(skin['joints'])
 for i in list(keep):
  while i in parent:i=parent[i];keep.add(i)
 root=g['scenes'][g.get('scene',0)]['nodes'][0];assert root in keep
 remap={idx:i for i,idx in enumerate(sorted(keep))};nodes=[]
 for i in sorted(keep):
  n=copy.deepcopy(g['nodes'][i]);n['children']=[remap[c] for c in n.get('children',[]) if c in keep]
  if not n['children']:n.pop('children')
  nodes.append(n)
 def copy_acc(i):
  a=g['accessors'][i];return o.acc(r.acc(i),a['type'],a['componentType'],bounds='min' in a)
 out.update(nodes=nodes,scenes=[{'nodes':[remap[root]]}],scene=0,skins=[{'name':'ExplorerRig','joints':[remap[i] for i in skin['joints']],'inverseBindMatrices':copy_acc(skin['inverseBindMatrices'])}],animations=[])
 if 'skeleton' in skin:out['skins'][0]['skeleton']=remap[skin['skeleton']]
 for a in g['animations']:
  a=copy.deepcopy(a)
  for s in a['samplers']:s['input']=copy_acc(s['input']);s['output']=copy_acc(s['output'])
  for ch in a['channels']:ch['target']['node']=remap[ch['target']['node']]
  out['animations'] .append(a)
 out.update(images=[{'uri':f'explorer_{tier}_albedo.png'},{'uri':f'explorer_{tier}_orm.png'}],samplers=[{'magFilter':9729,'minFilter':9987,'wrapS':33071,'wrapT':33071}],textures=[{'sampler':0,'source':0},{'sampler':0,'source':1}],materials=[{'name':'ExplorerAtlas','doubleSided':True,'pbrMetallicRoughness':{'baseColorTexture':{'index':0},'metallicRoughnessTexture':{'index':1},'metallicFactor':1,'roughnessFactor':1}}],meshes=[])
 counts={}
 for name,head in [('Body',False),('HeadAndHood',True)]:
  data={k:[] for k in ['POSITION','NORMAL','TEXCOORD_0','JOINTS_0','WEIGHTS_0']};ii=[];offset=0
  for n in g['nodes']:
   if 'mesh' not in n or (int(n['name'][:2]) in HEAD_GROUPS)!=head:continue
   assert not any(k in n for k in ['translation','matrix','rotation','scale'])
   for p in g['meshes'][n['mesh']]['primitives']:
    at=p['attributes'];m=p['material'];x,y,w,h=layout[m];lo,_=extent[m]
    P=r.acc(at['POSITION']);N=r.acc(at['NORMAL']);J=r.acc(at['JOINTS_0']);W=r.acc(at['WEIGHTS_0']).astype(np.float32);assert np.min(W.sum(1))>.99
    UV=r.acc(at['TEXCOORD_0']) if 'TEXCOORD_0'in at else np.full((len(P),2),.5,dtype=np.float32)
    UV=(UV-lo)*np.array([w,h])+np.array([x,y]);UV/=size
    for k,a in zip(data,[P,N,UV,J,W/W.sum(1,keepdims=True)]):data[k].append(a)
    ii.append(r.acc(p['indices']).reshape(-1).astype(np.uint32)+offset);offset+=len(P)
  attrs={k:o.acc(np.concatenate(v),typ,ct,34962,bounds=k=='POSITION') for (k,v),(typ,ct) in zip(data.items(),[('VEC3',5126),('VEC3',5126),('VEC2',5126),('VEC4',5123),('VEC4',5126)])}
  indices=np.concatenate(ii);counts[name]=len(indices)//3
  out['meshes'].append({'name':name,'primitives':[{'attributes':attrs,'indices':o.acc(indices,'SCALAR',5125,34963),'material':0}]})
  nodes[remap[root]].setdefault('children',[]).append(len(nodes));nodes.append({'name':name,'mesh':len(out['meshes'])-1,'skin':0})
 path=DEST/f'explorer_{tier}.glb';o.save(path)
 stats[tier]={'triangles':sum(counts.values()),'body_triangles':counts['Body'],'head_triangles':counts['HeadAndHood'],'surfaces':2,'bones':len(skin['joints']),'atlas_size':size,'animations':[a['name'] for a in out['animations']],'glb_bytes':path.stat().st_size,'sha256':hashlib.sha256(path.read_bytes()).hexdigest()}
 print(tier,stats[tier],flush=True)
(DEST/'asset_stats.json').write_text(json.dumps(stats,indent=2)+'\n')
