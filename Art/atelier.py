"""Blender bake. Game space uses metres, Y up, looking down -Z."""
import bpy,sys,struct,math,random,bmesh
from pathlib import Path
sys.path.insert(0,str(Path(__file__).parent))
from body import *
from math import sin,cos,pi
from collections import defaultdict
from mathutils import Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
random.seed(41)
players_only="--players-only" in sys.argv
assets=art.parent/'Assets'
def unit(x):return x/max(1e-7,np.linalg.norm(x))
def label(name):
 side=name[-2:]
 for key,new in [('upperarm01','Deltoid'),('upperarm02','Bicep'),('lowerarm01','Elbow'),('lowerarm02','Forearm'),('upperleg','Thigh'),('lowerleg','Shin'),('toe','Foot'),('foot','Foot'),('finger','Hand'),('metacarpal','Hand'),('wrist','Hand')]:
  if name.startswith(key):return new+side
 if name.startswith(('breast','shoulder','clavicle')):return 'Chest'
 return {'spine05':'Hips','spine04':'Lumbar','spine03':'Waist','spine02':'Ribs','spine01':'Chest','root':'Hips','neck01':'Neck','neck02':'Neck','neck03':'Neck'}.get(name,'Hips' if name.startswith('pelvis') else 'Head')
names=['Hips','Lumbar','Waist','Ribs','Chest','Neck','Head']+[k+'.'+s for s in ['L','R'] for k in ['Thigh','Shin','Foot','Deltoid','Bicep','Elbow','Forearm','Hand']]
def build(other):
 global vs,fs,ws,cs,ts
 v,faces,j,raw=body(other)
 # Shape the torso and the clothing guide together, tapering into the neck and arms.
 x,y,z=v.T
 trunk=np.clip((.31-np.abs(x))/.105,0,1)
 chest=trunk*np.exp(-((y-1.405)/.139)**2)
 # Keep the shoulder blades over the hips and taper the rib cage.
 x*=1+(.065 if other else .083)*chest
 z-=.022*chest*np.clip(z/.075,0,1)
 # Sculpt along each bone in rest space, including the sleeve guide.
 # Preserve joint centres and the finger wrap. A modest dominant-arm bias
 # gives the racket forearm a slightly fuller extensor profile.
 for side in ('L','R'):
  strength=(.76 if other else 1.)*(1. if side=='R' else .85)
  for start,end,peaks in [
    ('upperarm01','lowerarm01',[(.14,.22,.105),(.56,.26,.16)]),
    ('lowerarm01','wrist',[(.29,.26,.19),(.66,.25,.055)])]:
   a,b=[j[key+'.'+side] for key in (start,end)]
   axis=b-a
   t=((v-a)@axis)/(axis@axis)
   radial=v-a-t[:,None]*axis
   radius=np.linalg.norm(radial,axis=1)
   mask=np.clip((.123-radius)/.043,0,1)
   profile=sum(gain*np.exp(-((t-center)/width)**2) for center,width,gain in peaks)
   v+=radial*(mask*strength*profile)[:,None]
 z-=.012*chest*np.clip(-z/.09,0,1)
 z-=.019*trunk*np.exp(-((y-.99)/.108)**2)*np.clip(z/.11,0,1)
 weights=[defaultdict(float) for _ in v]
 for bone,pairs in raw.items():
  for i,w in pairs:weights[i][label(bone)]+=w
 joints=[j[k] for k in ['spine05','neck01','head']]
 for s in ['L','R']:
  joints.extend([j[k+'.'+s] for k in ['upperleg01','lowerleg01','foot','upperarm01','lowerarm01','wrist','finger3-1']])
 vs=[];fs=[];ws=[];cs=[];ts=[]
 def vert(p,w,c,t=0,shade=1.):
  vs.append(p);ws.append({w:1} if isinstance(w,str) else w)
  cs.append([min(255,max(0,int(((c>>b)&255)*shade))) for b in [16,8,0]]+[255])
  ts.append(t)
  return len(vs)-1
 def sweep(rows,w,c,t=0):
  last=None
  for row in rows:
   now=[vert(p,w,c,t) for p in row]
   if last:
    for i in range(len(row)):fs.append([last[i-1],last[i],now[i],now[i-1]])
   last=now
 def cord(a,b,r,w,c,n=6):
  a,b=np.array(a),np.array(b);u=unit(b-a)
  q=unit(np.cross(u,[0,0,1] if abs(u[2])<.9 else [1,0,0]));k=np.cross(u,q)
  sweep([[p+r*(cos(i*pi*2/n)*q+sin(i*pi*2/n)*k) for i in range(n)] for p in [a,b]],w,c)
 skin=0x864b35 if other else 0xc88360
 hair=0x1b1314 if other else 0x35201a
 trim=0x423157 if other else 0x184433
 fabric=0xecebe3 if other else 0xe8e8e2
 # Curl distal fingers into a relaxed grip, around a transverse axis through the palm.
 original=v.copy()
 for s,sign in [('L',-1),('R',1)]:
  origin=j['finger3-1.'+s]
  along=unit(origin-j['wrist.'+s])
  side=unit(j['finger5-1.'+s]-j['finger2-1.'+s])
  along=unit(along-side*np.dot(side,along))
  normal=unit(np.cross(side,along))*-sign
  if normal[0]*sign>0:normal*=-1
  # Map each ray from the knuckle to its fingertip onto the grip.
  # Bone weights blend the webbing into the undecorated hand mesh.
  for finger in range(1,6):
   keys=['finger%d-%d.%s'%(finger,k,s) for k in [1,2,3]]
   a,b,c=[j[k] for k in keys]
   d=unit(c-a)
   transverse=unit(side-d*np.dot(d,side))
   inward=unit(np.cross(transverse,d))*-sign
   if np.dot(inward,normal)<0:inward=-inward
   strength=defaultdict(float)
   for key in keys:
    for i,w in raw[key]:strength[i]+=w
   for idx,w in strength.items():
    p=original[idx]
    if finger==1:
     # Fold the thumb over the outside of the index finger.
     t=np.clip((p-a)@d/np.linalg.norm(c-a),0,1.23)
     v[idx]+=w*(along*.023+side*.032-normal*.005)*t*t
     continue
    length=(p-a)@d
    if length<=0:continue
    progress=min(1.,length/(np.linalg.norm(c-a)+.018))
    angle=progress*(3.46 if finger!=5 else 3.09)
    r=.026-(p-a)@inward
    target=origin+along*(r*sin(angle)-.008)+normal*(.026-r*cos(angle))
    target+=side*((finger-3)*.021+(p-a)@transverse)
    v[idx]+=w*min(1,length/.017)*(target-p)
 def sleeve(p):return abs(p[0])*.66+(1.49-p[1])*.75-.315
 def shirt(p):
  x,y,z=p
  return min(y-1.021,1.583-y-.025*max(0,-z*8),max(.21-abs(x),-sleeve(p)))
 def shorts(p):return min(p[1]-.73,1.105-p[1],.23-abs(p[0]))
 def under(p):
  x,y,z=p
  return (.767<y<1.53 and (abs(x)<.201 or (y>1.26 and sleeve(p)<-.038)))
 # Preserve the anatomical surface and remove faces hidden under the uniform.
 ids={}
 for face in faces['body']:
  p=v[face].mean(axis=0)
  if under(p) or p[1]<.119:continue
  for i in face:
   if i in ids:continue
   x,y,z=v[i];col=skin;shade=1.
   if .245<=y<.295 and abs(x)<.25:
    v[i,1]=.258+(y-.245)*.75
   if .184<y<.246:v[i,1]=.184+(y-.184)*1.24
   if y>1.6:
    if z<-.153 and abs(y-1.662)<.009 and abs(x)<.027:col=0x804037 if other else 0x9c544d
    shade*=1-.16*math.exp(-((y-1.737)/.022)**2-((abs(x)-.032)/.024)**2)
    if y<1.69 and z<-.12:shade*=.9
    if z<-.105:
     # Subtle beard shadow, cheek flush and occlusion under the nose.
     if y<1.693-.015*math.cos(x*59) and col==skin:
      col=0x673e31 if other else 0xaa7159
      shade*=.98+.041*math.cos(2541*x+3407*y)
     if abs(abs(x)-.039)<.019 and 1.697<y<1.724:
      col=0x904a3a if other else 0xd18165
     if abs(x)<.014 and 1.68<y<1.696:shade*=.79
     if abs(y-1.742)<.009 and abs(abs(x)-.031)<.018:shade*=.81
   elif .48<y<.57:shade*=.94
   if y<.246:col=fabric
   if .225<y<.24:col=0xb8bfb3
   ids[i]=vert(v[i],weights[i],col,0,shade)
  fs.append([ids[i] for i in face])
 # Competition accessories share the player skin, including edge piping.
 # Align the wrap to the forearm so it moves with the wrist even in pronation.
 for s in ('R','L'):
  if s=='L' and not other:continue
  root=j['wrist.'+s]
  axis=unit(j['lowerarm01.'+s]-root)
  u=unit(np.cross(axis,[0,0,1]));b=np.cross(axis,u)
  def loop(t,r):
   return [root+t*axis+r*(u*cos(a)+b*sin(a)) for a in np.arange(20)*pi/10]
  for lo,hi,col in [(0,.009,trim),(.009,.018,0xf5f2e6),(.018,.022,trim),(.022,.077,0xf5f2e6),(.077,.082,trim)]:
   sweep([loop(t,.037+.103*t+.0007*sin(t*245)) for t in np.linspace(lo,hi,4)],'Forearm.'+s,col)
 # Hair follows the skull mesh, thickening toward the crown.
 cap={}
 for f in faces['body']:
  x,y,z=v[f].mean(0)
  if y<1.739+min(.065,max(-.063,(-z-.06)*.97))+.012*sin(x*46) or (abs(x)>.077 and y<1.77):continue
  for i in f:
   if i not in cap:
    p=v[i];direction=unit(p-[0,1.748,-.055])
    crown=max(0,direction[1])
    volume=(.011 if other else .027)*crown**2
    lift=np.array([-.011,0,.013])*crown**2
    cap[i]=vert(p+lift+direction*(.007+volume+random.random()*.003),'Head',hair,0,random.uniform(.76,1.24))
  fs.append([cap[i] for i in f])
 # Swept locks with tapered tips catch light along the silhouette.
 for _ in range(155 if other else 225):
  pos=np.array(vs[random.choice(list(cap.values()))])
  n=unit(pos-[0,1.745,-.056])
  if n[1]<.40:continue
  side=unit(np.cross(n,[-.55,.12,1]))
  flow=unit(np.cross(side,n))
  length=random.uniform(.013,.023) if other else random.uniform(.024,.048)
  col=random.choice([hair,0x211517 if other else 0x523121,0x2b1915])
  sweep([[pos+t*length*flow+n*(rise+.004*sin(a))+w*side*cos(a) for a in np.arange(5)*2*pi/5]
          for t,w,rise in [(0,.009,-.005),(.48,.009,.007),(1,.0008,.003)]],'Head',col)
 for _ in range(760):
  pos=np.array(vs[random.choice(list(cap.values()))])
  n=unit(pos-[0,1.745,-.056])
  cross=unit(np.cross(n,[.4,.05,1]))
  slope=np.cross(cross,n)
  start=pos-n*.002; end=pos+n*random.uniform(.0007,.003)+slope*.012
  col=random.choice([hair,0x241815 if other else 0x4c3121,0x251915])
  fs.append([vert(a,'Head',col) for a in [start-cross*.003,start+cross*.003,end]])
 # Fitted terry band dips below the occiput. The front clears the brows.
 def band(d,r):
  return [((.089+r)*cos(a),1.761-.019*sin(a)+d+.002*cos(a*3),-.059+(.120+r)*sin(a)) for a in np.arange(56)*pi/28]
 for a,b,c in [(-.002,.003,trim),(.003,.009,0xfbfaf4),(.009,.012,trim),(.012,.041,0xfaf8ed if not other else trim),(.041,.044,trim)]:
  sweep([band(a,.002),band((a+b)*.5,.003),band(b,.002)],'Head',c)
 for s,sign in [('L',-1),('R',1)]:
  eye=j['eye.'+s]
  rows=[]
  for a in [0,.13,.22,.295,.378,.45,.55,.72,1,1.4,1.9,2.5,pi]:
   row=[]
   for b in np.arange(20)*pi/10:
    p=eye+.0158*np.array([sin(a)*cos(b),sin(a)*sin(b),-cos(a)])
    col=0x110f10 if a<.26 else 0x543728 if a<.37 else 0x261b13 if a<.4 else 0xd4c1b1
    if .10<a<.16 and abs(b-2.2)<.16:col=0xd5e0d6
    row.append(vert(p,'Head',col))
   if rows:
    for i in range(20):fs.append([rows[-1][i-1],rows[-1][i],row[i],row[i-1]])
   rows.append(row)
  for i in range(10):
   x=(.012+i*.004)*sign
   y=eye[1]+.019+.005*sin(i*.33)
   mask=(abs(v[:13380,0]-x)<.009)&(abs(v[:13380,1]-y)<.008)
   z=v[:13380,2][mask].min()-.001
   cord([x,y,z],[x+.005*sign,y+.001*cos(i*.33),z+.001],.0027,'Head',hair)
  # A layered tongue and heel cup give the shoe a readable rear profile.
  # Shaped court shoe, outsole, vamp, heel counter, lacing and sock cuff.
  foot='Foot.'+s;cx,cy,cz=j['foot.'+s]
  def shoe(x,y,z):return [cx+sign*(x-.10*z),y,cz+z]
  sections=[(-.207,.005,.038),(-.196,.043,.054),(-.16,.059,.066),(-.113,.058,.072),(-.073,.051,.105),(-.033,.047,.125),(.018,.048,.123),(.057,.041,.107),(.07,.022,.085),(.073,.004,.06)]
  for bottom,top,c in [(0,.011,0x29312a),(.011,.032,0xe6e5da),(.032,None,0xf7f6f2)]:
   sweep([[shoe(w*cos(a),bottom+((top or h)-bottom)*(.5+.5*sin(a)),z) for a in np.linspace(0,2*pi,16,endpoint=False)] for z,w,h in sections],foot,c)
  for h,c in [(.046,trim),(.052,0xd2b47e)]:
   sweep([[shoe(.046*cos(a),y,.014+.058*sin(a)) for a in np.linspace(0,pi,14)] for y in (h,h+.006)],foot,c)
  sweep([[shoe(.019*cos(a),h,.060+.009*sin(a)) for a in np.arange(10)*pi/5] for h in (.077,.125)],foot,trim)
  for k in range(6):
   z=-.124+k*.013;y=.073+k*.008
   cord(shoe(-.027,y,z),shoe(.027,y+.004,z+.007),.0026,foot,0xe6e4d9)
  for f in [-1,1]:
   for k in range(2):cord(shoe(f*.051,.045,-.078+k*.016),shoe(f*.045,.089,-.033+k*.016),.004,foot,trim)
 # Clip MakeHuman garment topology at hems, collar and sleeve edges.
 for typ,fn in enumerate([shirt,shorts]):
  lookup={}
  for face in faces['helper-tights']:
   poly=[]
   for i,k in zip(face[-1:]+face[:-1],face):
    a,b=fn(v[i]),fn(v[k])
    if (a<0)!=(b<0):
     t=a/(a-b)
     w={n:weights[i][n]*(1-t)+weights[k][n]*t for n in set(weights[i])|set(weights[k])}
     poly.append((tuple(sorted([i,k])),v[i]*(1-t)+v[k]*t,w,True))
    if b>=0:poly.append((k,v[k],weights[k],False))
   if len(poly)<3:continue
   out=[]
   for key,p,w,boundary in poly:
    if key not in lookup:
     x,y,z=p;side=np.sign(x)
     if typ==0:
      arm=abs(x)>.21
      dir=unit(np.array([x-side*.228 if arm else x,.05 if y>1.52 else 0,z+.023]))
      angle=math.atan2(z+.02,x)
      wrinkle=.004*sin(angle*11+y*11)+.003*sin(66*y+12*x+sin(27*x))*math.exp(-((y-1.095)/.145)**2)
      extra=.008+.012*max(0,min(1,(1.35-y)*4))+wrinkle
      if arm:extra=.011
      elif y<1.32:
       extra+=.005*sin(y*71-abs(x)*31+sin(z*28))*math.exp(-((y-1.08)/.12)**2)
      if not arm:
       extra+=.0035*sin(81*y+14*abs(x)+1.5*sin(x*35))*math.exp(-((y-1.14)/.17)**2)
      q=p+dir*extra
      # Bridge the hollow above the waistband instead of tracing the lower back.
      q[2]+=.012*math.exp(-((y-1.17)/.12)**2)*max(0,min(1,z/.09))
      if y<1.23 and abs(x)<.22:q[0]*=1.015
      if y<1.07:q[1]+=.007*cos(23*x+17*z)
      col=fabric
      if y>1.465 and abs(x)>.1:col=0xb6bfc5 if other else 0xd0dcd6
      if arm and sleeve(p)>-.022:col=trim
     else:
      direction=unit(np.array([x-side*.107 if y<.94 else x,0,z+.026]))
      q=p+direction*(.012+.003*sin(67*x-10*y)+.009*max(0,min(1,(.89-y)*8)))
      col=0xe4e5df if other else 0xe8e8e3
     fabricShade=.97+.027*sin(87*x+23*z+13*y)
     if typ==0 and not arm:
      fabricShade*=1-.082*math.exp(-((y-1.12)/.18)**2)*max(0,-sin(81*y+14*abs(x)+1.5*sin(x*35)))
     if typ==1 and y>.91:fabricShade*=.89
     lookup[key]=vert(q,w,col,1,fabricShade)
    out.append(lookup[key])
   fs.append(out)
  edges=defaultdict(int)
  start=min(lookup.values())
  for f in fs:
   if f[0]<start:continue
   for a,b in zip(f[-1:]+f[:-1],f):edges[tuple(sorted([a,b]))]+=1
  for (a,b),count in edges.items():
   if count!=1:continue
   x,y,z=vs[a]
   col=trim if (typ==0 and y>1.2) else 0xd1d3ca
   # A weighted hem keeps the trim attached through shoulder rotation.
   u=unit(vs[b]-vs[a]);cross=unit(np.cross(u,[0,0,1] if abs(u[2])<.9 else [1,0,0]))
   end=np.cross(cross,u);last=None
   for idx in (a,b):
    row=[vert(vs[idx]+(.005 if y>1.5 else .003)*(cross*cos(i*pi/3)+end*sin(i*pi/3)),ws[idx],col) for i in range(6)]
    if last:
     for i in range(6):fs.append([last[i-1],last[i],row[i],row[i-1]])
    last=row
 # Embroidered three-stitch club mark below back collar.
 for shift in [-.012,0,.012]:
  cord([shift-.004,1.458,.098],[shift+.004,1.475,.094],.0028,'Chest',trim)
 # Create Blender armature and weighted game mesh. Bones use the same rest anchors as the runtime.
 pos=lambda p:(float(p[0]),float(-p[2]),float(p[1]))
 title='Vale' if other else 'Rowan'
 mesh=bpy.data.meshes.new(title);mesh.from_pydata([pos(p) for p in vs],[],fs);mesh.update()
 obj=bpy.data.objects.new(title,mesh);bpy.context.collection.objects.link(obj)
 bpy.context.view_layer.objects.active=obj;obj.select_set(True)
 bm=bmesh.new();bm.from_mesh(mesh);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(mesh);bm.free()
 for face in mesh.polygons:face.use_smooth=True
 colors=mesh.color_attributes.new(name='Kit',type='BYTE_COLOR',domain='POINT')
 for i,c in enumerate(cs):colors.data[i].color_srgb=[x/255 for x in c]
 material=bpy.data.materials.new(title+' cotton and skin');material.use_nodes=True
 tree=material.node_tree;ink=tree.nodes.new('ShaderNodeVertexColor');ink.layer_name='Kit'
 tree.links.new(ink.outputs[0],next(n for n in tree.nodes if n.type=='BSDF_PRINCIPLED').inputs['Base Color']);mesh.materials.append(material)
 arm=bpy.data.armatures.new(title+' rig');rig=bpy.data.objects.new(title+' rig',arm);bpy.context.collection.objects.link(rig)
 bpy.context.view_layer.objects.active=rig;bpy.ops.object.mode_set(mode='EDIT')
 spine=[j['spine05'],j['spine04'],j['spine03'],j['spine02'],j['spine01'],j['neck01'],j['head'],np.array([0,1.84,-.06])]
 links=[(a,b,i-1) for i,(a,b) in enumerate(zip(spine,spine[1:]))]
 for k in [0,1]:
  hip,knee,foot,sh,el,wr,hand=joints[3+k*7:10+k*7];i=len(links)
  links.extend([(hip,knee,0),(knee,foot,i),(foot,foot+[0,-.04,-.15],i+1),(sh,(sh+el)/2,4),((sh+el)/2,el,i+3),(el,(el+wr)/2,i+4),((el+wr)/2,wr,i+5),(wr,hand,i+6)])
 for n,(a,b,k) in zip(names,links):
  bone=arm.edit_bones.new(n);bone.head=pos(a);bone.tail=pos(b)
  if k>=0:bone.parent=arm.edit_bones[names[k]]
 bpy.ops.object.mode_set(mode='OBJECT')
 groups=[obj.vertex_groups.new(name=n) for n in names]
 for i,w in enumerate(ws):
  for n,val in w.items():
   if val>.001:groups[names.index(n)].add([i],val,'REPLACE')
 mod=obj.modifiers.new('Deform','ARMATURE');mod.object=rig
 obj.location.x=rig.location.x=1.1 if other else -1.1
 def export(me,suffix):
  me.calc_loop_triangles()
  with (assets/(title+suffix+'.mesh')).open('wb') as out:
   out.write(struct.pack('<2I',len(me.vertices),len(me.loop_triangles)))
   out.write(np.float32(joints).tobytes())
   for i,a in enumerate(me.vertices):
    w=sorted([(g.group,g.weight) for g in a.groups],key=lambda q:-q[1])[:4]
    if not w:w=[(0,1)]
    w+=[(0,0)]*(4-len(w))
    total=max(.00001,sum(x for n,x in w))
    c=[round(max(0,min(1,x))*255) for x in me.color_attributes['Kit'].data[i].color_srgb]
    def inv(p):return p.x,p.z,-p.y
    out.write(struct.pack('<6f4B4H4f',*inv(a.co),*inv(a.normal),*c,*(n for n,x in w),*(x/total for n,x in w)))
   out.write(np.array([t.vertices[:] for t in me.loop_triangles],dtype='<u4').tobytes())
   print(title,suffix,len(me.vertices),len(me.loop_triangles))
 export(mesh,'')
 if players_only:obj.select_set(False);return
 mod.show_viewport=False
 dec=obj.modifiers.new('LOD','DECIMATE')
 for ratio,suffix in [(.16,'Staff'),(.033,'Seats')]:
  dec.ratio=ratio;bpy.context.view_layer.update()
  evalobj=obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
  export(evalobj.data,suffix)
 obj.modifiers.remove(dec);mod.show_viewport=True;obj.select_set(False)
