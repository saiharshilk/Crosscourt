from pathlib import Path
import numpy as np,json
art=Path(__file__).resolve().parent
base=art/'Base'
def body(other=False):
 vs=[];faces={};uv=[]
 for line in open(base/'base.obj'):
  tok=line.split()
  if not tok:continue
  if tok[0]=='v':vs.append([float(x) for x in tok[1:]])
  if tok[0]=='vt':uv.append([float(x) for x in tok[1:]])
  if tok[0]=='g':f=faces.setdefault(tok[1],[])
  if tok[0]=='f':f.append([int(x.split('/')[0])-1 for x in tok[1:]])
 v=np.array(vs)
 for name,strength in [('african' if other else 'caucasian',1),('universal',.74 if other else .58)]:
  t=np.loadtxt(next(base.glob(name+'*.target')))
  v[t[:,0].astype(int)]+=t[:,1:]*strength
 b=v[:13380]
 v[:,1]-=b[:,1].min()
 v*=1.856/b[:,1].max()
 v[:,[0,2]]*=-1
 rig=json.load(open(base/'default.mhskel'))
 joints={n.split('____')[0]:v[ix].mean(axis=0) for n,ix in rig['joints'].items() if n.endswith('____head')}
 return v,faces,joints,json.load(open(base/'default_weights.mhw'))['weights']
if __name__=='__main__':
 v,f,j,w=body()
 for k in ['body','helper-tights','helper-hair','helper-r-eye']:
  q=v[np.unique(np.array(f[k]).flatten())]
  print(k,len(f[k]),q.min(0),q.max(0))
 for k in j:
  if k.endswith('.L') or any(key in k for key in ['toe','oris','levator','temporalis','tongue','oculi','risorius','special']):continue
  print(k,j[k].round(3))
