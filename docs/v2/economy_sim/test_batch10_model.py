# اختبارات تثبت تأثير whale_share وpaid_spd وspd_cap وتوافق القيم الافتراضية مع نموذج الدفعة 7.
import json,sys
import batch7_model as old, batch10_model as new
P=F=0
def ok(c,m):
    global P,F
    if c:P+=1
    else:F+=1;print('FAIL',m)
KW=dict(N=300,seed=5,EC=True,PR=True,days=120,snap=(30,120))
a=old.run(**KW);b=new.run(**KW)
ok(json.dumps(a['res'],sort_keys=True)==json.dumps(b['res'],sort_keys=True),'الافتراضي مطابق تمامًا لنموذج الدفعة 7')
w=new.run(whale_share=0.05,**KW);ok('whale' in w['res'][120]['by'] and w['res'][120]['by']['whale']['n']>0,'whale_share>0 ينتج لاعبي whale')
ok('whale' not in b['res'][120]['by'],'بدون whale_share لا whale')
ok(json.dumps(w['res'][120],sort_keys=True)!=json.dumps(b['res'][120],sort_keys=True),'whale_share يغيّر النتائج')
KB=dict(KW,tfn=new.t_B)  # منحنى B: الانتظار يحكم فيظهر أثر التسريع (في t_cur أزمنة البناء ≤54د فلا يُستخدم التسريع أصلًا)
lo=new.run(paid_spd=0,**KB);b=new.run(**KB);hi=new.run(paid_spd=600,**KB)
sp=lambda r:r['res'][120]['speed_min_per_paid']
ok(sp(lo)<sp(b)<sp(hi),'paid_spd يغيّر استخدام التسريع للمدفوعين: %s < %s < %s'%(sp(lo),sp(b),sp(hi)))
ok(lo['res'][120]['by']['paid_low']['hq']['med']<=hi['res'][120]['by']['paid_low']['hq']['med'],'مزيد من التسريع لا يضر HQ المدفوع')
wu=new.run(whale_share=0.05,**KB);wc=new.run(whale_share=0.05,spd_cap=180,**KB)
ok(wc['res'][120]['speed_min_per_paid']<wu['res'][120]['speed_min_per_paid'],'سقف 180 يخفض استخدام التسريع')
ok(wc['res'][120]['by']['whale']['hq']['med']<=wu['res'][120]['by']['whale']['hq']['med'],'سقف 180 لا يرفع تقدم الحوت')
print('test_batch10_model: pass=%d fail=%d'%(P,F));sys.exit(1 if F else 0)
