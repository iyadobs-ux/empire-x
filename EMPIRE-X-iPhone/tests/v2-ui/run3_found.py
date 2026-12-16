#!/usr/bin/env python3
"""الدفعة 2: تأسيس الدولة (حالات الاسم/العاصمة/القائد) + FTUE حتى المدينة + حسابان مستقلان + حفظ التقدم. Playwright فوق PG16 عبر الشيم."""
import os,sys,time
sys.path.insert(0,os.path.dirname(__file__))
import shim
from run import setup,sh,SHOTS
from playwright.sync_api import sync_playwright
P=F=0
def ck(c,m):
    global P,F
    if c:P+=1;print('PASS',m)
    else:F+=1;print('FAIL',m)
def signup(pg,url,email,pw='Pass123456'):
    pg.goto(url);pg.wait_for_selector('#em');pg.click('[data-m=signup]');pg.fill('#em',email);pg.fill('#pw',pw);pg.click('#go')
    pg.wait_for_selector('#n1, [data-s]');pg.locator('[data-s]').first.click() if pg.locator('[data-s]').count() else None;pg.wait_for_selector('#n1')
def step1(pg,name,cap,ruler):
    pg.fill('#n1',name);pg.fill('#n2',cap);pg.fill('#n3',ruler);pg.click('#nx')
def err(pg):
    pg.wait_for_timeout(250);return pg.inner_text('#er') if pg.locator('#er').count() else ''
def finish(pg):
    pg.wait_for_selector('#st .sc');pg.click('#st [data-v=economic]');pg.wait_for_selector('#fb');pg.click('#nx')
    pg.wait_for_selector('#mp canvas');pg.wait_for_function("window.__exv2.S.fnd.sug&&window.__exv2.S.fnd.sug.length>0");pg.wait_for_timeout(600)
    pg.wait_for_function("!!window.__exv2.S.fnd.cell");pg.click('#go')
