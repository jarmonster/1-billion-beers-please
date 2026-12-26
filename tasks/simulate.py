import math,random,sys,json
from multiprocessing import Pool
mean=lambda x:sum(x)/max(1,len(x))
# weight, walk s, work s, size in T (0 = danger only / receiver), flatmates?
K={"unclog":(1,18,27,1.4,1),"couple":(1.4,18,17,1,1),"puke":(1.6,40,40,1.4,1),"dj":(.6,55,20,0,0),"room5":(.6,50,20,0,0),"restock":(1,50,20,1,1),
   "bar":(1.5,15,60,1,0),"tidy":(1,35,15,.7,1),"fridge":(1,35,10,.7,1),"door":(1,25,55,0,1),"air":(0,20,40,0,1),"calm":(0,25,20,0,1)}
P={'slow':dict(walk=2.0,work=1.35,quick=.5,talk=.65,win=.35,mates=1,think=6,vol=.3),'medium':dict(walk=1.25,work=1.0,quick=.75,talk=.8,win=.55,mates=2,think=3,vol=1),'fast':dict(walk=.8,work=.75,quick=.92,talk=.92,win=.8,mates=3,think=1,vol=1)}
RED=dict(unclog=160,couple=160,puke=150,dj=90,room5=90,restock=150,bar=150,tidy=200,fridge=200,door=130,air=150,calm=90)
def n0(V):
    if V<1: return 2*V
    x=math.log10(min(V,10)); return 2+5*x-2*x*x
B=dict(g=.6,pace=1,only=.1,half=.5,shock=8,grow=1.006,cost=1,T=1800)
def aura_m(A,up): m=1+.75*A**.7 if A>0 else 1-.5*(-A)**.7; return m if up else 1/m
# Round 36: the emptier the house the less gains count, stress costs aura, nights end at T (600 s; PRO: open end, harder).
# Round 39: receivers + the bar shift of the slot are mandatory: independent (PRO: a second one 25 %, never three); a missed shift costs as
# much as a dead receiver (duty); NORMAL lasts 840 s.
def share(f): return 1 if f>=40 else .5+(f-20)*.025 if f>=20 else .1+(max(f,5)-5)*.4/15
def night(a):
    seed,c,who=a; r=random.Random(seed); u=c['u'];p=P.get(who)
    f=60.;V={'dj':1.,'room5':1.};tasks={};ev=10.;recv=0;dead={};mates=[];A=0.;log=[];talk=r.uniform(18,32);fight=-999;air=r.uniform(120,220)
    q=[];stock=16;cool=0;streak=0;serve=0;src=dict(music=0,tasks=0,receivers=0,events=0,bar=0);sp=dict(walk=0,work=0,talk=0,game=0,bar=0,idle=0)
    hold=0;hm='talk';shifts=0;left=1.;new=c.get('new',0);r39=c.get('r39',0);duty=0;late=0;pro=c.get('pro',0)
    def once(x,k='events'):
        nonlocal f
        x*=u/.074*aura_m(A,x>0)*((.4+.6*left) if x>0 and new else 1); src[k]+=x; f=max(0,min(100,f+x))
    def done(k,mine):
        nonlocal A,stock
        t0=tasks.pop(k,None)
        if t0 is None: return
        dead.pop(k,None)
        if k=='restock': stock=16
        if k=='calm':
            for v in V: V[v]=min(V[v],3)
        if mine: A=min(1,A+.12*max(.0,1-(t-t0)/RED[k])*(K[k][3] or 1))
    for t in range(1,c['T']):
        A-=math.copysign(min(abs(A),.0012),A)
        if new:
            left=max(share(f),left-.012) if left>share(f) else left   # about 1 guest per second at most
            A=max(-1,A-c.get('stress',.174)/60*.5/100*60*min(1,max(0,len(tasks)-1)/3))   # recorded: 10.5 stress per minute
            if t in ([270] if not pro else range(420,c['T'],420)): late=1
            if late and not(r39 and pro and len(dead)>1): late=0;tasks['bar']=t;duty=r39
        hard=min(3,1+t/1200) if pro else 1
        slow=(hold>0 and hm=='game') or (q and q[0][0] in('bar','shots'))
        for k in V:
            if k not in dead: V[k]=min(10,V[k]*c['grow'])
        n=len(tasks); ev-=(c['half'] if slow else 1)*hard
        if n<2: ev=min(ev,10*c['pace'])
        if ev<=0:
            ev=r.uniform(18,40)*c['pace']*(1+c['only']*n)
            ids=[k for k in K if K[k][0] and k not in tasks and not(k in dead or (k in V and recv>=5)) and not(k=='puke' and f<50) and not(k=='restock' and stock>12) and not(k in V and (r39 and pro and (len(dead)+duty>1 or len(dead)+duty and r.random()<.75) or new and not r39 and dead and r.random()<.75))]
            if n<8 and ids:
                k=r.choices(ids,[K[i][0] for i in ids])[0]; tasks[k]=t
                if k in V: recv+=1; dead[k]=V[k]; once(-c['shock'],'receivers')
        air-=1
        if air<=0 and 'air' not in tasks: tasks['air']=t; air=r.uniform(230,360)
        if max(V.values())>=10 and 'calm' not in tasks: tasks['calm']=t
        for m in mates[:]:
            if t>=m[0]:
                mates.remove(m)
                if r.random()<(.88 if t<800 else .5): done(m[1],False)
        cl={m[1] for m in mates}; cool-=1
        if p:
            if not(q and q[0][0] in('bar','shots')) : talk-=1
            if hold>0: hold-=1; sp['game' if hm=='game' else 'talk']+=1
            elif talk<=0 and not(q and q[0][0] in('bar','shots')):
                talk=r.uniform(105,130)*(1+max(0,-A)*(180/105-1));x=r.random();hm='talk';hold=14
                if x<.45: once(4 if r.random()<p['talk'] else -3)
                else:
                    y=r.random()
                    if y<.51: once(3 if r.random()<p['talk'] else -3)
                    elif y<.78:
                        if r.random()<.5:
                            hold=85;hm='game';w=r.random()<p['win']; once(6 if w else 1); A=max(-1,min(1,A+(.15 if w else -.06)))
                        else: hold=8;once(-3);A=max(-1,A-.04)
                    elif t-fight>130 and r.random()<.5:
                        hold=55;hm='game';fight=t;w=r.random()<p['win']+.1;once(15 if w else -15);A=max(-1,min(1,A+(.25 if w else -.18)))
                    else: once(2)
            elif q:
                q[0][1]-=1; w=q[0][0]
                sp['walk' if w=='walk' else 'bar' if w=='bar' else 'work']+=1
                if w=='bar': duty=0
                if w=='bar' and t>=serve and stock>0:
                    serve=t+r.uniform(5,8)*(.7+.3*p['work']); stock-=1
                    if r.random()<p['quick']: once(min(4,.8+.46*streak),'bar'); streak+=1
                    else: once(.8,'bar'); streak//=2
                if q[0][1]<=0:
                    x=q.pop(0)
                    if x[0]=='bar': cool=60;streak=0;shifts+=1
                    if x[2]: done(x[2],True)
            else:
                op=[k for k in tasks if k not in cl]
                cand=[k for k in op if K[k][4]]
                if max(V.values())>7 and 'calm' not in tasks and p['vol']==1 and r.random()<.02: q=[['walk',int(25*p['walk']),None]]; V={k:min(v,4) for k,v in V.items()}
                elif cand and len(mates)<p['mates'] and len(op)>1:
                    k=max(cand,key=lambda k:t-tasks[k]); mates.append((t+int((K[k][1]+K[k][2])*1.4*(1.3 if t>500 else 1)+12),k)); q=[['walk',5+p['think'],None]]
                elif op:
                    k=max(op,key=lambda k:(500 if k in dead or (k=='bar' and duty) else 0)+K[k][3]*100+(t-tasks[k]))
                    if k=='bar' and stock<6: k=[i for i in op if i!='bar'][0] if len(op)>1 else None
                    if k: q=[['walk',int(p['think']+K[k][1]*p['walk']*r.uniform(.8,1.3)),None],['bar' if k=='bar' else 'shots' if k=='door' else 'work',60 if k=='bar' else int(K[k][2]*p['work']*r.uniform(.8,1.25)),k]]; 
                    if k=='bar': tasks.pop('bar')
                    if not k: sp['idle']+=1
                elif stock>=8 and cool<=0: q=[['walk',int(15*p['walk']),None],['bar',60,None]]
                else: sp['idle']+=1
        mus=sum((-n0(dead[k]) if k in dead else n0(V[k]))/2 for k in V)-(n0(mean(V.values())) if duty else 0)
        T=c['cost']*hard*sum(K[k][3]*(.5+min(1,(t-t0)/RED[k]))*(.4 if k in cl else 1) for k,t0 in tasks.items() if not(k=='bar' and duty))
        d=mus-T; d=u*(c['g']*d*aura_m(A,True)*((.4+.6*left) if new else 1) if d>0 else d*aura_m(A,False)*(c['half'] if slow else 1))
        src['music' if d>0 else 'tasks']+=d; f=max(0,min(100,f+d)); log.append(round(f,1))
        lk=c['leak']*(1 if p is None else c['pl'])/60; f=max(0,f-lk); src['tasks']-=lk
        if p is None:
            talk-=1
            if talk<=0:
                talk=r.uniform(105,130)*(1+max(0,-A)*(180/105-1))
                once(-4 if r.random()<.62 else -9 if r.random()<.5 else -3)
        if f<=0: break
    return dict(t=t,log=log,src=src,sp=sp,shifts=shifts,A=A)
