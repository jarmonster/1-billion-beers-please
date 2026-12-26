# makes data/local/house_{a,c,d}.film: u32 length, JSON {w,h,n:[build,loop,end],fps:[..],beat,frames:[[bytes,x,y,key]..]}, then the WebP pictures
import json,base64,struct,io,glob
import numpy as np
from PIL import Image
P='/Users/deerman/Desktop/projects/game/data/local/house_%s.film'
def save(k,w,h,n,fps,beat,fr):
    j=json.dumps({'w':w,'h':h,'n':n,'fps':fps,'beat':beat,'frames':[[len(b),x,y,q] for b,x,y,q in fr]},separators=(',',':')).encode()
    o=struct.pack('<I',len(j))+j+b''.join(f[0] for f in fr); open(P%k,'wb').write(o); print(k,len(fr),len(o)//1024,'KB')
for k,n,beat,keys in [('a',[88,64,20],1.0,set(range(89))|set(range(152,172))),('d',[88,48,24],.5,{0,88,136})]:
    d=[base64.b64decode(s) for s in json.load(open('pack_%s.json'%k.upper()))]
    save(k,384,240,n,[16,16,16],beat,[(b,0,0,int(i in keys)) for i,b in enumerate(d)])
def enc(a,**k):
    o=io.BytesIO(); Image.fromarray(a).save(o,'WEBP',method=4,**k); return o.getvalue()
fr=[]; prev=None; soft=False
for i,f in enumerate(sorted(glob.glob('C/*.png'))):
    a=np.array(Image.open(f).convert('RGB')); full=np.dstack([a,np.full(a.shape[:2],255,np.uint8)])
    if i in (0,65,123): prev=None; soft=False
    if prev is None: b=(enc(full,lossless=True) if i!=123 else enc(full,quality=88),0,0,1); 
    elif soft: b=(enc(full,quality=86),0,0,1)
    else:
        m=(a!=prev).any(2)
        if not m.any(): m[0,0]=True
        ys,xs=np.where(m); y0,y1,x0,x1=ys.min(),ys.max()+1,xs.min(),xs.max()+1
        r=full.copy(); r[~m]=0; b=(enc(r[y0:y1,x0:x1],lossless=True),int(x0),int(y0),0)
        if len(b[0])>70000: soft=True; b=(enc(full,quality=86),0,0,1)
    if i==123: b=(enc(full,lossless=True),0,0,1)
    fr.append(b); prev=a
save('c',640,400,[65,58,22],[12,12,16],.4,fr)
print([len(b[0])//1024 for b in fr])
