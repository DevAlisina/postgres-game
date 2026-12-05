import * as T from 'three';
import {rng,lerp,smooth,HALF,WATER,height,asphaltDistance,pathDistance,forestDensity,inBridge,lakeWater} from './world.mjs';

// Authored broadleaf texture: individual leaves, midribs and twig tips, with
// transparent spaces between them. Alpha cutout avoids sorted transparent draws.
function leafTexture(kind,seed){
 const r=rng(seed),cv=document.createElement('canvas');cv.width=cv.height=256;const c=cv.getContext('2d');
 const palettes=kind==='shrub'?['#607d41','#739547','#476632','#8aa052','#597a38']:['#4b703b','#67854a','#789952','#416638','#8da85f'];
 function leaf(x,y,ang,length,width,color){
   c.save();c.translate(x,y);c.rotate(ang);c.fillStyle=color;c.beginPath();c.moveTo(-length/2,0);c.quadraticCurveTo(-length*.04,-width,length/2,0);c.quadraticCurveTo(length*.04,width,-length/2,0);c.fill();
   c.strokeStyle='#bcc89470';c.lineWidth=.75;c.beginPath();c.moveTo(-length*.42,0);c.lineTo(length*.36,0);c.stroke();c.restore();
 }
 for(let j=0;j<7;j++){
   const a=j*Math.PI*2/7+(r()-.5)*.45,ex=128+Math.cos(a)*(78+r()*28),ey=128+Math.sin(a)*(78+r()*28);
   c.strokeStyle='#6c6e4270';c.lineWidth=2.4;c.beginPath();c.moveTo(128,128);c.quadraticCurveTo(128+Math.cos(a+.3)*50,128+Math.sin(a+.3)*50,ex,ey);c.stroke();
   for(let k=0;k<18;k++){
     const t=.18+k/22,x=lerp(128,ex,t)+(r()-.5)*54,y=lerp(128,ey,t)+(r()-.5)*54;
     leaf(x,y,a+(k%2?1:-1)*(.4+r()*.85),17+r()*22,5+r()*9,palettes[Math.floor(r()*palettes.length)]);
   }
 }
 for(let i=0;i<120;i++){
   const a=r()*Math.PI*2,d=Math.sqrt(r())*(89+13*Math.sin(a*5));const x=128+Math.cos(a)*d,y=128+Math.sin(a)*d;
   leaf(x,y,r()*6.28,15+r()*17,5+r()*8,palettes[Math.floor(r()*palettes.length)]);
 }
 const t=new T.CanvasTexture(cv);t.colorSpace=T.SRGBColorSpace;t.anisotropy=4;return t;
}
function barkTexture(){
 const r=rng(81),cv=document.createElement('canvas');cv.width=128;cv.height=256;const c=cv.getContext('2d');c.fillStyle='#746e59';c.fillRect(0,0,128,256);
 for(let i=0;i<420;i++){let x=r()*128,y=r()*256;c.strokeStyle=['#443b2b66','#aa9c8166','#51473577','#93846b88'][i%4];c.lineWidth=.5+r()*3;c.beginPath();c.moveTo(x,y);for(let j=0;j<6;j++){x+=(r()-.5)*5;y+=5+r()*12;c.lineTo(x,y)}c.stroke()}
 const t=new T.CanvasTexture(cv);t.wrapS=t.wrapT=T.RepeatWrapping;t.colorSpace=T.SRGBColorSpace;return t;
}
// Append tapered oriented branch geometry to a single mesh.
function woodBuilder(r){
 const p=[],uv=[],ix=[];
 function branch(a,b,r0,r1,sides=7){
   const axis=b.clone().sub(a).normalize(),u=new T.Vector3(0,0,1);if(Math.abs(axis.dot(u))>.92)u.set(1,0,0);
   u.cross(axis).normalize();const v=axis.clone().cross(u),base=p.length/3;
   for(let j=0;j<2;j++)for(let k=0;k<=sides;k++){
     const ang=k*2*Math.PI/sides,rad=(j?r1:r0)*(1+.10*Math.sin(k*2.3)),pt=(j?b:a).clone().addScaledVector(u,Math.cos(ang)*rad).addScaledVector(v,Math.sin(ang)*rad);
     p.push(pt.x,pt.y,pt.z);uv.push(k/sides,(j?b.y:a.y)*.65);
   }
   for(let k=0;k<sides;k++){const i=base+k,j=i+sides+1;ix.push(i,i+1,j,i+1,j+1,j)}
 }
 function geometry(){const g=new T.BufferGeometry();g.setAttribute('position',new T.Float32BufferAttribute(p,3));g.setAttribute('uv',new T.Float32BufferAttribute(uv,2));g.setIndex(ix);g.computeVertexNormals();return g}
 return {branch,geometry};
}
function foliageBuilder(){
 const p=[],uv=[],ix=[],colors=[];
 const tmp=new T.Vector3(),u=new T.Vector3(),v=new T.Vector3(),col=new T.Color();
 function card(at,size,angle,tilt,tone){
   u.set(Math.cos(angle),0,Math.sin(angle));v.set(-Math.sin(angle)*Math.sin(tilt),Math.cos(tilt),Math.cos(angle)*Math.sin(tilt));const j=p.length/3;
   col.setRGB(tone,tone,tone);
   for(const [x,y] of [[-1,-1],[1,-1],[1,1],[-1,1]]){tmp.copy(at).addScaledVector(u,x*size).addScaledVector(v,y*size*.86);p.push(tmp.x,tmp.y,tmp.z);colors.push(col.r,col.g,col.b)}
   uv.push(0,0,1,0,1,1,0,1);ix.push(j,j+1,j+2,j,j+2,j+3);
 }
 function cluster(at,size,r){
   for(let j=0;j<3;j++)card(at,size*(.9+r()*.2),j*2.094+r()*.45,(r()-.5)*1.65,.65+r()*.35);
 }
 function geometry(){const g=new T.BufferGeometry();g.setAttribute('position',new T.Float32BufferAttribute(p,3));g.setAttribute('uv',new T.Float32BufferAttribute(uv,2));g.setAttribute('color',new T.Float32BufferAttribute(colors,3));g.setIndex(ix);g.computeVertexNormals();return g}
 return {cluster,geometry};
}
function treeGeometry(seed,form){
 const r=rng(seed),wood=woodBuilder(r),leaf=foliageBuilder(),V=(x,y,z)=>new T.Vector3(x,y,z);
 const h=form===1?7.5:5.9,spread=form===1?1.85:2.55,trunk=.20+r()*.08,spine=[V(0,-.10,0),V(.1,h*.30,-.05),V(-.12,h*.56,.12),V(.18,h*.79,.08),V(.08,h*.97,-.08)];
 for(let i=1;i<spine.length;i++)wood.branch(spine[i-1],spine[i],trunk*(1-(i-1)*.20),trunk*(1-i*.20),9);
 for(let j=0;j<11;j++){
   const t=j/10,a=j*2.399+r()*.55,level=lerp(.40,.87,t),start=V(.04,h*level,0),radius=spread*(.58+.42*Math.sin(Math.PI*t))*(.8+r()*.28);
   const mid=start.clone().add(V(Math.cos(a)*radius*.58,h*.11,Math.sin(a)*radius*.58));
   const end=start.clone().add(V(Math.cos(a)*radius,h*(.18+r()*.08),Math.sin(a)*radius));
   wood.branch(start,mid,trunk*(.29-.13*t),.048,6);wood.branch(mid,end,.048,.009,5);
   for(let k=0;k<2;k++){
     const aa=a+(k-.5)*1.15,tip=mid.clone().lerp(end,.56+k*.30).add(V(Math.cos(aa)*.57,.32+r()*.46,Math.sin(aa)*.57));
     wood.branch(mid,tip,.028,.006,5);leaf.cluster(tip,.85+r()*.40,r);
   }
   leaf.cluster(end,.90+r()*.32,r);
 }
 for(let j=0;j<9;j++){const a=j*2.399,d=.3+r()*spread*.65;leaf.cluster(V(Math.cos(a)*d,h*(.77+r()*.20),Math.sin(a)*d),.95+r()*.35,r)}
 return {wood:wood.geometry(),foliage:leaf.geometry()};
}
function shrubGeometry(seed){
 const r=rng(seed),b=foliageBuilder();
 for(let j=0;j<6;j++){const a=j*2.399,d=.22+r()*.37;b.cluster(new T.Vector3(Math.cos(a)*d,.32+r()*.43,Math.sin(a)*d),.35+r()*.21,r)}
 return b.geometry();
}
function grassGeometry(){
 const a=[],idx=[],r=rng(432);
 for(let i=0;i<6;i++){
   const ang=r()*6.28,dx=Math.cos(ang),dz=Math.sin(ang),off=.04+r()*.12,h=.42+r()*.58,spread=.19+r()*.25,w=.035+r()*.045,j=a.length/3;
   a.push(dx*off-dz*w,0,dz*off+dx*w,dx*off+dz*w,0,dz*off-dx*w,dx*(off+spread*.3)-dz*w*.5,h*.55,dz*(off+spread*.3)+dx*w*.5,dx*(off+spread*.3)+dz*w*.5,h*.55,dz*(off+spread*.3)-dx*w*.5,dx*(off+spread),h,dz*(off+spread));
   idx.push(j,j+1,j+2,j+1,j+3,j+2,j+2,j+3,j+4);
 }
 const g=new T.BufferGeometry();g.setAttribute('position',new T.Float32BufferAttribute(a,3));g.setIndex(idx);g.computeVertexNormals();return g;
}
export function buildVegetation(scene,boxes,buildingLots,towerLots=[]){
 const random=rng(81811),range=(a,b)=>lerp(a,b,random()),instances=[];
 const mat=(p)=>new T.MeshStandardMaterial({roughness:1,...p});
 const bark=mat({map:barkTexture(),color:0xffffff,side:T.DoubleSide}),leafMat=mat({map:leafTexture('tree',36),color:0xffffff,alphaTest:.48,side:T.DoubleSide,vertexColors:true}),shrubMat=mat({map:leafTexture('shrub',91),color:0xffffff,alphaTest:.48,side:T.DoubleSide,vertexColors:true}),grassMat=mat({color:0xffffff,side:T.DoubleSide});
 const matrix=new T.Matrix4(),position=new T.Vector3(),scale=new T.Vector3(),orientation=new T.Quaternion(),axis=new T.Vector3(0,1,0),col=new T.Color();
 function instanced(geo,material,list){
   // Quadrants make large stands of foliage independently frustum-cullable.
   const groups=new Map();
   for(const o of list){const key=(o.x<0?0:1)+(o.z<0?0:2);if(!groups.has(key))groups.set(key,[]);groups.get(key).push(o)}
   for(const group of groups.values())addInstances(geo,material,group);
 }
 function addInstances(geo,material,list){
   if(!list.length)return;const m=new T.InstancedMesh(geo,material,list.length);
   list.forEach((o,i)=>{position.set(o.x,o.y,o.z);scale.set(o.sx,o.sy,o.sz);orientation.setFromAxisAngle(axis,o.ry);matrix.compose(position,orientation,scale);m.setMatrixAt(i,matrix);m.setColorAt(i,col.set(o.color))});
   m.instanceMatrix.needsUpdate=true;m.instanceColor.needsUpdate=true;m.computeBoundingSphere();scene.add(m);instances.push(m);
 }
 const lots=[...buildingLots,...towerLots];
 const inLot=(x,z,m)=>lots.some(p=>Math.abs(x-p.x)<p.w/2+m&&Math.abs(z-p.z)<p.d/2+m);
 const clear=(x,z,margin)=>!lakeWater(x,z)&&!inBridge(x,z)&&asphaltDistance(x,z)>5.8+margin&&pathDistance(x,z)>3.5+margin&&!inLot(x,z,margin);
 const trees=[],shrubs=[],grasses=[],rocks=[];
 const treeColors=[0xd3dfbd,0xc5d1af,0xe1e6c5,0xb9cca7],green=[0x6c8948,0x839751,0x52753d,0x98a75d,0x748c47];
 // A few trees along wide streets, then irregular groves on the outskirts.
 // All tree trunks remain outside the street and trail clearance bands.
 for(let i=0;i<2800&&trees.length<182;i++){
   const x=range(-117,117),z=range(-117,117),edge=smooth(75,114,Math.max(Math.abs(x),Math.abs(z)));
   const central=x<-15&&Math.abs(z)<78;
   if(!clear(x,z,2.3)||random()>forestDensity(x,z)*(central?.28:1)||trees.some(t=>Math.hypot(t.x-x,t.z-z)<(central?10:6.0)))continue;
   if(Math.abs(z-12)<11||Math.abs(x+86)<8&&Math.abs(z-12)<18)continue;
   const s=range(.80,1.26),variant=Math.floor(random()*4);
   trees.push({x,y:height(x,z),z,sx:s,sy:s*range(.90,1.14),sz:s,ry:range(0,6.28),color:treeColors[i%4],variant});
   boxes.push({x,z,w:.54*s,d:.54*s,y:height(x,z),h:6.8*s,kind:'tree'});
 }
 for(let i=0;i<4;i++){const g=treeGeometry(140+i*91,i%2),list=trees.filter(v=>v.variant===i);instanced(g.wood,bark,list);instanced(g.foliage,leafMat,list)}
 // Low shrub patches follow the woodland pattern, but leave the roads clear.
 for(let i=0;i<4400&&shrubs.length<980;i++){
   const x=range(-119,119),z=range(-119,119);
   if(!clear(x,z,.30)||random()>forestDensity(x,z)*.78)continue;
   const s=range(.5,1.13);
   shrubs.push({x,y:height(x,z),z,sx:s*range(.9,1.35),sy:s*.78,sz:s,ry:range(0,6.28),color:[0xd8e1bd,0xbfcfab,0xaec4a1,0xe7e6bf][i%4],variant:i%3});
 }
 // Low clumps at the edges of former gardens. Clustering them gives the
 // streets a visibly reclaimed feel without a solid wall of vegetation.
 for(const lot of buildingLots){
   for(let k=0;k<18;k++){
     const side=k%2===0?-1:1,x=lot.x+range(-lot.w*.63,lot.w*.63),z=lot.z+side*(lot.d/2+range(1.25,3.7));
     if(!clear(x,z,.25))continue;
     const v=range(.68,1.18);
     shrubs.push({x,y:height(x,z),z,sx:v*1.2,sy:v*.72,sz:v,ry:range(0,6.28),color:[0xd8e1bd,0xbfcfab,0xaec4a1][k%3],variant:k%3});
   }
 }
 for(let i=0;i<3;i++)instanced(shrubGeometry(169+i*25),shrubMat,shrubs.filter(v=>v.variant===i));
 // Grass is visual only and kept short in open meadows.
 for(let i=0;i<7900&&grasses.length<3900;i++){
   const x=range(-119,119),z=range(-119,119);if(!clear(x,z,-.25)||random()>.58+forestDensity(x,z)*.3)continue;
   const s=range(.50,1.10);
   grasses.push({x,y:height(x,z)-.01,z,sx:s,sy:s*range(.26,.57),sz:s,ry:range(0,6.28),color:green[i%5]});
 }
 for(let i=0;i<1300;i++){
   const x=range(-111,111),z=range(-91,91),rd=asphaltDistance(x,z);
   if(rd<6||rd>12||!clear(x,z,-.2))continue;
   const s=range(.64,1.03);
   grasses.push({x,y:height(x,z)-.01,z,sx:s,sy:s*range(.25,.56),sz:s,ry:range(0,6.28),color:green[i%5]});
 }
 instanced(grassGeometry(),grassMat,grasses);
 // Small decorative stones, never blocking the vehicle. Larger boulders removed.
 for(let i=0;i<160&&rocks.length<82;i++){
   const x=range(-116,116),z=range(-116,116);if(!clear(x,z,1.5)||random()>.67)continue;
   const s=range(.16,.46);rocks.push({x,y:height(x,z)+s*.13,z,sx:s,sy:s*.52,sz:s*.72,ry:range(0,6.28),color:[0x85847a,0x9c9685,0x77786d][i%3]});
 }
 instanced(new T.IcosahedronGeometry(1,0),mat({color:0xffffff}),rocks);
 return {trees:trees.length,shrubs:shrubs.length,grass:grasses.length,rocks:rocks.length,instances:instances.length,treePoints:trees.map(t=>({x:t.x,z:t.z}))};
}
