# نموذج الدفعة 4 (v2): أنماط لاعبين، 30/60/90 يومًا، وسيط/أفضل/أسوأ، مصارف ومراحل نموذجية فقط (لا قاعدة بيانات).
import random, statistics as st, json, sys
B={'hq':(None,0,{'gold':3000,'wood':1500,'stone':1000},120,1),
'treasury':('gold',900,{'gold':1200,'wood':600,'stone':400},60,1),
'farm':('food',600,{'gold':1000,'wood':800},60,1),
'lumberyard':('wood',500,{'gold':1000,'stone':500},60,1),
'quarry':('stone',350,{'gold':1200,'wood':800},75,1),
'mine':('iron',250,{'gold':1800,'wood':1000,'stone':800},90,2),
'market':('gold',700,{'gold':2000,'wood':1200,'stone':800},100,3)}
GC,GO=1.45,1.16
ARCH=[('free_low',.35,1,False),('free_mid',.35,3,False),('free_active',.25,8,False),('paid',.05,4,True)]  # (اسم، نسبة، دخولات/يوم، مدفوع)
def slots(hq,q): return (1+(hq>=4)+(hq>=8)) if q else 1
def run(N,gt,days=180,queue=True,sink=False,research=0.0,spd_min=60,seed=1,snap=(30,60,90,180),tfn=None,free_spd=0):
    R=random.Random(seed);P=[];x=0
    for i in range(N):
        u=R.random();a=None;c=0
        for nm,sh,lg,pd in ARCH:
            c+=sh
            if u<c: a=(nm,lg,pd);break
        a=a or ARCH[-1][0:1]+(ARCH[-1][2],ARCH[-1][3])
        P.append(dict(a=a[0],lg=a[1],paid=a[2],lv={k:0 for k in B},res=dict(gold=20000,wood=10000,stone=8000,iron=2000,food=5000),bank=dict(gold=0,wood=0,stone=0,iron=0,food=0),q=[],pool=0,spent=0,rate=None,usedp=0))
        P[-1]['lv']['hq']=1
    def rate(p):
        r=dict(gold=0,wood=0,stone=0,iron=0,food=0)
        for c,(res,bo,_,_,u) in B.items():
            L=p['lv'][c]
            if res and L>0:r[res]+=bo*GO**(L-1)
        return r
    cost=lambda c,L:{k:v*GC**L for k,v in B[c][2].items()}
    def pick(p):
        hq=p['lv']['hq'];best=None
        for c in B:
            L=p['lv'][c]
            if L>=30 or B[c][4]>hq or (c!='hq' and L>=hq+2) or any(q[1]==c for q in p['q']):continue
            cs=cost(c,L)
            if any(p['res'][k]<v for k,v in cs.items()):continue
            gain=(B[c][1]*GO**L*(1-1/GO)) if B[c][0] and L>0 else (B[c][1] if B[c][0] else 0)
            sc=sum(cs.values())/gain if gain>0 else (sum(cs.values())/200 if c=='hq' else 1e9)
            if best is None or sc<best[0]:best=(sc,c,cs)
        return best
    out={}
    for p in P:p['rate']=rate(p)
    for h in range(days*24):
        d=h//24
        for p in P:
            r=p['rate']
            for k in r:p['bank'][k]=min(p['bank'][k]+r[k],r[k]*12)
            ch=False
            while p['q'] and p['q'][0][0]<=h:
                _,c,_=p['q'].pop(0);p['lv'][c]+=1;ch=True
            if ch:p['rate']=rate(p)
            if sink and (p['lv']['hq']>0):
                L=sum(p['lv'].values());m=2*max(L-10,0)**1.3
                lev=max(0,p['res']['gold']-150000*p['lv']['hq'])*0.004
                p['res']['gold']=max(0,p['res']['gold']-m-lev)
            if h%24==0:p['pool']=(spd_min if p['paid'] else 0)+free_spd
            if R.random()<p['lg']/24:
                for k in p['res']:p['res'][k]+=p['bank'][k];p['bank'][k]=0
                if research:
                    pay=p['res']['gold']*research*0.1;p['res']['gold']-=pay   # أبحاث: نسبة من الذهب عند كل دخول (افتراض)
                if p['pool']>0 and p['q']:
                    s=min(p['pool']/60,max(0,p['q'][0][0]-h));p['pool']-=s*60
                    if p['paid'] and spd_min+free_spd>0:p['usedp']+=s*60*spd_min/(spd_min+free_spd)
                    p['q']=[(e-s,c,cs) for e,c,cs in p['q']]
                while len(p['q'])<slots(p['lv']['hq'],queue):
                    b=pick(p)
                    if not b:break
                    _,c,cs=b
                    for k,v in cs.items():p['res'][k]-=v
                    t=(tfn(B[c][3],p['lv'][c]) if tfn else B[c][3]*gt**p['lv'][c])/3600
                    p['q'].append(((p['q'][-1][0] if p['q'] else h)+t,c,cs))
        if (d+1) in snap and h%24==23:
            def S(v):
                v=sorted(v);n=len(v);return dict(min=round(v[0],1),p10=round(v[int(.1*n)],1),med=round(st.median(v),1),mean=round(st.mean(v),1),p90=round(v[int(.9*n)],1),max=round(v[-1],1))
            by={}
            for nm,_,_,_ in ARCH:
                g=[p for p in P if p['a']==nm]
                if g:by[nm]=dict(hq=S([p['lv']['hq'] for p in g]),levels=S([sum(p['lv'].values()) for p in g]))
            out[d+1]=dict(hq=S([p['lv']['hq'] for p in P]),gold_stock=S([p['res']['gold'] for p in P]),gold_rate=S([p['rate']['gold'] for p in P]),gold_total=round(sum(p['res']['gold'] for p in P)),rev_sar_per_paid=round(st.mean([p['usedp'] for p in P if p['paid']] or [0])*2.99/60,1),by=by)
    return dict(N=N,gt=gt,curve=getattr(tfn,'__name__','base'),queue=queue,sink=sink,research=research,res=out)
if __name__=='__main__':
    sc=[]
    for N in (100,300,1000):sc.append(dict(N=N,gt=1.12))
    sc+= [dict(N=300,gt=1.20),dict(N=300,gt=1.28),dict(N=1000,gt=1.28),dict(N=300,gt=1.28,sink=True),dict(N=300,gt=1.28,sink=True,research=.5),dict(N=300,gt=1.28,queue=False),dict(N=300,gt=1.28,spd_min=0),dict(N=300,gt=1.28,spd_min=180),dict(N=300,gt=1.12,sink=True)]
    res=[]
    for s in sc:
        r=run(**s);res.append(r);print(s,{d:(v['hq']['med'],v['gold_stock']['med']) for d,v in r['res'].items()},flush=True)
    json.dump(res,open('batch4_model2_results.json','w'),indent=1)
