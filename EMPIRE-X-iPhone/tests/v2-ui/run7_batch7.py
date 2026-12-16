#!/usr/bin/env python3
"""الدفعة 7 (واجهة): سوق التبادل، الحماية، شرح المؤشرات، الإشعارات الحية، الدعم، المتجر — Playwright فوق PG16 محلي + لقطات."""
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
        more(pg);ck(pg.locator('#b7m button').count()==6,'قائمة المزيد: 6 مداخل جديدة')
        pg.screenshot(path=SHOTS+'/b7-more.png');pg.locator('#b7m').scroll_into_view_if_needed();pg.locator('#b7m').screenshot(path=SHOTS+'/b8-more-tiles.png')
        # --- سوق التبادل
        pg.click('#bx');pg.wait_for_selector('#xq .row');ck('السعر' in pg.inner_text('#xq'),'التبادل: عرض السعر والتكلفة قبل التأكيد')
        pg.screenshot(path=SHOTS+'/b7-exchange.png');w0=float(q("select amount from empire_resources where empire_id='%s' and res_code='wood'"%E))
        pg.wait_for_function("!document.querySelector('#xgo').disabled");pg.click('#xgo');pg.wait_for_timeout(1500)
        w1=float(q("select amount from empire_resources where empire_id='%s' and res_code='wood'"%E));ck(w1-w0>=1000,'التبادل: الخشب زاد 1000 على الخادم (%s→%s)'%(w0,w1))
        ck(q("select count(*) from v2_exchange_log where empire_id='%s'"%E)=='1','التبادل: سجل واحد')
        pg.fill('#xa','99999999');pg.wait_for_timeout(700);ck(pg.is_disabled('#xgo'),'التبادل: كمية كبيرة جدًا تعطّل التأكيد')
        close(pg)
        # --- الحماية
        pg.click('#bp');pg.wait_for_selector('.ov .frame');pg.wait_for_timeout(500);ck('الحماية' in pg.inner_text('.ov')and '20%' in pg.inner_text('.ov'),'الحماية: الحالة ونسبة الـ20% ظاهرتان')
        pg.screenshot(path=SHOTS+'/b7-protect.png');close(pg)
        # --- شرح المؤشرات
        pg.click('#be');pg.wait_for_selector('.ov .frame');pg.wait_for_timeout(600);tx=pg.inner_text('.ov');ck('الغذاء' in tx and 'التعليم' in tx and 'الصحة' in tx,'الشرح: عوامل الرضا والتعليم والصحة')
        pg.screenshot(path=SHOTS+'/b7-explain.png');close(pg)
        # --- إشعارات حية
        q("insert into notifications(target,user_id,kind,title,body,cat) values('player','%s','system','🏗️ اختبار بناء','نص','build'),('player','%s','warning','⚔️ اختبار هجوم','نص','attack')"%(U,U))
        pg.click('#bn');pg.wait_for_selector('#nct');pg.wait_for_timeout(500);ck(pg.locator('[data-d]').count()==2,'الإشعارات: عنصران')
        pg.click('#nct button[data-c="attack"]');pg.wait_for_timeout(600);ck(pg.locator('[data-d]').count()==1,'الإشعارات: تصفية بالفئة')
        pg.click('#nct button[data-c=""]');pg.wait_for_timeout(500)
        q("insert into notifications(target,user_id,kind,title,body,cat) values('player','%s','system','🔬 حيّ','وصل بلا إعادة تحميل','research')"%U)
        pg.wait_for_function("document.querySelectorAll('[data-d]').length==3",timeout=20000);ck(True,'الإشعارات: تحديث حي بلا إعادة تحميل الصفحة')
        pg.screenshot(path=SHOTS+'/b7-notes.png')
        pg.click('#nra');pg.wait_for_timeout(700);ck(q("select count(*) from notification_reads where user_id='%s'"%U)=='3','الإشعارات: تعليم الكل كمقروء')
        n0=pg.locator('[data-d]').count();pg.click('[data-d]');pg.wait_for_timeout(700);ck(pg.locator('[data-d]').count()==n0-1,'الإشعارات: حذف (واحد أقل من %d؛ التنبيهات الذكية قد تُنشئ إشعار حدث عالمي)'%n0)
        n1=pg.locator('[data-d]').count();nb=int(q("select count(*) from notifications where user_id='%s' and cat='build'"%U));pg.click('#nst');pg.click('[data-m="build"]');pg.wait_for_timeout(700);ck(pg.locator('[data-d]').count()<n1,'الإشعارات: كتم فئة يخفيها')
        close(pg)
        # --- الدعم
        pg.click('#bs');pg.wait_for_selector('#b7send');pg.fill('#b7ss','مشكلة تجريبية');pg.fill('#b7sb','وصف المشكلة بالتفصيل');pg.select_option('#b7sp','high');pg.click('#b7send');pg.wait_for_selector('.ov [data-cl]',timeout=8000)
        ck(q("select priority from tickets where user_id='%s'"%U)=='high','الدعم: تذكرة بأولوية عالية')
        q("insert into ticket_messages(ticket_id,author,staff,body) select id,gen_random_uuid(),true,'تم استلام بلاغك' from tickets where user_id='%s'"%U)
        pg.click('.ov [data-t]');pg.wait_for_timeout(500);pg.click('.ov [data-t]');pg.wait_for_timeout(600);ck('تم استلام بلاغك' in pg.inner_text('.ov'),'الدعم: رد الإدارة يظهر في المحادثة')
        pg.screenshot(path=SHOTS+'/b7-support.png')
        pg.click('.ov [data-cl]');pg.wait_for_selector('.ov [data-ro]',timeout=8000);ck(q("select status from tickets where user_id='%s'"%U)=='closed','الدعم: إغلاق')
        pg.click('.ov [data-ro]');pg.wait_for_selector('.ov [data-cl]',timeout=8000);ck(q("select status from tickets where user_id='%s'"%U)=='open','الدعم: إعادة فتح');close(pg)
        # --- المتجر
        pg.click('#bsh');pg.wait_for_selector('#srs',timeout=8000);ck('180' in pg.inner_text('.ov'),'المتجر: سقف التسريع 180 ظاهر')
        pg.click('[data-bp="advisor_30"]');pg.wait_for_timeout(2500);ck(q("select count(*) from v2_subs where empire_id='%s' and kind='advisor'"%E)=='1','المتجر: اشتراك المستشار (Sandbox)')
        pg.click('#sadv');pg.wait_for_timeout(800);ck(len(pg.inner_text('#sx'))>3,'المتجر: تقرير المستشار')
        pg.click('#srs');pg.wait_for_timeout(800);ck('استعادة' in pg.inner_text('#sx') or 'Restored' in pg.inner_text('#sx'),'المتجر: استعادة المشتريات')
        pg.screenshot(path=SHOTS+'/b7-shop.png');close(pg)
        # --- هجوم على هدف مدرَّع من الواجهة: رسالة عربية واضحة
        ck(not errs,'لا أخطاء JS: %s'%errs[:2]);ck(not bad,'لا 5xx: %s'%bad[:2])
        b.close()
    print('run7: pass=%d fail=%d'%(P,F));sys.exit(1 if F else 0)
main()
