# نموذج اقتصاد مبسّط (ليس محرك قاعدة البيانات): صيغ building_defs الحقيقية، بوتات بسلوك بناء جشع.
# الاستخدام: python3 batch4_model.py   (محلي بالكامل، لا يلمس أي قاعدة)
import random, math, json, statistics as st
B={ # code:(res,base_out,cost,base_t,unlock)
'hq':(None,0,{'gold':3000,'wood':1500,'stone':1000},120,1),
'treasury':('gold',900,{'gold':1200,'wood':600,'stone':400},60,1),
'farm':('food',600,{'gold':1000,'wood':800},60,1),
'lumberyard':('wood',500,{'gold':1000,'stone':500},60,1),
'quarry':('stone',350,{'gold':1200,'wood':800},75,1),
'mine':('iron',250,{'gold':1800,'wood':1000,'stone':800},90,2),
'market':('gold',700,{'gold':2000,'wood':1200,'stone':800},100,3)}
GC,GO=1.45,1.16
def slots(hq): return 1+(hq>=4)+(hq>=8)
def run(N,gt,days=30,queue=True,seed=1,pay_share=0.05):
    R=random.Random(seed); P=[]
    for i in range(N):
        x=R.random(); logins=2 if x<.6 else 4 if x<.9 else 8
        P.append(dict(lv={c:0 for c in B},res=dict(gold=20000,wood=10000,stone=8000,iron=2000,food=5000),
          bank=dict(gold=0,wood=0,stone=0,iron=0,food=0),q=[],logins=logins,paid=(R.random()<pay_share),spd=0))
    for p in P: p['lv']['hq']=1
    def rate(p):
        r=dict(gold=0,wood=0,stone=0,iron=0,food=0)
        for c,(res,bo,_,_,u) in B.items():
            L=p['lv'][c]
            if res and L>0: r[res]+=bo*GO**(L-1)
        return r
    def cost(c,L): return {k:v*GC**L for k,v in B[c][2].items()}
    def dur(c,L): return B[c][3]*gt**L/ (1) # seconds
    def pick(p):
        best=None;hq=p['lv']['hq']
        for c in B:
            L=p['lv'][c]
            if L>=30 or B[c][4]>hq or (c!='hq' and L>=hq+2): continue
            if any(q[1]==c for q in p['q']): continue
            cs=cost(c,L);
            if any(p['res'][k]<v for k,v in cs.items()): continue
            gain=(B[c][1]*GO**L*(1-1/GO)) if B[c][0] and L>0 else (B[c][1] if B[c][0] else 0)
            sc=(sum(cs.values())/gain) if gain>0 else (sum(cs.values())/200 if c=='hq' else 1e9)
            if best is None or sc<best[0]: best=(sc,c,cs)
        return best
    log=[]
    for h in range(days*24):
        for p in P:
            r=rate(p)
            for k in r: p['bank'][k]=min(p['bank'][k]+r[k],r[k]*12)
            # إنهاء الطابور
            while p['q'] and p['q'][0][0]<=h:
                _,c,_=p['q'].pop(0); p['lv'][c]+=1
            # اقتراع الدخول
            if R.random()<p['logins']/24:
                for k in p['res']: p['res'][k]+=p['bank'][k]; p['bank'][k]=0
                if p['paid']: p['spd']=60*2  # دقيقتا تسريع يوميًا تُشترى (مبسّط: 120 دقيقة/يوم)
                while len(p['q'])<(slots(p['lv']['hq']) if queue else 1):
                    b=pick(p)
                    if not b: break
                    _,c,cs=b
                    for k,v in cs.items(): p['res'][k]-=v
                    t=dur(c,p['lv'][c])/3600
                    start=p['q'][-1][0] if p['q'] else h
                    p['q'].append((start+t,c,cs))
                if p['paid'] and p['q'] and h%24<2:   # يستهلك تسريعه على النشط
                    e,c,cs=p['q'][0]; p['q'][0]=(max(h,e-1.0),c,cs)  # ساعة تسريع/يوم
    hq=[p['lv']['hq'] for p in P]; paid=[p['lv']['hq'] for p in P if p['paid']]; free=[p['lv']['hq'] for p in P if not p['paid']]
    tot=[sum(p['lv'].values()) for p in P]
    gold=[p['res']['gold'] for p in P]
    out=[rate(p)['gold'] for p in P]
    return dict(N=N,gt=gt,queue=queue,hq_med=st.median(hq),hq_p90=sorted(hq)[int(.9*N)],levels_med=st.median(tot),
      gold_stock_med=round(st.median(gold)),gold_sum=round(sum(gold)),gold_rate_med=round(st.median(out)),
      paid_hq=round(st.mean(paid),2) if paid else None, free_hq=round(st.mean(free),2))
if __name__=='__main__':
    res=[]
    for N in (100,300,1000):
        for gt in (1.12,1.20):
            res.append(run(N,gt))
    for gt in (1.12,1.20): res.append(run(300,gt,queue=False))
    for r in res: print(r)
    json.dump(res,open('batch4_model_results.json','w'),indent=1)
