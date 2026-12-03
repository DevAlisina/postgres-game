
'use strict';
const canvas=document.querySelector('canvas'),gl=canvas.getContext('webgl',{antialias:true,preserveDrawingBuffer:true});
const ctx=gl?null:canvas.getContext('2d');
const rand=(()=>{let s=7392;return()=>{s=(s*1664525+1013904223)>>>0;return s/4294967296}})();
const V=(x,y,z)=>[x,y,z],sub=(a,b)=>a.map((x,i)=>x-b[i]),dot=(a,b)=>a.reduce((s,x,i)=>s+x*b[i],0),cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]],norm=a=>{let l=Math.hypot(...a)||1;return a.map(x=>x/l)};
function mul(a,b){let o=[];for(let c=0;c<4;c++)for(let r=0;r<4;r++)o[c*4+r]=a[r]*b[c*4]+a[r+4]*b[c*4+1]+a[r+8]*b[c*4+2]+a[r+12]*b[c*4+3];return o}
function look(e,t){let z=norm(sub(e,t)),x=norm(cross([0,1,0],z)),y=cross(z,x);return [x[0],y[0],z[0],0,x[1],y[1],z[1],0,x[2],y[2],z[2],0,-dot(x,e),-dot(y,e),-dot(z,e),1]}
function perspective(f,a,n,F){let d=1/Math.tan(f/2);return [d/a,0,0,0,0,d,0,0,0,0,(F+n)/(n-F),-1,0,0,2*F*n/(n-F),0]}
function ortho(l,r,b,t,n,f){return [2/(r-l),0,0,0,0,2/(t-b),0,0,0,0,-2/(f-n),0,-(r+l)/(r-l),-(t+b)/(t-b),-(f+n)/(f-n),1]}
function shader(type,src){const s=gl.createShader(type);gl.shaderSource(s,src);gl.compileShader(s);if(!gl.getShaderParameter(s,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(s));return s}
function program(v,f){let p=gl.createProgram();gl.attachShader(p,shader(gl.VERTEX_SHADER,v));gl.attachShader(p,shader(gl.FRAGMENT_SHADER,f));gl.linkProgram(p);if(!gl.getProgramParameter(p,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(p));return p}
const atlas=document.createElement('canvas');atlas.width=atlas.height=1024;const c=atlas.getContext('2d'),T=128;
const materials={};let num=0;
function tile(name,base,fn){let i=num++,x=i%8*T,y=(i>>3)*T;materials[name]=i;c.save();c.translate(x,y);c.fillStyle=base;c.fillRect(0,0,T,T);if(fn)fn();c.restore()}
function noise(strength=20,count=3500){for(let i=0;i<count;i++){let a=rand();c.fillStyle=a>.5?'rgba(255,255,255,.045)':'rgba(0,0,0,.065)';c.fillRect(rand()*128,rand()*128,1+rand()*strength/5,1+rand()*3)}}
function plaster(){noise();for(let i=0;i<15;i++){c.fillStyle='rgba(40,38,25,.05)';c.fillRect(rand()*128,rand()*128,2,rand()*50)}}
tile('stone','#b3ab91',plaster);tile('brick','#6c4436',()=>{for(let y=0;y<128;y+=16)for(let x=-32;x<128;x+=32){let o=x+(y/16%2)*16;c.fillStyle=['#9d6850','#b47b5f','#895e4d','#a57053'][Math.floor(rand()*4)];c.fillRect(o+1,y+1,30,14)}noise()});
tile('concrete','#777f76',plaster);tile('teal','#456c68',()=>{noise();c.fillStyle='#63837b';c.fillRect(0,0,128,3);c.fillStyle='#263f40';c.fillRect(0,124,128,4)});
tile('dark','#273a3a',noise);tile('rust','#a7613c',noise);tile('trim','#c7a66d',noise);tile('glass','#25494e',()=>{let g=c.createLinearGradient(0,0,128,128);g.addColorStop(0,'#8bafa7');g.addColorStop(.42,'#345d65');g.addColorStop(1,'#172f37');c.fillStyle=g;c.fillRect(0,0,128,128);c.fillStyle='#a0c5bf38';c.beginPath();c.moveTo(0,8);c.lineTo(128,0);c.lineTo(128,20);c.lineTo(0,50);c.fill()});
tile('paving','#686f67',()=>{for(let y=0;y<128;y+=32)for(let x=-32;x<128;x+=64){c.fillStyle=['#898b7f','#777b71','#96978a','#686e65'][Math.floor(rand()*4)];c.fillRect(x+(y/32%2)*32+1,y+1,62,30)}noise()});
tile('asphalt','#414b4a',()=>{noise(2,6000);c.strokeStyle='#313c39';c.lineWidth=1;c.beginPath();c.moveTo(0,60);c.lineTo(31,66);c.lineTo(52,62);c.lineTo(85,74);c.lineTo(128,71);c.stroke()});
tile('rib','#53605b',()=>{for(let x=0;x<128;x+=16){c.fillStyle='#344642';c.fillRect(x,0,4,128);c.fillStyle='#859087';c.fillRect(x+4,0,2,128)}noise()});
tile('amber','#ffd18a');tile('cyan','#9ce6db');tile('red','#884b3e');tile('leaf','#6d8260',noise);tile('black','#182729');tile('white','#d4cbb0');tile('soil','#3d5141',noise);
function sign(name,bg,ink,lines){tile(name,bg,()=>{c.strokeStyle=ink;c.lineWidth=2;c.strokeRect(5,5,118,118);c.textAlign='center';c.fillStyle=ink;lines.forEach((l,i)=>{c.font='bold '+(l.length>9?14:l.length>5?19:30)+'px monospace';c.fillText(l,64,34+i*34,114)})})}
sign('shop','#193f40','#d9e5c2',['KURO','REPAIR','07']);sign('transit','#c0a26e','#263b38',['METRO','NORTH','07']);sign('service','#6b4639','#f5d399',['POWER','UNIT','04']);sign('poster','#d2b37a','#283c38',['ORBIT','RADIO','FM 92']);sign('vent','#243b39','#a4b2a0',['══════','══════','══════']);sign('door','#304d48','#cabb92',['07','ACCESS','░░░░']);
// Handmade procedural surface maps: layered staining, oxidation, chips, seams and brush grain.
function aged(base,accent,metal=false){return()=>{let g=c.createLinearGradient(0,0,128,128);g.addColorStop(0,base);g.addColorStop(.42,accent);g.addColorStop(1,base);c.fillStyle=g;c.fillRect(0,0,128,128);for(let i=0;i<48;i++){let x=rand()*128,y=rand()*128,r=3+rand()*22;let q=c.createRadialGradient(x,y,0,x,y,r);q.addColorStop(0,metal?'#8e56343d':'#273c3427');q.addColorStop(1,'#273c3400');c.fillStyle=q;c.fillRect(x-r,y-r,2*r,2*r)}noise(8,4500);for(let i=0;i<45;i++){c.strokeStyle=metal?'#d7c59e25':'#202f3026';c.beginPath();let x=rand()*128,y=rand()*128;c.moveTo(x,y);c.lineTo(x+(metal?rand()*22:rand()*3),y+rand()*38);c.stroke()}}}
tile('patina','#344f4e',aged('#2c4142','#5e8278',true));tile('oxide','#513c30',aged('#4a312b','#9b6746',true));tile('limestone','#a19579',aged('#6e746a','#b6ab8c'));tile('mortar','#4d504b',aged('#3c4642','#6b7070'));tile('blacksteel','#263333',aged('#172729','#566560',true));tile('brass','#9d8150',aged('#574d35','#b99e64',true));
tile('riveted','#3d5551',()=>{aged('#283c3a','#61776b',true)();c.strokeStyle='#182825';c.lineWidth=2;c.strokeRect(2,2,124,124);c.strokeStyle='#70877d';c.strokeRect(5,5,118,118);for(let x of [9,119])for(let y of [9,119]){c.fillStyle='#191f20';c.beginPath();c.arc(x,y,3,0,Math.PI*2);c.fill();c.fillStyle='#acb29b';c.fillRect(x-1,y-1,2,1)}});
tile('woodold','#625341',()=>{aged('#3b3128','#8c7658')();for(let y=0;y<128;y+=21){c.fillStyle='#312c26';c.fillRect(0,y,128,1);for(let j=0;j<6;j++){c.strokeStyle='#2f2a2435';c.beginPath();c.moveTo(0,y+j*3);c.bezierCurveTo(30,y+j*3+3,90,y+j*3-4,128,y+j*3);c.stroke()}}});
tile('glasslit','#c7a56c',()=>{let g=c.createLinearGradient(0,0,0,128);g.addColorStop(0,'#f8e3ab');g.addColorStop(.5,'#c7a56c');g.addColorStop(1,'#625d45');c.fillStyle=g;c.fillRect(0,0,128,128);for(let x=0;x<128;x+=12){c.fillStyle='#433f322c';c.fillRect(x,0,3,128)}noise(3,1400)});
tile('grate','#222c2b',()=>{for(let y=0;y<128;y+=16)for(let x=0;x<128;x+=16){c.fillStyle='#51625d';c.fillRect(x,y,16,3);c.fillRect(x,y,3,16);c.fillStyle='#111e20';c.fillRect(x+4,y+4,10,10)}noise()});
tile('roofsheet','#52615b',()=>{aged('#394a48','#697a70',true)();for(let x=0;x<128;x+=16){c.fillStyle='#263c3b';c.fillRect(x,0,3,128);c.fillStyle='#8c9a86';c.fillRect(x+3,0,2,128)}});
tile('tilewall','#7f8c85',()=>{for(let y=0;y<128;y+=32)for(let x=0;x<128;x+=32){c.fillStyle=['#667b76','#7d8d7d','#506b65'][Math.floor(rand()*3)];c.fillRect(x+1,y+1,30,30);c.fillStyle='#a2ab9540';c.fillRect(x+2,y+2,28,1)}noise()});

// Independent patterned surface tiles for the expanded library.
tile('foliage','#51704e',()=>{for(let i=0;i<140;i++){let x=rand()*128,y=rand()*128,w=3+rand()*12,h=3+rand()*10;c.fillStyle=['#324b36','#667b51','#7e8756','#445e40'][i%4];c.beginPath();c.ellipse(x,y,w,h,rand()*3,0,Math.PI*2);c.fill();c.strokeStyle='#b1ac7620';c.stroke()}noise(2,1800)});
tile('cardboard','#9a774d',()=>{noise(4,3500);for(let x=0;x<128;x+=3){c.fillStyle='#30291317';c.fillRect(x,0,1,128)}c.strokeStyle='#513e2838';c.strokeRect(3,3,122,122)});
tile('rubber','#292c2b',()=>{noise(3,2400);for(let y=0;y<128;y+=16){c.strokeStyle='#111b1d';c.lineWidth=4;c.beginPath();c.moveTo(0,y);c.lineTo(64,y+7);c.lineTo(128,y);c.stroke()}});
tile('decal','#6a7364',()=>{aged('#364946','#8d8d72')();for(let i=0;i<13;i++){let x=rand()*128,y=rand()*128;let w=15+rand()*35,h=4+rand()*10;c.fillStyle=i%3?'#5b423175':'#b9bc8a50';c.fillRect(x,y,w,h)}c.strokeStyle='#bab38588';c.lineWidth=2;c.strokeRect(12,13,100,98)});
sign('signvertical','#163b3c','#e9ce80',['N O','R T','H 7']);sign('digital','#153335','#8ce0bf',['S E C','07 : 42','SERVICE']);sign('streetname','#263d39','#e0c58c',['SECTOR','07','NORTH']);sign('warning','#a97b3c','#253633',['!','CAUTION','VOLTAGE']);sign('streetnum','#293b39','#dbcc98',['S07','018']);

sign('hotelneon','#392824','#ffd589',['H','O T','E L']);sign('marketneon','#103d41','#b8ffe2',['NOVA','MARKET','24H']);sign('terminalneon','#2a332c','#fce0a1',['NORTH','TRANSIT','07']);
let tex;if(gl){tex=gl.createTexture();gl.bindTexture(gl.TEXTURE_2D,tex);gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,false);gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,atlas);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MAG_FILTER,gl.LINEAR);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE);}
let verts=[],solids=[];
function quad(a,b,d,e,mat,su=1,sv=1,shade=1,em=0){let n=norm(cross(sub(b,a),sub(d,a))),id=materials[mat];for(let [p,u,v] of [[a,0,sv],[b,su,sv],[d,su,0],[a,0,sv],[d,su,0],[e,0,0]])verts.push(...p,...n,u,v,id,shade,em)}
function box(x,y,z,w,h,d,m,scale=1,em=0){let X=x-w/2,Y=y-h/2,Z=z-d/2,A=x+w/2,B=y+h/2,C=z+d/2;quad(V(X,Y,C),V(A,Y,C),V(A,B,C),V(X,B,C),m,w*scale,h*scale,1,em);quad(V(A,Y,Z),V(X,Y,Z),V(X,B,Z),V(A,B,Z),m,w*scale,h*scale,.9,em);quad(V(A,Y,C),V(A,Y,Z),V(A,B,Z),V(A,B,C),m,d*scale,h*scale,.96,em);quad(V(X,Y,Z),V(X,Y,C),V(X,B,C),V(X,B,Z),m,d*scale,h*scale,.89,em);quad(V(X,B,C),V(A,B,C),V(A,B,Z),V(X,B,Z),m,w*scale,d*scale,1,em);quad(V(X,Y,Z),V(A,Y,Z),V(A,Y,C),V(X,Y,C),m,w*scale,d*scale,.65,em)}
function cyl(a,b,r,m,N=12){let axis=norm(sub(b,a)),u=norm(cross(axis,Math.abs(axis[1])>.9?[1,0,0]:[0,1,0])),v=cross(axis,u);for(let i=0;i<N;i++){let p=t=>u.map((x,j)=>r*(x*Math.cos(t)+v[j]*Math.sin(t)));let q=p(i*2*Math.PI/N),s=p((i+1)*2*Math.PI/N),add=(a,b)=>a.map((x,i)=>x+b[i]);quad(add(a,q),add(a,s),add(b,s),add(b,q),m,1,1)}}
function plaque(x,y,z,w,h,m,side='front'){if(side==='front')quad(V(x-w/2,y-h/2,z),V(x+w/2,y-h/2,z),V(x+w/2,y+h/2,z),V(x-w/2,y+h/2,z),m,.999,.999,1,.12);else if(side==='right')quad(V(x,y-h/2,z+w/2),V(x,y-h/2,z-w/2),V(x,y+h/2,z-w/2),V(x,y+h/2,z+w/2),m,.999,.999,1,.12);else quad(V(x,y-h/2,z-w/2),V(x,y-h/2,z+w/2),V(x,y+h/2,z+w/2),V(x,y+h/2,z-w/2),m,.999,.999,1,.12)}
function windowZ(x,y,z,w,h){box(x,y,z,w+.15,h+.15,.1,'dark');box(x,y,z+.065,w,h,.05,'glass',1);box(x,y,z+.105,.047,h,.05,'trim');box(x,y-h/2-.06,z+.12,w+.2,.08,.22,'concrete')}
function windowX(x,y,z,w,h,dir){box(x,y,z,.1,h+.13,w+.13,'dark');box(x+dir*.065,y,z,.05,h,w,'glass');box(x+dir*.105,y,z,.05,h,.045,'trim');box(x+dir*.11,y-h/2-.06,z,.22,.08,w+.2,'concrete')}
function block(x,z,w,d,h,m){box(x,h/2,z,w,h,d,m,1.35);solids.push([x-w/2,x+w/2,z-d/2,z+d/2]);box(x,h+.06,z,w+.15,.12,d+.15,'concrete')}
function band(x,z,w,d,y,m){box(x,y,z,w+.1,.14,d+.1,m)}
// Architecture Kit v1: bottom-centred modular parts, front toward +Z, metre scale.
const kit=[];
function model(name,category,w,h,d,fn){const old=verts;verts=[];fn();const mesh=verts;let lo=[Infinity,Infinity,Infinity],hi=[-Infinity,-Infinity,-Infinity];for(let i=0;i<mesh.length;i+=11)for(let j=0;j<3;j++){lo[j]=Math.min(lo[j],mesh[i+j]);hi[j]=Math.max(hi[j],mesh[i+j])}for(let i=0;i<mesh.length;i+=11)mesh[i+1]-=lo[1];let size=hi.map((v,j)=>Math.round((v-lo[j])*100)/100);verts=old;kit.push({name,category,w:size[0],h:size[1],d:size[2],grid:[w,h,d],mesh});return kit.length-1}
function copyModel(id,x,y,z,rot=0,sx=1,sy=1,sz=1){const m=kit[id],co=Math.cos(rot),si=Math.sin(rot);for(let i=0;i<m.mesh.length;i+=11){let a=m.mesh.slice(i,i+11),X=a[0]*sx,Z=a[2]*sz,n=norm([a[3]/sx,a[4]/sy,a[5]/sz]);verts.push(x+co*X+si*Z,y+a[1]*sy,z-si*X+co*Z,co*n[0]+si*n[2],n[1],-si*n[0]+co*n[2],...a.slice(6))}}
const B=(x,y,z,w,h,d,m='patina',s=1,e=0)=>box(x,y,z,w,h,d,m,s,e);
function rod(a,b,r,m='blacksteel'){cyl(a,b,r,m,8)}
function bolt(x,y,z,r=.022,m='brass'){rod(V(x,y,z-.015),V(x,y,z+.015),r,m)}
function faceTri(a,b,d,mat,uvs,shade=1,em=0){let n=norm(cross(sub(b,a),sub(d,a))),id=materials[mat],q=[a,b,d,a,d,d],uv=[uvs[0],uvs[1],uvs[2],uvs[0],uvs[2],uvs[2]];for(let i=0;i<6;i++)verts.push(...q[i],...n,...uv[i],id,shade,em)}
function chamfer(x,y,z,w,h,d,m,b=.06){b=Math.min(b,w*.24,h*.24);let a=[[-w/2+b,-h/2],[w/2-b,-h/2],[w/2,-h/2+b],[w/2,h/2-b],[w/2-b,h/2],[-w/2+b,h/2],[-w/2,h/2-b],[-w/2,-h/2+b]];for(let i=0;i<8;i++){let p=a[i],q=a[(i+1)%8];quad(V(x+p[0],y+p[1],z-d/2),V(x+q[0],y+q[1],z-d/2),V(x+q[0],y+q[1],z+d/2),V(x+p[0],y+p[1],z+d/2),m,Math.hypot(q[0]-p[0],q[1]-p[1]),d)}let uv=p=>[(p[0]+w/2),(h/2-p[1])];for(let i=0;i<8;i++){let p=a[i],q=a[(i+1)%8];faceTri(V(x,y,z+d/2),V(x+p[0],y+p[1],z+d/2),V(x+q[0],y+q[1],z+d/2),m,[uv([0,0]),uv(p),uv(q)]);faceTri(V(x,y,z-d/2),V(x+q[0],y+q[1],z-d/2),V(x+p[0],y+p[1],z-d/2),m,[uv([0,0]),uv(q),uv(p)])}}
function trimWall(w=2.5,h=3,z=.18){for(let y of [.12,.30,h-.18,h-.06])B(0,y,z,w+.04,.09,.13,'limestone');for(let x of [-w/2+.11,w/2-.11]){B(x,h/2,z,.16,h-.45,.12,'limestone');B(x,.45,z+.05,.22,.18,.1,'brass')}}
function arch(x,y,z,r,t=.12,d=.18,m='limestone',N=12){for(let i=0;i<N;i++){let a=i*Math.PI/N,b=(i+1)*Math.PI/N;let p=(r,a,Z)=>V(x+r*Math.cos(a),y+r*Math.sin(a),Z);quad(p(r,a,z+d/2),p(r+t,a,z+d/2),p(r+t,b,z+d/2),p(r,b,z+d/2),m,.5,.5);quad(p(r,b,z-d/2),p(r,b,z+d/2),p(r,a,z+d/2),p(r,a,z-d/2),m,.5,.5);quad(p(r+t,a,z-d/2),p(r+t,a,z+d/2),p(r+t,b,z+d/2),p(r+t,b,z-d/2),m,.5,.5)}}
function ornateWindow(w,h,type='tall',lit=false){const m=lit?'glasslit':'glass',z=.06;B(0,h/2,0,w+.15,h+.14,.13,'blacksteel');B(0,h/2,z,w-.13,h-.14,.055,m,1,lit?.36:0);for(let x of [-w/2,w/2]){B(x,h/2,z+.07,.10,h+.16,.16,'limestone');B(x,h/2,z+.15,.035,h+.08,.04,'brass')}for(let y of [.02,h])B(0,y,z+.08,w+.16,.12,.19,'limestone');B(0,.04,z+.17,w+.32,.10,.32,'limestone');B(0,h+.04,z+.1,w+.24,.08,.21,'oxide');let n=type==='panorama'?4:type==='industrial'?3:2;for(let i=1;i<n;i++)B(-w/2+w*i/n,h/2,z+.10,.045,h-.12,.05,'patina');for(let y of (type==='industrial'?[h*.33,h*.66]:[h*.65]))B(0,y,z+.11,w-.1,.045,.06,'patina');for(let x of [-w/2+.045,w/2-.045])for(let y of [.12,h-.12])bolt(x,y,z+.18,.018);if(type==='tall'){for(let i=0;i<12;i++){let a=i*Math.PI/12,b=(i+1)*Math.PI/12,r=w/2-.035;faceTri(V(0,h-.12,z+.057),V(r*Math.cos(a),h-.12+r*Math.sin(a),z+.057),V(r*Math.cos(b),h-.12+r*Math.sin(b),z+.057),m,[[.5,1],[.5+.5*Math.cos(a),1-Math.sin(a)],[.5+.5*Math.cos(b),1-Math.sin(b)]],1,lit?.36:0)}rod(V(0,h-.12,z+.12),V(0,h-.12+w*.45,z+.12),.022,'patina');arch(0,h-.12,z+.07,w/2,.10,.16,'limestone');B(0,h+.04,z+.21,.12,.13,.13,'brass')}if(type==='small'){B(0,h*.20,z+.14,w-.14,.045,.08,'oxide')} }
function panelDoor(w,h,kind){let z=.10;chamfer(0,h/2,0,w+.18,h+.2,.28,'blacksteel');for(let x of [-w/2,w/2]){B(x,h/2,z,.12,h+.1,.16,'limestone');for(let y of [.2,h-.2])bolt(x,y,z+.09,.032)}B(0,h+.04,z,w+.22,.15,.18,'limestone');chamfer(0,h/2,z,w-.09,h-.1,.08,kind==='glass'?'glass':'patina',.05);if(kind==='steel'){for(let y of [.22,h*.48,h-.28]){B(0,y,z+.065,w-.18,.1,.07,'oxide');for(let x of [-w/2+.16,w/2-.16])bolt(x,y,z+.11,.023)}for(let y of [.35,.65,1.65])B(-w/2+.03,y,z+.16,.13,.14,.11,'brass');chamfer(.19,h*.65,z+.10,.35,.21,.06,'riveted');B(.19,h*.65,z+.145,.25,.04,.02,'cyan',1,.65)}else if(kind==='glass'){for(let x of [-w*.24,w*.24])B(x,h/2,z+.07,.035,h-.1,.05,'brass');B(0,h*.30,z+.075,w-.12,.09,.05,'patina');B(0,.18,z+.08,w-.1,.30,.07,'oxide')}else{for(let y of [.5,1.36]){chamfer(0,y,z+.06,w-.22,.57,.06,'woodold');chamfer(0,y,z+.10,w-.32,.45,.03,'patina')}B(0,h-.3,z+.08,w-.25,.25,.05,'glasslit',1,.25)}chamfer(w*.31,.99,z+.12,.14,.27,.07,'brass');rod(V(w*.29,.91,z+.19),V(w*.29,1.09,z+.19),.029,'blacksteel');B(0,.045,z+.13,w+.24,.09,.30,'limestone')}
function rail(w=2.4,d=.6,y=.5){for(let x of [-w/2,w/2])rod(V(x,y,0),V(x,y,d),.035,'blacksteel');for(let x=-w/2;x<=w/2+.02;x+=w/8){rod(V(x,y-.45,d),V(x,y+.35,d),.027,'patina');if(x<w/2-.01){rod(V(x,y-.30,d),V(x+w/8,y+.20,d),.016,'oxide')}}rod(V(-w/2,y+.35,d),V(w/2,y+.35,d),.045,'brass');rod(V(-w/2,y-.12,d),V(w/2,y-.12,d),.025,'blacksteel')}
function wallBase(m='limestone',w=2.5,h=3){B(0,h/2,0,w,h,.28,m,1.2);trimWall(w,h);for(let x of [-.95,.94])for(let y of [.43,2.58])bolt(x,y,.27,.026)}
model('01 · Paneled plaster wall','Architecture',2.5,3,.48,()=>{wallBase();for(let y of [.75,1.55,2.36]){chamfer(0,y,.165,1.86,.62,.1,'tilewall',.055);B(0,y-.27,.24,1.7,.04,.04,'brass')}});
model('02 · Weathered brick wall','Architecture',2.5,3,.48,()=>{wallBase('brick');for(let y of [.62,1.55,2.48])B(0,y,.18,2.1,.07,.1,'limestone');for(let x of [-.93,.93])B(x,1.5,.24,.08,2.5,.11,'oxide')});
model('03 · Arched window bay','Architecture',2.5,3,.6,()=>{B(0,.52,0,2.5,1.04,.3,'brick');for(let x of [-.93,.93])B(x,1.95,0,.64,2.1,.3,'brick');B(0,2.92,0,1.23,.16,.3,'brick');trimWall();let old=verts.length;ornateWindow(1.12,1.30,'tall',true);for(let i=old;i<verts.length;i+=11){verts[i+1]+=1.06;verts[i+2]+=.10}});
model('04 · Recessed entrance wall','Architecture',2.5,3,.65,()=>{for(let x of [-.93,.93])B(x,1.5,0,.64,3,.34,'limestone');B(0,2.68,0,1.22,.64,.34,'limestone');trimWall();panelDoor(1.12,2.22,'wood');arch(0,2.19,.22,.62,.13,.24,'oxide');});
model('05 · Corner bay','Architecture',2.5,3,1.25,()=>{B(-.55,1.5,0,1.4,3,.3,'brick');B(-1.1,1.5,-.5,.3,3,1.25,'limestone');for(let y of [.15,2.82]){B(-.55,y,.22,1.4,.14,.18,'limestone');B(-1.3,y,-.5,.18,.14,1.3,'limestone')}chamfer(-1,1.5,.18,.32,2.65,.24,'patina');for(let y of [.4,1.5,2.6])bolt(-1,y,.33,.03)});
model('06 · Curved masonry facade','Architecture',2.5,3,1,()=>{for(let i=0;i<12;i++){let a=-.75+i*.125,b=a+.125;let p=(ang,r,y)=>V(r*Math.sin(ang),y,r*Math.cos(ang)-1.5);for(let [yy,hh,mat] of [[0,3,'brick'],[.13,.13,'limestone'],[2.73,.19,'limestone']]){let rr=1.75+(mat==='limestone'?.1:0);quad(p(a,rr,yy),p(b,rr,yy),p(b,rr,yy+hh),p(a,rr,yy+hh),mat,.5,hh);quad(p(b,rr-.24,yy),p(a,rr-.24,yy),p(a,rr-.24,yy+hh),p(b,rr-.24,yy+hh),mat,.5,hh)}}});
model('07 · Fluted concrete pillar','Architecture',.6,3,.6,()=>{for(let [y,w,h] of [[.13,.62,.26],[.34,.50,.15],[2.71,.51,.17],[2.9,.66,.2]])B(0,y,0,w,h,w,'limestone');cyl(V(0,.4,0),V(0,2.72,0),.22,'limestone',14);for(let i=0;i<8;i++){let a=i*Math.PI/4;rod(V(.22*Math.cos(a),.44,.22*Math.sin(a)),V(.22*Math.cos(a),2.69,.22*Math.sin(a)),.025,'mortar')}});
model('08 · Riveted steel column','Architecture',.55,3,.55,()=>{B(0,1.5,0,.22,2.8,.16,'blacksteel');for(let z of [-.15,.15]){B(0,1.5,z,.38,2.8,.10,'patina');for(let x of [-.125,.125])for(let y=.3;y<2.8;y+=.27)bolt(x,y,z+.055,.026)}for(let y of [.08,2.92]){B(0,y,0,.56,.15,.56,'riveted');for(let x of [-.2,.2])for(let z of [-.2,.2])rod(V(x,y+.08,z),V(x,y+.13,z),.034,'brass')}});
model('09 · Flat roof and coping','Architecture',2.5,.47,2.5,()=>{B(0,.13,0,2.5,.26,2.5,'mortar');B(0,.28,0,2.45,.04,2.45,'roofsheet');for(let z of [-1.16,1.16])B(0,.38,z,2.5,.20,.18,'limestone');for(let x of [-1.16,1.16])B(x,.38,0,.18,.20,2.2,'limestone');for(let x of [-.7,.7])B(x,.34,0,.05,.08,2.12,'oxide')});
model('10 · Corrugated pitched roof','Architecture',2.5,1.1,2.5,()=>{for(let s of [-1,1]){let p=V(0,1.02,-1.25),q=V(s*1.25,.18,-1.25),r=V(s*1.25,.18,1.25),t=V(0,1.02,1.25);quad(p,q,r,t,'roofsheet',2,2);for(let z=-1.2;z<1.3;z+=.24)rod(V(0,1.035,z),V(s*1.25,.195,z),.025,'patina');rod(V(s*1.25,.16,-1.25),V(s*1.25,.16,1.25),.055,'oxide')}rod(V(0,1.05,-1.3),V(0,1.05,1.3),.08,'oxide')});
model('11 · Rooftop parapet','Architecture',2.5,.95,.35,()=>{B(0,.16,0,2.5,.32,.28,'brick');for(let x of [-1.12,0,1.12]){B(x,.54,0,.24,.76,.30,'limestone');B(x,.92,0,.32,.09,.4,'limestone')}for(let x=-1;x<1.1;x+=.22)rod(V(x,.34,0),V(x,.83,0),.022,'blacksteel');B(0,.83,0,2.5,.075,.10,'brass')});
model('12 · Floor slab / cornice','Architecture',2.5,.43,2.5,()=>{B(0,.19,0,2.5,.30,2.5,'mortar');B(0,.35,0,2.60,.09,2.60,'limestone');for(let z of [-1.28,1.28])B(0,.09,z,2.55,.10,.12,'oxide');for(let x of [-.95,-.32,.32,.95])B(x,.12,1.34,.14,.13,.15,'brass')});
model('13 · Iron apartment balcony','Architecture',2.4,1.3,1.05,()=>{B(0,.15,0,2.4,.22,1.05,'limestone');B(0,.27,0,2.3,.045,.95,'grate');for(let x of [-.9,.9])rod(V(x,.1,-.4),V(x,.02,.45),.055,'oxide');rail(2.3,.48,.73);for(let x of [-1.13,1.13]){rod(V(x,.3,-.47),V(x,1.08,-.47),.03,'patina');rod(V(x,1.08,-.47),V(x,1.08,.48),.045,'brass')}});
model('14 · Terrace deck','Architecture',2.5,1.3,2.5,()=>{B(0,.12,0,2.5,.24,2.5,'blacksteel');B(0,.26,0,2.38,.04,2.38,'woodold');rail(2.4,1.2,.76);for(let x of [-1.17,1.17]){rod(V(x,1.1,-1.17),V(x,1.1,1.17),.04,'brass');for(let z=-1.1;z<1.2;z+=.33)rod(V(x,.27,z),V(x,1.1,z),.024,'patina')}});
model('15 · Exterior stair flight','Architecture',1.25,2.5,2.5,()=>{for(let i=0;i<10;i++){let y=.1+i*.23,z=1.1-i*.23;B(0,y,z,1.22,.105,.26,'grate');B(0,y+.065,z+.12,1.24,.025,.04,'brass')}for(let x of [-.58,.58]){rod(V(x,.08,1.24),V(x,2.2,-1.2),.08,'blacksteel');rod(V(x,1,1.22),V(x,3.1,-1.1),.046,'brass');for(let i=0;i<5;i++)rod(V(x,.10+i*.46,1.1-i*.46),V(x,1+i*.46,1.1-i*.46),.032,'patina')}});
model('16 · Cantilevered shop awning','Architecture',2.5,.85,1.15,()=>{quad(V(-1.25,.80,-.55),V(1.25,.80,-.55),V(1.25,.33,.55),V(-1.25,.33,.55),'roofsheet',2,1);B(0,.32,.56,2.55,.15,.12,'oxide');B(0,.24,.50,2.2,.04,.08,'amber',1,.9);for(let x of [-1.1,0,1.1]){rod(V(x,.78,-.54),V(x,.33,.55),.035,'brass');rod(V(x,.08,-.54),V(x,.33,.55),.035,'blacksteel')}});
model('17 · Elevated enclosed bridge','Architecture',3.5,2.3,1.5,()=>{B(0,.13,0,3.5,.26,1.45,'blacksteel');B(0,2.2,0,3.6,.18,1.6,'roofsheet');for(let z of [-.72,.72]){B(0,.48,z,3.5,.45,.12,'riveted');for(let x of [-1.65,-.82,0,.82,1.65])B(x,1.25,z,.12,1.85,.15,'oxide');for(let x of [-1.23,-.41,.41,1.23])B(x,1.40,z,.66,1.00,.07,'glasslit',1,.33);B(0,1.90,z,3.5,.09,.18,'brass');B(0,.24,z,3.5,.05,.1,'cyan',1,.7)}});
model('18 · Residential panel door','Doors and windows',1.2,2.3,.55,()=>panelDoor(1.02,2.12,'wood'));
model('19 · Industrial bulkhead door','Doors and windows',1.5,2.5,.55,()=>panelDoor(1.32,2.25,'steel'));
model('20 · Glazed storefront door','Doors and windows',1.5,2.4,.55,()=>panelDoor(1.32,2.25,'glass'));
model('21 · Roller shutter','Doors and windows',2.5,2.7,.44,()=>{B(0,1.26,0,2.45,2.52,.18,'blacksteel');for(let i=0;i<20;i++){let y=.08+i*.122;chamfer(0,y,.106,2.22,.117,.07,i%5===0?'oxide':'patina',.018)}for(let x of [-1.19,1.19]){B(x,1.26,.15,.11,2.52,.19,'limestone');for(let y=.2;y<2.5;y+=.35)bolt(x,y,.26)}chamfer(0,2.55,.08,2.6,.32,.38,'riveted');B(0,.14,.18,.34,.10,.05,'brass');B(0,2.35,.27,2.1,.04,.06,'amber',1,.6)});
model('22 · Small apartment window','Doors and windows',.95,1.0,.4,()=>ornateWindow(.68,.78,'small',false));
model('23 · Tall arched window','Doors and windows',1.35,1.8,.45,()=>ornateWindow(1.08,1.28,'tall',true));
model('24 · Panoramic shop window','Doors and windows',2.5,1.7,.42,()=>ornateWindow(2.20,1.45,'panorama',false));
model('25 · Industrial multi-pane window','Doors and windows',1.85,1.7,.42,()=>ornateWindow(1.55,1.44,'industrial',false));
model('26 · Decorative window frame','Doors and windows',1.4,1.75,.4,()=>{for(let x of [-.57,.57]){B(x,.72,0,.17,1.44,.28,'limestone');B(x,.72,.18,.075,1.36,.08,'brass')}arch(0,1.08,.09,.58,.16,.27,'limestone');B(0,.04,.05,1.44,.16,.40,'limestone');B(0,1.60,.23,.19,.18,.17,'oxide');for(let x of [-.57,.57])bolt(x,.23,.23,.03)});
model('27 · Wrought iron safety grille','Doors and windows',1.3,1.5,.3,()=>{for(let x of [-.60,.60])B(x,.72,0,.08,1.44,.08,'blacksteel');for(let y of [.05,.72,1.40])B(0,y,0,1.25,.055,.07,'brass');for(let x=-.5;x<.6;x+=.20){rod(V(x,.08,.02),V(x,1.40,.02),.025,'patina');rod(V(x,.46,.04),V(x+.09,.67,.04),.017,'oxide');rod(V(x+.09,.67,.04),V(x,.89,.04),.017,'oxide')}});

