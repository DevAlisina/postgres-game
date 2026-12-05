#!/usr/bin/env python3
"""Bake a static direct/ambient visibility field for Dust Basin.

Orthographic CPU rasterization of the actual opaque triangles, including
window openings, and translucent canopy proxies. Soft solar disc and sky
visibility are sampled offline. RGBA = sunlight, ambient visibility, height, signed warm/cool spill.
The 4x2 atlas has 512px tiles with a two-pixel guard on every side.
"""
import argparse
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

SIZE = 512
GUARD = 2
HALF = 120.0
DEPTH_HALF = 190.0
DEPTH_SIZE = 1024
LAYERS = 8
BASE = .25
STEP = 2.5
SUN = np.array([-.73, .375, .57])

def smooth(a, b, x):
    t = np.clip((x-a)/(b-a), 0, 1)
    return t*t*(3-2*t)

def terrain(x,z):
    long = 2.9+1.25*np.sin(x*.027+z*.009)+1.35*np.cos(z*.039-x*.012)
    hills = 2.5*np.exp(-((x+68)**2+(z+76)**2)/1150)+3.7*np.exp(-((x-64)**2+(z-82)**2)/1700)
    detail = .32*np.sin(x*.105+z*.071)+.21*np.cos(z*.14-x*.045)
    grade = 2.5+.15*np.sin((x-50)*.045)*smooth(40,60,np.abs(x-50))
    h = grade+(long+hills+detail-grade)*smooth(4.8,23,np.abs(z-12))
    r = np.sqrt(((x-50)/33)**2+((z-12)/26)**2)
    return -1.3+2*r*r+(h-(-1.3+2*r*r))*smooth(.66,1.21,r)

def raster(triangles, direction):
    # Sheared x/z coordinates: all points on a sun ray share a pixel.
    shear = direction[[0,2]] / direction[1]
    projected = (triangles[:,:,[0,2]]-triangles[:,:,1:2]*shear+DEPTH_HALF)*(DEPTH_SIZE/(2*DEPTH_HALF))-.5
    depth = np.full((DEPTH_SIZE,DEPTH_SIZE), -100., np.float32)
    for uv, ys in zip(projected, triangles[:,:,1]):
        lo = np.maximum(np.ceil(uv.min(axis=0)).astype(int),0)
        hi = np.minimum(np.floor(uv.max(axis=0)).astype(int),DEPTH_SIZE-1)
        if np.any(hi<lo):
            continue
        a,b,c = uv
        d1,d2 = b-a,c-a
        det = d1[0]*d2[1]-d1[1]*d2[0]
        if abs(det)<1e-7:
            continue
        xx,zz = np.meshgrid(np.arange(lo[0],hi[0]+1)-a[0],np.arange(lo[1],hi[1]+1)-a[1])
        u = (xx*d2[1]-zz*d2[0])/det
        v = (d1[0]*zz-d1[1]*xx)/det
        mask = (u>=-1e-5)&(v>=-1e-5)&(u+v<=1.00001)
        new = ys[0]+u*(ys[1]-ys[0])+v*(ys[2]-ys[0])
        dst=depth[lo[1]:hi[1]+1,lo[0]:hi[0]+1]
        np.maximum(dst,np.where(mask,new,-100.),out=dst)
    return depth

def canopy_mesh(canopies):
    # Rounded octahedral silhouettes; their shadows remain transmissive.
    unit = np.array([[1,0,0],[-1,0,0],[0,0,1],[0,0,-1],[0,1,0],[0,-1,0]],dtype=np.float32)
    faces = np.array([[4,0,2],[4,2,1],[4,1,3],[4,3,0],[5,2,0],[5,1,2],[5,3,1],[5,0,3]])
    v=canopies[:,None,:3]+unit[None,:,:]*canopies[:,None,3:]
    return v[:,faces].reshape(-1,3,3)

