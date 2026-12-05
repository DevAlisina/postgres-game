"""Postgres — three original, non-functional game prop shells (glTF 2.0).
Run with Python 3, NumPy and Pillow. Geometry and baked textures are deterministic.
No interior, assembly, or operational parts; all shapes are authored for the game.
"""
from pathlib import Path
from math import pi, sin, cos
import io, json, struct, random
import numpy as np
from PIL import Image, ImageDraw, ImageFont

OUT=Path(__file__).resolve().parent
MODELS=OUT/'models'
MODELS.mkdir(exist_ok=True)
TAU=2*pi
# Colors follow the Sector 07 olive, aged teal, ochre and graphite palette.
PALETTE={
    'olive':((77,89,72),.23,.70),
    'graphite':((46,52,52),.62,.57),
    'steel':((116,126,124),.73,.48),
    'ochre':((187,134,61),.19,.62),
    'ivory':((184,180,150),.19,.65),
    'teal':((50,91,85),.24,.67),
    'rubber':((30,36,35),.05,.90),
    'amber_panel':((208,161,86),.18,.58),
    'g07':((77,89,72),.23,.70),
    'fb12':((63,67,64),.30,.65),
    'sm08':((50,91,85),.24,.67),
}
LABELS={'g07':('G-07','FRAG', 'SECTOR 07'), 'fb12':('FB-12','FLASH','SECTOR 07'), 'sm08':('SM-08','SMOKE','SECTOR 07')}
def font(size):
    try:
        return ImageFont.truetype('DejaVuSansMono-Bold.ttf',size)
    except OSError:
        return ImageFont.load_default(size=size)
