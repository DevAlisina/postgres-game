"""Sector 07 — original, reproducible apartment preview assets (meters, Y up).
Run: python generate.py    Requires Python 3, Pillow and NumPy.
"""
import json, math, struct, io, random, pathlib
import numpy as np
from PIL import Image, ImageDraw
OUT=pathlib.Path(__file__).resolve().parents[2]/'game'/'block12'
MODELS=OUT/'models'; MODELS.mkdir(exist_ok=True)
TAU=math.tau

# Worn, retro-industrial domestic finishes. Base color textures are baked, not
# dependent on engine-specific procedural shaders.
PALETTE={
 'teal':((47,79,78),'enamel',.64,.54), 'sage':((105,121,104),'enamel',.32,.62),
 'ivory':((184,172,140),'enamel',.12,.64), 'dark':((43,47,48),'metal',.65,.65),
 'steel':((121,132,131),'metal',.78,.46), 'brass':((158,111,52),'metal',.75,.52),
 'wood':((112,67,42),'wood',.0,.76), 'walnut':((66,44,33),'wood',.0,.74),
 'vinyl':((80,99,89),'fabric',.0,.82), 'rustcloth':((130,68,43),'fabric',.0,.91),
 'linen':((172,157,128),'fabric',.0,.9), 'blanket':((64,82,100),'fabric',.0,.91),
 'rubber':((27,29,28),'rubber',.0,.88), 'glass':((26,48,50),'glass',.22,.23),
 'ceramic':((185,184,161),'ceramic',.0,.36), 'black':((24,28,30),'rubber',.0,.72),
 'paper':((177,160,112),'paper',.0,.89), 'bookred':((115,54,39),'fabric',.0,.85),
 'bookblue':((57,83,104),'fabric',.0,.85), 'bookgreen':((82,98,51),'fabric',.0,.85),
 'cyan':((43,174,157),'glow',.0,.36), 'amber':((231,141,49),'glow',.0,.38),
 'red':((165,45,32),'glow',.0,.48), 'warm':((247,199,118),'glow',.0,.4),
 'screen':((22,62,57),'scan',.16,.3), 'tile':((111,114,103),'tile',.0,.65)
}
def tex(key):
    rgb,kind,_,_=PALETTE[key]; n=96
    seed=sum((i+1)*ord(c) for i,c in enumerate(key))+77
    rng=np.random.default_rng(seed); y,x=np.mgrid[0:n,0:n]
    noise=rng.normal(0,4,(n,n)); broad=2.1*np.sin(x*.12+y*.09)+2.5*np.cos(y*.15-x*.08)
    if kind=='wood':
        grain=np.sin(x*.19+1.3*np.sin(y*.072)+.8*np.cos(y*.17+x*.05))
        noise+=8*grain+5*np.sin(x*.83+np.sin(y*.17)) + 4*np.cos(x*.45+y*.014)
    elif kind=='fabric':
        noise+=3*np.where(x%3==0,-1,1)+3*np.where(y%3==0,-1,1)+np.cos(x*1.7+y*1.7)*2
    elif kind=='metal': noise+=2*np.cos(y*2.9)+broad
    elif kind=='enamel': noise+=broad*1.6
    elif kind=='scan': noise+=np.where(y%3==0,-8,2)+np.cos(x*.2)*2
    elif kind=='tile': noise+=np.where((x%32<2)|(y%32<2),-24,3)
    elif kind=='glow': noise*=.2
    elif kind=='glass': noise*=.5
    else: noise+=broad*.7
    arr=np.clip(np.array(rgb)[None,None,:]+noise[:,:,None],0,255).astype('uint8')
    im=Image.fromarray(arr,'RGB'); d=ImageDraw.Draw(im)
    if kind in ('enamel','metal','wood'):
        # Distressed finish: scattered chips and hairline scuffs.
        rr=random.Random(seed)
        for i in range(24):
            xx,yy=rr.randrange(96),rr.randrange(96)
            ln=rr.randrange(1,6)
            shade=tuple(max(0,min(255,c+rr.choice([-20,20]))) for c in rgb)
            d.line((xx,yy,xx+ln,yy+rr.randrange(-1,2)),fill=shade,width=1)
        if kind=='enamel':
            for i in range(12):
                xx,yy=rr.randrange(96),rr.randrange(96)
                d.point((xx,yy),fill=(89,68,48))
    out=io.BytesIO(); im.save(out,'JPEG',quality=79,optimize=True)
    return out.getvalue()
TEXTURES={k:tex(k) for k in PALETTE}

