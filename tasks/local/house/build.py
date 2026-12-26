import json,base64,io,os
from PIL import Image
H='/Users/deerman/.claude/jobs/9023fc81/tmp/house/'
def webp(p,**k):
    o=io.BytesIO(); m=Image.open(p); m.save(o,'WEBP',**k); return 'data:image/webp;base64,'+base64.b64encode(o.getvalue()).decode()
D={k:['data:image/webp;base64,'+s for s in json.load(open(H+'pack_%s.json'%k))] for k in 'ABD'}
D['chat']=webp(H+'chat.png',lossless=True)
D['c_table']=webp(H+'c_table.png',quality=88)
for k in ('mug','cap','pen'): D['c_'+k]=webp(H+'cs_%s.png'%k,lossless=True)
s=open(H+'page.html').read().replace('/*CJS*/',open(H+'c.js').read()).replace('/*DATA*/null',json.dumps(D))
out='/Users/deerman/Desktop/projects/game/docs/designs/house_loading.html'
open(out,'w').write(s); print(os.path.getsize(out)/1e6,'MB', {k:round(len(json.dumps(v))/1e6,2) for k,v in D.items()})
