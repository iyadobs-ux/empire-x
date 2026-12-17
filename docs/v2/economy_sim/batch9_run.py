# الدفعة 9: سيناريوهات إضافية على نموذج الدفعة 7 (معادلات فعلية بلا تعديل). دراسة محلية فقط. بذور ثابتة.
import sys,json,time
from multiprocessing import Pool
import batch7_model as m
SC={'A_base_s21':dict(N=1000,seed=21),'A_base_s22':dict(N=1000,seed=22),'A_base_s23':dict(N=1000,seed=23),
    'B_nowar_s21':dict(N=1000,seed=21,war=False),'C_whale2pct_s21':dict(N=1000,seed=21,whale_share=0.02),
    'D_nospeedadv_s21':dict(N=1000,seed=21,paid_spd=30),'E_N5000_s21':dict(N=5000,seed=21)}
def go(k):
    t=time.time();r=m.run(label=k,EC=True,PR=True,**SC[k]);r['runtime_s']=round(time.time()-t,1)
    json.dump(r,open(f'batch9_{k}.json','w'),indent=1);return k,r['runtime_s']
if __name__=='__main__':
    with Pool(2) as p:
        for k,s in p.imap_unordered(go,list(SC)):print(k,s,'s',flush=True)