# normalized parametric surface generator with correctly wound triangles and UVs.
def box(r=.035):
    p=[];norm=[];uv=[];idx=[]
    faces=[((1,0,0),(0,0,-1),(0,1,0)),((-1,0,0),(0,0,1),(0,1,0)),
           ((0,1,0),(1,0,0),(0,0,-1)),((0,-1,0),(1,0,0),(0,0,1)),
           ((0,0,1),(1,0,0),(0,1,0)),((0,0,-1),(-1,0,0),(0,1,0))]
    steps=[-.5,-.5+r*.293,-.5+r,.5-r,.5-r*.293,.5] if r else [-.5,.5]
    for N,U,V in faces:
        N,U,V=map(np.array,(N,U,V)); k=len(p);n=len(steps)
        for v in steps:
            for u in steps:
                a=N*.5+U*u+V*v
                if r:
                    c=np.clip(a,-.5+r,.5-r); delta=a-c; nn=delta/np.linalg.norm(delta); a=c+nn*r
                else: nn=N
                p.append(a);norm.append(nn);uv.append((u+.5,v+.5))
        for j in range(n-1):
            for i in range(n-1):
                a=k+j*n+i;idx.extend((a,a+1,a+n+1,a,a+n+1,a+n))
    return p,norm,uv,idx
def lathe(profile,seg=24):
    # profile travels bottom-to-top on outside, then optionally back through inside.
    p=[];n=[];uv=[];idx=[]
    for j,(r,y) in enumerate(profile):
        pr,py=profile[max(0,j-1)]; nr,ny=profile[min(len(profile)-1,j+1)]
        dy=ny-py; dr=nr-pr; l=math.hypot(dy,dr) or 1
        for i in range(seg+1):
            a=TAU*i/seg; c,s=math.cos(a),math.sin(a)
            p.append((r*c,y,r*s)); n.append((dy*c/l,-dr/l,dy*s/l));uv.append((i/seg,j/(len(profile)-1)))
    for j in range(len(profile)-1):
        for i in range(seg):
            a=j*(seg+1)+i;b=a+seg+1
            idx.extend((a,b,b+1,a,b+1,a+1))
    return p,n,uv,idx
def torus(R=.38,r=.12,seg=32,sides=10):
    p=[];n=[];uv=[];idx=[]
    for i in range(seg+1):
        a=TAU*i/seg; ca,sa=math.cos(a),math.sin(a)
        for j in range(sides+1):
            b=TAU*j/sides; cb,sb=math.cos(b),math.sin(b)
            p.append(((R+r*cb)*ca,r*sb,(R+r*cb)*sa))
            n.append((cb*ca,sb,cb*sa));uv.append((i/seg,j/sides))
    for i in range(seg):
        for j in range(sides):
            a=i*(sides+1)+j;b=a+sides+1
            idx.extend((a,a+1,b+1,a,b+1,b))
    return p,n,uv,idx
GEO={'box':box(0),'bevel':box(.045),'soft':box(.14),
     'cyl':lathe([(0,-.5),(.48,-.5),(.5,-.465),(.5,.465),(.48,.5),(0,.5)]),
     'disc':lathe([(0,-.5),(.5,-.5),(.5,.5),(0,.5)],32),
     'ring':torus(),'thinring':torus(.45,.05),
     'bowl':lathe([(0,-.5),(.22,-.5),(.36,-.29),(.48,.07),(.5,.35),(.48,.5),(.40,.5),(.39,.31),(.33,.0),(.19,-.2),(0,-.2)],32),
     'shade':lathe([(.50,-.5),(.50,-.46),(.31,.48),(.30,.5),(.27,.5),(.27,.46),(.46,-.46),(.46,-.5),(.50,-.5)],32),
     'bulb':lathe([(0,-.5),(.25,-.46),(.27,-.22),(.48,-.05),(.5,.2),(.38,.42),(.0,.5)],24),
     'knob':lathe([(0,-.5),(.4,-.5),(.46,-.3),(.5,.22),(.42,.5),(0,.5)],16)}
def quat(rx=0,ry=0,rz=0):
    x,y,z=[math.radians(v)/2 for v in (rx,ry,rz)]
    a,b,c=math.cos(x),math.cos(y),math.cos(z); s,t,u=math.sin(x),math.sin(y),math.sin(z)
    return [s*b*c-a*t*u,a*t*c+s*b*u,a*b*u-s*t*c,a*b*c+s*t*u]
