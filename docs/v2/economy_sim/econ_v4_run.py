# الدفعة 13: مقارنة مشتركة للمقترحات P1..P4 مقابل الحالي + اختبارات سببية لـPay-to-Win. محلي فقط. [ف]=افتراض.
import json,sys,statistics as st
from multiprocessing import Pool
import econ_v4_model as M
P1=dict(gcl=1.30);P2=dict(iron=210);P3=dict(sink=.10,sink_days=20);P4=dict(weak=.5,rep=3,refund=.3,pshield=1)
def mix(*d):
    r={}
    for x in d:r.update(x)
    return r
SC={'cur':{},'P1':P1,'P2':P2,'P3':P3,'P4':P4,'P1+P2':mix(P1,P2),'P1+P4':mix(P1,P4),'P2+P4':mix(P2,P4),'P3+P4':mix(P3,P4),'ALL':mix(P1,P2,P3,P4)}
SEEDS=(51,52)
def gini(v):
    v=sorted(v);n=len(v);s=sum(v)
    return 0 if not s else (2*sum((i+1)*x for i,x in enumerate(v))/(n*s)-(n+1)/n)
def seg(P,pred):
    g=[p for p in P if pred(p)];return g
def metrics(out,P,days):
    lv=lambda p:sum(p['lv'].values())
    pw=lambda p:100*p['lv']['barracks']*(1+.1*p['lv']['hq'])
    free=lambda p:p['a'].startswith('free');paid=lambda p:p['a'].startswith('paid')
    segs=dict(free=free,paid_low=lambda p:p['a']=='paid_low',paid_mid=lambda p:p['a']=='paid_mid',paid_high=lambda p:p['a']=='paid_high',whale=lambda p:p['a']=='whale',low_act=lambda p:p['a']=='free_low',advanced=lambda p:p['a'] in('free_active','paid_high','whale'))
    r={}
    for k,f in segs.items():
        g=[p for p in P if f(p)]
        if not g:continue
        r[k]=dict(n=len(g),lvl=round(st.median(map(lv,g)),1),def5=round(sum(p['losses']>=5 for p in g)/len(g),3),wr=round(sum(p['wins'] for p in g)/max(1,sum(p['att'] for p in g)),3),
          active30=round(sum(sum(p['hist'])>=10 for p in g)/len(g),3),quit=round(sum(p['losses']>=3 and days-p['lastday']>=30 for p in g)/len(g),3),
          stag30=round(sum(days-p['lastday']>=30 for p in g)/len(g),3),paidmin=round(st.mean(p['paidmin'] for p in g)))
    r['gini']=round(gini([lv(p) for p in P]),4);r['gini_free']=round(gini([lv(p) for p in P if free(p)]),4)
    r['gap_paid_free']=round(st.median([lv(p) for p in P if paid(p) or p['a']=='whale'])-st.median([lv(p) for p in P if free(p)]),1)
    r['prest']=round(st.median([p['prest'] for p in P]))
    r['rev_min_per_player']=round(st.mean(p['paidmin'] for p in P))   # دقائق تسريع مدفوعة افتراضية → إيراد [ف] 0.02$/دقيقة
    r['alliance_conc']='غير مُنمذج'
    return r
def go(a):
    k,seed=a;out,P,_=M.run(seed=seed,**SC[k]);m=metrics(out,P,365)
    return k,seed,{str(d):{kk:v for kk,v in o.items() if kk!='by'} for d,o in out.items()},m
# اختبارات سببية: نفس البذرة، لاعبون متطابقون في النشاط (arch_lg)، إنفاق 0 مقابل مرتفع بالتناوب (split)
def causal(a):
    lg,spend,seed=a
    out,P,_=M.run(seed=seed,arch='x',arch_lg=lg,split=spend,whale_share=0,N=600,**{})
    lv=lambda p:sum(p['lv'].values());pw=lambda p:100*p['lv']['barracks']*(1+.1*p['lv']['hq'])
    A=[p for i,p in enumerate(P) if i%2==0];Bg=[p for i,p in enumerate(P) if i%2==1]
    def s(g):return dict(lvl=st.mean(map(lv,g)),pw=st.mean(map(pw,g)),wins=sum(p['wins'] for p in g),att=sum(p['att'] for p in g),loss=sum(p['losses'] for p in g),paid=st.mean(p['paidmin'] for p in g))
    # مواجهة مباشرة نهائية: احتمال فوز المنفق على غير المنفق بنفس الصيغة pa/(pa+pt)
    import itertools,random
    R=random.Random(seed);w=[]
    for _ in range(4000):
        x=R.choice(Bg);y=R.choice(A);pa=pw(x);pt=100*(y['lv']['barracks']+1)*(1+.1*y['lv']['hq'])+50;w.append(pa/(pa+pt))
    return lg,spend,seed,s(A),s(Bg),st.mean(w)
if __name__=='__main__':
    jobs=[(k,s) for k in SC for s in SEEDS]
    res={}
    with Pool(2) as p:
        for k,s,o,m in p.imap_unordered(go,jobs):res.setdefault(k,[]).append(dict(seed=s,snap=o,m=m));print(k,s,flush=True)
        cj=[(lg,sp,sd) for lg in (3,8) for sp in (60,180,2880) for sd in (51,52)]
        cres=list(p.imap_unordered(causal,cj))
    json.dump(dict(sc=res,causal=cres),open('econ_v4_results.json','w'),ensure_ascii=False)
