#!/usr/bin/env python3
"""EMPIRE X 2.0 — محاكاة اقتصادية 365 يومًا (وكلاء). مستقلة تمامًا: لا اتصال بـStaging/Production.
المنفَّذ فعليًا (من 0100): تعريف المباني/التكاليف/النمو (g_cost,g_time,g_out)، سقف التخزين=base_cap*1.4^(wh-1)،
ضريبة=pop*tax*0.5*(0.5+0.5*stab/100)، استهلاك غذاء 0.01/فرد/س، pop→8000+2000*hq، تراكم أقصى 12س بين الجلسات،
القصر يحدّ مستوى بقية المباني، قوة=Σ(level²*50).
افتراضات (غير منفذة بعد): شرائح الإنفاق (دقائق تسريع/يوم)، تأثير التضاريس، Catch-up، الحروب. تُوسَم في المخرجات.
التشغيل: python3 economy_sim_365.py [N=1000] [seeds=11,22,33]"""
import sys,json,random,statistics as st,csv,os
N=int(sys.argv[1]) if len(sys.argv)>1 else 1000
SEEDS=[int(x) for x in (sys.argv[2] if len(sys.argv)>2 else '11,22,33').split(',')]
OUT=os.path.join(os.path.dirname(__file__),'..','economy_sim')
B={ # code:(produces,base_out,cost,base_time_s,unlock_hq)  — من building_defs
 'hq':(None,0,{'gold':3000,'wood':1500,'stone':1000},120,1),'treasury':('gold',900,{'gold':1200,'wood':600,'stone':400},60,1),
 'farm':('food',600,{'gold':1000,'wood':800},60,1),'lumberyard':('wood',500,{'gold':1000,'stone':500},60,1),
 'quarry':('stone',350,{'gold':1200,'wood':800},75,1),'mine':('iron',250,{'gold':1800,'wood':1000,'stone':800},90,2),
 'warehouse':(None,0,{'gold':2000,'wood':1500,'stone':1000},90,2),
 'energy_plant':('energy',400,{'gold':2500,'stone':1200,'iron':600},120,3),'water_well':('water',400,{'gold':1500,'stone':900},90,3),
 'pharmacy':('medicine',120,{'gold':3000,'wood':1000,'stone':800},150,4),'market':('gold',700,{'gold':2000,'wood':1200,'stone':800},100,3),
 'barracks':(None,0,{'gold':2500,'wood':1500,'iron':1000},150,4)}
CAP={'gold':500000,'food':300000,'wood':300000,'stone':200000,'iron':150000,'energy':100000,'water':100000,'medicine':50000}
START={'gold':100000,'food':50000,'wood':50000,'stone':30000,'iron':25000,'energy':20000,'water':20000,'medicine':5000}
# مكافآت التوجه (قرار ftue_direction الفعلي)
STYLE={'economic':{'gold':4000},'industrial':{'wood':3000,'iron':2000},'military':{'iron':2500},'developmental':{}}
# شرائح اللاعبين: (اسم، جلسات/يوم، أيام نشطة/أسبوع، دقائق تسريع/يوم [افتراض]، وزن)
SEG=[('free_active',4,7,0,.28),('free_casual',1,7,0,.2),('free_intermittent',3,3,0,.17),('low_spender',4,7,60,.12),('mid_spender',5,7,240,.08),('high_spender',6,7,1200,.04),('late30',4,7,0,.04),('late90',4,7,0,.03),('late180',4,7,0,.02),('exploiter_multi',4,7,0,.02)]
def lvl_cost(c,L,gc):return {k:v*gc**(L-1) for k,v in c.items()}
def make_params(gc=1.19,gt=1.12,go=1.16,terrain=0.0,tr_res=None):return dict(gc=gc,gt=gt,go=go,terrain=terrain,tr_res=tr_res)
class P:
    def __init__(s,seg,rng,start_day,style,par):
        s.seg=seg;s.rng=rng;s.start=start_day;s.par=par;s.lv={k:(1 if k in('hq','warehouse') else 0) for k in B}
        s.res=dict(START);[s.res.__setitem__(k,s.res[k]+v) for k,v in STYLE[style].items()];s.pop=1000.;s.busy=None;s.t=start_day*24.;s.style=style
        s.stall=0.;s.tot=0.;s.hq8=None;s.tr=rng.choice(['food','wood','stone','iron'])
    def cap(s,r):return CAP[r]*1.4**(max(s.lv['warehouse'],1)-1)
    def rate(s):
        r={k:0. for k in CAP};
        for c,(p,bo,_,_,_) in B.items():
            if p and s.lv[c]>0:
                m=1+(s.par['terrain'] if (s.par['tr_res']=='match' and p==s.tr) else 0)
                r[p]+=bo*s.par['go']**(s.lv[c]-1)*m
        r['gold']+=s.pop*0.15*0.5*(0.5+0.35)
        r['food']-=s.pop*0.01
        return r
    def accrue(s,h):
        h=min(h,12.);r=s.rate();s.tot+=h
        for k in CAP:
            c=s.cap(k);nv=s.res[k]+r[k]*h
            if nv>c:s.stall+=h*(1 if k in('gold','wood','stone') else 0)/3;nv=c
            s.res[k]=max(0,nv)
        s.pop+= (8000+2000*s.lv['hq']-s.pop)*(1-2.718281828**(-0.02*h))
    def power(s):return sum(l*l*50 for l in s.lv.values() if l>0)
    def finish(s,now):
        if s.busy and s.busy[1]<=now:
            c,e=s.busy;s.advance(e);s.lv[c]+=1;s.busy=None
            if c=='hq' and s.lv['hq']>=8 and s.hq8 is None:s.hq8=e/24
    def advance(s,to):
        if to>s.t:s.accrue(to-s.t);s.t=to
    def session(s,now,speed_min):
        s.finish(now);s.advance(now)
        if s.busy:
            if speed_min>0:
                c,e=s.busy;e-=min(speed_min,(e-now)*60)/60;s.busy=(c,e);s.finish(now)
            if s.busy:return
        best=None
        for c,(p,bo,cost,bt,uh) in B.items():
            L=s.lv[c]
            if L>=30 or uh>s.lv['hq'] or (c!='hq' and L+1>s.lv['hq']) or (c=='barracks'):continue
            need=lvl_cost(cost,L+1,s.par['gc'])
            if all(s.res.get(k,0)>=v for k,v in need.items()):
                gain=bo*s.par['go']**L if p else (1 if c=='hq' else .3 if c=='warehouse' else .0)
                sc=(sum(need.values())+1)/(gain+1)*(0.25 if c=='hq' else 1)
                if best is None or sc<best[0]:best=(sc,c,need)
        if best:
            _,c,need=best
            for k,v in need.items():s.res[k]-=v
            dur=B[c][3]*s.par['gt']**s.lv[c]/3600
            s.busy=(c,now+dur)
