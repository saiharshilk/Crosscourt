"""Spectators, officials and ball crew, baked from full characters onto light meshes.

Each figure is dressed and posed at full detail, wrapped in a single surface,
reduced, then receives colour and ambient occlusion from the detailed version.
"""
import bpy,sys,tempfile
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from human import *
from math import sin,cos,pi
bpy.ops.wm.read_factory_settings(use_empty=True)
rgb=lambda c:np.array([(c>>16)/255,((c>>8)&255)/255,(c&255)/255])
def step(a,b,x):t=np.clip((x-a)/(b-a),0,1);return t*t*(3-2*t)
B=lambda p:np.stack([p[:,0],-p[:,2],p[:,1]],1)
G=lambda p:np.stack([p[:,0],p[:,2],-p[:,1]],1)
bones=rig['bones'];order=[]
def visit(n):
 if n in order:return
 if bones[n]['parent']:visit(bones[n]['parent'])
 order.append(n)
for n in bones:visit(n)
FULL=np.zeros((len(WEIGHTS),len(order)))
for n,p in json.load(open(base/'default_weights.mhw'))['weights'].items():
 for i,w in p:FULL[i,order.index(n)]+=w
FULL/=np.maximum(1e-9,FULL.sum(1,keepdims=True))
def rod(axis,a):
 x,y,z=unit(np.array(axis,float));K=np.array([[0,-z,y],[z,0,-x],[-y,x,0]]);return np.eye(3)+sin(a)*K+(1-cos(a))*K@K
def align(a,b):
 a,b=unit(a),unit(b);v=np.cross(a,b);c=a@b
 return np.eye(3) if np.linalg.norm(v)<1e-6 else rod(v,np.arctan2(np.linalg.norm(v),c))
class Figure:
 def __init__(s,b):s.b=b;s.turn={};s.reach={}
 def solve(s):
  """Hierarchical transforms, with optional two-bone reach for arms and legs."""
  R={};T={};j=s.b.joints
  def at(n,p):return R[n]@p+T[n]
  for n in order:
   par=bones[n]['parent'];h=j[n];Rp,Tp=(R[par],T[par]) if par else (np.eye(3),np.zeros(3));pos=Rp@h+Tp;r=Rp
   if n in s.turn:r=s.turn[n]@r
   for key,(first,second,end) in dict(arm=('upperarm01','lowerarm01','wrist'),leg=('upperleg01','lowerleg01','foot')).items():
    for q in 'LR':
     if (key,q) not in s.reach:continue
     goal,pole=s.reach[(key,q)];a,m,e=[j[x+'.'+q] for x in (first,second,end)];l1,l2=np.linalg.norm(m-a),np.linalg.norm(e-m)
     if n==first+'.'+q:
      d=np.array(goal)-pos;D=np.clip(np.linalg.norm(d),abs(l1-l2)+.02,l1+l2-.004);u=unit(d);pp=np.array(pole,float);pp=unit(pp-u*(pp@u));c=(l1*l1+D*D-l2*l2)/(2*l1*D);elbow=u*c*l1+pp*np.sqrt(max(0,1-c*c))*l1
      r=align(Rp@(m-a),elbow)@Rp
     if n==second+'.'+q:
      d=np.array(goal)-pos;r=align(Rp@(e-m),d)@Rp
   R[n]=r;T[n]=pos-r@h
  s.M=np.stack([np.hstack([R[n],T[n][:,None]]) for n in order]);return s
 def pose(s,v,w):
  M=np.tensordot(w,s.M,1);return np.einsum('nij,nj->ni',M,np.hstack([v,np.ones((len(v),1))]))
def picture(name,edit=None):
 key=name+str(id(edit)) if edit else name
 im=bpy.data.images.load(str(kit/name));w,h=im.size;a=np.empty(w*h*4,'f');im.pixels.foreach_get(a);a=a.reshape(h,w,4)
 if edit:a=edit(a.copy())
 bpy.data.images.remove(im);q=bpy.data.images.new(key[:50],w,h,alpha=True);q.pixels.foreach_set(np.float32(a).ravel());return q
