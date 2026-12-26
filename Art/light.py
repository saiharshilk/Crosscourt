"""Offline lighting for the lawn. Coordinates are metres. No downloaded textures."""
import numpy as np
from PIL import Image
from pathlib import Path
out=Path(__file__).resolve().parent.parent/"Assets"
rng=np.random.default_rng(9124)
def noise(w,h,s,t=None):
 a=rng.standard_normal((max(2,h//(t or s)),max(2,w//s)),dtype=np.float32)
 return np.array(Image.fromarray(a).resize((w,h),Image.Resampling.BICUBIC))
def clamp(x):return np.clip(x,0,1)
def save(name,a):Image.fromarray(np.uint8(clamp(a)*255)).save(out/name,quality=93)
# Cosine weighted hemisphere integration of indirect light at grass level.
# Trace against wind screens and stepped stands. A blocked sky sample gets
# reflected wall or spectator radiance instead of open sky irradiance.
h,w=256,152
z,x=np.ogrid[-20.48:20.48:h*1j,-12.16:12.16:w*1j]
L=np.zeros((h,w,3),dtype='f')
for k in range(512):
 a=k*2.39996323
 u=(k+.5)/512;dx=np.cos(a);dz=np.sin(a)
 slope=np.sqrt((1-u)/u)
 wall=np.minimum((11.8-x*np.sign(dx))/max(abs(dx),.001),(19.45-z*np.sign(dz))/max(abs(dz),.001))
 terrace=wall+9.5
 for i in range(3):
  reflected=[.045,.105,.062][i]*(.7+.3*dx)
  L[:,:,i]+=np.where(wall*slope<2.67,reflected,np.where(terrace*slope<7.9,[.14,.17,.19][i],1))
save('Bounce.png',np.sqrt(L/512))
# Procedural fibre normals and variable roughness.
w,h=1216,2048
f=noise(w,h,1)+noise(w,h,2,4)*.6+noise(w,h,5,11)*.3
dy,dx=np.gradient(f)
normal=np.stack([dx*.29,dy*.29,np.ones_like(f)],axis=2)
save('Blade.png',.5+.5*normal/np.linalg.norm(normal,axis=2,keepdims=True))
save('Dew.jpg',.77+.14*noise(w,h,45)+.08*noise(w,h,9)+.06*f)
# Translucent wisps with a soft falloff, used for peripheral smoke.
w=h=384
y,x=np.ogrid[-1:1:h*1j,-1:1:w*1j]
turb=sum(noise(w,h,i)*i**.52 for i in [2,4,8,16,32,64])
a=clamp(1-x*x-y*y)**1.8*clamp(.56+turb*.026)
save('Wisp.png',np.stack([np.ones_like(a)]*3+[a],2))
