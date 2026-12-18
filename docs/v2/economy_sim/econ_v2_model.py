# نموذج اقتصاد v2 (الدفعة 13): الوقت قيد حقيقي. محلي فقط؛ لا يغيّر أي معادلة فعلية.
# بناء واحد متزامن (+1 خانة لكل 10 مستويات HQ)، أزمنة بالدقائق من batch11_model، تسريع يومي بسقف يُفرض فعليًا، لا بدء بناء إلا عند تسجيل دخول اللاعب.
import random, statistics as st
import batch11_model as m
B,CAP,GC,GO,RES,ARCH=m.B,m.CAP,m.GC,m.GO,m.RES,m.ARCH
CURVES=dict(G1=m.t_G1,G2=m.t_G2)
def run(curve='G1',N=600,days=365,seed=51,iron_upkeep=175,war_loot=.05,spd_cap=180,paid_spd=None,whale_share=.03,whale_spd=2880,war=True,free_spd=30,snap=(30,90,180,365)):
    R=random.Random(seed);tf=CURVES[curve];P=[]
    for i in range(N):
        u=R.random();c=0;a=ARCH[-1]
        for x in ARCH:
            c+=x[1]
            if u<c/.85 if False else u*.85<c:a=x;break
        if R.random()<whale_share:a=('whale',0,8,whale_spd)
        sp=a[3] if paid_spd is None or a[3]==0 or a[0]=='whale' else paid_spd*a[3]/60
        if paid_spd is not None and a[0]=='whale':sp=paid_spd if paid_spd>=60 else a[3]
        P.append(dict(a=a[0],lg=a[2],sp=sp,lv={k:0 for k in B},res=dict(gold=20000,wood=10000,stone=8000,iron=2000,food=5000,energy=0,water=0,medicine=0),
          q=[],bank={k:0 for k in RES},prot=True,shield=-1,losses=0,wins=0,lastlv=0,lastday=0,used=0,pool=0,troops=0,rate=None,cap=None))
        P[-1]['lv']['hq']=1;P[-1]['lv']['warehouse']=1
    def calc(p):
        r={k:0 for k in RES}
        for c,(res,bo,_,_,u) in B.items():
            L=p['lv'][c]
            if res and L>0:r[res]+=bo*GO**(L-1)
        pop=8000+2000*p['lv']['hq'];r['gold']+=pop*.15*.5*.85;r['food']-=pop*.01
        tot=sum(p['lv'].values());r['iron']-=iron_upkeep*tot/24.0  # يومي→ساعي
        p['rate']=r;mm=1.4**(p['lv']['warehouse']-1);p['cap']={k:CAP[k]*mm for k in RES}
    for p in P:calc(p)
    def cost(c,L):return {k:v*GC**L for k,v in B[c][2].items()}
    def pick(p,busy):
        hq=p['lv']['hq'];best=None
        for c in B:
            L=p['lv'][c]
            if L>=30 or B[c][4]>hq or (c!='hq' and L+1>hq) or c in busy:continue
            cs=cost(c,L)
            if any(p['res'][k]<v for k,v in cs.items()):continue
            tot=sum(cs.values());res=B[c][0]
            if c=='hq':sc=tot/200
            elif c=='warehouse':sc=tot/4000 if any(p['res'][k]>.8*p['cap'][k] for k in('gold','wood','stone')) else 4e4
            elif c=='barracks':sc=tot/(400 if p['lg']>=3 else 40)
            elif res in('gold','food','wood','stone','iron'):
                gain=B[c][1]*GO**L*(1-1/GO) if L>0 else B[c][1];sc=tot/gain
            else:sc=6e4
            if best is None or sc<best[0]:best=(sc,c,cs)
        return best
    out={};bat=0;lootT=0;spdmin=0;spdreq=0
    for h in range(days*24):
        d=h//24
        if h%24==0:
            for p in P:p['pool']=min(p['sp']+free_spd,spd_cap) if spd_cap is not None else p['sp']+free_spd;p['req']=p['sp']+free_spd
        for p in P:
            r=p['rate'];cp=p['cap'];bk=p['bank']
            for k in RES:
                v=r[k]
                if v>0:bk[k]=min(bk[k]+v,v*12)
                else:p['res'][k]=max(0,p['res'][k]+v)
            if R.random()<p['lg']/24:
                for k in RES:p['res'][k]=min(cp[k],p['res'][k]+bk[k]);bk[k]=0
                slots=1+p['lv']['hq']//10;ch=False;guard=0
                while guard<6:
                    guard+=1
                    # إكمال ما انتهى وقته
                    for q in list(p['q']):
                        if q[0]<=h:p['q'].remove(q);p['lv'][q[1]]+=1;ch=True
                    # تسريع: يُنفق من الرصيد اليومي على أقدم بناء
                    if p['q'] and p['pool']>0:
                        q=p['q'][0];rem=(q[0]-h)*60;u=min(p['pool'],rem);p['pool']-=u;p['used']+=u;q[0]-=u/60
                        if q[0]<=h:continue
                    if len(p['q'])<slots:
                        b=pick(p,{x[1] for x in p['q']})
                        if b:
                            _,c,cs=b
                            for k,v in cs.items():p['res'][k]-=v
                            p['q'].append([h+tf(B[c][3],p['lv'][c])/60.0,c]);continue
                    break
                if ch:
                    calc(p);tl=sum(p['lv'].values())
                    if tl>p['lastlv']:p['lastlv']=tl;p['lastday']=d
                if p['prot'] and (p['lv']['hq']>=8 or d>=60):p['prot']=False
        if war and h%24==12:
            act=[p for p in P if p['lg']>=3]
            for a in act:
                if R.random()>.08:continue
                t=R.choice(P)
                if t is a or t['prot'] or t['shield']>h:continue
                pa=100*a['lv']['barracks']*(1+.1*a['lv']['hq']);pt=100*(t['lv']['barracks']+1)*(1+.1*t['lv']['hq'])+50
                if pa<=.5*pt and False:continue
                bat+=1
                if R.random()<pa/(pa+pt):
                    a['wins']+=1;t['losses']+=1;t['shield']=h+24
                    # حماية الضعيف: الغنيمة مضروبة بنسبة القوة (≤1) وسقف 30%
                    lf=min(1,pt/max(pa,1))
                    for k in('gold','wood','stone','iron'):
                        amt=min(t['res'][k]*war_loot*lf,t['res'][k]*.30);t['res'][k]-=amt;a['res'][k]=min(a['cap'][k],a['res'][k]+amt)
                        if k=='gold':lootT+=amt
        if (d+1) in snap and h%24==23:
            def S(v):
                v=sorted(v) or [0];return dict(p10=round(v[int(.1*len(v))],1),med=round(st.median(v),1),p90=round(v[min(len(v)-1,int(.9*len(v)))],1))
            lvs=lambda g:S([sum(p['lv'].values()) for p in g])
            by={}
            for nm in ('free_low','free_mid','free_active','paid_low','paid_mid','paid_high','whale'):
                g=[p for p in P if p['a']==nm]
                if g:by[nm]=dict(n=len(g),levels=lvs(g)['med'],hq=S([p['lv']['hq'] for p in g])['med'],defeats=round(st.mean([p['losses'] for p in g]),2),spd_used_day=round(st.mean([p['used'] for p in g])/(d+1),1))
            fr=[p for p in P if p['a'].startswith('free')]
            out[d+1]=dict(hq=S([p['lv']['hq'] for p in P]),levels=lvs(P),gold=S([p['res']['gold'] for p in P]),iron=S([p['res']['iron'] for p in P]),
              gold_p90=S([p['res']['gold'] for p in P])['p90'],by=by,battles=bat,loot_gold=round(lootT),
              def5=round(sum(p['losses']>=5 for p in P)/N,3),def5_free=round(sum(p['losses']>=5 for p in fr)/max(1,len(fr)),3),
              stagnant30=round(sum(d-p['lastday']>=30 for p in P)/N,3),stagnant30_free=round(sum(d-p['lastday']>=30 for p in fr)/max(1,len(fr)),3))
    return out
