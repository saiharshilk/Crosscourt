"""Model the courtside set and stadium fittings in Blender. Dimensions in metres."""
import bpy,sys,random
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
import gear
from gear import *
from mathutils import Vector,Matrix
random.seed(96)
green,deep,cream,brass,steel,wood,dark,white=[lin(c) for c in (0x154a37,0x0d2b22,0xe9e5d6,0xb99545,0xb9bec2,0x9a6b3e,0x181c1d,0xf4f3ee)]
W0=np.zeros(len(names))
class Set:
 """Collects parts by surface so each prop exports with a few materials."""
 def __init__(s):s.g={}
 def put(s,k,m):s.g[k]=m if k not in s.g else s.g[k].add(m);return m
 def save(s,name):save(name,s.g)
 def box(s,k,p,d,c,r=.01,turn=(0,0,0),seg=2,tile=2.):
  """Bevelled box, optionally rotated, with metric box projection."""
  bm=bpy.data.meshes.new('b');import bmesh;b=bmesh.new();bmesh.ops.create_cube(b,size=1,matrix=Matrix.Diagonal((*d,1)))
  if r>0:bmesh.ops.bevel(b,geom=list(b.edges)+list(b.verts),offset=min(r,min(d)*.49),segments=seg,affect='EDGES',profile=.5)
  R=Matrix.Rotation(turn[1],3,'Y')@Matrix.Rotation(turn[0],3,'X')@Matrix.Rotation(turn[2],3,'Z');v=[];uv=[];f=[]
  b.verts.ensure_lookup_table();pts=[q.co.copy() for q in b.verts]
  for q in pts:v.append(R@q+Vector(p))
  for face in b.faces:
   n=face.normal;ax=max(range(3),key=lambda i:abs(n[i]));o=[i for i in range(3) if i!=ax];g=[]
   for l in face.loops:uv.append([l.vert.co[o[0]]*tile,l.vert.co[o[1]]*tile]);g.append((l.vert.index,len(uv)-1))
   f.append(g)
  b.free();bpy.data.meshes.remove(bm);return s.put(k,Mesh(v,uv,f,np.zeros((len(v),len(names))),None,np.tile([*c,1],(len(v),1))))
 def rod(s,k,a,b,r,c,n=10,r2=None):
  a,b=np.array(a,float),np.array(b,float);up=(0,0,1) if abs(unit(b-a)[2])<.9 else (1,0,0);L=np.linalg.norm(b-a);r2=r if r2 is None else r2
  m=tube([a,b],up,lambda t:[((r+(r2-r)*t)*cos(q),(r+(r2-r)*t)*sin(q)) for q in np.arange(n)*2*pi/n],c,(1,L*4));cap(m,list(range(n))[::-1],a,c);cap(m,list(range(n,2*n)),b,c);return s.put(k,m)
 def bend(s,k,pts,r,c,n=10,rad=.05):
  """Tubular frame with rounded corners."""
  P=[np.array(p,float) for p in pts];path=[P[0]]
  for a,b,d in zip(P,P[1:],P[2:]):
   u,v=unit(a-b),unit(d-b);e=min(rad,np.linalg.norm(a-b)*.45,np.linalg.norm(d-b)*.45);A,B=b+u*e,b+v*e
   for t in np.linspace(0,1,5):path.append((1-t)**2*A+2*t*(1-t)*b+t*t*B)
  path.append(P[-1]);m=None;T=[unit(np.array(q)-p) for p,q in zip(path,path[1:])];x=unit(np.cross(T[0],[0,0,1] if abs(T[0][2])<.9 else [1,0,0]));rows=[]
  for i,p in enumerate(path):
   t=unit((T[i-1] if i else T[0])+(T[i] if i<len(T) else T[-1]));x=unit(x-t*(x@t));y=np.cross(t,x);rows.append([p+r*(x*cos(q)+y*sin(q)) for q in np.arange(n)*2*pi/n])
  m=rings(rows,W0,(1,6),c);m.f=[f[::-1] for f in m.f] if np.cross(T[0],x)@np.cross(T[0],x)<0 else m.f;return s.put(k,m)
 def cushion(s,k,p,d,c,puff=.02,turn=(0,0,0),seams=2):
  """Soft pad, crowned in the middle with stitched channels."""
  n=14;v=[];uv=[];f=[];R=np.array(Matrix.Rotation(turn[1],3,'Y')@Matrix.Rotation(turn[0],3,'X'))
  for side in (1,-1):
   for i in range(n+1):
    for j in range(n+1):
     a,b=i/n*2-1,j/n*2-1;e=(1-abs(a)**5)*(1-abs(b)**5);x,z=a*(1-.03*(1-abs(b))),b;h=d[1]/2*(.35+.65*e**.35)+puff*e*(1-.45*np.exp(-((np.sin(a*pi*seams/2+pi/2*(seams%2)))/.16)**2)) if side>0 else -d[1]/2*(.35+.65*e**.35)
     v.append(R@np.array([x*d[0]/2,h,z*d[2]/2])+p);uv.append([a*d[0]*2,b*d[2]*2])
  q=(n+1)**2
  for i in range(n):
   for j in range(n):
    a=i*(n+1)+j;g=[a,a+1,a+n+2,a+n+1];f.append([(t,t) for t in g]);f.append([(t+q,t+q) for t in g[::-1]])
  rim=[i for i in range(n+1)]+[i*(n+1)+n for i in range(1,n+1)]+[n*(n+1)+n-i for i in range(1,n+1)]+[(n-i)*(n+1) for i in range(1,n)]
  for a,b in zip(rim,rim[1:]+rim[:1]):f.append([(b,b),(a,a),(a+q,a+q),(b+q,b+q)])
  return s.put(k,Mesh(v,uv,f,np.zeros((len(v),len(names))),None,np.tile([*c,1],(len(v),1))))
 def towel(s,p,w,front,back,c,stripe,depth=.10):
  """Folded towel hung over an edge, with soft uneven drape."""
  rows=[];n=18;L=front+back;ph=random.random()*6
  for i in range(22):
   t=i/21*L-front;row=[];cols=c if .06<(t+front)/L*1<.90 and not .10<(t+front)/L<.14 else stripe
   for j in range(n):
    u=j/(n-1)-.5;y=-abs(t)*.985 if abs(t)>.02 else -.02;z=(-1 if t<0 else 1)*(min(abs(t),depth/2)+.010*sin(u*19+ph+t*4)*min(1,abs(t)*7)+.006*sin(u*37+ph));row.append((p[0]+u*w*(1+.03*sin(t*9)),p[1]+y+.012,p[2]+z))
   rows.append((row,cols))
  return s.put('Terry',rings([r for r,_ in rows],W0,(w*7,L*7),[q for _,q in rows],False))
