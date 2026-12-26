"""Blender bake for Rowan and Vale. Game space uses metres, Y up, looking down -Z.

Fits CC0 garments to a shaped body, drapes them with Blender cloth, paints original
kit artwork in bind space, bakes ambient occlusion and exports skinned CCM2 models.
"""
import bpy,sys,math
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from human import *
from math import sin,cos,pi
bpy.ops.wm.read_factory_settings(use_empty=True)
rng=np.random.default_rng(41)
fast='--draft' in sys.argv
idle='macrodetails/proportions/male-young-maxmuscle-averageweight-idealproportions'
build_='macrodetails/universal-male-young-maxmuscle-averageweight'
SPEC=dict(
 Rowan=dict(skin='skin_young_caucasian_male.jpg',eyes='eyes_brown.png',brow='eyebrow001',tan=(.90,.84,.78),
  body=0xf3f2ea,trim=0x0f4a34,second=0xc9a04a,short=0x123b2b,shoe=(0xf4f3ee,0x14523a,0xc9a04a),band=0xf6f5ee,edge=0x0f4a34,
  shape=[('macrodetails/caucasian-male-young',1),(build_,.72),(idle,.45),
   ('head/head-oval',.25),('head/head-rectangular',.35),('head/head-fat-decr',.35),('chin/chin-width-incr',.2),('chin/chin-bones-incr',.35),('chin/chin-prominent-incr',.25),
   ('cheek/*-cheek-bones-incr',.45),('cheek/*-cheek-inner-decr',.35),('cheek/*-cheek-volume-decr',.35),('nose/nose-width2-decr',.35),('nose/nose-hump-incr',.2),('nose/nose-scale-vert-incr',.15),
   ('eyes/*-eye-height2-incr',.18),('eyebrows/eyebrows-trans-down',.2),('mouth/mouth-scale-horiz-incr',.25),('mouth/mouth-lowerlip-volume-incr',.2),('mouth/mouth-angles-up',.15),
   ('neck/neck-scale-horiz-incr',.2),('head/head-age-incr',.12),('armslegs/r-lowerarm-muscle-incr',.5),('armslegs/*-lowerleg-muscle-incr',.4),('armslegs/*-upperleg-muscle-incr',.3)]),
 Vale=dict(skin='skin_young_african_male.jpg',eyes='eyes_darkbrown.png',brow='eyebrow009',tan=(1.12,1.04,1.0),
  body=0xf1f0ee,trim=0x4a2a6b,second=0xd8e65a,short=0x32204c,shoe=(0xf2f1f4,0x4a2a6b,0xd8e65a),band=0x4a2a6b,edge=0xf4f3ef,
  shape=[('macrodetails/african-male-young',1),(build_,.8),(idle,.45),
   ('head/head-oval',.4),('head/head-diamond',.2),('head/head-fat-decr',.3),('chin/chin-width-decr',.1),('chin/chin-bones-incr',.4),('chin/chin-prominent-incr',.15),
   ('cheek/*-cheek-bones-incr',.6),('cheek/*-cheek-volume-decr',.3),('nose/nose-width1-decr',.25),('nose/nose-flaring-decr',.3),('eyes/*-eye-height2-incr',.2),
   ('mouth/mouth-scale-vert-decr',.2),('mouth/mouth-upperlip-volume-decr',.25),('mouth/mouth-angles-up',.12),('forehead/forehead-trans-backward',.2),('neck/neck-scale-horiz-incr',.25),
   ('armslegs/r-lowerarm-muscle-incr',.5),('armslegs/*-lowerleg-muscle-incr',.35)]))
# --- Images. Blender's own loader keeps the script free of extra packages. ---
def load(name):
 im=bpy.data.images.load(str(kit/name));im.alpha_mode='CHANNEL_PACKED';w,h=im.size;a=np.empty(w*h*4,'f');im.pixels.foreach_get(a);bpy.data.images.remove(im)
 return a.reshape(h,w,4)[::-1]
def store(name,a,quality=92):
 if a.ndim==2:a=a[:,:,None]
 h,w=a.shape[:2];p=np.ones((h,w,4),'f');p[:,:,:3]=np.clip(a[:,:,:3],0,1)
 im=bpy.data.images.new(name,w,h,alpha=False);im.pixels.foreach_set(p[::-1].ravel())
 im.filepath_raw=str(assets/name);im.file_format='PNG' if name.endswith('png') else 'JPEG';im.save(quality=quality);bpy.data.images.remove(im)
def half(a):return (a[::2,::2]+a[1::2,::2]+a[::2,1::2]+a[1::2,1::2])/4
def blur(a,r):
 """Three box passes approximate a Gaussian."""
 r=max(1,int(r))
 for _ in range(3):
  for ax in (0,1):
   c=np.cumsum(np.concatenate([np.repeat(np.take(a,[0],ax),r+1,ax),a,np.repeat(np.take(a,[-1],ax),r,ax)],ax),axis=ax,dtype='d')
   n=a.shape[ax];a=(np.take(c,range(2*r+1,2*r+1+n),ax)-np.take(c,range(0,n),ax))/(2*r+1)
 return a
def noise(n,cells):
 """Tileable smooth noise."""
 g=rng.standard_normal((cells,cells));t=np.arange(n)*cells/n;i=t.astype(int);f=t-i;f=f*f*(3-2*f);j=(i+1)%cells;f0=f[:,None];f1=f[None]
 return (g[np.ix_(i,i)]*(1-f0)+g[np.ix_(j,i)]*f0)*(1-f1)+(g[np.ix_(i,j)]*(1-f0)+g[np.ix_(j,j)]*f0)*f1
def bump(h,k):
 dx=(np.roll(h,-1,1)-np.roll(h,1,1))*k;dy=(np.roll(h,-1,0)-np.roll(h,1,0))*k
 n=np.stack([-dx,dy,np.ones_like(h)],2);return .5+.5*n/np.linalg.norm(n,axis=2,keepdims=True)
def blend_normals(a,b):
 a,b=a*2-1,b*2-1;n=np.stack([a[...,0]+b[...,0],a[...,1]+b[...,1],a[...,2]*b[...,2]],-1);return .5+.5*n/np.linalg.norm(n,axis=-1,keepdims=True)