def main():
    setup();srv=shim.start();url='http://127.0.0.1:%d/v2/'%srv.server_port;errs=[]
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
        def newctx(w=390,h=844):
            c=b.new_context(viewport={'width':w,'height':h},locale='ar');c.add_init_script("localStorage.setItem('exv2.intro','1')");p=c.new_page();p.on('pageerror',lambda e:errs.append(str(e)));return c,p
        c1,p1=newctx();signup(p1,url,'a1@example.test')
        # --- حالات الإدخال (الخطوة 1) ---
        cases=[('ab','عاصمة','قائد','اسم الدولة'),('دولة.','عاصمة','قائد','اسم الدولة'),('دولة جيدة','ab','قائد','العاصمة'),('دولة جيدة','عا_صمة','قائد','العاصمة'),('دولة جيدة','عاصمة!','قائد','العاصمة'),
               ('دولة جيدة','عاصمة','x','القائد'),('دولة جيدة','عاصمة','قا(ئد)','القائد'),('<b>دولة</b>','عاصمة','قائد','اسم الدولة'),('   ','عاصمة','قائد','اسم الدولة')]
        for n,c,r,w in cases:
            p1.goto(url) if False else None
            step1(p1,n,c,r);e=err(p1);ck(w in e and p1.locator('#n1').count()==1,'رفض في الواجهة بعربية واضحة [%s|%s|%s] -> %s'%(n,c,r,e))
        # حدود: اسم 24، عاصمة 3 و20، قائد 2 ⇒ تُقبل
        for n,c,r in [('ثلا','ثلا','قا'),('د'*24,'ع'*20,'ق'*24)]:
            p1.fill('#n1',n);p1.fill('#n2',c);p1.fill('#n3',r);p1.click('#nx');ok=p1.locator('#st .sc').count()>0 or p1.locator('#fb').count()>0
            ck(ok,'قبول الحدود [%d|%d|%d]'%(len(n),len(c),len(r)))
            if not ok:break
            p1.evaluate("window.__exv2&&0");p1.go_back() if False else None
            if (n,c,r)!=('د'*24,'ع'*20,'ق'*24):
                # العودة لخطوة 1 بإعادة تحميل الحالة (زر رجوع داخلي إن وُجد)
                bk=p1.locator('#bk');(bk.click() if bk.count() else p1.reload());p1.wait_for_selector('#n1, [data-s]')
                if p1.locator('[data-s]').count():p1.locator('[data-s]').first.click()
                p1.wait_for_selector('#n1')
        # عاصمة فارغة ⇒ الافتراضي
        p1.goto(url);p1.wait_for_selector('#n1, [data-s]')
        if p1.locator('[data-s]').count():p1.locator('[data-s]').first.click()
        p1.wait_for_selector('#n1');t0=time.time();step1(p1,'دولة الصقر','','الملك');ck(p1.locator('#st .sc').count()>0,'عاصمة فارغة تُقبل بالافتراضي')
        finish(p1);p1.wait_for_selector('#ent');p1.click('#ent');p1.wait_for_selector('#cv');p1.wait_for_selector('#adv:not([hidden])');t1=time.time()-t0
        ck(t1<60,'FTUE: من إدخال الهوية حتى المدينة والمرشد %.1f ث (سيناريو آلي)'%t1)
        s=p1.evaluate("window.__exv2.S.snap");ck(s['empire']['name']=='دولة الصقر' and s['empire']['capital']=='العاصمة','الخادم حفظ الاسم والعاصمة الافتراضية (%s)'%s['empire'].get('capital'))
        ck(float(s['resources']['gold']['amount'])>=100000,'موارد البداية موجودة');ck(s['protection']['state']=='active','حماية المبتدئ فعّالة')
        # أول مبنى + أول قرار + أول مهمة ضمن FTUE
        p1.click('#bn');p1.wait_for_selector('.ov');p1.screenshot(path=SHOTS+'/v5-ftue-build.png');p1.keyboard.press('Escape')
        # حفظ التقدم: تحديث الصفحة ثم خروج/دخول
        p1.reload();p1.wait_for_selector('#cv',timeout=15000);ck(p1.evaluate("window.__exv2.S.snap.empire.name")=='دولة الصقر','التقدم محفوظ بعد تحديث الصفحة')
        p1.evaluate("API.logout();location.reload()");p1.wait_for_selector('#em');p1.fill('#em','a1@example.test');p1.fill('#pw','Pass123456');p1.click('#go');p1.wait_for_selector('#cv',timeout=15000)
        ck(p1.evaluate("window.__exv2.S.snap.empire.name")=='دولة الصقر','التقدم محفوظ بعد خروج/دخول')
        # --- الحساب الثاني المستقل ---
        c2,p2=newctx(1280,800);signup(p2,url,'b2@example.test')
        step1(p2,'دولة الصقر','مدينة','حاكم');finish(p2);p2.wait_for_timeout(1500)
        e2=sh("psql -X -qtA -d v2ui -c \"select count(*) from empires\"").stdout.strip()
        ck(e2=='1' and p2.locator('#ent').count()==0,'اسم دولة مكرر يُرفض من الخادم (%s دولة)'%e2);ck(len(err(p2))>0 or p2.locator('#er').count()>0,'رسالة عربية لتكرار الاسم: %s'%err(p2))
        p2.reload();p2.wait_for_selector('#n1, [data-s]')
        if p2.locator('[data-s]').count():p2.locator('[data-s]').first.click()
        p2.wait_for_selector('#n1');step1(p2,'دولة النسر','مدينة','حاكم');finish(p2);p2.wait_for_selector('#ent');p2.click('#ent');p2.wait_for_selector('#cv')
        ck(sh("psql -X -qtA -d v2ui -c \"select count(distinct user_id)||'/'||count(distinct cell_id) from empires\"").stdout.strip()=='2/2','حسابان مستقلان بدولتين وخليتين مختلفتين')
        n2=p2.evaluate("window.__exv2.S.snap.empire.name");ck(n2=='دولة النسر','الحساب 2 يرى دولته فقط (%s)'%n2)
        g1=float(p1.evaluate("window.__exv2.S.snap.resources.gold.amount"))
        sh("psql -X -q -d v2ui -c \"update empire_resources set amount=1 where empire_id=(select id from empires where name='دولة النسر') and res_code='gold'\"")
        p1.reload();p1.wait_for_selector('#cv');ck(abs(float(p1.evaluate("window.__exv2.S.snap.resources.gold.amount"))-g1)<g1*0.2,'تعديل موارد دولة 2 لا يؤثر على دولة 1')
        p2.screenshot(path=SHOTS+'/v5-account2-desktop.png');p1.screenshot(path=SHOTS+'/v5-account1-mobile.png')
        ck(not errs,'لا أخطاء صفحة: %s'%errs[:2]);b.close()
    print('v2-ui-batch2: pass=%d fail=%d'%(P,F));sys.exit(1 if F else 0)
if __name__=='__main__':main()
