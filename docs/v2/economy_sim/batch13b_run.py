# الدفعة 13 (ب): عزل G1/G2 وغنائم 5% وسقف 180 ومستويات الإنفاق. محلي فقط؛ لا تطبيق خارجي. N=600، 365 يومًا، seed 51.
import json,time
from multiprocessing import Pool
import batch11_model as m
C=dict(G1=m.t_G1,G2=m.t_G2)
B=dict(seed=51,iron_upkeep=175,war_loot=.05,spd_cap=180,whale_share=.10)
SC={}
for g in ('G1','G2'):
    SC[f'tier_{g}']=dict(tf=g,**B)
SC['cap_none']=dict(tf='G1',**{**B,'spd_cap':None})
SC['cap_180_spd600']=dict(tf='G1',**{**B,'paid_spd':600})
SC['cap_none_spd600']=dict(tf='G1',**{**B,'paid_spd':600,'spd_cap':None})
for l in (0,.05,.10):SC[f'loot_{int(l*100)}']=dict(tf='G1',**{**B,'war_loot':l})
SC['loot_nowar']=dict(tf='G1',**{**B,'war':False})
for s in (30,180):SC[f'spend_{s}']=dict(tf='G1',**{**B,'paid_spd':s})
def go(k):
    a=dict(SC[k]);tf=a.pop('tf');t=time.time()
    r=m.run(label=k,EC=True,PR=True,tfn=C[tf],N=600,**a);json.dump(r,open(f'batch13b_{k}.json','w'));return k,round(time.time()-t)
if __name__=='__main__':
    with Pool(2) as p:
        for k,s in p.imap_unordered(go,sorted(SC)):print(k,s,flush=True)