def baked_texture(key):
    rgb,metal,rough=PALETTE[key]
    n=256 if key in LABELS else 96
    seed=1712+sum(i*ord(c) for i,c in enumerate(key,1))
    rng=np.random.default_rng(seed);rr=random.Random(seed)
    y,x=np.mgrid[:n,:n]
    broad=3*np.sin(x*.056+y*.043)+2*np.cos(y*.092-x*.044)
    noise=rng.normal(0,2.4,(n,n))+broad
    if key in ['steel','graphite']:noise+=1.9*np.cos(y*2.8)
    arr=np.clip(np.asarray(rgb)[None,None,:]+noise[:,:,None],0,255).astype('uint8')
    img=Image.fromarray(arr,'RGB');d=ImageDraw.Draw(img)
    if key in LABELS:
        # UV space is the outside only. Distressed paint stripes and fictional
        # inventory markings are part of the albedo, not separate decals.
        stripe={'g07':(147,117,62),'fb12':(188,143,66),'sm08':(169,176,155)}[key]
        d.rectangle((0,17,n,31),fill=stripe)
        d.rectangle((0,223,n,228),fill=tuple(int(v*.75) for v in stripe))
        for center in (64,192):
            name,desc,serial=LABELS[key]
            col=(225,218,188)
            d.text((center,78),name,font=font(25),fill=col,anchor='mm')
            d.line((center-27,94,center+27,94),fill=col,width=1)
            d.text((center,117),desc,font=font(15),fill=col,anchor='mm')
            d.text((center,143),serial,font=font(10),fill=col,anchor='mm')
            d.text((center,166),'PG // 26',font=font(10),fill=(170,169,145),anchor='mm')
    if key in LABELS:
        # Broken, non-uniform paint flecks and edge wear, kept away from the
        # main lettering so it remains recognizable on small screens.
        for _ in range(42):
            xx,yy=rr.randrange(n),rr.choice([rr.randrange(0,40),rr.randrange(205,256),rr.randrange(40,205)])
            ww=rr.randrange(1,5)
            col=tuple(max(0,min(255,c+rr.randrange(-25,35))) for c in rgb)
            d.line((xx,yy,min(n-1,xx+ww),min(n-1,yy+rr.randrange(-2,3))),fill=col,width=1)
        if key=='fb12':
            for center in (0,128,256):
                d.rounded_rectangle((center-11,43,center+11,207),radius=5,fill=(49,53,51),outline=(94,100,92),width=2)
                d.line((center,60,center,190),fill=(114,120,109),width=2)
        if key=='sm08':
            for center in (0,128,256):
                for yy in range(53,201,16):
                    d.line((center-7,yy,center+7,yy),fill=(128,145,131),width=1)
    for i in range(n//2):
        xx,yy=rr.randrange(n),rr.randrange(n)
        length=rr.randrange(1,8)
        delta=rr.choice([-18,-12,16,29])
        col=tuple(max(0,min(255,c+delta)) for c in rgb)
        d.line((xx,yy,min(n-1,xx+length),min(n-1,yy+rr.randrange(-1,3))),fill=col,width=1)
    for i in range(n//12):
        xx,yy=rr.randrange(n),rr.randrange(n)
        d.point((xx,yy),fill=(110,91,66) if key!='rubber' else (52,52,50))
    f=io.BytesIO();img.save(f,'JPEG',quality=82,optimize=True)
    return f.getvalue()

def profile_mesh(profile,segments=48,radial=None):
    """Closed exterior of revolution. Y is up, UV seam is duplicated."""
    p=[];uv=[];faces=[]
    ymin,ymax=profile[0][1],profile[-1][1]
    for j,(radius,y) in enumerate(profile):
        for i in range(segments+1):
            a=TAU*i/segments
            r=radius*(radial(a,j,len(profile)) if radial else 1)
            p.append((r*cos(a),y,r*sin(a)))
            uv.append((1-i/segments,1-(y-ymin)/(ymax-ymin)))
    for j in range(len(profile)-1):
        for i in range(segments):
            a=j*(segments+1)+i;b=a+segments+1
            faces.extend([(a,b,b+1),(a,b+1,a+1)])
    p=np.array(p,dtype=np.float32);faces=np.array(faces,dtype=np.uint16)
    # Remove zero-area pole faces and compute continuous area-weighted normals.
    d1=p[faces[:,1]]-p[faces[:,0]];d2=p[faces[:,2]]-p[faces[:,0]]
    cross=np.cross(d1,d2);keep=np.linalg.norm(cross,axis=1)>1e-10
    faces=faces[keep];cross=cross[keep]
    norms=np.zeros_like(p)
    for k in range(3):np.add.at(norms,faces[:,k],cross)
    for j in range(len(profile)):
        a=j*(segments+1);b=a+segments
        combined=norms[a]+norms[b]
        norms[a]=norms[b]=combined
        if profile[j][0]==0:
            norms[a:b+1]=[0,-1 if j==0 else 1,0]
    norms/=np.maximum(np.linalg.norm(norms,axis=1)[:,None],1e-9)
    return p,norms,np.array(uv,np.float32),faces.flatten()

class Asset:
    def __init__(self,name):
        self.name=name;self.data=bytearray();self.matmap={};self.points=[];self.tris=0
        self.doc={'asset':{'version':'2.0','generator':'Postgres equipment workshop'},'scene':0,
                  'scenes':[{'name':name,'nodes':[]}],'nodes':[],'meshes':[],'accessors':[],
                  'bufferViews':[],'materials':[],'textures':[],'images':[],
                  'samplers':[{'magFilter':9729,'minFilter':9987,'wrapS':10497,'wrapT':33071}]}
    def bv(self,raw,target=None):
        self.data.extend(b'\0'*(-len(self.data)%4));off=len(self.data);self.data.extend(raw)
        b={'buffer':0,'byteOffset':off,'byteLength':len(raw)}
        if target:b['target']=target
        self.doc['bufferViews'].append(b);return len(self.doc['bufferViews'])-1
    def acc(self,a,kind,component,target):
        arr=np.array(a,dtype='<f4' if component==5126 else '<u2')
        d={'bufferView':self.bv(arr.tobytes(),target),'componentType':component,'count':len(arr),'type':kind}
        if kind=='VEC3':d.update(min=arr.min(0).tolist(),max=arr.max(0).tolist())
        self.doc['accessors'].append(d);return len(self.doc['accessors'])-1
    def mat(self,k):
        if k in self.matmap:return self.matmap[k]
        rgb,metal,rough=PALETTE[k];idx=len(self.doc['images'])
        self.doc['images'].append({'name':k+' baked wear','mimeType':'image/jpeg','bufferView':self.bv(baked_texture(k))})
        self.doc['textures'].append({'sampler':0,'source':idx})
        self.doc['materials'].append({'name':k,'pbrMetallicRoughness':{'baseColorTexture':{'index':idx},'metallicFactor':metal,'roughnessFactor':rough}})
        self.matmap[k]=idx;return idx
    def mesh(self,name,mat,geo):
        p,n,u,i=geo
        self.points.append(p);self.tris+=len(i)//3
        primitive={'attributes':{'POSITION':self.acc(p,'VEC3',5126,34962),'NORMAL':self.acc(n,'VEC3',5126,34962),'TEXCOORD_0':self.acc(u,'VEC2',5126,34962)},'indices':self.acc(i,'SCALAR',5123,34963),'material':self.mat(mat)}
        self.doc['meshes'].append({'name':name,'primitives':[primitive]})
        self.doc['scenes'][0]['nodes'].append(len(self.doc['nodes']))
        self.doc['nodes'].append({'name':name,'mesh':len(self.doc['meshes'])-1})
    def shell(self,name,mat,profile,segments=48,radial=None):
        self.mesh(name,mat,profile_mesh(profile,segments,radial))
    def band(self,name,mat,r,lo,hi,seg=48,bevel=.001):
        # Closed decorative exterior collar.
        self.shell(name,mat,[(0,lo),(r-bevel,lo),(r,lo+bevel),(r,hi-bevel),(r-bevel,hi),(0,hi)],seg)
    def finish(self,index,slug,title):
        self.data.extend(b'\0'*(-len(self.data)%4))
        self.doc['buffers']=[{'byteLength':len(self.data)}]
        js=json.dumps(self.doc,separators=(',',':')).encode();js+=b' '*(-len(js)%4)
        file=MODELS/f'{index}_{slug}.glb'
        file.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(js)+len(self.data))+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(self.data),b'BIN\0')+self.data)
        pts=np.concatenate(self.points);extent=np.ptp(pts,axis=0)
        print(file.name,self.tris,'triangles',file.stat().st_size,'bytes')
        return {'name':f'{index} · {title}','category':'Character equipment','dimensions':[round(float(e),4) for e in extent],'path':f'res://preview/equipment/models/{file.name}'}