// The complete urban asset catalog, chapters 3–10. Every model is individually inspectable/exportable.
let category;
function M(name,w,h,d,fn){model(String(kit.length+1).padStart(3,'0')+' · '+name,category,w,h,d,fn)}
function segment(a,b,r,mat='blacksteel'){cyl(a,b,r,mat,12)}
function sphere(x,y,z,rx,ry,rz,m,steps=12,bands=8,rough=0){let pts=[];for(let j=0;j<=bands;j++){let t=j*Math.PI/bands;let row=[];for(let i=0;i<steps;i++){let a=i*2*Math.PI/steps,k=1+rough*(rand()-.5);row.push(V(x+rx*Math.sin(t)*Math.cos(a)*k,y+ry*Math.cos(t)*k,z+rz*Math.sin(t)*Math.sin(a)*k))}pts.push(row)}for(let j=0;j<bands;j++)for(let i=0;i<steps;i++){let k=(i+1)%steps;quad(pts[j+1][i],pts[j][i],pts[j][k],pts[j+1][k],m,.5,.5)}}
function ring(x,y,z,r,t,m,axis='y',n=16){for(let i=0;i<n;i++){let a=i*Math.PI*2/n,b=(i+1)*Math.PI*2/n;let p=t=>axis==='y'?V(x+r*Math.cos(t),y,z+r*Math.sin(t)):V(x+r*Math.cos(t),y+r*Math.sin(t),z);segment(p(a),p(b),t,m)}}
function cable(points,r=.025,m='blacksteel'){for(let i=1;i<points.length;i++)segment(points[i-1],points[i],r,m)}
function panel(x,y,z,w,h,m='riveted'){chamfer(x,y,z,w,h,.10,m,.035);for(let a of [-1,1])for(let b of [-1,1])bolt(x+a*(w/2-.05),y+b*(h/2-.05),z+.06,.018,'brass')}
function label(x,y,z,w,h,name){B(x,y,z,w+.06,h+.06,.09,'blacksteel');plaque(x,y,z+.053,w,h,name)}
function pavement(x,z,w,d,h=.16){B(x,h/2,z,w,h,d,'concrete');B(x,h+.013,z,w-.025,.025,d-.025,'paving',2)}
function roadTile(w=4,d=4){B(0,.10,0,w,.20,d,'asphalt',1.2);for(let z=-d/2+.3;z<d/2;z+=1.05)B(0,.204,z,.07,.012,.38,'white');for(let x of [-w/2+.12,w/2-.12])B(x,.204,0,.06,.012,d,'trim')}
function drain(x,z){B(x,.19,z,.48,.08,.72,'blacksteel');for(let i=0;i<8;i++)B(x,.235,z-.3+i*.085,.44,.03,.038,'brass')}
category='Street infrastructure';
M('Straight street',4,.4,4,()=>{roadTile();for(let x of [-2.35,2.35]){pavement(x,0,.7,4,.28);drain(x*.87,1.1)}});
M('Curved road',5,.4,5,()=>{for(let i=0;i<16;i++){let a=i*Math.PI/32,b=(i+1)*Math.PI/32,p=(r,t,y)=>V(r*Math.sin(t)-1.8,y,r*Math.cos(t)-1.8);quad(p(1.0,a,.2),p(4.8,a,.2),p(4.8,b,.2),p(1,b,.2),'asphalt',3,.4);for(let r of [1,4.8])quad(p(r,a,.22),p(r+.1,a,.22),p(r+.1,b,.22),p(r,b,.22),'trim',1,.2);if(i%3===0)quad(p(2.85,a,.225),p(2.92,a,.225),p(2.92,b,.225),p(2.85,b,.225),'white',.1,.3)}});
M('T-junction',6,.4,6,()=>{B(0,.10,0,6,.20,3.6,'asphalt');B(0,.10,1.9,3.6,.20,2.2,'asphalt');for(let z of [-2.37,2.37])for(let i=0;i<5;i++)if(z<0||Math.abs(i-2)>1)B(-2.4+i*1.2,.23,z,.75,.28,.9,'paving');for(let x of [-2.2,2.2])B(x,.21,0,.8,.02,.07,'white');for(let x=-1.4;x<1.5;x+=.36)B(x,.22,1.6,.19,.02,.65,'white')});
M('Crossroads',6,.4,6,()=>{B(0,.10,0,6,.20,3.8,'asphalt');B(0,.10,0,3.8,.20,6,'asphalt');for(let x of [-2.46,2.46])for(let z of [-2.46,2.46])pavement(x,z,1.08,1.08,.29);for(let s of [-1,1])for(let i=-1.45;i<1.5;i+=.39){B(i,.215,s*2,.23,.02,.55,'white');B(s*2,.215,i,.55,.02,.23,'white')}});
M('Cobblestone sidewalk',2,.35,4,()=>{pavement(0,0,2,4,.25);for(let z=-1.8;z<2;z+=.35)B(-.93,.30,z,.15,.15,.34,'limestone');for(let x=-.6;x<.8;x+=.25)B(x,.28,1.4,.15,.02,.16,'trim');drain(.7,-1.1)});
M('Curbstone segment',.35,.35,2,()=>{for(let z=-.75;z<1;z+=.5){B(0,.14,z,.30,.28,.48,'limestone');B(-.02,.29,z,.26,.025,.47,'concrete')}});
M('Access ramp',1.6,.55,2.1,()=>{for(let i=0;i<12;i++){let h=.05+i*.038;B(0,h/2,1-i*.17,1.55,h,.18,'paving');B(-.76,h+.04,1-i*.17,.09,.08,.18,'limestone');B(.76,h+.04,1-i*.17,.09,.08,.18,'limestone')}for(let x=-.55;x<.6;x+=.2)B(x,.055,.86,.11,.035,.19,'trim')});
M('Zebra crossing',4,.23,2.5,()=>{B(0,.1,0,4,.20,2.5,'asphalt');for(let x=-1.65;x<1.8;x+=.43)B(x,.211,0,.24,.015,1.65,'white');for(let z of [-1.15,1.15])B(0,.212,z,3.7,.012,.08,'trim')});
M('Drain channel',1,.4,2.5,()=>{B(0,.10,0,1,.20,2.5,'concrete');for(let x of [-.44,.44])B(x,.23,0,.12,.2,2.5,'limestone');B(0,.22,0,.72,.09,2.4,'blacksteel');for(let z=-1.12;z<1.19;z+=.13)B(0,.29,z,.73,.045,.045,'brass');for(let x of [-.27,.27])B(x,.29,0,.05,.045,2.4,'oxide')});
M('Retaining wall',3,2.2,.7,()=>{B(0,1.05,0,3,2.1,.5,'brick');for(let x of [-1.36,0,1.36]){B(x,1.0,.29,.24,2,.3,'limestone');B(x,.20,.4,.4,.4,.4,'concrete')}B(0,2.1,.03,3.12,.17,.77,'limestone');for(let x of [-.9,.9])rod(V(x,.38,.25),V(x,.38,.56),.045,'blacksteel')});
M('Pedestrian footbridge',4.5,2.1,1.8,()=>{B(0,.18,0,4.5,.36,1.8,'blacksteel');B(0,.39,0,4.4,.05,1.7,'grate');for(let z of [-.84,.84]){for(let x=-2.15;x<2.2;x+=.50){rod(V(x,.40,z),V(x,1.42,z),.033,'patina');rod(V(x,.44,z),V(x+.42,1.37,z),.025,'oxide')}rod(V(-2.2,1.43,z),V(2.2,1.43,z),.045,'brass');rod(V(-2.2,.72,z),V(2.2,.72,z),.025,'blacksteel')}for(let x of [-1.8,1.8])B(x,.08,0,.19,.15,1.8,'oxide')});
M('Arched tunnel portal',4.3,4.0,1.8,()=>{for(let x of [-1.8,1.8]){B(x,1.22,0,.62,2.44,1.7,'brick');B(x,.17,.1,.76,.34,1.85,'limestone')}arch(0,2.4,.75,1.49,.35,.30,'limestone',20);for(let i=0;i<16;i++){let a=i*Math.PI/16,b=(i+1)*Math.PI/16;quad(V(1.49*Math.cos(a),2.4+1.49*Math.sin(a),-.8),V(1.49*Math.cos(b),2.4+1.49*Math.sin(b),-.8),V(1.49*Math.cos(b),2.4+1.49*Math.sin(b),.8),V(1.49*Math.cos(a),2.4+1.49*Math.sin(a),.8),'mortar',.3,1.7)}for(let x of [-1.52,1.52])B(x,2.1,.7,.14,.12,.3,'amber',1,.8)});
category='Industrial infrastructure';
M('Flanged straight pipe',.65,2,.65,()=>{segment(V(0,.12,0),V(0,1.88,0),.20,'oxide');for(let y of [.16,1,1.84]){segment(V(0,y-.06,0),V(0,y+.06,0),.30,'patina');for(let i=0;i<8;i++){let a=i*Math.PI/4;segment(V(.25*Math.cos(a),y-.075,.25*Math.sin(a)),V(.25*Math.cos(a),y+.075,.25*Math.sin(a)),.026,'brass')}}});
M('Ninety-degree elbow',1.3,1.5,.6,()=>{let p=[];for(let i=0;i<=12;i++){let a=i*Math.PI/24;p.push(V(.85*(1-Math.cos(a)),.15+.85*Math.sin(a),0))}cable(p,.19,'oxide');segment(V(0,0,0),V(0,.20,0),.29,'patina');segment(V(.83,.99,0),V(1.12,.99,0),.29,'patina')});
M('T-pipe manifold',1.5,1.8,.7,()=>{segment(V(0,.12,0),V(0,1.7,0),.19,'oxide');segment(V(-.68,.92,0),V(.05,.92,0),.19,'oxide');for(let y of [.16,1.7])segment(V(0,y-.06,0),V(0,y+.06,0),.28,'patina');segment(V(-.68,.92,0),V(-.55,.92,0),.29,'patina');B(0,.92,.21,.32,.34,.12,'riveted')});
M('Manual shutoff valve',1.2,1.1,.75,()=>{segment(V(-.6,.35,0),V(.6,.35,0),.19,'oxide');sphere(0,.35,0,.28,.29,.28,'patina');for(let x of [-.48,.48])segment(V(x-.08,.35,0),V(x+.08,.35,0),.28,'blacksteel');segment(V(0,.48,0),V(0,.95,0),.055,'brass');ring(0,.94,0,.30,.045,'oxide');for(let i=0;i<4;i++){let a=i*Math.PI/2;rod(V(0,.94,0),V(.3*Math.cos(a),.94,.3*Math.sin(a)),.022,'brass')}});
M('Pressure vessel',1.6,2.8,1.6,()=>{segment(V(0,.44,0),V(0,2.4,0),.66,'patina');sphere(0,.45,0,.66,.34,.66,'patina');sphere(0,2.4,0,.66,.34,.66,'patina');for(let y of [.6,1.8,2.25])ring(0,y,0,.67,.045,'oxide');for(let x of [-.46,.46])for(let z of [-.46,.46])B(x,.22,z,.18,.44,.19,'blacksteel');label(0,1.53,.69,.48,.5,'service');segment(V(.45,2.36,0),V(.95,2.36,0),.105,'brass')});
M('Wall ventilation unit',1.3,.9,.55,()=>{chamfer(0,.46,0,1.2,.8,.48,'riveted');for(let y=.17;y<.77;y+=.085)B(0,y,.28,1.04,.045,.05,'blacksteel');for(let x of [-.56,.56])for(let y of [.14,.77])bolt(x,y,.29);B(.42,.15,.31,.1,.075,.02,'cyan',1,.7)});
M('Axial extractor fan',1.25,1.25,.5,()=>{panel(0,.64,0,1.2,1.2);ring(0,.64,.17,.48,.048,'brass','z');for(let i=0;i<6;i++){let a=i*Math.PI/3,b=a+.48,p=(r,t)=>V(r*Math.cos(t),.64+r*Math.sin(t),.19);quad(p(.12,a),p(.42,a+.15),p(.41,b),p(.12,b),'patina',1,1)}segment(V(0,.64,.1),V(0,.64,.28),.13,'blacksteel');for(let x=-.4;x<.41;x+=.13)rod(V(x,.26,.26),V(x,1.02,.26),.014,'oxide')});
M('Diesel generator',2,1.4,1.1,()=>{B(0,.12,0,2,.24,1.1,'blacksteel');chamfer(0,.77,0,1.8,1.10,.97,'patina',.10);for(let x of [-.51,.51])panel(x,.76,.51,.77,.83);for(let y=.42;y<1.05;y+=.1)B(.50,y,.58,.61,.04,.055,'blacksteel');label(-.50,.87,.58,.48,.29,'service');cable([V(.62,1.3,0),V(.62,1.55,0),V(.88,1.55,0)],.08,'oxide')});
M('Electrical distribution box',.75,1.2,.42,()=>{chamfer(0,.6,0,.68,1.1,.38,'patina');panel(0,.62,.22,.57,.88);label(0,.75,.29,.38,.39,'service');B(.2,.39,.30,.055,.17,.06,'brass');for(let x of [-.2,0,.2])segment(V(x,0,0),V(x,.2,0),.047,'blacksteel')});
M('Power transformer',1.7,2.3,1.3,()=>{B(0,.15,0,1.6,.30,1.2,'blacksteel');chamfer(0,1.0,0,1.42,1.3,1.02,'patina');for(let x of [-.8,.8])for(let i=0;i<8;i++)B(x,.95,-.49+i*.14,.16,1.05,.07,'oxide');for(let x of [-.42,0,.42]){segment(V(x,1.65,0),V(x,2.2,0),.085,'brass');for(let y=1.70;y<2.15;y+=.11)segment(V(x,y,0),V(x,y+.05,0),.15,'blacksteel')}label(0,1.1,.55,.6,.55,'service')});
M('Rooftop antenna',1.7,2.5,1.4,()=>{B(0,.1,0,.62,.2,.62,'riveted');rod(V(0,.2,0),V(0,2.4,0),.045,'blacksteel');for(let y of [1.25,1.80,2.2]){rod(V(-.76,y,0),V(.76,y,0),.026,'brass');for(let x of [-.64,-.32,0,.32,.64])rod(V(x,y,-.30),V(x,y,.30),.018,'patina')}for(let x of [-.6,.6])rod(V(x,.1,.6),V(0,1.8,0),.014,'oxide')});
M('Suspended power cables',4,1.25,.4,()=>{for(let j=0;j<3;j++){let p=[];for(let i=0;i<=20;i++){let t=i/20;p.push(V(-2+4*t,1.0-.90*4*t*(1-t),-.15+j*.15))}cable(p,.029,'blacksteel');for(let x of [-2,2])segment(V(x,1,-.15+j*.15),V(x,1.15,-.15+j*.15),.075,'patina')}});
M('Lattice communication mast',1.5,4.2,1.5,()=>{for(let x of [-.65,.65])for(let z of [-.65,.65])rod(V(x,.05,z),V(x*.24,4,z*.24),.045,'blacksteel');for(let k=0;k<8;k++){let y=k*.49,w=.65*(1-y/5);for(let z of [-w,w]){rod(V(-w,y,z),V(w,y+.48,z),.025,'oxide');rod(V(-w,y,z),V(w,y,z),.030,'patina')}for(let x of [-w,w])rod(V(x,y,-w),V(x,y+.48,w),.025,'oxide')}B(0,3.75,.3,.42,.57,.12,'riveted');rod(V(0,4,0),V(0,4.4,0),.025,'brass')});
M('Industrial chimney',.9,3.2,.9,()=>{segment(V(0,.2,0),V(0,3.02,0),.30,'oxide');for(let y of [.2,.8,1.8,2.7,3.0])ring(0,y,0,.31,.045,'blacksteel');B(0,.10,0,.8,.2,.8,'riveted');for(let y=.35;y<2.9;y+=.22)rod(V(-.14,y,.37),V(.14,y,.37),.021,'brass');for(let x of [-.15,.15])rod(V(x,.2,.37),V(x,3,.37),.024,'blacksteel')});
M('Analog control console',1.05,1.35,.7,()=>{B(0,.48,0,.85,.96,.62,'riveted');chamfer(0,1.03,0,1,.55,.65,'patina');for(let x of [-.26,.26]){ring(x,1.14,.37,.16,.023,'brass','z');B(x,1.14,.34,.25,.24,.04,'white');rod(V(x,1.14,.38),V(x+.07,1.20,.38),.009,'blacksteel')}for(let x=-.31;x<.4;x+=.16)bolt(x,.86,.37,.036,x>0?'cyan':'red');B(0,.66,.34,.60,.09,.04,'amber',1,.7)});
category='Street furniture';
function streetLamp(h=3.4,wall=false){let x=0;if(!wall){B(0,.12,0,.35,.24,.35,'limestone');rod(V(0,.24,0),V(0,h,0),.075,'patina');ring(0,.45,0,.09,.025,'brass')}else B(0,h-.14,-.25,.25,.36,.16,'riveted');cable([V(0,h-.25,0),V(0,h,.10),V(.35,h,.10),V(.48,h-.12,.1)],.055,'blacksteel');chamfer(.48,h-.17,.10,.36,.21,.35,'oxide');B(.48,h-.29,.1,.28,.04,.28,'amber',1,1)}
M('Street lamp',.9,3.4,.5,()=>streetLamp());
M('Wall sconce',.9,.9,.5,()=>streetLamp(.8,true));
M('Public bench',1.9,1.1,.75,()=>{for(let x of [-.75,.75]){rod(V(x,.06,-.23),V(x,.48,-.23),.055,'blacksteel');rod(V(x,.06,.23),V(x,.48,.23),.055,'blacksteel');rod(V(x,.48,-.26),V(x,1,-.33),.05,'patina')}for(let z=-.25;z<.35;z+=.16)B(0,.47,z,1.9,.09,.13,'woodold');for(let y=.68;y<1.05;y+=.15)B(0,y,-.30,1.9,.11,.08,'woodold');for(let x of [-.91,.91])rod(V(x,.46,.22),V(x,.75,-.22),.035,'brass')});
M('Public litter bin',.6,.95,.6,()=>{segment(V(0,.08,0),V(0,.82,0),.26,'patina');for(let i=0;i<10;i++){let a=i*Math.PI/5;rod(V(.255*Math.cos(a),.12,.255*Math.sin(a)),V(.255*Math.cos(a),.80,.255*Math.sin(a)),.023,'blacksteel')}ring(0,.82,0,.27,.04,'brass');B(0,.86,0,.47,.08,.42,'oxide')});
M('Waste container',1.75,1.4,1.15,()=>{chamfer(0,.69,0,1.65,1.25,1.02,'patina',.12);for(let x of [-.75,.75])for(let z of [-.43,.43])sphere(x,.13,z,.12,.12,.10,'blacksteel',8,5);B(0,1.35,0,1.73,.12,1.1,'oxide');for(let x=-.62;x<.7;x+=.30)B(x,.68,.55,.07,.94,.12,'blacksteel');label(0,1.04,.58,.35,.22,'service')});
M('Steel street railing',2.5,1.1,.4,()=>{for(let x of [-1.2,0,1.2]){B(x,.06,0,.22,.12,.27,'riveted');rod(V(x,.12,0),V(x,1.08,0),.045,'blacksteel')}for(let y of [.25,.64,1.04])rod(V(-1.2,y,0),V(1.2,y,0),.032,y===1.04?'brass':'patina');for(let x=-1.05;x<1.1;x+=.30)rod(V(x,.28,0),V(x+.15,.64,0),.017,'oxide')});
M('Retractable bollard',.35,.85,.35,()=>{B(0,.05,0,.35,.1,.35,'riveted');segment(V(0,.1,0),V(0,.78,0),.11,'blacksteel');for(let y of [.21,.65,.75])ring(0,y,0,.115,.024,'brass');sphere(0,.78,0,.11,.08,.11,'patina',10,4)});
M('Transit shelter',2.8,2.8,1.5,()=>{for(let x of [-1.25,1.25])for(let z of [-.62,.62])rod(V(x,.05,z),V(x,2.53,z),.055,'patina');copyModel(15,0,2.17,0,0,1.08,.65,1.2);B(0,1.4,-.64,2.45,1.7,.045,'glass');for(let x of [-1.23,0,1.23])B(x,1.4,-.59,.065,1.8,.07,'brass');label(0,2.18,.66,1.08,.35,'transit');B(0,.48,-.38,2.25,.13,.45,'woodold');for(let x of [-.95,.95])B(x,.24,-.38,.10,.48,.37,'blacksteel')});
M('Analog telephone booth',1.05,2.35,1.05,()=>{for(let x of [-.46,.46])for(let z of [-.46,.46])B(x,1.16,z,.11,2.3,.11,'oxide');B(0,.10,0,1,.20,1,'limestone');B(0,2.28,0,1.08,.18,1.08,'patina');B(0,1.28,-.48,.88,1.75,.05,'glass');for(let x of [-.48,.48])B(x,1.25,0,.05,1.70,.87,'glass');label(0,2.07,.49,.7,.25,'poster');panel(0,1.29,-.39,.52,.66);cable([V(.12,1.49,-.29),V(.28,1.02,-.29),V(.08,.92,-.29)],.022);B(.14,1.42,-.29,.10,.31,.11,'blacksteel')});
M('Retro vending machine',.95,1.9,.75,()=>{chamfer(0,.93,0,.90,1.78,.70,'oxide');panel(0,1.21,.38,.72,1.05,'blacksteel');B(-.16,1.25,.445,.33,.80,.04,'glasslit',1,.46);for(let y=.96;y<1.65;y+=.19)for(let x of [-.25,-.11])B(x,y,.48,.085,.105,.035,'patina');B(.22,1.43,.46,.13,.19,.035,'cyan',1,.8);for(let y=.98;y<1.27;y+=.09)bolt(.23,y,.48,.025);B(0,.44,.43,.6,.25,.10,'blacksteel');label(0,1.75,.43,.60,.20,'poster')});
M('Newsstand kiosk',2.2,2.6,1.65,()=>{B(0,.95,0,2.1,1.9,1.55,'patina');B(0,1.55,.80,1.8,.58,.06,'glasslit',1,.32);B(0,1.17,.87,2.15,.16,.32,'woodold');copyModel(15,0,1.95,.15,0,.9,.75,1.35);for(let x of [-.8,.8])label(x,.64,.83,.37,.5,'poster');B(0,.17,0,2.2,.25,1.7,'limestone')});
M('City planter',1.1,.8,1.1,()=>{segment(V(0,.1,0),V(0,.7,0),.48,'limestone');ring(0,.7,0,.49,.06,'brass');segment(V(0,.68,0),V(0,.70,0),.43,'soil');for(let i=0;i<12;i++){let a=i*Math.PI/6;sphere(.25*Math.cos(a),.77+rand()*.18,.25*Math.sin(a),.18,.20,.14,'leaf',8,5,.3)}});
M('Postal mailbox',.65,1.35,.55,()=>{chamfer(0,.75,0,.61,1.14,.48,'oxide',.08);B(0,.20,0,.38,.4,.38,'blacksteel');B(0,1.04,.26,.45,.11,.06,'blacksteel');B(0,1.12,.3,.51,.05,.09,'brass');label(0,.76,.30,.38,.35,'poster')});
category='Signs and wayfinding';
function signBox(w,h,tex,m='patina',vertical=false){chamfer(0,h/2,0,w+.12,h+.12,.19,m,.06);plaque(0,h/2,.103,w,h,tex);for(let x of [-w/2,w/2])for(let y of [.06,h-.06])bolt(x,y,.12,.023);B(0,h+.05,0,w+.15,.06,.23,'trim')}
M('Shop fascia',2.3,.65,.3,()=>{signBox(2.2,.55,'shop');B(0,.06,.14,2.15,.035,.04,'amber',1,.8)});
M('Vertical illuminated sign',.55,2.3,.45,()=>{signBox(.44,2.10,'signvertical','oxide',true);for(let y=.15;y<2.1;y+=.27)B(-.27,y,.12,.035,.16,.04,'cyan',1,1);for(let y of [.25,1.92])rod(V(0,y,-.12),V(0,y,-.5),.045,'blacksteel')});
M('Analog electronic display',1.7,.9,.4,()=>{signBox(1.58,.76,'digital');for(let x of [-.73,.73])B(x,.43,.13,.045,.63,.04,'cyan',1,.75);B(0,.07,.17,1.56,.055,.04,'brass')});
M('Street name plate',1.4,2.5,.4,()=>{rod(V(0,0,0),V(0,2.4,0),.055,'blacksteel');let old=verts.length;signBox(1.34,.35,'streetname');for(let i=old;i<verts.length;i+=11)verts[i+1]+=1.94;B(0,.08,0,.23,.16,.23,'riveted')});
M('Wayfinding post',1.4,2.6,.45,()=>{rod(V(0,0,0),V(0,2.55,0),.048,'patina');for(let y of [1.55,1.99]){B(.25,y,.04,1.24,.33,.095,'oxide');plaque(.25,y,.10,1.16,.27,'transit');B(-.38,y,.09,.12,.29,.06,'amber',1,.7)}});
M('Traffic signal',.65,3.6,.5,()=>{rod(V(0,.08,0),V(0,3.35,0),.075,'patina');B(0,.08,0,.30,.16,.3,'limestone');chamfer(0,2.95,.10,.40,1.04,.26,'blacksteel');for(let [i,m] of ['red','amber','cyan'].entries()){let y=3.27-i*.31;segment(V(0,y,.22),V(0,y,.30),.115,'blacksteel');segment(V(0,y,.30),V(0,y,.34),.086,m);B(0,y+.12,.32,.25,.06,.15,'oxide')}});
M('Road warning sign',.8,2.3,.3,()=>{rod(V(0,.05,0),V(0,2.2,0),.045,'blacksteel');let old=verts.length;signBox(.66,.66,'warning','oxide');for(let i=old;i<verts.length;i+=11)verts[i+1]+=1.44});
M('Industrial hazard placard',.85,.65,.16,()=>signBox(.76,.52,'warning','oxide'));
M('Building number plaque',.42,.36,.17,()=>signBox(.34,.27,'streetnum','brass'));
M('Weathered street poster',.8,1.1,.10,()=>{B(0,.56,0,.78,1.08,.06,'mortar');plaque(0,.56,.035,.72,1.02,'poster');for(let y of [.07,1.03])B(0,y,.055,.78,.035,.03,'oxide')});
category='Vegetation';
function tree(h=3,r=.92,dry=false){let trunk=[V(0,0,0),V(.05,h*.35,-.05),V(-.09,h*.64,.10),V(.05,h*.86,0)];cable(trunk,.09+(h*.013),'woodold');for(let j=0;j<7;j++){let a=j*2.399,rr=r*(.45+rand()*.38),yy=h*(.55+rand()*.29),x=rr*Math.cos(a),z=rr*Math.sin(a);cable([V(0,h*.39,0),V(x*.6,yy*.83,z*.6),V(x,yy,z)],h*.018,'woodold');for(let k=0;k<3;k++){let xx=x+(rand()-.5)*r*.5,zz=z+(rand()-.5)*r*.5,Y=yy+rand()*h*.18;rod(V(x,yy,z),V(xx,Y,zz),.02,'woodold');if(!dry)sphere(xx,Y,zz,r*.45,r*.34,r*.40,k%2?'leaf':'foliage',9,6,.35)}}}
M('Small urban tree',2.1,3.8,2.1,()=>tree(3.3,1.15));
M('Mature shade tree',4.3,6,4.3,()=>tree(5.5,2.0));
M('Dry tree',2.4,4,2.4,()=>tree(4,1.6,true));
M('Dense shrub',1.2,1.15,1.2,()=>{for(let i=0;i<11;i++){let a=i*2.4,r=.22+rand()*.28;rod(V(0,0,0),V(r*Math.cos(a),.52,r*Math.sin(a)),.018,'woodold');sphere(r*Math.cos(a),.42+rand()*.3,r*Math.sin(a),.28,.29,.24,i%2?'leaf':'foliage',9,6,.45)}});
M('Grass patch',1.1,.5,1.1,()=>{for(let i=0;i<75;i++){let x=(rand()-.5),z=(rand()-.5),h=.13+rand()*.32,w=.03+rand()*.03,a=rand()*6.28;quad(V(x-w,0,z),V(x+w,0,z),V(x+.1*Math.cos(a),h,z+.1*Math.sin(a)),V(x+.1*Math.cos(a),h,z+.1*Math.sin(a)),'foliage',1,1)}});
M('Climbing ivy',1.4,2.5,.3,()=>{for(let j=0;j<4;j++){let p=[];for(let i=0;i<20;i++){let y=i*.12,x=(j-1.5)*.29+.12*Math.sin(i*.9+j);p.push(V(x,y,0));if(i%2===0)sphere(x,y,.05,.14,.09,.07,i%3?'leaf':'foliage',6,4,.3)}cable(p,.019,'woodold')}});
M('Potted plant',.8,1.4,.8,()=>{segment(V(0,.04,0),V(0,.5,0),.31,'oxide');ring(0,.52,0,.33,.044,'brass');segment(V(0,.49,0),V(0,.51,0),.28,'soil');for(let i=0;i<12;i++){let a=i*2.4;rod(V(0,.5,0),V(.28*Math.cos(a),.91+rand()*.35,.28*Math.sin(a)),.015,'foliage');sphere(.28*Math.cos(a),.9+rand()*.32,.28*Math.sin(a),.12,.22,.09,'leaf',8,5,.2)}});
M('Urban garden bed',2.6,.9,1.6,()=>{B(0,.18,0,2.5,.35,1.5,'limestone');B(0,.36,0,2.3,.05,1.3,'soil');for(let i=0;i<16;i++){let x=(rand()-.5)*2.2,z=(rand()-.5)*1.1;sphere(x,.49+rand()*.13,z,.24,.22,.20,i%3?'foliage':'leaf',8,5,.35)}});
category='Small environment props';
function crate(w=1,h=.75,d=.8,m='woodold'){B(0,h/2,0,w,h,d,m);for(let x of [-w/2+.07,w/2-.07])for(let z of [-d/2+.035,d/2-.035])B(x,h/2,z,.1,h,.08,'blacksteel');for(let y of [.08,h-.08]){B(0,y,d/2+.02,w,.10,.06,'brass');B(0,y,-d/2-.02,w,.10,.06,'brass')}for(let x of [-w*.38,w*.38])for(let y of [.12,h-.12])bolt(x,y,d/2+.055,.027)}
M('Wood shipping crate',1,.8,.8,()=>crate());
M('Metal cargo crate',1.15,.72,.80,()=>{crate(1.15,.7,.8,'riveted');panel(0,.35,.43,.84,.44,'patina');B(0,.44,.51,.23,.08,.04,'blacksteel');for(let x of [-.43,.43])B(x,.38,.47,.075,.34,.09,'oxide')});
M('Steel oil drum',.66,1,.66,()=>{segment(V(0,.08,0),V(0,.94,0),.30,'oxide');for(let y of [.10,.35,.68,.93])ring(0,y,0,.31,.033,'blacksteel');segment(V(0,.94,0),V(0,.965,0),.30,'patina');segment(V(.15,.965,0),V(.15,.99,0),.045,'brass');label(0,.50,.31,.30,.28,'warning')});
M('Wood pallet',1.2,.17,.85,()=>{for(let x of [-.5,0,.5])B(x,.065,0,.12,.13,.85,'woodold');for(let z=-.36;z<.4;z+=.18)B(0,.155,z,1.2,.045,.15,'woodold');for(let x of [-.5,.5])for(let z of [-.3,.3])B(x,.18,z,.025,.01,.025,'blacksteel')});
M('Metal cafe chair',.65,.95,.65,()=>{B(0,.48,0,.49,.08,.48,'woodold');for(let x of [-.22,.22])for(let z of [-.21,.21])rod(V(x,.02,z),V(x,.48,z),.029,'patina');for(let x of [-.23,.23])rod(V(x,.48,-.23),V(x,.92,-.25),.035,'blacksteel');B(0,.81,-.25,.48,.22,.07,'oxide')});
M('Workshop table',1.4,1,.8,()=>{B(0,.92,0,1.4,.13,.8,'woodold');for(let x of [-.61,.61])for(let z of [-.34,.34])rod(V(x,.04,z),V(x,.86,z),.045,'patina');B(0,.27,0,1.19,.08,.68,'grate');B(.54,.70,.4,.23,.22,.07,'riveted')});
M('Maintenance ladder',.6,3,.25,()=>{for(let x of [-.26,.26])rod(V(x,0,0),V(x,3,0),.035,'patina');for(let y=.2;y<2.95;y+=.27)rod(V(-.26,y,0),V(.26,y,0),.027,'brass');for(let y of [.35,2.65])for(let x of [-.26,.26])rod(V(x,y,0),V(x,y,-.25),.029,'blacksteel')});
M('Cardboard carton',.7,.6,.6,()=>{B(0,.3,0,.7,.6,.58,'cardboard');B(0,.605,0,.12,.015,.58,'trim');B(0,.51,.295,.12,.18,.013,'trim');plaque(-.17,.32,.301,.23,.29,'poster')});
M('Wire basket',.75,.52,.55,()=>{B(0,.06,0,.72,.12,.53,'grate');for(let x of [-.36,.36])for(let z of [-.26,.26])rod(V(x*.8,.11,z*.8),V(x,.5,z),.022,'blacksteel');for(let y of [.16,.27,.38,.50]){rod(V(-.36,y,.26),V(.36,y,.26),.014,'patina');rod(V(-.36,y,-.26),V(.36,y,-.26),.014,'patina');for(let x of [-.36,.36])rod(V(x,y,-.26),V(x,y,.26),.014,'patina')}for(let x=-.30;x<.31;x+=.09)for(let z of [-.26,.26])rod(V(x,.11,z*.8),V(x,.50,z),.012,'brass')});
M('Hand cart',.9,1.3,1.2,()=>{B(0,.26,0,.81,.16,1.12,'woodold');for(let x of [-.42,.42])for(let z of [-.4,.4]){segment(V(x-.065,.13,z),V(x+.065,.13,z),.13,'blacksteel');segment(V(x+.067,.13,z),V(x+.079,.13,z),.065,'brass')}for(let x of [-.36,.36])rod(V(x,.30,-.5),V(x,1.26,-.62),.039,'patina');rod(V(-.36,1.26,-.62),V(.36,1.26,-.62),.043,'oxide')});
M('Workshop tool chest',.85,.7,.5,()=>{chamfer(0,.35,0,.82,.68,.46,'oxide');for(let y of [.15,.29,.43,.57]){B(0,y,.25,.75,.115,.065,'patina');B(0,y,.30,.29,.035,.06,'brass')}rod(V(-.18,.71,0),V(.18,.71,0),.03,'blacksteel')});
M('Traffic cone',.45,.75,.45,()=>{B(0,.055,0,.45,.11,.45,'blacksteel');for(let i=0;i<15;i++){let a=i*2*Math.PI/15,b=(i+1)*2*Math.PI/15;let p=(r,t,y)=>V(r*Math.cos(t),y,r*Math.sin(t));for(let [rr,rr2,y,y2,m] of [[.18,.115,.11,.36,'oxide'],[.115,.085,.36,.49,'white'],[.085,.03,.49,.73,'oxide']])quad(p(rr,a,y),p(rr,b,y),p(rr2,b,y2),p(rr2,a,y2),m,1,1)}});
category='Vehicles';
function wheel(x,y,z,r=.36,width=.22){segment(V(x-width/2,y,z),V(x+width/2,y,z),r,'rubber');for(let s of [-1,1]){segment(V(x+s*(width/2),y,z),V(x+s*(width/2+.025),y,z),r*.57,'blacksteel');segment(V(x+s*(width/2+.028),y,z),V(x+s*(width/2+.045),y,z),r*.36,'brass')}for(let i=0;i<10;i++){let a=i*Math.PI/5;segment(V(x-width/2,y+r*.89*Math.cos(a),z+r*.89*Math.sin(a)),V(x+width/2,y+r*.89*Math.cos(a),z+r*.89*Math.sin(a)),.035,'blacksteel')}}
function van(w,l,h,type,m){let R=type==='bus'?.52:.36;for(let x of [-w*.47,w*.47])for(let z of [-l*.29,l*.29])wheel(x,R,z,R,type==='bus'?.28:.22);B(0,R+.16,0,w*.84,.25,l*.92,'blacksteel');let bodyH=h*.44;chamfer(0,R+.35+bodyH/2,0,w,bodyH,l*.96,m,.13);B(0,R+.3,l*.49,w*.97,.16,.13,'brass');B(0,R+.3,-l*.49,w*.97,.16,.13,'blacksteel');let cabinH=h*.40,cabZ=type==='cargo'?l*.26:0,cabL=type==='cargo'?l*.38:type==='car'?l*.55:l*.88;chamfer(0,R+.35+bodyH+cabinH*.48,cabZ,w*.88,cabinH,cabL,m,.15);
 for(let z of [cabZ-cabL/2,cabZ+cabL/2]){chamfer(0,R+.35+bodyH+cabinH*.52,z+(z>cabZ?.025:-.025),w*.72,cabinH*.65,.06,'glass',.10);B(0,R+.35+bodyH+cabinH*.52,z+(z>cabZ?.065:-.065),.055,cabinH*.65,.04,'blacksteel')}
 for(let x of [-w*.45,w*.45]){let count=type==='bus'?5:type==='car'?2:3;for(let i=0;i<count;i++){let z=cabZ-cabL*.39+i*cabL*.78/Math.max(1,count-1);B(x,R+.35+bodyH+cabinH*.52,z,.045,cabinH*.64,cabL*.70/count,'glass');B(x*1.06,R+.35+bodyH*.84,z,.045,.075,.17,'brass')}B(x,R+.38+bodyH*.3,0,.09,.09,l*.94,'oxide')}
 for(let x of [-w*.34,w*.34]){B(x,R+.47,l*.49,.28,.15,.075,'amber',1,.9);B(x,R+.44,-l*.49,.23,.12,.06,'red',1,.4)}for(let i=0;i<6;i++)B(-w*.31+i*w*.12,R+.35,l*.50,.055,.14,.055,'blacksteel');if(type==='cargo'){B(0,R+.35+bodyH+.52,-l*.20,w*.96,1.04,l*.50,'riveted');for(let z=-l*.38;z<-l*.01;z+=.24)for(let x of [-w*.49,w*.49])B(x,R+.35+bodyH+.52,z,.045,.95,.07,'oxide')}if(type==='service'){B(0,R+.35+bodyH+cabinH+.03,cabZ,.6,.14,.30,'blacksteel');B(0,R+.35+bodyH+cabinH+.14,cabZ,.48,.11,.24,'amber',1,1)}}
