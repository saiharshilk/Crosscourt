"""Extract leg curves and fit torso movement from the Caldas tennis BVH captures. Run from Source."""
import json, subprocess
from pathlib import Path
import numpy as np

REV='9af88bb4df4e78b22127719744fdca993ced2733'
def load(name, rotations=False):
    url=f'https://raw.githubusercontent.com/jdpulgarin/Tennis-MoCap/{REV}/data/{name}.bvh'
    return decode(url,0.01,0.01,rotations)

def decode(url,interval,scale,rotations=False):
    raw=subprocess.check_output(['curl','-fsSL','--retry','2',url]).decode()
    hierarchy,frames=raw.split('MOTION')
    header,values=frames.split('Frame Time:')
    step,values=values.strip().split('\n',1)
    assert abs(float(step)-interval)<0.00001
    rows=np.fromstring(values,sep=' ').reshape(int(header.split(':')[1]),-1)
    loc,rot={},{}
    stack=[]
    index=3
    for line in hierarchy.splitlines():
        words=line.split()
        if not words:continue
        if words[0] in ('ROOT','JOINT','End'):joint=words[1]
        if words[0]=='{':stack.append(joint)
        if words[0]=='}':stack.pop()
        if words[0]=='OFFSET':offset=np.array(words[1:],float)
        if words[0]!='CHANNELS':continue
        axes=[{'Zrotation':(0,1),'Xrotation':(1,2),'Yrotation':(2,0)}[a] for a in words[-3:]]
        parent=stack[-2] if len(stack)>1 else None
        loc[joint]=rows[:,:3] if parent is None else loc[parent]+rot[parent]@offset
        mat=np.eye(3)
        for a,b in axes:
            theta=np.radians(rows[:,index]);index+=1
            r=np.tile(np.eye(3),(len(rows),1,1))
            r[:,a,a]=r[:,b,b]=np.cos(theta)
            r[:,a,b]=-np.sin(theta);r[:,b,a]=np.sin(theta)
            mat=mat@r
        rot[joint]=mat if parent is None else rot[parent]@mat
    assert index==rows.shape[1]
    positions={k:v*scale for k,v in loc.items()}
    return (positions,rot) if rotations else positions

def smooth(x):
    return np.stack([np.convolve(np.pad(v,4,mode='edge'),np.array([1,2,3,4,5,4,3,2,1])/25,'valid') for v in x.T],axis=1)

def strokes(name):
    pose=load(name)
    hands=smooth(pose['RightWrist'])
    speed=np.linalg.norm(np.gradient(hands,axis=0),axis=1)*100
    peaks=[]
    for i in np.argsort(-speed):
        if 90<i<len(speed)-90 and all(abs(i-j)>135 for j in peaks) and speed[i]>3:
            peaks.append(int(i))
    # Peak wrist velocity approximates contact. Align repetitions before
    # taking the median to suppress marker glitches and individual outliers.
    left,right=[smooth(pose[side+'Ankle']) for side in ('Left','Right')]
    hip=smooth(pose['Hips'])
    lateral=(pose['RightHip']-pose['LeftHip']).mean(axis=0)
    lateral[1]=0
    lateral/=np.linalg.norm(lateral)
    support=(left+right)*.5
    curves=[hip[:,1],(hip-support)@lateral]
    for leg,ankle in [('Left',left),('Right',right)]:
        thigh=pose[leg+'Hip']-pose[leg+'Knee']
        shin=pose[leg+'Ankle']-pose[leg+'Knee']
        bend=-np.sum(thigh*shin,axis=1)/(np.linalg.norm(thigh,axis=1)*np.linalg.norm(shin,axis=1))
        curves.extend([ankle[:,1]-np.percentile(ankle[:,1],4),np.arccos(bend.clip(-1,1))])
    keys=np.stack(curves,axis=1)
    median=smooth(np.median([keys[i-80:i+81] for i in peaks],axis=0))
    print(name,len(peaks),'strokes',median.min(0).round(3),median.max(0).round(3))
    # Learn trunk sway and forward hinge relative to the rotating shoulders.
    # Fit a smooth phase function across swings, downweighting outlying takes.
    side=pose['RightShoulder']-pose['LeftShoulder']
    side[:,1]=0
    side/=np.linalg.norm(side,axis=1,keepdims=True)
    forward=np.cross([0,1,0],side)
    spine=pose['Neck']-pose['Hips']
    spine*=.526/np.linalg.norm(spine,axis=1,keepdims=True)
    lean=np.column_stack([(spine*axis).sum(axis=1) for axis in [side,forward]])
    y=np.vstack([lean[i-80:i+81] for i in peaks])
    phase=np.linspace(-.8,.8,161)
    basis=np.exp(-.5*((phase[:,None]-phase[::10])/.105)**2)
    X=np.tile(basis,(len(peaks),1))
    weights=np.ones((len(y),1))
    for _ in range(5):
        coef=np.linalg.solve(X.T@(weights*X)+.12*np.eye(X.shape[1]),X.T@(weights*y))
        weights=.04/np.maximum(.04,np.linalg.norm(X@coef-y,axis=1,keepdims=True))
    pred=basis@coef
    print('Trunk metres at load, contact, finish',pred[[45,80,115]].round(3))
    return np.column_stack([median,pred]).round(5).tolist()

if __name__=='__main__':
    data=[strokes('adorozco_Derecha'),strokes('adorozco_Reves_14seg')]
    Path('Assets/footwork.json').write_text(json.dumps(data,separators=(',',':')))
