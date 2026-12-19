"""Retrieve one forehand and one serve per player from THETIS."""
import json, subprocess, concurrent.futures, pathlib
sha='2c68a9426afb5a9528b8f7c58091fb8a254ccbea'
def get(url):
 return subprocess.check_output(['curl','-fsSL','--max-time','35','--retry','1',url])
tree=json.loads(get('https://api.github.com/repos/THETIS-dataset/dataset/git/trees/'+sha+'?recursive=1'))
def load(row):
 name=row['path']
 out=pathlib.Path(name.split('/')[-1])
 if not out.exists():
  for rev in [sha]:
   try:
    data=get('https://raw.githubusercontent.com/THETIS-dataset/dataset/'+rev+'/'+name)
    if len(data)==row['size'] and data[:4]==b'RIFF':
     out.write_bytes(data); break
   except subprocess.CalledProcessError:pass
 print(name,out.exists(),flush=True)
clips=[i for i in tree['tree'] if i['path'].startswith(('VIDEO_RGB/flat_service/','VIDEO_RGB/forehand_flat/')) and i['path'].endswith('_s1.avi') and int(i['path'].split('/')[-1].split('_')[0][1:]) in [1,3,5,7,9,12,14,17,20,23,28,31,32,34,36,38,40,43,46,48,50,52,54,55,2,11,21,35,45,53]]
with concurrent.futures.ThreadPoolExecutor(4) as pool:list(pool.map(load,clips))
