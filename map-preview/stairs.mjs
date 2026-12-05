// Shared stair geometry and walking surfaces. World coordinates in metres.
// Both the preview's geometry and collision/height logic use these dimensions.
export const H=3.35;
export const PLAYER_RADIUS=.16;
export const STAIR=Object.freeze({
  west:9.35,east:11.85,shaftEast:12, north:-2.10,turn:-.70,south:1.95,
  a0:9.35,a1:10.50,b0:10.70,b1:11.85,steps:10,rail:.045,
  hallWest:8, hallNorth:-3.4,hallSouth:3.4
});
const S=STAIR, R=PLAYER_RADIUS, EPS=1e-7;
export const RISER=H/(2*S.steps),TREAD=(S.south-S.turn)/S.steps;
export const stairRegions=Object.freeze({
  lower:{x0:S.a0,x1:S.a1,z0:S.turn,z1:S.south},
  upper:{x0:S.b0,x1:S.b1,z0:S.turn,z1:S.south},
  turn:{x0:S.west,x1:S.east,z0:S.north,z1:S.turn}
});
const center=(a,b)=>(a+b)/2;
const between=(v,a,b)=>v>=a-EPS&&v<=b+EPS;
const lane=(x,k,r=R)=>between(x,stairRegions[k].x0+r,stairRegions[k].x1-r);
export const stairSpawns=Object.freeze({
  hall:{x:8.65,z:0,yaw:-Math.PI/2},
  bottom:{x:center(S.a0,S.a1),z:2.72,yaw:0},
  top:{x:center(S.b0,S.b1),z:2.72,yaw:0}
});
export function eastSlabs(opening){
 // Inter-story slab is an exact geometric complement to the opening.
 if(!opening)return [{x0:8,x1:12,z0:-7.9,z1:7.9}];
 return [
   {x0:8,x1:12,z0:-7.9,z1:S.north},
   {x0:8,x1:12,z0:S.south,z1:7.9},
   {x0:8,x1:S.west,z0:S.north,z1:S.south}
 ];
}
export function stairTreads(){
 const t=[];
 for(const region of ['lower','upper'])for(let i=0;i<S.steps;i++){
   const r=stairRegions[region],lower=region==='lower';
   const z0=lower?S.south-(i+1)*TREAD:S.turn+i*TREAD;
   t.push({region,index:i,x0:r.x0,x1:r.x1,z0,z1:z0+TREAD,top:(i+1+(lower?0:S.steps))*RISER});
 }
 return t;
}
const TREADS=stairTreads();
// Exposed rails have a radius and balusters; the 16 cm player margin also
// keeps the camera from passing through stair edges.
export function buildStairGeometry(){
 const boxes=[],pipes=[],guards=[];
 const box=(m,x,y,z,w,h,d)=>boxes.push({m,x,y,z,w,h,d,rot:0});
 const pipe=(m,a,c,r=.032)=>pipes.push({m,a,c,r});
 const rail=(a,b,posts=5)=>{
   pipe('steel',a,b,.034);
   pipe('dark',[a[0],a[1]-.43,a[2]],[b[0],b[1]-.43,b[2]],.022);
   for(let i=0;i<=posts;i++){
     const t=i/posts, p=a.map((v,k)=>v+(b[k]-v)*t);
     pipe('steel',[p[0],p[1]-.98,p[2]],p,.024);
   }
 };
 for(const t of TREADS){
   const h=.215,z=center(t.z0,t.z1),x=center(t.x0,t.x1),w=t.x1-t.x0;
   // Closed riser slabs with a narrow continuous support beam beneath each flight.
   box('concrete',x,t.top-h/2,z,w,h,TREAD);
   const edge=t.region==='lower'?t.z1-.027:t.z0+.027;
   box('hazard',x,t.top+.006,edge,w-.035,.012,.047);
 }
 box('concrete',center(S.west,S.east),H/2-.105,center(S.north,S.turn),S.east-S.west,.21,S.turn-S.north);
 // Two slanted structural stringers per flight.
 for(const k of ['lower','upper']){
   const r=stairRegions[k],a=k==='lower'?0:H/2,b=a+H/2;
   const za=k==='lower'?S.south:S.turn,zb=k==='lower'?S.turn:S.south;
   for(const x of [r.x0+.14,r.x1-.14])
     pipe('dark',[x,a-.055,za],[x,b-.055,zb],.084);
   for(const x of [r.x0+.028,r.x1-.028])
     rail([x,a+.98,za],[x,b+.98,zb],6);
 }
 // Turn landing has guardrails on its three open edges.
 const y=H/2+.98;
 rail([S.west+.028,y,S.turn],[S.west+.028,y,S.north+.028],3);
 rail([S.east-.028,y,S.turn],[S.east-.028,y,S.north+.028],3);
 rail([S.west+.028,y,S.north+.028],[S.east-.028,y,S.north+.028],5);
 // Supports at the corners of the half landing; the core remains visually open below.
 for(const x of [S.west+.14,S.east-.14])pipe('dark',[x,.02,S.north+.13],[x,H/2-.21,S.north+.13],.075);
 // Both floor edges have genuine guards: the ONLY interrupted span is the
 // corresponding entrance to the lower/upper flight.
 const guardAt=(y0,open)=>{
   const h=y0+.98, x=S.west-.035,z0=S.north-.035,z1=S.south+.035;
   rail([x,h,z0],[x,h,z1],8);
   rail([x,h,z0],[S.east,h,z0],5);
   if(open==='lower')rail([S.a1+.025,h,z1],[S.east,h,z1],3);
   else rail([x,h,z1],[S.b0-.025,h,z1],3);
 };
 for(const [y,k]of [[0,'lower'],[H,'upper']]){
   const start=pipes.length;guardAt(y,k);guards.push(pipes.splice(start));
 }
 return {boxes,pipes,guards};
}
function rawRegion(x,z){
 if(x<S.west-EPS||x>S.shaftEast||z<S.north-EPS||z>S.south+EPS)return 'hall';
 if(z<S.north+R||x<S.west+R||x>S.east-R)return null;
 if(z<S.turn){
   // Do not let the player corner-cut through the center rail at its end.
   if(z>S.turn-R&&!lane(x,'lower')&&!lane(x,'upper'))return null;
   return 'turn';
 }
 if(lane(x,'lower'))return 'lower';
 if(lane(x,'upper'))return 'upper';
 return null;
}
function nearGuard(x,z,floor){
 if(!between(x,S.west-R,S.shaftEast)||!between(z,S.north-R,S.south+R))return false;
 // On the south landing, only the actual entrance lane can approach the opening.
 if(z>=S.south-EPS&&lane(x,floor===0?'lower':'upper'))return false;
 return true;
}
export function surfaceAt(x,z,floor){
 const region=rawRegion(x,z);
 if(region===null)return null;
 if(region==='hall')return nearGuard(x,z,floor)?null:{region,y:floor*H,floor};
 if(region==='turn')return {region,y:H/2,floor};
 const ts=TREADS.filter(t=>t.region===region&&between(z,t.z0,t.z1));
 if(!ts.length)return null;
 return {region,y:Math.max(...ts.map(t=>t.top)),floor};
}
function clearWalls(layout,x,z,floor){
 if(x<-11.71||x>11.71||z<-7.61||z>7.61)return false;
 return !layout[floor].walls.some(w=>Math.abs(x-w.x)<w.w/2+R&&Math.abs(z-w.z)<w.d/2+R);
}
export function flatWalkable(layout,x,z,floor){
 const s=surfaceAt(x,z,floor);
 return s?.region==='hall'&&clearWalls(layout,x,z,floor);
}
export function spawnState(layout,x,z,floor){
 if(!flatWalkable(layout,x,z,floor))return null;
 return {x,z,y:floor*H,floor,region:'hall'};
}
export function attemptWalk(layout,state,x,z){
 let floor=state.floor;
 // On exiting from a flight onto its full landing, choose the corresponding floor.
 if(rawRegion(x,z)==='hall'&&state.region!=='hall'){
   if(state.region==='turn')return null;
   floor=state.region==='lower'?0:1;
 }
 const s=surfaceAt(x,z,floor);if(!s)return null;
 const a=state.region,b=s.region;
 if(a!==b){
   if(a==='hall'){
     if(b!==(floor===0?'lower':'upper')||state.z<S.south-EPS||z>S.south+EPS)return null;
   }else if(b==='hall'){
     if(z<S.south-EPS||state.z>S.south+EPS)return null;
   }else if(a!=='turn'&&b!=='turn')return null;
 }
 // Never step through guardrails, climb sideways onto a flight, or drop a story.
 if(Math.abs(s.y-state.y)>RISER+.018)return null;
 const collisionFloor=b==='hall'?floor:s.y<H/2?0:1;
 if(!clearWalls(layout,x,z,collisionFloor))return null;
 return {x,z,y:s.y,floor,region:b};
}
export function moveWalk(layout,state,dx,dz){
 // Substeps keep collision exact even with low frame rates or diagonal movement.
 const n=Math.max(1,Math.ceil(Math.max(Math.abs(dx),Math.abs(dz))/.055));
 for(let i=0;i<n;i++){
   if(dx)state=attemptWalk(layout,state,state.x+dx/n,state.z)||state;
   if(dz)state=attemptWalk(layout,state,state.x,state.z+dz/n)||state;
 }
 return state;
}