class Asset:
    def __init__(self,name):
        self.name=name; self.data=bytearray(); self.parts=[];self.meshmap={};self.geomap={};self.matmap={}
        self.doc={'asset':{'version':'2.0','generator':'Sector 07 Apartment Workshop'},'scene':0,'scenes':[{'name':name,'nodes':[]}], 'nodes':[],'meshes':[],'accessors':[],'bufferViews':[],'materials':[],'textures':[],'images':[],'samplers':[{'magFilter':9729,'minFilter':9987,'wrapS':10497,'wrapT':10497}]}
    def bv(self,raw,target=None):
        self.data.extend(b'\0'*(-len(self.data)%4)); off=len(self.data);self.data.extend(raw)
        b={'buffer':0,'byteOffset':off,'byteLength':len(raw)}
        if target:b['target']=target
        self.doc['bufferViews'].append(b);return len(self.doc['bufferViews'])-1
    def acc(self,a,kind,component,target):
        arr=np.array(a,dtype='<f4' if component==5126 else '<u2'); v=self.bv(arr.tobytes(),target)
        d={'bufferView':v,'componentType':component,'count':len(arr),'type':kind}
        if kind=='VEC3':d.update(min=arr.min(0).tolist(),max=arr.max(0).tolist())
        self.doc['accessors'].append(d);return len(self.doc['accessors'])-1
    def mat(self,k):
        if k in self.matmap:return self.matmap[k]
        rgb,kind,m,r=PALETTE[k]; bv=self.bv(TEXTURES[k])
        ii=len(self.doc['images']);self.doc['images'].append({'name':k+' baked finish','mimeType':'image/jpeg','bufferView':bv})
        ti=len(self.doc['textures']);self.doc['textures'].append({'sampler':0,'source':ii})
        mat={'name':k,'pbrMetallicRoughness':{'baseColorTexture':{'index':ti},'metallicFactor':m,'roughnessFactor':r}}
        if kind=='glow':
            mat['emissiveFactor']=[(c/255)**2.2*.85 for c in rgb]
        self.matmap[k]=len(self.doc['materials']);self.doc['materials'].append(mat);return self.matmap[k]
    def mesh(self,shape,m):
        key=(shape,m)
        if key in self.meshmap:return self.meshmap[key]
        if shape not in self.geomap:
            p,n,u,i=GEO[shape]; self.geomap[shape]={'attributes':{'POSITION':self.acc(p,'VEC3',5126,34962),'NORMAL':self.acc(n,'VEC3',5126,34962),'TEXCOORD_0':self.acc(u,'VEC2',5126,34962)},'indices':self.acc(i,'SCALAR',5123,34963)}
        a={**self.geomap[shape],'material':self.mat(m)}
        self.meshmap[key]=len(self.doc['meshes']); self.doc['meshes'].append({'name':shape+' '+m,'primitives':[a]});return self.meshmap[key]
    def add(self,name,m,x,y,z,w,h,d,shape='bevel',rot=(0,0,0)):
        node={'name':name,'mesh':self.mesh(shape,m),'translation':[x,y,z],'scale':[w,h,d]}
        if any(rot):node['rotation']=quat(*rot)
        self.doc['scenes'][0]['nodes'].append(len(self.doc['nodes']));self.doc['nodes'].append(node)
        return self
    def b(self,name,m,x,y,z,w,h,d,**kw):return self.add(name,m,x,y,z,w,h,d,**kw)
    def c(self,name,m,x,y,z,w,h,d=None,**kw):return self.add(name,m,x,y,z,w,h,w if d is None else d,shape='cyl',**kw)
    def frontdisc(self,name,m,x,y,z,dia,depth=.02):return self.c(name,m,x,y,z,dia,depth,rot=(90,0,0))
    def feet(self,x,z,y=.085,d=.065,m='dark'):
        for a in [-1,1]:
            for b in [-1,1]:self.c('Foot',m,a*x,y,b*z,d,y*2)
    def screws(self,x,y,z,dx,dy,m='brass'):
        for a in [-1,1]:
            for b in [-1,1]:self.frontdisc('Slotted fastener',m,x+a*dx,y+b*dy,z,.018,.008)
    def vents(self,x,y,z,n=7,w=.18,space=.035,m='black'):
        for i in range(n):self.b('Cooling louver',m,x,y+(i-(n-1)/2)*space,z,w,.012,.013,shape='box')
    def panel(self,x,y,z,w,h,style='teal'):
        self.b('Control panel frame','dark',x,y,z,w,h,.034)
        self.b('Panel fascia',style,x,y,z+.019,w-.018,h-.018,.012)
        self.screws(x,y,z+.029,w*.42,h*.33)
    def handle(self,x,y,z,w=.25,vertical=False,m='brass'):
        if vertical:
            self.b('Pull grip',m,x,y,z+.027,.025,w,.033)
            for k in [-1,1]:self.b('Grip mount','dark',x,y+k*(w/2-.025),z,.04,.04,.06)
        else:
            self.b('Pull grip',m,x,y,z+.027,w,.024,.032)
            for k in [-1,1]:self.b('Grip mount','dark',x+k*(w/2-.025),y,z,.04,.036,.06)
    def finish(self,index,slug,title):
        self.data.extend(b'\0'*(-len(self.data)%4));self.doc['buffers']=[{'byteLength':len(self.data)}]
        js=json.dumps(self.doc,separators=(',',':')).encode();js+=b' '*(-len(js)%4)
        out=struct.pack('<4sII',b'glTF',2,12+8+len(js)+8+len(self.data))+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(self.data),b'BIN\0')+self.data
        path=MODELS/f'{index:03d}_{slug}.glb';path.write_bytes(out)
        mins=np.full(3,np.inf);maxs=-mins
        for node in self.doc['nodes']:
            x,y,z,w=node.get('rotation',[0,0,0,1]);R=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
            shape=self.doc['meshes'][node['mesh']]['name'].split()[0]
            pts=(np.array(GEO[shape][0])*node['scale'])@R.T+node['translation']
            mins=np.minimum(mins,pts.min(0));maxs=np.maximum(maxs,pts.max(0))
        return {'name':f'{index} · {title}','category':'NEW · Apartment interiors','dimensions':np.round(maxs-mins,3).tolist(),'path':f'res://game/block12/models/{path.name}'}

