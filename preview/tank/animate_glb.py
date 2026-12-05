"""Add independent, purely visual glTF clips to an exported vehicle hierarchy."""
import json, math, struct
from pathlib import Path

NAMES = ["Drive preview", "Turret sweep", "Tube tilt", "Drive + turret"]
def add_clips(path, wheels, plate_records):
    data=Path(path).read_bytes()
    length=struct.unpack_from("<I",data,12)[0]
    doc=json.loads(data[20:20+length])
    payload=bytearray(data[28+length:])
    nodes={n["name"]:i for i,n in enumerate(doc["nodes"])}
    for name in ["VehicleRoot","Chassis","TurretYaw","TubeElevation",*wheels,*[p[0] for p in plate_records]]:
        assert name in nodes, f"Missing pivot: {name}"
    def acc(values,kind):
        while len(payload)%4:payload.append(0)
        offset=len(payload)
        seq=[v for item in values for v in (item if isinstance(item,(list,tuple)) else [item])]
        payload.extend(struct.pack("<"+"f"*len(seq),*seq))
        views=doc["bufferViews"];views.append({"buffer":0,"byteOffset":offset,"byteLength":len(seq)*4})
        a={"bufferView":len(views)-1,"componentType":5126,"count":len(values),"type":kind}
        if kind=="SCALAR":a["min"]=[min(values)];a["max"]=[max(values)]
        doc["accessors"].append(a)
        return len(doc["accessors"])-1
    def quaternion(axis, angle):
        s=math.sin(angle/2);return [axis[0]*s,axis[1]*s,axis[2]*s,math.cos(angle/2)]
    def normalize_sign(values):
        result=[]
        for q in values:
            if result and sum(a*b for a,b in zip(result[-1],q))<0:q=[-i for i in q]
            result.append(q)
        return result
    def track_data(name,channel,times,values):
        i=nodes[name];kind="VEC4" if channel=="rotation" else "VEC3"
        if channel=="rotation":values=normalize_sign(values)
        return ({"input":times,"output":acc(values,kind),"interpolation":"LINEAR"},{"target":{"node":i,"path":channel}})
    def clip(name,tracks):
        samplers=[];channels=[]
        for sampler,channel in tracks:
            channel["sampler"]=len(samplers);samplers.append(sampler);channels.append(channel)
        return {"name":name,"samplers":samplers,"channels":channels}
    # Sampled loops start and end at their original transforms. Values are
    # intentionally stylized preview motion, not physical simulation.
    times=[i/12 for i in range(49)];t=acc(times,"SCALAR")
    progress=[(1-math.cos(2*math.pi*i/48))/2 for i in range(49)]
    root=doc["nodes"][nodes["VehicleRoot"]].get("translation",[0,0,0])
    drive=[track_data("VehicleRoot","translation",t,[[root[0],root[1],root[2]-1.35*p] for p in progress])]
    for name in wheels:
        drive.append(track_data(name,"rotation",t,[quaternion((1,0,0),-2.4*p) for p in progress]))
    # Decorative track links follow a closed visual motion path. The belt
    # geometry remains static; these are viewable glTF mesh animations only.
    for name,x,index,lip,loop in plate_records:
        loc=[];qs=[];n=len(loop)
        for p in progress:
            k=(index-8*p)%n;j=int(k)%n;f=k-math.floor(k)
            y,z,a=loop[j];y2,z2,a2=loop[(j+1)%n]
            diff=(a2-a+math.pi)%(2*math.pi)-math.pi
            y+=f*(y2-y);z+=f*(z2-z);a+=f*diff
            if lip:y-=.01*math.sin(a);z-=.036*math.cos(a)
            loc.append([x,z,-y]);qs.append(quaternion((1,0,0),a))
        # Exact exported rest pose at both ends avoids frame-zero discontinuity.
        mesh=doc["nodes"][nodes[name]]
        loc[0]=loc[-1]=mesh.get("translation",[0,0,0])
        qs[0]=qs[-1]=mesh.get("rotation",[0,0,0,1])
        drive.append(track_data(name,"translation",t,loc))
        drive.append(track_data(name,"rotation",t,qs))
    yaw=track_data("TurretYaw","rotation",t,[quaternion((0,1,0),math.sin(2*math.pi*i/48)*math.pi/3) for i in range(49)])
    tilt=track_data("TubeElevation","rotation",t,[quaternion((1,0,0),math.sin(2*math.pi*i/48)*.18) for i in range(49)])
    # Copy only sampler/channel objects; buffers are shared between clips.
    def copied(tracks):return [(dict(s),{"target":dict(c["target"])}) for s,c in tracks]
    doc["animations"]=[clip(NAMES[0],copied(drive)),clip(NAMES[1],copied([yaw])),clip(NAMES[2],copied([tilt])),clip(NAMES[3],copied(drive+[yaw,tilt]))]
    doc["extras"]={"visual_only":True,"vehicle_pivots":{"root":"VehicleRoot","chassis":"Chassis","turret":"TurretYaw","tube":"TubeElevation"}}
    while len(payload)%4:payload.append(0)
    doc["buffers"][0]["byteLength"]=len(payload)
    js=json.dumps(doc,separators=(",",":")).encode();js+=b" "*(-len(js)%4)
    Path(path).write_bytes(struct.pack("<4sII",b"glTF",2,28+len(js)+len(payload))+struct.pack("<I4s",len(js),b"JSON")+js+struct.pack("<I4s",len(payload),b"BIN\0")+payload)
    return NAMES
