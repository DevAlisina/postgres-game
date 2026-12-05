import assert from 'node:assert/strict';
import {buildLayout} from './layout.mjs';
import {H,STAIR,RISER,TREAD,stairTreads,eastSlabs,buildStairGeometry,flatWalkable,spawnState,moveWalk,stairSpawns,surfaceAt} from './stairs.mjs';
const levels=buildLayout(),step=.11,S=STAIR;
const treads=stairTreads();
assert.equal(treads.length,20);
assert.ok(Math.abs(treads.at(-1).top-H)<1e-8);
assert.equal(treads[9].top,H/2);
// The second story slab and lower ceiling do not intersect the stair void.
const hole={x0:S.west,x1:S.shaftEast,z0:S.north,z1:S.south};
const overlap=(a,b)=>Math.max(a.x0,b.x0)<Math.min(a.x1,b.x1)-1e-8&&Math.max(a.z0,b.z0)<Math.min(a.z1,b.z1)-1e-8;
assert.ok(eastSlabs(true).every(r=>!overlap(r,hole)));
const area=eastSlabs(true).reduce((a,r)=>a+(r.x1-r.x0)*(r.z1-r.z0),0);
assert.ok(Math.abs(area+(hole.x1-hole.x0)*(hole.z1-hole.z0)-4*15.8)<1e-8);
const rect=b=>({x0:b.x-b.w/2,x1:b.x+b.w/2,z0:b.z-b.d/2,z1:b.z+b.d/2});
for(const b of levels[0].ceiling)assert.ok(!overlap(rect(b),hole),'ceiling intrudes into stairs');
for(const b of levels[1].boxes.filter(b=>b.surface&&b.y<0))assert.ok(!overlap(rect(b),hole),'floor intrudes into stairs');
assert.ok(levels[1].ceiling.some(b=>overlap(rect(b),hole)),'top floor roof absent');
for(const t of treads){
 const x=(t.x0+t.x1)/2,z=(t.z0+t.z1)/2;
 assert.ok(Math.abs(surfaceAt(x,z,0).y-t.top)<1e-8,'tread differs from support height');
}
// Every room remains reachable via normal same-floor movement.
for(const L of levels){
 const nx=218,nz=144,grid=new Uint8Array(nx*nz),idx=(x,z)=>z*nx+x;
 const coord=(i,j)=>[-12+(i+.5)*step,-7.9+(j+.5)*step];
 for(let z=0;z<nz;z++)for(let x=0;x<nx;x++){
   const [X,Z]=coord(x,z);
   if(!flatWalkable(levels,X,Z,L.floor))grid[idx(x,z)]=1;
 }
 const pt=(x,z)=>[Math.floor((x+12)/step),Math.floor((z+7.9)/step)];
 const start=pt(-10.35,.1),queue=[start];assert.equal(grid[idx(...start)],0);grid[idx(...start)]=2;
 for(let i=0;i<queue.length;i++){
   const [x,z]=queue[i];for(const [a,b] of [[x-1,z],[x+1,z],[x,z-1],[x,z+1]])if(a>=0&&a<nx&&b>=0&&b<nz&&grid[idx(a,b)]===0){grid[idx(a,b)]=2;queue.push([a,b]);}
 }
 for(const p of L.rooms){assert.ok(spawnState(levels,p.x,p.z,L.floor),'invalid spawn '+p.name);assert.equal(grid[idx(...pt(p.x,p.z))],2,'unreachable '+p.name);}
 console.log('PASS: floor',L.floor+1,L.rooms.length,'reachable room waypoints');
}
// Simulate walking each direction at 20 and 60 FPS. No warps or height jumps.
for(const fps of [20,60]){
 let state=spawnState(levels,stairSpawns.bottom.x,stairSpawns.bottom.z,0);
 const velocity=2.65/fps;
 const heights=new Set([0]);
 function walkTo(x,z){
   for(let i=0;i<1000&&Math.hypot(x-state.x,z-state.z)>.000001;i++){
     const dx=x-state.x,dz=z-state.z,d=Math.hypot(dx,dz),k=Math.min(1,velocity/d),prev=state;
     state=moveWalk(levels,state,dx*k,dz*k);
     assert.ok(Math.abs(state.y-prev.y)<=RISER+.018,'unstable height');
     heights.add(Math.round(state.y/RISER));
     assert.ok(Math.hypot(state.x-prev.x,state.z-prev.z)>1e-8,'blocked route '+JSON.stringify(state)+' toward '+x+','+z);
   }
   assert.ok(Math.hypot(x-state.x,z-state.z)<1e-6,'failed to reach waypoint');
 }
 const a=stairSpawns.bottom,b=stairSpawns.top,z=-1.37;
 walkTo(a.x,z);walkTo(b.x,z);walkTo(b.x,b.z);
 assert.equal(state.floor,1);assert.equal(state.region,'hall');assert.equal(state.y,H);
 assert.equal(heights.size,21,'missed a tread during ascent');
 walkTo(b.x,z);walkTo(a.x,z);walkTo(a.x,a.z);
 assert.equal(state.floor,0);assert.equal(state.region,'hall');assert.equal(state.y,0);
 console.log('PASS: ascend and descend at',fps,'FPS, all 20 risers');
}
// Guardrail collision: walking laterally from aisle, entering the incorrect
// flight on either story, and jumping across central gap are refused.
let a=spawnState(levels,8.65,0,0);a=moveWalk(levels,a,1.5,0);assert.ok(a.x<S.west&&a.y===0);
a=spawnState(levels,stairSpawns.top.x,2.72,0);a=moveWalk(levels,a,0,-1.8);assert.equal(a.region,'hall');assert.equal(a.floor,0);
a=spawnState(levels,stairSpawns.bottom.x,2.72,1);a=moveWalk(levels,a,0,-1.8);assert.equal(a.region,'hall');assert.equal(a.floor,1);
a=spawnState(levels,stairSpawns.bottom.x,2.72,0);a=moveWalk(levels,a,0,-1.7);assert.equal(a.region,'lower');a=moveWalk(levels,a,1.6,0);assert.equal(a.region,'lower');
console.log('PASS: fall prevention, rail collision and correct entrance');
console.log('Stair:',treads.length,'risers',RISER.toFixed(4),'m; tread',TREAD.toFixed(3),'m; geometry',buildStairGeometry().boxes.length,'boxes');