for other in (False,True):build(other)
# Two atlas zones, knit on the left, lightly mottled skin on the right.
# UVs are calculated in the bind pose by the client.
def bake():
 rng=np.random.default_rng(525)
 h=2048
 y,x=np.ogrid[0:h,0:h]
 wave=(.04*np.sin(.026*y+.025*x)+.045*np.sin(.038*x+.014*y))
 fold=np.sin(.042*y+.03*x+np.sin(.026*x)*1.9+np.sin(.01*y)*2)
 mask=np.exp(-((y-1000)/200)**2)
 detail=rng.normal(0,1,(h,h))
 knit=(np.cos(x*2.5)*np.cos(y*1.9)+.6*np.sin(y*2.7+x))*.025
 val=np.where(x<1024,.87+knit+wave+.08*fold*mask+detail*.018,.94+.015*detail+wave*.32)
 def store(name,data):
  im=bpy.data.images.new(name,h,h,alpha=False)
  pixels=np.ones((h,h,4),dtype='f')
  pixels[:,:,:3]=data
  im.pixels.foreach_set(pixels.flatten())
  im.filepath_raw=str(assets/(name+'.png'))
  im.file_format='PNG';im.save()
 store('Cotton',val[:,:,None])
if not players_only:bake()
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(art/'Players.blend'),compress=True)