def run(par,seed):
    rng=random.Random(seed);ps=[]
    for i in range(N):
        x=rng.random();acc=0
        for seg in SEG:
            acc+=seg[4]
            if x<=acc:break
        sd={'late30':30,'late90':90,'late180':180}.get(seg[0],0)
        p=P(seg,rng,sd,rng.choice(list(STYLE)),par);ps.append(p)
        if seg[0]=='exploiter_multi':p.res['gold']*=3  # حساب بديل يستقبل تحويلات (افتراض يُختبر)
    snaps={d:[] for d in (1,7,30,90,180,365)}
    for p in ps:
        seg=p.seg;sess=seg[1];active=seg[2]
        for day in range(p.start,365):
            if day%7>=active:continue
            for j in range(sess):
                now=day*24+(j+.5)*(16./sess)+rng.random()*.5+4
                p.session(now,seg[3]/sess)
            age=day-p.start+1
            if age in snaps:snaps[age].append(dict(hq=p.lv['hq'],pw=p.power(),gold=p.res['gold'],stall=p.stall/max(1,p.tot)))
    res={}
    for d,lst in snaps.items():
        if not lst:continue
        hq=[x['hq'] for x in lst];pw=[x['pw'] for x in lst];sl=sorted(pw);n=len(sl)
        gini=sum((2*(i+1)-n-1)*v for i,v in enumerate(sl))/(n*sum(sl)) if sum(sl) else 0
        res[d]=dict(n=n,hq_med=st.median(hq),power_med=st.median(pw),power_p10=sl[n//10],power_p90=sl[9*n//10],gini=round(gini,3),
          gold_med=round(st.median(x['gold'] for x in lst)),stall_pct=round(100*st.mean(x['stall'] for x in lst),2),ratio_top_bottom=round(sl[9*n//10]/max(1,sl[n//10]),1))
    seg_res={}
    for sname in [s[0] for s in SEG]:
        L=[p for p in ps if p.seg[0]==sname]
        if L:seg_res[sname]=dict(n=len(L),hq_end=st.median(p.lv['hq'] for p in L),power_end=st.median(p.power() for p in L),hq8_day=st.median([p.hq8 for p in L if p.hq8 is not None] or [-1]),hq8_pct=round(100*sum(1 for p in L if p.hq8 is not None)/len(L),1))
    return dict(by_age=res,by_segment=seg_res)
SC0={'baseline_gc1.19':make_params(),'gc1.30':make_params(gc=1.30),'gc1.50':make_params(gc=1.5),'terrain5pct':make_params(terrain=.05,tr_res='match'),'terrain10pct':make_params(terrain=.10,tr_res='match')}
SC={'v2_content_gc1.45':make_params(gc=1.45,terrain=.05,tr_res='match'),'v2_content_gc1.60':make_params(gc=1.60,terrain=.05,tr_res='match')}
if __name__=='__main__':
    os.makedirs(OUT,exist_ok=True);allr={}
    for name,par in SC.items():
        allr[name]={str(sd):run(par,sd) for sd in SEEDS}
        print(name,'done',flush=True)
    json.dump(dict(N=N,seeds=SEEDS,scenarios=allr,note='القيم المنفذة من 0100؛ الإنفاق/التضاريس/الاستغلال افتراضات'),open(OUT+'/results.json','w'),ensure_ascii=False,indent=1)
    with open(OUT+'/results.csv','w',newline='') as f:
        w=csv.writer(f);w.writerow(['scenario','seed','age_day','n','hq_med','power_med','power_p10','power_p90','gini','gold_med','stall_pct','ratio_p90_p10'])
        for sc,d in allr.items():
            for sd,r in d.items():
                for age,m in r['by_age'].items():w.writerow([sc,sd,age,m['n'],m['hq_med'],m['power_med'],m['power_p10'],m['power_p90'],m['gini'],m['gold_med'],m['stall_pct'],m['ratio_top_bottom']])