rgb=lambda c:np.array([(c>>16)/255,((c>>8)&255)/255,(c&255)/255])
def step(a,b,x):t=np.clip((x-a)/(b-a),0,1);return t*t*(3-2*t)
def raster(m,size,values):
 """Interpolate per-vertex values over the uv layout, with a dilated border."""
 k=values.shape[1];out=np.zeros((size,size,k),'f');hit=np.zeros((size,size),bool)
 uv=m.uv*[size,-size]+[0,size]
 for f in m.f:
  for q in range(1,len(f)-1):
   c=[f[0],f[q],f[q+1]];a,b,d=[uv[j] for _,j in c];lo=np.floor(np.min([a,b,d],0)).astype(int)-1;hi=np.ceil(np.max([a,b,d],0)).astype(int)+2
   lo=np.clip(lo,0,size);hi=np.clip(hi,0,size)
   if (hi<=lo).any():continue
   x,y=np.meshgrid(np.arange(lo[0],hi[0])+.5,np.arange(lo[1],hi[1])+.5)
   det=(b[1]-d[1])*(a[0]-d[0])+(d[0]-b[0])*(a[1]-d[1])
   if abs(det)<1e-9:continue
   u=((b[1]-d[1])*(x-d[0])+(d[0]-b[0])*(y-d[1]))/det;w=((d[1]-a[1])*(x-d[0])+(a[0]-d[0])*(y-d[1]))/det;t=1-u-w
   e=-.02;inside=(u>=e)&(w>=e)&(t>=e)
   if not inside.any():continue
   val=u[inside][:,None]*values[c[0][0]]+w[inside][:,None]*values[c[1][0]]+t[inside][:,None]*values[c[2][0]]
   out[y[inside].astype(int),x[inside].astype(int)]=val;hit[y[inside].astype(int),x[inside].astype(int)]=True
 full=hit.copy()
 for _ in range(10):
  for ax,s in ((0,1),(0,-1),(1,1),(1,-1)):
   r=np.roll(full,s,ax)&~full;out[r]=np.roll(out,s,ax)[r];full|=r
 return out,full
# --- Blender bridge ---
B=lambda p:np.stack([p[:,0],-p[:,2],p[:,1]],1)
G=lambda p:np.stack([p[:,0],p[:,2],-p[:,1]],1)
def to_object(m,name):
 me=bpy.data.meshes.new(name);me.from_pydata(B(m.v).tolist(),[],[[i for i,_ in f] for f in m.f])
 layer=me.uv_layers.new(name='UV');layer.data.foreach_set('uv',np.float32([m.uv[j] for f in m.f for _,j in f]).ravel())
 col=me.color_attributes.new(name='Tint',type='FLOAT_COLOR',domain='POINT');col.data.foreach_set('color',np.float32(m.c).ravel())
 me.polygons.foreach_set('use_smooth',[True]*len(me.polygons))
 o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o)
 for k,n in enumerate(names):
  g=o.vertex_groups.new(name=n);w=m.w[:,k]
  for i in np.nonzero(w>.002)[0]:g.add([int(i)],float(w[i]),'REPLACE')
 return o
def from_object(o):
 ev=o.evaluated_get(bpy.context.evaluated_depsgraph_get());me=ev.to_mesh();n=len(me.vertices)
 v=np.empty(n*3,'f');me.vertices.foreach_get('co',v);w=np.zeros((n,len(names)))
 for i,a in enumerate(me.vertices):
  for g in a.groups:
   if g.group<len(names):w[i,g.group]=g.weight
 w/=np.maximum(1e-9,w.sum(1,keepdims=True))
 uv=np.empty(len(me.loops)*2,'f');me.uv_layers[0].data.foreach_get('uv',uv);uv=uv.reshape(-1,2)
 c=np.empty(n*4,'f');me.color_attributes['Tint'].data.foreach_get('color',c)
 q,ix=np.unique(np.round(uv,6),axis=0,return_inverse=True);ix=ix.ravel();f=[[(me.loops[l].vertex_index,int(ix[l])) for l in p.loop_indices] for p in me.polygons]
 m=Mesh(G(v.reshape(-1,3)),q,f,w,None,c.reshape(-1,4));ev.to_mesh_clear();return m
def smooth(m,levels=1):
 o=to_object(m,'smooth');s=o.modifiers.new('s','SUBSURF');s.levels=levels;s.use_limit_surface=False;s.boundary_smooth='PRESERVE_CORNERS'
 r=from_object(o);bpy.data.objects.remove(o);return r
def drape(m,colliders,pin,frames,name,shrink=0.,stiff=14):
 """Blender cloth from the rest pose. `pin` returns the held weight for a position."""
 o=to_object(m,name);g=o.vertex_groups.new(name='hold')
 for i,p in enumerate(m.v):
  w=pin(p)
  if w>0:g.add([i],float(w),'REPLACE')
 hits=[]
 for k,c in enumerate(colliders):
  q=to_object(c,'body%d'%k);x=q.modifiers.new('c','COLLISION');q.collision.thickness_outer=.004;q.collision.thickness_inner=.02;q.collision.cloth_friction=9;hits.append(q)
 c=o.modifiers.new('cloth','CLOTH');s=c.settings;s.quality=6;s.mass=.18;s.tension_stiffness=stiff;s.compression_stiffness=stiff;s.shear_stiffness=5;s.bending_stiffness=.12;s.air_damping=2.4
 s.tension_damping=s.compression_damping=9;s.vertex_group_mass='hold';s.shrink_min=shrink;c.collision_settings.distance_min=.003;c.collision_settings.collision_quality=3;c.collision_settings.use_self_collision=False
 c.point_cache.frame_start=1;c.point_cache.frame_end=frames
 for f in range(1,frames+1):bpy.context.scene.frame_set(f)
 r=from_object(o);bpy.context.scene.frame_set(1)
 for q in [o]+hits:bpy.data.objects.remove(q)
 move=np.linalg.norm(r.v-m.v,axis=1);print(name,'draped',len(r.v),'mean',round(move.mean()*1000,1),'mm max',round(move.max()*1000,1),'mm',flush=True)
 return r
def hem(m,loops,depth=.014,inset=.0028):
 """Turn raw garment edges inward so cloth has visible thickness."""
 n=m.normals()
 for loop in loops:
  p=m.v[loop];nb=[]
  mates=defaultdict(list)
  S=set(loop)
  for f in m.f:
   ids=[i for i,_ in f]
   if S&set(ids):
    for i in ids:
     if i in S:mates[i]+=[k for k in ids if k not in S]
  inward=np.array([unit(m.v[mates[i]].mean(0)-m.v[i]) if mates[i] else np.zeros(3) for i in loop])
  for _ in range(6):inward=(np.roll(inward,1,0)+inward*2+np.roll(inward,-1,0))/4
  inward=np.array([unit(q) for q in inward])
  uvs={i:j for f in m.f for i,j in f if i in S}
  a=len(m.v);k=len(loop)
  m.v=np.vstack([m.v,p-n[loop]*inset,p-n[loop]*inset*1.2+inward*depth]);m.w=np.vstack([m.w,m.w[loop],m.w[loop]]);m.c=np.vstack([m.c,m.c[loop]*[.8,.8,.8,1],m.c[loop]*[.5,.5,.5,1]])
  for q in range(k):
   r=(q+1)%k;i,j=loop[q],loop[r];t,u=uvs[i],uvs[j]
   m.f+=[[(j,u),(i,t),(a+q,t),(a+r,u)],[(a+r,u),(a+q,t),(a+k+q,t),(a+k+r,u)]]
 return m
