import * as T from 'three';
import {HALF,ROAD_Z,BRIDGE,WATER,SPAWN,clamp,damp,wrap,height,deckHeight,inBridge,dirtPaths,pathDistance,asphaltDistance,forestDensity,lakeWater,newDrive,driveStep} from './world.mjs';
import {buildLandscape} from './landscape.mjs';
import {loadVehicle} from './vehicle.mjs';

const $=id=>document.getElementById(id),canvas=$('world'),status=$('status');
const view={yaw:SPAWN.yaw,pitch:.43};
let state=newDrive(),world,vehicle,renderer,camera,scene,sun,shadow,overview,keys=new Set(),joystick={x:0,y:0,id:null},look=null,camReady=false,elapsed=0;
const center=new T.Vector3(),desired=new T.Vector3(),cameraPos=new T.Vector3();
function size(){
 const w=canvas.clientWidth,h=canvas.clientHeight;
 renderer.setSize(w,h,false);camera.aspect=w/Math.max(h,1);camera.updateProjectionMatrix();
}
function centerView(){view.yaw=state.yaw;view.pitch=.43;camReady=false}
function reset(){state=newDrive();centerView();keys.clear();releaseStick();if(vehicle)vehicle.update(state,view,0,true)}
$('center').onclick=centerView;$('reset').onclick=reset;
function dragStick(e){
 const r=$('joystick').getBoundingClientRect(),radius=r.width*.34,dx=e.clientX-r.left-r.width/2,dy=e.clientY-r.top-r.height/2,l=Math.hypot(dx,dy),f=l>radius?radius/l:1;
 const x=dx*f/radius,y=-dy*f/radius;
 // Radial dead-zone, but steering and throttle stay in BODY axes.
 const mag=Math.hypot(x,y),dead=.10,k=mag<=dead?0:(mag-dead)/(1-dead)/mag;
 joystick.x=x*k;joystick.y=y*k;
 $('stick').style.transform='translate(-50%,-50%) translate('+dx*f+'px,'+dy*f+'px)';
}
function releaseStick(){joystick.id=null;joystick.x=joystick.y=0;$('stick').style.transform='translate(-50%,-50%)'}
$('joystick').addEventListener('pointerdown',e=>{if(joystick.id!==null)return;e.preventDefault();joystick.id=e.pointerId;$('joystick').setPointerCapture(e.pointerId);dragStick(e)});
$('joystick').addEventListener('pointermove',e=>{if(e.pointerId===joystick.id){e.preventDefault();dragStick(e)}});
for(const event of ['pointerup','pointercancel','lostpointercapture'])$('joystick').addEventListener(event,e=>{if(e.pointerId===joystick.id)releaseStick()});
canvas.addEventListener('pointerdown',e=>{if(look||e.button>0)return;look={id:e.pointerId,x:e.clientX,y:e.clientY};canvas.setPointerCapture(e.pointerId);$('hint').style.opacity='0'});
canvas.addEventListener('pointermove',e=>{
 if(!look||look.id!==e.pointerId)return;const dx=e.clientX-look.x,dy=e.clientY-look.y;look.x=e.clientX;look.y=e.clientY;
 view.yaw=wrap(view.yaw-dx*.005);view.pitch=clamp(view.pitch+dy*.004,.10,.95);
});
for(const event of ['pointerup','pointercancel','lostpointercapture'])canvas.addEventListener(event,e=>{if(look&&look.id===e.pointerId)look=null});
const driveKeys=['KeyW','KeyA','KeyS','KeyD','ArrowUp','ArrowDown','ArrowLeft','ArrowRight'];
addEventListener('keydown',e=>{if(driveKeys.includes(e.code)){e.preventDefault();keys.add(e.code);$('hint').style.opacity='0'}if(e.code==='KeyR')reset();if(e.code==='KeyC')centerView()});
addEventListener('keyup',e=>keys.delete(e.code));
function clearInput(){keys.clear();releaseStick();look=null}
addEventListener('blur',clearInput);document.addEventListener('visibilitychange',clearInput);
function control(){
 const on=(...codes)=>Number(codes.some(k=>keys.has(k)));
 return {throttle:clamp(joystick.y+on('KeyW','ArrowUp')-on('KeyS','ArrowDown'),-1,1),steer:clamp(joystick.x+on('KeyD','ArrowRight')-on('KeyA','ArrowLeft'),-1,1)};
}
function buildOverview(){
 const cv=document.createElement('canvas');cv.width=cv.height=224;const g=cv.getContext('2d'),n=cv.width,img=g.createImageData(n,n),a=img.data;
 for(let j=0;j<n;j++)for(let i=0;i<n;i++){
   const x=(i/n*2-1)*HALF,z=(j/n*2-1)*HALF,h=height(x,z),off=(j*n+i)*4;
   let f=forestDensity(x,z);let color=lakeWater(x,z)?[76,111,111]:[115-f*43,139-f*34,84-f*13];
   if(pathDistance(x,z)<2.8)color=[158,138,101];
   if(asphaltDistance(x,z)<4.4&&(!lakeWater(x,z)||inBridge(x,z)))color=[88,90,84];
   a.set([...color,255],off);
 }g.putImageData(img,0,0);
 const map=v=>(v+HALF)/(2*HALF)*n;
 for(const p of world.points){g.fillStyle=p.kind==='tower'?'#e4c698':'#b2b3a2';g.fillRect(map(p.x-p.w/2),map(p.z-p.d/2),p.w/240*n,p.d/240*n)}
 g.fillStyle='#354f34';for(const t of world.treePoints){g.beginPath();g.arc(map(t.x),map(t.z),1.4,0,Math.PI*2);g.fill()}
 g.fillStyle='#e0decd';g.font='bold 13px system-ui';g.fillText('N',9,17);return cv;
}
function drawOverview(){
 const cv=$('minimap'),g=cv.getContext('2d'),n=cv.width,map=v=>(v+HALF)/(2*HALF)*n;
 g.drawImage(overview,0,0);g.save();g.translate(map(state.x),map(state.z));g.rotate(-state.yaw);
 g.beginPath();g.moveTo(0,-8);g.lineTo(5,6);g.lineTo(0,3);g.lineTo(-5,6);g.closePath();g.fillStyle='#ffd591';g.fill();g.strokeStyle='#26241f';g.lineWidth=1.5;g.stroke();g.restore();
 g.save();g.translate(map(state.x),map(state.z));g.rotate(-view.yaw);g.strokeStyle='#fff8d3bb';g.lineWidth=1.5;g.beginPath();g.moveTo(0,0);g.lineTo(0,-14);g.stroke();g.restore();
}
function blockedCamera(p){
 if(p.y<deckHeight(p.x,p.z)+.65)return true;
 for(const b of world.boxes){if(Math.abs(p.x-b.x)<b.w/2+.25&&Math.abs(p.z-b.z)<b.d/2+.25&&p.y>b.y-.3&&p.y<b.y+b.h+.3)return true}
 return false;
}
const sample=new T.Vector3();
function updateCamera(dt){
 center.set(state.x,vehicle.root.position.y+2.3,state.z);
 const d=innerWidth/innerHeight<1?15:12.8,flat=d*Math.cos(view.pitch);
 desired.set(center.x+Math.sin(view.yaw)*flat,center.y+d*Math.sin(view.pitch),center.z+Math.cos(view.yaw)*flat);
 desired.y=Math.max(desired.y,deckHeight(desired.x,desired.z)+1.05);
 // Follow a swept boom so the camera retracts near terrain and walls.
 let f=1;for(let t=.15;t<=1.001;t+=.05){sample.copy(center).lerp(desired,t);if(blockedCamera(sample)){f=Math.max(.15,t-.07);break}}
 desired.lerpVectors(center,desired,f);
 if(!camReady||f<.99){cameraPos.copy(desired);camReady=true}else cameraPos.lerp(desired,1-Math.exp(-9*dt));
 // During interpolation do not sink below the current terrain surface.
 cameraPos.y=Math.max(cameraPos.y,deckHeight(cameraPos.x,cameraPos.z)+.8);if(blockedCamera(cameraPos))cameraPos.copy(desired);
 camera.position.copy(cameraPos);camera.lookAt(center);
}
function setupSky(){
 const skyMat=new T.ShaderMaterial({side:T.BackSide,depthWrite:false,uniforms:{},vertexShader:`varying vec3 p; void main(){p=position;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}`,fragmentShader:`varying vec3 p; void main(){vec3 n=normalize(p);float a=smoothstep(-.04,.7,n.y);vec3 col=mix(vec3(.71,.77,.72),vec3(.30,.47,.64),a);vec3 s=normalize(vec3(-.65,.52,-.37));float sun=pow(max(dot(n,s),0.),110.);col+=vec3(.27,.19,.09)*sun;gl_FragColor=vec4(col,1.);
 #include <tonemapping_fragment>
 #include <colorspace_fragment>
 }`});
 const sky=new T.Mesh(new T.SphereGeometry(650,24,12),skyMat);scene.add(sky);
}
function setupShadow(){
 const cv=document.createElement('canvas');cv.width=cv.height=128;const g=cv.getContext('2d'),gr=g.createRadialGradient(64,64,8,64,64,64);gr.addColorStop(0,'#12150ec3');gr.addColorStop(.55,'#12150e54');gr.addColorStop(1,'#12150e00');g.fillStyle=gr;g.fillRect(0,0,128,128);
 shadow=new T.Mesh(new T.PlaneGeometry(5.8,8.5),new T.MeshBasicMaterial({map:new T.CanvasTexture(cv),transparent:true,depthWrite:false,opacity:.65,polygonOffset:true,polygonOffsetFactor:-1,polygonOffsetUnits:-2}));shadow.rotation.order='YXZ';scene.add(shadow);
}
function updateShadow(){
 const y=vehicle.root.position.y;shadow.position.set(state.x,y+.11,state.z);shadow.rotation.set(-Math.PI/2, state.yaw,0,'YXZ');
}
async function boot(){
 try{
   renderer=new T.WebGLRenderer({canvas,antialias:true,powerPreference:'high-performance'});renderer.setPixelRatio(Math.min(devicePixelRatio,1.5));renderer.outputColorSpace=T.SRGBColorSpace;renderer.toneMapping=T.ACESFilmicToneMapping;renderer.toneMappingExposure=1.15;
   scene=new T.Scene();scene.background=new T.Color(0xc4d0ca);scene.fog=new T.FogExp2(0xc4d0ca,.0048);
   camera=new T.PerspectiveCamera(62,1,.15,1000);
   scene.add(new T.HemisphereLight(0xcadbe4,0x74835e,1.85));
   sun=new T.DirectionalLight(0xffebcd,2.4);sun.position.set(-90,75,-55);scene.add(sun);setupSky();setupShadow();
   world=buildLandscape(scene);overview=buildOverview();vehicle=await loadVehicle(scene);
   vehicle.update(state,view,0,true);size();updateCamera(0);updateShadow();drawOverview();status.hidden=true;
   addEventListener('resize',()=>{size();camReady=false});
   let prev=0,hud=0;renderer.setAnimationLoop(now=>{
     const dt=prev?clamp((now-prev)/1000,0,.05):0;prev=now;elapsed+=dt;
     const {throttle,steer}=control();driveStep(state,throttle,steer,dt,world.boxes);
     vehicle.update(state,view,dt);updateCamera(dt);updateShadow();
     world.ripple.offset.set(elapsed*.013,elapsed*.008);
     if(elapsed-hud>.10){hud=elapsed;$('speed').textContent=String(Math.round(Math.abs(state.speed)*3.6));$('surface').textContent=(state.speed<-.15?'R · ':'')+(inBridge(state.x,state.z)?'BRIDGE':asphaltDistance(state.x,state.z)<4.7?'ASPHALT':pathDistance(state.x,state.z)<3?'DIRT ROAD':'GRASS');drawOverview()}
     renderer.render(scene,camera);
   });
 }catch(err){console.error(err);status.textContent='Could not load Dust Basin.\n'+err.message;const a=document.createElement('a');a.href='../../maps/';a.textContent='‹ Maps';a.style.color='#f1dfc0';status.append(a)}
}
boot();