M('Retro city coupe',1.8,2.1,4.0,()=>van(1.8,3.9,1.6,'car','patina'));
M('Maintenance utility car',1.9,2.3,4.0,()=>van(1.9,4.0,1.7,'service','oxide'));
M('Delivery van',2.0,2.8,4.5,()=>van(2,4.5,2.05,'van','patina'));
M('Compact cargo truck',2.3,3,5.2,()=>van(2.3,5.2,1.9,'cargo','rust'));
M('City transit bus',2.6,3.8,7.2,()=>van(2.6,7.2,2.75,'bus','patina'));
function bike(motor){let r=motor?.38:.34,z1=-.72,z2=.72;for(let z of [z1,z2]){wheel(0,r,z,r,motor?.17:.08);ring(0,r,z,r*.75,.018,'brass','z')}let a=V(0,r,z1),b=V(0,.81,-.28),c=V(0,.54,.06),d=V(0,1.08,.38),e=V(0,r,z2);for(let [p,q] of [[a,b],[b,c],[c,a],[b,d],[c,d],[d,e]])rod(p,q,motor?.065:.029,'patina');B(0,1.0,-.29,motor?.38:.25,.1,motor?.46:.26,'blacksteel');rod(d,V(0,1.23,.45),.045,'blacksteel');rod(V(-.30,1.23,.45),V(.30,1.23,.45),.034,'brass');if(motor){sphere(0,.89,-.05,.21,.16,.34,'oxide',10,6);B(0,.57,-.15,.41,.36,.42,'rib');B(0,1.02,.56,.23,.18,.11,'amber',1,1);rod(V(.19,.45,-.5),V(.19,.47,.25),.055,'oxide')}}
M('Retro motorcycle',.7,1.4,2,()=>bike(true));
M('City bicycle',.65,1.3,1.9,()=>bike(false));
M('Electric street tram',2.6,4,8,()=>{van(2.5,7.4,2.65,'bus','oxide');B(0,.12,0,1.4,.12,6.4,'blacksteel');for(let z of [-2.6,2.6])B(0,.12,z,1.9,.12,.4,'blacksteel');let y=3.26;rod(V(-.4,y,-.4),V(.4,y+.62,.4),.035,'blacksteel');rod(V(.4,y,-.4),V(-.4,y+.62,.4),.035,'blacksteel');rod(V(-.52,y+.62,.4),V(.52,y+.62,.4),.045,'brass')});
category='Landmarks and structures';
function building(w,d,floors,m='brick'){let h=floors*2.8;B(0,h/2,0,w,h,d,m,1.2);for(let y=0;y<h;y+=2.8){B(0,y+.13,0,w+.12,.22,d+.12,'limestone');for(let x=-w/2+.8;x<w/2-.4;x+=1.55)copyModel(y===0?19:21,x,y+.60,d/2+.04,0,.92,y===0?1.0:1.15,.65);for(let z=-d/2+.8;z<d/2-.4;z+=1.55)copyModel(24,w/2+.04,y+.95,z,Math.PI/2,.75,.80,.68)}B(0,h+.13,0,w+.26,.26,d+.26,'roofsheet');for(let z of [-d/2,d/2])B(0,h+.48,z,w+.19,.72,.25,'brick');for(let x of [-w/2,w/2])B(x,h+.48,0,.25,.72,d,'brick');return h}
M('Underground metro entrance',5.5,3.4,5.2,()=>{B(0,.12,0,5.4,.24,5.1,'concrete');for(let x of [-2.45,2.45]){B(x,.48,0,.32,.96,4.8,'limestone');rod(V(x,1,2.25),V(x,1,-2.25),.046,'brass');for(let z of [-2.0,0,2.0])rod(V(x,.93,z),V(x,2.55,z),.055,'patina')}for(let i=0;i<9;i++)B(0,.26+i*.18,1.8-i*.43,4.5,.17,.43,'grate');B(0,2.82,-1.3,5.3,.26,2.7,'roofsheet');label(0,2.64,1.9,2.25,.64,'transit');B(0,2.51,1.92,2.7,.05,.05,'cyan',1,1)});
M('Commercial corner building',6.5,12,5.5,()=>{let h=building(6,5.2,4,'limestone');copyModel(5,2.3,2.82,2.75,0,.85,1,.65);copyModel(15,0,2.10,2.9,0,2.1,.8,1.2);for(let y of [3.0,5.8,8.6])copyModel(12,-1.5,y,3.0,0,1.1,.85,.9);label(0,2.56,3.14,3.4,.62,'shop');copyModel(41,0,h+.15,0,0,1.4,1,1.4)});
M('Communications tower',4.0,13,4,()=>{B(0,.55,0,3.8,1.1,3.8,'concrete');copyModel(51,0,1,0,0,2.5,2.5,2.5);for(let x of [-.65,.65])copyModel(49,x,11,0,0,.9,.9,.9);B(0,10.8,0,2.4,.4,2.4,'riveted');B(0,11.1,0,.28,.18,.28,'red',1,1)});
M('Compact manufacturing plant',8.0,6.0,6.0,()=>{B(0,1.9,0,7.8,3.8,5.8,'brick');for(let x of [-2.6,0,2.6]){copyModel(9,x,3.8,0,0,1,1.4,2.3);copyModel(20,x,.12,2.95,0,.95,1.25,.9)}for(let x of [-2.7,2.7])copyModel(52,x,3.8,-1.6,0,1,1,1);for(let x of [-3.4,3.4])copyModel(43,x,.1,3.65,0,.6,.85,.6);label(0,3.3,3.05,2.3,.52,'service')});
M('District power station',7,6.4,6.0,()=>{B(0,.18,0,7,.36,6,'concrete');B(-1.8,1.6,-.25,3,2.85,4.5,'mortar');copyModel(18,-1.8,.36,2.05,0,1.2,1.1,.8);for(let z of [-1.35,1.2])copyModel(48,1.3,.36,z,0,1.2,1.2,1.2);copyModel(43,-1.4,3.20,-1.2,0,1.6,1,1.6);for(let x of [-2.5,2.6])rod(V(x,.3,-2.4),V(x,5.8,-2.4),.09,'blacksteel');copyModel(50,0,4.7,-2.4,0,1.3,.7,1)});
M('Residential tower',5.2,18,5.2,()=>{let h=building(5,5,6,'brick');for(let y=3.1;y<h-1;y+=2.8){copyModel(12,-1.15,y,2.83,0,.95,.9,.78);copyModel(12,1.15,y,2.83,0,.95,.9,.78)}copyModel(49,0,h+.25,0,0,1.2,1,1.2)});
M('Multi-storey parking structure',7,10,5.5,()=>{for(let y=0;y<9;y+=2.8){B(0,y+.13,0,7,.26,5.5,'concrete');for(let x of [-3.2,0,3.2])for(let z of [-2.4,2.4])copyModel(7,x,y+.24,z,0,.85,.84,.85);for(let x of [-2.2,0,2.2])B(x,y+.48,2.73,2.1,.55,.15,'riveted');B(0,y+2.35,2.74,6.8,.12,.12,'amber',1,.5);if(y<5)copyModel(33,2.2,y+.18,0,0,.75,3,2.0)}B(0,9.1,0,7,.3,5.5,'concrete');label(-1.7,2.2,2.85,2.4,.5,'streetname')});
M('Covered market hall',8.5,5.2,6,()=>{B(0,.2,0,8,.4,5.8,'paving');for(let x of [-3.75,-1.9,0,1.9,3.75])for(let z of [-2.6,2.6])copyModel(7,x,.4,z,0,.65,1.1,.65);for(let x of [-2.7,0,2.7])copyModel(9,x,3.6,0,0,1.1,1.3,2.3);for(let x of [-2.8,0,2.8])copyModel(64,x,.4,-.7,0,.95,1,.95);label(0,3.15,2.8,3.2,.55,'shop')});
M('Central urban plaza',10,.8,10,()=>{B(0,.14,0,10,.28,10,'paving',2);for(let i=0;i<4;i++){let a=i*Math.PI/2;copyModel(65,3.3*Math.cos(a),.28,3.3*Math.sin(a),a,1.1,1.0,1.1);copyModel(56,3.9*Math.cos(a+.3),.28,3.9*Math.sin(a+.3),a,1,1,1)}for(let i=0;i<48;i++){let a=i*Math.PI/24,b=(i+1)*Math.PI/24;let p=(r,t)=>V(r*Math.cos(t),.29,r*Math.sin(t));quad(p(1.5,a),p(1.7,a),p(1.7,b),p(1.5,b),'brass',.25,.25)}segment(V(0,.28,0),V(0,.73,0),1.0,'limestone');ring(0,.72,0,.94,.075,'brass')});
M('Elevated water tower',4.5,9,4.5,()=>{for(let x of [-1.65,1.65])for(let z of [-1.65,1.65]){rod(V(x,0,z),V(x*.65,6,z*.65),.13,'blacksteel');for(let y of [2,4]){rod(V(x*(1-y/12),y,z*(1-y/12)),V(-x*(1-(y+2)/12),y+2,z*(1-(y+2)/12)),.065,'oxide')}}B(0,5.9,0,3.2,.25,3.2,'grate');segment(V(0,6.1,0),V(0,8.4,0),1.7,'patina');sphere(0,8.4,0,1.7,.65,1.7,'roofsheet',16,8);for(let y of [6.25,7.4,8.2])ring(0,y,0,1.72,.055,'blacksteel');copyModel(91,1.1,0,1.65,0,1,2.05,1);label(0,7.3,1.73,1.1,.55,'service')});
const modelCount=kit.length;
category='Materials and textures';
const families=[['Brick','brick'],['Concrete','concrete'],['Painted plaster','limestone'],['Painted metal','patina'],['Rusty metal','oxide'],['Corrugated metal','roofsheet'],['Copper / brass','brass'],['Glass','glass'],['Asphalt','asphalt'],['Paving stone','paving'],['Ceramic tile','tilewall'],['Wood','woodold'],['Soil','soil'],['Foliage','foliage'],['Emissive surface','cyan'],['Weathering and decals','decal']];
for(let [name,mat] of families){M(name,1.9,1.9,.5,()=>{B(0,.1,0,1.95,.2,.8,'blacksteel');B(0,1.03,0,1.85,1.65,.30,mat,1,mat==='cyan'?.85:0);B(0,.23,.19,1.90,.07,.07,'brass');for(let x of [-.85,.85])for(let y of [.33,1.76])bolt(x,y,.18,.024)})}