def ribbed_collar(m,loop,color,n=72):
 """Loft a knitted neckband that follows the draped neckline."""
 p=m.v[loop];nm=m.normals()[loop];w=m.w[loop];d=np.r_[0,np.cumsum(np.linalg.norm(np.roll(p,-1,0)-p,axis=1))];t=np.arange(n)*d[-1]/n
 pick=lambda a:np.stack([np.interp(t,d,np.r_[a[:,k],a[0,k]]) for k in range(a.shape[1])],1)
 P,N,W=pick(p),pick(nm),pick(w)
 for _ in range(10):P=(np.roll(P,1,0)+2*P+np.roll(P,-1,0))/4;N=(np.roll(N,1,0)+2*N+np.roll(N,-1,0))/4
 T=np.roll(P,-1,0)-np.roll(P,1,0);N=np.array([unit(q) for q in N]);R=np.array([unit(np.cross(a,b)) for a,b in zip(N,T)])
 if (R[:,1]).mean()<0:R=-R
 R=np.array([unit(a+np.array([0,.35,0])) for a in R])
 rows=[P+N*o+R*u for o,u in [(-.001,-.010),(.0030,-.0095),(.0042,-.004),(.0042,.004),(.0032,.0105),(.0012,.0125),(-.0012,.0115),(-.002,.002)]]
 return rings(rows,np.tile(W,(len(rows),1)),(26,.8),color)
def near(points,loop):
 l=np.asarray(loop);a=l;b=np.roll(l,-1,0);best=np.full(len(points),9.)
 for p,q in zip(a,b):
  d=q-p;t=np.clip(((points-p)@d)/max(1e-9,d@d),0,1);best=np.minimum(best,np.linalg.norm(points-p-t[:,None]*d,axis=1))
 return best
def curl_hands(v,j,raw):
 """Curl distal fingers into a relaxed grip around a transverse axis through the palm."""
 original=v.copy()
 for s,sign in [('L',-1),('R',1)]:
  origin=j['finger3-1.'+s];along=unit(origin-j['wrist.'+s]);side=unit(j['finger5-1.'+s]-j['finger2-1.'+s])
  along=unit(along-side*np.dot(side,along));normal=unit(np.cross(side,along))*-sign
  if normal[0]*sign>0:normal*=-1
  for finger in range(1,6):
   keys=['finger%d-%d.%s'%(finger,k,s) for k in [1,2,3]];a,b,c=[j[k] for k in keys];d=unit(c-a)
   transverse=unit(side-d*np.dot(d,side));inward=unit(np.cross(transverse,d))*-sign
   if np.dot(inward,normal)<0:inward=-inward
   strength=defaultdict(float)
   for key in keys:
    for i,w in raw[key]:strength[i]+=w
   for idx,w in strength.items():
    p=original[idx]
    if finger==1:
     t=np.clip((p-a)@d/np.linalg.norm(c-a),0,1.23);v[idx]+=w*(along*.023+side*.032-normal*.005)*t*t;continue
    length=(p-a)@d
    if length<=0:continue
    progress=min(1.,length/(np.linalg.norm(c-a)+.018));angle=progress*(3.46 if finger!=5 else 3.09);r=.026-(p-a)@inward
    target=origin+along*(r*sin(angle)-.008)+normal*(.026-r*cos(angle))+side*((finger-3)*.021+(p-a)@transverse)
    v[idx]+=w*min(1,length/.017)*(target-p)
def support(points,origin,axis,spans,margin,n=48,width=.02,ref=(0,0,1),far=.17):
 """Radial support function around an axis, used to fit bands and socks to the body."""
 u=unit(np.cross(axis,ref));b=np.cross(axis,u);d=points-origin;t=d@axis;x,y=d@u,d@b;a=np.arctan2(y,x);r=np.hypot(x,y);own=r<far;t,a,r=t[own],a[own],r[own];rows=[]
 for s,m in zip(spans,margin):
  # Sparse edge loops on the shin need a taller sampling window.
  row=[];reach=max(width,np.sort(np.abs(t-s))[12]*1.6)
  for k in range(n):
   q=2*pi*k/n;da=np.abs((a-q+pi)%(2*pi)-pi);sel=(np.abs(t-s)<reach)&(da<.42)
   row.append((r[sel]*np.cos(da[sel])).max() if sel.any() else np.nan)
  row=np.array(row);ok=~np.isnan(row);row=np.interp(np.arange(n),np.nonzero(ok)[0],row[ok],period=n)
  row=(np.roll(row,1)+np.roll(row,-1)+2*row)/4;rows.append(row+m)
 return [[origin+s*axis+row[k]*(u*cos(2*pi*k/n)+b*sin(2*pi*k/n)) for k in range(n)] for s,row in zip(spans,rows)],np.array(rows)
def nearest_weights(p,v,w):
 out=[]
 for i in range(0,len(p),256):out.append(w[np.argmin(((p[i:i+256,None]-v[None])**2).sum(2),1)])
 return np.vstack(out)
def club(x,y,r):
 """Crosscourt mark, three rising slashes inside a ring. Returns ink coverage."""
 d=np.hypot(x,y);aa=r*.035;ring=1-step(aa*.6,aa*1.6,np.abs(d-r)-r*.045);ink=ring
 for k in (-1,0,1):
  u=x-y*.62-k*r*.40;bar=np.maximum(np.abs(u)-r*.105,np.abs(y)-r*.50);ink=np.maximum(ink,1-step(-aa*.4,aa*.8,bar))
 return ink
# --- Shared detail maps ---
def weave(n=512):
 y,x=np.mgrid[0:n,0:n]*2*pi/n
 mesh=np.maximum(0,sin_(x*40)*sin_(y*40))**.7*1.2+.35*sin_(x*80+sin_(y*40))*sin_(y*80);return mesh+.12*rng.standard_normal((n,n))
