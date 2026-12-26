"""Bespoke full-court turf at 1 cm per pixel, plus a tiling close-up of mown blades."""
import numpy as np
from PIL import Image,ImageDraw,ImageFilter
from pathlib import Path
root=Path(__file__).resolve().parents[1]/"Assets"
rng=np.random.default_rng(8423)
w,h=2432,4096
def noise(k,l=None):
 return np.array(Image.fromarray(rng.standard_normal((h//(l or k),w//k),dtype='f')).resize((w,h),Image.Resampling.BICUBIC))
def step(a,b,x):t=np.clip((x-a)/(b-a),0,1);return t*t*(3-2*t)
y,x=np.ogrid[-20.48:20.48:.01,-12.16:12.16:.01]
fine,clump,medium,broad,cloud=noise(1),noise(3,6),noise(16),noise(48),noise(150)
# Play wears the baseline first, then the service line and the approach between them.
base=np.exp(-((np.abs(y)-12.32+.07*medium)/.50)**2)*np.exp(-(np.abs(x)/3.7)**3.2)
tee=.34*np.exp(-((np.abs(y)-6.2)/1.3)**2)*np.exp(-(np.abs(x)/2.2)**4)
wear=np.clip((base+tee)*(.78+.26*medium+.18*broad+.10*cloud)+.05*clump*base-.05,0,1)
bare=step(.42,.92,wear+.10*clump+.07*fine);thin=step(.08,.62,wear+.07*clump+.05*fine)
mow=np.tanh(26*np.cos(x/1.37125*np.pi));edge=1-.10*(x/12)**2-.06*(y/19)**2
green=np.array([98,136,58],dtype='f');dry=np.array([152,152,84],dtype='f');soil=np.array([170,146,104],dtype='f')
light=edge*(1+mow*.058+fine*.070+clump*.050+medium*.022+broad*.018)
a=np.empty((h,w,3),'uint8');hue=(broad*.5+cloud*.9+medium*.35)
for i in range(3):
 v=green[i]*(1+hue*[.022,.006,-.02][i]);v=v+(dry[i]-v)*thin*.72;v=v+(soil[i]*(1+.03*medium)-v)*bare*.80
 a[:,:,i]=np.clip(v*light,0,255)
# Chalk sits on the blades, so its edge is slightly broken.
mask=Image.new('L',(w,h));d=ImageDraw.Draw(mask)
def rect(x,y,a,b):d.rectangle(((round(x*100+w/2),round(y*100+h/2)),(round(a*100+w/2)-1,round(b*100+h/2)-1)),255)
for sign in [-1,1]:
 for q in [4.09,5.46]:rect(sign*q-.025,-11.885,sign*q+.025,11.885)
 rect(-5.485,11.835*sign-.05,5.485,11.835*sign+.05)
 rect(-.025,11.735*sign-.05,.025,11.735*sign+.05)
 rect(-4.115,6.375*sign-.025,4.115,6.375*sign+.025)
rect(-.025,-6.4,.025,6.4)
m=np.asarray(mask.filter(ImageFilter.GaussianBlur(.6)),dtype='f')/255;m=np.clip(m*(1.04-.16*np.clip(wear*1.3,0,1)*step(-.2,1.4,clump))+.05*fine*m,0,1)[:,:,None]
out=a*(1-m)+np.array([243,244,234])*(1+.018*fine[:,:,None]+.02*clump[:,:,None])*m
Image.fromarray(np.uint8(np.clip(out,0,255))).save(root/'court.jpg',quality=95,subsampling=0)
# Half a metre of grass drawn blade by blade. Mid grey leaves the court colour unchanged.
n=1024;im=Image.new('RGB',(n,n),(74,78,70));d=ImageDraw.Draw(im)
for k in range(26000):
 depth=k/26000;px,py=rng.uniform(0,n,2);l=rng.uniform(16,44);t=rng.normal(np.pi/2,.62);c=(66+92*depth)*rng.uniform(.80,1.22);tint=np.array([1.02,1.0,.90])*[rng.uniform(.93,1.10),1,rng.uniform(.88,1.05)]
 if rng.random()<.045:tint=np.array([1.28,1.10,.80])
 e,f=px+np.cos(t)*l,py+np.sin(t)*l;q=tuple(int(np.clip(v,0,255)) for v in c*tint);r=tuple(int(v*.62) for v in q)
 for ox in (-n,0,n):
  for oy in (-n,0,n):
   if -60<px+ox<n+60 and -60<py+oy<n+60:d.line((px+ox+1.6,py+oy+1,e+ox+1.6,f+oy+1),r,3);d.line((px+ox,py+oy,e+ox,f+oy),q,2)
b=np.asarray(im.filter(ImageFilter.GaussianBlur(.5)),dtype='f');b*=128/b.mean((0,1));Image.fromarray(np.uint8(np.clip(b,0,255))).save(root/'Blades.jpg',quality=90)
