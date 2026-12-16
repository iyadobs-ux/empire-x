# الدفعة 8: تشغيل نموذج الدفعة 7 (ALL = EC+PR، المعادلات الفعلية بلا تعديل) على N لاعب. دراسة فقط.
import sys,json,time
import batch7_model as m
N=int(sys.argv[1]);seed=int(sys.argv[2]) if len(sys.argv)>2 else 7
t=time.time();r=m.run(N=N,seed=seed,label='ALL',EC=True,PR=True)
r['runtime_s']=round(time.time()-t,1);json.dump(r,open(f'batch8_ALL_N{N}_s{seed}.json','w'),indent=1)
print(N,seed,r['runtime_s'],'s')
