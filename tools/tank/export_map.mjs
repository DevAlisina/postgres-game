import * as T from 'three';
import {GLTFExporter} from 'three/addons/exporters/GLTFExporter.js';
import {createCanvas, ImageData} from '@napi-rs/canvas';
import {writeFileSync,mkdirSync} from 'node:fs';
import {buildLandscape} from './pages/landscape.mjs';
const out=process.argv[2];mkdirSync(out,{recursive:true});
globalThis.document={createElement:(tag)=>createCanvas(1,1)};
globalThis.HTMLCanvasElement=createCanvas(1,1).constructor;
globalThis.ImageData=ImageData;
globalThis.FileReader=class {readAsArrayBuffer(blob){blob.arrayBuffer().then(v=>{this.result=v;this.onloadend?.()})} readAsDataURL(blob){blob.arrayBuffer().then(v=>{this.result='data:'+blob.type+';base64,'+Buffer.from(v).toString('base64');this.onloadend?.()})}};
const scene=new T.Scene(),data=buildLandscape(scene);
console.log(data.counts,scene.children.length);
const manifest={boxes:data.boxes,counts:data.counts,parts:[],instances:[]};
const group=new Map(),statics=[];
for (const n of scene.children) {
 if(n.isInstancedMesh){
  const key=n.geometry.uuid+':'+n.material.uuid;
  let g=group.get(key);if(!g){g={mesh:new T.Mesh(n.geometry,n.material),groups:[]};group.set(key,g)}
  const transforms=[],m=new T.Matrix4(),p=new T.Vector3(),q=new T.Quaternion(),s=new T.Vector3(),c=new T.Color();
  for(let i=0;i<n.count;i++){n.getMatrixAt(i,m);m.decompose(p,q,s);n.getColorAt(i,c);transforms.push([...p.toArray(),...q.toArray(),...s.toArray(),...c.toArray()].map(v=>Math.round(v*10000)/10000))}
  g.groups.push(transforms);
 }else if(n.isMesh)statics.push(n);
}
async function save(name,nodes){
 const sc=new T.Scene();
 for(const n of nodes)sc.add(n.clone());
 const buffer=await new GLTFExporter().parseAsync(sc,{binary:true,onlyVisible:false});
 writeFileSync(out+'/'+name+'.glb',Buffer.from(buffer));console.log(name,buffer.byteLength)
}
// Store each mesh independently if large. Names are stable and map source remains deterministic.
for(let i=0;i<statics.length;i++){
 const n=statics[i],name='land_'+String(i).padStart(2,'0');n.name=name;
 await save(name,[n]);manifest.parts.push({file:name,ground:i===1});
}
let i=0;
for(const g of group.values()){
 const name='plant_'+String(i++).padStart(2,'0');g.mesh.name=name;
 await save(name,[g.mesh]);manifest.instances.push({file:name,groups:g.groups});
}
writeFileSync(out+'/map.json',JSON.stringify(manifest));
