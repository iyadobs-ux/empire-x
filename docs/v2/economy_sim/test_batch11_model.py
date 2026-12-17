import json,sys
import batch10_model as o, batch11_model as n
P=F=0
def ok(c,m):
    global P,F
    if c:P+=1
    else:F+=1;print('FAIL',m)
KW=dict(N=300,seed=5,EC=True,PR=True,days=120,snap=(30,120))
ok(json.dumps(o.run(**KW)['res'],sort_keys=True)==json.dumps(n.run(**KW)['res'],sort_keys=True),'الافتراضي مطابق للدفعة 10')
# المستويات 1..8: أزمنة المنحنيات المتدرجة مطابقة للحالي (أول 5 دقائق)
ok(all(abs(n.t_G1(120,L)-n.t_cur(120,L))<1e-9 for L in range(1,11)) and all(abs(n.t_G3(120,L)-n.t_cur(120,L))<1e-9 for L in range(1,9)),'المستويات الأولى مطابقة')
ok(n.t_cur(120,25)<n.t_G1(120,25)<n.t_G2(120,25)<n.t_B(120,25),'ترتيب الصعوبة عند L25: cur<G1<G2<B')
a=n.run(iron_upkeep=0,**KW)['res'][120]['iron']['med'];b=n.run(iron_upkeep=300,**KW)['res'][120]['iron']['med']
ok(b<a,'حوض الحديد يخفض مخزون الحديد %s<%s'%(b,a))
x=n.run(**KW)['res'][120]['gold']['med'];y=n.run(war_loot=0.05,**KW)['res'][120]['gold']['med']
ok(y!=x,'war_loot يغيّر النتائج')
print('test_batch11_model: pass=%d fail=%d'%(P,F));sys.exit(1 if F else 0)