def surface(image=None,color=None):
 m=bpy.data.materials.new('s');m.use_nodes=True;t=m.node_tree;t.nodes.clear();o=t.nodes.new('ShaderNodeOutputMaterial');e=t.nodes.new('ShaderNodeEmission');t.links.new(e.outputs[0],o.inputs[0])
 if image is not None:x=t.nodes.new('ShaderNodeTexImage');x.image=image;t.links.new(x.outputs[0],e.inputs[0])
 else:e.inputs[0].default_value=[*(rgb(color)**2.2),1]
 return m
def add(v,uv,faces,mat):
 me=bpy.data.meshes.new('part');me.from_pydata(B(v).tolist(),[],[[i for i,_ in f] for f in faces]);l=me.uv_layers.new(name='UV');l.data.foreach_set('uv',np.float32([uv[j] for f in faces for _,j in f]).ravel());me.materials.append(mat)
 me.polygons.foreach_set('use_smooth',[True]*len(me.polygons));o=bpy.data.objects.new('part',me);bpy.context.collection.objects.link(o);return o
def solid(v,faces,color):return add(np.array(v,float),np.zeros((1,2)),[[(i,0) for i in f] for f in faces],surface(color=color))
MALE='macrodetails/universal-male-young-averagemuscle-averageweight';FEMALE='macrodetails/universal-female-young-averagemuscle-averageweight'
def folk(sex,race,age='young',w='average',m='average'):
 r=[('macrodetails/%s-%s-%s'%(race,sex,age),1),('macrodetails/universal-%s-%s-%smuscle-%sweight'%(sex,age,m,w),.8)]
 if sex=='female':r.append(('breast/female-young-averagemuscle-averageweight-maxcup-averagefirmness',.28))
 return r
# Name, build, skin, hair and colour, outfit, upper and lower dye, pose, height, extra.
FANS=[
 ('male','caucasian','young','skin_young_caucasian_male.jpg','short02',0x4a3424,'male_casualsuit06',0xe9eef0,0xc4b795,'lap',1.80,'glasses'),
 ('female','caucasian','young','skin_young_caucasian_female.jpg','ponytail01',0x8a6236,'female_casualsuit01',0xd98a72,0xd9d4c6,'clap',1.69,''),
 ('male','african','young','skin_young_african_male.jpg','',0x17120f,'male_casualsuit04',0xd9ad4a,0x5b5a50,'clap',1.82,''),
 ('female','caucasian','old','skin_middleage_caucasian_female.jpg','bob01',0xb9b2a4,'female_casualsuit01',0xf4f1e6,0x7b8fa8,'lap',1.66,'hat'),
 ('male','caucasian','old','skin_old_caucasian_male.jpg','short04',0xb7b5b0,'male_casualsuit01',0xe4ebef,0xc9b890,'fold',1.76,'hat'),
 ('female','asian','young','skin_young_asian_female.jpg','long01',0x1a1413,'toigo_halter_dress_midi',0x5d8ac0,0x5d8ac0,'phone',1.63,''),
 ('male','asian','young','skin_young_asian_male.jpg','short02',0x181414,'male_casualsuit02',0x2c4672,0xd6cdb6,'lean',1.74,''),
 ('female','african','young','skin_young_african_female.jpg','bob01',0x120d0c,'female_casualsuit02',0xf3efe4,0x4d6fa0,'clap',1.68,'glasses'),
 ('male','caucasian','young','skin_middleage_caucasian_male.jpg','short01',0x6b4a2e,'male_casualsuit01',0xf1f2f0,0x8b8f86,'lean',1.79,'hat'),
 ('female','caucasian','young','skin_young_caucasian_female.jpg','long01',0xc79a55,'toigo_halter_dress_midi',0xf0e6d8,0xf0e6d8,'relaxed',1.70,'glasses'),
 ('male','african','old','skin_young_african_male.jpg','',0x2a2624,'male_casualsuit05',0x9aa27c,0xcfc5ab,'relaxed',1.77,'hat'),
 ('male','caucasian','young','skin_young_caucasian_male.jpg','short04',0x8c5a2c,'male_casualsuit04',0x3f7f63,0xcabd9c,'phone',1.78,'cap'),
 ('female','asian','young','skin_young_asian_female.jpg','ponytail01',0x1c1513,'female_casualsuit02',0x8fc2ad,0xe8e6de,'lap',1.62,'hat'),
 ('male','asian','old','skin_young_asian_male.jpg','short04',0x55504c,'male_casualsuit06',0xa8483f,0xb8ab8f,'fold',1.72,''),
 ('female','african','young','skin_young_african_female.jpg','ponytail01',0x150f0e,'female_casualsuit01',0x9cc3b4,0xe6e0d2,'relaxed',1.71,''),
 ('male','caucasian','young','skin_young_caucasian_male.jpg','short02',0x2c211b,'male_casualsuit05',0x6f9ab8,0xdad3c0,'clap',1.83,'glasses')]
