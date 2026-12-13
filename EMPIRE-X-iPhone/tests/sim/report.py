#!/usr/bin/env python3
"""يولّد جداول ورسومًا من نتائج المحاكاة الشاملة (قاعدة v2sim المحلية). الاستخدام: python3 -I tests/sim/report.py OUTDIR"""
import subprocess, sys, os, csv, io, statistics as st
import matplotlib; matplotlib.use('Agg')
import matplotlib.pyplot as plt
OUT = sys.argv[1] if len(sys.argv) > 1 else 'docs/v2/economy_sim/full'
os.makedirs(OUT, exist_ok=True)
ENV = dict(os.environ, PGHOST=os.environ.get('PGHOST', '/tmp'), PGPORT=os.environ.get('PGPORT', '5461'), PGUSER=os.environ.get('PGUSER', 'postgres'))
def q(sql):
    r = subprocess.run(['psql', '-X', '-qtA', '-F', '\t', '-d', os.environ.get('SIMDB', 'v2sim'), '-c', sql], capture_output=True, text=True, env=ENV)
    return [l.split('\t') for l in r.stdout.strip().split('\n') if l]
def f(x):
    try: return float(x)
    except: return 0.0
PERS = ['free_active', 'free_medium', 'free_inter', 'pay50', 'pay150', 'pay300', 'pay1000']
STR = ['econ', 'mil', 'ind', 'dip', 'tour', 'bal']
HZ = [(1, '1d'), (7, '1w'), (30, '1mo'), (90, '3mo'), (180, '6mo'), (365, '1y')]
maxday = int(f(q('select coalesce(max(day),0) from sim_metrics')[0][0]))
md = []
def tbl(title, head, rows):
    md.append('\n### ' + title + '\n'); md.append('| ' + ' | '.join(head) + ' |'); md.append('|' + '---|' * len(head))
    for r in rows: md.append('| ' + ' | '.join(str(c) for c in r) + ' |')
md.append('# نتائج المحاكاة الاقتصادية الشاملة (آخر يوم مُنفَّذ: %d من 365)\n' % maxday)
# لاعبو المجموعة الأولى فقط في الجداول الرئيسية
base = "join_day=0"
def avg(col, group, day, extra=''):
    return {r[0]: f(r[1]) for r in q(f"select {group}, avg({col}) from sim_metrics m join sim_bots b using(uid) where m.day={day} and b.join_day=0 {extra} group by 1")}
# 1) نمو حسب النمط
for col, title in [('hq', 'مستوى القصر'), ('power', 'القوة العسكرية'), ('gold', 'الذهب'), ('blds', 'مجموع مستويات المباني'), ('rsch', 'مجموع مستويات البحث'), ('fac', 'مجموع مستويات المصانع'), ('troops', 'عدد الجنود'), ('prosperity', 'الازدهار'), ('satisfaction', 'رضا الشعب'), ('stability', 'الاستقرار')]:
    rows = []
    for p in PERS:
        row = [p]
        for d, _ in HZ:
            if d <= maxday: row.append('%.1f' % avg(col, 'b.persona', d).get(p, 0))
            else: row.append('-')
        rows.append(row)
    tbl(title + ' — متوسط عبر الاستراتيجيات الست لكل نمط', ['النمط'] + [h for _, h in HZ], rows)
# 2) الاستراتيجيات (كل الأنماط) وللنشط المجاني فقط
for scope, extra in [('كل الأنماط', ''), ('النشط المجاني فقط', "and b.persona='free_active'")]:
    for col, title in [('power', 'القوة'), ('hq', 'القصر'), ('gold', 'الذهب'), ('prosperity', 'الازدهار')]:
        rows = []
        for s in STR:
            row = [s]
            for d, _ in HZ:
                row.append('%.1f' % avg(col, 'b.strat', d, extra).get(s, 0) if d <= maxday else '-')
            rows.append(row)
        tbl(f'{title} حسب الاستراتيجية ({scope})', ['الاستراتيجية'] + [h for _, h in HZ], rows)
# 3) الفجوة مدفوع/مجاني (نسبة إلى النشط المجاني)
rows = []
for p in PERS:
    row = [p]
    for col in ['hq', 'power', 'blds', 'rsch', 'gold']:
        d = min(maxday, 365); a = avg(col, 'b.persona', d); base_v = a.get('free_active', 1) or 1
        row.append('%.2fx' % (a.get(p, 0) / base_v))
    rows.append(row)
tbl('الفجوة مقابل النشط المجاني عند اليوم %d (نسبة)' % min(maxday, 365), ['النمط', 'القصر', 'القوة', 'المباني', 'البحث', 'الذهب'], rows)
# 4) إنفاق ريال لكل نقطة قوة / مستوى قصر
rows = []
for p in PERS[3:]:
    r = q(f"select avg(spent_sar), avg(power), avg(hq) from sim_metrics m join sim_bots b using(uid) where m.day={min(maxday,365)} and b.persona='{p}' and b.join_day=0")[0]
    rows.append([p, '%.0f' % f(r[0]), '%.0f' % f(r[1]), '%.1f' % f(r[2])])
