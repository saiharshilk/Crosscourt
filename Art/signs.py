"""Canvas lettering for the court surround. Uses fonts installed with macOS."""
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from pathlib import Path
root=Path(__file__).resolve().parents[1]/"Assets"
rng=np.random.default_rng(8423)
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
