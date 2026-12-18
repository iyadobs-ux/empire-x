# الدفعة 13 (إغلاق الاقتصاد): سقف هزائم 72س N∈{0,1,2,3,4} × معدلات هجوم {2,4,8,15}% × 5 بذور؛ ثم شرائح الحديد. محلي فقط.
import sys,json,statistics as st
from multiprocessing import Pool
sys.path.insert(0,'.')
import econ_v5_model as M
SEEDS=[51,52,53,54,55];N=400
BASE=dict(iron=175,start_pack=10000,start_days=14)
def stats(o,P):
    x=o[365];h=[p['max72'] for p in P]
    return dict(levels=x['levels']['med'],p10=x['levels']['p10'],quit=x['quit'],def5=x['def5'],def5_free=x['def5_free'],battles=x['battles'],
      m2=sum(v>=2 for v in h)/len(P),m3=sum(v>=3 for v in h)/len(P),mx=max(h),iron_med=x['iron_med'],gold_med=x['gold_med'],
      starved=round(sum(p['res']['iron']<1000 for p in P)/len(P),3),
      wins=sum(p['wins'] for p in P),rev=x['rev'],stag=x['stagnant30'],
      free_low_lv=x['by'].get('free_low',{}).get('levels'),free_low_starved=x['by'].get('free_low',{}).get('starved'))
def job(a):
    tag,kw,s=a;o,P,_=M.run(N=N,days=365,seed=s,**kw);return tag,s,stats(o,P)
if __name__=='__main__':
    mode=sys.argv[1];jobs=[]
    if mode=='cap':
        for atk in (.02,.04,.08,.15):
            for n in (0,1,2,3,4):jobs+=[(f'atk{atk}_N{n}',dict(BASE,atk=atk,cap72=n),s) for s in SEEDS]
    else:
        TIERS={'flat175':None,'flat120':dict(iron=120),'T1':dict(iron_b=[(60,60),(120,120),(180,180),(240,240),(1e9,300)]),
          'T2':dict(iron_b=[(60,40),(120,100),(180,160),(240,220),(1e9,280)]),'T3':dict(iron_b=[(60,80),(120,140),(180,200),(240,260),(1e9,320)]),
          'T4':dict(iron_b=[(60,50),(120,110),(180,170),(240,230),(1e9,300)]),'noiron':dict(iron=0)}
        for t,kw in TIERS.items():
            for atk in (.04,.15):
                k=dict(BASE,atk=atk,cap72=2);k.update(kw or {});jobs+=[(f'{t}_atk{atk}',k,s) for s in SEEDS]
    with Pool(2) as p:res=p.map(job,jobs)
    out={}
    for t,s,r in res:out.setdefault(t,[]).append(r)
    json.dump(out,open(f'batch13c_{mode}.json','w'))
    ks=['levels','quit','def5','m2','m3','mx','battles','iron_med','starved','free_low_lv','free_low_starved']
    for t,rs in out.items():print(t,*[ '%s=%.3g'%(k,st.mean([r[k] or 0 for r in rs])) for k in ks])
