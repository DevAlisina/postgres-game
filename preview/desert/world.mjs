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
export const dirtPaths=[
  [[-102,12],[-96,-10],[-90,-34],[-76,-53],[-48,-56],[-22,-79],[14,-96],[57,-91],[100,-71]],
  [[-42,12],[-48,35],[-67,51],[-69,78],[-35,99],[6,96],[38,75],[77,67],[103,47],[105,12]],
  [[-90,-34],[-56,-27],[-23,-25],[0,-42],[28,-54],[61,-52],[83,-34],[103,-14],[105,12]]
];
export function distanceToSegment(x,z,a,b){const dx=b[0]-a[0],dz=b[1]-a[1];const t=clamp(((x-a[0])*dx+(z-a[1])*dz)/(dx*dx+dz*dz),0,1);return Math.hypot(x-a[0]-dx*t,z-a[1]-dz*t)}
export function pathDistance(x,z){let d=Infinity;for(const p of dirtPaths)for(let i=1;i<p.length;i++)d=Math.min(d,distanceToSegment(x,z,p[i-1],p[i]));return d}
export function isRoad(x,z){return Math.abs(z-ROAD_Z)<5 || pathDistance(x,z)<3.3}
export function wet(x,z){return !inBridge(x,z)&&height(x,z)<WATER+.13}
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
  const road=Math.abs(state.z-ROAD_Z)<4.7;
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