entries=[]
def done(a,i,slug,title):entries.append(a.finish(i,slug,title))
# 132: upholstered couch: exposed frame, stitched cushions, brass feet.
a=Asset('Vinyl sofa / S-07');a.feet(.83,.32,.10,.085,'brass')
a.b('Welded underframe','dark',0,.18,0,2.01,.16,.82)
a.b('Seat deck','walnut',0,.31,0,2.08,.17,.86)
a.b('Back structure','teal',0,.64,-.36,2.05,.69,.16)
for x in [-.65,0,.65]:
    a.b('Padded seat','vinyl',x,.48,.045,.63,.25,.72,shape='soft')
    a.b('Seat welt','dark',x,.45,.41,.60,.025,.018,shape='soft')
    a.b('Back cushion','vinyl',x,.77,-.245,.63,.55,.23,shape='soft',rot=(-8,0,0))
    for z in [-.10,.10]:
        a.b('Upholstery stitch line','rubber',x,.614,z,.54,.004,.008)
for x in [-1.00,1.00]:
    a.b('Arm frame','teal',x,.50,0,.18,.56,.89)
    a.b('Padded armrest','walnut',x,.78,.015,.22,.105,.88,shape='soft')
    a.b('Arm accent','brass',x,.55,.453,.10,.26,.018)
done(a,132,'vinyl_sofa','S-07 vinyl sofa')
# 133 armchair
a=Asset('Recliner / industrial armchair');a.feet(.27,.29,.12,.075,'brass')
a.b('Seat carrier','teal',0,.29,0,.78,.18,.79)
a.b('Seat cushion','rustcloth',0,.44,.03,.64,.22,.72,shape='soft')
a.b('Reclined spine','walnut',0,.75,-.35,.70,.78,.16,rot=(-12,0,0))
a.b('Padded back','rustcloth',0,.77,-.24,.65,.64,.23,shape='soft',rot=(-12,0,0))
for x in [-.39,.39]:
    a.b('Side support','dark',x,.46,.0,.09,.52,.72)
    a.b('Arm pad','walnut',x,.71,.02,.16,.10,.8,shape='soft')
    a.frontdisc('Pivot cap','brass',x,.39,.37,.08)
done(a,133,'armchair','Reclining club chair')
# 134 coffee table
a=Asset('Low service table');a.feet(.48,.24,.19,.055)
a.b('Tray top','walnut',0,.43,0,1.18,.09,.62,shape='soft')
a.b('Inset tabletop','wood',0,.48,0,1.10,.025,.54)
a.b('Lower shelf','teal',0,.20,0,.94,.04,.46)
for x in [-.48,.48]:a.b('U-frame','dark',x,.23,0,.055,.38,.55)
for x in [-.54,.54]:
    a.b('Brass corner rail','brass',x,.477,0,.025,.014,.54)