sin_=np.sin
def shared():
 # Brushed terry with a vertical rib, shared by socks and bands.
 n=512;y,x=np.mgrid[0:n,0:n]*2*pi/n;loops=noise(n,128)+.7*noise(n,64);rib=np.abs(sin_(x*16))**.6
 h=loops*.35+rib*1.3;store('TerryBump.jpg',bump(h,.9));store('Terry.jpg',np.clip(.90+.05*loops-.16*(1-rib),0,1))
 # Tight curls. Height doubles as the cut-out threshold for the hair shells.
 c=np.zeros((n,n))
 for _ in range(1500):
  px,py=rng.integers(0,n,2);r=rng.uniform(7,12);yy,xx=np.mgrid[-16:17,-16:17];d=np.hypot(xx,yy);a=np.arctan2(yy,xx);v=np.exp(-((d-r*(.62+.1*np.sin(a+rng.uniform(0,6))))/2.1)**2)*rng.uniform(.55,1)
  ix=np.ix_((py+np.arange(-16,17))%n,(px+np.arange(-16,17))%n);c[ix]=np.maximum(c[ix],v)
 store('Curl.jpg',np.clip(c*.92+.05*noise(n,128),0,1),95)
 skin=load(SPEC['Rowan']['skin'])[:,:,:3].mean(2);hp=skin-blur(skin,5);pore=noise(2048,1024)*.35+noise(2048,512)*.35
 store('SkinBump.jpg',bump(np.clip(hp,-.08,.08)*16+pore*.13,.5),90)
def paint_skin(name,s):
 a=load(s['skin'])[:,:,:3].copy();tan=np.array(s['tan']);a=np.clip(a*tan,0,1)
 mean=a.mean((0,1));fine=noise(2048,300)*.010+noise(2048,60)*.012+noise(2048,14)*.012
 a*=1+fine[:,:,None]*[1,1.25,1.3]
 store('Skin'+name+'.jpg',a,93)
def paint_face(name,s,brow):
 e=load(s['eyes']);e=half(e) if len(e)>600 else e;b=load('eyebrows_'+brow+'.png');l=load('eyelashes_eyelashes01.png')
 a=np.zeros((1024,1024,4),'f');a[:512,:512]=e;a[:512,512:]=b;a[512:,:512]=l
 iris=step(.10,.30,a[:512,:512,0]-a[:512,:512,2])[...,None];g=a[:512,:512,:3];a[:512,:512,:3]=np.where(name=='Rowan',g*(1-iris)+(g.mean(2,keepdims=True)*np.array([1.75,1.35,.85]))*iris,g)*np.array([.90,.89,.88]);dark=np.array([.10,.065,.045] if name=='Rowan' else [.03,.022,.02])
 a[:512,512:,:3]=dark+a[:512,512:,:3]*.35;a[512:,:512,:3]=dark*.5
 store('Face'+name+'.jpg',a,93);store('Face'+name+'Mask.jpg',a[:,:,3],90)
def paint_hair():
 a=half(load('hair_short02.png'));al=a[:,:,3:];avg=(a[:,:,:3]*al).sum((0,1))/al.sum();c=np.where(al>.05,a[:,:,:3],avg)
 l=c.mean(2,keepdims=True);c=np.clip((l/l.mean())**1.35*np.array([.30,.195,.125]),0,1);store('HairRowan.jpg',c,92);store('HairRowanBump.jpg',bump(blur(l[:,:,0]*al[:,:,0],1)*9,.6),90);store('HairRowanMask.jpg',a[:,:,3],92)
