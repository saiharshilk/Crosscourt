"""Human base mesh, body shapes, fitted CC0 garments and the shared model format.

Game space uses metres, Y up, facing -Z. MakeHuman space is decimetres facing +Z.
"""
import gzip,json,struct
from collections import defaultdict
from pathlib import Path
import numpy as np
art=Path(__file__).resolve().parent
base=art/'Base'
kit=base/'Kit'
assets=art.parent/'Assets'
SIZE=1.856
BODY=13380
names=['Hips','Lumbar','Waist','Ribs','Chest','Neck','Head']+[k+'.'+s for s in ['L','R'] for k in ['Thigh','Shin','Foot','Deltoid','Bicep','Elbow','Forearm','Hand']]+['Toe.L','Toe.R']
_shapes=np.load(base/'shapes.npz')
rig=json.load(open(base/'default.mhskel'))
def unit(x):return x/max(1e-9,np.linalg.norm(x))
def label(name):
 side=name[-2:]
 for key,new in [('upperarm01','Deltoid'),('upperarm02','Bicep'),('lowerarm01','Elbow'),('lowerarm02','Forearm'),('upperleg','Thigh'),('lowerleg','Shin'),('toe','Foot'),('foot','Foot'),('finger','Hand'),('metacarpal','Hand'),('wrist','Hand')]:
  if name.startswith(key):return new+side
 if name.startswith(('breast','shoulder','clavicle')):return 'Chest'
 return {'spine05':'Hips','spine04':'Lumbar','spine03':'Waist','spine02':'Ribs','spine01':'Chest','root':'Hips','neck01':'Neck','neck02':'Neck','neck03':'Neck'}.get(name,'Hips' if name.startswith('pelvis') else 'Head')
def _load():
 v=[];uv=[];g={};cur=None
 for line in open(base/'base.obj'):
  t=line.split()
  if not t:continue
  if t[0]=='v':v.append([float(x) for x in t[1:4]])
  elif t[0]=='vt':uv.append([float(x) for x in t[1:3]])
  elif t[0]=='g':cur=g.setdefault(t[1],[])
  elif t[0]=='f':cur.append([tuple(int(q)-1 for q in x.split('/')[:2]) for x in t[1:]])
 return np.array(v),np.array(uv),g
_v,UV,GROUPS=_load()
_raw=json.load(open(base/'default_weights.mhw'))['weights']
WEIGHTS=np.zeros((len(_v),len(names)))
for bone,pairs in _raw.items():
 k=names.index(label(bone))
 for i,w in pairs:WEIGHTS[i,k]+=w
WEIGHTS/=np.maximum(1e-9,WEIGHTS.sum(1,keepdims=True))
def shape(recipe):
 """Blend morph targets. An asterisk applies the left and right versions."""
 v=_v.copy()
 for name,k in recipe:
  for n in ([name.replace('*',s) for s in 'lr'] if '*' in name else [name]):
   i=_shapes[n+'.i']
   if len(i):v[i]+=_shapes[n+'.d'].reshape(-1,3)*(.001*k)
 return v
def pack(name):
 d=gzip.open(kit/(name+'.pack')).read()
 n=struct.unpack('<I',d[4:8])[0];h=json.loads(d[8:8+n])
 T=dict(Uint32Array='<u4',Float32Array='<f4',Uint8Array='u1')
 return h['meta'],{a['name']:np.frombuffer(d,T[a['type']],a['length'],8+n+a['offset']) for a in h['arrays']}
def fit(v,name):
 """Fit a garment, hairstyle or eye mesh to a body. Returns position, uv, faces and barycentric source."""
 m,a=pack(name)
 r=a['refs'].reshape(-1,3).astype(int);w=a['weights'].reshape(-1,3);o=a['offsets'].reshape(-1,3).astype(float)
 s=np.array([abs(v[int(i)][k]-v[int(j)][k])/d for k,(i,j,d) in enumerate(m['scale'])])
 faces=[];n=0
 for k in map(int,a['faceSizes']):
  f=[(int(a['faceVerts'][n+i]),int(a['faceUVs'][n+i])) for i in range(k)];n+=k
  if len({i for i,_ in f})==k:faces.append(f)
 return (v[r]*w[:,:,None]).sum(1)+o*s,a['uvs'].reshape(-1,2).astype(float),faces,(r,w)
