import {buildLayout} from './layout.mjs';
const levels=buildLayout(),step=.11, r=.16;
for(const L of levels){
 const nx=218,nz=144,grid=new Uint8Array(nx*nz),idx=(x,z)=>z*nx+x;
 const coord=(i,j)=>[-12+(i+.5)*step,-7.9+(j+.5)*step];
 for(let z=0;z<nz;z++)for(let x=0;x<nx;x++){
   let [X,Z]=coord(x,z);
   if(X<-11.76||X>11.76||Z<-7.66||Z>7.66||L.walls.some(w=>Math.abs(X-w.x)<w.w/2+r&&Math.abs(Z-w.z)<w.d/2+r))grid[idx(x,z)]=1;
   if(L.floor===1&&X>8.7-r&&X<11.3+r&&Z>-1.25-r&&Z<2.6+r)grid[idx(x,z)]=1;
 }
 const pt=(x,z)=>[Math.floor((x+12)/step),Math.floor((z+7.9)/step)];
 const start=pt(-10.35,.1),queue=[start];grid[idx(...start)]=2;
 for(let i=0;i<queue.length;i++){
   const [x,z]=queue[i];for(const [a,b] of [[x-1,z],[x+1,z],[x,z-1],[x,z+1]])if(a>=0&&a<nx&&b>=0&&b<nz&&grid[idx(a,b)]===0){grid[idx(a,b)]=2;queue.push([a,b]);}
 }
 console.log('Level',L.floor+1,L.boxes.length,'boxes',L.props.length,'props',L.rooms.length,'rooms');
 for(const p of L.rooms){
   const v=grid[idx(...pt(p.x,p.z))];if(v!==2)console.log('FAIL',p.name,p.x,p.z,v);
 }
}
