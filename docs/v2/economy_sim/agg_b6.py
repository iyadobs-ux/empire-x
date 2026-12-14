import json,statistics as st
SC=['base','EC','PR','ALL'];SEEDS=[7,11,12];DAYS=['7','30','90','180','365']
D={s:[json.load(open(f'batch6_{s}_{k}.json'))['res'] for k in SEEDS] for s in SC}
def m(sc,d,f):
    v=[f(r[d]) for r in D[sc]];return st.mean(v),min(v),max(v)
def fm(t,dp=1):return f"{t[0]:.{dp}f}" if abs(t[2]-t[1])<1e-9 else f"{t[0]:.{dp}f} ({t[1]:.{dp}f}–{t[2]:.{dp}f})"
K=lambda x:f"{x/1e6:.1f}م" if x>=1e6 else f"{x/1e3:.0f}ألف"
out=[]
def tbl(title,head,rows):
    out.append(f"\n### {title}\n| "+" | ".join(head)+" |\n|"+"---|"*len(head))
    for r in rows:out.append("| "+" | ".join(str(x) for x in r)+" |")
tbl('مستوى القصر (وسيط الدفعة الأساسية؛ متوسط 3 بذور، المدى بين قوسين) — أسوأ/وسيط/أفضل في اليوم 365',['سيناريو']+[f'يوم {d}' for d in DAYS]+['أسوأ/أفضل (365)'],
    [[sc]+[fm(m(sc,d,lambda v:v['hq']['med'])) for d in DAYS]+[f"{fm(m(sc,'365',lambda v:v['hq']['min']),0)}/{fm(m(sc,'365',lambda v:v['hq']['max']),0)}"] for sc in SC])
tbl('الموارد (وسيط) عند 90 و180 و365 يومًا: ذهب/خشب/حجر/حديد',['سيناريو']+[f'يوم {d}' for d in ('90','180','365')],
    [[sc]+[ "/".join(K(m(sc,d,lambda v,k=k:v[k]['med'])[0]) for k in ('gold','wood','stone','iron')) for d in ('90','180','365')] for sc in SC])
tbl('التضخم: إجمالي الذهب لدى كل اللاعبين (مليار) ونمو 180→365؛ سعر السوق (ذهب/خشب) ومشاريع الذهب لكل لاعب',['سيناريو','ذهب كلي 180','ذهب كلي 365','نمو ×','سعر السوق يوم 365','مشاريع/لاعب 365'],
    [[sc,f"{m(sc,'180',lambda v:v['gold_total']/1e9)[0]:.1f}",f"{m(sc,'365',lambda v:v['gold_total']/1e9)[0]:.1f}",f"{m(sc,'365',lambda v:v['gold_total'])[0]/m(sc,'180',lambda v:v['gold_total'])[0]:.2f}",f"{m(sc,'365',lambda v:v['price'])[0]:.1f}",f"{m(sc,'365',lambda v:v['proj'])[0]:.1f}"] for sc in SC])
ARC=['free_low','free_mid','free_active','paid_low','paid_mid','paid_high']
tbl('قصر وسيط حسب النمط عند يوم 180 / 365',['نمط']+SC,[[a]+[f"{m(sc,'180',lambda v,a=a:v['by'][a]['hq']['med'])[0]:.0f} / {m(sc,'365',lambda v,a=a:v['by'][a]['hq']['med'])[0]:.0f}" for sc in SC] for a in ARC])
tbl('الهزائم لكل لاعب كل 30 يومًا (تراكمي/365×30) وقوة قتالية وسيطة وبطالة الطابور عند 365',['نمط']+[f'{sc} هزائم/30ي' for sc in SC]+['قوة (base)','قوة (ALL)','طابور فارغ عند الدخول (base)'],
    [[a]+[f"{m(sc,'365',lambda v,a=a:v['by'][a]['defeats'])[0]/365*30:.2f}" for sc in SC]+[f"{m('base','365',lambda v,a=a:v['by'][a]['power'])[0]:.0f}",f"{m('ALL','365',lambda v,a=a:v['by'][a]['power'])[0]:.0f}",f"{m('base','365',lambda v,a=a:v['by'][a]['idle'])[0]:.2f}"] for a in ARC])
tbl('فجوة القوة: HQ الأعلى إنفاقًا مقابل النشط المجاني (عند 180/365) وإيراد التسريع لكل دافع بالريال (365) ودقائق التسريع',['سيناريو','HQ مرتفع الإنفاق − النشط (180)','(365)','إيراد/دافع (ريال)','د تسريع/دافع'],
    [[sc,f"{m(sc,'180',lambda v:v['by']['paid_high']['hq']['med']-v['by']['free_active']['hq']['med'])[0]:+.1f}",f"{m(sc,'365',lambda v:v['by']['paid_high']['hq']['med']-v['by']['free_active']['hq']['med'])[0]:+.1f}",f"{m(sc,'365',lambda v:v['rev_sar_per_paid'])[0]:.0f}",f"{m(sc,'365',lambda v:v['speed_min_per_paid'])[0]:.0f}"] for sc in SC])
rows=[]
for J in ('30','90','180'):
    rows.append([f"+{J} يومًا",f"{m('base','365',lambda v,J=J:v['cohorts'][J]['hq']['med'])[0]:.0f}"]+[f"{m(sc,'365',lambda v,J=J:v['cohorts'][J]['hq']['med'])[0]:.0f} / {m(sc,'365',lambda v,J=J:v['cohorts'][J]['hq']['med'])[0]*0+m(sc,'365',lambda v,J=J:v['cohorts'][J]['defeats'])[0]:.1f}" for sc in SC[1:]])
tbl('اللاعبون المنضمون متأخرًا: HQ وسيط عند 365 (base) ثم «HQ / هزائم» في بقية السيناريوهات؛ للمقارنة قصر المخضرمين عند 365 = '+f"{m('base','365',lambda v:v['hq']['med'])[0]:.0f}",['دفعة','base HQ']+SC[1:],rows)
tbl('مؤشرات الإحباط عند 365: أيام تعافٍ بعد النهب (وسيط/p90/أقصى)',['سيناريو','وسيط','p90','أقصى'],[[sc,f"{m(sc,'365',lambda v:v['recov_days']['med'])[0]:.0f}",f"{m(sc,'365',lambda v:v['recov_days']['p90'])[0]:.0f}",f"{m(sc,'365',lambda v:v['recov_days']['max'])[0]:.0f}"] for sc in SC])
open('../BATCH6_SIM_TABLES.md','w',encoding='utf8').write("\n".join(out))
print("\n".join(out))
