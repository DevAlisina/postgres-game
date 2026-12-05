// Sector 07 / Building 12 — apartment block. All distances in metres, Y up.
// Declarative geometry and prop placement; independent from the rendering engine.
import {H,stairSpawns,eastSlabs,buildStairGeometry} from './stairs.mjs';
export {H};
export const W=24, D=15.8;
export const modelNames={132:'vinyl_sofa',133:'armchair',134:'coffee_table',135:'crt_television',136:'radio_receiver',137:'refrigerator',138:'cooking_range',139:'kitchen_sink',140:'dining_table',141:'dining_chair',142:'single_bed',143:'wardrobe',144:'nightstand',145:'floor_lamp',146:'bookcase',147:'washing_machine',148:'wall_intercom',149:'bathroom_vanity',150:'toilet'};
export const assetBounds={132:[2.22,.907],133:[.94,.925],134:[1.18,.62],135:[.85,.666],136:[.64,.352],137:[.67,.818],138:[.65,.787],139:[1.16,.728],140:[1.38,.84],141:[.49,.509],142:[1.08,2.095],143:[1.13,.738],144:[.55,.553],145:[.36,.702],146:[.95,.354],147:[.61,.728],148:[.25,.264],149:[.71,.598],150:[.47,.782]};
const assetHeights={"132":1.054,"133":1.147,"134":0.492,"135":0.67,"136":0.824,"137":1.825,"138":0.987,"139":1.265,"140":0.822,"141":1.008,"142":1.085,"143":1.948,"144":0.73,"145":1.38,"146":1.822,"147":0.9,"148":0.44,"149":1.104,"150":1.0};
export function buildLayout(){
 const levels=[],rand=(()=>{let x=70712;return()=>((x=(Math.imul(x,1664525)+1013904223)>>>0)/4294967296)})();
 for(let f=0;f<2;f++){
 const L={floor:f,boxes:[],pipes:[],cables:[],props:[],lights:[],signs:[],stains:[],walls:[],rooms:[],ceiling:[],doors:[],colliders:[]};levels.push(L);
 const b=(m,x,y,z,w,h,d,rot=0,extra={})=>L.boxes.push({m,x,y,z,w,h,d,rot,...extra});
 const pipe=(m,a,c,r=.04)=>L.pipes.push({m,a,c,r});
 const wire=(m,points,r=.016)=>L.cables.push({m,points,r});
 const col=(x,z,w,d,rot=0,y=1.5,h=3,kind='concrete')=>{const c=Math.abs(Math.cos(rot)),s=Math.abs(Math.sin(rot));L.walls.push({x,z,w:w*c+d*s,d:w*s+d*c});L.colliders.push({x,y,z,w,h,d,rot,kind});};
 const prop=(id,x,z,rot=0,y=0,scale=1,solid=true)=>{L.props.push({id,x,y,z,rot,scale});if(solid){const [w,d]=assetBounds[id];col(x,z,w*scale,d*scale,rot,y+assetHeights[id]*scale/2,assetHeights[id]*scale,'wood');}};
 const sign=(text,x,y,z,rot=0,w=.9,h=.22,kind='cream')=>L.signs.push({text,x,y,z,rot,w,h,kind});
 const floor=(m,x,z,w,d)=>b(m,x,-.075,z,w,.15,d,0,{surface:true});
 const roof=(x,z,w,d)=>L.ceiling.push({m:'ceiling',x,y:3.13,z,w,h:.14,d,rot:0});
 const place=(name,x,z,yaw=0)=>L.rooms.push({name,x,z,yaw});
 function wall(axis,a,from,to,gaps=[],mat='plaster',outer=false){
   const t=outer?.25:.17,low=.01,high=3.08;
   function slab(lo,hi,y0,y1,decor=true){
     if(hi-lo<.01||y1-y0<.01)return;
     const n=(lo+hi)/2,len=hi-lo,y=(y0+y1)/2,h=y1-y0;
     if(axis==='x')b(mat,n,y,a,len,h,t);else b(mat,a,y,n,t,h,len);
     if(y0<.2){if(axis==='x')col(n,a,len,t,0,y,h);else col(a,n,t,len,0,y,h);}
     else L.colliders.push({x:axis==='x'?n:a,y,z:axis==='x'?a:n,w:axis==='x'?len:t,h,d:axis==='x'?t:len,rot:0,kind:'concrete'});
     if(decor&&y0<.1&&y1>2.5){
       for(const s of [-1,1]){
         if(axis==='x'){
           b('wainscot',n,.54,a+s*(t/2+.012),len,.99,.023);
           b('trim',n,1.055,a+s*(t/2+.027),len,.052,.039);
           b('skirting',n,.065,a+s*(t/2+.021),len,.11,.04);
         }else{
           b('wainscot',a+s*(t/2+.012),.54,n,.023,.99,len);
           b('trim',a+s*(t/2+.027),1.055,n,.039,.052,len);
           b('skirting',a+s*(t/2+.021),.065,n,.04,.11,len);
         }
       }
     }
   }
   let at=from;
   for(const gap of [...gaps].sort((a,b)=>a.at-b.at)){
     const lo=gap.at-gap.w/2,hi=gap.at+gap.w/2;slab(at,lo,low,high);
     if(gap.type==='window'){
       slab(lo,hi,.01,.95);slab(lo,hi,2.55,high);
       L.colliders.push({x:axis==='x'?gap.at:a,y:1.75,z:axis==='x'?a:gap.at,w:axis==='x'?gap.w:t,h:1.60,d:axis==='x'?t:gap.w,rot:0,kind:'metal'});
       if(axis==='x'){
         b('glass',gap.at,1.75,a,gap.w,1.6,.075);
         b('frame',gap.at,1.75,a,.055,1.62,t+.05);
         b('frame',gap.at,1.75,a,gap.w,.07,t+.05);
         b('frame',gap.at,.95,a,gap.w+.15,.09,t+.12);
         if(gap.board){b('wood',gap.at,1.50,a+.18,gap.w+.18,.16,.08);b('wood',gap.at,2.03,a+.18,gap.w+.18,.16,.08);}
       }else{
         b('glass',a,1.75,gap.at,.075,1.6,gap.w);
         b('frame',a,1.75,gap.at,t+.05,1.62,.055);
         b('frame',a,1.75,gap.at,t+.05,.07,gap.w);
         b('frame',a,.95,gap.at,t+.12,.09,gap.w+.15);
       }
     }else{
       slab(lo,hi,2.18,high,false);
       // Open door frame, with one fixed open leaf that does not block the doorway.
       for(const s of [-1,1]){
         if(axis==='x')b('frame',gap.at+s*gap.w/2,1.09,a,.095,2.18,t+.10);
         else b('frame',a,1.09,gap.at+s*gap.w/2,t+.10,2.18,.095);
       }
       if(axis==='x')b('frame',gap.at,2.18,a,gap.w+.1,.10,t+.10);
       else b('frame',a,2.18,gap.at,t+.10,.10,gap.w+.1);
       if(gap.leaf){
         const side=gap.side||1,hinge=lo+.055,ww=gap.w-.12;
         const closed=axis==='x'?0:-Math.PI/2;
         const opened=closed+(axis==='x'?-side:side)*Math.PI/2;
         L.doors.push({x:axis==='x'?hinge:a,z:axis==='x'?a:hinge,width:ww,closed,opened});
         // The open leaf's true footprint is included in navigation clearance.
         if(axis==='x')L.walls.push({x:hinge,z:a+side*ww/2,w:.12,d:ww});
         else L.walls.push({x:a+side*ww/2,z:hinge,w:ww,d:.12});
       }
     }
     at=hi;
   }
   slab(at,to,low,high);
 }
 const door=(at,w=1.04,side=1,leaf=true)=>({at,w,side,leaf});
 const win=(at,w=2.3,board=false)=>({at,w,type:'window',board});
 function tube(x,z,y=2.77,color='cyan',intensity=11,rot=0){
   b('frame',x,y+.05,z,1.12,.12,.17,rot);
   b(color,x,y-.026,z,.96,.055,.095,rot);
   L.lights.push({x,y:y-.14,z,color,intensity,range:5.7});
   L.stains.push({x,z,y:.007,r:2.0,color,light:true});
 }
 function pendant(x,z,color='warm'){
   pipe('frame',[x,3.04,z],[x,2.61,z],.018);
   b('frame',x,2.61,z,.54,.13,.37);
   b(color,x,2.53,z,.47,.035,.30);
   L.lights.push({x,y:2.39,z,color,intensity:9,range:4.7});
   L.stains.push({x,z,y:.008,r:1.4,color,light:true});
 }
 function stain(x,z,r=.4){L.stains.push({x,z,r,y:.006,color:rand()<.5?'black':'rust',rot:rand()*Math.PI});}
 // Exterior and continuous main corridor.
 floor('tile',.3,0,15.4,2.75);floor('concrete',-9.7,-5.9,4.6,4.0);floor('concrete',-9.7,5.9,4.6,4.0);
 for(const r of eastSlabs(f===1))floor('concrete',(r.x0+r.x1)/2,(r.z0+r.z1)/2,r.x1-r.x0,r.z1-r.z0);
 // Exterior shell: windows to both sides; external doors open only into lobby.
 wall('x',-7.9,-12,12,[win(-9.7,2),win(-5.9,2.1,f===0),win(-1.35,1.8),win(2,2.3),win(6.4,2),win(10,1.4)],'plaster',true);
 wall('x',7.9,-12,12,[win(-9.7,2),win(-5.8,2.15),win(-1.25,1.85,f===1),win(2.1,2.3),win(6.4,2),win(10,1.4)],'plaster',true);
 wall('z',-12,-7.9,7.9,f===0?[door(0,2.1,1,false),win(-4.7,1.8),win(4.7,1.8)]:[win(0,2.7),win(-4.7,1.8),win(4.7,1.8)],'concrete',true);
 wall('z',12,-7.9,7.9,[win(-4.7,1.8),win(4.7,1.8)],'concrete',true);
 if(f===0){
   b('frame',-11.91,1.10,0,.10,2.2,2.1);
   col(-11.91,0,.12,2.1,0,1.1,2.2,'metal');
 }
 // Lobby, reception / service rooms.
 wall('z',-7.4,-7.9,-1.38,[],'plaster');
 wall('z',-7.4,1.38,7.9,[],'plaster');
 wall('x',-3.9,-12,-7.4,[door(-9.8,1.07,-1)],'plaster');
 wall('x',3.9,-12,-7.4,[door(-9.8,1.07,1)],'plaster');
 floor('tile',-9.7,0,4.6,7.8);
 place(f===0?'Lobby / reception':'Upper residents’ lobby',-10.35,.1,-Math.PI/2);
 place(f===0?'Electrical service':'Laundry',-9.7,-5.2,Math.PI);
 place(f===0?'Maintenance store':'Residents’ lounge',-9.6,4.7,0);
 tube(-10.1,0,2.8,'amber',15);
 tube(-9.7,-5.8,2.78,f===0?'red':'warm',12);
 pendant(-9.6,5.7,'warm');
 sign(f===0?'BLOCK 12 / SECTOR 07':'LEVEL 02 / RESIDENTIAL',-11.84,2.43,0,Math.PI/2,2.75,.34);
 sign(f===0?'ELECTRICAL / 07':'LAUNDRY',-9.8,2.48,-3.80,0,1.8,.24,'amber');
 sign(f===0?'MAINTENANCE':'COMMON ROOM',-9.8,2.48,3.80,Math.PI,1.8,.24);
 prop(132,-11.15,2.1,Math.PI/2,0,.85);prop(134,-9.95,2.1,Math.PI/2,0,.75);
 prop(146,-10.9,-2.95,0,0,.85);
 if(f===0){
   for(let i=0;i<3;i++){
     b('dark',-11.7,1.49,-6.65+i*.88,.39,1.72,.76);b('door',-11.47,1.49,-6.65+i*.88,.09,1.61,.67);
     b('amber',-11.41,2.02,-6.65+i*.88,.02,.08,.17);
     for(let j=0;j<5;j++)b('black',-11.405,1.05+j*.09,-6.65+i*.88,.013,.022,.44);
     pipe('steel',[-11.68,2.36,-6.65+i*.88],[-11.68,2.98,-6.65+i*.88],.043);
     sign('P-'+(i+1),-11.405,1.76,-6.65+i*.88,Math.PI/2,.40,.15,'cream');
   }
   wire('rubber',[[-11.5,2.96,-7.0],[-10.5,2.64,-6.6],[-9.1,2.85,-5.8],[-7.6,2.95,-4.3]],.03);
   b('hazard',-11.34,.08,-5.61,.12,.04,2.35);
   for(let i=0;i<3;i++){b('crate',-10.96, .30+Math.floor(i/2)*.6,6.7-(i%2)*.66,.64,.59,.62);col(-10.96,6.7-(i%2)*.66,.64,.62);}
   b('worktop',-8.06,.92,6.35,.62,.10,1.90);b('dark',-8.06,.45,6.35,.58,.84,1.82);col(-8.06,6.35,.62,1.90);
 }else{
   prop(147,-11.46,-6.8,Math.PI/2);prop(147,-11.46,-5.7,Math.PI/2);prop(139,-8.08,-6.9,Math.PI/2);
   prop(132,-10.98,6.65,Math.PI);prop(134,-10.5,5.56,0);prop(135,-8.17,6.9,-Math.PI/2,.63,.8,false);
   prop(144,-8.17,6.9,-Math.PI/2);prop(145,-11.2,4.65);
 }
 // Four apartments per floor. Mirror across corridor, keep consistent door width.
 for(const s of [-1,1])for(let k=0;k<2;k++){
   const x0=k===0?-7.4:.03,x1=k===0?.03:8.0,u=x1-x0, v=6.52, z0=s*1.38, Z=t=>z0+s*t, X=t=>x0+t;
   const id=f*4+(s===-1?1:3)+k+100, at=(name,p,q,yaw)=>place(id+' / '+name,X(p),Z(q),yaw);
   const put=(id,x,z,angle=0,y=0,scale=1,solid=true)=>{
     const yaw=Math.atan2(Math.sin(angle),s*Math.cos(angle));
     prop(id,X(x),Z(z),yaw,y,scale,solid);
   };
   // Foreground living / kitchen; rear bedroom / bath. A narrow, open cross-passage.
   floor('wood',X(2.12),Z(1.76),4.24,3.52);
   floor('wood',X(2.12),Z(5.01),4.24,3.02);
   floor('tile',X((4.24+u)/2),Z(1.76),u-4.24,3.52);
   floor('smalltile',X((4.24+u)/2),Z(5.01),u-4.24,3.02);
   wall('x',z0,x0,x1,[door(X(2.75),1.15,s)],'plaster');
   wall('x',Z(3.52),x0,x1,[door(X(2.95),1.16,s),door(X(5.48),1.16,s)],'plaster');
   wall('z',X(4.24),Math.min(z0,Z(6.52)),Math.max(z0,Z(6.52)),[door(Z(1.65),1.40,k===0?1:-1,false)],'plaster');
   if(k===0)wall('z',x1,Math.min(z0,Z(6.52)),Math.max(z0,Z(6.52)),[],'plaster');
   else wall('z',x1,Math.min(z0,Z(6.52)),Math.max(z0,Z(6.52)),[],'plaster');
   // Furniture pulled back from the central walking lanes.
   put(132,.61,1.83,Math.PI/2,0,.85);put(134,1.79,1.87,Math.PI/2,0,.72);
   put(144,3.72,2.80,-Math.PI/2,0,.84);put(135,3.72,2.80,-Math.PI/2,.61,.70,false);
   if(id%2===0)put(136,1.85,6.04,Math.PI,.62,.60,false);
   put(145,.55,.58,0,0,.82,false);put(148,3.62,.13,0,1.12,1,false);
   put(142,1.0,5.30,Math.PI,0,.95);put(144,1.85,6.04,Math.PI,0,.85);
   put(143,3.35,6.11,Math.PI,0,.80);
   if((id+f)%2===0)put(146,.32,4.10,Math.PI/2,0,.72);
   put(137,u-.40,.52,-Math.PI/2,0,.95);
   put(139,u-.36,1.59,-Math.PI/2,0,.88);
   put(138,u-.36,2.56,-Math.PI/2,0,.84);
   put(140,5.12,.48,0,0,.67);put(141,5.88,.45,Math.PI/2,0,.8);
   put(149,u-.39,4.35,-Math.PI/2,0,.86);put(150,u-.74,5.89,Math.PI,0,.91);
   if((id+f)%3===0)put(147,4.72,6.1,Math.PI,0,.85);
   // Insets, textiles, electrical details, air vents and signage.
   b('rug',X(1.7),.013,Z(1.9),2.4,.025,1.75,0,{surface:true});
   b('tilewall',X(u-.14),1.35,Z(1.69),.035,.57,2.42);
   for(let i=0;i<3;i++){b('wood',X(u-.22),2.30,Z(.65+i*.75),.35,.60,.67);b('brass',X(u-.40),2.15,Z(.65+i*.75),.025,.03,.25);}
   b('glass',X(u-.145),1.53,Z(4.35),.045,.65,.70);
   b('frame',X(u-.19),1.88,Z(4.35),.065,.035,.78);
   sign(String(id),X(2.75),2.47,z0-s*.113,s===1?Math.PI:0,.63,.24,'amber');
   at('Living',2.8,1.05,Math.PI/2);
   at('Bedroom',2.9,4.85,Math.PI/2);
   at('Kitchen',5.4,2.22,-Math.PI/2);
   at('Bathroom',5.85,4.90,-Math.PI/2);
   pendant(X(2.4),Z(1.76),id%3===1?'cyan':'warm');
   pendant(X(2.4),Z(5.0),'warm');
   tube(X(5.95),Z(1.77),2.79,'warm',9,Math.PI/2);
   tube(X(5.9),Z(4.88),2.72,'cyan',8,Math.PI/2);
   stain(X(3),Z(.8),.54);
   // Pipes run visibly along the kitchen and into a ceiling junction.
   pipe('steel',[X(u-.18),2.96,Z(.32)],[X(u-.18),2.96,Z(6.15)],.038);
   pipe('brass',[X(u-.19),2.80,Z(.32)],[X(u-.19),2.80,Z(6.15)],.024);
   pipe('steel',[X(u-.15),.10,Z(4.8)],[X(u-.15),2.96,Z(4.8)],.045);
   b('dark',X(3.85),2.79,Z(.15),.24,.25,.12);
   wire('rubber',[[X(3.85),2.85,Z(.18)],[X(3.45),2.7,Z(.4)],[X(2.45),2.92,Z(1.76)]],.012);
   for(let j=0;j<4;j++)stain(X(.25+rand()* (u-.6)),Z(.22+rand()*6),.12+rand()*.30);
 }
 // East stairwell, refuge and utility corner. Real stair geometry plus walkable stair path.
 wall('x',-3.4,8.0,12,[door(9.55,1.25,-1)],'concrete');
 wall('x',3.4,8.0,12,[door(9.55,1.25,1)],'concrete');
 place('Stair hall',stairSpawns.hall.x,stairSpawns.hall.z,stairSpawns.hall.yaw);
 const stairPoint=f===0?stairSpawns.bottom:stairSpawns.top;
 place(f===0?'Stair foot / up':'Stair top / down',stairPoint.x,stairPoint.z,stairPoint.yaw);
 place('Utility alcove',9.55,-5.2,Math.PI);
 place('Refuge bay',9.5,5.25,0);
 tube(8.65,0,2.80,'red',12,Math.PI/2);
 // The lamp is over the corridor, not suspended across the walking flight.
 b('frame',11.77,2.40,-1.4,.12,.28,.45);
 b(f===0?'amber':'cyan',11.69,2.40,-1.4,.035,.16,.34);
 L.lights.push({x:11.50,y:2.40,z:-1.4,color:f===0?'amber':'cyan',intensity:9,range:5.1});
 tube(9.8,-5.8,2.78,'cyan',11,Math.PI/2);tube(9.8,5.8,2.78,'amber',12,Math.PI/2);
 b('concrete',8.04,2.95,0,.24,.26,2.75);
 sign('STAIRS / '+(f+1),7.91,2.95,0,-Math.PI/2,1.30,.21,'amber');
 sign(f===0?'UP / 02':'DOWN / 01',10.55,2.45,3.30,Math.PI,1.30,.24,'amber');
 prop(147,11.43,-6.8,-Math.PI/2);prop(139,11.43,-5.68,-Math.PI/2);
 prop(133,11.0,6.65,Math.PI);prop(144,11.15,5.35,-Math.PI/2);
 // Service lift (closed, decorative) and emergency pipework.
 b('frame',11.82,1.35,5.0,.13,2.55,1.55);
 for(const z of [4.64,5.36])b('door',11.71,1.30,z,.09,2.32,.71);
 b('amber',11.65,2.6,5.0,.045,.09,.25);sign('LIFT OFFLINE',11.65,2.81,5,-Math.PI/2,1.35,.22,'red');
 // Corridor architecture: aged wall/ceiling rails, exposed conductors, doors, evacuation signs.
 for(const s of [-1,1]){
   const z=s*1.15;
   pipe('steel',[-7.4,2.95,z],[8,2.95,z],.066);
   pipe('rubber',[-7.4,2.77,z],[8,2.77,z],.035);
   pipe('brass',[-7.4,2.89,z-s*.14],[8,2.89,z-s*.14],.026);
   for(let x=-7;x<8;x+=1.25)b('frame',x,2.93,z,.055,.16,.21);
   for(let x of [-5.8,-.25,5.95]){
     b('dark',x,2.48,s*1.27,.36,.28,.12);
     b('amber',x+.09,2.48,s*1.19,.052,.04,.024);
     pipe('steel',[x,2.60,s*1.22],[x,2.94,s*1.22],.028);
     wire('rubber',[[x-.5,2.9,z],[x-.24,2.55,z-s*.25],[x+.4,2.69,z-s*.12],[x+.9,2.92,z]],.025);
   }
 }
 for(let x=-6.9;x<8;x+=3.55){b('concrete',x,2.99,0,.28,.18,2.74);b('dark',x,2.88,0,.26,.035,2.63);}
 for(let x=-6.4;x<=7;x+=3.3)tube(x,0,2.78,x>3?'red':x<-3?'amber':'cyan',x>3?10:14);
 sign('← LOBBY     /     STAIRS →',-.1,2.5,1.28,Math.PI,2.3,.25);
 sign('RESIDENTIAL  '+(f+1)+'F',.2,2.45,-1.28,0,2.05,.25);
 place('Central corridor',-1.9,.0,-Math.PI/2);
 b('hazard',7.45,.018,0,.25,.026,2.55,0,{surface:true});
 b('hazard',-7.35,.019,0,.25,.026,2.55,0,{surface:true});
 for(let i=0;i<15;i++){let x=-6.7+rand()*13.3,z=(rand()>.5?1:-1)*(.96+rand()*.17);stain(x,z,.22+rand()*.28);if(i%3===0)b('rubble',x,.045,z,.09+rand()*.10,.06,.09,rand()*Math.PI);}
 // Damaged surfaces: dark damp patches on floor, small fallen cable, boarded windows.
 wire('rubber',[[-6.1,.035,1.04],[-5.8,.041,.85],[-5.45,.034,1.08],[-5.0,.033,1.13]],.02);
 for(let i=0;i<8;i++)stain(-11.6+rand()*4, -3.6+rand()*7,.18+rand()*.5);
 // Inter-story ceiling follows the same cutout as the 2F slab.
 // The top story is fully covered in walk mode.
 roof(-2,0,20,15.8);
 for(const r of eastSlabs(f===0))roof((r.x0+r.x1)/2,(r.z0+r.z1)/2,r.x1-r.x0,r.z1-r.z0);
 if(f===0)L.stair=buildStairGeometry();

 }
 return levels;
}