entries=[]
# G-07: rounded cast housing with a geometric broad shoulder, graphite
# end cap and raised exterior ribs. Fictional, sealed decorative prop.
a=Asset('G-07 / Fragmentation prop')
a.shell('Rounded cast housing','g07',[(0,0),(.037,0),(.047,.008),(.056,.023),(.058,.030),(.061,.040),(.063,.047),(.063,.074),(.061,.083),(.057,.096),(.047,.115),(.033,.128),(.022,.132),(0,.132)],64,
        lambda angle,j,n:1-.040*(1-cos(8*angle)) if 2<=j<=10 else 1)
a.band('Lower protective rim','graphite',.047,.005,.015,48,.002)
a.band('Shoulder accent','olive',.038,.117,.125,48,.002)
a.shell('Sealed outer cap','graphite',[(0,.125),(.032,.125),(.034,.129),(.032,.144),(.025,.149),(0,.149)],32)
a.band('Decorative ochre collar','ochre',.033,.131,.135,32,.0008)
a.shell('Beveled cap badge','steel',[(0,.149),(.018,.149),(.019,.151),(.017,.153),(0,.153)],24)
entries.append(a.finish(151,'g07_grenade','G-07 Grenade'))

# FB-12: compact faceted cylindrical housing, contrasting ochre
# identification stripe, shallow solid panels (not holes or vents).
a=Asset('FB-12 / Flash prop')
def faceted(angle,j,n):
    # Twelve broad machined-looking faces with softened corners.
    sector=TAU/12
    q=(angle+sector/2)%sector-sector/2
    return .96/cos(q)
a.shell('Faceted housing','fb12',[(0,.013),(.044,.013),(.049,.019),(.049,.133),(.043,.14),(0,.14)],48,faceted)
a.band('Bottom graphite bumper','graphite',.054,0,.025,48,.004)
a.band('Bottom ochre accent','ochre',.050,.024,.030,48,.001)
a.band('Upper protective rim','steel',.054,.131,.151,48,.003)
a.band('Upper amber accent','ochre',.052,.123,.131,48,.0015)
a.shell('Closed top silhouette','graphite',[(0,.148),(.046,.148),(.046,.158),(.038,.167),(.030,.168),(0,.168)],32)
a.band('Solid identification badge','ivory',.024,.168,.171,24,.0008)
entries.append(a.finish(152,'fb12_flashbang','FB-12 Flashbang'))

# SM-08: broad industrial canister silhouette, sage/teal weathered
# enamel, ivory markings and rolled solid protective ends.
a=Asset('SM-08 / Smoke prop')
a.shell('Enamel canister shell','sm08',[(0,.009),(.052,.009),(.057,.015),(.057,.155),(.052,.164),(0,.164)],64)
a.band('Rolled bottom edge','graphite',.060,0,.018,64,.003)
a.band('Sage lower marking','ivory',.058,.020,.027,64,.001)
a.band('Rolled upper edge','steel',.060,.152,.171,64,.003)
a.band('Sage upper marking','ivory',.058,.143,.150,64,.001)
a.shell('Closed dished cap','graphite',[(0,.162),(.053,.162),(.052,.173),(.041,.178),(.028,.179),(0,.179)],48)
a.band('Cap enamel medallion','teal',.031,.177,.183,32,.002)
entries.append(a.finish(153,'sm08_smoke','SM-08 Smoke Grenade'))
(OUT/'catalog.json').write_text(json.dumps(entries,indent=2,ensure_ascii=False)+'\n')
