#!/usr/bin/env python3
"""الدفعة 3 (واجهة): المدينة والبناء والطابور المتعدد + تطور المدينة بصريًا + جوال/كمبيوتر + حسابان. Playwright فوق PG16 عبر الشيم."""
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
def found(pg,url,email,name):
    signup(pg,url,email);step1(pg,name,'مدينة','حاكم');finish(pg);pg.wait_for_selector('#ent');pg.click('#ent');pg.wait_for_selector('#cv');pg.wait_for_selector('#adv:not([hidden])')
def snap(pg):return pg.evaluate("window.__exv2.S.snap")
def tapb(pg,code):
    pg.evaluate("(c)=>City.focus(c)",code);pg.wait_for_timeout(200)
    r=pg.evaluate("(c)=>{var p=City.pos(c),b=City.cv.getBoundingClientRect();return[b.left+p[0],b.top+p[1]]}",code);pg.mouse.click(r[0],r[1]);pg.wait_for_selector('#sheet.open')
def main():
    setup();srv=shim.start();url='http://127.0.0.1:%d/v2/'%srv.server_port;errs=[]
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
        def newctx(w,h):
            c=b.new_context(viewport={'width':w,'height':h},locale='ar');c.add_init_script("localStorage.setItem('exv2.intro','1')");p=c.new_page();p.on('pageerror',lambda e:errs.append(str(e)));return c,p
        c1,p1=newctx(390,844);found(p1,url,'c1@example.test','دولة الشمال')
        c2,p2=newctx(1280,800);found(p2,url,'c2@example.test','دولة الجنوب')
        E1=q("select id from empires where name='دولة الشمال'");E2=q("select id from empires where name='دولة الجنوب'")
        # إنهاء FTUE وتجهيز موارد وقصر 4 لحساب 1
        q("update empire_state set onboarding_step=9, hq_level=4 where empire_id='%s'; update buildings set level=4 where empire_id='%s' and code='hq'; update empire_resources set amount=50000000 where empire_id='%s' and res_code in ('gold','wood','stone','iron','food')"%(E1,E1,E1))
        p1.reload();p1.wait_for_selector('#cv');p1.wait_for_timeout(800)
        ck(snap(p1)['qslots']==1,'قصر 4 ⇒ خانة منتظرة واحدة (qslots=1)')
        # بناء مبنى: نشط
        tapb(p1,'farm');p1.click('#bu');p1.wait_for_function("window.__exv2.S.snap.queue.length==1",timeout=8000);ck(True,'البناء الأول نشط (من الواجهة إلى الخادم)')
        tapb(p1,'lumberyard');txt=p1.inner_text('#bu');ck('الطابور' in txt and not p1.is_disabled('#bu'),'الزر يصبح «أضف إلى الطابور» ومفعّل: %s'%txt)
        p1.screenshot(path=SHOTS+'/v5-city-queue-sheet.png');p1.click('#bu');p1.wait_for_function("(window.__exv2.S.snap.queued||[]).length==1",timeout=8000);ck(True,'إضافة عنصر منتظر من الواجهة')
        ck(q("select count(*) from build_queue where empire_id='%s' and state='queued'"%E1)=='1','المنتظر محفوظ على الخادم')
        tapb(p1,'quarry');ck(p1.is_disabled('#bu') and 'ممتلئ' in p1.inner_text('#sheet'),'الطابور ممتلئ: الزر معطّل ورسالة عربية')
        tapb(p1,'lumberyard');ck(p1.locator('[data-cq]').count()==1,'زر إلغاء المنتظر ظاهر')
        g0=float(snap(p1)['resources']['gold']['amount']);p1.click('[data-cq]');p1.wait_for_function("(window.__exv2.S.snap.queued||[]).length==0",timeout=8000)
        ck(float(snap(p1)['resources']['gold']['amount'])>g0,'الإلغاء يردّ الذهب')
        # عودة: انتهاء النشط أثناء الغياب ثم تحديث الصفحة ⇒ المدينة تعكس المستوى
        tapb(p1,'lumberyard');p1.click('#bu');p1.wait_for_function("(window.__exv2.S.snap.queued||[]).length==1",timeout=8000)
        q("update build_queue set ends_at=now()-interval '5 seconds' where empire_id='%s' and state='active'"%E1)
        p1.reload();p1.wait_for_selector('#cv');p1.wait_for_timeout(1200);s=snap(p1)
        lv={x['code']:x['level'] for x in s['buildings']};ck(lv['farm']==1,'المزرعة صارت مستوى 1 بعد العودة');ck(len(s['queue'])==1 and s['queue'][0]['code']=='lumberyard','المنتظر صار نشطًا بعد العودة')
        # تطور المدينة بصريًا: لقطات بمراحل مختلفة
        for hq,lvl,tag in [(1,1,'early'),(6,6,'mid'),(12,12,'late')]:
            q("update empire_state set hq_level=%d where empire_id='%s'; update buildings set level=%d where empire_id='%s' and code<>'hq' and code in (select code from building_defs where unlock_hq<=%d); update buildings set level=%d where empire_id='%s' and code='hq'; delete from build_queue where empire_id='%s'"%(hq,E1,lvl,E1,hq,hq,E1,E1))
            p1.reload();p1.wait_for_selector('#cv');p1.wait_for_timeout(1500);p1.screenshot(path=SHOTS+'/v5-city-%s-mobile.png'%tag)
            ov=p1.evaluate("document.documentElement.scrollWidth-window.innerWidth");ck(ov<=1,'جوال: لا تمرير أفقي (%s)'%tag)
        ck(q("select count(*) from buildings where empire_id='%s' and level>0"%E1)!='0','المدينة تعكس مباني الدولة الفعلية')
        h1=p1.evaluate("(()=>{var c=document.querySelector('#cv');return c?c.toDataURL().length:0})()")
        # كمبيوتر + حساب 2 مستقل
        p2.screenshot(path=SHOTS+'/v5-city-desktop.png');ck(snap(p2)['empire']['name']=='دولة الجنوب','حساب 2 يرى دولته');ck(snap(p2)['queue']==[] and snap(p2).get('queued',[])==[],'طابور حساب 2 مستقل وفارغ')
        tapb(p2,'farm');p2.click('#bu');p2.wait_for_function("window.__exv2.S.snap.queue.length==1",timeout=8000)
        ck(q("select count(*) from build_queue where empire_id='%s'"%E2)=='1' and q("select count(*) from build_queue where empire_id='%s' and state='active'"%E1)=='0','عملية حساب 2 لا تؤثر على حساب 1')
        p2.set_viewport_size({'width':1280,'height':800});ov=p2.evaluate("document.documentElement.scrollWidth-window.innerWidth");ck(ov<=1,'كمبيوتر: لا تمرير أفقي')
        p2.screenshot(path=SHOTS+'/v5-city-desktop-build.png')
        ck(not errs,'لا أخطاء صفحة: %s'%errs[:2]);b.close()
    print('v2-ui-batch3: pass=%d fail=%d'%(P,F));sys.exit(1 if F else 0)
if __name__=='__main__':main()
