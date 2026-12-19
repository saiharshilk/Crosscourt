"""Model the courtside set in Blender. Dimensions in metres."""
import bpy,bmesh,struct,random,math
from mathutils import Vector,Matrix
from pathlib import Path
art=Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
random.seed(96)
green=0x19392e;dark=0x17201f;white=0xebece2;gold=0xb7aa74;steel=0x84958c;wood=0xa38255
vec=lambda p:Vector((p[0],-p[2],p[1]))
materials={}
def put(bm,mat):
 for face in bm.faces:
  face.material_index=mat
def geo(name,draw):
 bm=bmesh.new()
 def part(cube,center,d,col,r=0,rot=0):
  if col not in materials:
   mat=bpy.data.materials.new('%06x'%col)
   mat.diffuse_color=[(((col>>k)&255)/255)**2.2 for k in [16,8,0]]+[1]
   materials[col]=mat
  n=list(materials).index(col)
  old=set(bm.faces)
  if cube:
   tx=Matrix.Translation(vec(center))@Matrix.Rotation(rot,4,'Z')@Matrix.Diagonal((d[0],d[2],d[1],1))
   verts=bmesh.ops.create_cube(bm,size=1,matrix=tx)['verts']
   if r>0:
    edges=list(set(e for v in verts for e in v.link_edges))
    bmesh.ops.bevel(bm,geom=edges+verts,offset=r,segments=2,affect='EDGES')
  else:
   a,b=vec(center),vec(d);v=b-a
   tx=Matrix.Translation((a+b)/2)@v.to_track_quat('Z','Y').to_matrix().to_4x4()
   bmesh.ops.create_cone(bm,cap_ends=True,cap_tris=False,segments=10,radius1=r,radius2=r,depth=v.length,matrix=tx)
  for f in set(bm.faces)-old:f.material_index=n
 def box(p,d,c,r=0,rot=0):part(True,p,d,c,r,rot)
 def rod(p,q,r,c):part(False,p,q,c,r)
 draw(box,rod)
 me=bpy.data.meshes.new(name)
 for mat in materials.values():me.materials.append(mat)
 bm.to_mesh(me);bm.free();me.update()
 obj=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(obj)
 me.calc_loop_triangles()
 with (art.parent/'Assets'/(name+'.prop')).open('wb') as stream:
  for tri in me.loop_triangles:
   col=me.materials[tri.material_index].diffuse_color
   n=tri.normal
   for k in tri.vertices:
    p=me.vertices[k].co
    stream.write(struct.pack('<10f',p.x,p.z,-p.y,n.x,n.z,-n.y,*col))
 print(name,len(me.loop_triangles))
 return obj
def chair(b,r):
 for s in [-1,1]:
  for t in [-1,1]:
   r((s*.32,.04,t*.3),(s*.214,.49,t*.21),.024,white)
  r((s*.236,.425,.18),(s*.243,.91,.275),.024,white)
  r((s*.236,.675,.21),(s*.236,.675,-.18),.021,white)
  r((s*.236,.675,-.18),(s*.236,.47,-.2),.021,white)
 b((0,.45,0),(.5,.044,.5),white,.016)
 for j in range(-5,6):r((j*.038,.53,.22),(j*.04,.898,.264),.009,white)
 b((0,.91,.268),(.53,.068,.05),white,.015)
 b((0,.565,.227),(.5,.09,.04),white,.01)
