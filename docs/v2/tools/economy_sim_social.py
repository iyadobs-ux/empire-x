#!/usr/bin/env python3
"""EMPIRE X 2.0 — طبقة اجتماعية للمحاكاة (365 يوم): حروب وخسائر، تجارة، مساعدات تحالف، أحداث، VIP/اشتراكات.
تعيد استخدام وكلاء economy_sim_365.py (قيم 0100/0103 المنفذة). القواعد الاجتماعية مطابقة لـ0105–0109 حيث نُفِّذت
(حماية 30 يومًا، تبريد 60د لكل زوج، لا غنيمة <25% قوة، سقف غنيمة بحمولة، تجارة 0.5–2× المرجع، مساعدات ≤20%/يوم، تحالف ≤30).
افتراضات غير منفذة تُوسَم: احتمالات النشاط، نموذج القتال المبسّط، تأثير VIP 5%، الأحداث +10% يومين/أسبوع.
مستقلة: لا اتصال بـStaging/Production.  التشغيل: python3 economy_sim_social.py [N=500] [seed=11]"""
import sys,os,json,random,statistics as st
sys.path.insert(0,os.path.dirname(__file__))
import economy_sim_365 as E
N=int(sys.argv[1]) if len(sys.argv)>1 else 500
SEED=int(sys.argv[2]) if len(sys.argv)>2 else 11
REF={'food':1,'wood':1.2,'stone':1.5,'iron':2}
def gini(v):
    s=sorted(v);n=len(s);t=sum(s)
    return sum((2*(i+1)-n-1)*x for i,x in enumerate(s))/(n*t) if t else 0