def bottle(s,x,y,z,c,cap_=None):
 r=[(0,.030),(.006,.034),(.12,.034),(.135,.031),(.150,.034),(.178,.030),(.196,.014),(.215,.0135)];rows=[[(x+q*cos(a),y+h,z+q*sin(a)) for a in np.arange(14)*pi/7] for h,q in r];s.put('Plastic',rings(rows,W0,(1,1),c));s.put('Plastic',cap(rings([[(x+q*cos(a),y+h,z+q*sin(a)) for a in np.arange(12)*pi/6] for h,q in ((.212,.0165),(.236,.0165),(.240,.012))],W0,(1,1),cap_ if cap_ is not None else dark),list(range(24,36)),[x,y+.241,z],dark))
def bag(s,p,c,accent,turn=0):
 """Six-racket thermal bag with a rounded head end and shoulder straps."""
 rows=[];col=[]
 for i in range(26):
  t=i/25;l=-.39+t*.78;w=.155*(1-.55*step(.45,1,t))*(1-.35*(1-step(0,.07,t)))*(1-.5*step(.93,1,t));h=.150*(1-.30*step(.5,1,t))*(1-.5*(1-step(0,.06,t)))*(1-.6*step(.94,1,t));row=[]
  for q in np.arange(24)*pi/12:
   a,b=cos(q),sin(q);y=h*np.sign(b)*abs(b)**.62;z=w*np.sign(a)*abs(a)**.72*(1+.02*sin(l*40));row.append((l*cos(turn)-z*sin(turn)+p[0],p[1]+h+y,l*sin(turn)+z*cos(turn)+p[2]))
  rows.append(row);col.append(accent if .30<t<.345 or .62<t<.635 else c)
 m=rings(rows,W0,(4,5),col);cap(m,list(range(24))[::-1],np.mean(rows[0],0),c);cap(m,list(range(25*24,26*24)),np.mean(rows[-1],0),c);s.put('Fabric',m)
 for k in (-1,1):s.bend('Fabric',[(p[0]-.15*cos(turn),p[1]+.285,p[2]+k*.035),(p[0]-.13*cos(turn),p[1]+.36,p[2]+k*.03),(p[0]+.13*cos(turn),p[1]+.35,p[2]+k*.03),(p[0]+.16*cos(turn),p[1]+.27,p[2]+k*.035)],.009,accent,8,.06)
 for k in (.06,.10):s.put('Metal',tube([(p[0]-.34,p[1]+.150+k,p[2]-.12),(p[0]+.30,p[1]+.13+k*.8,p[2]-.085)],(0,1,0),lambda t:section(.004,.003,6,3),steel))