done(a,134,'coffee_table','Low service table')
# 135 CRT
a=Asset('Home terminal television');a.feet(.28,.17,.035,.10)
a.b('CRT case','walnut',0,.35,-.025,.85,.64,.54,shape='soft')
a.b('Front fascia','teal',0,.36,.24,.79,.58,.062,shape='soft')
a.b('Screen gasket','black',-.10,.39,.283,.54,.43,.065,shape='soft')
a.b('Convex phosphor glass','screen',-.10,.39,.32,.49,.38,.07,shape='soft')
for i in range(5):
    a.b('Phosphor diagnostic trace','cyan',-.10,.30+i*.041,.357,.23+(.035*(i%3)),.008,.003,shape='box')
a.frontdisc('Channel dial','brass',.31,.47,.293,.105,.04)
a.frontdisc('Tuning center','rubber',.31,.47,.318,.052,.015)
a.frontdisc('Volume dial','dark',.31,.34,.297,.068,.034)
a.frontdisc('Standby lamp','amber',.32,.24,.286,.027,.006)
a.vents(.30,.15,.282,4,.10,.02)
for x in [-.26,-.12,.02,.16,.30]:
    a.b('Rear ventilation slot','black',x,.44,-.30,.082,.12,.014)
done(a,135,'crt_television','Home terminal CRT television')
# 136 radio
a=Asset('Apartment receiver');a.feet(.25,.11,.024,.065)
a.b('Receiver shell','walnut',0,.185,0,.64,.32,.27,shape='soft')
a.b('Front trim','brass',0,.185,.145,.60,.28,.025)
a.b('Speaker grille','dark',-.14,.18,.164,.29,.21,.021)
for i in range(7):
    for j in range(4):
        a.frontdisc('Perforated grille','black',-.25+i*.036,.116+j*.043,.177,.019,.004)
a.b('Frequency window','glass',.16,.25,.169,.26,.064,.025)
for i in range(10):
    a.b('Dial scale','amber' if i==6 else 'ivory',.052+i*.023,.25,.185,.004,.025 if i%2==0 else .012,.004)
a.frontdisc('Tuning knob','brass',.18,.13,.185,.089,.049)
a.frontdisc('Volume','dark',.29,.13,.184,.057,.035)
a.c('Antenna pivot','brass',-.22,.36,-.06,.045,.04)
a.c('Collapsible antenna','steel',-.16,.59,-.06,.016,.48,rot=(0,0,-15))
done(a,136,'radio_receiver','Analog radio receiver')
# 137 refrigerator
a=Asset('Refrigerator / thermal unit');a.feet(.25,.24,.055,.08)
a.b('Insulated shell','ivory',0,.94,0,.67,1.77,.66,shape='soft')
a.b('Door seals','rubber',0,1.03,.337,.64,1.52,.027)
a.b('Lower door','teal',0,.686,.371,.64,1.08,.09,shape='soft')
a.b('Freezer door','teal',0,1.49,.371,.64,.48,.09,shape='soft')
a.handle(-.22,1.07,.42,.29,True);a.handle(-.22,1.51,.42,.22,True)
a.panel(.085,1.65,.425,.28,.102,'dark')
a.b('Temperature display','screen',.085,1.65,.454,.15,.045,.008)
for i in range(3):a.b('Segment','cyan',.04+i*.045,1.65,.462,.023,.017,.005)
a.b('Kick plate','dark',0,.163,.351,.59,.13,.047)
a.vents(0,.16,.38,4,.43,.025)
for x in [-.27,.27]:a.b('Rear cooling cover','dark',x,.40,-.342,.065,.45,.022)
done(a,137,'refrigerator','Thermal refrigerator')
# 138 range
a=Asset('Electric cooking range');a.feet(.25,.25,.075,.085)
a.b('Oven housing','ivory',0,.49,0,.62,.82,.65)
a.b('Cooktop','dark',0,.925,0,.65,.066,.68)
for x in [-.16,.16]:
    for z in [-.17,.17]:
        a.c('Ceramic hob','black',x,.969,z,.245,.022)
        a.add('Heating coil','steel',x,.981,z,.21,.037,.21,shape='thinring')
        a.add('Inner coil','dark',x,.984,z,.12,.023,.12,shape='ring')
a.panel(0,.795,.34,.59,.155,'teal')
for i in range(4):
    x=-.22+i*.115;a.frontdisc('Temperature knob','brass',x,.80,.38,.067,.045)
    a.b('Knob index','ivory',x,.823,.405,.009,.024,.005)