def sim(par,seed,social,cap=None,focus=False):
    rng=random.Random(seed);ps=[]
    for i in range(N):
        x=rng.random();acc=0
        for seg in E.SEG:
            acc+=seg[4]
            if x<=acc:break
        sd={'late30':30,'late90':90,'late180':180}.get(seg[0],0)
        p=E.P(seg,rng,sd,rng.choice(list(E.STYLE)),par);p.i=i;p.raids=0;p.raided=0;p.vip=seg[0] in('mid_spender','high_spender');p.sub=seg[0]=='high_spender'
        ps.append(p)
    srv=[ps[i:i+100] for i in range(0,N,100)]
    for s in srv:
        for k in range(0,len(s),10):
            al=s[k:k+10]
            for p in al:p.ally=al
    st_={'battles':0,'wins':0,'loot_gold':0.,'trade_vol':0.,'aid_vol':0.,'blocked_prot':0,'blocked_ally':0,'blocked_low':0}
    last={};dl={}  # dl[(def,day)]={res:looted}
    for day in range(365):
        for p in ps:
            seg=p.seg
            if day<p.start or day%7>=seg[2]:continue
            for j in range(seg[1]):
                p.session(day*24+(j+.5)*(16./seg[1])+rng.random()*.5+4,seg[3]/seg[1])
            if social:
                p.advance(day*24+20)
                r=p.rate()
                if p.vip:
                    for k in r:
                        if r[k]>0:p.res[k]=min(p.cap(k),p.res[k]+r[k]*0.05*8)
                if day%7 in(5,6):
                    for k in r:
                        if r[k]>0:p.res[k]=min(p.cap(k),p.res[k]+r[k]*0.10*8)
        if not social:continue
        for s in srv:
            act=[p for p in s if day>=p.start and day%7<p.seg[2]]
            if len(act)<2:continue
            for p in act:   # تجارة: فائض حديد/خشب مقابل ذهب من شريك محتاج
                if rng.random()<0.3:
                    for k in('iron','wood'):
                        if p.res[k]>0.6*p.cap(k):
                            q=rng.choice(act)
                            if q is p or q.res['gold']<2000:continue
                            n=min(0.1*p.res[k],q.res['gold']/REF[k]/1.0,q.cap(k)-q.res[k])
                            if n<=0:continue
                            price=n*REF[k]*rng.uniform(0.8,1.2)
                            if q.res['gold']<price:continue
                            p.res[k]-=n;q.res[k]+=n;q.res['gold']-=price;p.res['gold']=min(p.cap('gold'),p.res['gold']+price);st_['trade_vol']+=price;break
            for p in act:   # مساعدات داخل التحالف: ≤20% من المخزون/يوم (نستخدم 5%)
                if rng.random()<0.2:
                    al=[q for q in p.ally if q is not p and day>=q.start]
                    if not al:continue
                    q=min(al,key=lambda z:z.lv['hq'])
                    if q.lv['hq']>=p.lv['hq']:continue
                    for k in('wood','stone'):
                        n=min(0.05*p.res[k],q.cap(k)-q.res[k])
                        if n>0:p.res[k]-=n;q.res[k]+=n;st_['aid_vol']+=n*REF.get(k,1)
            for p in act:   # الهجمات
                if p.seg[3]<0 or rng.random()>0.12:continue
                age=day-p.start
                if age<30:continue
                cand=[q for q in act if q is not p and q not in p.ally and (day-q.start)>=30]
                if not cand:st_['blocked_prot']+=1;continue
                q=max(rng.sample(cand,min(5,len(cand))),key=lambda z:z.res['gold']) if focus else rng.choice(cand);pw,qw=p.power(),q.power()
                if pw==0 or not(0.5<=qw/pw<=2):continue
                if (p.i,q.i) in last and day-last[(p.i,q.i)]<1:continue
                last[(p.i,q.i)]=day
                win=rng.random()<(pw*rng.uniform(.9,1.1))/(pw*rng.uniform(.9,1.1)+qw*rng.uniform(.9,1.1)+1e-9)
                st_['battles']+=1;p.raids+=1;cost=0.01*p.res['gold'];p.res['gold']-=cost
                if win:
                    st_['wins']+=1
                    if qw<0.25*pw:st_['blocked_low']+=1;continue
                    carry=pw*50
                    for k in('gold','wood','stone'):
                        l=min(0.10*q.res[k],carry/3)
                        if cap is not None:
                            d=dl.setdefault((q.i,day),{});got=d.get(k,0.);allowed=max(0.,(q.res[k]+got)*cap-got);l=min(l,allowed);d[k]=got+l
                        q.res[k]-=l;p.res[k]=min(p.cap(k),p.res[k]+l)
                        if k=='gold':st_['loot_gold']+=l
                    q.raided+=1
                else:p.res['gold']-=cost
    pw=[p.power() for p in ps];act=[p for p in ps]
    by=lambda f:[p for p in ps if f(p)]
    free=by(lambda p:p.seg[3]==0 and p.seg[0] in('free_active','free_casual','free_intermittent'))
    pay=by(lambda p:p.seg[0] in('low_spender','mid_spender','high_spender'))
    top=sorted(pw,reverse=True)[:max(1,N//10)]
    mx=0.;
    for (qi,dday),d in dl.items():mx=max(mx,max(d.values()) if d else 0)
    daily_hits=[sum(1 for (qi,dd) in dl if qi==p.i) for p in ps]
    return dict(attacks_per_year_total=st_['battles'],loot_gold=round(st_['loot_gold']),max_single_day_loot=round(mx),raided_days_median=st.median(daily_hits),hq_med=st.median(p.lv['hq'] for p in ps),power_med=st.median(pw),gini=round(gini(pw),3),top10_share=round(sum(top)/max(1,sum(pw))*100,1),
      free_hq=st.median(p.lv['hq'] for p in free),pay_hq=st.median(p.lv['hq'] for p in pay),free_power=st.median(p.power() for p in free),pay_power=st.median(p.power() for p in pay),
      pct_raided=round(100*sum(1 for p in ps if p.raided)/N,1),raids_per_raider_max=max(p.raids for p in ps),stats={k:round(v) for k,v in st_.items()})
if __name__=='__main__':
    par=E.make_params(gc=1.45,terrain=.05,tr_res='match');out={'N':N,'seed':SEED,'runs':{}}
    for name,cap in [('no_cap',None),('cap_0.15',0.15),('cap_0.25',0.25),('cap_0.35',0.35),('cap_0.50',0.50)]:
        out['runs'][name]=sim(par,SEED,True,cap,focus=True);print(name,'max_day_loot',out['runs'][name]['max_single_day_loot'],'loot',out['runs'][name]['loot_gold'],out['runs'][name]['free_hq'],out['runs'][name]['pay_hq'],out['runs'][name]['stats']['wins'],flush=True)
    os.makedirs(E.OUT,exist_ok=True);json.dump(out,open(E.OUT+'/social_cap_results_seed%d.json'%SEED,'w'),ensure_ascii=False,indent=1)
