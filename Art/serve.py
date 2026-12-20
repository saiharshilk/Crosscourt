"""Bake Bath trial 173. Run from Source with NumPy and SciPy."""
import io, json, subprocess, sys, zipfile
from pathlib import Path
import numpy as np
from scipy.io import loadmat

URL='https://researchdata.bath.ac.uk/1454/5/Spatio-Temporal%20Serve%20Data.zip'

def unit(v):
    return v/np.linalg.norm(v,axis=-1,keepdims=True)

def bake(data,frames):
    # The MAT tensor has no text labels. Identify the throat and outer rim
    # by their rigid triangle dimensions and high speed relative to the body.
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        raw=archive.read('Spatio-Temporal Serve Data/4D_173.mat')
    xyz=loadmat(io.BytesIO(raw))['Serves3D'].transpose(2,0,1)/1000
    xyz=xyz[:,:,[1,2,0]]*[-1,1,-1]
    base,left,right=xyz[:,0],xyz[:,1],xyz[:,2]
    rim=(left+right)/2
    for a,b,span in [(left,right,.288),(left,base,.244),(right,base,.244)]:
        dist=np.linalg.norm(a-b,axis=1)
        assert abs(dist.mean()-span)<.012 and dist.std()<.012
    shaft=unit(rim-base)
    face=unit(np.cross(shaft,left-right))
    # Estimate impact near peak forward speed where the face squares up.
    hit=259
    face*=np.sign(face[hit,2])
    assert face[hit,2]>.96 and shaft[hit,1]>.9
    # Use the waist cluster as a translation reference, not a joint centre.
    grip=base-.29*shaft-xyz[:,44:51].mean(axis=1)
    samples=np.column_stack([grip,shaft,face])
    t=frames[0]['t']+np.arange(3*(len(frames)-1)+1)/180
    times=(np.arange(len(samples))-hit)/180
    rows=np.column_stack([np.interp(t,times,v) for v in samples.T])
    # Keep optical data through the downward sweep, then release into the
    # existing Caldas recovery. Do not extend capture past the last sample.
    w=np.clip(np.minimum((t+.83)/.26,(times[-1]-t)/.085),0,1)
    print('Drop at',times[np.argmin(shaft[:,1])],'s, contact face',face[hit])
    return np.column_stack([rows,w*w*(3-2*w)]).round(6).tolist()

if __name__=='__main__':
    data=Path(sys.argv[1]).read_bytes() if len(sys.argv)>1 else subprocess.check_output(['curl','-fsSL','--max-filesize','35000000',URL])
    frames=json.loads(Path('Assets/motions.json').read_text())['motions']['06_serve_flat']['frames']
    Path('Assets/serve.json').write_text(json.dumps(bake(data,frames),separators=(',',':')))
