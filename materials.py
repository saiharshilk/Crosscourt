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
im=Image.new('RGB',(4096,384),'#0b2039')
d=ImageDraw.Draw(im)
def word(x,y,txt,size,face='Arial Bold',color='#edfcff'):
 font=ImageFont.truetype('/System/Library/Fonts/Supplemental/'+face+'.ttf',size)
 d.text((x,y),txt,font=font,anchor='mm',fill=color)
for x in range(0,4096,512):
 d.line((x,0,x,384),'#08182b',4)
 d.line((x+4,0,x+4,384),'#132840',2)
for x in [580,3516]:
 mark(d,x-310,185,142,'#c7fc50')
 word(x+105,187,'Crosscourt',112,'Arial Bold Italic')
word(2048,180,'H A R B O U R    C L U B',82)
for x in [1320,2776]:
 d.ellipse((x-58,125,x+58,241),outline='#92d5d9',width=8)
 for a in [-1,0,1]:
  d.line((x-28+a*21,208,x-3+a*21,159,x+25+a*21,208),'#92d5d9',7)
save(im,'banner')
im=Image.new('RGB',(2048,160),'#072239')
d=ImageDraw.Draw(im)
for x in range(0,2048,512):
 mark(d,x+54,80,72,'#c7fc50')
 word(x+302,80,'CROSSCOURT',49,'Arial Bold Italic')
save(im,'ribbon')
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
# Mottled acrylic and fine aggregate, court in metres
w,h=2432,4096
im=Image.new('RGB',(w,h),'#197a86')
d=ImageDraw.Draw(im)
def rect(x,y,a,b,c):
 d.rectangle(((x*100+w/2,y*100+h/2),(a*100+w/2,b*100+h/2)),c)
rect(-5.485,-11.885,5.485,11.885,'#2761aa')
for sign in [-1,1]:
 for x in [4.09,5.46]:rect(sign*x-.025,-11.885,sign*x+.025,11.885,'#f4fbff')
 rect(-5.485,11.835*sign-.05,5.485,11.835*sign+.05,'#f4fbff')
 rect(-.025,11.735*sign-.05,.025,11.735*sign+.05,'#f4fbff')
 rect(-4.115,6.375*sign-.025,4.115,6.375*sign+.025,'#f4fbff')
rect(-.025,-6.4,.025,6.4,'#f4fbff')
d=ImageDraw.Draw(im,'RGBA')
for i in range(2700):
 x=random.gauss(0,290)+w/2;y=random.choice([-1,1])*random.gauss(1250,93)+h/2
 d.line((x,y,x+random.randint(-17,17),y+random.randint(-7,7)),random.choice([(220,229,234,19),(19,40,60,33)]),random.randint(1,4))
for i in range(900):
 x=random.gauss(0,250)+w/2;y=random.choice([-1,1])*random.gauss(850,192)+h/2
 d.ellipse((x,y,x+5,y+8),(224,236,231,9))
Y,X=np.ogrid[-1:1:h*1j,-1:1:w*1j]
light=1.1-.25*X**2-.16*Y**2+.032*np.cos(Y*9)
noise=rng.normal(0,6,(h,w))
for s in (8,40,170):
 noise+=np.asarray(Image.fromarray(rng.normal(0,1.3,(h//s,w//s)).astype('f')).resize((w,h)))
a=np.array(im)
for c in range(3):a[:,:,c]=np.clip(a[:,:,c]*light+noise,0,255)
Image.fromarray(a).save('Assets/court.jpg',quality=94)
for name,freq,length in [('hit',165,.32),('power',207,.4),('bounce',116,.21),('step',84,.12),('cord',67,.2),('point',554,.43)]:
 t=np.arange(int(44100*length))/44100
 noise=rng.normal(0,1,len(t))
 s=np.sin(6.283*freq*t*(1+.4*np.exp(-t*38)))*np.exp(-t*30)+noise*.45*np.exp(-t*75)+.38*np.sin(t*freq*17)*np.exp(-t*38)
 if name=='point':s=.45*(np.sin(6.283*freq*t)+np.sin(6.283*freq*t*1.5))*np.exp(-t*10)
 if name=='step':s=noise*np.exp(-t*32)*.13
 with wave.open('Assets/'+name+'.wav','wb') as f:
  f.setparams((1,2,44100,0,'NONE',''))
  f.writeframes(np.int16(np.clip(s*12000,-32000,32000)).tobytes())