function ground(x,z,w,d,y,mat,scale){quad(V(x-w/2,y,z+d/2),V(x+w/2,y,z+d/2),V(x+w/2,y,z-d/2),V(x-w/2,y,z-d/2),mat,w*scale,d*scale)}
// District: exactly 50 x 50 metres, modular assembly and hand-placed street details.

verts=[];solids=[];
const lamps=[];
function lamp(x,y,z,r,g,b,range=7){lamps.push([x,y,z,range,r,g,b]);}
function place(name,x,y,z,a=0,sx=1,sy=sx,sz=sx){let id=kit.findIndex(k=>k.name.toLowerCase().includes(name.toLowerCase()));if(id>=0)copyModel(id,x,y,z,a,sx,sy,sz)}
// 50m footprint, subdivided for paving variation and wet surface light.
for(let x=-24;x<25;x+=2)for(let z=-24;z<25;z+=2){
 let road=Math.abs(x)<4||Math.abs(z)<3||Math.abs(x-15)<2||Math.abs(x+15)<2;
 ground(x,z,2,2,road?.01:.12,road?'asphalt':'paving',road?1.1:1.8);
}
for(let z=-24;z<25;z+=1.6){if(Math.abs(z)>3)B(.03,.027,z,.085,.012,.82,'white');}
for(let x=-24;x<25;x+=1.6){if(Math.abs(x)>5)B(x,.027,0,.82,.012,.085,'white');}
for(let z of [-3.6,3.6])for(let x=-2.85;x<3;x+=.56)B(x,.030,z,.31,.015,1.05,'white');
for(let z=-24;z<25;z+=2){if(Math.abs(z)>4)for(let s of [-1,1])B(s*3.96,.095,z,.24,.19,1.97,'limestone');}
for(let x=-24;x<25;x+=2){if(Math.abs(x)>5)for(let s of [-1,1])B(x,.095,s*2.94,1.97,.19,.24,'limestone');}
function facadeWindow(x,y,z,w,h,lit,a){
 const start=verts.length;B(0,h/2,0,w+.18,h+.18,.14,'blacksteel');B(0,h/2,.085,w-.07,h-.06,.035,lit?'glasslit':'glass',1,lit?.76:0);
 B(0,.04,.155,w+.36,.1,.32,'limestone');B(0,h+.05,.13,w+.26,.10,.23,'oxide');
 for(let u of [-w/2,0,w/2])B(u,h/2,.13,.055,h+.12,.10,'patina');
 B(0,h*.62,.135,w,.05,.08,'brass');
 let co=Math.cos(a),si=Math.sin(a);
 for(let i=start;i<verts.length;i+=11){let X=verts[i],Z=verts[i+2],nx=verts[i+3],nz=verts[i+5];verts[i]=x+co*X+si*Z;verts[i+1]+=y;verts[i+2]=z-si*X+co*Z;verts[i+3]=co*nx+si*nz;verts[i+5]=-si*nx+co*nz;}
}
function districtBuilding(x,z,w,d,n,m,front,style){
 let H=n*2.85;block(x,z,w,d,H,m);
 for(let j=0;j<=n;j++){let y=j*2.85;band(x,z,w+.12,d+.12,y+.13,j===n?'oxide':'limestone');if(j===n)band(x,z,w+.26,d+.26,y+.32,'blacksteel');}
 for(let a of [0,Math.PI/2,Math.PI,Math.PI*1.5]){
   const co=Math.cos(a),si=Math.sin(a),width=Math.abs(co)>.5?w:d,dep=Math.abs(co)>.5?d:w;
   let count=Math.max(2,Math.floor(width/1.65)),step=width/count;
   let pt=(u,y,v=0)=>[x+co*u+si*(dep/2+v),y,z-si*u+co*(dep/2+v)];
   for(let j=0;j<n;j++)for(let k=0;k<count;k++){
      let u=-width/2+(k+.5)*step,lit=rand()<(j===0?.6:.37),P=pt(u,j*2.85+(j===0?.32:1.0),.07);
      facadeWindow(...P,step*(j===0?.81:.58),j===0?1.9:1.27,lit,a);
   }
   for(let u of [-width/2+.14,width/2-.14]){let P=pt(u,H/2,.1);B(...P,Math.abs(co)>.5?.20:.22,H-.2,Math.abs(co)>.5?.22:.20,'limestone');}
   if(Math.abs(Math.sin(a-front))<.01&&Math.cos(a-front)>.9){
      let p=pt(0,0,.55);place('Glazed storefront door',...p,a,1,1,1);
      let q=pt(0,2.65,.51);place('Shop fascia',...q,a,Math.min(width/3,1.5),.65,.9);
      let t=pt(width*.32,3.08,.51);place('Vertical illuminated sign',...t,a,.91,1.15,1);
      let q2=pt(-width*.34,2.61,.72);place('Wall sconce',q2[0],q2[1]-2.3,q2[2],a,.75,.8,.8);
      if(style%2===0){let aw=pt(0,2.55,.69);let ww=Math.min(width-.5,5.3);if(Math.abs(co)>.5){B(aw[0],aw[1],aw[2],ww,.17,1.25,'roofsheet');B(aw[0],aw[1]-.10,aw[2]+co*.65,ww,.07,.08,'cyan',1,1);}else{B(aw[0],aw[1],aw[2],1.25,.17,ww,'roofsheet');B(aw[0]+si*.65,aw[1]-.10,aw[2],.08,.07,ww,'cyan',1,1);}}
      if(style%3===1){let p2=pt(-width*.27,5.55,.45);place('Wall ventilation unit',...p2,a,.7,.75,.7);let p3=pt(width*.18,5.9,.30);place('Balcony',...p3,a,.82,.9,.85);}
      // rain gutters and pipe along the facade
      let p4=pt(width*.43,.2,.19),p5=pt(width*.43,H-.15,.19);rod(p4,p5,.075,'oxide');for(let y=1;y<H;y+=1.7){let p=pt(width*.43,y,.20);B(...p,.19,.10,.19,'brass');}
   }
 }
 B(x,H+.21,z,w+.25,.30,d+.25,'roofsheet');for(let s of [-1,1]){B(x,H+.56,z+s*d/2,w+.2,.58,.20,'brick');B(x+s*w/2,H+.56,z,.20,.58,d,'brick');}
 if(style%2===0)place('Rooftop antenna',x+w*.22,H+.4,z-d*.22,0,.82,.9,.82);
 if(style%3===0)place('Industrial chimney',x-w*.23,H+.35,z+d*.2,0,.85,1.1,.85);
}
const blocks=[
 [-8.5,17.7,7.1,10.3,4,'brick',Math.PI/2,1],[8.6,19.4,7.0,8.8,3,'limestone',-Math.PI/2,2],
 [-8.65,7.8,7.2,7.1,5,'concrete',Math.PI/2,3],[8.6,8.8,7.4,8.5,3,'brick',-Math.PI/2,4],
 [-8.6,-8.0,7.4,8.2,4,'limestone',Math.PI/2,5],[8.7,-8.8,7.4,9.5,5,'brick',-Math.PI/2,6],
 [-8.8,-19.2,7.1,9.2,6,'brick',Math.PI/2,7],[8.8,-19.7,7.5,8.0,4,'concrete',-Math.PI/2,8],
 [-20.5,17.8,7.1,11.7,3,'brick',0,9],[20.5,17.5,7.4,10,4,'limestone',0,10],
 [-20.6,-8.5,7.7,9,5,'concrete',0,11],[20.7,-18.6,7.8,10,6,'brick',0,12],
 [-20.2,-20.5,7.8,7.4,4,'brick',0,13]
];
for(let b of blocks)districtBuilding(...b);
// Market, power yard and small plaza: authored landmarks.
place('Covered market hall',19.4,.12,-7.5,Math.PI/2,.78,.9,1.08);
place('District power station',-20.5,.12,7.1,Math.PI/2,.9,.9,.86);
place('Elevated water tower',21,.12,7.6,0,.83,1.14,.83);
place('Underground metro entrance',-9.6,.12,-.05,Math.PI/2,.78,.86,.78);
place('Central urban plaza',20.2,.12,0,0,.83,.65,.58);
for(let z of [15,5,-4,-14,-23])for(let s of [-1,1]){
 let x=s*4.25;place('Street lamp',x,.12,z,s<0?Math.PI/2:-Math.PI/2,.85,1.0,.85);
 if((z===15||z===-4||z===-23))lamp(x,3.18,z,1.0,.57,.23,8);
 if(z===5||z===-14)lamp(x,2.9,z,.18,.83,.78,9);
}
for(let z of [20,11,-7,-18])for(let s of [-1,1]){
 let x=s*4.95;place('Retro vending machine',x,.14,z,s<0?Math.PI/2:-Math.PI/2,.72);
 place('Potted plant',s*4.66,.14,z+1.1,0,.65);place('Public litter bin',s*4.55,.14,z-1.0,0,.74);
}
for(let z of [17,9,-9,-20]){let s=z>0?-1:1;place('Transit shelter',s*4.65,.12,z,s<0?Math.PI/2:-Math.PI/2,.78,.82,.9)}
place('Retro city coupe',1.9,.025,12.1,.04,.9);place('Delivery van',-1.9,.025,-12,Math.PI,.90);
place('Retro motorcycle',3.15,.025,6.4,.2,.9);place('City bicycle',-4.35,.12,3.8,Math.PI/2,.85);
place('Compact cargo truck',-17,.025,1.55,Math.PI/2,.82);place('City transit bus',18,.025,-1.35,Math.PI/2,.85);
for(let z of [-2,12,-18])for(let s of [-1,1]){place('Steel oil drum',s*12.6,.12,z,0,.9);place('Wood shipping crate',s*12.9,.12,z+.8,.2,.8);place('Cardboard carton',s*13.1,.69,z+.8,0,.6)}
for(let z of [18,-13]){place('Mature shade tree',-13.3,.12,z,0,.85);place('City planter',13.4,.12,z,0,1.2)}
for(let z of [11,-5,-17]){place('Suspended power cables',0,5.2,z,0,2.6,1.5,1.2);}
for(let z of [-5.0]){place('Pedestrian footbridge',0,4.0,z,0,2.3,1.05,1.2);for(let x of [-4.5,4.5])B(x,2.05,z,.31,4.1,.38,'blacksteel');B(0,4.34,z+.97,8.5,.075,.1,'amber',1,.9)}
// Overhead industrial conduits, cross streets and dark terminal threshold
for(let s of [-1,1]){let p=[V(s*12.4,.3,-22),V(s*12.4,5.5,-22),V(s*12.4,5.5,-8),V(s*12.4,5.5,21)];cable(p,.17,'oxide');for(let z=-21;z<22;z+=4.5)rod(V(s*12.4,5.5,z),V(s*10.8,5.5,z),.06,'blacksteel')}
for(let s of [-1,1]){place('Arched tunnel portal',s*15,.12,-23.9,0,.86,1.1,.75)}
place('Arched tunnel portal',0,.12,-24.1,0,1.7,1.35,.6);
B(0,2.4,-24.8,6.6,4.8,.24,'black');B(0,4.75,-24.65,7,.18,.22,'cyan',1,1);
lamp(0,3.5,-22,.24,.9,1.0,11);lamp(-5.2,2.8,8.7,.95,.46,.18,8);lamp(5.25,2.7,-8.9,.20,.95,.79,9);
lamp(0,4.5,-5,1,.55,.2,9);lamp(19.5,2.6,-5.2,1,.6,.26,7);lamp(-20.5,3.2,5.2,.25,.8,1.,8);
// Original lightbox typography and terminal frontage give the avenue a visual destination.
function neonBoard(x,y,z,w,h,a,texture,tint='cyan'){
 let start=verts.length;B(0,0,0,w+.16,h+.16,.16,'blacksteel');quad(V(-w/2,-h/2,.091),V(w/2,-h/2,.091),V(w/2,h/2,.091),V(-w/2,h/2,.091),texture,.999,.999,1,.92);
 B(0,h/2+.07,.11,w+.26,.055,.055,tint,1,1);B(0,-h/2-.07,.11,w+.26,.055,.055,tint,1,1);
 let co=Math.cos(a),si=Math.sin(a);for(let i=start;i<verts.length;i+=11){let X=verts[i],Z=verts[i+2],nx=verts[i+3],nz=verts[i+5];verts[i]=x+co*X+si*Z;verts[i+1]+=y;verts[i+2]=z-si*X+co*Z;verts[i+3]=co*nx+si*nz;verts[i+5]=-si*nx+co*nz}
}
neonBoard(-4.65,4.45,18.2,.91,2.4,Math.PI/2,'hotelneon','amber');
neonBoard(4.45,4.0,19.7,.92,2.10,-Math.PI/2,'marketneon','cyan');
neonBoard(-4.6,3.9,7.7,2.2,.75,Math.PI/2,'marketneon','amber');
neonBoard(4.5,4.6,-9.0,.95,2.1,-Math.PI/2,'hotelneon','amber');
B(0,8.05,-23.35,7.1,5.9,3.1,'brick');B(0,11.25,-23.35,7.4,.36,3.25,'roofsheet');
for(let x of [-2.25,0,2.25]){facadeWindow(x,7.55,-21.73,1.25,1.95,true,0);B(x,6.35,-21.70,.15,1.4,.30,'oxide');}
neonBoard(0,6.2,-21.67,4.9,1.34,0,'terminalneon','amber');
for(let x of [-3.42,3.42])B(x,8.1,-21.63,.18,5.8,.35,'limestone');
for(let z of [19.1,1.8]){let pts=[];for(let i=0;i<=14;i++){let t=i/14;pts.push(V(-5+t*10,6.8-1.35*4*t*(1-t),z+1.8*t))}cable(pts,.052,'blacksteel');for(let t of [.22,.5,.78]){let x=-5+t*10,y=6.8-1.35*4*t*(1-t),zz=z+1.8*t;rod(V(x,y,zz),V(x,y-.37,zz),.035,'blacksteel');B(x,y-.51,zz,.29,.29,.31,'amber',1,1);B(x,y-.36,zz,.37,.07,.39,'blacksteel');}}
lamps[0]=[-4.25,3.0,19.2,10,1.0,.55,.24];lamps[1]=[4.25,3.0,19.7,10,.15,.85,1.0];

solids.push([16.0,23.0,-10.7,-4.5],[-24,-17,4.1,10.0],[.9,2.9,10.0,14.1],[-2.9,-.9,-14.3,-9.8]);
const worldVerts=verts;



module.exports={kit,materials,atlas,worldVerts,lamps,solids,blocks,modelCount};