def tower():
 s=Set()
 for q in (-1,1):
  s.bend('Paint',[(q*.50,.03,.80),(q*.36,1.98,.34),(q*.33,2.10,.31),(q*.33,2.98,.42)],.026,green,12,.12);s.bend('Paint',[(q*.50,.03,-.82),(q*.36,1.96,-.42)],.026,green,12)
  for a,b in (((q*.475,.30,.735),(q*.475,.30,-.76)),((q*.425,1.10,.545),(q*.425,1.10,-.60)),((q*.46,.52,.68),(q*.415,1.10,-.60)),((q*.46,.52,-.71),(q*.415,1.10,.54))):s.rod('Paint',a,b,.015,green)
  s.bend('Paint',[(q*.335,2.12,.32),(q*.345,2.42,.34),(q*.345,2.44,-.34),(q*.335,2.10,-.36)],.018,green,10,.09);s.cushion('Fabric',(q*.345,2.468,-.02),(.075,.045,.42),dark,.008,seams=1)
  for z in (.80,-.82):s.box('Rubber',(q*.50,.022,z),(.11,.044,.12),dark,.014)
 for y,z in ((.55,.655),(1.45,.46)):s.rod('Paint',(-.44+y*.03,y,z),(.44-y*.03,y,z),.014,green)
 for i in range(7):
  y=.26+i*.252;z=-.775+y*.205;s.box('Paint',(0,y,z),(.90-y*.125,.028,.125),green,.008);s.box('Rubber',(0,y+.016,z),(.82-y*.125,.006,.100),dark,.002)
 s.box('Paint',(0,2.03,-.02),(.74,.05,.76),green,.014);s.box('Rubber',(0,2.058,-.30),(.66,.008,.20),dark,.003)
 s.cushion('Fabric',(0,2.105,.03),(.60,.085,.58),lin(0x24634b),.022);s.cushion('Fabric',(0,2.50,.345),(.60,.09,.62),lin(0x24634b),.02,(-pi/2-.10,0,0))
 # Scoring tablet, microphone, bottle holder and parasol.
 s.box('Paint',(.02,2.46,-.44),(.52,.022,.24),green,.008,(.16,0,0));s.box('Plastic',(-.06,2.487,-.445),(.27,.012,.19),dark,.005,(.16,0,0));s.box('Screen',(-.06,2.496,-.447),(.245,.002,.165),lin(0x9fd2c0),0,(.16,0,0))
 s.bend('Metal',[(.24,2.46,-.40),(.25,2.66,-.38),(.17,2.80,-.30),(.10,2.80,-.25)],.005,dark,8,.1);s.rod('Rubber',(.10,2.80,-.25),(.055,2.80,-.22),.017,dark,12);bottle(s,.31,2.45,-.22,lin(0xd7e9ee),lin(0x2b6f9d))
 s.rod('Metal',(0,2.55,.44),(0,3.62,.40),.016,steel,12);rows=[];R=.84
 for i in range(8):
  t=i/7;rows.append([(R*t*cos(a)*(1-.035*(abs(sin(a*4)))*t),3.70-.36*t**1.7-.03*abs(sin(a*4))*t,.34+R*t*sin(a)*(1-.035*abs(sin(a*4))*t)-.10) for a in np.arange(48)*2*pi/48])
 m=rings(rows,W0,(8,3),green)
 for i in range(len(m.v)):
  k=int((i%48)/6)%2;m.c[i,:3]=cream if k else green
 s.put('Fabric',m);s.rod('Metal',(0,3.69,.24),(0,3.75,.24),.012,brass,10,.006)
 for a in np.arange(8)*pi/4:s.rod('Metal',(0,3.64,.24),(R*.97*cos(a),3.345,.24+R*.97*sin(a)),.0045,steel,6)
 s.save('Tower')