a.frontdisc('Heat indicator','amber',.255,.8,.374,.022,.009)
a.b('Oven door','teal',0,.455,.355,.58,.49,.08)
a.b('Window trim','dark',0,.455,.403,.46,.29,.028)
a.b('Smoked oven glass','glass',0,.455,.425,.41,.24,.022,shape='soft')
a.handle(0,.66,.404,.46)
a.b('Utility drawer','dark',0,.19,.35,.56,.12,.075);a.handle(0,.19,.39,.24)
done(a,138,'cooking_range','Four-ring cooking range')
# 139 kitchen sink module
a=Asset('Sink base cabinet');a.feet(.49,.25,.075,.07)
a.b('Base casing','teal',0,.485,0,1.15,.82,.59)
a.b('Toe kick','dark',0,.13,.295,1.13,.14,.035)
for x in [-.285,.285]:
    a.b('Inset cabinet door','walnut',x,.50,.31,.54,.64,.054)
    a.b('Inset door frame','wood',x,.50,.342,.47,.57,.017)
    a.handle(x+(.17 if x<0 else -.17),.63,.36,.19,True)
# physically recessed basin, made of sides and a base, no solid cap.
a.b('Counter left','steel',-.435,.938,0,.29,.076,.65)
a.b('Counter right','steel',.435,.938,0,.29,.076,.65)
a.b('Counter front','steel',0,.938,.265,.58,.076,.12)
a.b('Counter rear','steel',0,.938,-.255,.58,.076,.14)
# Basin cutout in base cabinet top: dark opening with rim and shallow bottom above housing.
a.b('Sink bowl','dark',0,.901,0,.56,.026,.39)
a.b('Sink floor','steel',0,.917,0,.47,.014,.31)
a.c('Drain','dark',0,.928,0,.09,.013)
for i in range(4):a.b('Drain slit','black',-.024+i*.016,.938,0,.006,.005,.054)
a.c('Faucet foundation','brass',0,.996,-.24,.10,.045)
a.c('Faucet stem','steel',0,1.125,-.24,.040,.25)
a.c('Faucet spout','steel',0,1.245,-.15,.039,.19,rot=(90,0,0))
a.c('Faucet nozzle','brass',0,1.204,-.065,.046,.09)
for x in [-.14,.14]:a.c('Tap knob','brass',x,1.025,-.235,.065,.075)
done(a,139,'kitchen_sink','Integrated kitchen sink')
# 140 dining table
a=Asset('Dining table')
for x in [-.56,.56]:
    for z in [-.31,.31]:
        a.b('Tapered steel leg','dark',x,.37,z,.07,.74,.07,rot=(0,0,(-3 if x>0 else 3)))
        a.b('Leg collar','brass',x,.66,z,.095,.06,.095)
a.b('Table apron','teal',0,.69,0,1.20,.13,.66)
a.b('Solid timber top','walnut',0,.765,0,1.38,.09,.84,shape='soft')
for i in range(5):a.b('Timber slat','wood',0,.814,-.32+i*.16,1.29,.014,.155)
done(a,140,'dining_table','Apartment dining table')
# 141 chair
a=Asset('Dining chair')
for x in [-.19,.19]:
    for z in [-.19,.19]:
        a.c('Tubular steel leg','dark',x,.225,z,.037,.45,rot=(0,0,-4 if x>0 else 4))
a.b('Seat pan','teal',0,.458,0,.49,.08,.47)
a.b('Seat pad','rustcloth',0,.515,.015,.45,.096,.43,shape='soft')
for x in [-.18,.18]:a.c('Back support','dark',x,.69,-.195,.034,.43,rot=(-8,0,0))
a.b('Back panel','walnut',0,.88,-.226,.46,.25,.07,shape='soft',rot=(-8,0,0))
a.b('Back padding','vinyl',0,.88,-.180,.38,.17,.045,shape='soft',rot=(-8,0,0))
done(a,141,'dining_chair','Tubular dining chair')
# 142 bed
a=Asset('Single apartment bed');a.feet(.39,.88,.12,.085,'dark')
a.b('Bed frame','teal',0,.24,0,1.04,.20,2.08)
a.b('Mattress','linen',0,.43,0,.98,.24,1.99,shape='soft')
a.b('Mattress seam','walnut',0,.37,0,1.001,.025,2.0)
a.b('Headboard','walnut',0,.63,-1.0,1.08,.91,.11,shape='soft')
a.b('Headboard insert','vinyl',0,.76,-.929,.89,.47,.08,shape='soft')
a.b('Pillow','linen',0,.61,-.70,.65,.17,.43,shape='soft')
a.b('Bed cover','blanket',0,.57,.25,.99,.085,1.46,shape='soft')
for x in [-.35,.35]:
    a.b('Hanging bedcover','blanket',x,.46,.25,.30,.23,1.46,shape='soft')
