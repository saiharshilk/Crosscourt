"""Rebuild the venue maps, app icon and impact samples using Pillow and numpy."""
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import numpy as np, random, math, wave
random.seed(73)
rng=np.random.default_rng(73)
def save(im,name): im.save('Assets/'+name+'.png')
def mark(d,x,y,s,color):
 for i in range(3):
  a=x+s*(i*.265-.5)
  b=y+.33*s
  d.polygon([(a,b),(a+.19*s,b),(a+.48*s,b-.66*s),(a+.29*s,b-.66*s)],color)
im=Image.new('RGBA',(1024,1024))
d=ImageDraw.Draw(im)
d.rounded_rectangle((58,58,966,966),202,'#10243a')
d.rounded_rectangle((73,73,951,951),192,'#104479')
d.polygon([(90,739),(886,219),(932,270),(126,806)],'#145899')
d.ellipse((304,232,818,746),'#c7fc50')
for a,b in [(128,210),(587,640)]: d.arc((a,b-256,a+516,b+256),0,360,fill='#104479',width=30)
mark(d,316,706,378,'white')
save(im,'Icon')
im=Image.new('RGBA',(512,512))
d=ImageDraw.Draw(im)
for x in range(0,512,16):
 d.line((x,0,x,512),(4,10,18,244),2)
 d.line((0,x,512,x),(6,13,23,244),2)
 d.ellipse((x-1,x-1,x+1,x+1),'#000000')
save(im,'net')
y,x=np.ogrid[-1:1:256j,-1:1:256j]
im=Image.new('RGBA',(256,256),'#061627')
im.putalpha(Image.fromarray(np.uint8(200*np.maximum(0,1-y*y-x*x)**2)))
save(im,'shadow')
for name,freq,length in [('hit',165,.32),('power',207,.4),('bounce',116,.21),('step',84,.12),('cord',67,.2),('point',554,.43)]:
 t=np.arange(int(44100*length))/44100
 noise=rng.normal(0,1,len(t))
 s=np.sin(6.283*freq*t*(1+.4*np.exp(-t*38)))*np.exp(-t*30)+noise*.45*np.exp(-t*75)+.38*np.sin(t*freq*17)*np.exp(-t*38)
 if name=='point':s=.45*(np.sin(6.283*freq*t)+np.sin(6.283*freq*t*1.5))*np.exp(-t*10)
 if name=='step':s=noise*np.exp(-t*32)*.13
 with wave.open('Assets/'+name+'.wav','wb') as f:
  f.setparams((1,2,44100,0,'NONE',''))
  f.writeframes(np.int16(np.clip(s*12000,-32000,32000)).tobytes())

import runpy
runpy.run_path("Art/grass.py")
