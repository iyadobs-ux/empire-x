#!/usr/bin/env python3
"""الدفعة 8 (شبكة/تكرار): انقطاع أثناء عملية مالية، إعادة إرسال، ضغط مزدوج، تجديد جلسة. الدفعة 7 (واجهة): سوق التبادل، الحماية، شرح المؤشرات، الإشعارات الحية، الدعم، المتجر — Playwright فوق PG16 محلي + لقطات."""
import os,sys,time
sys.path.insert(0,os.path.dirname(__file__))
import shim
from run import setup,sh,SHOTS
from run3_found import signup,step1,finish
from playwright.sync_api import sync_playwright
P=F=0
def ck(c,m):
    global P,F
    if c:P+=1;print('PASS',m)
    else:F+=1;print('FAIL',m)
def q(sql):return sh('psql -X -qtA -d v2ui -c "%s"'%sql.replace('"','\\"')).stdout.strip()
def more(pg):
    pg.click('#nav button:last-child');pg.wait_for_selector('#b7m',timeout=8000)
def close(pg):
    pg.evaluate("document.querySelectorAll('.ov').forEach(o=>o.remove())")
def main():
    setup();srv=shim.start();url='http://127.0.0.1:%d/v2/'%srv.server_port;errs=[];bad=[]
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
        c=b.new_context(viewport={'width':390,'height':844},locale='ar');c.add_init_script("localStorage.setItem('exv2.intro','1')");pg=c.new_page()
        pg.on('pageerror',lambda e:errs.append(str(e)));pg.on('response',lambda r:bad.append((r.status,r.url)) if r.status>=500 else None)
        signup(pg,url,'b7@example.test');step1(pg,'دولة التجربة','مدينة','حاكم');finish(pg);pg.wait_for_selector('#ent');pg.click('#ent');pg.wait_for_selector('#cv');pg.wait_for_selector('#adv:not([hidden])')
        E=q("select id from empires where name='دولة التجربة'");U=q("select user_id from empires where id='%s'"%E)
        q("update empire_state set onboarding_step=9, hq_level=12 where empire_id='%s'; update buildings set level=12 where empire_id='%s' and code='hq'; insert into buildings(empire_id,code,level) values('%s','market',2) on conflict (empire_id,code) do update set level=2; update empire_resources set amount=3000000 where empire_id='%s'; update empire_resources set amount=0 where empire_id='%s' and res_code='wood'"%(E,E,E,E,E))
        pg.reload();pg.wait_for_selector('#cv');pg.wait_for_timeout(800)
        Q=lambda:q("select count(*) from v2_exchange_log where empire_id='%s'"%E)
        W=lambda:float(q("select amount from empire_resources where empire_id='%s' and res_code='wood'"%E))
        call="(key)=>API.rpc('v2_exchange',{p_from:'gold',p_to:'wood',p_out:1000,p_max_cost:100000000,p_idem:key}).then(r=>'ok',e=>'err:'+(e.message||e))"
        # 1) ضغط مزدوج سريع من الواجهة
        more(pg);pg.click('#bx');pg.wait_for_selector('#xq .row');pg.wait_for_function("!document.querySelector('#xgo').disabled");w0=W()
        pg.dblclick('#xgo');pg.wait_for_timeout(2000);ck(Q()=='1','ضغط مزدوج على زر التبادل: سجل واحد فقط');ck(abs(W()-w0-1000)<1,'ضغط مزدوج: الخشب +1000 مرة واحدة');close(pg)
        # 2) 8 طلبات متزامنة بنفس المفتاح
        w0=W();n0=int(Q());r=pg.evaluate("async()=>{const k=API.idem();const f=%s;return await Promise.all([1,2,3,4,5,6,7,8].map(()=>f(k)))}"%call)
        pg.wait_for_timeout(800);ck(int(Q())-n0==1,'8 طلبات متزامنة بنفس المفتاح: سجل واحد (%s)'%r[:3]);ck(abs(W()-w0-1000)<1,'تزامن: لا خصم/مكافأة مزدوجة')
        # 3) انقطاع قبل الإرسال ثم إعادة الإرسال بنفس المفتاح بعد عودة الاتصال
        w0=W();n0=int(Q());pg.evaluate("window.__k=API.idem()");c.set_offline(True)
        r1=pg.evaluate("async()=>await (%s)(window.__k)"%call);c.set_offline(False);ck(str(r1).startswith('err') and int(Q())==n0,'انقطاع قبل الإرسال: فشل نظيف بلا أثر (%s)'%str(r1)[:40])
        r2=pg.evaluate("async()=>await (%s)(window.__k)"%call);r3=pg.evaluate("async()=>await (%s)(window.__k)"%call);pg.wait_for_timeout(500)
        ck(int(Q())-n0==1 and abs(W()-w0-1000)<1,'إعادة الإرسال بنفس المفتاح مرتين بعد الاتصال: تنفيذ واحد (%s,%s)'%(r2,r3))
        # 4) انقطاع بعد وصول الطلب للخادم (الاستجابة تضيع) ثم إعادة الإرسال
        w0=W();n0=int(Q());pg.evaluate("window.__k2=API.idem()")
        pg.route('**/rest/v1/rpc/v2_exchange',lambda route:(route.fetch(),route.abort('connectionreset')))
        r4=pg.evaluate("async()=>await (%s)(window.__k2)"%call);pg.unroute('**/rest/v1/rpc/v2_exchange')
        ck(str(r4).startswith('err'),'ضياع الاستجابة: العميل يرى فشلًا');ck(int(Q())-n0==1,'الخادم نفّذ مرة واحدة رغم ضياع الاستجابة')
        r5=pg.evaluate("async()=>await (%s)(window.__k2)"%call);pg.wait_for_timeout(500)
        ck(int(Q())-n0==1 and abs(W()-w0-1000)<1,'إعادة الإرسال بعد ضياع الاستجابة: بلا خصم مزدوج (%s)'%r5)
        # 5) تجديد الجلسة: انتهاء الرمز ثم عملية
        pg.evaluate("(()=>{try{var s=JSON.parse(localStorage.getItem('exv2.session'));s.expires_at=1;localStorage.setItem('exv2.session',JSON.stringify(s))}catch(e){}})()")
        pg.reload();pg.wait_for_selector('#cv',timeout=15000);ck(pg.evaluate("!!localStorage.getItem('exv2.session')"),'تجديد الجلسة بعد انتهاء الصلاحية: الجلسة باقية والمدينة تُحمَّل')
        # 6) استعادة الحالة بعد انقطاع
        c.set_offline(True);pg.wait_for_timeout(1500);c.set_offline(False);pg.wait_for_timeout(14000);ck(pg.locator('#cv').count()==1 and not errs,'استعادة بعد انقطاع: الواجهة سليمة بلا أخطاء JS %s'%errs[:2])
        b.close()
    print('run8: pass=%d fail=%d'%(P,F));sys.exit(1 if F else 0)
main()
