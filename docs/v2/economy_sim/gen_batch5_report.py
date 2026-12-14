import json,sys
import batch5_model as m
def L(s):return json.load(open(f'batch5_{s}.json'))['res']
cur,B,BW,D=L('cur'),L('B'),L('B_whale'),L('D');G={g:L(f'g{g}_w') for g in ('3.6','4.5')}
S=lambda v:f"{v['min']:.0f}/{v['med']:.0f}/{v['max']:.0f}"
k=lambda n:f"{n/1e6:.1f}م" if n>=1e6 else f"{n/1e3:.0f}ألف"
rows=['| السيناريو | يوم | HQ أسوأ/وسيط/أفضل | مستويات أسوأ/وسيط/أفضل | ذهب p10/وسيط/p90 | خشب وسيط | حجر وسيط | HQ قليل/متوسط/نشط/مدفوع | هزائم قليل النشاط | استرداد بعد نهب وسيط/p90/أقصى (يوم) | تسريع مدفوع (د) · إيراد (ريال/دافع) |','|---|---|---|---|---|---|---|---|---|---|---|']
for nm,r in (('الحالي',cur),('B g=2.1',B),('B + حيتان 1%',BW),('D: g=3 + سقف 48س + حيتان',D),('g=3.6 + حيتان',G['3.6']),('g=4.5 + حيتان',G['4.5'])):
    for d in ('30','60','90','180'):
        v=r[d];b=v['by'];rc=v['recov_days']
        rows.append(f"| {nm} | {d} | {S(v['hq'])} | {S(v['levels'])} | {k(v['gold']['p10'])}/{k(v['gold']['med'])}/{k(v['gold']['p90'])} | {k(v['wood']['med'])} | {k(v['stone']['med'])} | {b['free_low']['hq']['med']:.0f}/{b['free_mid']['hq']['med']:.0f}/{b['free_active']['hq']['med']:.0f}/{b['paid']['hq']['med']:.0f} | {b['free_low']['defeats']} | {rc['med']:.0f}/{rc['p90']:.0f}/{rc['max']:.0f} | {v['speed_min_per_paid']} · {v['rev_sar_per_paid']} |")
sim='\n'.join(rows)
Ls=(5,10,12,15,18,20,25,30)
f=lambda x:f'{x/60:.0f}د' if x<7200 else f'{x/3600:.1f}س' if x<172800 else f'{x/86400:.1f}ي'
Dt=lambda b,l:min(m.t_B(b,l),172800) if l<=12 else min(b*1.12**12*3.0**(l-12),172800)
tt=['| مبنى (وقت الترقية إلى المستوى) | منحنى |'+'|'.join(f'L{l}' for l in Ls)+'|','|---|---|'+'---|'*len(Ls)]
for c,v in m.B.items():
    for nm,fn in (('حالي',m.t_cur),('B',m.t_B),('D',Dt)):
        tt.append(f'| {c} | {nm} |'+'|'.join(f(fn(v[3],l-1)) for l in Ls)+'|')
tt='\n'.join(tt)
doc=open('../BATCH5_REPORT.template.md',encoding='utf8').read().replace('{{SIM}}',sim).replace('{{TIMES}}',tt)
open('../BATCH5_FINAL_REPORT.md','w',encoding='utf8').write(doc);print(len(doc))
