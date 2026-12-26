"""Model the racket, ball and net hardware in Blender. Dimensions in metres.

The hoop, throat and grip keep the measurements the swing code uses: the shaft
runs from y=-0.079 to 0.165, with a 0.125 x 0.163 head centred on y=0.485.
"""
import bpy,sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from human import *
from math import sin,cos,pi
def load_image(a,name,quality=93):
 h,w=a.shape[:2];p=np.ones((h,w,4),'f');p[:,:,:3]=np.clip(a,0,1);im=bpy.data.images.new(name,w,h,alpha=False);im.pixels.foreach_set(p[::-1].ravel())
 im.filepath_raw=str(assets/name);im.file_format='JPEG';im.save(quality=quality);bpy.data.images.remove(im)
rgb=lambda c:np.array([(c>>16)/255,((c>>8)&255)/255,(c&255)/255])
lin=lambda c:rgb(c)**2.2
def step(a,b,x):t=np.clip((x-a)/(b-a),0,1);return t*t*(3-2*t)
def tube(path,up,profile,color,uv=(1,1),closed=False):
 """Sweep a profile(t, angle)->(across, along up) section along a path."""
 path=np.array(path,float);n=len(path);T=np.roll(path,-1,0)-np.roll(path,1,0)
 if not closed:T[0]=path[1]-path[0];T[-1]=path[-1]-path[-2]
 rows=[]
 for i in range(n):
  t=unit(T[i]);u=unit(np.array(up)-t*np.dot(up,t));b=np.cross(t,u);rows.append([path[i]+b*x+u*y for x,y in profile(i/(n if closed else n-1))])
 if closed:rows.append(rows[0])
 return rings(rows,np.zeros(len(names)),uv,color if np.ndim(color)==1 else [color[min(i,n-1)] for i in range(len(rows))])
def section(w,h,k=16,power=2.6,groove=0):
 """Rounded box. Groove presses the string channel into the outer wall."""
 out=[]
 for i in range(k):
  a=2*pi*i/k;c,s=cos(a),sin(a);x=w*np.sign(c)*abs(c)**(2/power);y=h*np.sign(s)*abs(s)**(2/power)
  if groove and c>.8:x-=groove
  out.append((x,y))
 return out
def cap(m,ring,at,color):
 a=len(m.v);b=len(m.uv);m.v=np.vstack([m.v,at]);m.w=np.vstack([m.w,m.w[:1]]);m.c=np.vstack([m.c,[*color,1]]);m.uv=np.vstack([m.uv,[.5,.5]]);k=len(ring)
 for i in range(k):m.f.append([(ring[i],b),(ring[(i+1)%k],b),(a,b)])
 return m
