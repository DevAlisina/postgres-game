import * as T from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { H,W,D,buildLayout,modelNames,assetBounds } from './layout.mjs?v=2';
import {STAIR,stairTreads,spawnState,moveWalk} from './stairs.mjs?v=2';

const $=id=>document.getElementById(id), canvas=$('world'), status=$('status'), map=$('minimap'), mc=map.getContext('2d');
const scene=new T.Scene(), camera=new T.PerspectiveCamera(61,innerWidth/innerHeight,.055,140);
scene.background=new T.Color('#101719');scene.fog=new T.FogExp2('#11191b',.044);
let renderer;
try{renderer=new T.WebGLRenderer({canvas,antialias:true,powerPreference:'high-performance'});}catch(e){status.textContent='WebGL 2 is unavailable on this device.';throw e;}
renderer.setPixelRatio(Math.min(devicePixelRatio,1.35));renderer.setSize(innerWidth,innerHeight);renderer.outputColorSpace=T.SRGBColorSpace;renderer.toneMapping=T.ACESFilmicToneMapping;renderer.toneMappingExposure=1.18;
const orbit=new OrbitControls(camera,canvas);orbit.enableDamping=true;orbit.dampingFactor=.14;orbit.minDistance=2;orbit.maxDistance=90;orbit.maxPolarAngle=Math.PI*.47;orbit.touches.ONE=T.TOUCH.ROTATE;orbit.touches.TWO=T.TOUCH.DOLLY_PAN;
const hemi=new T.HemisphereLight('#d4d8c7','#394b44',1.28);scene.add(hemi);
const fill=new T.DirectionalLight('#e2d9c3',1.6);fill.position.set(-5,11,7);scene.add(fill);
const rim=new T.DirectionalLight('#96bcc4',.28);rim.position.set(6,5,-10);scene.add(rim);
const lights=Array.from({length:8},()=>{const p=new T.PointLight('#fff',0,5,2);scene.add(p);return p;});
const palette={plaster:['#9a9981','plaster',.93,0],wainscot:['#485d56','paint',.86,0],trim:['#7e7960','metal',.7,.3],skirting:['#3a3d36','paint',.86,0],concrete:['#626560','concrete',.95,0],ceiling:['#747565','plaster',.96,0],tile:['#6d7164','tile',.79,0],smalltile:['#707e78','smalltile',.69,0],tilewall:['#84978c','smalltile',.69,0],wood:['#68503a','wood',.88,0],rug:['#714837','rug',.99,0],frame:['#454e49','metal',.72,.38],door:['#496860','paint',.81,.1],steel:['#727f7b','metal',.54,.66],brass:['#8b6d45','metal',.55,.63],dark:['#333d3b','metal',.8,.3],black:['#202526','paint',.9,0],rubber:['#252b29','paint',.95,0],glass:['#274046','glass',.27,.05],hazard:['#b18748','hazard',.83,0],rubble:['#77776b','concrete',.95,0],crate:['#72583c','wood',.86,0],worktop:['#63533e','wood',.77,0]};
const glow={cyan:'#48d8c7',amber:'#ff9b42',red:'#f24e37',warm:'#ffd4a1'};
let seed=87007;function rand(){seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/4294967296}
function texture(base,type){
 const c=document.createElement('canvas');c.width=c.height=256;const x=c.getContext('2d');x.fillStyle=base;x.fillRect(0,0,256,256);
 if(type==='tile'||type==='smalltile'){
   const n=type==='tile'?2:5,s=256/n;
   for(let i=0;i<n;i++)for(let j=0;j<n;j++){
     x.fillStyle=i%2===j%2?'#a5a29524':'#191c1933';x.fillRect(i*s+1,j*s+1,s-2,s-2);
     x.strokeStyle='#353d36a8';x.lineWidth=2;x.strokeRect(i*s+1,j*s+1,s-2,s-2);
     x.strokeStyle='#d4d7ba45';x.lineWidth=1;x.beginPath();x.moveTo(i*s+3,j*s+s-3);x.lineTo(i*s+3,j*s+3);x.lineTo(i*s+s-3,j*s+3);x.stroke();
   }
 }else if(type==='wood'){
   for(let i=0;i<180;i++){x.strokeStyle=rand()>.5?'#d8b48025':'#0d0b0750';x.beginPath();let a=rand()*256;x.moveTo(a,0);x.bezierCurveTo(a+8,85,a-7,170,a+3,256);x.stroke();}
   x.fillStyle='#1a140fb0';for(let i=0;i<256;i+=64)x.fillRect(i,0,2,256);
 }else if(type==='hazard'){
   x.fillStyle='#252b27';for(let i=-256;i<512;i+=72){x.beginPath();x.moveTo(i,0);x.lineTo(i+33,0);x.lineTo(i-223,256);x.lineTo(i-256,256);x.fill();}
 }else if(type==='rug'){
   x.fillStyle='#d3aa6655';for(let i=0;i<256;i+=32){x.fillRect(i,0,2,256);x.fillRect(0,i,256,2);}
 }else if(type==='glass'){
   const g=x.createLinearGradient(0,0,256,256);g.addColorStop(0,'#a6c4c43c');g.addColorStop(.5,'#12252d22');g.addColorStop(1,'#060f1770');x.fillStyle=g;x.fillRect(0,0,256,256);
 }else if(type==='metal'){
   for(let i=0;i<105;i++){x.fillStyle=rand()>.5?'#d5dacc12':'#00000018';x.fillRect(0,rand()*256,256,1);}
 }else if(type==='plaster'||type==='concrete'||type==='paint'){
   for(let i=0;i<30;i++){
     let a=rand()*256,b=rand()*256,r=12+rand()*65,g=x.createRadialGradient(a,b,0,a,b,r);g.addColorStop(0,'#252c2470');g.addColorStop(1,'#252c2400');x.fillStyle=g;x.fillRect(a-r,b-r,r*2,r*2);
   }
   if(type==='plaster'){
     for(let i=0;i<4;i++){let a=rand()*250,b=rand()*250;x.strokeStyle='#343d2c66';x.lineWidth=.6;x.beginPath();x.moveTo(a,b);for(let j=0;j<6;j++){a+=(rand()-.5)*18;b+=rand()*14;x.lineTo(a,b);}x.stroke();}
   }
 }
 for(let i=0;i<6500;i++){x.fillStyle=rand()>.47?'#fff1d30d':'#02080819';x.fillRect(rand()*256,rand()*256,1+rand()*3,1+rand()*2);}
 const tex=new T.CanvasTexture(c);tex.colorSpace=T.SRGBColorSpace;tex.wrapS=tex.wrapT=T.RepeatWrapping;tex.anisotropy=Math.min(4,renderer.capabilities.getMaxAnisotropy());return tex;
}
const materials={};
for(const [key,[base,type,roughness,metalness]] of Object.entries(palette)){
 const map=texture(base,type);materials[key]=new T.MeshStandardMaterial({map,roughness,metalness});
 if(key==='glass'){materials[key].emissive.set('#224957');materials[key].emissiveIntensity=.32;}
}
for(const [key,color] of Object.entries(glow))materials[key]=new T.MeshStandardMaterial({color,emissive:color,emissiveIntensity:1.65,roughness:.45});
const glowColor={cyan:'#50caba',amber:'#e8a74e',red:'#cc4535',warm:'#ffb97a'};
function planeMap(color,light){
 const c=document.createElement('canvas');c.width=c.height=96;const x=c.getContext('2d');
 const g=x.createRadialGradient(48,48,0,48,48,48);
 g.addColorStop(0,color+(light?'64':'9a'));g.addColorStop(.35,color+(light?'34':'68'));g.addColorStop(1,color+'00');x.fillStyle=g;x.fillRect(0,0,96,96);
 const tex=new T.CanvasTexture(c);tex.colorSpace=T.SRGBColorSpace;return tex;
}
const decalMaterials={};for(const k of ['cyan','amber','red','warm','black','rust','ao']){
 const is=k in glowColor, color=is?glowColor[k]:k==='rust'?'#69472d':'#131715';
 decalMaterials[k]=new T.MeshBasicMaterial({map:planeMap(color,is),transparent:true,depthWrite:false,side:T.DoubleSide,blending:is?T.AdditiveBlending:T.NormalBlending,opacity:is?.48:1,polygonOffset:true,polygonOffsetFactor:-1});
}
const layout=buildLayout(), floorGroups=[], ceilingGroups=[], stairGroup=new T.Group(), stairGuards=[], gltf=new GLTFLoader(), templates=new Map(), white=new T.Color(0xffffff);
const boxGeometry=new T.BoxGeometry(1,1,1), cylinderGeometry=new T.CylinderGeometry(1,1,1,8,1);
const v3=(x,y,z)=>new T.Vector3(x,y,z), Y=v3(0,1,0), temp=new T.Object3D(), tempM=new T.Matrix4();
function boxMeshData(b){
 const g=boxGeometry.clone(),uv=g.attributes.uv,n=g.attributes.normal;
 for(let i=0;i<uv.count;i++){
   const nx=Math.abs(n.getX(i)),ny=Math.abs(n.getY(i)), a=nx>.5?b.d:b.w, q=ny>.5?b.d:b.h;
   const repeat=b.m==='hazard'?.56:b.m==='wood'?1.35:b.m==='rug'?1.1:.92;
   uv.setXY(i,uv.getX(i)*a/repeat,uv.getY(i)*q/repeat);
 }
 temp.position.set(b.x,b.y,b.z);temp.rotation.set(0,b.rot||0,0);temp.scale.set(b.w,b.h,b.d);temp.updateMatrix();g.applyMatrix4(temp.matrix);return g;
}
function pipeData(p){
 const a=new T.Vector3(...p.a),b=new T.Vector3(...p.c),delta=b.clone().sub(a),g=cylinderGeometry.clone();
 temp.position.copy(a).add(b).multiplyScalar(.5);temp.quaternion.setFromUnitVectors(Y,delta.clone().normalize());temp.scale.set(p.r,delta.length(),p.r);temp.updateMatrix();g.applyMatrix4(temp.matrix);return g;
}
function batches(group,boxes,pipes=[],cables=[]){
 const sets=new Map();const add=(m,geo)=>{if(!sets.has(m))sets.set(m,[]);sets.get(m).push(geo)};
 for(const b of boxes)add(b.m,boxMeshData(b));
 for(const p of pipes)add(p.m,pipeData(p));
 for(const c of cables){
   const curve=new T.CatmullRomCurve3(c.points.map(p=>new T.Vector3(...p)));
   add(c.m,new T.TubeGeometry(curve,Math.max(8,c.points.length*6),c.r,6,false));
 }
 for(const [m,geos]of sets){
   const geo=mergeGeometries(geos,false);if(!geo)throw Error('Could not batch '+m);
   geo.computeBoundingSphere(); const mesh=new T.Mesh(geo,materials[m]);mesh.name=m;group.add(mesh);geos.forEach(g=>g.dispose());
 }
}
function signMesh(s){
 const c=document.createElement('canvas');c.width=512;c.height=128;const x=c.getContext('2d');
 x.fillStyle='#25302c';x.fillRect(0,0,512,128);x.strokeStyle='#807b63';x.lineWidth=5;x.strokeRect(8,8,496,112);
 x.font='bold 58px monospace';x.textAlign='center';x.textBaseline='middle';x.fillStyle=s.kind==='amber'?'#e4ac58':s.kind==='red'?'#ff6a4e':'#e1dac0';x.fillText(s.text,256,66,470);
 x.fillStyle='#211e1590';for(let i=0;i<140;i++)x.fillRect(rand()*512,rand()*128,rand()*4,1);
 const tex=new T.CanvasTexture(c);tex.colorSpace=T.SRGBColorSpace;
 const m=new T.Mesh(new T.PlaneGeometry(s.w,s.h),new T.MeshStandardMaterial({map:tex,roughness:.8,emissiveMap:tex,emissive:new T.Color('#4e493f'),emissiveIntensity:.26,side:T.DoubleSide}));m.position.set(s.x,s.y,s.z);m.rotation.y=s.rot;return m;
}
function decals(group,L){
 const p=new T.PlaneGeometry(1,1),by=new Map();
 for(const s of L.stains){
   if(!by.has(s.color))by.set(s.color,[]);
   by.get(s.color).push([s.x,s.z,s.y,s.r*2,s.r*2,s.rot||0]);
 }
 for(const o of L.props){
   if(o.y>.05||o.id===148)continue;const a=assetBounds[o.id];if(!by.has('ao'))by.set('ao',[]);
   by.get('ao').push([o.x,o.z,.012,a[0]*o.scale*1.4,a[1]*o.scale*1.6,o.rot]);
 }
 for(const [k,os]of by){
   const m=new T.InstancedMesh(p,decalMaterials[k],os.length);
   os.forEach(([x,z,y,w,d,rot],i)=>{temp.position.set(x,y,z);temp.rotation.set(-Math.PI/2,0,rot);temp.scale.set(w,d,1);temp.updateMatrix();m.setMatrixAt(i,temp.matrix);});
   m.renderOrder=k in glowColor?2:1;group.add(m);
 }
}
const compiledTemplates=new Map();
function compileTemplate(id){
 if(compiledTemplates.has(id))return compiledTemplates.get(id);
 const src=templates.get(id),groups=new Map();
 src.traverse(n=>{
   if(!n.isMesh)return;
   const mat=n.material;if(!groups.has(mat.uuid))groups.set(mat.uuid,{material:mat,geos:[]});
   const g=n.geometry.clone();g.applyMatrix4(n.matrixWorld);groups.get(mat.uuid).geos.push(g);
 });
 const parts=[];
 for(const {material,geos}of groups.values()){
   const g=mergeGeometries(geos);if(g){parts.push({material,geometry:g});geos.forEach(x=>x.dispose());}
   else for(const x of geos)parts.push({material,geometry:x});
 }
 compiledTemplates.set(id,parts);return parts;
}
function modelBatches(group,L){
 // Batch by asset and material once, then instance all placements.
 const by=new Map();
 for(const p of L.props){
   if(!by.has(p.id))by.set(p.id,[]);by.get(p.id).push(p);
 }
 for(const [id,props]of by){
   if(!templates.has(id))continue;
   const matrices=props.map(p=>{
      temp.position.set(p.x,p.y,p.z);temp.rotation.set(0,p.rot,0);temp.scale.setScalar(p.scale);temp.updateMatrix();return temp.matrix.clone();
   });
   for(const {geometry,material}of compileTemplate(id)){
     const m=new T.InstancedMesh(geometry,material,matrices.length);matrices.forEach((x,i)=>m.setMatrixAt(i,x));m.computeBoundingSphere();group.add(m);
   }
 }
}
let current=0,mode='plan',inspection=false,yaw=0,pitch=0,walkPos=v3(-10.35,1.64,.1),keys=new Set(),joystick={x:0,y:0},look=null,ready=false;
const EYE=1.64;
let walkState=spawnState(layout,-10.35,.1,0);
function safePoint(x,z,f){
 let p=spawnState(layout,x,z,f);if(p)return p;
 for(let r=.12;r<1.2;r+=.12)for(let a=0;a<Math.PI*2;a+=Math.PI/8){
   p=spawnState(layout,x+Math.cos(a)*r,z+Math.sin(a)*r,f);
   if(p)return p;
 }
 return spawnState(layout,-10.35,.1,f);
}
function setPosition(p){
 walkState=safePoint(p.x,p.z,current);
 walkPos.set(walkState.x,walkState.y+EYE,walkState.z);yaw=p.yaw||0;pitch=0;
}
function updateCamera(){camera.position.copy(walkPos);camera.rotation.order='YXZ';camera.rotation.set(pitch,yaw,0,'YXZ');}
function planCamera(){
 const y=current*H;orbit.target.set(0,y+.15,0);
 const distance=Math.max(22,25/Math.max(.30,camera.aspect));
 camera.position.set(-distance*.55,y+distance*.84,distance*.47);
 orbit.update();
}
function updateLighting(){
 if(mode==='plan'||inspection){
   hemi.intensity=1.65;fill.intensity=1.85;rim.intensity=.36;scene.fog.density=.008;renderer.toneMappingExposure=1.24;
 }else{
   hemi.intensity=.43;fill.intensity=.37;rim.intensity=.11;scene.fog.density=.050;renderer.toneMappingExposure=1.16;
 }
 document.body.classList.toggle('inspect',inspection);
}
function updateVisibleFloors(){
 // The staircase is separate from each floor so it remains visible beneath
 // the second-floor cutaway. Nearby stories render during traversal.
 const stair=mode==='walk'&&walkState.x>7.55&&Math.abs(walkState.z)<3.8;
 floorGroups.forEach((g,i)=>g.visible=i===current||stair);
 ceilingGroups.forEach((g,i)=>g.visible=mode==='walk'&&(i===current||stair));
 stairGroup.visible=true;stairGuards.forEach((g,i)=>g.visible=i===current||stair);
}
function syncFloorButtons(){
 [...document.querySelectorAll('[data-floor]')].forEach(b=>b.setAttribute('aria-pressed',Number(b.dataset.floor)===current));
}
function syncView(){
 document.body.classList.toggle('walk',mode==='walk');orbit.enabled=mode==='plan';
 $('mode').textContent=mode==='plan'?'Walk':'Plan';$('mode').setAttribute('aria-pressed',mode==='walk');
 $('hint').textContent=mode==='plan'?'Drag to orbit · pinch to zoom':'Move: joystick / WASD · drag to look';
 $('hint').style.opacity='1';
 updateVisibleFloors();syncFloorButtons();
 if(mode==='plan')planCamera();else updateCamera();updateLighting();drawMap();updateLocation();
}
function setFloor(f){current=f;setPosition(layout[f].rooms[0]);syncView();renderRooms();}
function go(p){mode='walk';setPosition(p);syncView();$('roomDialog').close();}
function renderRooms(){
 const root=$('rooms');root.replaceChildren();let group='';
 for(const p of layout[current].rooms){
   let g=/^\d+\s*\//.test(p.name)?p.name.split('/')[0].trim():'Common areas';
   if(g!==group){group=g;const heading=document.createElement('h3');heading.textContent=g==='Common areas'?g:'UNIT '+g;root.append(heading);}
   const b=document.createElement('button');b.textContent=p.name.includes('/')&&/^\d/.test(p.name)?p.name.split('/')[1].trim():p.name;b.onclick=()=>go(p);root.append(b);
 }
}
function drawMap(){
 const sx=(x)=>(x+12)/24*224+8,sz=(z)=>(z+7.9)/15.8*154+10;
 mc.clearRect(0,0,240,174);mc.fillStyle='#101819';mc.fillRect(0,0,240,174);
 mc.fillStyle='#384841';mc.fillRect(sx(-12),sz(-7.9),224,154);
 const l=layout[current];
 for(const w of l.walls){mc.fillStyle=w.w<.3||w.d<.3?'#c4b69b':'#667a69';mc.fillRect(sx(w.x-w.w/2),sz(w.z-w.d/2),w.w/24*224,w.d/15.8*154);}
 const S=STAIR;
 mc.fillStyle='#192526';mc.fillRect(sx(S.west),sz(S.north),(S.shaftEast-S.west)/24*224,(S.south-S.north)/15.8*154);
 mc.fillStyle='#56655b';mc.fillRect(sx(S.west),sz(S.north),(S.east-S.west)/24*224,(S.turn-S.north)/15.8*154);
 for(const t of stairTreads()){
   mc.fillStyle=t.region==='lower'?'#86917a':'#b1b39b';
   mc.fillRect(sx(t.x0),sz(t.z0),(t.x1-t.x0)/24*224,(t.z1-t.z0)/15.8*154-.6);
 }
 for(const [i,p]of l.rooms.entries())if(p.name.includes('/ Living')){mc.fillStyle='#e5d4ac';mc.font='9px monospace';mc.fillText(p.name.split('/')[0].trim(),sx(p.x)-7,sz(p.z)+1)}
 if(mode==='walk'){let x=sx(walkPos.x),z=sz(walkPos.z);mc.fillStyle='#ffcd7a';mc.beginPath();mc.arc(x,z,3.5,0,Math.PI*2);mc.fill();mc.strokeStyle='#ffcd7a';mc.lineWidth=2;mc.beginPath();mc.moveTo(x,z);mc.lineTo(x-Math.sin(yaw)*10,z-Math.cos(yaw)*10);mc.stroke();}
}
function updateLocation(){
 if(mode==='plan'){$('location').textContent='LEVEL 0'+(current+1)+' / CUTAWAY';return;}
 if(walkState.region!=='hall'){$('location').textContent='STAIRWELL · '+walkState.y.toFixed(2)+' m';return;}
 let best=null,d=Infinity;for(const p of layout[current].rooms){let dist=Math.hypot(p.x-walkPos.x,p.z-walkPos.z);if(dist<d){best=p;d=dist;}}
 $('location').textContent='0'+(current+1)+'F · '+(d<2.6?best.name:'Central corridor');
}
function nearestLights(){
 if(mode==='plan'){for(const l of lights)l.intensity=0;return;}
 const nearby=walkState.x>7.55&&Math.abs(walkState.z)<3.8;
 const candidates=(nearby?layout:[layout[current]]).flatMap(L=>L.lights.map(p=>({...p,level:L.floor})));
 const sorted=candidates.map(p=>{
   const d=(p.x-walkPos.x)**2+(p.z-walkPos.z)**2+(.65*(p.y+p.level*H-walkPos.y))**2;let blocked=false;
   const walls=layout[p.level].walls.filter(w=>(w.w>.16&&w.w<.27&&w.d>1)||(w.d>.16&&w.d<.27&&w.w>1));
   for(let t=.12;t<.96&&!blocked;t+=.09){const x=T.MathUtils.lerp(walkPos.x,p.x,t),z=T.MathUtils.lerp(walkPos.z,p.z,t);blocked=walls.some(w=>Math.abs(x-w.x)<w.w/2&&Math.abs(z-w.z)<w.d/2);}
   return {p,d:d+(blocked?100:0),blocked};
 }).sort((a,b)=>a.d-b.d);
 lights.forEach((light,i)=>{
   const p=sorted[i]?.p;if(!p){light.intensity=0;return;}
   light.position.set(p.x,p.y+p.level*H,p.z);light.color.set(glow[p.color]);light.intensity=p.intensity*(inspection?.35:1.42)*(sorted[i].blocked?.20:1);light.distance=p.range;
 });
}
function move(dt){
 const fw=(keys.has('KeyW')||keys.has('ArrowUp')?1:0)-(keys.has('KeyS')||keys.has('ArrowDown')?1:0)-joystick.y;
 const sx=(keys.has('KeyD')||keys.has('ArrowRight')?1:0)-(keys.has('KeyA')||keys.has('ArrowLeft')?1:0)+joystick.x;
 const norm=Math.max(1,Math.hypot(fw,sx)),k=dt*2.65/norm;
 const dx=(-Math.sin(yaw)*fw+Math.cos(yaw)*sx)*k,dz=(-Math.cos(yaw)*fw-Math.sin(yaw)*sx)*k;
 walkState=moveWalk(layout,walkState,dx,dz);
 walkPos.x=walkState.x;walkPos.z=walkState.z;
 // Camera smoothing never feeds back into physical collision or stair height.
 walkPos.y=T.MathUtils.lerp(walkPos.y,walkState.y+EYE,Math.min(1,dt*16));
 if(walkState.floor!==current){current=walkState.floor;syncFloorButtons();renderRooms();}
 updateVisibleFloors();
 updateCamera();
}
$('mode').onclick=()=>{mode=mode==='plan'?'walk':'plan';syncView()};
$('lighting').onclick=()=>{inspection=!inspection;$('lighting').setAttribute('aria-pressed',inspection);updateLighting();};
$('roomsBtn').onclick=()=>{renderRooms();$('roomDialog').showModal();keys.clear();};$('close').onclick=()=>{$('roomDialog').close();};
for(const b of document.querySelectorAll('[data-floor]'))b.onclick=()=>setFloor(Number(b.dataset.floor));
canvas.addEventListener('pointerdown',e=>{if(mode!=='walk'||!ready||look)return;look={id:e.pointerId,x:e.clientX,y:e.clientY};canvas.setPointerCapture(e.pointerId);});
canvas.addEventListener('pointermove',e=>{if(!look||look.id!==e.pointerId)return;const k=e.pointerType==='mouse'?.004:.006;yaw-=(e.clientX-look.x)*k;pitch=T.MathUtils.clamp(pitch-(e.clientY-look.y)*k,-1.18,1.18);look.x=e.clientX;look.y=e.clientY;});
for(const evt of ['pointerup','pointercancel','lostpointercapture'])canvas.addEventListener(evt,e=>{if(look?.id===e.pointerId)look=null;});
const joy=$('joystick'),stick=$('stick');let joyId=null;
function joyMove(e){const rect=joy.getBoundingClientRect(),x=e.clientX-rect.left-rect.width/2,y=e.clientY-rect.top-rect.height/2,r=rect.width*.36,mag=Math.hypot(x,y),k=mag>r?r/mag:1;joystick.x=x*k/r;joystick.y=y*k/r;stick.style.transform='translate('+x*k+'px,'+y*k+'px)';}
joy.addEventListener('pointerdown',e=>{if(joyId!==null)return;joyId=e.pointerId;joy.setPointerCapture(e.pointerId);joyMove(e)});
joy.addEventListener('pointermove',e=>{if(e.pointerId===joyId)joyMove(e)});
for(const event of ['pointerup','pointercancel','lostpointercapture'])joy.addEventListener(event,e=>{if(e.pointerId!==joyId)return;joyId=null;joystick={x:0,y:0};stick.style.transform=''});
window.addEventListener('keydown',e=>{if(mode==='walk'&&['KeyW','KeyA','KeyS','KeyD','ArrowUp','ArrowDown','ArrowLeft','ArrowRight'].includes(e.code)){keys.add(e.code);e.preventDefault();}});
window.addEventListener('keyup',e=>keys.delete(e.code));window.addEventListener('blur',()=>{keys.clear();joystick={x:0,y:0};look=null;stick.style.transform='';});
addEventListener('resize',()=>{camera.aspect=innerWidth/innerHeight;camera.updateProjectionMatrix();renderer.setSize(innerWidth,innerHeight);});
async function init(){
 const ids=[...new Set(layout.flatMap(l=>l.props.map(p=>p.id)))];
 let count=0;
 await Promise.all(ids.map(async id=>{
   const name=String(id)+'_'+modelNames[id]+'.glb';
   const model=await gltf.loadAsync('../preview/apartment/models/'+name);
   model.scene.updateMatrixWorld(true);templates.set(id,model.scene);
   status.textContent='Loading furniture '+(++count)+' / '+ids.length;
 }));
 status.textContent='Building rooms…';
 stairGroup.name='Staircase / common geometry';batches(stairGroup,layout[0].stair.boxes,layout[0].stair.pipes);scene.add(stairGroup);
 for(const guard of layout[0].stair.guards){
   const g=new T.Group();batches(g,[],guard);scene.add(g);stairGuards.push(g);
 }
 for(const L of layout){
   const group=new T.Group();group.position.y=L.floor*H;group.name='Floor '+(L.floor+1);
   batches(group,L.boxes,L.pipes,L.cables);decals(group,L);modelBatches(group,L);
   for(const s of L.signs)group.add(signMesh(s));scene.add(group);floorGroups.push(group);
   const ceiling=new T.Group();ceiling.position.y=L.floor*H;batches(ceiling,L.ceiling);scene.add(ceiling);ceilingGroups.push(ceiling);
 }
 setPosition(layout[0].rooms[0]);syncView();renderRooms();ready=true;status.hidden=true;
 let last=performance.now(),tick=0,frame=0;
 renderer.setAnimationLoop(now=>{
   const dt=Math.min(.05,(now-last)/1000);last=now;
   if(mode==='walk'&&!$('roomDialog').open)move(dt);else if(mode==='plan')orbit.update();
   if(now-tick>100){nearestLights();drawMap();updateLocation();tick=now;}
   renderer.render(scene,camera);
 });
}
init().catch(e=>{console.error(e);status.textContent='Map could not load. Reload the page to retry.';});