def bake(folder, output):
    opaque=np.fromfile(folder/'opaque.bin',dtype='<f4').reshape(-1,3,3)
    foliage=canopy_mesh(np.fromfile(folder/'canopies.bin',dtype='<f4').reshape(-1,6))
    axis=(np.arange(SIZE)+.5)*(2*HALF/SIZE)-HALF
    xx,zz=np.meshgrid(axis,axis)
    ground=terrain(xx,zz)
    yy=ground[None,:,:]+BASE+STEP*np.arange(LAYERS)[:,None,None]
    direct=np.zeros_like(yy)
    ambient=np.zeros_like(yy)
    # Sample a broad solar disc for soft penumbrae, plus four sky directions.
    solar=[SUN, SUN+[-.065,.02,-.07], SUN+[.065,-.02,.07]]
    sky=[np.array([1.,1.2,0.]),np.array([-1.,1.2,0.]),np.array([0.,1.2,1.]),np.array([0.,1.2,-1.])]
    for direction, accumulator in [(d,direct) for d in solar]+[(d,ambient) for d in sky]:
        print("Baking direction",direction,flush=True)
        depth=raster(opaque,direction)
        leaf=raster(foliage,direction)
        shear=direction[[0,2]]/direction[1]
        px=(xx[None,:,:]-yy*shear[0]+DEPTH_HALF)*(DEPTH_SIZE/(2*DEPTH_HALF))-.5
        pz=(zz[None,:,:]-yy*shear[1]+DEPTH_HALF)*(DEPTH_SIZE/(2*DEPTH_HALF))-.5
        # A texel-sized receiver bias avoids surface self-shadow; comparisons
        # precede filtering, so depth discontinuities never become false walls.
        coords=[pz,px]
        solid=map_coordinates(depth,coords,order=0,mode='constant',cval=-100)>yy+.33
        trees=map_coordinates(leaf,coords,order=0,mode='constant',cval=-100)>yy+.45
        accumulator += (~solid)*(1.-.52*trees)
    direct=gaussian_filter(direct/len(solar),sigma=(0,1.0,1.0),mode='nearest')
    ambient=gaussian_filter(ambient/len(sky),sigma=(0,1.5,1.5),mode='nearest')
    tile=SIZE+2*GUARD
    # Bake subtle fixed street light pools (same positions as DustAtmosphere).
    # Signed alpha encodes warm/cool illumination, independent of RGB visibility.
    spill=np.zeros_like(yy)
    for x in [-112,-94,-72,-52,-32,-12,96,114]:
        z=5.2
        y=terrain(x,z)+5.2
        distance=np.sqrt((xx[None,:,:]-x)**2+(zz[None,:,:]-z)**2+(yy-y)**2)
        intensity=np.clip(1-distance/12,0,1)**2
        spill += intensity*(-1 if x%3==0 else 1)
    spill *= .5+.5*ambient
    atlas=np.zeros((tile*2,tile*4,4),np.uint8)
    for i in range(LAYERS):
        data=np.stack([direct[i],ambient[i],np.clip((ground+4)/16,0,1),.5+.35*np.clip(spill[i],-1,1)],axis=-1)
        data=np.rint(np.clip(data,0,1)*255).astype(np.uint8)
        data=np.pad(data,((GUARD,GUARD),(GUARD,GUARD),(0,0)),mode='edge')
        x,y=i%4*tile,i//4*tile
        atlas[y:y+tile,x:x+tile]=data
    output.parent.mkdir(parents=True,exist_ok=True)
    Image.fromarray(atlas).save(output,optimize=True)
    print(f"Baked {len(opaque):,} opaque triangles, {len(foliage)//8} foliage proxies; {output.stat().st_size:,} bytes")
    print(f"Direct range {direct.min():.3f}–{direct.max():.3f}, ambient {ambient.min():.3f}–{ambient.max():.3f}")

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('geometry',type=Path)
    parser.add_argument('output',type=Path)
    args=parser.parse_args()
    bake(args.geometry,args.output)
