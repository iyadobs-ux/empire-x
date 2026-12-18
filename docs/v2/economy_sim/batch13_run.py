# الدفعة 13: اختبارات الاقتصاد المحلية (لا تطبيق خارجي). حديد 175/مستوى/يوم (يراعي مستويات اللاعب)، غنائم 5%، سقف 180، 365 يومًا.
import json,time,sys
from multiprocessing import Pool
import batch11_model as m
C=dict(G1=m.t_G1,G2=m.t_G2)
SC={}
for c in ('G1','G2'):
    SC[f'{c}_iron175_loot5_cap180_whale3']=dict(tf=c,seed=51,whale_share=.03,iron_upkeep=175,war_loot=.05,spd_cap=180)
    SC[f'{c}_iron175_loot5_cap180_nowhale']=dict(tf=c,seed=51,whale_share=0.0,iron_upkeep=175,war_loot=.05,spd_cap=180)
SC['G1_iron175_loot5_nocap_whale3']=dict(tf='G1',seed=51,whale_share=.03,iron_upkeep=175,war_loot=.05)
SC['G1_noiron_loot5_cap180_whale3']=dict(tf='G1',seed=51,whale_share=.03,war_loot=.05,spd_cap=180)
def go(k):
    a=dict(SC[k]);tf=a.pop('tf');t=time.time()
    r=m.run(label=k,EC=True,PR=True,tfn=C[tf],**{'N':1000,**a});r['runtime_s']=round(time.time()-t,1);r['tf']=tf
    json.dump(r,open(f'batch13_{k}.json','w'));return k,r['runtime_s']
if __name__=='__main__':
    with Pool(2) as p:
        for k,s in p.imap_unordered(go,sorted(SC)):print(k,s,flush=True)
