# frames -> crisp pictures. A part is "own" (every frame complete, with its own palette) or "delta" (one palette, only what changed)
from PIL import Image
import numpy as np, io, glob, json, base64
H='/Users/deerman/.claude/jobs/9023fc81/tmp/house/'
def enc(rgba):
    o=io.BytesIO(); Image.fromarray(rgba).save(o,'WEBP',lossless=True,quality=50,method=3); return o.getvalue()
def pack(d, parts):
    fs=sorted(glob.glob(H+d+'/*.png')); ims=[Image.open(f).convert('RGB') for f in fs]; out=[]
    for a,b,mode,n in parts:
        seg=ims[a:b]; size=0; prev=None
        if mode=='delta':
            s=seg[::3]; big=Image.new('RGB',(384,240*len(s)))
            for i,m in enumerate(s): big.paste(m,(0,240*i))
            # rare bright colours count double: the lights are the point
            arr=np.array(big).reshape(-1,3).astype(int); sat=arr.max(1)-arr.min(1); hot=arr[sat>110]
            if len(hot): hot=hot[np.random.RandomState(1).choice(len(hot),min(len(hot)*3,len(arr)//3))]; w=384; k=len(hot)//w*w; big2=np.vstack([np.array(big),hot[:k].reshape(-1,w,3).astype(np.uint8)]) if k else np.array(big); big=Image.fromarray(big2)
            pal=big.quantize(n,method=0,kmeans=1,dither=0)
        for m in seg:
            q=m.quantize(palette=pal,dither=0) if mode=='delta' else m.quantize(n,method=0,kmeans=1,dither=0)
            c=np.array(q.convert('RGB')); rgba=np.dstack([c,np.full(c.shape[:2],255,np.uint8)])
            if mode=='delta' and prev is not None: rgba[(c==prev).all(2)]=0
            prev=c; e=enc(rgba); size+=len(e); out.append(base64.b64encode(e).decode())
        print(d,a,b,mode,n,size//1024,'KB',flush=True)
    json.dump(out,open(H+'pack_%s.json'%d,'w'))
import sys
P={'A':[(0,88,'own',38),(88,152,'delta',128),(152,172,'own',40)],
 'B':[(0,88,'delta',104),(88,128,'delta',112),(128,154,'delta',128)],
 'D':[(0,88,'delta',112),(88,136,'delta',112),(136,160,'delta',128)]}
for d in sys.argv[1:]: pack(d,P[d])