CX,CY,RX,RY=0,.485,.125,.163
def racket(name,frame,accent,dark):
 white=np.array([1,1,1.]);F,A,D=lin(frame),lin(accent),lin(dark);N=112
 hoop=[(CX+sin(a)*RX,CY+cos(a)*RY,0) for a in np.arange(N)*2*pi/N]
 # Beam deepens at the shoulders like a modern aero frame.
 beam=lambda t:section(.0062,.0105+.0022*np.exp(-((abs(((t+.5)%1)-.5)-.33)/.09)**2),16,2.4,.0014)
 col=[]
 for i in range(N):
  a=min(i,N-i)/N;col.append(D if a<.10 else A if a<.118 else F if a<.36 else A if a<.375 else D)
 parts=[tube(hoop,(0,0,1),beam,col,(24,1),True)]
 # Two swept throat arms meet the bridge and run into the shaft.
 for q in (-1,1):
  e=np.array([q*.089,.3706,0.]);path=[]
  for t in np.linspace(0,1,18):
   p0,p1,p2,p3=np.array([q*.0045,.150,0]),np.array([q*.013,.235,0]),np.array([q*.060,.315,0]),e;path.append((1-t)**3*p0+3*t*(1-t)**2*p1+3*t*t*(1-t)*p2+t**3*p3)
  parts.append(tube(path,(0,0,1),lambda t:section(.0062+.002*(1-t),.0118,14,2.6),[D if t<11 else F if t<16 else A for t in range(18)],(6,1)))
 bridge=[(x,.3335+.0155*(x/.078)**2+.018*(x/.078)**4,0) for x in np.linspace(-.083,.083,20)]
 parts.append(tube(bridge,(0,0,1),lambda t:section(.0052,.0090,12,2.6),D,(5,1)))
 shaft=[(0,y,0) for y in np.linspace(.128,.178,6)];parts.append(tube(shaft,(0,0,1),lambda t:section(.0150-.004*t*t,.0128,18,3.),D))
 body=parts[0]
 for p in parts[1:]:body.add(p)
 # Head guard and grommet strip stand slightly proud of the frame.
 guard=[(CX+sin(a)*(RX+.0052),CY+cos(a)*(RY+.0052),0) for a in np.linspace(-.78,.78,36)];trim=tube(guard,(0,0,1),lambda t:section(.0022,.0088,12,3),lin(0x15181a),(9,1))
 strip=[(CX+sin(a)*(RX-.0064),CY+cos(a)*(RY-.0064),0) for a in np.arange(96)*2*pi/96];trim.add(tube(strip,(0,0,1),lambda t:section(.0012,.0036,8,3),lin(0x17191c),(9,1),True))
 # Overgrip. A helical ridge gives every wrap a visible overlapped edge.
 rows=[];col=[];K=24;Y=np.linspace(-.079,.150,150)
 for y in Y:
  row=[]
  for i in range(K):
   a=2*pi*i/K;ph=((y+.079)/.0205-i/K)%1;oct_=1/np.cos((a+pi/8)%(pi/4)-pi/8);r=.0163*(.62+.38*oct_)*(1+.10*step(-.060,-.079,y));ridge=.00075*step(.0,.10,ph)*(1-.35*ph)-.0008*np.exp(-((ph-.0)/.035)**2)
   row.append((r*cos(a)*1.03+ridge*cos(a),y,r*sin(a)*.95+ridge*sin(a)))
  rows.append(row);col.append(lin(0xf3f2ee)*(.94+.06*sin(y*900)))
 grip=rings(rows,np.zeros(len(names)),(3,14),col);grip.f=[f[::-1] for f in grip.f];cap(grip,list(range(K)),[0,-.0805,0],lin(0x202427))
 collar=tube([(0,y,0) for y in (.143,.146,.152,.156)],(0,0,1),lambda t:section(.0182-.002*t,.0166-.002*t,20,2.3),lin(0x17191c));trim.add(collar)
 # 16 x 19 string bed, woven over and under with real offsets.
 mains=np.linspace(-.105,.105,16);crosses=np.linspace(-.146,.143,19);strings=None;r=.00072
 def bed(path):
  nonlocal strings;t=tube(path,(0,0,1),lambda t:[(r*cos(a),r*sin(a)) for a in np.arange(5)*2*pi/5],lin(0xe9ecdf),(1,1));strings=t if strings is None else strings.add(t)
 for i,x in enumerate(mains):
  h=(RY-.006)*np.sqrt(1-(x/(RX-.004))**2);ys=np.linspace(-h,h,58);bed([(x,CY+y,.00085*cos(pi*((np.interp(y,crosses,np.arange(19)))+i))) for y in ys])
 for i,y in enumerate(crosses):
  h=(RX-.006)*np.sqrt(1-(y/(RY-.004))**2);xs=np.linspace(-h,h,48);bed([(x,CY+y,-.00085*cos(pi*((np.interp(x,mains,np.arange(16)))+i))) for x in xs])
 damp=tube([(0,.349,z) for z in np.linspace(-.0065,.0065,5)],(0,1,0),lambda t:section(.0072,.0062,14,2.4),lin(accent))
 for z,q in ((-.0065,1),(.0065,-1)):cap(damp,list(range(14)) if q>0 else list(range(4*14,5*14)),[0,.349,z],lin(accent))
 trim.add(damp);save(name,dict(Frame=body,Trim=trim,Grip=grip,String=strings))
def save(name,groups):
 out=[]
 for k,m in groups.items():
  n=m.normals();ix={};pi_=[];uv=[];tri=[]
  for f in m.f:
   r=[]
   for i,t in f:
    if (i,t) not in ix:ix[(i,t)]=len(pi_);pi_.append(i);uv.append([m.uv[t][0],1-m.uv[t][1]])
    r.append(ix[(i,t)])
   for q in range(1,len(r)-1):tri.append([r[0],r[q],r[q+1]])
  out.append((k,m.v[pi_],n[pi_],np.array(uv),m.c[pi_],m.w[pi_],np.array(tri)))
 write(assets/(name+'.mesh'),out)
