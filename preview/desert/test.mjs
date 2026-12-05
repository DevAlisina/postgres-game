import assert from 'node:assert/strict';
import {HALF,WATER,ROAD_Z,BRIDGE,SPAWN,height,deckHeight,wet,asphaltDistance,townStreets,forestDensity,canOccupy,newDrive,driveStep,wrap} from './world.mjs';
const sim=(s,t,r,seconds,boxes=[],dt=1/60)=>{for(let i=0;i<Math.round(seconds/dt);i++)driveStep(s,t,r,dt,boxes);return s};
const near=(a,b,e=1e-5)=>assert(Math.abs(a-b)<e,`${a} != ${b}`);
assert.equal(HALF*2,240);
assert(height(50,12)<WATER);
assert.equal(deckHeight(50,12),BRIDGE.y);
assert.equal(wet(50,12),false);
assert.equal(wet(50,20),true);
assert(height(-102,39)<WATER,'This dry valley is below the lake surface elevation');
assert(!wet(-102,39),'Dry low ground outside the lake must remain traversable');
assert(townStreets.length===6);
for(const [a,b] of townStreets){
 const yaw=Math.atan2(a[0]-b[0],a[1]-b[1]);
 for(let i=0;i<=100;i++){const t=i/100,x=a[0]+(b[0]-a[0])*t,z=a[1]+(b[1]-a[1])*t;
   assert(asphaltDistance(x,z)<1e-7);assert(canOccupy(x,z,yaw,[]));
 }
}
assert(forestDensity(-115,-110)>forestDensity(-62,12));
assert(canOccupy(SPAWN.x,SPAWN.z,SPAWN.yaw,[]));
let s=newDrive();sim(s,0,1,2);near(s.x,SPAWN.x);near(s.z,SPAWN.z);assert(wrap(s.yaw-SPAWN.yaw)<-.8);assert(s.left>0&&s.right<0);
s=newDrive();sim(s,1,0,1);assert(s.speed>1&&s.speed<3);assert(s.x>SPAWN.x&&s.x<SPAWN.x+2);
sim(s,1,0,4);assert(s.speed<=9);near(s.z,SPAWN.z);
sim(s,0,0,3);near(s.speed,0);
s=newDrive();sim(s,-1,0,5);assert(s.x<SPAWN.x-5);assert(s.speed>=-3.2);near(s.z,SPAWN.z);
s=newDrive();sim(s,1,0,23);assert(s.x>90&&s.x<117);near(s.z,ROAD_Z);assert(s.speed>0);
s=newDrive();sim(s,1,0,40);assert(s.x<=HALF-4);near(s.speed,0);
const wall={x:-70,z:ROAD_Z,w:2,d:15};
s=newDrive();sim(s,1,0,10,[wall]);assert(s.x<-73);near(s.speed,0);
assert(!canOccupy(-80,12,-Math.PI/2,[{x:-78.7,z:12.9,w:.1,d:.1}]));
assert(!canOccupy(50,20,0,[]));
const rail=[{x:50,z:ROAD_Z+4.44,w:80,d:.32},{x:50,z:ROAD_Z-4.44,w:80,d:.32}];
s=newDrive();sim(s,1,0,23,rail);assert(s.x>90,'Bridge must be fully passable');
s={...newDrive(),x:50,z:12,yaw:0};sim(s,1,0,10,rail);assert(s.z>=9.8,'Do not drive through the bridge rail');
let maxSlope=0;
for(let z=-119;z<=119;z+=1)for(let x=-119;x<=119;x+=1){assert(Number.isFinite(height(x,z)));maxSlope=Math.max(maxSlope,Math.abs(height(x+1,z)-height(x,z)),Math.abs(height(x,z+1)-height(x,z)))}
assert(maxSlope<.7,`Terrain slope too abrupt: ${maxSlope}`);
const a=sim(newDrive(),1,0,5,[],1/30),b=sim(newDrive(),1,0,5,[],1/60);assert(Math.abs(a.x-b.x)<.2);
console.log('PASS: terrain slope, lake, bridge crossing, rails, spawn, acceleration, reverse, stationary steering, track direction, no strafing, collision, limits, frame-rate independence. Max height change per unit:',maxSlope.toFixed(3));
