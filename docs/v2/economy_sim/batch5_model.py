# نموذج الدفعة 5: كل المباني الـ12، سقوف التخزين الفعلية (base_cap×1.4^(مستودع-1))، ضرائب، غذاء، حروب (نهب 10%/سقف 30% يوميًا)، تسريع مجاني/مدفوع.
# محلي بالكامل؛ ليس محرك قاعدة البيانات. لا يغيّر أي معادلة فعلية.
import random, statistics as st, json, sys
B={ # code:(res,base_out,cost,base_t,unlock)
'hq':(None,0,{'gold':3000,'wood':1500,'stone':1000},120,1),
'treasury':('gold',900,{'gold':1200,'wood':600,'stone':400},60,1),
'farm':('food',600,{'gold':1000,'wood':800},60,1),
'lumberyard':('wood',500,{'gold':1000,'stone':500},60,1),
'quarry':('stone',350,{'gold':1200,'wood':800},75,1),
'mine':('iron',250,{'gold':1800,'wood':1000,'stone':800},90,2),
'warehouse':(None,0,{'gold':2000,'wood':1500,'stone':1000},90,2),
'energy_plant':('energy',400,{'gold':2500,'iron':600,'stone':1200},120,3),
'water_well':('water',400,{'gold':1500,'stone':900},90,3),
'pharmacy':('medicine',120,{'gold':3000,'wood':1000,'stone':800},150,4),
'market':('gold',700,{'gold':2000,'wood':1200,'stone':800},100,3),
'barracks':(None,0,{'gold':2500,'iron':1000,'wood':1500},150,4)}
CAP={'gold':500000,'food':300000,'wood':300000,'stone':200000,'iron':150000,'energy':100000,'water':100000,'medicine':50000}
GC,GO=1.45,1.16
RES=list(CAP)
def t_cur(base,L): return base*1.12**L
def t_B(base,L): return base*1.12**L if L<=12 else base*1.12**12*2.1**(L-12)
ARCH=[('free_low',.35,1,0),('free_mid',.35,3,0),('free_active',.25,8,0),('paid',.05,4,60)]
def run(N=1000,tfn=t_cur,days=180,free_spd=30,paid_spd=60,whale_share=0.0,whale_spd=2880,war=True,sink=False,seed=7,snap=(30,60,90,180),label=''):
    R=random.Random(seed);P=[]
    for i in range(N):
        u=R.random();c=0;a=ARCH[-1]
        for x in ARCH:
            c+=x[1]
            if u<c:a=x;break
        w=R.random()<whale_share
        p=dict(a='whale' if w else a[0],lg=a[2] if not w else 4,sp=(whale_spd if w else (paid_spd if a[3] else 0)),paid=bool(a[3]) or w,
          lv={k:0 for k in B},res=dict(gold=20000,wood=10000,stone=8000,iron=2000,food=5000,energy=0,water=0,medicine=0),q=[],pool=0,usedp=0,used=0,
          rate=None,cap=None,bank=None,wins=0,losses=0,loot_in=0,loot_out=0,recs=[],rec=None,looted_24=[],troops=100)
        p['lv']['hq']=1;p['lv']['warehouse']=1;P.append(p)
    def calc(p):
        r={k:0 for k in RES}
        for c,(res,bo,_,_,u) in B.items():
            L=p['lv'][c]
            if res and L>0:r[res]+=bo*GO**(L-1)
        hq=p['lv']['hq'];pop=8000+2000*hq
        r['gold']+=pop*0.15*0.5*0.85;r['food']-=pop*0.01
        p['rate']=r;m=1.4**(max(p['lv']['warehouse'],1)-1);p['cap']={k:CAP[k]*m for k in RES}
        p['bank']=p['bank'] or {k:0 for k in RES}
    for p in P:calc(p);p['bank']=dict(p['bank'])
    def cost(c,L):return {k:v*GC**L for k,v in B[c][2].items()}
    def pick(p):
        hq=p['lv']['hq'];best=None;near=any(p['res'][k]>0.8*p['cap'][k] for k in ('gold','wood','stone'))
        queued={q[1] for q in p['q']}
        for c in B:
            L=p['lv'][c]
            if L>=30 or B[c][4]>hq or (c!='hq' and L+1>hq) or c in queued:continue
            cs=cost(c,L)
            if any(p['res'][k]<v for k,v in cs.items()):continue
            tot=sum(cs.values());res=B[c][0]
            if c=='hq':sc=tot/200
            elif c=='warehouse':sc=tot/4000 if near else 4e4
            elif c=='barracks':sc=tot/(400 if p['lg']>=3 else 40)
            elif res in('gold','food','wood','stone','iron'):
                gain=B[c][1]*GO**L*(1-1/GO) if L>0 else B[c][1];sc=tot/gain
            else:sc=6e4
            if best is None or sc<best[0]:best=(sc,c,cs)
        return best
    out={};bat=0;wins=0;lootT=0;dayrec=[]
    for h in range(days*24):
        d=h//24
        for p in P:
            r=p['rate'];cp=p['cap'];bk=p['bank']
            for k in RES:
                v=r[k]
                if v>0:bk[k]=min(bk[k]+v,v*12)
                elif v<0:p['res'][k]=max(0,p['res'][k]+v)
            ch=False
            while p['q'] and p['q'][0][0]<=h:
                _,c,_=p['q'].pop(0);p['lv'][c]+=1;ch=True
            if ch:calc(p)
            if h%24==0:p['pool']=p['sp']+free_spd
            if R.random()<p['lg']/24:
                for k in RES:
                    p['res'][k]=min(cp[k],max(p['res'][k],p['res'][k]+bk[k]));bk[k]=0
                if p['pool']>0 and p['q']:
                    s=min(p['pool']/60,max(0,p['q'][0][0]-h));p['pool']-=s*60;p['used']+=s*60
                    if p['paid']:p['usedp']+=s*60*(p['sp']/(p['sp']+free_spd) if p['sp']+free_spd else 0)
                    p['q']=[(e-s,c,cs) for e,c,cs in p['q']]
                while len(p['q'])<(1+(p['lv']['hq']>=4)+(p['lv']['hq']>=8)):
                    b=pick(p)
                    if not b:break
                    _,c,cs=b
                    for k,v in cs.items():p['res'][k]-=v
                    t=tfn(B[c][3],p['lv'][c])/3600
                    p['q'].append(((p['q'][-1][0] if p['q'] else h)+t,c,cs))
        if war and h%24==12:
            att=[p for p in P if p['lg']>=3 and p['lv']['barracks']>=1]
            for a in att:
                if R.random()>0.35:continue
                t=P[R.randrange(N)]
                if t is a or abs(t['lv']['hq']-a['lv']['hq'])>3:continue
                bat+=1
                ap=100*a['lv']['barracks']*(1+.1*a['lv']['hq']);dp=100*(t['lv']['barracks']+1)*(1+.1*t['lv']['hq'])
                t['looted_24']=[(dd,x) for dd,x in t['looted_24'] if dd>=d-1]
                if ap>dp*R.uniform(.8,1.2) and dp>=ap*.25:
                    wins+=1;a['wins']+=1;t['losses']+=1;tot=0
                    if t['rec'] is None:t['rec']=(t['res']['gold'],d)
                    for k in ('gold','wood','stone','iron','food'):
                        held=t['res'][k];already=sum(x for dd,x in t['looted_24'])
                        amt=min(held*0.10,max(0,(held+already)*0.30-already))
                        t['res'][k]-=amt;a['res'][k]=min(a['cap'][k],a['res'][k]+amt)
                        if k=='gold':t['looted_24'].append((d,amt));lootT+=amt;a['loot_in']+=amt;t['loot_out']+=amt
        if h%24==23:
            for p in P:
                if p['rec'] and p['res']['gold']>=p['rec'][0]:p['recs'].append(d-p['rec'][1]);p['rec']=None
        if (d+1) in snap and h%24==23:
            def S(v):
                v=sorted(v);n=len(v);return dict(min=round(v[0],1),p10=round(v[int(.1*n)],1),med=round(st.median(v),1),p90=round(v[int(.9*n)],1),max=round(v[-1],1))
            by={}
            for nm in ('free_low','free_mid','free_active','paid','whale'):
                g=[p for p in P if p['a']==nm]
                if g:by[nm]=dict(n=len(g),hq=S([p['lv']['hq'] for p in g]),levels=S([sum(p['lv'].values()) for p in g]),gold_rate=round(st.median([p['rate']['gold'] for p in g])),defeats=round(st.mean([p['losses'] for p in g]),2),wins=round(st.mean([p['wins'] for p in g]),2))
            recs=[x for p in P for x in p['recs']]
            paid=[p for p in P if p['paid']]
            out[d+1]=dict(hq=S([p['lv']['hq'] for p in P]),levels=S([sum(p['lv'].values()) for p in P]),
              gold=S([p['res']['gold'] for p in P]),wood=S([p['res']['wood'] for p in P]),stone=S([p['res']['stone'] for p in P]),iron=S([p['res']['iron'] for p in P]),
              gold_rate=S([p['rate']['gold'] for p in P]),at_cap_gold=round(sum(p['res']['gold']>=.98*p['cap']['gold'] for p in P)/N,3),
              by=by,battles=bat,wins=wins,loot_gold=round(lootT),recov_days=(dict(n=len(recs),med=st.median(recs),p90=sorted(recs)[int(.9*len(recs))],max=max(recs)) if recs else None),
              rev_sar_per_paid=round(st.mean([p['usedp'] for p in paid] or [0])*2.99/60,1),speed_min_per_paid=round(st.mean([p['used'] for p in paid] or [0])))
    return dict(label=label,N=N,war=war,free_spd=free_spd,paid_spd=paid_spd,whale_share=whale_share,res=out)
if __name__=='__main__':
    which=sys.argv[1]
    S={'cur':dict(tfn=t_cur,label='current'),'B':dict(tfn=t_B,label='B_g2.1'),
       'cur_whale':dict(tfn=t_cur,whale_share=.01,label='current+whales1%'),'B_whale':dict(tfn=t_B,whale_share=.01,label='B+whales1%'),
       'B_nofree':dict(tfn=t_B,free_spd=0,label='B no free speedup'),'B_nopaid':dict(tfn=t_B,paid_spd=0,free_spd=30,label='B no paid speedup'),
       'B_sink':dict(tfn=t_B,sink=True,label='B (sink flag - not simulated)')}
    r=run(**S[which]);json.dump(r,open(f'batch5_{which}.json','w'),indent=1)
    print(which,{d:(v['hq']['min'],v['hq']['med'],v['hq']['max'],v['at_cap_gold'],v['recov_days']) for d,v in r['res'].items()})
