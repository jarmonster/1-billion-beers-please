# python3 -I trace.py [folder]: how evenly the pictures came, the touches came in and the view turned and walked (scripts/local/trace.gd)
import sys,os,csv,glob,statistics as st
d=sys.argv[1] if len(sys.argv)>1 else os.path.expanduser('~/Library/Application Support/Godot/app_userdata/1 Billion Beers Please/trace')
q=lambda v,p: sorted(v)[min(len(v)-1,int(len(v)*p))]
def spread(n,v): print('  %-34s median %.1f p90 %.1f p99 %.1f max %.0f ms'%(n,q(v,.5),q(v,.9),q(v,.99),max(v)))
S=[x for x in csv.reader(open(d+'/shell.csv')) if len(x)>2]
R=[(int(x[0]),[int(y) for y in x[2:]]) for x in S if x[1]=='r' and len(x)>3]
R=[x for x in R if sum(x[1])>0 or 1][60:]
print('screen',len(R),'refreshes'); spread('between refreshes',[(b[0]-a[0])/1000 for a,b in zip(R,R[1:])])
def speeds(H):   # walking speed (m/s) picture by picture: a step of movement is always as long, whenever the picture came
    step=[int(b[1])-int(a[1]) for a,b in zip(H,H[1:])]
    gap=[(int(b[0])-int(a[0]))/1e6 for a,b in zip(H,H[1:])]
    v=[]
    for i,(a,b) in enumerate(zip(H,H[1:])):
        lo,hi=max(i-30,0),i+31
        hz=min((20,30,40,60),key=lambda h:abs(h-sum(step[lo:hi])/max(sum(gap[lo:hi]),1e-6)))
        x=((float(b[2])-float(a[2]))**2+(float(b[4])-float(a[4]))**2)**.5
        v.append(x*hz/step[i] if step[i] else 0.0)
    v=[0 if x>15 else x for x in v]   # (moved there: a new place, not walking)
    P=H[1:]; N=len(v)
    held=lambda i: float(P[i][7])>.3
    n=0; secs=[]; i=0
    while i<N-1:
        k=next((k for k in (1,2,3) if i+k<N and v[i]-v[i+k]>1.5 and all(held(j) for j in range(i,i+k+1))),0)
        if not k: i+=1; continue
        j=i+k
        while j<N-1 and held(j) and v[j]<.9*v[i]: j+=1
        n+=1; secs.append((int(P[j][0])-int(P[i][0]))/1e6); i=j
    print('  slowdowns with the stick held      %d, %.1f s until back (median %.2f), stick held %.1f s'%(n,sum(secs),q(secs,.5) if secs else 0,sum(gap[i] for i in range(N) if held(i) and gap[i]<1)))
    d=[b-a for a,b in zip(v,v[1:])]   # d[i]: into picture i+1 of v
    def kind(i):   # pictures i..i+2 of v: what was there
        near=[P[j] for j in (i,i+1,i+2) if j<N]
        if len(P[0])<12: return 'all'
        return 'wall' if any(int(r[10]) for r in near) else 'guest' if any(float(r[11])>0 for r in near) else 'other'
    F=[kind(i) for i in range(len(d)-1) if d[i]*d[i+1]<0 and min(abs(d[i]),abs(d[i+1]))>.25 and held(i) and held(i+1) and held(i+2)]
    print('  speed flips                        %d (%s)'%(len(F),', '.join('%s %d'%(k,F.count(k)) for k in sorted(set(F)))))
    J={'wall':[],'guest':[],'other':[]} if len(P[0])>=12 else {'all':[]}
    for i,x in enumerate(d):
        if abs(x)<=.8: continue
        k=kind(i)
        J[k].append(abs(x))
    print('  speed jumps over 0.8 m/s a picture '+' | '.join('%s %d%s'%(k,len(j),' (max %.1f)'%max(j) if j else '') for k,j in J.items()))