def bench():
 s=Set()
 # Two upholstered player seats with a shared side table and all the clutter of a changeover.
 for k,q in enumerate((-.72,.72)):
  for a in (-.52,.52):
   s.bend('Paint',[(q+a,.02,-.30),(q+a,.64,-.29),(q+a,.64,.27),(q+a,.02,.33)],.022,green,12,.09);s.box('Wood',(q+a,.668,-.01),(.062,.026,.50),wood,.010)
   for z in (-.30,.33):s.rod('Rubber',(q+a,0,z),(q+a,.03,z),.028,dark,12)
  for z in (-.26,.27):s.rod('Paint',(q-.52,.36,z),(q+.52,.36,z),.017,green)
  for i in range(7):s.box('Wood',(q,.385,-.255+i*.084),(1.02,.022,.066),wood,.006)
  s.cushion('Fabric',(q,.445,-.01),(.99,.095,.54),cream,.026,seams=3);s.cushion('Fabric',(q,.72,.275),(.99,.10,.44),cream,.022,(-pi/2-.16,0,0),3)
  s.bend('Paint',[(q-.52,.60,.27),(q-.50,.97,.345),(q+.50,.97,.345),(q+.52,.60,.27)],.017,green,10,.09)
  s.towel((q-.23+k*.50,.985,.345),.44,.36,.24,white,(green if k==0 else lin(0x4a2a6b)))
 bag(s,(-.68,.49,-.06),lin(0x1a3d30),brass,.10);bag(s,(1.02,.0,-.52),lin(0x2c2140),lin(0xd2ee3c),.06)
 s.box('Wood',(0,.43,0),(.30,.030,.44),wood,.012);s.box('Paint',(0,.21,0),(.24,.42,.36),green,.015)
 for i,(x,z,c) in enumerate(((-.07,-.10,0xd9ebf0),(.02,-.12,0xe58a2e),(.09,-.03,0xd9ebf0))):bottle(s,x,.445,z,lin(c),lin((0x2b6f9d,0x20262a,0x2b6f9d)[i]))
 for i in range(3):s.cushion('Terry',(.02,.462+i*.030,.12),(.24,.034,.17),[white,lin(0x4a2a6b),white][i],.004,seams=1)
 # Drinks fridge, spare rackets and a waste bin.
 s.box('Paint',(1.78,.42,.02),(.58,.84,.54),green,.028);s.box('Glass',(1.78,.45,-.256),(.44,.62,.012),lin(0x274b46),.004);s.box('Metal',(1.52,.45,-.275),(.016,.34,.016),steel,.006);s.box('Paint',(1.78,.855,.02),(.61,.03,.57),cream,.010)
 for y in (.26,.47):
  for x in range(5):bottle(s,1.62+x*.08,y,-.19,lin((0xd9ebf0,0xe58a2e,0xd9ebf0,0x8fd06a,0xd9ebf0)[x]))
 s.save('Bench')
def chair():
 s=Set()
 for q in (-1,1):
  s.bend('Paint',[(q*.25,.012,-.27),(q*.235,.43,-.21),(q*.235,.445,.17),(q*.225,.90,.285)],.0155,cream,12,.06);s.bend('Paint',[(q*.25,.012,.27),(q*.235,.44,.12)],.0155,cream,12);s.bend('Paint',[(q*.235,.46,-.17),(q*.262,.66,-.17),(q*.262,.67,.10),(q*.232,.68,.225)],.013,cream,10,.05);s.box('Wood',(q*.262,.682,-.03),(.045,.018,.25),wood,.007)
  for z in (-.27,.27):s.rod('Rubber',(q*.25,0,z),(q*.25,.022,z),.020,dark,10)
 for i in range(8):s.box('Wood',(0,.452,-.20+i*.055),(.47,.016,.044),wood,.005)
 for i in range(6):s.box('Wood',(0,.555+i*.062,.205+i*.0155),(.445,.046,.014),wood,.005,(.24,0,0))
 s.cushion('Fabric',(0,.482,-.015),(.44,.045,.41),green,.012);s.save('Chair')
