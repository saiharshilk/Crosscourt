"""Build the public 60 Hz base rig. Coordinates are metres, net along -Z."""
import json
from pathlib import Path
import numpy as np
from scipy.interpolate import PchipInterpolator

clips = [
    ('split_step',48,-.45), ('forehand_topspin',109,-1),
    ('backhand_two_handed',109,-1), ('backhand_one_handed',112,-1),
    ('backhand_slice',112,-1), ('serve_flat',178,-2),
    ('forehand_volley',67,-.6), ('run_and_recover',127,0)]
# Each knot holds time, shoulder turn, hand XYZ and shaft XYZ.
ready = [0,.09,1.02,-.38,.15,.45,-.85]
paths = {
 2:[[-.44,83,.58,1.24,.31,.18,.8,.6],[-.16,52,.61,.79,.12,.3,-.27,.94],
    [0,6,.5,1.1,-.32,1,.05,-.12],[.12,-43,.21,1.44,-.67,-.42,.87,-.3],[.33,-72,-.31,1.52,-.34,-.65,.72,.16],[.53,-37,-.16,1.34,-.38,-.6,.8,-.34]],
 3:[[-.44,-74,-.48,1.21,.04,-.36,.69,.61],[-.17,-52,-.51,.79,-.23,-.54,-.32,.71],
    [0,-17,-.2,1.05,-.54,-1,.06,-.1],[.14,36,.34,1.36,-.53,-.1,.83,-.41],[.35,69,.49,1.58,-.04,.33,.23,.92]],
 4:[[-.5,-89,-.4,1.38,-.14,-.24,.82,.48],[-.21,-78,-.54,.83,-.25,-.59,-.29,.61],[-.112,-60,-.44,.9,-.58,-1,.12,-.55],
    [0,-44,-.275,1.04,-.72,-1,0,-.14],[.1,-20,.03,1.52,-.87,0,.8,-.65],[.32,22,.68,1.78,-.21,.5,.86,.15]],
 5:[[-.43,-68,-.44,1.54,-.24,-.22,.82,.5],[-.13,-61,-.53,1.32,-.43,-.86,.42,.33],
    [0,-43,-.44,1.15,-.57,-.78,.35,-.4],[.23,9,.36,1.04,-.63,.03,.25,-1],[.41,23,.64,1.36,-.2,.81,.5,-.3]],
 6:[[-1.4,36,.32,.91,-.31,.5,-.33,-.66],[-.74,78,.48,1.4,.31,.43,.9,.01],
    [-.26,54,.19,1.56,.38,-.53,-.81,.24],[0,-4,.12,2.18,-.66,0,1,-.1],
    [.17,-51,-.22,1.28,-.68,-.36,-.53,-.75],[.41,-63,-.31,.83,-.19,-.62,-.75,.12],[.63,-32,-.14,.9,-.27,-.69,-.33,-.7]],
 7:[[-.22,39,.48,1.24,-.22,.64,.77,.04],[0,16,.44,1.15,-.57,.78,.35,-.4],[.17,-6,.32,1.21,-.69,.51,.5,-.66]]}

def unit(v):
    return v/np.linalg.norm(v)

def bend(a,b,pole,length):
    d=unit(b-a)
    return (a+b)/2+unit(pole-d*np.dot(pole,d))*np.sqrt(max(.0001,length**2-np.dot(b-a,b-a)/4))

def frame(k,t,row):
    yaw=np.radians(row[0])
    hand,axis=row[1:4],unit(row[4:])
    hop=.065*np.exp(-((t+.09)/.09)**2) if k==1 else 0
    height=.89+hop-.06*np.exp(-((t+.22)/.16)**2)
    if k==6:
        height+=.16*np.exp(-(t/.14)**2)
    root=np.array([0,height,0])
    neck=root+[0,.52,-.105]
    j=dict(pelvis=root,neck=neck,head=neck+[0,.225,-.04],
           racketThroat=hand+.33*axis,racketTip=hand+.64*axis)
    free=hand+.15*axis
    if k==6:
        free=PchipInterpolator([-2,-1.4,-.72,-.39,0,.94],
            [free,[-.1,.88,-.37],[-.26,2,-.44],[-.31,1.94,-.43],[-.21,1.28,-.31],free])(t)
    elif k in (2,4,5,7):
        spread=np.exp(-((t-(.22 if k in (4,5) else -.2))/.32)**4)
        free=free*(1-spread)+spread*np.array([-.59,1.39,.39 if k in (4,5) else -.32])
    for side,s in [('L',-1),('R',1)]:
        def across(a):
            return s*np.array([np.cos(a),0,np.sin(a)])
        hip=root+.115*across(.45*yaw)
        shoulder=neck+.2*across(yaw)-[0,.048,0]
        phase=s*np.sin(14*t) if k==8 else 0
        ankle=np.array([s*.31+.19*phase,.09+hop+.19*max(0,phase),s*.07+.16*phase])
        wrist=hand if s==1 else free
        for name,value in dict(Hip=hip,Knee=bend(hip,ankle,[s*.24,0,-1],.436),
            Ankle=ankle,Toe=ankle+[s*.04,-.06,-.17],Shoulder=shoulder,
            Elbow=bend(shoulder,wrist,[s*.51,-1,.45],.33),Hand=wrist).items():
            j[side+name]=value
    return dict(t=round(t,5),joints={name:[round(float(v),5) for v in (x,-z,y)] for name,(x,y,z) in j.items()})

motions={}
for k,(name,n,start) in enumerate(clips,1):
    times=start+np.arange(n)/60
    keys=np.array([[start,*ready],*paths.get(k,[]),[times[-1],*ready]])
    rows=PchipInterpolator(keys[:,0],keys[:,1:])(times)
    motions[f'{k:02}_{name}']=dict(frames=[frame(k,t,r) for t,r in zip(times,rows)])
Path('Assets/motions.json').write_text(json.dumps(dict(motions=motions),separators=(',',':')))