tbl('الإنفاق التراكمي (ريال) والعائد', ['النمط', 'ريال', 'قوة', 'قصر'], rows)
# 5) تضخم/تجارة/أنشطة الخادم
srv = q('select day, battles, trades, avg_price, avg_infl, avg_rate, active from sim_srv order by day')
tbl('الخادم (عينات)', ['يوم', 'معارك', 'صفقات', 'متوسط سعر الصفقة', 'متوسط التضخم', 'متوسط فائدة', 'نشط 24س'], [[r[0], r[1], r[2], '%.2f' % f(r[3]), '%.2f' % f(r[4]), '%.2f' % f(r[5]), r[6]] for r in srv if int(r[0]) in (1, 7, 30, 90, 180, 270, 365)])
# 6) اللاعبون المتأخرون (انضموا اليوم 90)
late = q("select b.persona, b.strat, m.day - b.join_day as age, m.hq, m.power, m.blds from sim_metrics m join sim_bots b using(uid) where b.join_day=90 and m.day - b.join_day in (7,30,90,180)")
if late:
    rows = []
    for ag in (7, 30, 90, 180):
        for p in ('late_free_active', 'late_pay150'):
            sel = [r for r in late if r[0] == p and int(r[2]) == ag]
            if sel: rows.append([p, ag, '%.1f' % st.mean(f(r[3]) for r in sel), '%.0f' % st.mean(f(r[4]) for r in sel), '%.1f' % st.mean(f(r[5]) for r in sel)])
    tbl('اللاعبون المتأخرون (انضموا اليوم 90) بعد عمر معيّن', ['النمط', 'عمر (يوم)', 'قصر', 'قوة', 'مباني'], rows)
    rows = []
    for ag in (7, 30, 90, 180):
        for p in ('free_active', 'pay150'):
            r = q(f"select avg(m.hq), avg(m.power), avg(m.blds) from sim_metrics m join sim_bots b using(uid) where b.join_day=0 and b.persona='{p}' and m.day={ag}")
            if r and r[0][0]: rows.append(['(مرجع) ' + p, ag, '%.1f' % f(r[0][0]), '%.0f' % f(r[0][1]), '%.1f' % f(r[0][2])])
    tbl('مرجع: المجموعة الأولى عند العمر نفسه', ['النمط', 'عمر (يوم)', 'قصر', 'قوة', 'مباني'], rows)
    for ag in (30, 90, 180):
        d = 90 + ag
        if d <= maxday:
            r = q(f"select (select avg(power) from sim_metrics m join sim_bots b using(uid) where m.day={d} and b.join_day=90 and b.persona='late_free_active'), (select avg(power) from sim_metrics m join sim_bots b using(uid) where m.day={d} and b.join_day=0 and b.persona='free_active'), (select avg(power) from sim_metrics m join sim_bots b using(uid) where m.day={d} and b.join_day=0 and b.persona='pay1000')")[0]
            md.append(f'\n- اليوم {d}: قوة المتأخر المجاني {f(r[0]):.0f} مقابل المجاني القديم {f(r[1]):.0f} ومنفق 1000 ريال {f(r[2]):.0f} (نسبة المتأخر/القديم = {f(r[0])/(f(r[1]) or 1):.2f}).')
# 7) أسباب الرفض وأعداد النجاح
tbl('أكثر أسباب الفشل (عدد محاولات)', ['السبب', 'عدد'], q('select code, n from sim_err order by n desc limit 25'))
tbl('نجاح الأفعال', ['الفعل', 'عدد'], q('select act, n from sim_ok order by n desc'))
# رسوم
def series(col, group_expr, where="b.join_day=0"):
    rows = q(f"select m.day, {group_expr}, avg(m.{col}) from sim_metrics m join sim_bots b using(uid) where {where} group by 1,2 order by 1,2")
    out = {}
    for d, g, v in rows: out.setdefault(g, []).append((int(d), f(v)))
    return out
def plot(col, group_expr, title, fname, logy=False, order=None):
    s = series(col, group_expr); plt.figure(figsize=(9, 4.8))
    for g in (order or sorted(s)):
        if g in s: plt.plot([x for x, _ in s[g]], [y for _, y in s[g]], label=g)
    if logy: plt.yscale('log')
    plt.title(title); plt.xlabel('day'); plt.legend(fontsize=8); plt.grid(alpha=.3); plt.tight_layout(); plt.savefig(os.path.join(OUT, fname), dpi=110); plt.close()
for col, t in [('hq', 'HQ level'), ('power', 'Military power'), ('gold', 'Gold'), ('blds', 'Building levels'), ('rsch', 'Research levels'), ('prosperity', 'Prosperity'), ('satisfaction', 'Satisfaction')]:
    plot(col, 'b.persona', t + ' by persona', f'persona_{col}.png', order=PERS + ['late_free_active', 'late_pay150'])
    plot(col, 'b.strat', t + ' by strategy', f'strategy_{col}.png', order=STR)
srv_d = [int(r[0]) for r in srv]
if srv_d:
    plt.figure(figsize=(9, 4.8)); plt.plot(srv_d, [f(r[4]) for r in srv], label='inflation'); plt.plot(srv_d, [f(r[5]) for r in srv], label='rate'); plt.legend(); plt.grid(alpha=.3); plt.title('Server inflation / rate'); plt.tight_layout(); plt.savefig(os.path.join(OUT, 'server_infl.png'), dpi=110); plt.close()
    plt.figure(figsize=(9, 4.8)); plt.plot(srv_d, [f(r[1]) for r in srv], label='battles (cum)'); plt.plot(srv_d, [f(r[2]) for r in srv], label='trades (cum)'); plt.legend(); plt.grid(alpha=.3); plt.title('Wars and trade (cumulative)'); plt.tight_layout(); plt.savefig(os.path.join(OUT, 'server_activity.png'), dpi=110); plt.close()
open(os.path.join(OUT, 'RESULTS.md'), 'w').write('\n'.join(md) + '\n')
print('ok', maxday, len(md))
