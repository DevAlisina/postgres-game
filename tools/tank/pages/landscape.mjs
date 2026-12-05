import * as T from 'three';
import {mergeGeometries} from 'three/addons/utils/BufferGeometryUtils.js';
import {HALF,WATER,ROAD_Z,BRIDGE,height,lakeRadius,inBridge,dirtPaths,townStreets,asphaltDistance,forestDensity,rng,lerp,smooth} from './world.mjs';
import {buildVegetation} from './vegetation.mjs';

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
      if(kind==='meadow'){p[i]=v*.93;p[i+1]=v*.99;p[i+2]=v*.82}
   }g.putImageData(im,0,0);
   if(kind==='meadow'){for(let i=0;i<3800;i++){const x=r()*size,y=r()*size;g.strokeStyle=['#a5b36c44','#53603d50','#d0c69348','#6e80594d'][i%4];g.lineWidth=.7+r()*.7;g.beginPath();g.moveTo(x,y);g.lineTo(x+(r()-.5)*4,y-2-r()*4);g.stroke()}}
   if(kind==='concrete'){for(let i=0;i<44;i++){const x=r()*size,y=r()*size,w=.5+r()*8,l=12+r()*62;g.fillStyle=['#53574b1c','#5e604a18','#e2dccb1f'][i%3];g.fillRect(x,y,w,l)}
   g.strokeStyle='#4443';for(let i=0;i<20;i++){g.beginPath();let x=r()*size,y=r()*size;g.moveTo(x,y);for(let k=0;k<5;k++){x+=(r()-.5)*35;y+=r()*16;g.lineTo(x,y)}g.stroke()}}
   const t=new T.CanvasTexture(c);t.wrapS=t.wrapT=T.RepeatWrapping;t.colorSpace=T.SRGBColorSpace;t.anisotropy=4;return t;
 };
 const sand=makeTexture('sand'),meadow=makeTexture('meadow'),asphalt=makeTexture('asphalt'),concrete=makeTexture('concrete');
 const mat=(color,map=null,opts={})=>new T.MeshStandardMaterial({color,map,roughness:.92,...opts});
 let playableGround;
 const groundMat=mat(0xffffff,meadow,{vertexColors:true}),roadMat=mat(0x7c7e75,asphalt),dirtMat=mat(0xa39478,sand),concreteMat=mat(0xb1afa3,concrete),darkConcrete=mat(0x7c7e72,concrete),metal=mat(0x4d554c,null,{metalness:.35}),rust=mat(0x815f40),mark=mat(0xc5c3ad),roofMat=mat(0x737e73,concrete),recess=mat(0x3a443e),trim=mat(0x8d978a,concrete),sidewalk=mat(0x999a8b,concrete);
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
   const base=new T.Color(0x92a66a),dark=new T.Color(0x51754b),wetCol=new T.Color(0x858b56),dry=new T.Color(0xad9e76),c=new T.Color();
   for(let i=0;i<p.count;i++){
     const x=p.getX(i),z=p.getZ(i),d=Math.max(Math.abs(x),Math.abs(z));
     let h=height(x,z);
     if(outer)h-=smooth(120,190,d)*2;
     const far=smooth(145,310,d);
     h+=far*(5+12*Math.sin(x*.012)*Math.cos(z*.015)+8*Math.cos(z*.008+x*.02));
     p.setY(i,h);uv.setXY(i,x/3,z/3);
     const n=forestDensity(x,z)*.61+.13*Math.sin(x*.12+z*.06)+.12*Math.cos(x*.062-z*.115);
     c.copy(base).lerp(dark,Math.max(0,n));
     c.lerp(dry,(1-smooth(5,10,asphaltDistance(x,z)))*.48);
     c.lerp(wetCol,(1-smooth(.85,1.16,lakeRadius(x,z)))*.57);
     const k=1+.08*Math.sin(x*.73+z*.91)+.035*Math.cos(x*1.4-z*.8);c.multiplyScalar(k);
     colors.set([c.r,c.g,c.b],i*3);
   }g.setAttribute('color',new T.BufferAttribute(colors,3));
   if(outer){const idx=g.index.array,keep=[];for(let i=0;i<idx.length;i+=3){const a=idx[i],b=idx[i+1],c=idx[i+2];const x=(p.getX(a)+p.getX(b)+p.getX(c))/3,z=(p.getZ(a)+p.getZ(b)+p.getZ(c))/3;if(Math.max(Math.abs(x),Math.abs(z))>=HALF)keep.push(a,b,c)}g.setIndex(keep)}
   g.computeVertexNormals();
   const mesh=new T.Mesh(g,groundMat);mesh.receiveShadow=true;scene.add(mesh);if(!outer)playableGround=g;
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
   ribbon(curve.getPoints(Math.ceil(curve.getLength()/1.1)).map(p=>[p.x,p.z]),5.8,dirtMat,.065);
 }
 // Urban streets: broad asphalt, continuous sidewalks and worn line markings.
 townStreets.forEach((path,k)=>{
   const a=path[0],b=path[1],len=Math.hypot(b[0]-a[0],b[1]-a[1]),n=Math.ceil(len/1.05);
   const samples=Array.from({length:n+1},(_,i)=>[lerp(a[0],b[0],i/n),lerp(a[1],b[1],i/n)]);
   if(k<5)ribbon(samples,11.5,sidewalk,.045+k*.002);
   ribbon(samples,8.5,roadMat,.103+k*.004);
   const dx=(b[0]-a[0])/len,dz=(b[1]-a[1])/len;
   for(let t=5;t<len-4;t+=8){const x=a[0]+t*dx,z=a[1]+t*dz;if(Math.abs(z-ROAD_Z)<7||townStreets.some((p,j)=>j!==k&&Math.abs(p[0][0]-p[1][0])<.01&&Math.abs(x-p[0][0])<6&&Math.abs(dx)>.5))continue;
      box(x,height(x,z)+.16,z,Math.abs(dx)>.5?2.5:.11,.018,Math.abs(dx)>.5?.11:2.5,mark);
   }
 });
 // Raised bridge: level deck meets the smooth road, with visible piers.
 const {x0,x1,z,halfWidth,y}=BRIDGE,mid=(x0+x1)/2,len=x1-x0;
 box(mid,y-.37,z,len,.74,halfWidth*2,concreteMat);box(mid,y+.014,z,len,.036,8.55,roadMat);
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
   const yy=inBridge(x,ROAD_Z)?y+.034:height(x,ROAD_Z)+.09;
   box(x,yy+.018,ROAD_Z,2.8,.018,.12,mark);
 }
 // Gentle water finish. The surrounding ground hides the oversize ellipse.
 const waterCanvas=document.createElement('canvas');waterCanvas.width=waterCanvas.height=256;
 const wg=waterCanvas.getContext('2d');wg.fillStyle='#739b9b';wg.fillRect(0,0,256,256);
 for(let i=0;i<1600;i++){const x=range(0,256),y0=range(0,256);wg.strokeStyle=i%3===0?'#d4ddce37':'#193f4c22';wg.beginPath();wg.moveTo(x,y0);wg.quadraticCurveTo(x+5,y0-1,x+range(6,20),y0);wg.stroke()}
 const ripple=new T.CanvasTexture(waterCanvas);ripple.wrapS=ripple.wrapT=T.RepeatWrapping;ripple.repeat.set(8,6);ripple.colorSpace=T.SRGBColorSpace;
 const water=new T.Mesh(new T.CircleGeometry(1,96),new T.MeshStandardMaterial({color:0x80b3af,map:ripple,roughness:.28,metalness:.18}));
 water.rotation.x=-Math.PI/2;water.scale.set(36,29,1);water.position.set(50,WATER,12);scene.add(water);
 // Abandoned concrete township. Buildings are aligned to lots and streets,
 // with real apertures, facade recesses, floor slabs and irregular broken roofs.
 const ruins=[
  [-82,-62,19,15,2],[-42,-62,20,15,3],
  [-82,-17,21,18,2],[-42,-17,18,15,2],
  [-82,34,19,16,3],[-42,34,17,17,2],
  [-82,76,18,13,2],[-42,76,21,15,2],
  [1,-47,15,19,2],[-3,42,15,15,2],
  [86,-28,15,14,2],[86,39,15,12,2]
 ];
 const buildingLots=[];
 function brokenPanel(x,z,w,y,h,d){
   const shape=new T.Shape();shape.moveTo(-w/2,0);shape.lineTo(w/2,0);
   for(let i=0;i<=6;i++)shape.lineTo(w/2-w*i/6,h*range(.54,1.03));shape.closePath();
   const geom=new T.ExtrudeGeometry(shape,{depth:d,bevelEnabled:false});geom.translate(0,0,-d/2);batch(geom,concreteMat,x,y,z);geom.dispose();
 }
 for(let n=0;n<ruins.length;n++){
   const [x,z,w,d,floors]=ruins[n],fh=3.3;
   let min=Infinity,max=-Infinity;
   for(const a of [-1,0,1])for(const b of [-1,0,1]){const h=height(x+a*w/2,z+b*d/2);min=Math.min(min,h);max=Math.max(max,h)}
   const base=max+.035,foundationBottom=min-.18,H=floors*fh;
   const lot={x,z,w,d,kind:'ruin'};buildingLots.push(lot);points.push(lot);
   box(x,(base+foundationBottom)/2,z,w+.45,base-foundationBottom,d+.45,darkConcrete);
   // The street-facing facade uses separate lintels and columns rather than
   // decals pretending to be windows. Holes reveal an actual dark interior.
   const front=n%2===0?-1:1,columns=Math.max(3,Math.round(w/3.7)),bay=w/columns,wall=.40;
   for(let f=0;f<floors;f++){
      const y=base+f*fh,damaged=f===floors-1&&(n%3!==1);
      box(x,y+.13,z,w,.26,d,darkConcrete);
      for(const side of [-1,1]){
        const zz=z+side*(d/2-wall/2);
        for(let c=0;c<columns;c++){
          const bx=x-w/2+bay*(c+.5),isFront=side===front;
          const missing=damaged&&((c+n)%4===2||(!isFront&&(n+c)%5===1));
          if(missing){brokenPanel(bx,zz,bay-.12,y+.13,range(.45,1.45),wall);continue}
          const door=f===0&&isFront&&c===Math.floor(columns/2),sill=door?.12:.92,top=door?2.60:2.57;
          box(bx,y+sill/2,zz,bay-.05,sill,wall,concreteMat);
          box(bx,y+(top+fh)/2,zz,bay-.05,fh-top,wall,concreteMat);
          box(bx-bay/2+.26,y+fh/2,zz,.52,fh,wall+.07,concreteMat);
          box(bx+bay/2-.26,y+fh/2,zz,.52,fh,wall+.07,concreteMat);
          if(!door){
             box(bx,y+sill-.02,zz,bay-.74,.13,wall+.2,trim);
             if((c+f+n)%4===0)box(bx,y+(sill+top)/2,zz,.09,top-sill,.12,metal);
             if((c+n+f)%5===1)box(bx,y+(sill+top)/2,zz-front*.12,bay-1.05,top-sill-.16,.05,recess);
          }
          if(damaged&&(c+n)%3===0)box(bx,y+fh-.12,zz,.075,range(.8,1.65),.075,rust);
        }
        // Divided facade beams, lower plaster plinth, and a small entry step.
        box(x,y+.21,zz,w+.1,.20,wall+.14,trim);
        if(f===0&&side===front){box(x,y+.10,zz+side*.70,3.3,.20,1.6,darkConcrete);}
      }
      for(const side of [-1,1]){
        const xx=x+side*(w/2-wall/2),bays=Math.max(2,Math.round(d/4)),depth=d/bays;
        for(let c=0;c<bays;c++){
          const bz=z-d/2+depth*(c+.5);
          if(damaged&&(c+n+side)%4===0){box(xx,y+.62,bz,wall,1.24,depth-.15,concreteMat);continue}
          box(xx,y+.44,bz,wall,.88,depth,concreteMat);
          box(xx,y+2.94,bz,wall,.72,depth,concreteMat);
          box(xx,y+fh/2,bz-depth/2+.28,wall+.09,fh,.56,concreteMat);
          box(xx,y+fh/2,bz+depth/2-.28,wall+.09,fh,.56,concreteMat);
        }
      }
      // Interior partitions, supports and visible darker rear walls.
      box(x,y+fh/2,z+.5,.42,fh,d*.57,darkConcrete);
      for(const u of [-1,1])box(x+u*w*.28,y+fh/2,z,.45,fh,.45,darkConcrete);
   }
   if(n%3===1){
     box(x,base+H,z,w+.32,.30,d+.30,roofMat);
     for(const side of [-1,1])box(x,base+H+.38,z+side*d/2,w,.7,.22,concreteMat);
     box(x+w*.24,base+H+.65,z-d*.17,2.5,1.02,2.5,darkConcrete);
   }else{
     const side=n%2?1:-1;
     box(x+side*w*.18,base+H,z,w*.61,.30,d*.79,roofMat);
     batch(unitBox,darkConcrete,x-side*w*.27,base+H-.38,z+d*.19,w*.24,.26,d*.34,.14,side*.12,.12);
     brokenPanel(x+side*w*.16,z+d*.42,w*.55,base+H,.8,.23);
     for(let j=0;j<6;j++)box(x-w*.4+j*w*.16,base+H-.05,z-.12,.075,range(.55,1.12),.075,rust);
   }
   // Whole building footprint remains a static obstruction for this exploration
   // preview: don't let the large vehicle clip through narrow window openings.
   obstacle(x,z,w+.42,d+.42,foundationBottom,base+H-foundationBottom+.8);
   // A little broken concrete only beside the facade, not in the road.
   for(let k=0;k<4;k++){const bx=x+range(-w*.43,w*.43),bz=z+front*(d/2+range(.3,.95));if(asphaltDistance(bx,bz)<6.4)continue;
     const bh=range(.14,.38);batch(unitBox,darkConcrete,bx,height(bx,bz)+bh*.25,bz,range(.3,.9),bh,range(.3,.8),range(-.2,.2),range(0,6.28),range(-.2,.2))}
 }
 // Utility poles and lamps add scale without blocking the streets.
 for(const x of [-112,-94,-72,-52,-32,-12,96,114]){
   const z=ROAD_Z-6.8,b=height(x,z);
   box(x,b+2.7,z,.13,5.4,.13,metal);box(x,b+5.32,z+.65,.12,.12,1.4,metal);
   box(x,b+5.25,z+1.25,.50,.13,.34,trim);
 }
 // Watchtowers with open platforms, corrugated roof, posts and stairs/ladder.
 for(const [x,z] of [[-113,-91],[13,-89],[114,-83],[84,99],[-112,92]]){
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
 const plants=buildVegetation(scene,boxes,buildingLots,points.filter(p=>p.kind==='tower'));
 // Baked soft contact shade on the actual terrain rather than mobile-expensive
 // dynamic shadow maps. The same mesh remains the support surface.
 const gp=playableGround.attributes.position,gc=playableGround.attributes.color;
 for(let i=0;i<gp.count;i++){
   const x=gp.getX(i),z=gp.getZ(i);let shade=0;
   for(const t of plants.treePoints){const d2=(x-t.x-1.9)**2+(z-t.z-1.1)**2;if(d2<25)shade=Math.max(shade,.32*Math.exp(-d2/9))}
   for(const b of buildingLots){const dx=Math.max(0,Math.abs(x-b.x-1.3)-b.w/2),dz=Math.max(0,Math.abs(z-b.z-.8)-b.d/2),d2=dx*dx+dz*dz;if(d2<16)shade=Math.max(shade,.26*Math.exp(-d2/4))}
   if(shade>0)gc.setXYZ(i,gc.getX(i)*(1-shade),gc.getY(i)*(1-shade),gc.getZ(i)*(1-shade));
 }
 gc.needsUpdate=true;
 for(const [m,geos] of batches){const merged=mergeGeometries(geos);if(!merged)throw Error('Landscape geometry could not be batched');const mesh=new T.Mesh(merged,m);mesh.receiveShadow=true;scene.add(mesh);geos.forEach(g=>g.dispose())}
 return {boxes,points,ripple,treePoints:plants.treePoints,counts:{ruins:ruins.length,towers:5,rocks:plants.rocks,shrubs:plants.shrubs,grass:plants.grass,trees:plants.trees}};
}