NAVY,CREAM,GREEN=0x1f2c49,0xeae4d2,0x174a36
CREW=[('Umpire','male','caucasian','young','skin_middleage_caucasian_male.jpg','short04',0x6d655c,'male_casualsuit01',NAVY,CREAM,'throne',1.80,''),
 ('Judge','female','caucasian','young','skin_young_caucasian_female.jpg','ponytail01',0x5b3c25,'female_casualsuit01',NAVY,CREAM,'ready',1.72,''),
 ('Line','male','african','young','skin_young_african_male.jpg','',0x17120f,'male_casualsuit04',NAVY,CREAM,'stand',1.82,'cap'),
 ('Seated','male','caucasian','young','skin_young_caucasian_male.jpg','short02',0x5a3d28,'male_casualsuit04',NAVY,CREAM,'lap',1.78,'cap'),
 ('BallKneel','male','asian','young','skin_young_asian_male.jpg','short02',0x171313,'male_casualsuit04',GREEN,0x26324a,'kneel',1.66,'cap'),
 ('BallStand','female','caucasian','young','skin_young_caucasian_female.jpg','ponytail01',0xa97a45,'female_casualsuit01',GREEN,0x26324a,'stand',1.63,'cap'),
 ('Operator','male','caucasian','young','skin_middleage_caucasian_male.jpg','short01',0x33261e,'male_casualsuit06',0x2a2d31,0x3c4148,'film',1.80,'')]