a.b('Blanket foot stripe','rustcloth',0,.619,.77,.94,.009,.10)
a.b('Folded cover','blanket',0,.65,-.42,.98,.10,.18,shape='soft')
done(a,142,'single_bed','Single bed with bedding')
# 143 wardrobe
a=Asset('Domestic storage wardrobe');a.feet(.43,.22,.075,.08)
a.b('Wardrobe body','walnut',0,.98,0,1.07,1.82,.58)
a.b('Top crown','teal',0,1.91,0,1.13,.075,.63)
a.b('Lower drawer base','teal',0,.24,.30,1.01,.22,.055)
a.handle(0,.24,.335,.36)
for x in [-.26,.26]:
    a.b('Tall cabinet door','teal',x,1.11,.30,.50,1.47,.078)
    a.b('Inset timber panel','wood',x,1.12,.35,.40,1.27,.025)
    a.handle(x+(.16 if x<0 else -.16),1.02,.38,.27,True)
    for y in [.56,1.66]:a.b('Brass leaf hinge','brass',x+(-.235 if x<0 else .235),y,.359,.036,.12,.020)
done(a,143,'wardrobe','Twin-door wardrobe')
# 144 bedside cabinet
a=Asset('Nightstand');a.feet(.19,.17,.085,.055)
a.b('Cabinet body','teal',0,.39,0,.50,.56,.45)
a.b('Wooden top','walnut',0,.69,0,.55,.08,.50,shape='soft')
for y in [.25,.43,.59]:
    a.b('Drawer front','wood',0,y,.239,.46,.14,.034)
    a.handle(0,y,.26,.20)
done(a,144,'nightstand','Bedside drawer cabinet')
# 145 lamp
a=Asset('Adjustable domestic floor lamp')
a.c('Weighted foot','dark',0,.04,0,.36,.08)
a.c('Collar','brass',0,.103,0,.105,.075)
a.c('Stem','steel',0,.72,0,.039,1.20)
a.c('Stem grip','rubber',0,1.02,0,.065,.28)
a.c('Adjustment joint','brass',0,1.34,0,.105,.08)
a.c('Cantilever','steel',0,1.36,.18,.034,.40,rot=(90,0,0))
a.c('Socket','dark',0,1.31,.36,.078,.13)
a.add('Spun metal lampshade','teal',0,1.20,.36,.32,.22,.32,shape='shade')
a.add('Warm frosted bulb','warm',0,1.12,.36,.14,.18,.14,shape='bulb')
a.add('Rolled brass rim','brass',0,1.094,.36,.325,.12,.325,shape='thinring')
done(a,145,'floor_lamp','Adjustable arc floor lamp')
# 146 bookshelf
a=Asset('Modular residential bookcase')
a.feet(.37,.13,.055,.06)
for x in [-.44,.44]:a.b('Side panel','teal',x,.92,0,.07,1.75,.35)
a.b('Back panel','walnut',0,.92,-.16,.86,1.75,.038)
for y in [.15,.56,.97,1.38,1.79]:a.b('Shelf','wood',0,y,0,.85,.065,.35)
rr=random.Random(807)
for row in range(4):
    x=-.36
    for i in range(7):
        w=rr.uniform(.055,.105);h=rr.uniform(.19,.33);dep=rr.uniform(.16,.23)
        if x+w>.39:break
        base=.185+row*.41
        m=rr.choice(['bookblue','bookred','bookgreen','walnut','linen'])
        a.b('Bound volume',m,x+w/2,base+h/2,.025,w-.006,h,dep)
        a.b('Spine label','paper',x+w/2,base+h*.77,.025+dep/2+.003,w*.65,.037,.005)
        for yy in [.14,.21]:a.b('Gilt spine line','brass',x+w/2,base+h*yy,.025+dep/2+.004,w*.76,.006,.005)
        x+=w
