# الدفعة 13 (جولة 4): لماذا ترتفع نسبة المهزومين ≥5 مع سقف N=2؟ وتخفيفات تقلل تكرار استهداف الخصم نفسه. محلي فقط.
import sys,json,statistics as st
from multiprocessing import Pool
sys.path.insert(0,'.')
import econ_v5_model as M
SEEDS=[51,52,53,54,55];N=400
BASE=dict(iron=175,start_pack=10000,start_days=14)
V={'nocap':dict(cap72=0),'cap2':dict(cap72=2),'cap2_rep2':dict(cap72=2,rep=2),'cap2_rep3':dict(cap72=2,rep=3),'cap2_decay50':dict(cap72=2,pair_decay=.5),
   'cap2_decay25':dict(cap72=2,pair_decay=.25),'cap2_pshield':dict(cap72=2,pshield=1),'cap2_rep3_decay50':dict(cap72=2,rep=3,pair_decay=.5),'nocap_rep3_decay50':dict(cap72=0,rep=3,pair_decay=.5)}
def gini(v):
    v=sorted(v);n=len(v);s=sum(v)
    return 0 if s==0 else sum((2*i-n+1)*x for i,x in enumerate(v))/(n*s)
def job(a):
    tag,kw,s=a;o,P,_=M.run(N=N,days=365,seed=s,**kw);x=o[365];L=[p['losses'] for p in P]
    return tag,dict(def5=x['def5'],def5_free=x['def5_free'],battles=x['battles'],losses_tot=sum(L),losses_max=max(L),gini=gini(L),zero=sum(l==0 for l in L)/N,
       ge10=sum(l>=10 for l in L)/N,rep_pair=x['rep_pair'],rep_rate=x['rep_rate'],quit=x['quit'],levels=x['levels']['med'],iron_med=x['iron_med'],gold_med=x['gold_med'],wins=sum(p['wins'] for p in P))
if __name__=='__main__':
    jobs=[(f'{t}_atk{a}',dict(BASE,atk=a,**kw),s) for t,kw in V.items() for a in (.04,.08) for s in SEEDS]
    with Pool(2) as p:res=p.map(job,jobs)
    out={}
    for t,r in res:out.setdefault(t,[]).append(r)
    json.dump(out,open('batch13d.json','w'))
    ks=['def5','def5_free','battles','losses_tot','losses_max','gini','zero','ge10','rep_pair','quit','levels']
    for t,rs in out.items():print(t,*['%s=%.3g'%(k,st.mean([r[k] or 0 for r in rs])) for k in ks])
