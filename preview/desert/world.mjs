// Shared deterministic terrain and driving math, independent of DOM / renderer.
export const HALF = 120, WATER = .42, ROAD_Z = 12;
export const BRIDGE = {x0:10,x1:90,z:ROAD_Z,halfWidth:4.6,y:2.5};
export const SPAWN = {x:-86,z:ROAD_Z,yaw:-Math.PI/2};
export const clamp=(v,a,b)=>Math.min(b,Math.max(a,v));
export const lerp=(a,b,t)=>a+(b-a)*t;
export const smooth=(a,b,v)=>{const t=clamp((v-a)/(b-a),0,1);return t*t*(3-2*t)};
export const wrap=a=>Math.atan2(Math.sin(a),Math.cos(a));
export const damp=(a,b,rate,dt)=>lerp(a,b,1-Math.exp(-rate*dt));
export const moveToward=(v,t,max)=>v+clamp(t-v,-max,max);
export function rng(seed=7382){let s=seed>>>0;return ()=>{s=(Math.imul(s,1664525)+1013904223)>>>0;return s/4294967296}}
export const lakeRadius=(x,z)=>Math.hypot((x-50)/33,(z-12)/26);
export function height(x,z){
  const long=2.9+1.25*Math.sin(x*.027+z*.009)+1.35*Math.cos(z*.039-x*.012);
  const hills=2.5*Math.exp(-((x+68)**2+(z+76)**2)/1150)+3.7*Math.exp(-((x-64)**2+(z-82)**2)/1700);
  const detail=.32*Math.sin(x*.105+z*.071)+.21*Math.cos(z*.14-x*.045);
  // Road uses gently graded shoulders; the basin is carved AFTER the road.
  const grade=2.5 + .15*Math.sin((x-50)*.045)*smooth(40,60,Math.abs(x-50));
  let h=lerp(grade,long+hills+detail,smooth(4.8,23,Math.abs(z-ROAD_Z)));
  const r=lakeRadius(x,z);
  h=lerp(-1.3+2.0*r*r,h,smooth(.66,1.21,r));
  return h;
}
export function inBridge(x,z){return x>=BRIDGE.x0 && x<=BRIDGE.x1 && Math.abs(z-BRIDGE.z)<=BRIDGE.halfWidth}
export function deckHeight(x,z){
  if(inBridge(x,z)) return Math.max(height(x,z),BRIDGE.y);
  return height(x,z);
}
// Main avenue remains connected to the bridge. Side streets define town blocks.
export const townStreets=[
 [[-102,-77],[-102,83]],
 [[-62,-77],[-62,83]],
 [[-22,-77],[-22,83]],
 [[-110,-42],[-14,-42]],
 [[-110,56],[-14,56]],
 [[105,-70],[105,70]]
];
export const dirtPaths=[
 [[-102,-77],[-86,-93],[-44,-104],[8,-96],[45,-88],[88,-86],[105,-70]],
 [[-102,83],[-83,100],[-35,106],[6,96],[38,86],[77,83],[105,70]],
 [[-22,-77],[8,-69],[27,-58],[61,-58],[86,-46],[105,-38]],
 [[-22,83],[0,71],[23,65],[48,62],[78,55],[105,45]]
];
export function distanceToSegment(x,z,a,b){const dx=b[0]-a[0],dz=b[1]-a[1];const t=clamp(((x-a[0])*dx+(z-a[1])*dz)/(dx*dx+dz*dz),0,1);return Math.hypot(x-a[0]-dx*t,z-a[1]-dz*t)}
function networkDistance(x,z,paths){let d=Infinity;for(const p of paths)for(let i=1;i<p.length;i++)d=Math.min(d,distanceToSegment(x,z,p[i-1],p[i]));return d}
export function pathDistance(x,z){return networkDistance(x,z,dirtPaths)}
export function asphaltDistance(x,z){return Math.min(Math.abs(z-ROAD_Z),networkDistance(x,z,townStreets))}
export function isRoad(x,z){return asphaltDistance(x,z)<5.4||pathDistance(x,z)<3.6}
export function forestDensity(x,z){
 const edge=smooth(60,111,Math.max(Math.abs(x),Math.abs(z)));
 const bank=1-smooth(1.10,1.65,lakeRadius(x,z));
 const groves=.5+.5*Math.sin(x*.049+z*.021)*Math.cos(z*.052-x*.018);
 return clamp(.23+edge*.53+bank*.34+groves*.24,0,1);
}
export function lakeWater(x,z){return Math.hypot((x-50)/36,(z-12)/29)<1&&height(x,z)<WATER+.13}
export function wet(x,z){return !inBridge(x,z)&&lakeWater(x,z)}
export function canOccupy(x,z,yaw,boxes){
  // Several footprint samples, using the same terrain and obstacles as rendering.
  const c=Math.cos(yaw),s=Math.sin(yaw);
  for(const [u,v] of [[0,0],[-1.65,-2.5],[1.65,-2.5],[-1.65,2.5],[1.65,2.5],[0,-3],[0,3],[-1.9,0],[1.9,0]]){
    const px=x+c*u+s*v,pz=z-s*u+c*v;
    if(Math.abs(px)>HALF-1||Math.abs(pz)>HALF-1||wet(px,pz))return false;
    
  }
  // Separating axis test for the oriented hull versus static AABBs. This
  // catches small obstacles that could slip between footprint samples.
  const hw=2.02,hl=3.12,ac=Math.abs(c),as=Math.abs(s);
  for(const b of boxes){
    const dx=b.x-x,dz=b.z-z,bw=b.w/2+.12,bd=b.d/2+.12;
    if(Math.abs(dx)>bw+hw*ac+hl*as||Math.abs(dz)>bd+hw*as+hl*ac)continue;
    if(Math.abs(dx*c-dz*s)>hw+bw*ac+bd*as||Math.abs(dx*s+dz*c)>hl+bw*as+bd*ac)continue;
    return false;
  }
  return true;
}
export function newDrive(){return {...SPAWN,speed:0,turn:0,distance:0,left:0,right:0}}
export function driveStep(state,throttle,steer,dt,boxes=[]){
  dt=clamp(dt,0,.05);
  throttle=clamp(throttle,-1,1);steer=clamp(steer,-1,1);
  const road=asphaltDistance(state.x,state.z)<4.7;
  const target=throttle*(throttle>=0?(road?9.0:6.5):3.2);
  const slowing=Math.abs(target)<Math.abs(state.speed)||target*state.speed<0;
  state.speed=moveToward(state.speed,target,(slowing?4.8:2.2)*dt);
  state.turn=damp(state.turn,-steer*(.62-.18*clamp(Math.abs(state.speed)/9,0,1)),5,dt);
  const nextYaw=wrap(state.yaw+state.turn*dt);
  const oldYaw=state.yaw;
  if(canOccupy(state.x,state.z,nextYaw,boxes))state.yaw=nextYaw;else state.turn=0;
  const dx=-Math.sin(state.yaw)*state.speed*dt,dz=-Math.cos(state.yaw)*state.speed*dt;
  if(canOccupy(state.x+dx,state.z+dz,state.yaw,boxes)){state.x+=dx;state.z+=dz;}
  else {state.speed=0;}
  const d=state.speed*dt,rotation=wrap(state.yaw-oldYaw);
  state.distance+=d;state.left+=d-rotation*1.55;state.right+=d+rotation*1.55;
  return state;
}
