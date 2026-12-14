import batch5_model as m, json
def t(base,L):
    x=base*1.12**L if L<=12 else base*1.12**12*3.0**(L-12)
    return min(x,172800)
r=m.run(tfn=t,label='D_g3.0_cap48h',whale_share=.01);json.dump(r,open('batch5_D.json','w'),indent=1)
print({d:(x['hq']['min'],x['hq']['med'],x['hq']['max'],x['by']['free_active']['hq']['med'],x['by']['paid']['hq']['med'],x['by']['whale']['hq']['med'],x['rev_sar_per_paid'],x['speed_min_per_paid'],x['recov_days']['med']) for d,x in r['res'].items()})
def f(x):return f'{x/60:.0f}د' if x<7200 else f'{x/3600:.1f}س' if x<172800 else f'{x/86400:.1f}ي'
for L in (15,18,20,25,30):print(L,f(t(120,L-1)),f(t(60,L-1)),f(t(150,L-1)))
