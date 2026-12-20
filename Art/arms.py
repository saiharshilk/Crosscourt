"""Bake Caldas arm directions and a wrist-mounted virtual racket. Run from Source."""
from footwork import load, smooth
from pathlib import Path
import numpy as np
import json

# Representative wrist-speed peaks, at 100 Hz. Reject truncated or off-plane takes.
takes={
    2:('adorozco_Derecha',[402,944,1536,1790,1985,2716]),
    3:('adorozco_Reves_14seg',[415,578,899,1141]),
    4:('astrejos_Reves',[361,566,771,953,1314,1913,2223]),
    6:('adorozco_Servicio',[236,811,1308,2108,2499])
}
def unit(a):
    return a/np.maximum(np.linalg.norm(a,axis=-1,keepdims=True),1e-6)

def frame(left,right):
    x=right-left
    x[...,1]=0
    x=unit(x)
    y=np.broadcast_to([0.,1.,0.],x.shape)
    return np.stack([x,y,np.cross(x,y)],axis=-2)

def act(m,v):
    return np.einsum('...ij,...j->...i',m,v)

def bake(track,frames):
    name,peaks=takes[track]
    p,r=load(name,True)
    basis=frame(smooth(p['LeftShoulder']),smooth(p['RightShoulder']))
    # Continuous rotation relative to the shoulder line removes court heading.
    wrist=basis@r['RightWrist']
    dirs=[]
    for arm in ['Right','Left']:
        for a,b in [('Shoulder','Elbow'),('Elbow','Wrist')]:
            dirs.append(unit(act(basis,smooth(p[arm+b]-p[arm+a]))))
    def joint(key):
        v=np.array([f['joints'][key] for f in frames])
        return v[:,[0,2,1]]*[1,1,-1]
    body=frame(joint('LShoulder'),joint('RShoulder')).transpose(0,2,1)
    t=np.array([f['t'] for f in frames])
    impact=np.argmin(abs(t))
    shaft=unit(joint('racketTip')-joint('RHand'))[impact]
    face=unit(np.cross(shaft,np.cross([0,0,-1],shaft)))
    # Estimate serve contact at full extension close to peak hand speed.
    if track==6:
        peaks=[i-20+np.argmax(p['RightWrist'][i-20:i+6,1]) for i in peaks]
    elif track in (2,3):
        # Hand speed peaks before the racket reaches the contact plane.
        peaks=[i+4 for i in peaks]
    moments=np.arange(-115,86)
    def consensus(series):
        avg=smooth(np.median(series,axis=0))
        sampled=np.stack([np.interp(t*100,moments,c) for c in avg.T],axis=1)
        return unit(act(body,sampled))
    result=[consensus([d[i+moments] for i in peaks]) for d in dirs]
    if track==4:
        # Preserve the twist/shaft relationship across all separated-hand
        # takes. Fit a single proper relative rotation rather than averaging
        # the shaft and face independently.
        rotations=np.mean([wrist[i+moments]@wrist[i].T for i in peaks],axis=0)
        filtered=smooth(rotations.reshape(len(moments),9))
        path=np.stack([np.interp(t*100,moments,c) for c in filtered.T],axis=1)
        u,_,vt=np.linalg.svd(path.reshape(-1,3,3))
        u[:,:,2]*=np.linalg.det(u@vt)[:,None]
        twist=body@(u@vt)@body[impact].T
        twist=twist@twist[impact].T
        result.extend([act(twist,shaft),act(twist,face)])
        return np.column_stack(result).round(5).tolist()
    for axis in (shaft,face):
        result.append(consensus([act(wrist[i+moments],wrist[i].T@body[impact].T@axis) for i in peaks]))
    print(name,peaks,'shaft at -0.2, 0, 0.2 and 0.4 s',result[4][impact+np.array([-12,0,12,24])].round(2))
    return np.column_stack(result).round(5).tolist()

if __name__=='__main__':
    motions=json.loads(Path('Assets/motions.json').read_text())['motions']
    data={str(k):bake(k,motions[sorted(motions)[k-1]]['frames']) for k in takes}
    Path('Assets/arms.json').write_text(json.dumps(data,separators=(',',':')))