def flowers():
 s=Set();s.box('Paint',(0,.235,0),(1.26,.47,.60),green,.018);s.box('Paint',(0,.465,0),(1.32,.045,.655),deep,.012);s.box('Rubber',(0,.482,0),(1.20,.03,.54),lin(0x3a2a1c),.004)
 for q in (-.42,0,.42):s.box('Paint',(q,.235,-.302),(.36,.34,.012),deep,.006)
 rng=np.random.default_rng(5);v=[];uv=[];f=[];c=[]
 def petal(p,d,n,w,l,col):
  a=len(v);side=np.cross(n,d);v.extend([p,p+d*l*.55+side*w*.5+n*.003,p+d*l,p+d*l*.55-side*w*.5+n*.003]);uv.extend([[.5,0],[1,.5],[.5,1],[0,.5]]);c.extend([[*(np.array(col)*k),1] for k in (.62,1,1.04,1)]);f.append([(a+i,a+i) for i in range(4)])
 def blade(p,dirn,w,l,col,curl,tip=.0,nseg=3):
  d=unit(dirn);side=unit(np.cross(d,[0,1,0])+1e-6);n=np.cross(side,d);a=len(v)
  for i in range(nseg+1):
   t=i/nseg;q=p+d*l*t+n*curl*l*t*t*-1;ww=w*(sin(pi*min(1,t*.86+.10))**.8)*(1-tip*t)
   for k in (-1,0,1):v.append(q+side*ww*k*.5+n*(.16*w*abs(k)));uv.append([k*.5+.5,t]);c.append([*(np.array(col)*(.62+.42*t)*(1-.12*(k==0))),1])
  for i in range(nseg):
   for k in range(2):g=[a+i*3+k,a+i*3+k+1,a+i*3+k+4,a+i*3+k+3];f.append([(x,x) for x in g])
 leafs=[lin(x) for x in (0x2f5a2a,0x3f7434,0x274d2b,0x547f3b)]
 for _ in range(250):
  x,z=rng.uniform(-.60,.60),rng.uniform(-.27,.27);h=.50+.20*rng.random()*(1-abs(z)/.5)*(1-(abs(x)/.7)**4);a=rng.uniform(0,2*pi);blade(np.array([x,h,z]),[cos(a),rng.uniform(-.1,.8),sin(a)],.052,rng.uniform(.07,.13),leafs[rng.integers(4)],rng.uniform(.1,.7),0,2)
 tones=[[lin(x) for x in t] for t in ((0x6b3fa0,0x8455b8),(0xf3f0f6,0xdcd2ea),(0xb591d6,0x9a6fc4),(0x4b2f8a,0x6446a8))]
 for _ in range(64):
  x,z=rng.uniform(-.58,.58),rng.uniform(-.28,.28);p=np.array([x,.62+.15*(1-abs(z)/.42)*(1-(abs(x)/.68)**4)+rng.uniform(-.035,.03),z]);t=tones[int((x+.6)*3.2+rng.random()*1.4)%4];r=rng.uniform(.040,.058)
  # Hydrangea-like heads made of small four-petal florets.
  for i in range(11):
   y=1-i/11*1.25;q=np.sqrt(max(0,1-y*y));a=i*2.39996;n=np.array([q*cos(a),y,q*sin(a)]);o=p+n*r;u=unit(np.cross(n,[.3,.9,.1]));w=np.cross(n,u)
   for k in range(4):b=k*pi/2+i;petal(o,unit(u*cos(b)+w*sin(b)+n*.3),n,.026,.026,t[i%2]*rng.uniform(.88,1.1))
 s.put('Leaf',Mesh(v,uv,f,np.zeros((len(v),len(names))),None,c));s.save('Flowers')