done(a,146,'bookcase','Bookcase with worn volumes')
# 147 washing machine
a=Asset('Front-loading washer');a.feet(.24,.24,.055,.075)
a.b('Washer enclosure','ivory',0,.48,0,.61,.84,.61,shape='soft')
a.b('Recessed front plate','teal',0,.49,.31,.57,.76,.034)
a.panel(0,.81,.34,.55,.13,'dark')
a.b('Detergent drawer','ivory',-.17,.81,.374,.19,.076,.028)
a.frontdisc('Program dial','brass',.10,.81,.378,.081,.047)
a.b('Cycle indicator','screen',.22,.81,.373,.091,.046,.015)
a.b('Cycle lamp','cyan',.22,.81,.384,.041,.014,.007)
a.frontdisc('Door mounting ring','dark',0,.453,.348,.45,.044)
a.add('Chrome door rim','steel',0,.453,.382,.44,.25,.44,shape='thinring',rot=(90,0,0))
a.frontdisc('Gasket','rubber',0,.453,.389,.352,.021)
a.frontdisc('Inspection glass','glass',0,.453,.408,.303,.031)
a.b('Door latch','brass',.205,.453,.401,.04,.10,.045)
a.b('Service hatch','dark',.19,.16,.34,.15,.082,.022)
done(a,147,'washing_machine','Front-loading washing machine')
# 148 intercom
a=Asset('Apartment wall intercom')
a.b('Wall mounting plate','dark',0,.22,0,.25,.44,.065)
a.b('Stamped housing','teal',0,.22,.065,.23,.42,.105)
a.panel(.031,.315,.123,.145,.17,'ivory')
a.b('Status display','screen',.032,.36,.154,.108,.054,.016)
for i in range(3):a.b('Status bar','cyan' if i==0 else 'amber',.006+i*.026,.36,.166,.015,.026,.004)
for j in range(3):
    for i in range(3):a.b('Keypad key','dark',.003+i*.031,.266-j*.034,.158,.023,.024,.018)
a.b('Handset cradle','dark',-.078,.23,.138,.065,.30,.050)
a.b('Handset','walnut',-.078,.23,.18,.063,.30,.055,shape='soft')
for y in [.12,.34]:a.b('Handset receiver','rubber',-.078,y,.205,.07,.072,.054,shape='soft')
for i in range(9):
    a.add('Coil cord loop','rubber',-.07+.014*i,.045+.014*math.sin(i*.35),.14,.034,.08,.034,shape='ring',rot=(0,0,90))
done(a,148,'wall_intercom','Wall intercom and keypad')
# 149 bathroom fixture
a=Asset('Bathroom vanity')
a.feet(.245,.17,.08,.07)
a.b('Vanity carcass','sage',0,.49,0,.64,.77,.48)
for x in [-.153,.153]:
    a.b('Cabinet front','teal',x,.49,.251,.29,.61,.045)
    a.handle(x+(.08 if x<0 else -.08),.60,.28,.16,True)
a.b('Countertop','ceramic',0,.897,0,.71,.068,.55,shape='soft')
a.add('Ceramic wash bowl','ceramic',0,.994,.015,.51,.19,.38,shape='bowl')
a.c('Drain stopper','dark',0,.957,.015,.065,.012)
a.c('Tap stem','brass',0,1.012,-.22,.047,.15)
a.c('Tap spout','steel',0,1.085,-.13,.037,.18,rot=(90,0,0))
a.c('Tap nozzle','steel',0,1.055,-.045,.041,.07)
for x in [-.155,.155]:a.c('Tap control','brass',x,.971,-.20,.064,.077)
done(a,149,'bathroom_vanity','Ceramic bathroom vanity')
# 150 toilet
a=Asset('Compact ceramic toilet')
a.add('Pedestal','ceramic',0,.19,.06,.35,.38,.44,shape='soft')
a.add('Hollow ceramic bowl','ceramic',0,.38,.14,.40,.32,.57,shape='bowl')
a.add('Seat gasket','dark',0,.546,.14,.403,.065,.57,shape='thinring')
a.add('Molded seat','ivory',0,.556,.14,.411,.12,.58,shape='thinring')
a.b('Cistern','ceramic',0,.65,-.23,.45,.59,.225,shape='soft')
a.b('Cistern lid','ceramic',0,.945,-.23,.47,.05,.245,shape='soft')
a.c('Flush button bezel','brass',0,.977,-.23,.075,.021)
a.c('Flush button','steel',0,.993,-.23,.049,.015)
for x in [-.13,.13]:a.b('Seat hinge','brass',x,.55,-.105,.075,.045,.09)
done(a,150,'toilet','Compact ceramic toilet')
(OUT/'catalog.json').write_text(json.dumps(entries,indent=2)+'\n')
print(f'Created {len(entries)} models; {sum(f.stat().st_size for f in MODELS.glob("*.glb")):,} bytes.')
