# الدفعة 13 (إغلاق نهائي): خط أساس مقابل إعدادات 0140 (T2 + N=2 + حزمة 10000/14 يومًا + إعفاء 14) عند 30/90/180/365 يومًا، 5 بذور. يعيد استخدام econ_v5_model بلا تعديل. محلي فقط.
import sys,json,statistics as st
from multiprocessing import Pool
sys.path.insert(0,'.')
import econ_v5_model as M
SEEDS=[51,52,53,54,55];N=400;HZ=[30,90,180,365]
T2=[(60,40),(120,100),(180,160),(240,220),(1e9,280)]
SC={'baseline':{},'0140_T2_N2':dict(iron_b=T2,cap72=2,start_pack=10000,start_days=14)}
def job(a):
    n,s=a;o,P,_=M.run(N=N,days=365,seed=s,**SC[n])
    return n,s,{h:dict(lvl=o[h]['levels']['med'],def5=o[h]['def5'],iron=o[h]['iron_med'],gold=o[h]['gold_med'],quit=o[h]['quit'],iron_sat=o[h].get('iron_sat')) for h in HZ}|{'starved':round(sum(p['res']['iron']<1000 for p in P)/len(P),3)}
if __name__=='__main__':
    with Pool(2) as p:res=p.map(job,[(n,s) for n in SC for s in SEEDS])
    out={}
    for n,s,r in res:out.setdefault(n,[]).append(r)
    json.dump(out,open('batch13_final.json','w'))
    m=lambda n,h,k:st.median([r[h][k] or 0 for r in out[n]])
    print('scenario|day|median_level|def5|iron_med|gold_med|quit|iron_sat')
    for n in SC:
        for h in HZ:print(n,h,*[('%.4g'%m(n,h,k)) for k in('lvl','def5','iron','gold','quit','iron_sat')],sep='|')
    for n in SC:print(n,'starved(iron<1000)@365=%.3g'%st.median([r['starved'] for r in out[n]]),'gold_infl_365/90=%.3g'%(m(n,365,'gold')/max(1,m(n,90,'gold'))))
