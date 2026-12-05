import fs from 'node:fs';
import { buildLayout,modelNames } from './layout.mjs';
import { STAIR,H,RISER,TREAD,stairTreads } from './stairs.mjs';
const data=buildLayout();
const compact=(x)=>JSON.stringify(x,(_,v)=>typeof v==='number'?Math.round(v*1e5)/1e5:v);
for(const level of data){
 // Store separate per-floor data; Godot imports these JSON resources and builds the scene.
 fs.writeFileSync(new URL('../../game/block12/floor'+level.floor+'.json',import.meta.url),compact(level)+'\n');
}
fs.writeFileSync(new URL('../../game/block12/map.json',import.meta.url),compact({height:H,stair:STAIR,risers:RISER,tread:TREAD,treads:stairTreads(),models:modelNames})+'\n');
console.log('Exported',data.map(x=>[x.boxes.length,x.colliders.length,x.doors.length,x.props.length]));