def camera():
 s=Set()
 for a in (.2,2.294,4.388):
  s.rod('Metal',(.05*sin(a),1.18,.05*cos(a)),(.33*sin(a),.55,.33*cos(a)),.019,dark,12);s.rod('Metal',(.30*sin(a),.60,.30*cos(a)),(.56*sin(a),.02,.56*cos(a)),.013,steel,10);s.rod('Rubber',(.56*sin(a),0,.56*cos(a)),(.56*sin(a),.035,.56*cos(a)),.024,dark,10);s.rod('Metal',(.29*sin(a),.62,.29*cos(a)),(0,.52,0),.008,steel,8)
 s.rod('Metal',(0,.48,0),(0,1.28,0),.028,steel,14);s.rod('Metal',(0,1.24,0),(0,1.40,0),.075,dark,20,.06);s.box('Metal',(0,1.43,.0),(.15,.05,.26),dark,.012)
 s.box('Plastic',(0,1.60,.10),(.20,.27,.46),lin(0x23282b),.022);s.box('Plastic',(0,1.62,.36),(.15,.18,.10),dark,.014);s.box('Plastic',(0,1.765,.06),(.05,.06,.30),dark,.014);s.box('Rubber',(-.108,1.60,.12),(.014,.17,.30),dark,.005)
 # Long box zoom typical of a broadcast position, with a matte box and tally light.
 s.box('Plastic',(0,1.61,-.36),(.225,.235,.50),lin(0x2c3236),.020);s.rod('Metal',(0,1.61,-.60),(0,1.61,-.66),.100,dark,28);s.rod('Glass',(0,1.61,-.66),(0,1.61,-.668),.086,lin(0x101a2c),28);s.box('Plastic',(0,1.735,-.66),(.25,.012,.14),dark,.004,(-.25,0,0));s.box('Screen',(0,1.80,-.02),(.022,.016,.012),lin(0xff3a24),.003)
 s.box('Plastic',(-.17,1.80,.20),(.13,.10,.11),dark,.012);s.box('Screen',(-.17,1.80,.257),(.105,.072,.003),lin(0x7fc8a4),0)
 for q in (-1,1):s.bend('Metal',[(q*.07,1.42,.12),(q*.13,1.36,.42),(q*.15,1.33,.66)],.011,steel,10,.08);s.rod('Rubber',(q*.146,1.335,.60),(q*.152,1.325,.74),.019,dark,12)
 s.bend('Rubber',[(0,1.50,.40),(.05,1.0,.52),(.10,.03,.50),(.45,.012,.9)],.009,dark,6,.2);s.save('Camera')
def seat():
 """Tip-up stadium seat, kept light because the stands use well over a thousand."""
 s=Set();rows=[]
 for y,z,w in ((.45,.10,.205),(.58,.155,.215),(.80,.205,.200),(.845,.212,.165)):rows.append([(x*w,y,z+.035*(abs(x))**2.4*-1) for x in np.linspace(-1,1,5)])
 m=rings(rows,W0,(1,1),[lin(0x1b5641)]*5,False);s.put('Seat',m);rows=[[(x*w,y+.018*abs(x)**3,z) for x in np.linspace(-1,1,5)] for z,y,w in ((.105,.452,.195),(-.06,.430,.205),(-.235,.452,.190),(-.250,.436,.180))];s.put('Seat',rings(rows,W0,(1,1),lin(0x1b5641),False))
 for q in (-1,1):s.box('Seat',(q*.243,.36,.03),(.022,.34,.045),lin(0x20282a),0);s.box('Seat',(q*.243,.60,-.02),(.034,.024,.26),lin(0x20282a),0)
 s.save('Seat')
def lights():
 s=Set();s.box('Metal',(0,0,.10),(3.3,.10,.10),steel,.01);s.box('Metal',(0,.42,.10),(3.3,.08,.08),steel,.01)
 for x in np.linspace(-1.45,1.45,6):
  for y in (.02,.44):s.box('Metal',(x,y,-.02),(.43,.34,.16),lin(0x2c3336),.03,(.28,0,0));s.box('Lamp',(x,y-.022,-.103),(.38,.29,.012),lin(0xfdfdf6),0,(.28,0,0))
 for x in (-1.2,1.2):s.rod('Metal',(x,-.85,.14),(x,.5,.12),.045,steel,12)
 s.save('Lights')
def speaker():
 s=Set()
 for i in range(5):s.box('Plastic',(0,-i*.205,.02*i*i*.5),(.62,.19,.34),dark,.014,(.05*i,0,0));s.box('Metal',(0,-i*.205,-.172+.02*i*i*.5),(.57,.155,.006),lin(0x3a4144),0,(.05*i,0,0))
 s.rod('Metal',(0,.09,0),(0,.7,0),.02,steel,8);s.save('Speaker')
def clock():
 """Serve clock on a low plinth. The digits are drawn by the game."""
 s=Set();s.box('Paint',(0,.40,0),(.98,.72,.16),deep,.025);s.box('Metal',(0,.40,-.083),(.90,.62,.006),brass,.004);s.box('Glass',(0,.40,-.088),(.88,.60,.006),lin(0x05090a),.002)
 for q in (-.36,.36):s.box('Paint',(q,.03,0),(.10,.06,.36),deep,.012)
 s.save('Clock')
if __name__=='__main__':
 for fn in (tower,bench,chair,flowers,camera,seat,lights,speaker,clock):fn()
