# نموذج v5 (الدفعة 13، دراسة نهائية) مبني على v4: + انسحاب لاعبين، تحالفات، تجارة، حديد متدرّج، حزمة بداية، مصرف ذهب اختياري، سقف هزائم 72س، تعافٍ. [ف]=افتراض.
# (أصل) نموذج v3: دراسة استدامة الموسم 365 يومًا. محلي فقط؛ المقترحات = معاملات، لا تُطبَّق خارجيًا.
# يبني على econ_v2_model (وقت حقيقي: بناء واحد + خانة/10 HQ، تسريع بسقف). افتراضات مُعلَّمة [ف].
import random, statistics as st
import batch11_model as m
B,CAP,GC,GO,RES,ARCH=m.B,m.CAP,m.GC,m.GO,m.RES,m.ARCH
TF=m.t_G1
BASE=dict(N=600,days=365,seed=51,iron=175,atk=.08,spd_cap=180,whale_share=.03,whale_spd=2880,free_spd=30,war_loot=.05,
  ext=0,           # (أ) تمديد سقف المستوى: +5 كل 60 يومًا حتى ext خطوات (0=سقف 30 الحالي)
  goals=0,         # (ب/د) دقائق تسريع لكل يوم دخول + مكافأة أسبوعية/شهرية (ضمن السقف)
  sink=0,          # (ج/و) نسبة يومية من فائض الذهب/الحديد فوق 85% من السعة تتحول إلى نقاط هيبة (هدف نهائي)
  events=0,        # (هـ) حدث شهري 3 أيام: إنتاج ×(1+events)
  shield=24,       # (ز) ساعات الدرع بعد الهزيمة
  weak=0,          # (ز) لا هجوم على هدف قوته < weak × قوة المهاجم
  rep=0,           # (ز) أيام منع تكرار استهداف نفس اللاعب
  refund=0,        # (ح) نسبة الغنيمة المُعادة للمهزوم تدريجيًا (تعافٍ)
  gcl=0,           # (أ) نمو التكلفة بعد المستوى 12 (0=الحالي 1.45): منحنى تكلفة أخف يمدّد التقدم دون إطالة الأوقات
  sink_days=0,     # عتبة الهيبة بدل 85% من السعة: فائض فوق (sink_days × دخل اليوم) يُصرف
  focus=5,iron_b=None,pshield=0,iron_t=None,start_pack=0,start_days=0,vsink=0,vs_days=15,vs_boost=.05,cap72=0,pair_decay=1.0,catch=0,insure=0,ally=0,trade=0,quit_on=1,cos=.05,arch=None,arch_lg=6,split=0,fseed=0)         # [ف] المهاجم يختار أفضل من focus مرشحين (غني/ضعيف) => استهداف متكرر واقعي
