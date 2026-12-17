# الدفعة 11: مقارنة منحنيات أزمنة البناء (الحالي، B=2.1 بعد L12، G1/G2/G3 متدرجة) + حوض حديد + تكلفة حروب. محاكاة فقط، لا تطبيق. بذور 41/42.
import json,time
from multiprocessing import Pool
import batch11_model as m
C=dict(cur=m.t_cur,G1=m.t_G1,G2=m.t_G2,G3=m.t_G3,B=m.t_B)
SC={}
for c in C:SC[f'{c}_s41']=dict(tf=c,seed=41,whale_share=.03)
SC['G1_s42']=dict(tf='G1',seed=42,whale_share=.03);SC['G2_s42']=dict(tf='G2',seed=42,whale_share=.03)
for c in ('G1','G2','B'):SC[f'{c}_cap180_s41']=dict(tf=c,seed=41,whale_share=.03,spd_cap=180)
for u in (100,300,600):SC[f'G1_iron{u}_s41']=dict(tf='G1',seed=41,whale_share=.03,iron_upkeep=u)
SC['G1_loot5_s41']=dict(tf='G1',seed=41,whale_share=.03,war_loot=.05);SC['cur_loot5_s41']=dict(tf='cur',seed=41,whale_share=.03,war_loot=.05)
SC['G1_nofree_N5000_s41']=dict(tf='G1',seed=41,whale_share=.03,N=5000)
def go(k):
    a=dict(SC[k]);tf=a.pop('tf');t=time.time()
    r=m.run(label=k,EC=True,PR=True,tfn=C[tf],**{'N':1000,**a});r['runtime_s']=round(time.time()-t,1);r['tf']=tf
    json.dump(r,open(f'batch11_{k}.json','w'));return k,r['runtime_s']
if __name__=='__main__':
    with Pool(2) as p:
        for k,s in p.imap_unordered(go,sorted(SC,key=lambda x:-('N5000' in x))):print(k,s,flush=True)
