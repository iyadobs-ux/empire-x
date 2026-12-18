import sys,json,statistics as st
from multiprocessing import Pool
sys.path.insert(0,'.')
import econ_v5_model as M
SEEDS=[51,52,53,54,55];N=400
TIER=dict(iron_t=(100,250,200),start_pack=10000,start_days=14)
SC={
'current':{},
'P1':dict(gcl=1.30),'P2':dict(iron=210),'P1+P2':dict(gcl=1.30,iron=210),
'P2tier+starter':TIER,'P1+P2tier+starter':dict(gcl=1.30,**TIER),
'vsink_opt':dict(vsink=.5),'vsink_opt+P1':dict(gcl=1.30,vsink=.5),
'cap72':dict(cap72=2),'insure':dict(insure=.5),'catchup':dict(catch=60),
'recovery_all':dict(cap72=2,insure=.5,catch=60),
'alliance':dict(ally=1),'alliance+cap72':dict(ally=1,cap72=2),
'trade':dict(trade=1),
'REC_candidate':dict(gcl=1.30,vsink=.5,cap72=2,insure=.5,catch=60,ally=1,trade=1,**TIER),
}
HZ=[30,90,180,365]
def job(a):
    n,s=a;o,P,_=M.run(N=N,days=365,seed=s,**SC[n]);r={}
    for h in HZ:
        x=o[h];r[h]={k:x.get(k) for k in('levels','quit','def5','def72','rep_pair','rev','gold_med','iron_med','vsunk_med','corr_spend_progress')}
    r['gw']=o[365].get('gw');return n,s,r
if __name__=='__main__':
    with Pool(2) as p:res=p.map(job,[(n,s) for n in SC for s in SEEDS])
    out={}
    for n,s,r in res:out.setdefault(n,[]).append(r)
    json.dump(out,open('econ_v5_results.json','w'))
    def m(n,h,f,sub=None):
        v=[(r[h][f][sub] if sub else r[h][f]) for r in out[n] if r[h].get(f) is not None];return (st.mean(v),st.pstdev(v)) if v else (0,0)
    print('scenario|lvl365|sd|quit365|def5_180|def5_365|def72|rep_pair|rev|gold_med|iron_med')
    for n in SC:
        print(n,*[('%.3g±%.2g'%m(n,h,f,sub)) for h,f,sub in [(365,'levels','med'),(365,'quit',None),(180,'def5',None),(365,'def5',None),(365,'def72',None),(365,'rep_pair',None),(365,'rev',None),(365,'gold_med',None),(365,'iron_med',None)]],sep=' | ')
