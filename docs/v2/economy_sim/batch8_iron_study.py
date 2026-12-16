# الدفعة 8: دراسة حلول فائض الحديد (محاكاة فقط — لا تطبيق). يعتمد batch8_model.py (= batch7 + مفاتيح اختبار).
import sys,json,time
sys.path.insert(0,'.')
import batch8_model as m
SC={'S0_base_ALL':{},'S1_projects_industry':dict(projmul=4,extra=3000000),'S2_military_upkeep':dict(up=8),'S3_prod_cut_storage_loss':dict(ironprod=.6,decay=.05),'S4_combo':dict(up=6,projmul=2,extra=1500000,decay=.02),'C1_current':dict(ws=1.16),'C2_0130_only':dict(ws=1.19),'C3_S4_only':dict(ws=1.16,up=6,projmul=2,extra=1500000,decay=.02),'C4_0130_S4':dict(ws=1.19,up=6,projmul=2,extra=1500000,decay=.02)}
def go(name,N,seed):
    m.setX(**SC[name]);t=time.time();r=m.run(N=N,seed=seed,label=name,EC=True,PR=True);r['X']=SC[name];r['runtime_s']=round(time.time()-t,1)
    json.dump(r,open(f'batch8_{name}_N{N}_s{seed}.json','w'));return r
if __name__=='__main__':
    N=int(sys.argv[1]);seeds=[int(x) for x in sys.argv[2].split(',')];names=sys.argv[3].split(',') if len(sys.argv)>3 else list(SC)
    for n in names:
        for s in seeds:go(n,N,s);print(n,N,s,flush=True)
