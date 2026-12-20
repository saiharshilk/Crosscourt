"""Offline rigid fit. Run from Source with NumPy and c3d 0.6.0."""
import io, json, subprocess, zipfile
from pathlib import Path
import c3d
import numpy as np

# Trial and zero-based estimated impact near peak forward speed with square face.
clips={2:('fhb',7,52),3:('bhb',10,48),5:('bhvb',1,24),7:('fhvb',7,39)}
def unit(v):
    return v/np.linalg.norm(v,axis=-1,keepdims=True)

def bake(name,trial,hit,frames):
    file='tp2_'+name
    url='https://tennisdb.cs.pollub.pl/wp-content/uploads/2022/12/'+file+'.zip'
    raw=subprocess.check_output(['curl','-fsSL','--retry','2','--max-filesize','35000000',url])
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        reader=c3d.Reader(io.BytesIO(z.read(f'{file}/s{trial}/{file}_s{trial}.c3d')))
        assert reader.point_rate==100
        labels=[s.strip().split(':')[-1].strip() for s in reader.point_labels]
        cols=[labels.index('RH'+str(i)) for i in range(1,8)]+[labels.index('PELO')]
        points=np.stack([p[cols] for _,p,_ in reader.read_frames()])
    assert np.all(points[:,:,3]>=0)
    pos=points[:,:,[1,2,0]].astype(float)/1000
    markers=pos[:,:7]
    centre=markers.mean(axis=1,keepdims=True)
    # Average the frame shape in local coordinates before fitting all seven
    # markers by least squares. Exclude reflections from the rotations.
    long=unit(markers[:,0]-markers[:,6])
    cross=markers[:,1]+markers[:,2]-markers[:,3]-markers[:,4]
    normal=unit(np.cross(cross,long))
    basis=np.stack([np.cross(long,normal),long,normal],axis=2)
    local=np.median((markers-centre)@basis,axis=0)
    u,_,vt=np.linalg.svd((markers-centre).transpose(0,2,1)@local)
    u[:,:,2]*=np.linalg.det(u@vt)[:,None]
    fit=u@vt
    recon=local@fit.transpose(0,2,1)+centre
    rms=np.sqrt(np.mean(np.sum((markers-recon)**2,axis=2)))
    assert rms<.015
    shaft=fit[:,:,1]
    face=fit[:,:,2]*np.sign(fit[hit,2,2])
    grip=recon[:,6]+.09*shaft-pos[:,7]
    sample=np.column_stack([grip,shaft,face])
    t=np.arange(len(sample))-hit
    phase=np.array([f['t'] for f in frames])*100
    baked=np.column_stack([np.interp(phase,t,c) for c in sample.T])
    # Fade at the actual recording boundaries, never hold a missing frame.
    weight=np.clip(np.minimum(phase-t[0],t[-1]-phase)/15,0,1)
    print(file,trial,'3D RMS mm',round(rms*1000,2),'contact normal',face[hit].round(3))
    return np.column_stack([baked,weight**2*(3-2*weight)]).round(6).tolist()

if __name__=='__main__':
    motions=json.loads(Path('Assets/motions.json').read_text())['motions']
    data={str(k):bake(*args,motions[sorted(motions)[k-1]]['frames']) for k,args in clips.items()}
    Path('Assets/racket.json').write_text(json.dumps(data,separators=(',',':')))