def many(c,who,n): return [night((s,c,who)) for s in range(n)]
def solve(c,target=4.):
    lo,hi=.01,1.
    for _ in range(12):
        m=(lo+hi)/2
        if mean([x['t'] for x in many(dict(c,u=m),None,40)])/60>target: lo=m
        else: hi=m
    return round(m,3)
def pct(v,q): v=sorted(v); return v[min(len(v)-1,int(q*len(v)))]

if __name__=="__main__":
    base=dict(B,u=.052,leak=1.6,pl=.6,only=0)
    with Pool(4) as pool:
        for name,c in (("before, open end",dict(base,T=1800)),("round 36, open end",dict(base,T=1800,new=1)),("round 36, NORMAL",dict(base,T=600,new=1)),("round 36, PRO",dict(base,T=3600,new=1,pro=1,cost=1.25)),
            ("round 39, BABY",dict(base,T=600,new=1,r39=1,pace=1.5,cost=1)),("round 39, NORMAL 14 min",dict(base,T=840,new=1,r39=1)),("round 39, PRO",dict(base,T=3600,new=1,pro=1,cost=1.25,r39=1))):
            print(name)
            for who in (None,'slow','medium','fast'):
                x=pool.map(night,[(sd,c,who) for sd in range(300)]); m=[y['t']/60 for y in x]
                print("  %-7s median %.1f  (%.1f-%.1f)  end or 10 min reached %d%%"%(who or 'nobody',pct(m,.5),pct(m,.1),pct(m,.9),100*mean([v>=min(c['T'],600 if c['T']>840 else c['T'])/60-.03 for v in m])),flush=True)
