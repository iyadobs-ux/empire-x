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
GO_WS=1.19  # E1: خشب/حجر (0130 الفعلية)
PL=[(30000,0,3,0,0),(40000,0,4,0,0),(45000,6000,4,.02,0),(55000,12000,5,.02,0),(50000,3000,5,.01,0),(52000,5000,5,0,0),(70000,20000,6,.03,0),(60000,8000,6,0,.03),(80000,6000,7,0,.02),(300000,250000,12,.03,.02),(400000,150000,14,.02,0)]
RES=list(CAP)
def t_cur(base,L): return base*1.12**L
def t_B(base,L): return base*1.12**L if L<=12 else base*1.12**12*2.1**(L-12)
def _g(k,L0):
    return lambda base,L: base*1.12**L if L<=L0 else base*1.12**L0*k**(L-L0)
t_G1=_g(1.30,10);t_G2=_g(1.45,10);t_G3=_g(1.60,8)  # منحنيات متدرجة مقترحة: أزمنة المستويات الأولى مطابقة للحالي (أول 5 دقائق محفوظة)
ARCH=[('free_low',.30,1,0),('free_mid',.30,3,0),('free_active',.20,8,0),('paid_low',.025,4,60),('paid_mid',.015,4,180),('paid_high',.01,6,2880)]  # للحصة الأساسية 85% من اللاعبين؛ + 3 دفعات منضمة متأخرًا (5% لكل دفعة)
def run(iron_upkeep=0,war_loot=0.10,spd_cap=None,N=1000,tfn=t_cur,days=365,free_spd=30,paid_spd=60,whale_share=0.0,whale_spd=2880,war=True,sink=False,seed=7,snap=(7,30,90,180,365),label='',EC=False,PR=False):
    R=random.Random(seed);P=[]
    for i in range(N):
        u=R.random()*.85;c=0;a=ARCH[-1]
        for x in ARCH:
            c+=x[1]
            if u<c:a=x;break
        join=0
        if i>=int(N*.85):join=(30,90,180)[min(2,(i-int(N*.85))*3//max(1,N-int(N*.85)))];a=ARCH[R.randrange(0,3)] if R.random()<.9 else ARCH[3]
        if whale_share>0 and join==0 and R.random()<whale_share:a=('whale',0,8,whale_spd)  # إصلاح الدفعة 10: whale_share كان غير مستخدم
        elif a[3] and a[0]!='whale' and paid_spd!=60:a=(a[0],a[1],a[2],a[3]*paid_spd/60)  # إصلاح الدفعة 10: paid_spd يضبط دقائق التسريع المشتراة (60 = المرجع)
        w=False
        p=dict(a=a[0],join=join,lg=a[2],sp=a[3],paid=bool(a[3]),prot=True,def24=[],shield=-1,logins=0,idle=0,hq_chg=0,proj=0,conv_today=0,conv_total=0,stag=0,
          
          lv={k:0 for k in B},res=dict(gold=20000,wood=10000,stone=8000,iron=2000,food=5000,energy=0,water=0,medicine=0),q=[],pool=0,usedp=0,used=0,
          rate=None,cap=None,bank=None,wins=0,losses=0,loot_in=0,loot_out=0,recs=[],rec=None,looted_24=[],troops=100)
        p['lv']['hq']=1;p['lv']['warehouse']=1;P.append(p)
    def calc(p):
        r={k:0 for k in RES}
        for c,(res,bo,_,_,u) in B.items():
            L=p['lv'][c]
            if res and L>0:r[res]+=bo*((GO_WS if (EC and res in('wood','stone')) else GO)**(L-1))
        hq=p['lv']['hq'];pop=8000+2000*hq
        r['gold']+=pop*0.15*0.5*0.85;r['food']-=pop*0.01
        if EC and p['proj']:
            pm=1+sum(x[3] for x in PL[:p['proj']]);tm=1+sum(x[4] for x in PL[:p['proj']])
            for k in ('wood','stone','iron','food'):
                if r[k]>0:r[k]*=pm
            r['gold']=(r['gold']-pop*0.15*0.5*0.85)*pm+pop*0.15*0.5*0.85*tm
        p['rate']=r;m=1.4**(max(p['lv']['warehouse'],1)-1);p['cap']={k:CAP[k]*m for k in RES}
        p['bank']=p['bank'] or {k:0 for k in RES}
    for p in P:calc(p);p['bank']=dict(p['bank']);p['recs']=[];p['rec']=None;p['losses']=0;p['wins']=0;p['loot_in']=0;p['loot_out']=0;p['looted_24']=[];p['usedp']=0;p['used']=0;p['pool']=0;p['q']=[]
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
    PRICE=[3.0];DEM=[0.0]
    out={};bat=0;wins=0;lootT=0;dayrec=[]
    for h in range(days*24):
        d=h//24
        for p in P:
            if d<p['join']:continue
            r=p['rate'];cp=p['cap'];bk=p['bank']
            for k in RES:
                v=r[k]
                if v>0:bk[k]=min(bk[k]+v,v*12)
                elif v<0:p['res'][k]=max(0,p['res'][k]+v)
            ch=False
            while p['q'] and p['q'][0][0]<=h:
                _,c,_=p['q'].pop(0);p['lv'][c]+=1;ch=True
            if ch:calc(p);p['hq_chg']=d if True else 0
            if h%24==0:p['pool']=p['sp']+free_spd;p['pool']=min(p['pool'],spd_cap) if spd_cap is not None else p['pool']  # spd_cap: سقف يومي اختياري (الخادم الفعلي 180)
            if R.random()<p['lg']/24:
                p['logins']+=1
                if p['prot'] and (p['lv']['hq']>=8 or d-p['join']>=60):p['prot']=False
                for k in RES:
                    p['res'][k]=min(cp[k],max(p['res'][k],p['res'][k]+bk[k]));bk[k]=0
                if EC and p['lv']['market']>=1:
                    lim=30000*p['lv']['market']-p['conv_today']
                    hqn=p['lv']['hq'];nxt=cost('hq',hqn) if hqn<30 else {}
                    for rs in ('wood','stone'):
                        need=nxt.get(rs,0)-p['res'][rs]
                        if need>0 and lim>0 and p['res']['gold']>0.35*cp['gold']:
                            g=min(lim,p['res']['gold']-0.3*cp['gold'],need*PRICE[0])
                            if g>0:
                                p['res']['gold']-=g;p['res'][rs]=min(cp[rs],p['res'][rs]+g/PRICE[0]);lim-=g;p['conv_today']+=g;DEM[0]+=g
                    if p['res']['iron']>0.5*cp['iron']:
                        for rs in ('wood','stone'):
                            need=nxt.get(rs,0)-p['res'][rs]
                            if need>0:
                                ir=PRICE[0]*0.5;it=min(p['res']['iron']*0.5,need*ir,max(0,lim*0.5));p['res']['iron']-=it;p['res'][rs]=min(cp[rs],p['res'][rs]+it/ir);lim-=it/0.5;p['conv_today']+=it/0.5;DEM[0]+=it/0.5
                    if p['proj']<len(PL):
                        pg,pi,ph,_,_=PL[p['proj']]
                        if p['lv']['hq']>=ph and p['res']['gold']>=1.5*pg and p['res']['iron']>=pi:
                            p['res']['gold']-=pg;p['res']['iron']-=pi;p['proj']+=1;calc(p)
                if p['pool']>0 and p['q']:
                    s=min(p['pool']/60,max(0,p['q'][0][0]-h));p['pool']-=s*60;p['used']+=s*60
                    if p['paid']:p['usedp']+=s*60*(p['sp']/(p['sp']+free_spd) if p['sp']+free_spd else 0)
                    p['q']=[(e-s,c,cs) for e,c,cs in p['q']]
                while len(p['q'])<(1+(p['lv']['hq']>=4)+(p['lv']['hq']>=8)):
                    b=pick(p)
                    if not b:
                        if not p['q']:p['idle']+=1
                        break
                    _,c,cs=b
                    for k,v in cs.items():p['res'][k]-=v
                    t=tfn(B[c][3],p['lv'][c])/3600
                    p['q'].append(((p['q'][-1][0] if p['q'] else h)+t,c,cs))
        if h%24==0:
            na=sum(1 for p in P if d>=p['join']);PRICE[0]=3+6*min(1,DEM[0]/max(200000,na*25000));DEM[0]=0
            for p in P:p['conv_today']=0
        if iron_upkeep and h%24==6:  # حوض حديد (اقتراح): صيانة يومية تتناسب مع مجموع مستويات المباني
            for p in P:
                if d>=p['join']:p['res']['iron']-=min(p['res']['iron'],iron_upkeep*sum(p['lv'].values()))
        if war and h%24==12:
            att=[p for p in P if d>=p['join'] and p['lg']>=3 and p['lv']['barracks']>=1 and not p['prot']]
            for a in att:
                if R.random()>0.35:continue
                t=P[R.randrange(N)]
                if t is a or d<t['join'] or t['prot'] or abs(t['lv']['hq']-a['lv']['hq'])>3:continue
                if PR and h<t['shield']:continue
                bat+=1
                ap=100*a['lv']['barracks']*(1+.1*a['lv']['hq']);dp=100*(t['lv']['barracks']+1)*(1+.1*t['lv']['hq'])
                t['looted_24']=[(dd,x) for dd,x in t['looted_24'] if dd>=d-1]
                if PR and dp<ap*.5:continue
                if ap>dp*R.uniform(.8,1.2) and dp>=ap*.25:
                    wins+=1;a['wins']+=1;t['losses']+=1;tot=0
                    t['def24']=[x for x in t['def24'] if x>=d-2]+[d];lf=1.0
                    if PR:t['shield']=h+12*min(len(t['def24']),4);lf=1/len(t['def24'])
                    if t['rec'] is None:t['rec']=(t['res']['gold'],d)
                    for k in ('gold','wood','stone','iron','food'):
                        held=t['res'][k]*(0.8 if PR else 1.0);already=sum(x for dd,x in t['looted_24'])
                        amt=min(held*war_loot*lf,max(0,(held+already)*0.30-already))
                        t['res'][k]-=amt;a['res'][k]=min(a['cap'][k],a['res'][k]+amt)
                        if k=='gold':t['looted_24'].append((d,amt));lootT+=amt;a['loot_in']+=amt;t['loot_out']+=amt
        if h%24==23:
            for p in P:
                if p['rec'] and p['res']['gold']>=p['rec'][0]:p['recs'].append(d-p['rec'][1]);p['rec']=None
        if (d+1) in snap and h%24==23:
            def S(v):
                v=sorted(v) or [0];n=len(v);return dict(min=round(v[0],1),p10=round(v[int(.1*n)],1),med=round(st.median(v),1),p90=round(v[min(n-1,int(.9*n))],1),max=round(v[-1],1))
            act=[p for p in P if d>=p['join']]
            by={}
            for nm in ('free_low','free_mid','free_active','paid_low','paid_mid','paid_high','whale'):
                g=[p for p in act if p['a']==nm and p['join']==0]
                if g:by[nm]=dict(n=len(g),hq=S([p['lv']['hq'] for p in g]),levels=S([sum(p['lv'].values()) for p in g]),power=round(st.median([100*p['lv']['barracks']*(1+.1*p['lv']['hq']) for p in g])),eco=round(st.median([p['rate']['gold'] for p in g])),defeats=round(st.mean([p['losses'] for p in g]),2),wins=round(st.mean([p['wins'] for p in g]),2),idle=round(st.mean([p['idle']/max(1,p['logins']) for p in g]),3))
            coh={}
            for J in (30,90,180):
                g=[p for p in act if p['join']==J]
                if g:coh[J]=dict(n=len(g),age=d+1-J,hq=S([p['lv']['hq'] for p in g]),defeats=round(st.mean([p['losses'] for p in g]),2))
            vets=[p for p in act if p['join']==0]
            recs=[x for p in act for x in p['recs']]
            paid=[p for p in act if p['paid']]
            fr=[p for p in act if p['join']==0 and not p['paid']]
            frus=dict(def5_share=round(sum(p['losses']>=5 for p in act)/max(1,len(act)),3),stagnant30=round(sum((d-p['hq_chg'])>=30 and p['lv']['hq']<30 for p in act)/max(1,len(act)),3))
            out[d+1]=dict(hq=S([p['lv']['hq'] for p in vets]),levels=S([sum(p['lv'].values()) for p in vets]),
              gold=S([p['res']['gold'] for p in vets]),wood=S([p['res']['wood'] for p in vets]),stone=S([p['res']['stone'] for p in vets]),iron=S([p['res']['iron'] for p in vets]),
              gold_total=round(sum(p['res']['gold'] for p in act)),gold_rate=S([p['rate']['gold'] for p in vets]),price=round(PRICE[0],2),proj=round(st.mean([p['proj'] for p in vets]),2),
              by=by,cohorts=coh,frustration=frus,battles=bat,wins=wins,loot_gold=round(lootT),recov_days=(dict(n=len(recs),med=st.median(recs),p90=sorted(recs)[int(.9*len(recs))],max=max(recs)) if recs else None),
              rev_sar_per_paid=round(st.mean([p['usedp'] for p in paid] or [0])*2.99/60,1),speed_min_per_paid=round(st.mean([p['used'] for p in paid] or [0])))
    return dict(label=label,N=N,iron_upkeep=iron_upkeep,war_loot=war_loot,spd_cap=spd_cap,war=war,free_spd=free_spd,paid_spd=paid_spd,whale_share=whale_share,res=out)
if __name__=='__main__':
    sc,seed=sys.argv[1],int(sys.argv[2])
    F={'base':{},'EC':dict(EC=True),'PR':dict(PR=True),'ALL':dict(EC=True,PR=True)}[sc]
    r=run(seed=seed,label=sc,**F);json.dump(r,open(f'batch11_{sc}_{seed}.json','w'),indent=1)
    print(sc,seed,{d:(v['hq']['med'],v['frustration']) for d,v in r['res'].items()})
