import subprocess,ssl,urllib.request,urllib.error,http.client,uuid,json,tempfile,time
from pathlib import Path
with tempfile.TemporaryDirectory() as d:
 p=subprocess.Popen(['../Crosscourt.app/Contents/MacOS/Crosscourt','--link-test',d],stdout=subprocess.PIPE,text=True)
 try:
  url,token=p.stdout.readline().strip().split('#')
  cert=Path(d,'Public/Crosscourt.cer').read_bytes()
  ctx=ssl.create_default_context(cadata=cert)
  def request(req):return urllib.request.urlopen(req,context=ctx,timeout=3)
  assert b'Enable motion' in request(url).read()
  packet=dict(id=str(uuid.uuid4()),seq=1,time=20,gravity=[0,9,0],rate=[3,0,0],acceleration=[1,1,0],tap=0)
  def send(key):
   try:return request(urllib.request.Request(url+'motion',data=json.dumps(packet).encode(),headers={'X-Racket':key})).status
   except urllib.error.HTTPError as e:return e.code
  assert send('no')==403
  packet['rate']=[];assert send(token)==403;packet['rate']=[3,0,0]
  assert send(token)==204
  assert p.stdout.readline().strip()=='Accepted 1'
  first=packet['id'];packet['id']=str(uuid.uuid4())
  assert send(token)==403
  print('HTTPS trust, controller page, motion, session token and second device rejection passed')
  # The test server drops idle connections after 1.5 seconds. A streaming phone
  # must keep its one connection well past that, and a silent one must not.
  packet['id']=first
  link=http.client.HTTPSConnection(url.split('/')[2],context=ctx,timeout=3)
  slowest=0
  for i in range(120):
   start=time.time()
   packet['seq']=i+2
   link.request('POST','/motion',json.dumps(packet),{'X-Racket':token})
   r=link.getresponse();r.read()
   if i==0:plug=link.sock
   assert r.status==204 and link.sock is plug
   slowest=max(slowest,time.time()-start)
   time.sleep(0.02)
  plug.settimeout(4)
  assert plug.recv(1)==b''
  print('One connection carried 120 packets, slowest reply %.0f ms, then closed when idle'%(slowest*1000))
 finally:p.terminate();p.wait()