def run(**kw):
    c=dict(BASE,**kw);N=c['N'];days=c['days'];R=random.Random(c['seed']);R0=None;P=[]
    lvcap=lambda d:30+5*min(c['ext'],d//60) if c['ext'] else 30
    for i in range(N):
        u=R.random();a=ARCH[-1];cc=0
        for x in ARCH:
            cc+=x[1]
            if u*.85<cc:a=x;break
        if R.random()<c['whale_share']:a=('whale',0,8,c['whale_spd'])
        if c['arch']:a=(c['arch'],0,c['arch_lg'],(c['split'] if i%2 else 0))
        p=dict(a=a[0],lg=a[2],sp=a[3],lv={k:0 for k in B},res=dict(gold=20000,wood=10000,stone=8000,iron=2000,food=5000,energy=0,water=0,medicine=0),
          q=[],bank={k:0 for k in RES},prot=True,shield=-1,losses=0,wins=0,lastlv=0,lastday=0,used=0,pool=0,rate=None,cap=None,
          paidmin=0,att=0,streak=0,logged=False,hist=[0]*30,goals=0,prest=0,hit={},lossh=None,rec=[],refund=[],quit=False,lt=[],max72=0,vsunk=0,boost=-1,cosb=R.random()<c['cos'],al=-1,grp=i%2,rev=0.0,pairs={},catchd=-1)
        p['lv']['hq']=1;p['lv']['warehouse']=1;p['res']['iron']+=c['start_pack'];P.append(p)
    ev=lambda d:c['events'] and d%30>=27
    cur=[0]
    def calc(p):
        r={k:0 for k in RES}
        for k2,(res,bo,_,_,u) in B.items():
            L=p['lv'][k2]
            if res and L>0:r[res]+=bo*GO**(L-1)
        pop=8000+2000*p['lv']['hq'];r['gold']+=pop*.15*.5*.85;r['food']-=pop*.01
        tot=sum(p['lv'].values())
        if c['iron_b']:u=next((x[1] for x in c['iron_b'] if tot<=x[0]),c['iron_b'][-1][1])  # شرائح: (أقصى مجموع مستويات, حديد/مستوى/يوم)
        elif c['iron_t']:lo,hi,ref=c['iron_t'];u=lo+(hi-lo)*min(1,tot/ref)
        else:u=c['iron']
        if c['start_days'] and cur[0]<c['start_days']:u=0
        r['iron']-=u*tot/24.0
        p['rate']=r;mm=1.4**(p['lv']['warehouse']-1);p['cap']={k:CAP[k]*mm for k in RES}
    if c['ally']:
        sz=[0]*20
        for p in P:
            w=[(z+1)*(2 if (p['lg']>=6 or p['a']=='whale') else 1) for z in sz];x=R.choices(range(20),w)[0];p['al']=x;sz[x]+=1
    for p in P:calc(p)
    cost=lambda k2,L:{k:v*(GC**L if not c['gcl'] or L<=12 else GC**12*c['gcl']**(L-12)) for k,v in B[k2][2].items()}
    def pick(p,busy,d):
        hq=p['lv']['hq'];best=None;lc=lvcap(d)
        for k2 in B:
            L=p['lv'][k2]
            if L>=lc or B[k2][4]>hq or (k2!='hq' and L+1>hq) or k2 in busy:continue
            cs=cost(k2,L)
            if any(p['res'][k]<v for k,v in cs.items()):continue
            tot=sum(cs.values());res=B[k2][0]
            if k2=='hq':sc=tot/200
            elif k2=='warehouse':sc=tot/4000 if any(p['res'][k]>.8*p['cap'][k] for k in('gold','wood','stone')) else 4e4
            elif k2=='barracks':sc=tot/(400 if p['lg']>=3 else 40)
            elif res in('gold','food','wood','stone','iron'):
                gain=B[k2][1]*GO**L*(1-1/GO) if L>0 else B[k2][1];sc=tot/gain
            else:sc=6e4
            if best is None or sc<best[0]:best=(sc,k2,cs)
        return best
    gw={};prev={};out={};bat=0;rep=0;lootT=0;engage=0;recs=[]
    def S(v):
        v=sorted(v) or [0];return dict(p10=round(v[int(.1*len(v))],1),med=round(st.median(v),1),p90=round(v[min(len(v)-1,int(.9*len(v)))],1))
    for h in range(days*24):
        d=h//24
        if h%24==0 and d in (0,60,150,335):prev[d]=[sum(p['lv'].values()) for p in P]
        cur[0]=d
        if h%24==0 and c['quit_on']:
            for p in P:
                if p['quit']:continue
                rc=sum(1 for x in p['lt'] if h-x<=168);hz=.0015+.004*(rc>=1)+.012*(rc>=2)+.003*(d-p['lastday']>=14)+.004*(p['lv']['hq']>=lvcap(d)-1)  # [ف] خطر انسحاب يومي
                if R.random()<hz:p['quit']=True;p['lg']=0
        if h%24==0:
            for p in P:
                p['hist']=p['hist'][1:]+[1 if p['logged'] else 0];
                if p['logged']:p['streak']+=1;engage+=1;g=1+(1 if p['streak']%7==0 else 0)+(1 if p['streak']%30==0 else 0);p['goals']+=g if c['goals'] else 0
                else:p['streak']=0
                if p['logged']:p['paidmin']+=min(p['sp'],c['spd_cap'] if c['spd_cap'] is not None else 1e9);p['rev']+=(.15 if p['cosb'] else 0)/7
                p['logged']=False
                bonus=c['goals']*(1+min(p['streak'],7)/7) if c['goals'] else 0
                bonus+=(c['catch'] if p['catchd']>d else 0);p['req']=p['sp']+c['free_spd']+bonus
                p['pool']=min(p['req'],c['spd_cap']) if c['spd_cap'] is not None else p['req']
                for rf in p['refund'][:]:
                    pass
        em=1+(c['events'] if ev(d) else 0)
        for p in P:
            r=p['rate'];cp=p['cap'];bk=p['bank']
            for k in RES:
                v=r[k]*(em if r[k]>0 else 1)*(1+c['vs_boost'] if (k=='gold' and p['boost']>d and r[k]>0) else 1)
                if v>0:bk[k]=min(bk[k]+v,v*12)
                else:p['res'][k]=max(0,p['res'][k]+v)
            if p['refund'] and h%24==0:
                for k in('gold','wood','stone','iron'):p['res'][k]=min(cp[k],p['res'][k]+p['refund'][0].get(k,0)/3)
                p['refund'][0]['n']=p['refund'][0].get('n',0)+1
                if p['refund'][0]['n']>=3:p['refund'].pop(0)
            if R.random()<p['lg']/24:
                p['logged']=True
                for k in RES:p['res'][k]=min(cp[k],p['res'][k]+bk[k]);bk[k]=0
                if c['sink']:
                    for k in('gold','iron'):
                        ex=p['res'][k]-(c['sink_days']*max(p['rate'][k],0)*24 if c['sink_days'] and k=='gold' else .85*cp[k]) if not(c['sink_days'] and k=='iron') else 0
                        if ex>0:p['res'][k]-=ex*c['sink'];p['prest']+=ex*c['sink']
                if c['vsink']:
                    ad=(.1 if p['a'].startswith('free') else .4 if p['a'].startswith('paid') else .8)*(1 if p['cosb'] else .6);ex=p['res']['gold']-c['vs_days']*max(p['rate']['gold'],0)*24
                    if ex>0 and p['boost']<=d and R.random()<ad:p['res']['gold']-=ex*c['vsink'];p['vsunk']+=ex*c['vsink'];p['boost']=d+7;p['prest']+=ex*c['vsink']
                slots=1+p['lv']['hq']//10;ch=False;guard=0
                while guard<6:
                    guard+=1
                    for q in list(p['q']):
                        if q[0]<=h:p['q'].remove(q);p['lv'][q[1]]+=1;ch=True
                    if p['q'] and p['pool']>0:
                        q=p['q'][0];rem=(q[0]-h)*60;u=min(p['pool'],rem);p['pool']-=u;p['used']+=u;q[0]-=u/60
                        if q[0]<=h:continue
                    if len(p['q'])<slots:
                        b=pick(p,{x[1] for x in p['q']},d)
                        if b:
                            _,k2,cs=b
                            for k,v in cs.items():p['res'][k]-=v
                            p['q'].append([h+TF(B[k2][3],p['lv'][k2])/60.0,k2]);continue
                    break
                if ch:
                    calc(p);tl=sum(p['lv'].values())
                    if tl>p['lastlv']:
                        p['lastlv']=tl;p['lastday']=d
                        if p['lossh'] is not None:recs.append((h-p['lossh'])/24);p['lossh']=None
                if p['prot'] and (p['lv']['hq']>=8 or d>=60):p['prot']=False
        if h%24==6 and c['trade']:
            for k in('wood','stone','iron'):
                sel=[p for p in P if p['lg']>0 and p['res'][k]>.7*p['cap'][k]];buy=[p for p in P if p['lg']>0 and p['res'][k]<.15*p['cap'][k]]
                for b in buy:
                    if not sel:break
                    s_=sel[-1];need=.3*b['cap'][k]-b['res'][k];amt=min(need,(s_['res'][k]-.6*s_['cap'][k]))
                    if amt<=0:sel.pop();continue
                    s_['res'][k]-=amt;b['res'][k]=min(b['cap'][k],b['res'][k]+amt*.9)   # ضريبة 10% = مصرف
        if h%24==12:
            act=[p for p in P if p['lg']>=3]
            for a in act:
                if R.random()>c['atk']:continue
                pa=100*a['lv']['barracks']*(1+.1*a['lv']['hq'])
                cand=[x for x in (R.choice(P) for _ in range(c['focus'])) if x is not a and not x['prot'] and x['shield']<=h]
                if c['ally'] and a['al']>=0:cand=[x for x in cand if x['al']!=a['al']]
                if c['cap72']:cand=[x for x in cand if sum(1 for y in x['lt'] if h-y<72)<c['cap72']]
                if c['weak']:cand=[x for x in cand if 100*(x['lv']['barracks']+1)*(1+.1*x['lv']['hq'])+50>=c['weak']*pa]
                if c['rep']:cand=[x for x in cand if d-a['hit'].get(id(x),-99)>=c['rep']]
                if not cand:continue
                t=max(cand,key=lambda x:x['res']['gold']/(100*(x['lv']['barracks']+1)*(1+.1*x['lv']['hq'])+50))
                pt=100*(t['lv']['barracks']+1)*(1+.1*t['lv']['hq'])+50
                bat+=1;a['att']+=1
                if d-a['hit'].get(id(t),-99)<7:rep+=1
                prior_rep=1 if d-a['hit'].get(id(t),-99)<7 else 0
                a['hit'][id(t)]=d;a['pairs'][id(t)]=a['pairs'].get(id(t),0)+1;g_=gw.setdefault((a['grp'],t['grp']),[0,0]);g_[0]+=1
                if R.random()<pa/(pa+pt):
                    a['wins']+=1;g_[1]+=1;t['losses']+=1;t['shield']=h+c['shield']*((1+min(t['losses']-1,4)) if c['pshield'] else 1);t['lossh']=h;ins=(1-c['insure']) if sum(1 for y in t['lt'] if h-y<72)>=1 else 1;t['lt'].append(h);t['max72']=max(t['max72'],sum(1 for y in t['lt'] if h-y<72))
                    if c['catch']:t['catchd']=d+3
                    lf=min(1,pt/max(pa,1))*(c['pair_decay'] if prior_rep else 1);stolen={}
                    for k in('gold','wood','stone','iron'):
                        amt=min(t['res'][k]*c['war_loot']*lf*ins,t['res'][k]*.30);t['res'][k]-=amt;a['res'][k]=min(a['cap'][k],a['res'][k]+amt);stolen[k]=amt*c['refund']
                        if k=='gold':lootT+=amt
                    if c['refund']:t['refund'].append(stolen)
        if (d+1) in (30,90,180,365) and h%24==23:
            lvs=lambda g:S([sum(p['lv'].values()) for p in g])['med']
            by={}
            for nm in ('free_low','free_mid','free_active','paid_low','paid_mid','paid_high','whale'):
                g=[p for p in P if p['a']==nm]
                if g:by[nm]=dict(n=len(g),levels=lvs(g),hq=S([p['lv']['hq'] for p in g])['med'],iron_med=round(S([p['res']['iron'] for p in g])['med']),starved=round(sum(p['res']['iron']<1000 for p in g)/len(g),2))
            pv=prev.get(d+1-30);gain=round(st.median([sum(p['lv'].values())-x for p,x in zip(P,pv)]),1) if pv else None
            gainfl=(round(st.median([sum(p['lv'].values())-x for p,x in zip(P,pv) if p['a']=='free_low'] or [0]),1) if pv else None)
            try:cor=round(st.correlation([p['sp'] for p in P],[sum(p['lv'].values()) for p in P]),3)
            except Exception:cor=None
            out[d+1]=dict(levels=S([sum(p['lv'].values()) for p in P]),hq=S([p['lv']['hq'] for p in P]),content_left=round(sum(p['lv']['hq']<lvcap(d) for p in P)/N,3),
              def5=round(sum(p['losses']>=5 for p in P)/N,3),def5_free=round(sum(p['losses']>=5 for p in P if p['a'].startswith('free'))/max(1,sum(p['a'].startswith('free') for p in P)),3),
              stagnant30=round(sum(d-p['lastday']>=30 for p in P)/N,3),gold_med=round(S([p['res']['gold'] for p in P])['med']),iron_med=round(S([p['res']['iron'] for p in P])['med']),
              gold_sat=round(sum(p['res']['gold']>=.9*p['cap']['gold'] for p in P)/N,3),iron_sat=round(sum(p['res']['iron']>=.9*p['cap']['iron'] for p in P)/N,3),
              gain30=gain,gain30_free_low=gainfl,rep_rate=round(rep/max(1,bat),3),battles=bat,recovery_days=round(st.median(recs),1) if recs else None,
              goals_per_day=round(engage/N/(d+1),3),goals_total_per_day=round(sum(p['goals'] for p in P)/N/(d+1),3),prestige_med=round(S([p['prest'] for p in P])['med']),corr_spend_progress=cor,by=by,rep_pair=round(sum(max(0,n-1) for p in P for n in p['pairs'].values())/max(1,bat),3),def72=round(sum(p['max72']>=3 for p in P)/N,3),quit=round(sum(p['quit'] for p in P)/N,3),
              rev=round(sum(p['paidmin']*.02+p['rev'] for p in P)/N,1),vsunk_med=round(S([p['vsunk'] for p in P])['med']),gw={str(k):v for k,v in gw.items()})
    return out,P,R0