def ball(size=1024):
 """Felt albedo and nap for a sphere with SceneKit's latitude-longitude uv."""
 rng=np.random.default_rng(7);h,w=size//2,size;lat,lon=np.mgrid[0:h,0:w];lat=(lat+.5)/h*pi;lon=(lon+.5)/w*2*pi
 p=np.stack([np.sin(lat)*np.cos(lon),np.cos(lat),np.sin(lat)*np.sin(lon)],-1)
 t=np.linspace(0,2*pi,900);b=.44;a=1-b;seam=np.stack([a*np.cos(t)+b*np.cos(3*t),a*np.sin(t)-b*np.sin(3*t),2*np.sqrt(a*b)*np.sin(2*t)],1);seam/=np.linalg.norm(seam,axis=1,keepdims=True)
 d=np.full((h,w),9.)
 for q in seam:d=np.minimum(d,((p-q)**2).sum(-1))
 d=np.sqrt(d);line=1-step(.045,.066,d)
 fuzz=rng.standard_normal((h,w));soft=(fuzz+np.roll(fuzz,1,0)+np.roll(fuzz,1,1)+np.roll(fuzz,(1,1),(0,1)))/2
 clump=np.zeros((h,w))
 for s in (4,9,21):
  g=rng.standard_normal((h//s+2,w//s+2));clump+=np.kron(g,np.ones((s,s)))[:h,:w]*.33
 felt=rgb(0xd3e32b)*(1+.07*soft+.05*clump)[...,None];a=felt*(1-line[...,None])+rgb(0xe9ebdf)*line[...,None]*(1+.02*soft)[...,None]
 a*=(1-.35*np.exp(-((d-.068)/.012)**2))[...,None];load_image(a,'Felt.jpg')
 H=(soft*.55+clump*.6)*(1-line)-line*1.6+1.0*np.exp(-((d-.080)/.016)**2);gx=(np.roll(H,-1,1)-np.roll(H,1,1))*.42;gy=(np.roll(H,-1,0)-np.roll(H,1,0))*.42
 n=np.stack([-gx,gy,np.ones_like(H)],-1);load_image(.5+.5*n/np.linalg.norm(n,axis=-1,keepdims=True),'FeltBump.jpg')
def net_height(x):return .914+.156*(abs(x)/6.4)**1.6
def net():
 """Cord panel, stitched headband, centre strap and winder posts."""
 zero=np.zeros(len(names));X=np.linspace(-6.4,6.4,129);canvas=lin(0xf6f5ef)
 # The cord bellies slightly between the headband and the ground.
 rows=[[(x,net_height(x)*t-.004*(1-t),.028*sin(pi*t)*(1-(x/6.4)**8)+.006*sin(x*5.1+t*4)*t*(1-t)*4) for x in X] for t in np.linspace(.004,.985,9)]
 cord=rings(rows,zero,(12.8/.64*.51*16/32*2,1.0/.64*.51*2*.90),[1,1,1],False)
 for i in range(len(cord.uv)):cord.uv[i,0]*=len(X)/(len(X)-1)
 head=[(x,net_height(x)-.030,0) for x in X];w,h=.0085,.036
 sec=[(w*np.sign(cos(a))*abs(cos(a))**.55+(.0016 if abs(sin(a))<.75 else 0)*np.sign(cos(a)),h*np.sign(sin(a))*abs(sin(a))**.8) for a in np.arange(16)*pi/8]
 tape=tube(head,(0,1,0),lambda t:[(x*(1+.10*sin(t*410)),y) for x,y in sec],canvas,(80,1))
 strap=tube([(0,y,0) for y in np.linspace(.006,.925,16)],(0,0,1),lambda t:section(.0255,.0135 if t>.93 else .0075,12,5),canvas,(1,14))
 cable=tube([(x,net_height(x)-.004,0) for x in np.linspace(-6.62,6.62,60)],(0,1,0),lambda t:[(.0035*cos(a),.0035*sin(a)) for a in np.arange(6)*pi/3],lin(0x2b3032),(60,1))
 hem_=tube([(x,.018,0) for x in X],(0,1,0),lambda t:[(.009*cos(a),.012*sin(a)) for a in np.arange(8)*pi/4],lin(0x20262a),(60,1))
 metal=cable;buckle=tube([(-.034,.062,.012),(.034,.062,.012)],(0,0,1),lambda t:section(.010,.003,10,4),lin(0xc7ccd0));metal.add(buckle)
 save('Net',dict(Cord=cord,Canvas=tape.add(strap).add(hem_),Metal=metal))
 green=lin(0x12382b);brass=lin(0xb99545);oak=lin(0xb07a3c);post=None;oaks=None
 for q in (-1,1):
  x=6.55*q;p=tube([(x,y,0) for y in (0,.004,.03,.5,1.02,1.085,1.10)],(0,0,1),lambda t:section(.050 if t>.02 else .058,.050 if t>.02 else .058,20,5),oak,(1,3))
  cap(p,list(range(6*20,7*20)),[x,1.106,0],oak);oaks=p if oaks is None else oaks.add(p);p=None
  base_=tube([(x,y,0) for y in (0,.010,.016,.018)],(0,0,1),lambda t:section(.13-.02*t,.13-.02*t,24,2.2),green);cap(base_,list(range(3*24,4*24)),[x,.0182,0],green);p=base_
  # Internal winder with a brass gear plate and folding crank.
  box=tube([(x+q*.036,y,0) for y in (.66,.664,.70,.80,.836,.84)],(0,0,1),lambda t:section(.030 if .1<t<.9 else .024,.038 if .1<t<.9 else .030,16,4),lin(0x1b4636));cap(box,list(range(5*16,6*16)),[x+q*.036,.841,0],green);p.add(box)
  p.add(cap(tube([(x+q*.036,.752,z) for z in (.036,.045,.050,.052)],(0,1,0),lambda t:section(.024-.004*t,.024-.004*t,20,2),brass),list(range(3*20,4*20)),[x+q*.036,.752,.0525],brass))
  p.add(tube([(x+q*.036,.752,.050),(x+q*.036,.752,.066),(x+q*.038,.744,.070),(x+q*.052,.690,.070),(x+q*.054,.684,.074),(x+q*.054,.684,.118)],(1,0,0),lambda t:section(.0055 if t<.85 else .0095,.0055 if t<.85 else .0095,12,2),lin(0xb9bec2)))
  p.add(tube([(x-q*.02,1.05,0),(x,1.092,0),(x+q*.02,1.075,0)],(0,0,1),lambda t:section(.012,.018,12,2.2),brass))
  post=p if post is None else post.add(p)
 save('Posts',dict(Wood=oaks,Paint=post))
def cord_map(n=1024,squares=16):
 """Knotted cord with braided strands. Coverage is kept in a separate mask."""
 y,x=np.mgrid[0:n,0:n]/n*squares;fx=np.abs((x+.5)%1-.5);fy=np.abs((y+.5)%1-.5);d=np.minimum(fx,fy)
 cover=np.maximum(1-step(.040,.066,d),1-step(.085,.12,np.hypot(fx,fy)));braid=.5+.5*np.sin((np.where(fx<fy,y,x)*9+np.where(fx<fy,x,y)*14)*2*pi)
 shade=.055+.05*braid*(1-d/.07);load_image(np.repeat(np.clip(shade,0,1)[...,None],3,2),'Cord.jpg');load_image(np.repeat(cover[...,None],3,2),'CordMask.jpg',95)
 m=512;yy,xx=np.mgrid[0:m,0:m]*2*pi/m;H=np.sin(xx*48)*np.sign(np.sin(yy*48))*.4+np.sin(yy*48)*.4+3.2*np.exp(-((np.abs(np.mgrid[0:m,0:m][0]/m-.5)-.36)/.012)**2)*(np.sin(xx*30)>-.2)
 gx=(np.roll(H,-1,1)-np.roll(H,1,1))*.25;gy=(np.roll(H,-1,0)-np.roll(H,1,0))*.25;q=np.stack([-gx,gy,np.ones_like(H)],-1);load_image(.5+.5*q/np.linalg.norm(q,axis=-1,keepdims=True),'CanvasBump.jpg')
if __name__=='__main__':
 net();cord_map()
 racket('RacketRowan',0x0f4a34,0xc9a04a,0x101614)
 racket('RacketVale',0xd2ee3c,0xf4f4ef,0x17131f)
 ball()
