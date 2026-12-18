import json
from multiprocessing import Pool
import econ_v2_model as e
S={'base_G1':dict(curve='G1'),'G2':dict(curve='G2'),
 'loot0':dict(war_loot=0),'loot10':dict(war_loot=.10),'nowar':dict(war=False),
 'iron_none':dict(iron_upkeep=0),'iron_175':dict(iron_upkeep=175),'iron_350':dict(iron_upkeep=350),
 'cap90':dict(spd_cap=90),'cap360':dict(spd_cap=360),'cap_none':dict(spd_cap=None),'cap_none_G2':dict(curve='G2',spd_cap=None),'cap360_G2':dict(curve='G2',spd_cap=360),'cap180_G2':dict(curve='G2'),
 'spend30':dict(paid_spd=30),'spend180':dict(paid_spd=180),'spend600':dict(paid_spd=600),'whale10pct':dict(whale_share=.10),'whale10pct_nocap':dict(whale_share=.10,spd_cap=None),'nowhale':dict(whale_share=0)}
def go(k):return k,e.run(**S[k])
if __name__=='__main__':
    with Pool(2) as p:r=dict(p.map(go,sorted(S)))
    json.dump(r,open('econ_v2_results.json','w'))
    print('done',len(r))
