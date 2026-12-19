"""Fit a ridge regression on short wrist gaps in Vision observations.
Run from the folder containing points.csv. Evaluation split is by player.
"""
import csv,json,sys,numpy as np
from pathlib import Path
final='--final' in sys.argv
rows={}
for name,i,*values in csv.reader(open('all.csv' if final else 'points.csv')):
    pts=np.array(values,float).reshape(-1,2)[:4]*[1,-.75]
    l,r,e,w=pts
    scale=np.linalg.norm(l-r)
    if np.isfinite(pts).all() and scale>.065 and max(np.linalg.norm(e-r),np.linalg.norm(w-e))<1.4*scale:
        rows[name,int(i)]=(scale,e-r,w-r)
X=[];Y=[];hold=[];test=[]
for (name,i),(s,e,w) in rows.items():
    for gap in (1,2):
        if (name,i-gap) not in rows:continue
        so,eo,wo=rows[name,i-gap]
        if not .65<s/so<1.55:continue
        e0,w0=eo/so,wo/so
        delta=e/s-e0
        if (name,i-gap-1) not in rows:continue
        sp,ep,wp=rows[name,i-gap-1]
        v=np.clip(w0-e0-(wp-ep)/sp,-.6,.6)
        fore=w0-e0
        X.append([1,*e0,*fore,*delta,gap/9,*v,*(fore*delta),*(fore[::-1]*delta),*(v*fore),*(v[::-1]*fore)])
        Y.append(w/s-w0)
        hold.append(delta)
        test.append(int(name.split('_')[0][1:]) in ([2,11,21,35,45,53] if final else [5,17,28,36,43,54]))
X,Y,hold,test=map(np.array,(X,Y,hold,test))
x=X[~test];y=Y[~test]
coef=np.linalg.solve(x.T@x+np.eye(x.shape[1])*.5,x.T@y)
for _ in range(8):
    weights=np.minimum(1,.16/(np.linalg.norm(y-x@coef,axis=1)+1e-6))
    xt=x.T*weights
    coef=np.linalg.solve(xt@x+np.eye(x.shape[1]),xt@y)
print('Pairs train/test',len(x),sum(test))
for name,pred in [('hold',0),('elbow',hold),('model',X@coef)]:
    err=np.linalg.norm((Y-pred)[test],axis=1)
    print(name,'mean',err.mean(),'median',np.median(err))
out=Path(__file__).resolve().parents[1]/'Assets'/'wrist.json'
out.write_text(json.dumps(coef.round(7).tolist())+'\n')
