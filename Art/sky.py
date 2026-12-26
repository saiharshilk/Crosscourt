"""Daylight for Harbour Club: sky panorama, matching light probe and concrete.

The sun sits where Atmosphere.swift places its shadow-casting light.
"""
import numpy as np
from PIL import Image
from pathlib import Path
out=Path(__file__).resolve().parent.parent/'Assets'
rng=np.random.default_rng(311)
SUN=np.array([-12.5,15.5,-8.5]);SUN/=np.linalg.norm(SUN)
def step(a,b,x):t=np.clip((x-a)/(b-a),0,1);return t*t*(3-2*t)
def fbm(x,y,octaves,seed):
 """Value noise sampled at arbitrary plane coordinates."""
 r=np.random.default_rng(seed);total=np.zeros_like(x);amp=.5
 for o in range(octaves):
  g=r.random((256,256),dtype='f');f=2.03**o;a,b=x*f+o*17.3,y*f-o*9.1;i,j=np.floor(a).astype(int),np.floor(b).astype(int);u,v=a-i,b-j;u=u*u*(3-2*u);v=v*v*(3-2*v);i&=255;j&=255;k=(i+1)&255;l=(j+1)&255
  total+=amp*((g[j,i]*(1-u)+g[j,k]*u)*(1-v)+(g[l,i]*(1-u)+g[l,k]*u)*v);amp*=.52
 return total
def directions(w,h):
 """The panorama is centred on -Z, matching SceneKit."""
 lat=(.5-(np.arange(h)+.5)/h)*np.pi;az=((np.arange(w)+.5)/w-.5)*2*np.pi;lat,az=np.meshgrid(lat,az,indexing='ij');return np.stack([np.cos(lat)*np.sin(az),np.sin(lat),-np.cos(lat)*np.cos(az)],-1)
def sky(d,clouds=True):
 """Linear radiance with fair-weather cumulus lit from the sun side."""
 y=np.clip(d[...,1],0,1);mu=np.clip((d*SUN).sum(-1),-1,1);z=y[...,None]
 zen=np.array([.105,.235,.56]);hor=np.array([.60,.75,.93]);c=zen+(hor-zen)*np.exp(-z*4.2)+np.array([.30,.27,.22])*np.exp(-z*16)*.55
 c=c*(1+.10*mu[...,None])+np.array([1.,.90,.74])*(.16*np.clip(mu,0,1)[...,None]**9+.42*np.clip(mu,0,1)[...,None]**90)
 if not clouds:return c
 # A curved cloud deck keeps detail sensible towards the horizon.
 t=1/(np.clip(d[...,1],.012,1)+.085);x,q=d[...,0]*t*1.25+31,d[...,2]*t*1.25+57;s=SUN[[0,2]]/np.linalg.norm(SUN[[0,2]])
 warp=fbm(x*.9,q*.9,3,5)-.45;base=lambda a,b:fbm(a+warp*.9,b-warp*.7,7,11);n=base(x,q);big=fbm(x*.33,q*.33,3,23);cover=.555-.17*(big-.42)
 dens=step(cover,cover+.17,n);toward=sum(np.clip(base(x+s[0]*k*.055,q+s[1]*k*.055)-cover,0,.3) for k in (1,2,3,4));shade=np.exp(-toward*3.1)
 lit=np.array([1.22,1.17,1.08]);dark=np.array([.47,.55,.67]);col=dark+(lit-dark)*shade[...,None];col*=1+.35*np.clip(mu,0,1)[...,None]**6*(1-dens[...,None]*.6)
 fade=step(.0,.11,d[...,1]);a=(dens*fade*.95)[...,None];wisps=(step(.50,.86,fbm(x*.42+9,q*1.5+4,5,41))*.26*step(.1,.4,d[...,1]))[...,None]
 c=c*(1-wisps)+np.array([1.02,1.03,1.05])*wisps;return c*(1-a)+col*a
def encode(c):c=np.clip(c,0,1);return np.uint8(np.where(c<=.0031308,c*12.92,1.055*c**(1/2.4)-.055)*255+.5)
def panorama(w=4096,h=2048):
 d=directions(w,h);c=np.empty((h,w,3));top=h//2+24;c[:top]=sky(np.concatenate([d[:top,:,:1],np.maximum(d[:top,:,1:2],.002),d[:top,:,2:]],-1))
 # Below the horizon, clumped trees fade into hazy parkland. The noise wraps at the seam.
 az=np.linspace(0,2*np.pi,w,endpoint=False);u,q=np.cos(az)*7+20,np.sin(az)*7+20;ridge=.018+.034*(fbm(u,q,5,71)-.42);e=d[...,1];tree=step(.0016,-.0016,e-ridge)
 low=slice(h//2-120,h);U=np.broadcast_to(u,(h,w))[low]*5;Q=np.broadcast_to(q,(h,w))[low]*5;lift=(np.arange(h)[low,None]-h/2)*.055;leaf=fbm(U+lift*.8,Q-lift*.6,6,79)
 tone=np.array([.13,.20,.10])*(.45+1.25*leaf[...,None]);haze=np.array([.40,.50,.55]);k=np.clip(1-(ridge-e[low])*9,0,1)[...,None]*.40;c[low]=c[low]*(1-tree[low][...,None])+(tone*(1-k)+haze*k)*tree[low][...,None]
 Image.fromarray(encode(c*.80)).save(out/'Sky.jpg',quality=92)
def probe(w=512,h=256):
 """Reflections and ambient light: sky above, stands around, sunlit grass below."""
 d=directions(w,h);e=d[...,1];c=sky(d)*1.0;stand=np.array([.21,.23,.22])*(.8+.5*fbm(np.arctan2(d[...,0],-d[...,2])*9,e*30,3,91))[...,None];c=np.where((e<.36)[...,None],c*.12+stand*.9,c)
 grass=np.array([.115,.215,.060])*1.35;c=np.where((e<-.10)[...,None],grass,np.where((e<.0)[...,None],np.array([.10,.15,.10]),c));mu=np.clip((d*SUN).sum(-1),0,1)[...,None];c+=np.array([1.,.88,.70])*(mu**420*16+mu**40*.45)
 t=np.ones((h,w,4),'<f4');t[...,:3]=c;t.tofile(out/'Harbour.rgba')
def concrete(n=1024):
 y,x=np.mgrid[0:n,0:n]/n
 def seamless(f,o,s):a=fbm(x*f,y*f,o,s);bx=step(.0,.18,x)*step(1,.82,x);by=step(0,.18,y)*step(1,.82,y);b=np.roll(np.roll(a,n//2,0),n//2,1);return a*bx*by+b*(1-bx*by)
 v=seamless(6,6,3)-.48;g=rng.standard_normal((n,n));spots=seamless(90,2,17);h=v*.8+g*.10-1.1*step(.74,.86,spots);c=np.array([.74,.73,.69])*(1+v*.34+g*.030-.22*step(.76,.88,spots))[...,None];Image.fromarray(np.uint8(np.clip(c,0,1)*255)).save(out/'Concrete.jpg',quality=88)
 dx=(np.roll(h,-1,1)-np.roll(h,1,1))*1.3;dy=(np.roll(h,-1,0)-np.roll(h,1,0))*1.3;q=np.stack([-dx,dy,np.ones_like(h)],-1);Image.fromarray(np.uint8((.5+.5*q/np.linalg.norm(q,axis=-1,keepdims=True))*255)).save(out/'ConcreteBump.jpg',quality=88)
if __name__=='__main__':panorama();probe();concrete()