def dress(sex,race,age,skin,hair,tone,outfit,top,low,pose,height,extra,seed):
 rng=np.random.default_rng(seed);b=Body(folk(sex,race,age),height*1.0);j=b.joints;f=Figure(b);seat=.445;hip=j['upperleg01.L'][1];parts=[]
 X=(1,0,0);drop=0;sit=pose in('lap','clap','fold','phone','lean','relaxed','throne');lean=dict(lap=.05,clap=.16,fold=-.02,phone=.10,lean=.52,relaxed=-.10,throne=.04,ready=.62,kneel=.42,film=.10).get(pose,0)
 f.turn['root']=rod(X,0)
 for n in ('spine04','spine03','spine02'):f.turn[n]=rod(X,-lean/3)
 look=rng.uniform(-.32,.32);f.turn['neck02']=rod((0,1,0),look*.5)@rod(X,lean*.45);f.turn['head']=rod((0,1,0),look*.5)@rod(X,lean*.35)
 f.solve();P=lambda n:(lambda i:f.M[i,:,:3]@j[n]+f.M[i,:,3])(order.index(n))
 sh={q:P('upperarm01.'+q) for q in 'LR'};mid=(sh['L']+sh['R'])/2;side=dict(L=-1,R=1);foot=j['foot.L'][1]
 if sit:
  drop=hip-(seat+.085);spread=rng.uniform(.10,.2) if sex=='male' else .085
  for q in 'LR':f.reach[('leg',q)]=((side[q]*spread,drop+foot+(.0 if pose!='throne' else -.02),-.43-(.10 if pose=='relaxed' and q=='R' else 0)),(side[q]*.25,.4,-1))
 kn=drop+seat+.13
 for q in 'LR':
  z=side[q];A=f.reach
  if pose in('lap','throne'):A[('arm',q)]=((z*.085,kn+.045,-.33),(z*1,-.5,.35))
  elif pose=='clap':A[('arm',q)]=((z*.030,mid[1]-.16,mid[2]-.33),(z*1,-1,.1))
  elif pose=='fold':A[('arm',q)]=((-z*.10,mid[1]-.27,mid[2]-.215-.03*(z>0)),(z*1,-.7,-.2))
  elif pose=='phone':A[('arm',q)]=((z*.045,mid[1]-.02,mid[2]-.36),(z*1,-1,0))
  elif pose=='lean':A[('arm',q)]=((z*.045,kn+.075,-.52),(z*1,-.6,-.2))
  elif pose=='relaxed':A[('arm',q)]=((z*.17,kn+.05,-.24),(z*1,-.4,.6))
  elif pose=='stand':A[('arm',q)]=((z*.035,mid[1]-.52,.135),(z*1,-.1,.7))
  elif pose=='ready':A[('arm',q)]=((z*.20,.615,-.34),(z*1,.1,.35));A[('leg',q)]=((z*.30,foot,0),(z*.35,0,-1))
  elif pose=='film':A[('arm',q)]=((z*.13,1.50 if z>0 else 1.42,-.37),(z*1,-1,.2))
 if pose in('ready',):f.turn['root']=rod(X,-.18);drop=.16;f.reach={k:((g[0],g[1]+(drop if k[0]=='leg' else .16),g[2]),p) for k,(g,p) in f.reach.items()}
 if pose=='kneel':
  drop=hip-.47;f.reach[('leg','L')]=((-.13,drop+foot,-.30),(-.1,.3,-1));f.reach[('leg','R')]=((.13,drop+.075,.36),(.1,-.7,-1));f.turn['foot.R']=rod(X,1.1)
  for q in 'LR':f.reach[('arm',q)]=((side[q]*.13,drop+.50,-.43),(side[q]*1,-.4,.2))
 f.solve();shift=np.array([0,-drop,0])
 # Skin is hidden under clothing, so only visible faces remain.
 full=FULL.copy();v=f.pose(b.v,full)+shift
 def visible(fc):
  p=b.v[[i for i,_ in fc]].mean(0);gown='dress' in outfit
  if p[1]>j['neck01'][1]-(.11 if gown else .05) or abs(p[0])>(.15 if gown else .215):return True
  return .05<p[1]<(.34 if gown else .47 if outfit=='female_casualsuit02' else 0)*height
 parts.append(add(v,UV,[q for q in GROUPS['body'] if visible(q)],surface(picture(skin))))
 def wear(name,mat,offset=0,edit=None):
  q,uv,fs,(r,w)=fit(b.raw,name);p=b.space(q);ww=(full[r]*w[:,:,None]).sum(1);ww=np.clip(ww,0,None);ww/=np.maximum(1e-9,ww.sum(1,keepdims=True))
  if edit is not None:p=edit(p)
  o=f.pose(p,ww)+shift;parts.append(add(o,uv,fs,mat));return p,uv,fs
 q,uv,fs,_=fit(b.raw,'outfit_'+outfit);yy=b.space(q)[:,1];wa=j['spine04'][1]-.01;hi=[uv[k] for fc in fs for i,k in fc if yy[i]>wa+.09];
 T,L=rgb(top),rgb(low)
 def dye(a):
  # Garment patterns keep tops above v=0.6 except in the shirt and waistcoat layouts.
  h,w=a.shape[:2];l=np.clip(a[:,:,:3].mean(2),0,.80)/.80;y=np.arange(h)[:,None]/h;x=np.arange(w)[None]/w;up_=np.broadcast_to(y>.585,l.shape)
  if outfit=='male_casualsuit01':up_=~((x>.35)&(x<.72))
  if outfit=='male_casualsuit02':up_=np.broadcast_to((y>.585)|(x>.72),l.shape)
  if outfit=='male_casualsuit05':up_=np.broadcast_to((y>.44)|(x>.63),l.shape)
  if outfit.startswith('female'):up_=np.broadcast_to((y>.58)|((x>.72)&(y<.46)&(y>.14)),l.shape)
  if 'dress' in outfit:up_=np.ones_like(l,bool)
  a[:,:,:3]=np.where(up_[...,None],T*(.45+.55*l[...,None]),L*(.35+.65*l[...,None]));a[:,:,3]=1;return a
 wear('outfit_'+outfit,surface(picture('outfit_'+outfit+'_dye.jpg',dye)))
 # Cards are cut to their opaque faces, since a colour bake cannot see through alpha.
 def cards(name,texture,mat,edge):
  q,uv,fs,(r,w)=fit(b.raw,name);im=bpy.data.images.load(str(kit/texture));W,H=im.size;a=np.empty(W*H*4,'f');im.pixels.foreach_get(a);a=a.reshape(H,W,4)[:,:,3];bpy.data.images.remove(im)
  def solid_(f):
   c=uv[[k for _,k in f]].mean(0);return a[int(np.clip(c[1],0,.999)*H),int(np.clip(c[0],0,.999)*W)]>edge
  fs=[f for f in fs if solid_(f)];p=b.space(q);ww=(full[r]*w[:,:,None]).sum(1);ww=np.clip(ww,0,None);ww/=np.maximum(1e-9,ww.sum(1,keepdims=True));p=p+[0,0,-.0012 if 'brow' in name else 0];parts.append(add(f.pose(p,ww)+shift,uv,fs,mat))
 cards('eyes_high-poly','eyes_brown.png',surface(picture('eyes_brown.png')),.5)
 cards('eyebrows_eyebrow001','eyebrows_eyebrow001.png',surface(color=0x2a1e18 if race!='caucasian' or tone<0x700000 else 0x6b5238),.45)
 if True:
  wear('shoes_shoes05',surface(color=0xe8e7e1 if rng.random()<.7 or sex=='female' else 0x3a3532))
 if hair:
  c=rgb(tone)
  def dyehair(a):
   al=a[:,:,3:]>.15;l=a[:,:,:3].mean(2,keepdims=True);m=l[al].mean() if al.any() else .3;a[:,:,:3]=np.where(al,np.clip(c*(.35+.75*l/max(m,.02)),0,1),c*.8);a[:,:,3]=1;return a
  cards('hair_'+hair,'hair_'+hair+'.png',surface(picture('hair_'+hair+'.png',dyehair)),.35)
 hb=FULL[:,order.index('head')];head=b.v[:BODY];hw=np.zeros((1,len(order)));hw[0,order.index('head')]=1;top_=head[:,1].max();fc=np.array([0,top_-.115,head[np.abs(head[:,1]-(top_-.115))<.012][:,2].min()])
 def fixed(vv,ff,col):vv=np.array(vv,float);parts.append(solid(f.pose(vv,np.repeat(hw,len(vv),0))+shift,ff,col))
 if extra=='glasses':
  for z in (-1,1):
   e=j['eye.'+('R' if z>0 else 'L')]+[0,0,-.026];ring=[(e[0]+.0245*cos(a),e[1]+.019*sin(a),e[2]+.010*abs(cos(a))*(cos(a)*z>0)) for a in np.arange(12)*pi/6];fixed(ring+[(x,y,z_+.012) for x,y,z_ in ring],[list(range(12)),list(range(23,11,-1))]+[[i,i+12,(i+1)%12+12,(i+1)%12] for i in range(12)],0x14161a)
 if extra=='hat':wear('hat_fedora01',surface(picture('outfit_fedora01.jpg',lambda a:np.dstack([np.clip(rgb(0xe9dcc0)*(.55+.9*a[:,:,:3].mean(2,keepdims=True)),0,1),np.ones(a.shape[:2])]))))
 if extra=='cap':
  c0=np.array([0,top_-.105,head[head[:,1]>top_-.1][:,2].mean()]);rx,rz=.090,.112;rows=[]
  for t in np.linspace(0,1,9):
   a=t*pi/2;rows.append([(c0[0]+rx*cos(a)**.7*cos(q),c0[1]+.018+.112*sin(a),c0[2]+rz*cos(a)**.7*sin(q)) for q in np.arange(24)*pi/12])
  vv=[p for r_ in rows for p in r_];ff=[[r_*24+k,r_*24+(k+1)%24,(r_+1)*24+(k+1)%24,(r_+1)*24+k] for r_ in range(8) for k in range(24)];col=top if sex=='male' else 0xf2f1ec;fixed(vv,ff,col)
  bill=[];n=13
  for r_ in range(2):
   for k in range(n):
    a=-pi/2+(k/(n-1)-.5)*2.1;s_=1.0 if r_==0 else 1.0+.62*cos((k/(n-1)-.5)*2.6);bill.append((c0[0]+rx*cos(a)*(1+.0*r_),c0[1]+.020-.018*r_*1.-.012*(abs(k/(n-1)-.5)*2)**2,c0[2]+rz*sin(a)*s_))
  bill+=[(x,y-.007,z) for x,y,z in bill];ff=[[k,k+1,n+k+1,n+k] for k in range(n-1)]+[[2*n+k+1,2*n+k,3*n+k,3*n+k+1] for k in range(n-1)]+[[n+k,n+k+1,3*n+k+1,3*n+k] for k in range(n-1)];fixed(bill,ff,col)
 if pose=='phone':
  h=np.array([0,mid[1]+.055,mid[2]-.40])+shift;parts.append(solid([(x*.036+h[0],y*.075+h[1],z*.006+h[2]) for x in(-1,1) for y in(-1,1) for z in(-1,1)],[[0,1,3,2],[4,6,7,5],[0,4,5,1],[2,3,7,6],[0,2,6,4],[1,5,7,3]],0x15171b))
 return parts
