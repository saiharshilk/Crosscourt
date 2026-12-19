"""Bespoke full-court turf maps, 1 cm per pixel, no repeated tiles."""
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from pathlib import Path
root=Path(__file__).resolve().parents[1]/"Assets"
rng=np.random.default_rng(8423)
w,h=2432,4096
def noise(k,l=None):
 return np.array(Image.fromarray(rng.standard_normal((h//(l or k),w//k),dtype='f')).resize((w,h)))
y,x=np.ogrid[-20.48:20.48:.01,-12.16:12.16:.01]
fine=noise(1)
clump=noise(3,5)
medium=noise(18)
cloud=noise(65)
wear=np.exp(-((abs(y)-12.38+0.095*medium)**2)*3.2)*np.exp(-(x/3.8)**4)
wear=np.clip(wear*(0.64+0.22*medium+0.16*cloud+0.11*clump+0.12*fine),0,0.98)
mow=np.tanh(39*np.cos(x/1.37125*np.pi))
shade=1-0.19*(x/12)**2-0.1*(y/19)**2-0.35*np.clip((abs(y)-16)/3,0,1)
shade-=0.24*np.clip((x+y*-0.14-8)*8,0,1)
base=np.array([115,149,68],dtype='f')
light=shade*(1+mow*.065+fine*.082+clump*.045+medium*.023+cloud*.024)
a=np.empty((h,w,3),'uint8')
for i in range(3):
 v=base[i]+wear*([185,152,92][i]-base[i])
 a[:,:,i]=np.clip(v*light+(cloud+medium)*[2,0,-2][i],0,255)
im=Image.fromarray(a)
d=ImageDraw.Draw(im)
def rect(x,y,a,b):
 d.rectangle(((round(x*100+w/2),round(y*100+h/2)),(round(a*100+w/2)-1,round(b*100+h/2)-1)),(240,241,225))
for sign in [-1,1]:
 for x in [4.09,5.46]:rect(sign*x-.025,-11.885,sign*x+.025,11.885)
 rect(-5.485,11.835*sign-.05,5.485,11.835*sign+.05)
 rect(-.025,11.735*sign-.05,.025,11.735*sign+.05)
 rect(-4.115,6.375*sign-.025,4.115,6.375*sign+.025)
rect(-.025,-6.4,.025,6.4)
Image.fromarray(np.uint8(np.clip(np.array(im).astype('f')+fine[:,:,None]*2,0,255))).save(root/'court.jpg',quality=96,subsampling=0)
# Deep green textured canvas and lettering.
im=Image.new('RGB',(4096,448),'#163d32')
d=ImageDraw.Draw(im)
for x in range(0,4096,512):
 d.line((x,0,x,448),'#0c2a21',4)
 d.line((x+4,0,x+4,448),'#204a40',2)
def word(x,y,txt,size,face='Baskerville',color='#e8e5c9'):
 path='/System/Library/Fonts/Supplemental/'+face+('.ttc' if face=='Baskerville' else '.ttf')
 font=ImageFont.truetype(path,size)
 d.text((x,y),txt,font=font,anchor='mm',fill=color)
word(2048,206,'H A R B O U R    C L U B',96)
for x in [610,3486]:
 word(x,207,'Crosscourt',93,'Arial Bold Italic','#a2b3a0')
for x in [1240,2856]:
 for s in [-1,1]:
  d.line((x-26*s,252,x+11*s,188),'#d5d4a9',5)
  d.ellipse((x+3*s-12,151,x+3*s+12,193),outline='#d5d4a9',width=4)
 d.ellipse((x-66,141,x+66,273),outline='#d5d4a9',width=3)
a=np.array(im).astype('f')
yy,xx=np.ogrid[0:448,0:4096]
a+=np.sin(xx*.02+yy*.009)[:,:,None]*1.8+rng.normal(0,1.7,(448,4096,1))
a*=np.clip(.72+np.sin(yy*.007)*.34,.68,1)[:,:,None]
Image.fromarray(np.uint8(np.clip(a,0,255))).save(root/'banner.png')