for f in sorted(glob.glob(d+'/p*.csv')):
    n=int(os.path.basename(f)[1:-4]); P=[x for x in csv.reader(open(f)) if len(x) in (9,10,12)]
    if len(P)<60: continue
    print('player',n)
    H=[x for x in P if x[8]=='house']; ts=[int(x[0]) for x in H]
    spread('between pictures',[g for g in ((b-a)/1000 for a,b in zip(ts,ts[1:])) if g<3000] or [0])
    if H:
        W=[x for x in R if len(x[1])>=n][-len(H):]   # (every program has a clock of its own: the last ones, without the loading)
        t0=W[0][0]; T=[(x[0]-t0)/1e6 for x in W if x[1][n-1]==0]; end=(W[-1][0]-t0)/1e6
        late=[t for t in T if t>=3]
        print('  refreshes without a new picture    %d of %d (%.1f%%) | first 3 s: %d, after: %d in %.1f s (%.2f per 10 s) | first 20 s: %d'%(len(T),len(W),100*len(T)/len(W),len(T)-len(late),len(late),end-3,10*len(late)/max(end-3,1),sum(t<20 for t in T)))
        per=[0]*(int(end)+1)
        for t in T: per[int(t)]+=1
        print('  repeats in each second             '+' '.join(map(str,per)))
    print('  steps per picture                 ',{k:sum(int(b[1])-int(a[1])==k for a,b in zip(H,H[1:])) for k in range(4)})
    for t,nm in (('l','look'),('s','stick')):
        T=[int(x[0]) for x in S if x[1]=='t' and int(x[2])==n and x[3]==t]
        g=[(b-a)/1000 for a,b in zip(T,T[1:]) if b-a<250000]
        if len(g)>20: spread('between %s messages'%nm,g)
    turn=[]; 
    for a,b in zip(H,H[1:]): turn.append(((float(b[5])-float(a[5])+3.14159)%6.28318-3.14159)*57.3)
    j=[];z=0;m=0
    for i in range(3,len(turn)-3):
        w=turn[i-3:i+4]; mean=abs(sum(w))/7
        if mean<.4 or max(map(abs,w))>30: continue
        m+=1; z+=abs(turn[i])<.02; j.append(abs(turn[i]-turn[i-1])/mean)
    if m>20: print('  turning: %d pictures, without any turn %.0f%%, change from picture to picture %.0f%% of the turn'%(m,100*z/m,100*st.mean(j)))
    s=[((float(b[2])-float(a[2]))*100,(float(b[4])-float(a[4]))*100) for a,b in zip(H,H[1:])]
    k=[((x[0]-y[0])**2+(x[1]-y[1])**2)**.5 for i,(x,y) in enumerate(zip(s,s[1:])) if float(H[i][7])>.3 and float(H[i+2][7])>.3]
    if len(k)>20: print('  walking: %d pictures, change of step median %.2f p90 %.2f p99 %.1f cm, over 1.5 cm %.0f%%'%(len(k),q(k,.5),q(k,.9),q(k,.99),100*sum(x>1.5 for x in k)/len(k)))
    if len(H)>10: speeds(H)
    A=[(float(x[3]),float(x[4])) for x in S if x[1]=='a' and int(x[2])==n]
    if A: print('  aim: %d looks, picture lay there median %.1f ms, off median %.1f p90 %.1f ms, over 2.5 ms: %d'%(len(A),q([a for a,o in A],.5),q([abs(o) for a,o in A],.5),q([abs(o) for a,o in A],.9),sum(abs(o)>2.5 for a,o in A)))
    W_=[int(x[0])/1000-float(x[6]) for x in S if x[1]=='t' and int(x[2])==n and x[3]=='l' and len(x)>6 and float(x[6])!=0]
    if len(W_)>20:
        m=q(W_,.5); e=[w-m for w in W_]
        print('  Wi-Fi: look messages %d, arrival minus phone time: sd %.1f ms, p90 off %.1f max %.0f ms'%(len(e),st.pstdev(e),q([abs(v) for v in e],.9),max(map(abs,e))))