def paint_kit(name,s,shirt,shorts,edges,size):
 body,trim,second,dark=[rgb(s[k]) for k in ('body','trim','second','short')]
 out=np.zeros((size,size,3),'f')+body;H=np.zeros((size,size),'f')
 n=shirt.normals();val=np.hstack([shirt.v,n,*[near(shirt.v,l)[:,None] for l in edges]])
 A,m=raster(shirt,size,val);x,y,z=A[...,0],A[...,1],A[...,2];nz=A[...,5];collar,cuffl,cuffr,low=[A[...,6+k] for k in range(4)]
 cuff=np.minimum(cuffl,cuffr);aa=.0011;line=lambda d,w:1-step(w-aa,w+aa,np.abs(d))
 mix=lambda c,k:np.where(m[...,None],out*(1-k[...,None])+c*k[...,None],out)
 ax=np.abs(x)
 # Raglan shoulder panel, tapering side panel and piping.
 if name=='Rowan':
  yoke=y-(1.418+.30*np.clip(ax-.055,0,.2)-.02*step(.0,.1,-z));sidep=np.abs(z+.012)-(.018+.045*step(1.28,.98,y));sidep=np.where((ax>.09)&(y<1.33),sidep,1)
  k=step(-aa,aa,yoke);out=mix(trim,k);out=mix(second,line(yoke+.007,.0022));H+=-1.2*line(yoke,.0016)
  k=1-step(-aa,aa,sidep);out=mix(trim,k*(cuff>.03));H+=-1.*line(sidep,.0014)
 else:
  # Vale wears a diagonal sash of fading bands with solid sleeves.
  sleeve=ax-(.185+.02*step(1.5,1.35,y));k=step(-aa,aa,sleeve);out=mix(trim,k);H+=-1.2*line(sleeve,.0014)
  d=(x*.55+y)-1.19
  for q in range(6):
   w=.021-.0031*q;k=(1-step(w-aa,w+aa,np.abs(d+.056*q-.085)))*(sleeve<0);out=mix(trim*(1-.09*q)+body*.09*q,k)
  k=(1-step(.003-aa,.003+aa,np.abs(d-.118)))*(sleeve<0);out=mix(second,k)
 rib=1-step(.006-aa,.006+aa,collar);out=mix(trim,rib);H+=-.9*line(collar-.0125,.0009)
 k=1-step(.018-aa,.018+aa,cuff);out=mix(second if name=='Vale' else trim,k*(1 if name=='Rowan' else line(cuff-.012,.003)))
 for d in (cuff-.019,low-.022,low-.0245):H+=-.9*line(d,.0009)*(.6+.4*np.sin((x+y+z)*2600))
 seam=np.where((y<1.36)&(ax>.1),z+.02,1);H+=-.8*line(seam,.0010)
 front=nz<0
 ink=club(x+.083,y-1.372,.0195)*front;out=mix(trim,ink*(y<1.40))
 ink=club(x,y-1.425,.0165)*(~front);out=mix(second if name=='Rowan' else trim,ink)
 # Shorts share the lower half of the atlas.
 edges2=[l for l in shorts.edges];n=shorts.normals();val=np.hstack([shorts.v,n,*[near(shorts.v,l)[:,None] for l in edges2]])
 A,ms=raster(shorts,size,val);x,y,z=A[...,0],A[...,1],A[...,2];legs=np.minimum(A[...,7],A[...,8]);ax=np.abs(x)
 out[ms]=dark;line2=lambda d,w:(1-step(w-aa,w+aa,np.abs(d)))
 def mix2(c,k):out[ms]=(out*(1-k[...,None])+c*k[...,None])[ms]
 side=np.where(ax>.1,np.abs(z+.005)-(.010+.040*step(.95,.62,y)),1)
 mix2(rgb(0xf3f2ea) if name=='Rowan' else trim*1.55,1-step(-aa,aa,side));mix2(second,line2(side-.004,.0016))
 for d in (legs-.021,legs-.0235):H+=np.where(ms,-.9*line2(d,.0009),0)
 mix2(rgb(0xf3f2ea),club(x+.105,y-.70,.014)*(A[...,5]<0))
 # Fine knit, tonal variation and light soiling keep large areas from looking flat.
 tile=np.tile(weave(),(size//512,size//512));H+=tile*.075
 broad=np.tile(noise(1024,24)*.010+noise(1024,90)*.008,(size//1024,size//1024));out*=(1+broad+tile*.010)[...,None]
 folds=load('outfit_male_casualsuit06_normal.jpg')[:,:,:3].copy();lower=folds[900:];folds[900:]=blur(lower,4)
 if len(folds)!=size:folds=half(folds)
 f=folds*2-1;f[...,:2]*=1.15;f/=np.linalg.norm(f,axis=2,keepdims=True)
 slope=f[...,1]*.10-np.hypot(f[...,0],f[...,1])*.13;out*=(1+slope)[...,None]
 store('Kit'+name+'.jpg',out,93);store('Kit'+name+'Bump.jpg',blend_normals(.5+.5*f,bump(H,.75)),91)
def paint_shoe(name,s,shoe,size=1024):
 """Original court shoe artwork over the CC0 last, painted from bind-space position."""
 white,main,accent=[rgb(c) for c in s['shoe']]
 lo,hi=shoe.v.min(0),shoe.v.max(0);q=(shoe.v-[(lo[0]+hi[0])/2,0,hi[2]])*[1,1,-1];n=shoe.normals()
 A,m=raster(shoe,size,np.hstack([q,n]));x,y,l=A[...,0],A[...,1],A[...,2];ny=A[...,4];aa=.0007;L=q[:,2].max()
 out=np.zeros((size,size,3),'f')+white;H=np.zeros((size,size),'f')
 line=lambda d,w:1-step(w-aa,w+aa,np.abs(d))
 def mix(c,k,h=0):
  nonlocal out,H;k=k*m;out=out*(1-k[...,None])+np.asarray(c)*k[...,None];H=H+h*k
 yy,xx=np.mgrid[0:size,0:size];hexa=np.sin(xx*.62)*np.sin(yy*.62)
 mix(white*.93,step(.15,.5,hexa)*1.,-.7)                      # knitted upper
 toe=l-(L-.055)+x*x*7;mix(white*.985,step(-aa,aa,toe),.8);mix(white*.7,line(toe,.0011),-1.)
 heel=.062-l;mix(main,step(-aa,aa,heel)*step(.03,.034,y),.7);mix(main*.6,line(heel,.0010),-1.)
 # One sweeping side blade, rising from the midfoot into the eyestay.
 blade=(y-.040)-(l-.105)*.62;k=(1-step(-aa,aa,np.abs(blade)-(.013-.05*np.abs(l-.135))))*(np.abs(x)>.018);mix(main,k,.9);mix(accent,line(np.abs(blade)-(.0155-.05*np.abs(l-.135)),.0009)*(np.abs(x)>.018)*(np.abs(l-.135)<.09),.4)
 throat=np.maximum(np.abs(x)-.0175,np.maximum(.095-l,l-(L-.083)));top=ny>.25
 mix(main*.92,(1-step(-aa,aa,throat))*top,-.8);mix(white*.86,line(throat-.0055,.0034)*top,1.2);mix(accent,line(throat-.0095,.0006)*top,.3)
 for k in range(6):
  c=l-(.108+k*.0145)
  for q in (-1,1):mix(rgb(0x2b2f30),(1-step(-aa,aa,np.hypot(c-.003,np.abs(x)*1.-.0225)-.0018))*top,-1.)
 mix(rgb(0xf5f4ef),1-step(-aa,aa,y-(.0285+.008*step(.13,.02,l))),1.2)      # midsole
 mix(white*.68,line(y-(.0285+.008*step(.13,.02,l)),.0010),-1.4);mix(main,line(y-.0185,.0016)*step(.20,.10,l),.3);mix(white*.80,line(y-.0125,.0007),-.8)
 mix(main*.55,1-step(-aa,aa,y-.0075),.4)
 tread=np.abs(np.sin((l+np.abs(x)*.8)*420));mix(main*.8,(ny<-.6)*step(.3,.6,tread)*1.,1.5)
 mix(rgb(0x1d2322),((n_in:=A[...,3]*np.sign(x))<-.25)*(y>.045)*1.,0)       # lining
 out*=(1+.03*np.tile(noise(512,40),(2,2)))[...,None];dirt=step(.03,.0,y)*.10;out*=(1-dirt)[...,None]
 store('Shoe'+name+'.jpg',out,92);store('Shoe'+name+'Bump.jpg',bump(blur(H,1),.55),90)
# --- Assembly ---
def person(name,s):
 b=Body(s['shape']);v=b.v.copy();j=b.joints;curl_hands(v,j,_raw_weights)
 anchors=[j[k] for k in ['spine05','neck01','head']]
 for q in ['L','R']:anchors+=[j[k+'.'+q] for k in ['upperleg01','lowerleg01','foot','upperarm01','lowerarm01','wrist','finger3-1']]
 whole=Mesh(v,UV,GROUPS['body'],WEIGHTS)
 # Garments. The jersey and long trousers come from one CC0 pattern.
 parts=b.part('outfit_male_casualsuit06').islands()
 upper=[p for p in parts if p.v[:,1].mean()>1.08];lower=[p for p in parts if p.v[:,1].mean()<=1.08]
 shirt=upper[0]
 for p in upper[1:]:shirt.add(p)
 shirt=unfold(weld(shirt),j);trousers=lower[0]
 for p in lower[1:]:trousers.add(p)
 trousers=weld(trousers)
 knee=(j['lowerleg01.L'][1]);cut=knee+.105
 shorts=trousers.clip(lambda p:p[1]-(cut-.012*np.clip(abs(p[0])-.12,-.1,.1)))
 for i,p in enumerate(shorts.v):
  sd='R' if p[0]>0 else 'L';h,k=j['upperleg01.'+sd],j['lowerleg01.'+sd];t=np.clip((h[1]-.03-p[1])/(h[1]-cut),0,1);u=np.clip((h[1]-p[1])/(h[1]-k[1]),0,1);c=h*(1-u)+k*u
  r=np.array([p[0]-c[0],0,p[2]-c[2]]);inner=np.clip((abs(p[0])-.012)/.03,0,1);shorts.v[i]+=r*(.05+.33*t**.8)*inner
 shorts=smooth(shorts);skinless=whole.copy()
 frames=12 if fast else 34
 shorts=drape(shorts,[skinless],lambda p:np.clip((p[1]-.985)/.03,0,1),frames,'shorts')
 n=shirt.normals();low=np.clip((1.34-shirt.v[:,1])/.35,0,1)
 arm=np.clip((np.abs(shirt.v[:,0])-.19)/.06,0,1);shirt.v+=n*(.004+.013*low+.002*arm)[:,None]
 shirt=smooth(shirt);neck=j['neck01'][1]
 # Hold the whole neckline so the front cannot collapse under the neckband.
 rim=max((shirt.v[l] for l in shirt.boundary()),key=lambda q:q[:,1].mean())
 shirt=drape(shirt,[skinless,shorts],lambda p:1. if near(p[None],rim)[0]<.024 or p[1]>neck-.035 and abs(p[0])<.105 else .25*np.clip((p[1]-1.44)/.05,0,1),frames,'jersey')
 loops=sorted(shirt.boundary(),key=len,reverse=True);mid=[shirt.v[l].mean(0) for l in loops]
 collar=max(range(len(loops)),key=lambda i:mid[i][1]-9*(abs(mid[i][0])>.08));left=min(range(len(loops)),key=lambda i:mid[i][0]);right=max(range(len(loops)),key=lambda i:mid[i][0]);bottom=min(range(len(loops)),key=lambda i:mid[i][1])
 edges=[shirt.v[loops[i]] for i in (collar,left,right,bottom)]
 sl=sorted(shorts.boundary(),key=len,reverse=True);sm=[shorts.v[l].mean(0) for l in sl];waist=max(range(len(sl)),key=lambda i:sm[i][1]);legs=sorted([i for i in range(len(sl)) if i!=waist],key=lambda i:sm[i][0])
 legs=[legs[0],legs[-1]];shorts.edges=[shorts.v[sl[i]] for i in [waist]+legs]
 paint_kit(name,s,shirt,shorts,edges,1024 if fast else 2048)
 hem(shirt,[loops[i] for i in (collar,left,right,bottom)]);hem(shorts,[sl[i] for i in legs])
 neckband=ribbed_collar(shirt,loops[collar],rgb(s['trim'])**2.2)
 cloth=shirt;cloth.add(shorts)
 # Skin hidden well inside the kit is removed so it cannot poke through.
 sleeve={q:(j['upperarm01.'+q],j['lowerarm01.'+q]) for q in 'LR'}
 def hidden(p,f):
  y=p[1]
  if y<.083:return True
  if y>neck-.04:return False
  for q,(a,e) in sleeve.items():
   d=e-a;t=((p-a)@d)/(d@d);r=np.linalg.norm(p-a-t*d)
   if (abs(p[0])>abs(a[0])+.005) and r<.12:return t<.22
   if abs(p[0])>.25:return False
  return y>cut+.085
 skin=whole.keep(lambda p,f:not hidden(p,f));skin=smooth(skin)
 # Shoes share one uv layout. Settle the sole on the court plane.
 shoes=b.part('shoes_shoes05');pair=shoes.islands()[:2];shoes=pair[0].add(pair[1]);low=shoes.v[:,1].min();top=shoes.v[:,1].max();shoes.v[:,1]=(shoes.v[:,1]-low)*(top/(top-low))
 for i in range(len(shoes.w)):
  w=bone('Foot.'+('R' if shoes.v[i,0]>0 else 'L'));k=np.clip((shoes.v[i,1]-.085)/.03,0,.5);t=step(-.020,.020,j['foot.'+('R' if shoes.v[i,0]>0 else 'L')][2]-.124-shoes.v[i,2]);w=w*(1-t)+bone('Toe.'+('R' if shoes.v[i,0]>0 else 'L'))*t;shoes.w[i]=w*(1-k)+shoes.w[i]*k
 right_shoe=shoes.copy().keep(lambda p,f:p[0]>0);paint_shoe(name,s,right_shoe);shoes=smooth(shoes)
 # Flare the midsole past the upper, then thread laces over the finished surface.
 laces=None;nn=shoes.normals()
 for q in (-1,1):
  own=np.nonzero(shoes.v[:,0]*q>0)[0];p=shoes.v[own];flare=(1-step(.024,.034,p[:,1]))*np.clip(1-np.abs(nn[own,1])*1.4,0,1);shoes.v[own]+=nn[own]*[1,0,1]*(flare*.0042)[:,None]
  p=shoes.v[own];heel_=p[:,2].max();mx=(p[:,0].min()+p[:,0].max())/2;up=own[nn[own,1]>.12];t=shoes.v[up];foot_=bone('Foot.'+('R' if q>0 else 'L'))
  def top_at(x,l):
   d=np.hypot(t[:,0]-mx-x,t[:,2]-heel_+l);i=np.argsort(d)[:6];w=1/(d[i]+.002);return (t[i,1]*w).sum()/w.sum()
  def lace(points,r=.0021):
   nonlocal laces
   c=np.array([[mx+x,top_at(x,l)+h,heel_-l] for x,l,h in points]);T=np.gradient(c,axis=0);rows=[]
   for a,b in zip(c,T):
    b=unit(b);u=unit(np.cross(b,[0,1,0]));w=np.cross(u,b);rows.append([a+u*r*1.5*cos(k*pi/4)+w*r*.8*sin(k*pi/4) for k in range(8)])
   m=rings(rows,foot_,(1,3),rgb(0xfbfbf7)**2.2);laces=m if laces is None else laces.add(m)
  for k in range(6):
   l=.106+k*.0140
   for z in (-1,1):lace([(z*x,l+.0125*(x+.021)/.042*(1 if k<5 else 0),.0022+.0012*(1-abs(x)/.021)+(.0012 if z>0 else 0)*(1-abs(x)/.021)) for x in np.linspace(-.021,.021,9)])
  for z in (-1,1):
   lace([(z*(.002+.021*sin(k)),.101-.004*(1-cos(k*2))-.006*k/3,.0055+.004*sin(k)) for k in np.linspace(0,pi,12)],.0019);lace([(z*(.002+.030*k),.100-.012*k*k,.004-.002*k) for k in np.linspace(0,1,7)],.0018)
 # Face cards and eyes are packed into one atlas.
 eyes=b.part('eyes_high-poly');eyes.uv=eyes.uv*.5+[0,.5]
 brow=b.part('eyebrows_'+s['brow']);brow.uv=brow.uv*.5+[.5,.5];n=brow.normals();brow.v[:,2]-=.0008
 lash=b.part('eyelashes_eyelashes01');lash.uv=lash.uv*.5
 face=eyes;face.add(brow);face.add(lash)
 for i in range(len(face.w)):face.w[i]=bone('Head')
 # Headband, wrist bands and ribbed crew socks fitted to the body surface.
 white=np.array([1,1,1.]);lin=lambda c:rgb(c)**2.2
 head=v[:BODY];band=None;extra=[]
 centre=np.array([0,1.778,head[(head[:,1]>1.72)&(np.abs(head[:,0])<.02)][:,2].mean()])
 tilt=unit(np.array([0,1,.24]))
 spans=[-.020,-.019,-.013,-.004,.006,.015,.021,.022];margin=[.0005,.0030,.0046,.0052,.0052,.0046,.0030,.0005]
 ears=(np.abs(head[:,0])>.070)&(head[:,1]<1.80)&(head[:,2]>centre[2]-.035)&(head[:,2]<centre[2]+.045)
 rows,rad=support(head[(head[:,1]>1.66)&~ears],centre,tilt,spans,margin,64,.012);cb=lin(s['band']);ce=lin(s['edge'])
 band=rings(rows,bone('Head'),(14,1.2),[ce,ce,cb,cb,cb,cb,ce,ce]);band=smooth(band);band.add(smooth(neckband))
 for q in ('R','L'):
  root=j['wrist.'+q];axis=unit(j['lowerarm01.'+q]-root);t=[.012,.013,.02,.03,.045,.06,.075,.083,.084]
  rows,_=support(v[:BODY],root,axis,t,[.001,.005,.0068,.0072,.0074,.0072,.0068,.005,.001],36,.012,far=.06)
  band.add(smooth(rings(rows,bone('Forearm.'+q),(8,1.8),[ce,ce,cb,cb,cb,cb,cb,ce,ce])))
  foot=j['foot.'+q];axis=unit(j['lowerleg01.'+q]*[1,1,1]-foot);t=[-.012,-.002,.008,.020,.036,.054,.072,.090,.108,.126,.140,.146,.152,.158,.164,.172,.178,.180]
  g=[[.0004,.0008,.0016,.0026][k] if k<4 else .0040+.0009*sin(k*2.1) for k in range(len(t)-3)]+[.0052,.0045,.0005];sw=rgb(0xf4f3ee)**2.2;cols=[sw]*len(t);cols[11]=cols[12]=ce if name=='Rowan' else cb;cols[14]=lin(s['second'])
  rows,_=support(v[:BODY],foot,axis,t,g,40,.013,far=.088);p=np.array(rows).reshape(-1,3);w=nearest_weights(p,v[:BODY],WEIGHTS[:BODY]);band.add(smooth(rings(rows,w,(9,3.4),cols)))
 band.add(laces)
 groups=dict(Skin=skin,Kit=cloth,Shoe=shoes,Face=face,Band=band)
 # Hair stays inside the headband and springs out above and below it.
 u=unit(np.cross(tilt,[0,0,1]));bb=np.cross(tilt,u)
 def tuck(m):
  d=m.v-centre;t=d@tilt;x,y=d@u,d@bb;r=np.hypot(x,y);a=np.arctan2(y,x)%(2*pi);limit=np.interp(a*64/(2*pi),np.arange(64),rad[3]-.0022,period=64);k=np.exp(-(np.clip(np.abs(t-.001)-.017,0,1)/.009)**2)
  shrink=np.where(r>limit,limit/np.maximum(r,1e-6),1);f=1-k*(1-shrink);m.v+=(u[None]*x[:,None]+bb[None]*y[:,None])*(f-1)[:,None];return m
 if name=='Rowan':
  h=b.part('hair_short02');h=smooth(h);d=h.v-centre;up_=step(.02,.075,d@tilt);h.v+=np.array([unit(q) for q in d])*(up_*.013)[:,None]+np.outer(up_*.004,[0,1,-.6]);h.w[:]=bone('Head');groups['Hair']=tuck(h)
 else:groups['Curl']=shells(whole,s,centre,tuck)
 finish(name,groups,anchors,j)
def weld(m):
 """Join coincident seam vertices so draping cannot open the pattern."""
 key={};ix=[]
 for p in m.v:
  k=tuple(np.round(p*4000).astype(int));ix.append(key.setdefault(k,len(key)))
 first={}
 for i,k in enumerate(ix):first.setdefault(k,i)
 o=[first[k] for k in range(len(key))];f=[[(ix[i],t) for i,t in q] for q in m.f];f=[q for q in f if len({i for i,_ in q})==len(q)]
 return Mesh(m.v[o],m.uv,f,m.w[o],None,m.c[o]).tidy()
def unfold(m,j,rows=5):
 """Peel the turned-in hem off a garment so only the visible outer layer is draped."""
 for _ in range(rows):
  edge={i for l in m.boundary() for i in l};keep=[]
  for f in m.f:
   ids=[i for i,_ in f]
   if edge&set(ids):
    p=m.v[ids];c=p.mean(0);n=np.cross(p[1]-p[0],p[2]-p[0]);n=n+(np.cross(p[2]-p[0],p[3]-p[0]) if len(ids)>3 else 0)
    if abs(c[0])>.215:
     a,e=j['upperarm01.'+('R' if c[0]>0 else 'L')],j['lowerarm01.'+('R' if c[0]>0 else 'L')];d=unit(e-a);o=c-a-d*((c-a)@d)
    else:o=np.array([c[0],0,c[2]+.018])
    if n@o<0:continue
   keep.append(f)
  if len(keep)==len(m.f):break
  m.f=keep;m.tidy()
 # Trim cuffs and hem on their best-fit plane. The neckline follows a smoothed
 # lower envelope around the neck, since it dips at the front.
 cuts=[];ring=None
 for l in m.boundary():
  q=m.v[l];c=q.mean(0)
  if c[1]>1.5:
   a=np.arctan2(q[:,0]-c[0],q[:,2]-c[2]);g=q[:,1]-np.hypot(q[:,0]-c[0],q[:,2]-c[2]);A=np.arange(72)*2*pi/72
   e=np.array([g[np.abs((a-t+pi)%(2*pi)-pi)<.30].min() for t in A])
   for _ in range(8):e=(np.roll(e,1)+2*e+np.roll(e,-1))/4
   ring=(c,A,e-.004);continue
  n=np.linalg.svd(q-c)[2][2];near_=m.v[np.linalg.norm(m.v-c,axis=1)<.24].mean(0)
  if n@(near_-c)<0:n=-n
  d=(q-c)@n;cuts.append((c+n*(np.percentile(d,92)+.004),n,np.linalg.norm(q-c,axis=1).max()+.03))
 def inside(p):
  k=1.
  c,A,e=ring;x,z=p[0]-c[0],p[2]-c[2];r=np.hypot(x,z)
  if r<.15 and p[1]>c[1]-.10:k=np.interp(np.arctan2(x,z)%(2*pi),A,e,period=2*pi)-(p[1]-r)
  for c,n,r in cuts:
   d=(p-c)@n
   if np.linalg.norm(p-c-d*n)<r and d<.06 and d>-.08:k=min(k,d)
  return k
 return m.clip(inside)
def shells(whole,s,centre,tuck,count=10,height=.0125):
 """Layered cut-out shells give cropped curls real depth and a soft outline."""
 tex=blur(load(s['skin'])[:,:,:3].mean(2),6);size=len(tex);dark=np.zeros(len(whole.v));hits=np.zeros(len(whole.v))
 for f in whole.f:
  for i,k in f:
   p=np.clip((whole.uv[k]*[size,-size]+[0,size]).astype(int),0,size-1);dark[i]+=tex[p[1],p[0]];hits[i]+=1
 dark/=np.maximum(1,hits);cover=1-step(.10,.19,dark);cover[whole.v[:,1]<1.675]=0;front=(whole.v[:,2]<centre[2]-.055)&(whole.v[:,1]<1.775);cover[front]=0
 near_ear=(np.abs(whole.v[:,0])>.066)&(whole.v[:,1]<1.735)&(whole.v[:,2]<centre[2]+.012);cover[near_ear]=0
 idx=[f for f in whole.f if max(cover[i] for i,_ in f)>.2];scalp=Mesh(whole.v,whole.uv,idx,whole.w,None,np.stack([cover]*4,1)).tidy();c=scalp.c[:,0].copy();n=scalp.normals();out=None
 # Project curls from the dominant axis of each face. Shells are 64 tiles apart in u.
 uv=[];key={};faces=[]
 for f in scalp.f:
  ax=int(np.argmax(np.abs(n[[i for i,_ in f]].mean(0))));o=[k for k in range(3) if k!=ax];g=[]
  for i,_ in f:
   if (i,ax) not in key:key[(i,ax)]=len(uv);uv.append((scalp.v[i]-[0,1.7,0])[o]*22)
   g.append((i,key[(i,ax)]))
  faces.append(g)
 uv=np.array(uv)
 for k in range(count):
  t=(k+1)/count;m=Mesh(scalp.v+n*(t*height*np.clip(c,0,1)**.8+.0006)[:,None],uv+[64*k,0],list(faces),scalp.w,None,np.stack([c]*3+[np.ones(len(c))],1))
  m.w[:]=bone('Head');m=tuck(m);out=m if out is None else out.add(m)
 return out
def finish(name,groups,anchors,j):
 """Bake ambient occlusion into vertex colour, build the rig and export."""
 objs={k:to_object(m,name+' '+k) for k,m in groups.items()};scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=8 if fast else 40
 if scene.world is None:scene.world=bpy.data.worlds.new('Studio')
 scene.world.light_settings.distance=.35;scene.render.bake.target='VERTEX_COLORS'
 lit={}
 for k,o in objs.items():
  mat=bpy.data.materials.new(name+k);mat.use_nodes=True;o.data.materials.append(mat);a=o.data.color_attributes.new(name='AO',type='FLOAT_COLOR',domain='POINT');o.data.color_attributes.active_color=a
  o.hide_render=k in('Hair','Curl')
 for k,o in objs.items():
  if k in('Curl',):continue
  o.hide_render=False;bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o;bpy.ops.object.bake(type='AO')
  c=np.empty(len(o.data.vertices)*4,'f');o.data.color_attributes['AO'].data.foreach_get('color',c);lit[k]=c.reshape(-1,4)[:,0]
  if k in('Hair',):o.hide_render=True
 out=[]
 for k,m in groups.items():
  n=m.normals();ao=lit.get(k);c=m.c.copy()
  if ao is not None:c[:,:3]*=np.clip({'Skin':.42,'Kit':.35,'Face':.62,'Hair':.45}.get(k,.4)+.72*ao,0,1)[:,None]
  ix={};pi=[];uv=[];tri=[]
  for f in m.f:
   r=[]
   for i,t in f:
    if (i,t) not in ix:ix[(i,t)]=len(pi);pi.append(i);uv.append([m.uv[t][0],1-m.uv[t][1]])
    r.append(ix[(i,t)])
   for q in range(1,len(r)-1):tri.append([r[0],r[q],r[q+1]])
  out.append((k,m.v[pi],n[pi],np.array(uv),c[pi],m.w[pi],np.array(tri)));print(' ',k,len(pi),len(tri))
 write(assets/(name+'.mesh'),out,anchors)
 arm=bpy.data.armatures.new(name+' rig');rig_=bpy.data.objects.new(name+' rig',arm);bpy.context.collection.objects.link(rig_);bpy.context.view_layer.objects.active=rig_;bpy.ops.object.mode_set(mode='EDIT')
 spine=[j['spine05'],j['spine04'],j['spine03'],j['spine02'],j['spine01'],j['neck01'],j['head'],np.array([0,1.84,-.06])];links=[(a,b,i-1) for i,(a,b) in enumerate(zip(spine,spine[1:]))]
 for k in [0,1]:
  hip,kn,foot,sh,el,wr,hand=anchors[3+k*7:10+k*7];i=len(links)
  links+=[(hip,kn,0),(kn,foot,i),(foot,foot+[0,-.04,-.15],i+1),(sh,(sh+el)/2,4),((sh+el)/2,el,i+3),(el,(el+wr)/2,i+4),((el+wr)/2,wr,i+5),(wr,hand,i+6)]
 for k in (0,1):
  f=np.array(anchors[5+k*7]);links.append((f+[0,-.05,-.124],f+[0,-.05,-.20],9+k*8))
 for q,(a,e,k) in zip(names,links):
  z=arm.edit_bones.new(q);z.head=B(a[None])[0];z.tail=B(e[None])[0]
  if k>=0:z.parent=arm.edit_bones[names[k]]
 bpy.ops.object.mode_set(mode='OBJECT')
 for o in list(objs.values())+[rig_]:
  o.hide_render=False;o.location.x=1.1 if name=='Vale' else -1.1
  if o is not rig_:x=o.modifiers.new('Deform','ARMATURE');x.object=rig_
_raw_weights=json.load(open(base/'default_weights.mhw'))['weights']
only=[a for a in sys.argv if a in SPEC]
if not only or '--maps' in sys.argv:shared()
for name,s in SPEC.items():
 if only and name not in only:continue
 paint_skin(name,s);paint_face(name,s,s['brow'])
 if name=='Rowan':paint_hair()
 person(name,s)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(art/'Players.blend'),compress=True)
