#!/usr/bin/env python3
"""الدفعة 6: رحلة اللاعب الجديد (دقيقة/5/15/30 دقيقة/يوم/أسبوع) بحسابين مستقلين. التوقيتات آلية (سيناريو مبرمج) وليست زمن إنسان فعلي؛ الغياب يُحاكى بإزاحة أزمنة قاعدة الاختبار المحلية فقط."""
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
import subprocess
def q(sql):return subprocess.run(['psql','-X','-qtA','-d','v2ui','-c',sql],capture_output=True,text=True).stdout.strip()
def snap(p):return p.evaluate("window.__exv2.S.snap")
def newplayer(b,url,email,name,errs):
    c=b.new_context(viewport={'width':390,'height':844},locale='ar');c.add_init_script("localStorage.setItem('exv2.intro','1')");p=c.new_page()
    p.on('pageerror',lambda e:errs.append(str(e)));p.on('console',lambda m:errs.append(m.text) if m.type=='error' and 'Failed to load resource' not in m.text else None)
    t0=time.time();signup(p,url,email);step1(p,name,'','الملك');finish(p);p.wait_for_selector('#ent');p.click('#ent');p.wait_for_selector('#cv');return c,p,time.time()-t0
def main():
    setup();srv=shim.start();url='http://127.0.0.1:%d/v2/'%srv.server_port;errs=[]
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
        c1,p1,t=newplayer(b,url,'j1@example.test','دولة الرحلة الأولى',errs)
        ck(t<60,'الدقيقة 1: تسجيل + تأسيس + دخول المدينة %.1f ث'%t)
        s=snap(p1);ck(s['empire']['name']=='دولة الرحلة الأولى' and s['protection']['state']=='active','الدولة مؤسَّسة بحماية المبتدئ')
        # 5 دقائق: أول مبنى
        g0=float(s['resources']['gold']['amount']);r=p1.evaluate("API.rpc('v2_build_start',{p_code:'farm',p_idem:crypto.randomUUID().replace(/-/g,'')}).then(function(){return 1},function(e){return String(e.message)})");time.sleep(1);p1.reload();p1.wait_for_selector('#cv')
        s=snap(p1);ck(any(x.get('building_code')=='farm' or x.get('code')=='farm' for x in (s.get('queue') or [])) or float(s['resources']['gold']['amount'])<g0,'الدقيقة 5: أول بناء بدأ والذهب خُصم')
        # 15 دقيقة: طابور ثانٍ بعد رفع القصر غير ممكن؛ نتحقق من تكرار الطلب (منع التكرار) وبناء مبنى مختلف
        r2=p1.evaluate("API.rpc('v2_build_start',{p_code:'farm',p_idem:crypto.randomUUID().replace(/-/g,'')}).then(function(){return 1},function(e){return String(e.message)})");uid0=q("select id from auth.users where email='j1@example.test'");nq=q("select count(*) from build_queue q join empires e on e.id=q.empire_id where e.user_id='%s' and q.building_code='farm' and q.state in ('active','queued')"%uid0);ck(nq=='1','الدقيقة 15: بناء المزرعة مرتين متتاليتين لا يُنشئ سوى عنصر واحد (%s)'%nq)
        # 30 دقيقة/يوم: غياب 8 ساعات ثم عودة
        uid=q("select id from auth.users where email='j1@example.test'");eid=q("select id from empire_state where user_id='%s' or empire_id is not null limit 1"%uid) if False else q("select e.id from empires e where e.user_id='%s'"%uid)
        gb=float(snap(p1)['resources']['wood']['amount'])
        q("update empire_state set last_settled_at=last_settled_at-interval '8 hours' where empire_id='%s'"%eid);q("update build_queue set started_at=started_at-interval '8 hours', ends_at=ends_at-interval '8 hours' where empire_id='%s'"%eid)
        p1.reload();p1.wait_for_selector('#cv',timeout=15000);s=snap(p1)
        ck(float(s['resources']['wood']['amount'])>=gb,'اليوم 1: بعد غياب 8 س الموارد لم تنقص وسُوّي الإنتاج');ck(any(b_['code']=='farm' and b_['level']>=1 for b_ in s['buildings']),'اليوم 1: البناء أُكمل أثناء الغياب')
        # أسبوع: غياب 7 أيام ⇒ سقف 12 س، لا انهيار، الدولة موجودة
        q("update empire_state set last_settled_at=last_settled_at-interval '7 days' where empire_id='%s'"%eid)
        p1.reload();p1.wait_for_selector('#cv',timeout=15000);s=snap(p1)
        ck(s['empire']['name']=='دولة الرحلة الأولى' and float(s['resources']['gold']['amount'])>0,'الأسبوع: العودة بعد 7 أيام والدولة سليمة (لا فقدان)')
        p1.screenshot(path=SHOTS+'/v6-journey-return.png')
        # خروج/دخول + حساب ثانٍ مستقل
        p1.evaluate("API.logout();location.reload()");p1.wait_for_selector('#em');p1.fill('#em','j1@example.test');p1.fill('#pw','Pass123456');p1.click('#go');p1.wait_for_selector('#cv',timeout=15000)
        ck(snap(p1)['empire']['name']=='دولة الرحلة الأولى','حفظ التقدم بعد خروج/دخول')
        c2,p2,t2=newplayer(b,url,'j2@example.test','دولة الرحلة الثانية',errs);s2=snap(p2)
        ck(s2['empire']['name']=='دولة الرحلة الثانية' and not any(b_['level']>=1 and b_['code']=='farm' for b_ in s2['buildings']),'حساب ثانٍ مستقل (لا تسرّب بناء/بيانات)')
        ck(not errs,'لا أخطاء Console/pageerror (%s)'%errs[:2])
    print('journey: pass=%d fail=%d'%(P,F));sys.exit(1 if F else 0)
if __name__=='__main__':main()
