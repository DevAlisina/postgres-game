// Rebuild the original Sector 07 procedural art as glTF 2.0 binary assets.
// Requires Node and @napi-rs/canvas (npm install --no-save @napi-rs/canvas).
const fs=require('fs'),path=require('path'),vm=require('vm');
const {createCanvas}=require('@napi-rs/canvas');
const root=path.resolve(__dirname,'../../game/sector07');
const sandbox={module:{exports:{}},document:{querySelector(){return {getContext(){return null}}},createElement(){return createCanvas(1,1)}},Math,console};
vm.runInNewContext(fs.readFileSync(path.join(__dirname,'source.js'),'utf8'),sandbox);
const {kit,materials,atlas,worldVerts,lamps,solids,blocks,modelCount}=sandbox.module.exports;
const slug=s=>s.toLowerCase().replace(/[^a-z0-9]+/g,'_').replace(/^_|_$/g,'');
const matNames=Object.keys(materials);const tileData=new Map();
const metal=new Set(['patina','oxide','blacksteel','brass','riveted','roofsheet','rib','rust','dark']);
const glass=new Set(['glass','glasslit']);
for(const [name,id] of Object.entries(materials)){
 const tile=createCanvas(128,128),ctx=tile.getContext('2d');ctx.drawImage(atlas,id%8*128,(id>>3)*128,128,128,0,0,128,128);
 const rgb=ctx.getImageData(0,0,128,128).data,normal=createCanvas(128,128),nc=normal.getContext('2d'),ni=nc.createImageData(128,128);
 const rough=createCanvas(128,128),rc=rough.getContext('2d'),ri=rc.createImageData(128,128);
 const sample=(x,y)=>{const i=(((y+128)%128)*128+(x+128)%128)*4;return (rgb[i]*.2126+rgb[i+1]*.7152+rgb[i+2]*.0722)/255};
 for(let y=0;y<128;y++)for(let x=0;x<128;x++){
  let dx=(sample(x-1,y)-sample(x+1,y))*.75,dy=(sample(x,y-1)-sample(x,y+1))*.75,l=Math.hypot(dx,dy,1),i=(y*128+x)*4;
  ni.data.set([Math.round((dx/l*.5+.5)*255),Math.round((dy/l*.5+.5)*255),Math.round((.5/l+.5)*255),255],i);
  ri.data.set([255,Math.round(165+65*(1-sample(x,y))),metal.has(name)?155:0,255],i);
 }
 nc.putImageData(ni,0,0);rc.putImageData(ri,0,0);
 tileData.set(id,{name,albedo:tile.toBuffer('image/png'),normal:normal.toBuffer('image/png'),rough:rough.toBuffer('image/png')});
}
function writeGLB(file,groups,isWorld=false){
 let doc={asset:{version:'2.0',generator:'Sector 07 procedural art / Godot conversion'},scene:0,scenes:[{nodes:[]}],nodes:[],meshes:[],materials:[],textures:[],images:[],samplers:[{wrapS:10497,wrapT:10497,magFilter:9729,minFilter:9987}],buffers:[{byteLength:0}],bufferViews:[],accessors:[]};let chunks=[],offset=0,mt=new Map(),tx=new Map();
 function view(buf,target){let i=doc.bufferViews.length;doc.bufferViews.push({buffer:0,byteOffset:offset,byteLength:buf.length,...(target?{target}:{})});chunks.push(buf);offset+=buf.length;let p=(4-offset%4)%4;if(p){chunks.push(Buffer.alloc(p));offset+=p}return i}
 function accessor(arr,type,min,max){const index=arr instanceof Uint32Array||arr instanceof Uint16Array;let v=view(Buffer.from(arr.buffer,arr.byteOffset,arr.byteLength),index?34963:34962),i=doc.accessors.length;doc.accessors.push({bufferView:v,componentType:index?(arr instanceof Uint16Array?5123:5125):5126,count:arr.length/(type==='VEC3'?3:type==='VEC2'?2:1),type,...(min?{min,max}:{})});return i}
 function texture(id,kind){let key=id+':'+kind;if(tx.has(key))return tx.get(key);let tile=tileData.get(id),i=doc.images.length;doc.images.push({name:tile.name+'_'+kind,bufferView:view(tile[kind]),mimeType:'image/png'});let j=doc.textures.length;doc.textures.push({sampler:0,source:i});tx.set(key,j);return j}
 function material(id,em){let key=id+':'+em;if(mt.has(key))return mt.get(key);const name=matNames[id],base=texture(id,'albedo'),isGlass=glass.has(name),wet=isWorld&&['asphalt','paving'].includes(name),m={name:name+(em?'_emissive_'+em:'')+(wet?'_wet':''),doubleSided:true,pbrMetallicRoughness:{baseColorTexture:{index:base},metallicFactor:metal.has(name)?1:isGlass?.22:0,roughnessFactor:wet?.35:isGlass?.22:.95}};
  if(!isGlass){m.normalTexture={index:texture(id,'normal'),scale:wet?.35:.48};m.pbrMetallicRoughness.metallicRoughnessTexture={index:texture(id,'rough')}}
  if(em>0){m.emissiveTexture={index:base};m.emissiveFactor=[em,em,em];m.extensions={KHR_materials_emissive_strength:{emissiveStrength:2.2}};doc.extensionsUsed=['KHR_materials_emissive_strength']}
  let i=doc.materials.length;doc.materials.push(m);mt.set(key,i);return i}
 for(const [name,triangles] of groups){
  const data=new Map();
  for(let i=0;i<triangles.length;i+=33){
   let id=triangles[i+8],original=triangles[i+10],em=Math.round(Math.max(original,[11,12].includes(id)?.5:0)*4)/4,key=id+':'+em;
   let g=data.get(key);if(!g){g={id,em,p:[],n:[],uv:[],ind:[],index:new Map(),min:[Infinity,Infinity,Infinity],max:[-Infinity,-Infinity,-Infinity]};data.set(key,g)}
   // Degenerate triangles occur in the procedural sphere and the triangle-to-quad helper.
   let a=triangles.slice(i,i+3),b=triangles.slice(i+11,i+14),c=triangles.slice(i+22,i+25);
   let d=b.map((v,j)=>v-a[j]),e=c.map((v,j)=>v-a[j]),cross=[d[1]*e[2]-d[2]*e[1],d[2]*e[0]-d[0]*e[2],d[0]*e[1]-d[1]*e[0]];let length=Math.hypot(...cross);if(length<1e-9)continue;
   for(let k=0;k<3;k++){let j=i+k*11,p=triangles.slice(j,j+3),n=triangles.slice(j+3,j+6);if(Math.hypot(...n)<.0001)n=cross.map(v=>v/length);let u=triangles.slice(j+6,j+8);let vkey=[...p,...n,...u].map(v=>Math.round(v*100000)).join(',');let vi=g.index.get(vkey);if(vi===undefined){vi=g.p.length/3;g.index.set(vkey,vi);g.p.push(...p);g.n.push(...n);g.uv.push(...u);for(let t=0;t<3;t++){g.min[t]=Math.min(g.min[t],p[t]);g.max[t]=Math.max(g.max[t],p[t])}}g.ind.push(vi)}
  }
  const primitives=[];for(const g of data.values()){if(!g.ind.length)continue;primitives.push({attributes:{POSITION:accessor(new Float32Array(g.p),'VEC3',g.min,g.max),NORMAL:accessor(new Float32Array(g.n),'VEC3'),TEXCOORD_0:accessor(new Float32Array(g.uv),'VEC2')},indices:accessor(g.p.length/3<65536?new Uint16Array(g.ind):new Uint32Array(g.ind),'SCALAR'),material:material(g.id,g.em),mode:4})}
  if(!primitives.length)continue;let i=doc.meshes.length;doc.meshes.push({name,primitives});doc.scenes[0].nodes.push(doc.nodes.length);doc.nodes.push({name,mesh:i});
 }
 doc.buffers[0].byteLength=offset;let json=Buffer.from(JSON.stringify(doc)),pad=Buffer.alloc((4-json.length%4)%4,0x20);json=Buffer.concat([json,pad]);let bin=Buffer.concat(chunks),header=Buffer.alloc(20);header.write('glTF');header.writeUInt32LE(2,4);header.writeUInt32LE(28+json.length+bin.length,8);header.writeUInt32LE(json.length,12);header.write('JSON',16);let bh=Buffer.alloc(8);bh.writeUInt32LE(bin.length,0);bh.write('BIN\0',4);fs.writeFileSync(file,Buffer.concat([header,json,bh,bin]));
}
const catalog=[];
for(let i=0;i<kit.length;i++){let a=kit[i],folder=i<modelCount?path.join(root,'modules',slug(a.category)):path.join(root,'materials');fs.mkdirSync(folder,{recursive:true});let name=slug(a.name),file=path.join(folder,name+'.glb');writeGLB(file,[[name,a.mesh]]);catalog.push({name:a.name,category:a.category,dimensions:[a.w,a.h,a.d],path:'res://'+path.relative(path.resolve(root,'../..'),file).replace(/\\/g,'/')})}
const sectors=new Map();
for(let i=0;i<worldVerts.length;i+=33){let x=(worldVerts[i]+worldVerts[i+11]+worldVerts[i+22])/3,z=(worldVerts[i+2]+worldVerts[i+13]+worldVerts[i+24])/3,k='district_'+(Math.max(0,Math.min(4,Math.floor((x+25)/10))))+'_'+(Math.max(0,Math.min(4,Math.floor((z+25)/10))));if(!sectors.has(k))sectors.set(k,[]);sectors.get(k).push(...worldVerts.slice(i,i+33))}
writeGLB(path.join(root,'district.glb'),sectors,true);
fs.writeFileSync(path.join(root,'catalog.json'),JSON.stringify(catalog,null,2)+'\n');
fs.writeFileSync(path.join(root,'layout.json'),JSON.stringify({size:[50,50],spawn:[.6,.18,22.4],lamps,solids,blocks:blocks.map(b=>b.slice(0,5))},null,2)+'\n');
const layout=JSON.parse(fs.readFileSync(path.join(root,'layout.json'),'utf8'));
const pack=(a)=>'PackedFloat32Array('+a.join(', ')+')';
let tres='[gd_resource type="Resource" load_steps=2 format=3]\n\n[ext_resource type="Script" path="res://game/sector07/layout.gd" id="1"]\n\n[resource]\nscript = ExtResource("1")\nspawn = Vector3('+layout.spawn.join(', ')+')\n';
for(const k of ['lamps','solids','blocks'])tres+=k+' = Array[PackedFloat32Array](['+layout[k].map(pack).join(', ')+'])\n';
fs.writeFileSync(path.join(root,'layout.tres'),tres);
console.log('Generated',modelCount,'modules,',kit.length-modelCount,'material samples,',sectors.size,'world chunks,',lamps.length,'lights from',worldVerts.length/33,'source triangles');
