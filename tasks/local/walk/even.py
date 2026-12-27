# eye movement per picture while the stick is held (what the player sees): jump = change of step length/direction from one picture to the next, cm
import sys,csv
for f in sys.argv[1:]:
    r=[list(map(float,x)) for x in csv.reader(open(f)) if len(x)==12]; S=[]
    for a,b in zip(r,r[1:]): S.append(((b[2]-a[2])*100,(b[4]-a[4])*100,(b[3]-a[3])*100))
    K={'free':[],'wall':[],'guests':[]}; back=0; worst=[]
    for i in range(1,len(S)):
        if r[i][8]<.5 or r[i+1][8]<.5: continue
        a,b=S[i-1],S[i]; j=((a[0]-b[0])**2+(a[1]-b[1])**2)**.5
        if j>60: continue
        k='wall' if r[i][10] or r[i+1][10] else 'guests' if r[i+1][9] else 'free'
        K[k].append(j); worst.append((j,i)); back+= a[0]*b[0]+a[1]*b[1]<-.5
    print('==',f.split('/')[-1],'pictures that go backwards',back)
    for k,v in K.items():
        if len(v)>20:
            v.sort(); n=len(v); print('  %-6s n %4d change per picture: median %.2f p90 %.2f p99 %.2f max %.1f cm | over 1.5 cm: %.0f%%'%(k,n,v[n//2],v[n*9//10],v[n*99//100],v[-1],100*sum(x>1.5 for x in v)/n))