class Body:
 """A shaped body in game space with joints, bone weights and fitted parts."""
 def __init__(s,recipe,height=SIZE):
  raw=shape(recipe);b=raw[:BODY]
  s.raw=raw;s.low=b[:,1].min();s.k=height/(b[:,1].max()-s.low)
  s.v=s.space(raw)
  s.joints={n.split('____')[0]:s.v[ix].mean(0) for n,ix in rig['joints'].items() if n.endswith('____head')}
  s.tails={n.split('____')[0]:s.v[ix].mean(0) for n,ix in rig['joints'].items() if n.endswith('____tail')}
 def space(s,q):return (q-[0,s.low,0])*[-s.k,s.k,-s.k]
 def part(s,name):
  q,uv,f,(r,w)=fit(s.raw,name)
  b=(WEIGHTS[r]*w[:,:,None]).sum(1);b=np.clip(b,0,None)
  return Mesh(s.space(q),uv,f,b/np.maximum(1e-9,b.sum(1,keepdims=True)),(r,w))
class Mesh:
 """Polygons with per-corner uv, per-vertex weights and colour."""
 def __init__(s,v,uv,faces,w,src=None,c=None):
  s.v=np.array(v,float);s.uv=np.array(uv,float).reshape(-1,2);s.f=faces;s.w=np.array(w,float)
  s.src=src;s.c=np.ones((len(s.v),4)) if c is None else np.array(c,float)
 def keep(s,test):
  s.f=[f for f in s.f if test(s.v[[i for i,_ in f]].mean(0),f)];return s.tidy()
 def tidy(s):
  a=sorted({i for f in s.f for i,_ in f});b=sorted({j for f in s.f for _,j in f})
  A={x:i for i,x in enumerate(a)};B={x:i for i,x in enumerate(b)}
  s.f=[[(A[i],B[j]) for i,j in f] for f in s.f]
  s.v=s.v[a];s.w=s.w[a];s.c=s.c[a];s.uv=s.uv[b]
  if s.src:s.src=(s.src[0][a],s.src[1][a])
  return s
 def islands(s):
  p=list(range(len(s.v)))
  def root(i):
   while p[i]!=i:p[i]=p[p[i]];i=p[i]
   return i
  for f in s.f:
   for i,_ in f[1:]:p[root(i)]=root(f[0][0])
  g=defaultdict(list)
  for f in s.f:g[root(f[0][0])].append(f)
  return [s.copy(fs) for fs in sorted(g.values(),key=len,reverse=True)]
 def copy(s,faces=None):
  return Mesh(s.v.copy(),s.uv.copy(),[list(f) for f in (faces if faces is not None else s.f)],s.w.copy(),s.src,s.c.copy()).tidy()
 def clip(s,fn):
  """Keep the region where fn(position) >= 0, splitting faces on the boundary."""
  d=np.array([fn(p) for p in s.v]);v=list(s.v);w=list(s.w);uv=list(s.uv);c=list(s.c);cut={};cuv={};out=[]
  for f in s.f:
   poly=[]
   for (i,a),(k,b) in zip(f[-1:]+f[:-1],f):
    if (d[i]<0)!=(d[k]<0):
     t=d[i]/(d[i]-d[k]);e=(min(i,k),max(i,k));g=(min(a,b),max(a,b),e)
     if e not in cut:cut[e]=len(v);v.append(s.v[i]*(1-t)+s.v[k]*t);w.append(s.w[i]*(1-t)+s.w[k]*t);c.append(s.c[i]*(1-t)+s.c[k]*t)
     if g not in cuv:cuv[g]=len(uv);uv.append(s.uv[a]*(1-t)+s.uv[b]*t)
     poly.append((cut[e],cuv[g]))
    if d[k]>=0:poly.append((k,b))
   if len(poly)>2:out.append(poly)
  return Mesh(v,uv,out,w,None,c).tidy()
 def boundary(s):
  """Ordered open edge loops."""
  n=defaultdict(int)
  for f in s.f:
   for (i,_),(k,_) in zip(f,f[1:]+f[:1]):n[(i,k)]+=1
  nxt={k:i for i,k in n if (k,i) not in n};loops=[]
  while nxt:
   a=next(iter(nxt));loop=[a];b=nxt.pop(a)
   while b!=a and b in nxt:loop.append(b);b=nxt.pop(b)
   loops.append(loop)
  return loops
 def normals(s):
  n=np.zeros_like(s.v)
  for f in s.f:
   i=[a for a,_ in f];c=np.zeros(3)
   for k in range(1,len(i)-1):c+=np.cross(s.v[i[k]]-s.v[i[0]],s.v[i[k+1]]-s.v[i[0]])
   n[i]+=c
  return n/np.maximum(1e-12,np.linalg.norm(n,axis=1,keepdims=True))
 def add(s,o):
  a,b=len(s.v),len(s.uv)
  s.v=np.vstack([s.v,o.v]);s.w=np.vstack([s.w,o.w]);s.c=np.vstack([s.c,o.c]);s.uv=np.vstack([s.uv,o.uv])
  s.f+=[[(i+a,j+b) for i,j in f] for f in o.f];s.src=None;return s
