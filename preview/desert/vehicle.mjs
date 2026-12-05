import * as T from 'three';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {deckHeight,damp,wrap,clamp} from './world.mjs';

// Reuse the approved asset exactly. Only the runtime pose changes.
// Repeated track meshes are instanced rather than submitted as hundreds of draws.
export async function loadVehicle(scene){
 const {scene:model}=await new GLTFLoader().loadAsync('../tank/models/154_sector07_tank.glb');
 const base=model.getObjectByName('VehicleRoot'),chassis=model.getObjectByName('Chassis'),turret=model.getObjectByName('TurretYaw'),tube=model.getObjectByName('TubeElevation');
 if(!base||!chassis||!turret||!tube||turret.parent!==base||tube.parent!==turret)throw Error('Tank pivot hierarchy not found');
 const wheels=[],paths={L:[],R:[]},source=[];
 for(const n of [...chassis.children]){
   const wheel=n.name.match(/^(?:EndWheel|Wheel)_([LR])_\d+$/);
   if(wheel){wheels.push({node:n,side:wheel[1],rest:n.quaternion.clone(),radius:n.name.startsWith('End')?.65:.52});continue}
   const m=n.name.match(/^(Tread|TreadEdge)_([LR])_(\d+)$/);
   if(!m||!n.isMesh)continue;
   n.updateMatrix();source.push({node:n,edge:m[1]==='TreadEdge',side:m[2],index:+m[3],rest:n.matrix.clone()});
   if(m[1]==='Tread')paths[m[2]][+m[3]]={p:n.position.clone(),q:n.quaternion.clone()};
 }
 if(!paths.L.length||paths.L.length!==paths.R.length||paths.L.some(p=>!p)||paths.R.some(p=>!p))throw Error('Track visual nodes not found');
 const groups=new Map();
 for(const entry of source){
   const n=entry.node,key=n.geometry.uuid+':'+n.material.uuid;
   if(!groups.has(key))groups.set(key,[]);
   const ref=paths[entry.side][entry.index],refMatrix=new T.Matrix4().compose(ref.p,ref.q,new T.Vector3(1,1,1));
   entry.offset=refMatrix.invert().multiply(entry.rest);groups.get(key).push(entry);
 }
 const tracks=[];
 for(const list of groups.values()){
   const mesh=new T.InstancedMesh(list[0].node.geometry,list[0].node.material,list.length);
   mesh.instanceMatrix.setUsage(T.DynamicDrawUsage);
   list.forEach((v,i)=>{mesh.setMatrixAt(i,v.rest);chassis.remove(v.node)});
   mesh.computeBoundingSphere();mesh.frustumCulled=false;mesh.castShadow=true;chassis.add(mesh);tracks.push({mesh,list});
 }
 model.traverse(n=>{if(n.isMesh){n.castShadow=true;n.receiveShadow=true}});
 const root=new T.Group(),heading=new T.Group(),tilt=new T.Group();
 root.add(heading);heading.add(tilt);tilt.add(model);scene.add(root);
 let initial=true,turretYaw=0,tubeTilt=0;
 const q=new T.Quaternion(),pos=new T.Vector3(),one=new T.Vector3(1,1,1),mat=new T.Matrix4(),axis=new T.Vector3(1,0,0);
 // Distance is a visual tread cycle. It is not a vehicle physics simulation.
 function animateTracks(state){
   for(const w of wheels)w.node.quaternion.copy(w.rest).multiply(q.setFromAxisAngle(axis,-(w.side==='L'?state.left:state.right)/w.radius));
   for(const {mesh,list} of tracks){
     list.forEach((v,i)=>{
       const path=paths[v.side],len=path.length,travel=v.side==='L'?state.left:state.right;
       const f=((v.index-travel/.15)%len+len)%len,a=Math.floor(f),b=(a+1)%len,t=f-a;
       pos.copy(path[a].p).lerp(path[b].p,t);q.copy(path[a].q).slerp(path[b].q,t);mat.compose(pos,q,one).multiply(v.offset);mesh.setMatrixAt(i,mat);
     });mesh.instanceMatrix.needsUpdate=true;
   }
 }
 function update(state,view,dt,snap=false){
   const x=state.x,z=state.z,yaw=state.yaw,s=Math.sin(yaw),c=Math.cos(yaw);
   const front=deckHeight(x-s*2.5,z-c*2.5),rear=deckHeight(x+s*2.5,z+c*2.5);
   const left=deckHeight(x-c*1.65,z+s*1.65),right=deckHeight(x+c*1.65,z-s*1.65);
   const h=Math.max(deckHeight(x,z),(front+rear+left+right)/4);
   const pitch=clamp(Math.atan2(front-rear,5),-.35,.35),roll=clamp(Math.atan2(right-left,3.3),-.35,.35);
   if(initial||snap){root.position.set(x,h,z);tilt.rotation.set(pitch,0,roll);turretYaw=0;tubeTilt=0;initial=false}
   root.position.x=x;root.position.z=z;root.position.y=damp(root.position.y,h,12,dt);
   heading.rotation.y=yaw;
   tilt.rotation.x=damp(tilt.rotation.x,pitch,9,dt);tilt.rotation.z=damp(tilt.rotation.z,roll,9,dt);
   // Display-only articulation; view and driving heading never modify each other.
   const relative=wrap(view.yaw-yaw);
   turretYaw=wrap(turretYaw+clamp(wrap(relative-turretYaw),-1.5*dt,1.5*dt));
   tubeTilt=damp(tubeTilt,clamp(.43-view.pitch,-.18,.23),5,dt);
   turret.rotation.y=turretYaw;tube.rotation.x=tubeTilt;
   animateTracks(state);
 }
 return {root,update,tracks:source.length,groups:tracks.length,wheels:wheels.length};
}