def unpack(o):
 me=o.data;v=np.empty(len(me.vertices)*3,'f');me.vertices.foreach_get('co',v);me.calc_loop_triangles();uv=me.uv_layers[0].data;ix={};pi_=[];u=[];tri=[]
 for t in me.loop_triangles:
  for l in t.loops:
   k=(me.loops[l].vertex_index,round(uv[l].uv[0],5),round(uv[l].uv[1],5))
   if k not in ix:ix[k]=len(pi_);pi_.append(k[0]);u.append([k[1],1-k[2]])
   tri.append(ix[k])
 nn=np.array([p.normal[:] for p in me.vertices]);return dict(p=G(v.reshape(-1,3))[pi_],n=G(nn)[pi_],u=np.array(u),t=np.array(tri))
def bake(parts,tris,size,voxel,path,samples=24):
 """Wrap, reduce and transfer colour with occlusion. Returns position, normal, uv and triangles."""
 bpy.ops.object.select_all(action='DESELECT')
 for o in parts:o.select_set(True)
 bpy.context.view_layer.objects.active=parts[0];bpy.ops.object.duplicate();dup=list(bpy.context.selected_objects);bpy.context.view_layer.objects.active=dup[0];bpy.ops.object.join();low=bpy.context.view_layer.objects.active
 for q in parts:bpy.context.view_layer.objects.active=q
 bpy.context.view_layer.objects.active=parts[0];bpy.ops.object.select_all(action='DESELECT')
 for o in parts:o.select_set(True)
 bpy.ops.object.join();high=bpy.context.view_layer.objects.active
 low.data.materials.clear();sol=low.modifiers.new('t','SOLIDIFY');sol.thickness=voxel*1.3;sol.offset=-.6
 r=low.modifiers.new('r','REMESH');r.mode='VOXEL';r.voxel_size=voxel;r.use_smooth_shade=True;bpy.context.view_layer.objects.active=low;bpy.ops.object.select_all(action='DESELECT');low.select_set(True)
 bpy.ops.object.modifier_apply(modifier='t');bpy.ops.object.modifier_apply(modifier='r');n=sum(len(p.vertices)-2 for p in low.data.polygons)
 # Drop sealed interior surfaces, which would waste most of the budget.
 bpy.ops.object.mode_set(mode='EDIT');bpy.ops.mesh.select_all(action='SELECT');bpy.ops.mesh.separate(type='LOOSE');bpy.ops.object.mode_set(mode='OBJECT');bits=sorted(bpy.context.selected_objects,key=lambda o:-max(o.dimensions)*len(o.data.vertices)**.5);low=bits[0]
 for o in bits[1:]:bpy.data.objects.remove(o)
 bpy.context.view_layer.objects.active=low;n=sum(len(p.vertices)-2 for p in low.data.polygons)
 d=low.modifiers.new('d','DECIMATE');d.ratio=min(1,tris/n);bpy.ops.object.modifier_apply(modifier='d')
 bpy.ops.object.mode_set(mode='EDIT');bpy.ops.mesh.select_all(action='SELECT');bpy.ops.uv.smart_project(angle_limit=1.25,island_margin=.006,area_weight=.2);bpy.ops.object.mode_set(mode='OBJECT')
 im=bpy.data.images.new('tile',size,size,alpha=False);mat=bpy.data.materials.new('low');mat.use_nodes=True;x=mat.node_tree.nodes.new('ShaderNodeTexImage');x.image=im;mat.node_tree.nodes.active=x;low.data.materials.append(mat)
 sc=bpy.context.scene;sc.render.engine='CYCLES';sc.cycles.device='CPU'
 if sc.world is None:sc.world=bpy.data.worlds.new('w')
 sc.world.light_settings.distance=.5;high.select_set(True);low.select_set(True);bpy.context.view_layer.objects.active=low;out=[]
 for kind,s in (('EMIT',4),('AO',samples)):
  sc.cycles.samples=s;bpy.ops.object.bake(type=kind,use_selected_to_active=True,cage_extrusion=voxel*3,max_ray_distance=voxel*9,margin=6);a=np.empty(size*size*4,'f');im.pixels.foreach_get(a);out.append(a.reshape(size,size,4)[::-1,:,:3].copy())
 col=out[0]*(.38+.62*np.clip(out[1]*1.15,0,1));m=unpack(low);np.savez_compressed(path,c=np.uint8(np.clip(col,0,1)*255),**m);pi_,tri=m['p'],m['t'];print(path.name,len(pi_),len(tri)//3,flush=True)
 if size<1000:
  # The upper deck reuses the same atlas tile with a third of the triangles.
  bpy.ops.object.select_all(action='DESELECT');low.select_set(True);bpy.context.view_layer.objects.active=low;d=low.modifiers.new('far','DECIMATE');d.ratio=.36;bpy.ops.object.modifier_apply(modifier='far');np.savez_compressed(str(path)[:-4]+'Far.npz',**unpack(low))
 for o in list(bpy.data.objects):bpy.data.objects.remove(o)
 for c in (bpy.data.meshes,bpy.data.images,bpy.data.materials):
  for q in list(c):c.remove(q)
tmp=Path(next((a.split('=')[1] for a in sys.argv if a.startswith('--cache=')),tempfile.mkdtemp()))
part=next((a.split('=')[1].split('/') for a in sys.argv if a.startswith('--part=')),('0','1'));which=lambda i:i%int(part[1])==int(part[0])
jobs=[('Fan%d'%i,s,720,512,.013) for i,s in enumerate(FANS)]+[(s[0],s[1:],5200,1024,.0085) for s in CREW]
if '--pack' not in sys.argv:
 for i,(n,s,t,z,v) in enumerate(jobs):
  if which(i):bake(dress(*s,seed=i*7+3),t,z,v,tmp/(n+'.npz'))
if part[1]=='1' or '--pack' in sys.argv:
 for title,cols,rows,group in (('Crowd',4,4,jobs[:16]),('Crew',4,2,jobs[16:])):
  z=group[0][3];atlas=np.zeros((rows*z,cols*z,3),'f')
  for k,(n,*_) in enumerate(group):
   d=np.load(tmp/(n+'.npz'));x,y=k%cols,k//cols;atlas[y*z:(y+1)*z,x*z:(x+1)*z]=d['c']/255.;
   for f in [n]+([n+'Far'] if title=='Crowd' else []):m=np.load(tmp/(f+'.npz'));write(assets/(f+'.mesh'),[(title,m['p'],m['n'],(m['u']+[x,y])/[cols,rows],np.ones((len(m['p']),4)),None,m['t'])])
  a=np.ones((rows*z,cols*z,4),'f');a[:,:,:3]=atlas;im=bpy.data.images.new(title,cols*z,rows*z,alpha=False);im.pixels.foreach_set(a[::-1].ravel());im.filepath_raw=str(assets/(title+'.jpg'));im.file_format='JPEG';im.save(quality=90)