def rings(rows,weights,uv=(1,1),color=(1,1,1),closed=True):
 """Loft a list of equal rings into a tube with tiling uv."""
 n=len(rows[0]);v=[];c=[];w=[];u=[];f=[]
 for r,row in enumerate(rows):
  col=color[r] if np.ndim(color)>1 else color
  for k,p in enumerate(row):v.append(p);c.append([*col,1]);w.append(weights if np.ndim(weights)==1 else weights[r*n+k])
  for k in range(n+1):u.append([k/n*uv[0],r/max(1,len(rows)-1)*uv[1]])
 for r in range(len(rows)-1):
  for k in range(n if closed else n-1):
   a,b=r*n+k,r*n+(k+1)%n;p,q=r*(n+1)+k,r*(n+1)+k+1
   f.append([(a,p),(b,q),(b+n,q+n+1),(a+n,p+n+1)])
 return Mesh(v,u,f,w,None,c)
def bone(name):
 w=np.zeros(len(names));w[names.index(name)]=1;return w
def write(path,groups,anchors=None):
 """CCM2 model. Groups are (name, position, normal, uv, colour, weights, triangles)."""
 count=sum(len(g[1]) for g in groups);skinned=anchors is not None
 with open(path,'wb') as out:
  out.write(b'CCM2'+struct.pack('<3I',count,len(groups),int(skinned)))
  for g in groups:out.write(g[0].encode().ljust(16,b'\0')+struct.pack('<I',np.size(g[6])))
  if skinned:out.write(np.float32(anchors).tobytes())
  for _,p,n,uv,c,w,_ in groups:
   t=[('p','<3f4'),('n','<3f4'),('t','<2f4'),('c','4u1')]+([('b','4u1'),('w','<4f4')] if skinned else [])
   r=np.zeros(len(p),t);r['p']=p;r['n']=n;r['t']=uv;r['c']=np.round(np.clip(c,0,1)*255)
   if skinned:
    ix=np.argsort(-w,1)[:,:4];x=np.take_along_axis(w,ix,1);r['b']=ix;r['w']=x/np.maximum(1e-9,x.sum(1,keepdims=True))
   out.write(r.tobytes())
  o=0
  for g in groups:out.write((np.asarray(g[6],'<u4').reshape(-1)+o).astype('<u4').tobytes());o+=len(g[1])
 print(path.name,count,'vertices',sum(np.size(g[6]) for g in groups)//3,'triangles',round(path.stat().st_size/1e6,2),'MB')
