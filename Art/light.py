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
# HDR environment in linear sRGB. Sky vault, covered terraces, floodlights, sun and reflected turf.
h,w=256,512
lat,az=np.ogrid[np.pi/2:-np.pi/2:h*1j,-np.pi:np.pi:w*1j]
sky=clamp(np.sin(lat))
sun=clamp(np.cos(az+.83)*np.cos(lat)*.85+np.sin(lat)*.526)
t=np.zeros((h,w,4),dtype='f');t[:,:,3]=1
for i in range(3):
 radiance=(1-sky)*[.94,1,1.21][i]+sky*[.23,.41,.78][i]
 radiance=np.where(lat<.15,[.065,.086,.08][i],radiance)
 radiance=np.where(lat<-.15,[.17,.205,.086][i],radiance)
 radiance=radiance+([1,.77,.48][i])*(sun**24*.7+sun**512*12)
 banks=(abs(lat-.18)<.015)&(np.cos(az*8)>.83)
 t[:,:,i]=radiance+banks*4
t.astype('<f4').tofile(out/'Harbour.rgba')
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
w,h=1024,1024
x,y=np.meshgrid(np.arange(w),np.arange(h))
cloth=.14*np.sin(2*x+.6*y)*np.sin(2*y)+.11*noise(w,h,1)+.57*noise(w,h,14,53)
skin=noise(w,h,1)*.07+noise(w,h,4)*.09
dy,dx=np.gradient(np.where(x<w/2,cloth,skin))
save('Weave.png',np.stack([.5+dx*.42,.5+dy*.42,.99-(dx*dx+dy*dy)*.25],2))
# Translucent wisps with a soft falloff, used for peripheral smoke.
w=h=384
y,x=np.ogrid[-1:1:h*1j,-1:1:w*1j]
turb=sum(noise(w,h,i)*i**.52 for i in [2,4,8,16,32,64])
a=clamp(1-x*x-y*y)**1.8*clamp(.56+turb*.026)
save('Wisp.png',np.stack([np.ones_like(a)]*3+[a],2))
