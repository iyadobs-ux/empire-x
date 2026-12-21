# الدفعة 13 جولة 4: أثر التسريع التراكمي (سقف 180 د/يوم) على المنافسة: لاعب مدفوع/حوت مقابل مجاني نشط عند 30/90/180/365 يومًا. محلي فقط.
import sys,json,statistics as st
from multiprocessing import Pool
sys.path.insert(0,'.')
import econ_v5_model as M
SEEDS=[51,52,53];N=300
BASE=dict(iron=175,start_pack=10000,start_days=14,cap72=2,atk=.04)
V={'cap180':dict(spd_cap=180),'cap60':dict(spd_cap=60),'nocap':dict(spd_cap=None),'cap180_nowhale':dict(spd_cap=180,whale_share=0)}
def job(a):
    tag,kw,s=a;o,P,_=M.run(N=N,days=365,seed=s,**dict(BASE,**kw));r={}
    for d in (30,90,180,365):
        by=o[d]['by'];r[d]={k:v['levels'] for k,v in by.items()};r[d]['all']=o[d]['levels']['med']
    return tag,r
if __name__=='__main__':
    jobs=[(t,kw,s) for t,kw in V.items() for s in SEEDS]
    with Pool(2) as p:res=p.map(job,jobs)
    out={}
    for t,r in res:out.setdefault(t,[]).append(r)
    agg={}
    for t,rs in out.items():
        agg[t]={d:{g:round(st.mean([r[d].get(g,0) for r in rs]),1) for g in rs[0][d]} for d in rs[0]}
    json.dump(agg,open('batch13e.json','w'),indent=1)
    for t,a in agg.items():
        for d,g in a.items():print(t,d,g)
