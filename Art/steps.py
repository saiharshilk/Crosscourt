"""Bake root-relative strides in metres. Run from Source with NumPy."""
from footwork import decode,load,smooth,np,Path,json
def cmu(name):
    url='https://raw.githubusercontent.com/una-dinosauria/cmu-mocap/09a07f54f3bbb58797325f009282d0b2048a2871/data/0'+name[:2]+'/'+name+'.bvh'
    p=decode(url,1/120,0.01)
    length=sum(np.linalg.norm(p['Left'+a][0]-p['Left'+b][0]) for a,b in [('UpLeg','Leg'),('Leg','Foot')])
    return {k:smooth(v)*(.85/length) for k,v in p.items()}

def stride(p,start,end):
    hip=p['Hips']
    axis=hip[end]-hip[start]
    axis[1]=0
    axis/=np.linalg.norm(axis)
    curves=[]
    for side in ('Left','Right'):
        foot=p[side+'Foot']
        knee=p[side+'Leg']
        curves.extend([(foot-hip)@axis,foot[:,1],(knee-hip)@axis,knee[:,1],
                       (p[side+'ToeBase']-foot)[:,1]])
    return np.stack(curves,axis=1)[start:end+1]

def recovery():
    # Between the second and third forehands. Measure both shoes in the
    # direction of recovery, independent of the capture room orientation.
    p=load('adorozco_Derecha')
    hip=smooth(p['Hips'])
    axis=hip[519]-hip[436];axis[1]=0;axis/=np.linalg.norm(axis)
    tracks=[]
    for side in ('Left','Right'):
        foot=smooth(p[side+'Ankle'])
        tracks.extend([(foot-hip)@axis,foot[:,1]-np.percentile(foot[:,1],5)])
    return np.stack(tracks,axis=1)[436:520]

if __name__=='__main__':
    run=stride(cmu('09_01'),47,137)
    # Blend across the loop seam over the double support interval.
    seam=(run[0]+run[-1])/2
    for edge in (run,run[::-1]):
        edge[:8]+=(seam-edge[0])*np.linspace(1,0,8)[:,None]
    stop=stride(cmu('16_08'),80,180)
    Path('Assets/steps.json').write_text(json.dumps([x.round(5).tolist()
        for x in (run,stop,recovery())],separators=(',',':')))