def tower(b,r):
 for s in [-1,1]:
  for t in [-1,1]:
   r((s*.48,.025,t*.78),(s*.34,2.12,t*.32),.044,green)
   b((s*.48,.028,t*.78),(.14,.05,.16),dark,.015)
  r((s*.34,2.08,.3),(s*.34,2.61,.3),.025,green)
  r((s*.34,2.37,.3),(s*.34,2.37,-.37),.024,green)
  r((s*.34,2.37,-.37),(s*.34,2.11,-.37),.024,green)
  r((s*.47,.19,.71),(s*.47,.19,-.71),.035,green)
  r((s*.38,1.48,.43),(s*.38,1.48,-.43),.035,green)
  r((s*.43,.2,.67),(s*.38,1.48,-.43),.019,green)
  r((s*.43,.2,-.67),(s*.38,1.48,.43),.019,green)
 for i in range(7):
  y=.23+i*.253
  b((0,y,-.77+y*.22),(.92-y*.13,.05,.145),green,.012)
 b((0,2.03,0),(.74,.09,.75),green,.015)
 b((0,2.11,0),(.62,.09,.63),0x466654,.029)
 b((0,2.41,.295),(.67,.5,.073),green,.015)
 b((0,2.1,-.41),(.58,.032,.18),dark,.01)
 r((.31,2.35,-.36),(.24,2.75,-.35),.009,dark)
 r((.24,2.75,-.35),(.13,2.79,-.31),.02,dark)
def bench(b,r):
 for x in [-1.35,0,1.35]:
  for s in [-1,1]:
   b((x,.239,.286*s),(.035,.46,.035),green,.004)
  b((x,.025,0),(.038,.04,.609),green,.004)
  if x:
   for z in [-.29,.29]:r((x,.42,z),(x,.68,z),.022,green)
   r((x,.68,-.29),(x,.68,.29),.025,green)
 for s in [-1,1]:
  b((0,.399,.285*s),(2.74,.104,.042),green,.007)
  b((s*.68,.51,0),(1.337,.125,.59),white,.027)
  b((s*.68,.65,.26),(1.336,.31,.095),0xd8dccc,.025)
  for z in [0,.19]:
   x=1.06*s
   r((x,.578,z),(x,.755,z),.043,0xb2c4aa)
   r((x,.75,z),(x,.78,z),.028,green)
 for i in range(3):b((-.78,.612+i*.07,-.032),(.341,.07,.32),white if i!=1 else 0x585071,.023)
 b((.36,.684,0),(.87,.24,.34),0x192c39,.108)
 for x in [.18,.51]:
  b((x,.732,0),(.029,.135,.334),0x445761,.012)
  r((x,.784,0),(.365,.896,0),.018,0x26382f)
 b((1.8,.234,0),(.57,.46,.511),green,.034)
 b((1.8,.498,0),(.59,.073,.53),white,.017)
 for x in [-1.06,-.79]:
  r((x,.145,-.38),(x+.112,.145,-.38),.13,0x33485a if x<-.9 else 0x853b34)
  for t in [0,.12]:r((x+t,.145,-.38),(x+t+.014,.145,-.38),.156,dark)
def flowers(b,r):
 b((0,.245,0),(1.25,.49,.62),green,.022)
 b((0,.476,0),(1.3,.054,.663),0x365440,.01)
 for i in range(92):
  x=random.uniform(-.6,.6);z=random.uniform(-.29,.29);y=random.uniform(.52,.74)
  r((x,.5,z),(x+.035,y,z),.036,random.choice([0x395628,0x61763c,0x284530]))
  b((x+.035,y,z),(.106,.064,.095),random.choice([0x75569a,0xd5d4d8,0x72478e,0xa791d2,0x54733c]),.022,i)
def camera(b,r):
 for a in [0,2.094,4.188]:
  r((.51*math.sin(a),.02,.51*math.cos(a)),(0,1.39,0),.021,dark)
 r((0,1.29,0),(0,1.57,0),.043,dark)
 b((0,1.62,0),(.31,.237,.52),dark,.031)
 r((0,1.62,-.21),(0,1.62,-.48),.101,0x1c2122)
 r((0,1.62,-.47),(0,1.62,-.51),.123,0x090e10)
 b((0,1.8,.09),(.21,.128,.127),dark,.015)
for i,(name,fn) in enumerate([('Chair',chair),('Tower',tower),('Bench',bench),('Flowers',flowers),('Camera',camera)]):
 obj=geo(name,fn);obj.location.x=(i-2)*3.7
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(art/'Grounds.blend'),compress=True)
