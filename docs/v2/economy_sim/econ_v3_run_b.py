import json
from multiprocessing import Pool
import econ_v3_model as e
S={'sinkd_none':dict(gcl=1.30),'sinkd_20_10':dict(gcl=1.30,sink=.10,sink_days=20),'sinkd_20_25':dict(gcl=1.30,sink=.25,sink_days=20),'sinkd_60_10':dict(gcl=1.30,sink=.10,sink_days=60)}
def go(k):return k,e.run(**S[k])
if __name__=='__main__':
    with Pool(2) as p:r=dict(p.map(go,sorted(S)))
    json.dump(r,open('econ_v3_results_b.json','w'));print('done')
