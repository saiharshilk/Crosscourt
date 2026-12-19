"""Generate the club's dry impacts, applause, wind and shower recordings."""
import wave
import numpy as np
from pathlib import Path
out=Path(__file__).resolve().parent.parent/'Assets'
rng=np.random.default_rng(613)
rate=44100
def noise(n,lo,hi):
 f=np.fft.rfftfreq(n,1/rate)
 shape=np.exp(-((f-(hi+lo)*.5)/((hi-lo)*.45))**2)*np.minimum(1,f/lo)
 x=np.fft.irfft(np.fft.rfft(rng.normal(size=n))*shape,n=n)
 return x/np.std(x)
def write(name,a,peak):
 with wave.open(str(out/(name+'.wav')),'wb') as fp:
  fp.setparams((1 if a.ndim==1 else a.shape[1],2,rate,0,'NONE',''))
  fp.writeframes(np.int16(a/abs(a).max()*(peak*32767)).tobytes())
def impact(name,f0,peak,noiseamt):
 t=np.arange(int(rate*.44))/rate
 y=(1-np.exp(-t*3200))*np.sin(2*np.pi*f0*(t+.0013*(1-np.exp(-t*380))))*np.exp(-t*31)
 y+=noiseamt*(.51*noise(len(t),230,1550)*np.exp(-92*t)+.29*noise(len(t),1200,9200)*np.exp(-290*t))
 if name in ['hit','power']:
  for f in [477,526,741,975,1184]:
   y+=np.sin(2*np.pi*f*t)*np.exp(-t*28)*.112
  y+=noise(len(t),150,1000)*np.exp(-((t-.047)/.025)**2)*.052
 y+=.24*noise(len(t),65,235)*np.exp(-t*27)
 write(name,y,peak)
impact('hit',182,.74,1.3)
impact('power',158,.91,1.6)
impact('bounce',123,.56,.88)
impact('cord',72,.43,.86)
for i in range(3):
 t=np.arange(int(rate*.29))/rate
 y=.3*noise(len(t),48,158)*np.exp(-t*25)+noise(len(t),630,3500)*(.13*np.exp(-t*47)+.05*np.exp(-((t-.06)/.034)**2))
 write('sole'+str(i),y,.265)
def bed(rain):
 n=rate*9;t=np.arange(n)/rate
 if rain:
  y=.2*noise(n,350,3900)+.17*noise(n,1300,12300)+.24*noise(n,78,520)
  for i in range(1320):
   j=rng.integers(0,n-1100);q=t[:1100];f=rng.uniform(990,6400)
   y[j:j+1100]+=rng.random()*.84*np.sin(6.283*f*q*(1+q*11))*np.exp(-q*254)
 else:
  y=.28*noise(n,80,290)+.18*noise(n,270,880)+.043*noise(n,880,2500)
  for i in range(36):
   f=rng.integers(1460,3910)/9
   y+=np.sin(6.28318530718*f*t+rng.random()*4)*(.027+.021*np.sin(t*6.28318530718*rng.integers(1,15)/9))
 return y*(.76+.2*np.cos(2*np.pi*t/9)+.08*np.cos(6*np.pi*t/9))
for name,rain,peak in [('crowd',False,.1),('shower',True,.26)]:
 write(name,np.stack([bed(rain),bed(rain)],1),peak)
n=rate*3;t=np.arange(n)/rate
y=noise(n,230,1160)*.17
for i in range(920):
 j=rng.integers(0,n-1700);q=t[:1700]
 y[j:j+1700]+=rng.random()*(noise(len(q),430,2250)+noise(len(q),2100,8700)*.3)*np.exp(-121*q)
write('applause',y*(1-np.exp(-t*6))**2*np.maximum(0,1-t/3)**1.5,.63)
