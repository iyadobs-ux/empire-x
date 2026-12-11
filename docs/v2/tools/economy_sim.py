#!/usr/bin/env python3
"""EMPIRE X 2.0 - stylized economy model (NOT real play data). Run: python3 economy_sim.py
Single aggregated 'city level' L. Income/h I(L)=I0*gi^L ; cost C(L)=C0*gc^L ; time T(L)=T0*gt^L hours.
Paid packs grant production-HOURS of current income (scales with level -> no inflation), capped daily."""
import json,sys
I0,gi=60,1.16; C0,gc=2500,1.50; T0,gt=0.10,1.42
STORE_H=12   # offline accrual cap (hours of income)
def run(name,active_h,build_speed,sar_month,catchup=False,start_day=0,days=365,median=None):
    L=1; gold=100000; t=0.0; out={}; hours_bought=0
    marks=[1,7,30,90,180,365]
    day=0; busy_until=0.0
    for hour in range(days*24):
        d=hour//24
        if d<start_day: continue
        inc=I0*gi**L
        mult=1.0
        if catchup and median and L<0.6*median.get(d,L): mult=1.0+min(0.5,(0.6*median[d]-L)*0.1)
        gold=min(gold+inc*mult, inc*mult*STORE_H*4+C0*gc**L*2) # storage soft cap
        if hour%24==0 and sar_month: gold+=inc*0.6*(sar_month/30)  # daily purchase -> production-hours
        if hour>=busy_until and (hour%24)<active_h:
            c=C0*gc**L
            if gold>=c:
                gold-=c; busy_until=hour+T0*gt**L/build_speed; 
                L_next=L+1
                # level applies when done (approx: immediate on start of last hour)
                L=L_next
        if (d+1) in marks and hour%24==23: out[d+1]=L
    return out
res={}
res['free_active']=run('free',6,1.0,0)
res['free_casual']=run('casual',2,1.0,0)
res['mid_30sar']=run('mid',6,1.1,30)
res['high_300sar']=run('high',8,1.2,300)
res['late_join_d90_free']=run('late',6,1.0,0,start_day=90)
print(json.dumps(res,indent=1))
