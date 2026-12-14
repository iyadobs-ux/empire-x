import batch4_model3 as m, json, sys
def mk(g,name):
    def f(base,L):
        t=base*1.12**L
        return t if L<=12 else base*1.12**12*g**(L-12)
    f.__name__=name;return f
C={'cur':None,'A_g1.8':mk(1.8,'A_g1.8'),'B_g2.1':mk(2.1,'B_g2.1'),'C_g2.5':mk(2.5,'C_g2.5')}
out=[]
N=int(sys.argv[1]) if len(sys.argv)>1 else 300
for nm,f in C.items():
    for sp,fr in ((0,0),(60,30)):
        r=m.run(N,1.12,tfn=f,spd_min=sp,free_spd=fr,sink=True);r['label']=nm;r['spd']=sp;r['free']=fr;out.append(r)
        d=r['res'];print(nm,sp,fr,{k:(d[k]['hq']['med'],d[k]['by']['paid']['hq']['med'],d[k]['by']['free_active']['hq']['med'],d[k]['by']['free_low']['hq']['med'],round(d[k]['gold_stock']['med']/1e3),d[k]['rev_sar_per_paid']) for k in d},flush=True)
json.dump(out,open('batch4_curves_results2.json','w'),indent=1)
