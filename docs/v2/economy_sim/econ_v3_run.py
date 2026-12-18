import json
from multiprocessing import Pool
import econ_v3_model as e
POL=dict(base={},ext=dict(ext=6),goals=dict(goals=20,events=.25),sink=dict(sink=.10),prot=dict(shield=48,weak=.3,rep=3,refund=.4))
ALL={**POL['prot'],**POL['sink'],**POL['goals'],**POL['ext']}
S={f'pol_{k}':v for k,v in POL.items()}
S['pol_all']=ALL
for i in (175,210,250,300,350):
    S[f'iron_{i}_base']=dict(iron=i);S[f'iron_{i}_all']=dict(ALL,iron=i)
for a in (.02,.04,.08,.15):
    S[f'atk_{int(a*100)}_base']=dict(atk=a);S[f'atk_{int(a*100)}_all']=dict(ALL,atk=a)
for g in (1.35,1.30,1.25):
    S[f'gcl_{g}']=dict(gcl=g);S[f'gcl_{g}_all']=dict(ALL,gcl=g)
S['gcl_1.30_ext_noall']=dict(gcl=1.30,ext=6)
def go(k):return k,e.run(**S[k])
if __name__=='__main__':
    with Pool(2) as p:r=dict(p.map(go,sorted(S)))
    json.dump(r,open('econ_v3_results.json','w'));print('done',len(r))
