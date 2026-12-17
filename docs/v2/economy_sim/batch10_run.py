# الدفعة 10: محاكاة بالنموذج المُصلَح (batch10_model). t_cur = أزمنة البناء الفعلية في اللعبة (120ث×1.12^L)؛ t_B = منحنى أبطأ افتراضي. بذور ثابتة.
import json,time
from multiprocessing import Pool
import batch10_model as m
T=m.t_B
SC={}
for s in (31,32,33):SC[f'base_cur_N1000_s{s}']=dict(N=1000,seed=s)
SC['base_cur_N5000_s31']=dict(N=5000,seed=31)
SC['nowar_cur_N1000_s31']=dict(N=1000,seed=31,war=False)
SC['whale3_cur_N1000_s31']=dict(N=1000,seed=31,whale_share=.03)
SC['whale3_cap180_cur_N1000_s31']=dict(N=1000,seed=31,whale_share=.03,spd_cap=180)
for s in (31,32):SC[f'base_B_N1000_s{s}']=dict(N=1000,seed=s,tfn=T)
SC['whale3_B_N1000_s31']=dict(N=1000,seed=31,whale_share=.03,tfn=T)
SC['whale3_cap180_B_N1000_s31']=dict(N=1000,seed=31,whale_share=.03,spd_cap=180,tfn=T)
SC['paid0_B_N1000_s31']=dict(N=1000,seed=31,paid_spd=0,tfn=T)
SC['paid300_B_N1000_s31']=dict(N=1000,seed=31,paid_spd=300,tfn=T)
def go(k):
    t=time.time();r=m.run(label=k,EC=True,PR=True,**SC[k]);r['runtime_s']=round(time.time()-t,1)
    json.dump(r,open(f'batch10_{k}.json','w'));return k,r['runtime_s']
if __name__=='__main__':
    with Pool(2) as p:
        for k,s in p.imap_unordered(go,sorted(SC,key=lambda x:-('N5000' in x))):print(k,s,flush=True)
