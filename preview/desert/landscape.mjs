import * as T from 'three';
import {mergeGeometries} from 'three/addons/utils/BufferGeometryUtils.js';
import {HALF,WATER,ROAD_Z,BRIDGE,height,lakeRadius,inBridge,dirtPaths,pathDistance,isRoad,rng,lerp,smooth} from './world.mjs';

export function buildLandscape(scene){
 const random=rng(92671), range=(a,b)=>lerp(a,b,random()), boxes=[], batches=new Map(), points=[];
 const matrix=new T.Matrix4(), position=new T.Vector3(), scale=new T.Vector3(), orientation=new T.Quaternion(), euler=new T.Euler();
 const makeTexture=(kind)=>{
   const r=rng(kind==='sand'?132:kind==='asphalt'?69:902),size=256,c=document.createElement('canvas');c.width=c.height=size;
   const g=c.getContext('2d'),im=g.createImageData(size,size),p=im.data;
   for(let y=0;y<size;y++)for(let x=0;x<size;x++){
      const i=(y*size+x)*4, coarse=7*Math.sin(x*.113+Math.cos(y*.078)*2.7)+5*Math.cos(y*.137+x*.037), grain=(r()-.5)*40;
      let v=kind==='asphalt'?119:kind==='concrete'?184:209;
      v+=coarse+grain+(r()<.032?-35:0);
      p[i]=v;p[i+1]=v;p[i+2]=v;p[i+3]=255;
   }g.putImageData(im,0,0);
   if(kind==='concrete'){g.strokeStyle='#4443';for(let i=0;i<20;i++){g.beginPath();let x=r()*size,y=r()*size;g.moveTo(x,y);for(let k=0;k<5;k++){x+=(r()-.5)*35;y+=r()*16;g.lineTo(x,y)}g.stroke()}}
   const t=new T.CanvasTexture(c);t.wrapS=t.wrapT=T.RepeatWrapping;t.colorSpace=T.SRGBColorSpace;t.anisotropy=4;return t;
 };
 const sand=makeTexture('sand'),asphalt=makeTexture('asphalt'),concrete=makeTexture('concrete');
 const mat=(color,map=null,opts={})=>new T.MeshStandardMaterial({color,map,roughness:.92,...opts});
 const groundMat=mat(0xffffff,sand,{vertexColors:true}),roadMat=mat(0x777673,asphalt), dirtMat=mat(0xa98a61,sand), concreteMat=mat(0x99938a,concrete),darkConcrete=mat(0x706a60,concrete),metal=mat(0x4d5049,null,{metalness:.4}),rust=mat(0x815f40),mark=mat(0xc5b99a),roofMat=mat(0x676b63,concrete),stoneMat=mat(0xffffff,null,{vertexColors:false}),wood=mat(0x5c4b36),leaves=mat(0xffffff),grassMat=mat(0xffffff,null,{side:T.DoubleSide});
 function batch(g,m,x,y,z,sx=1,sy=1,sz=1,rx=0,ry=0,rz=0){
   position.set(x,y,z);scale.set(sx,sy,sz);euler.set(rx,ry,rz);orientation.setFromEuler(euler);matrix.compose(position,orientation,scale);
   let a=batches.get(m);if(!a)batches.set(m,a=[]);
   const geo=(g.index?g.toNonIndexed():g.clone());geo.applyMatrix4(matrix);a.push(geo);
 }
 const unitBox=new T.BoxGeometry(1,1,1);
 function box(x,y,z,w,h,d,m=concreteMat){batch(unitBox,m,x,y,z,w,h,d)}
 function obstacle(x,z,w,d,y,h){boxes.push({x,z,w,d,y,h})}
 function solid(x,z,w,h,d,m=concreteMat,base=height(x,z)){
   box(x,base+h/2,z,w,h,d,m);obstacle(x,z,w,d,base,h);
 }
 // Continuous mesh with a denser playable center, and a broad fogged horizon.
 function terrain(extent,segments,outer=false){
   const g=new T.PlaneGeometry(extent*2,extent*2,segments,segments);g.rotateX(-Math.PI/2);
   const p=g.attributes.position,uv=g.attributes.uv,colors=new Float32Array(p.count*3);
   const base=new T.Color(0xb39c75),dark=new T.Color(0x8e785a),wetCol=new T.Color(0x77785b),c=new T.Color();
   for(let i=0;i<p.count;i++){
     const x=p.getX(i),z=p.getZ(i),d=Math.max(Math.abs(x),Math.abs(z));
     let h=height(x,z);
     if(outer)h-=smooth(120,190,d)*2;
     const far=smooth(145,310,d);
     h+=far*(5+12*Math.sin(x*.012)*Math.cos(z*.015)+8*Math.cos(z*.008+x*.02));
     p.setY(i,h);uv.setXY(i,x/4,z/4);
     const n=.35+.22*Math.sin(x*.12+z*.06)+.17*Math.cos(x*.062-z*.115);
     c.copy(base).lerp(dark,n).lerp(wetCol,(1-smooth(.85,1.16,lakeRadius(x,z)))*.75);
     const k=1+.06*Math.sin(x*.73+z*.91);c.multiplyScalar(k);
     colors.set([c.r,c.g,c.b],i*3);
   }g.setAttribute('color',new T.BufferAttribute(colors,3));
   if(outer){const idx=g.index.array,keep=[];for(let i=0;i<idx.length;i+=3){const a=idx[i],b=idx[i+1],c=idx[i+2];const x=(p.getX(a)+p.getX(b)+p.getX(c))/3,z=(p.getZ(a)+p.getZ(b)+p.getZ(c))/3;if(Math.max(Math.abs(x),Math.abs(z))>=HALF)keep.push(a,b,c)}g.setIndex(keep)}
   g.computeVertexNormals();
   const mesh=new T.Mesh(g,groundMat);mesh.receiveShadow=true;scene.add(mesh);
 }
 terrain(420,112,true);terrain(HALF,160);
 // Road strips follow the height-field, not floating rectangles.
 function ribbon(path,w,m,elevation=.07){
   const vertices=[],uv=[],idx=[];let dist=0;
   const cols=Math.max(2,Math.ceil(w/1.1)),stride=cols+1;
   for(let i=0;i<path.length;i++){
     const a=path[Math.max(i-1,0)],b=path[Math.min(i+1,path.length-1)],p=path[i],dx=b[0]-a[0],dz=b[1]-a[1],l=Math.hypot(dx,dz)||1;
     if(i)dist+=Math.hypot(p[0]-path[i-1][0],p[1]-path[i-1][1]);
     for(let k=0;k<=cols;k++){const side=k/cols-.5,x=p[0]-side*dz/l*w,z=p[1]+side*dx/l*w;vertices.push(x,height(x,z)+elevation,z);uv.push(k/cols*w/3,dist/3);}
     if(i)for(let k=0;k<cols;k++){const j=i*stride+k,a=j-stride;idx.push(a,a+1,j,a+1,j+1,j)}
   }
   const g=new T.BufferGeometry();g.setAttribute('position',new T.Float32BufferAttribute(vertices,3));g.setAttribute('uv',new T.Float32BufferAttribute(uv,2));g.setIndex(idx);g.computeVertexNormals();
   m.side=T.DoubleSide;const mesh=new T.Mesh(g,m);mesh.receiveShadow=true;scene.add(mesh);
 }
 const line=(a,b,z)=>Array.from({length:Math.ceil((b-a)/1.1)+1},(_,i)=>[a+(b-a)*i/(Math.ceil((b-a)/1.1)),z]);
 ribbon(line(-HALF,BRIDGE.x0,ROAD_Z),10,dirtMat,.04);ribbon(line(BRIDGE.x1,HALF,ROAD_Z),10,dirtMat,.04);
 ribbon(line(-HALF,BRIDGE.x0,ROAD_Z),8.7,roadMat,.085);ribbon(line(BRIDGE.x1,HALF,ROAD_Z),8.7,roadMat,.085);
 for(const path of dirtPaths){
   const curve=new T.CatmullRomCurve3(path.map(p=>new T.Vector3(p[0],0,p[1])),false,'centripetal');
   ribbon(curve.getPoints(Math.ceil(curve.getLength()/1.2)).map(p=>[p.x,p.z]),5.8,dirtMat,.11);
 }
 // Raised bridge: level deck meets the smooth road, with visible piers.
 const {x0,x1,z,halfWidth,y}=BRIDGE,mid=(x0+x1)/2,len=x1-x0;
 box(mid,y-.37,z,len,.74,halfWidth*2,concreteMat);box(mid,y-.018,z,len,.036,8.55,roadMat);
 for(let x=x0+6;x<x1;x+=12){const b=height(x,z);box(x,(b+y-.74)/2,z,1.85,Math.max(.3,y-.74-b),8,darkConcrete);box(x,y-.78,z,3,.55,9.2,darkConcrete)}
 for(const s of [-1,1]){
   const rz=z+s*(halfWidth-.16);
   box(mid,y+.2,rz,len,.4,.32,darkConcrete);
   box(mid,y+1.02,rz,len,.12,.12,metal);
   box(mid,y+.67,rz,len,.09,.08,metal);
   for(let x=x0+.5;x<x1;x+=3)box(x,y+.64,rz,.14,.92,.14,rust);
   obstacle(mid,rz,len,.32,y,.4);
 }
 for(let x=-117;x<119;x+=7.8){
   const yy=inBridge(x,ROAD_Z)?y:height(x,ROAD_Z)+.09;
   box(x,yy+.018,ROAD_Z,2.8,.018,.12,mark);
 }
 // Gentle water finish. The surrounding ground hides the oversize ellipse.
 const waterCanvas=document.createElement('canvas');waterCanvas.width=waterCanvas.height=256;
 const wg=waterCanvas.getContext('2d');wg.fillStyle='#739b9b';wg.fillRect(0,0,256,256);
 for(let i=0;i<1600;i++){const x=range(0,256),y0=range(0,256);wg.strokeStyle=i%3===0?'#d4ddce37':'#193f4c22';wg.beginPath();wg.moveTo(x,y0);wg.quadraticCurveTo(x+5,y0-1,x+range(6,20),y0);wg.stroke()}
 const ripple=new T.CanvasTexture(waterCanvas);ripple.wrapS=ripple.wrapT=T.RepeatWrapping;ripple.repeat.set(8,6);ripple.colorSpace=T.SRGBColorSpace;
 const water=new T.Mesh(new T.CircleGeometry(1,96),new T.MeshStandardMaterial({color:0x80b3af,map:ripple,roughness:.28,metalness:.18}));
 water.rotation.x=-Math.PI/2;water.scale.set(36,29,1);water.position.set(50,WATER,12);scene.add(water);
 // Jagged concrete wall sections and exposed structural fragments. 
 function raggedWall(x,z,w,d,h,alongX=true,base=height(x,z)){
   const length=alongX?w:d,thick=alongX?d:w;
   const shape=new T.Shape();shape.moveTo(-length/2,-.35);shape.lineTo(length/2,-.35);
   for(let i=0;i<=8;i++){const p=length/2-length*i/8;shape.lineTo(p,h*(i===0||i===8?1:range(.68,1.04)))}
   shape.closePath();const g=new T.ExtrudeGeometry(shape,{depth:thick,bevelEnabled:false});g.translate(0,0,-thick/2);
   batch(g,concreteMat,x,base,z,1,1,1,0,alongX?0:Math.PI/2);g.dispose();obstacle(x,z,w,d,base-.35,h+.35);
 }
 const ruins=[[-72,-22,15,12],[-48,-39,19,13],[-20,-61,17,12],[1,-35,13,16],[73,-51,15,20],[-64,50,17,14],[-18,70,18,14],[53,70,20,13],[96,46,12,12]];
 for(let n=0;n<ruins.length;n++){
   const [x,z,w,d]=ruins[n],base=height(x,z)-.06,h=range(3.8,6.8);
   // A low slab, an open facade, tall columns, and remaining upper floors.
   box(x,base-.2,z,w,.45,d,darkConcrete);
   raggedWall(x,z-d/2,w,.45,h,true,base);
   raggedWall(x-w/2,z,.48,d,h*.84,false,base);
   raggedWall(x+w/2,z-d*.26,.48,d*.49,h*.68,false,base);
   const wing=w*.26;
   raggedWall(x-w/2+wing/2,z+d/2,wing,.46,h*.66,true,base);
   raggedWall(x+w/2-wing/2,z+d/2,wing,.46,h*.85,true,base);
   for(const dx of [-w/2+.35,0,w/2-.35])solid(x+dx,z+d/2-.3,.57,h*.83,.57,darkConcrete,base);
   box(x-w*.11,base+h*.56,z-d*.30,w*.76,.27,d*.40,roofMat);obstacle(x-w*.11,z-d*.30,w*.76,d*.40,base+h*.56-.135,.27);
   // Broken openings, vertical stains, exposed rusted rebar, rubble.
   for(let k=0;k<5;k++){
     const bx=x-w*.43+k*w*.21;
     box(bx,base+h*.32,z-d/2+.253,.18,h*.45,.045,darkConcrete);
     box(bx,base+h*.83,z-d/2,.065,range(.7,1.8),.065,rust);
   }
   for(let k=0;k<7;k++){const bx=x+range(-w*.53,w*.53),bz=z+range(-d*.49,d*.54);const bw=range(.5,1.65),bh=range(.35,.85);
     batch(unitBox,darkConcrete,bx,height(bx,bz)+bh*.35,bz,bw,bh,range(.5,1.5),range(-.4,.4),range(0,6.28),range(-.4,.4))}
   points.push({x,z,w,d,kind:'ruin'});
 }
 // Watchtowers with open platforms, corrugated roof, posts and stairs/ladder.
 for(const [x,z] of [[-105,-58],[13,-89],[104,-72],[84,89],[-92,82]]){
   const b=height(x,z),h=8.2,span=4.5;
   for(const u of [-1,1])for(const v of [-1,1])solid(x+u*2,z+v*2,.52,h,.52,darkConcrete,b);
   box(x,b+h,z,span,.36,span,concreteMat);box(x,b+h+2.45,z,span+.6,.25,span+.6,roofMat);
   for(const u of [-1,1])for(const v of [-1,1])box(x+u*2,b+h+1.3,z+v*2,.15,2.5,.15,metal);
   for(const u of [-1,1]){
     box(x+u*2,b+h+.5,z,.15,.9,span,metal);box(x,b+h+.5,z+u*2,span,.9,.15,metal);
   }
   for(let k=0;k<15;k++)box(x+2.35,b+.55*k,z,.12,.10,.72,rust);
   for(const v of [-.36,.36])box(x+2.35,b+h/2,z+v,.11,h,.11,metal);
   points.push({x,z,w:5,d:5,kind:'tower'});
 }
 // Roadside bollards and derelict barriers (not on the travel lane).
 for(let x=-109;x<118;x+=12){if(x>=x0-3&&x<=x1+3)continue;for(const s of [-1,1]){
   const z=ROAD_Z+s*6.2;box(x,height(x,z)+.36,z,.20,.72,.20,darkConcrete);box(x,height(x,z)+.59,z,.22,.17,.22,mark);
 }}
 // Batched scenery: each species uses one shared geometry/material.
 const instanced=(geo,m,list)=>{if(!list.length)return;const mesh=new T.InstancedMesh(geo,m,list.length);const color=new T.Color();list.forEach((v,i)=>{
   position.set(v.x,v.y,v.z);scale.set(v.sx,v.sy,v.sz);euler.set(v.rx||0,v.ry||0,v.rz||0);orientation.setFromEuler(euler);matrix.compose(position,orientation,scale);mesh.setMatrixAt(i,matrix);mesh.setColorAt(i,color.set(v.color));});
   mesh.instanceMatrix.needsUpdate=true;mesh.instanceColor.needsUpdate=true;mesh.computeBoundingSphere();scene.add(mesh);
 };
 const blocked=(x,z,margin=0)=>boxes.some(b=>Math.abs(x-b.x)<b.w/2+margin&&Math.abs(z-b.z)<b.d/2+margin);
 const clear=(x,z,m=0)=>height(x,z)>WATER+.24&&!isRoad(x,z)&&!inBridge(x,z)&&!blocked(x,z,m);
 const rockList=[],shrubList=[],grassList=[],trunks=[],crowns=[];
 for(let i=0;i<950;i++){
   const x=range(-116,116),z=range(-116,116);if(!clear(x,z,1.2))continue;
   const y=height(x,z),s=range(.15,1.7)*(i%8===0?1.5:1),h=s*range(.46,.94);
   rockList.push({x,y:y+h*.26,z,sx:s,sy:h,sz:s*range(.65,1.3),ry:range(0,6.28),rz:range(-.3,.3),color:[0x9e9480,0x7b7467,0xc0a583,0x827b6b][i%4]});
   if(s>1.35)obstacle(x,z,s*1.4,s*1.2,y,h);
 }
 for(let i=0;i<1550;i++){
   const x=range(-118,118),z=range(-118,118);
   if(!clear(x,z,.6))continue;
   const bank=lakeRadius(x,z)<1.38;if(!bank&&random()<.54)continue;
   const y=height(x,z),s=range(.18,.91);
   for(let k=0;k<3;k++)shrubList.push({x:x+range(-s*.6,s*.6),y:y+s*.36,z:z+range(-s*.6,s*.6),sx:s,sy:s*range(.55,1.05),sz:s*.7,ry:range(0,6),color:[0x777e53,0x626a44,0x9b9861,0x85865b][i%4]});
 }
 // Coarse grass tufts clustered near the water and scattered along verges.
 const grassG=new T.BufferGeometry(),gv=[],gi=[];
 for(let k=0;k<7;k++){const a=k*2.4,dx=Math.cos(a),dz=Math.sin(a),j=gv.length/3;gv.push(dx*.18-dz*.055,0,dz*.18+dx*.055,dx*.18+dz*.055,0,dz*.18-dx*.055,dx*.48,.8,dz*.48);gi.push(j,j+1,j+2)}
 grassG.setAttribute('position',new T.Float32BufferAttribute(gv,3));grassG.setIndex(gi);grassG.computeVertexNormals();
 for(let i=0;i<3000;i++){
   const x=range(-119,119),z=range(-119,119);if(!clear(x,z,.4))continue;
   if(lakeRadius(x,z)>1.4&&random()<.72)continue;const s=range(.27,.65);
   grassList.push({x,y:height(x,z),z,sx:s,sy:s,sz:s,ry:range(0,6),color:[0x967f46,0xa39658,0x737843,0xac9a68][i%4]});
 }
 for(let i=0;i<115;i++){
   const a=range(0,Math.PI*2),r=range(1.13,1.8),x=i<65?50+Math.cos(a)*33*r:range(-115,115),z=i<65?12+Math.sin(a)*26*r:range(-115,115);
   if(!clear(x,z,2.5)||trunks.some(t=>Math.hypot(t.x-x,t.z-z)<5))continue;
   const y=height(x,z),h=range(2.7,5.7),s=range(1.15,2.4);
   trunks.push({x,y:y+h*.45,z,sx:.22,sy:h*.95,sz:.22,rz:range(-.12,.12),color:0x8c7454});
   for(let k=0;k<4;k++)crowns.push({x:x+range(-s*.65,s*.65),y:y+h*.77+range(-.25,1),z:z+range(-s*.65,s*.65),sx:s*range(.7,1.15),sy:s*.65,sz:s*range(.6,1.0),ry:range(0,6),color:[0x717e52,0x8a8c59,0x66754a,0x909162][k]});
   obstacle(x,z,.55,.55,y,h);
 }
 instanced(new T.IcosahedronGeometry(1,0),stoneMat,rockList);
 instanced(new T.IcosahedronGeometry(1,1),leaves,shrubList);
 instanced(grassG,grassMat,grassList);
 instanced(new T.CylinderGeometry(.65,1,1,7),wood,trunks);
 instanced(new T.IcosahedronGeometry(1,1),leaves,crowns);
 for(const [m,geos] of batches){const merged=mergeGeometries(geos);if(!merged)throw Error('Landscape geometry could not be batched');const mesh=new T.Mesh(merged,m);mesh.receiveShadow=true;scene.add(mesh);geos.forEach(g=>g.dispose())}
 return {boxes,points,ripple,counts:{ruins:ruins.length,towers:5,rocks:rockList.length,shrubs:shrubList.length,grass:grassList.length,trees:trunks.length}};
}
