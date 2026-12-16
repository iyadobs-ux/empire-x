#!/usr/bin/env python3
"""الدفعة 8: لقطات الواجهات العشر (جوال 390x844) إلى مجلد: python3 shots_b8.py <out_dir>  — محلي فقط"""
import os,sys,time
sys.path.insert(0,os.path.dirname(__file__))
import shim
from run import setup,sh
from run3_found import signup,step1,finish
from playwright.sync_api import sync_playwright
OUT=sys.argv[1];os.makedirs(OUT,exist_ok=True)
def q(sql):return sh('psql -X -qtA -d v2ui -c "%s"'%sql.replace('"','\\"')).stdout.strip()
def clear(pg):pg.evaluate("document.querySelectorAll('.ov').forEach(o=>o.remove())")
def main():
    setup();srv=shim.start();url='http://127.0.0.1:%d/v2/'%srv.server_port
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
        c=b.new_context(viewport={'width':390,'height':844},locale='ar');c.add_init_script("localStorage.setItem('exv2.intro','1')");pg=c.new_page()
        pg.goto(url);pg.wait_for_selector('#em',timeout=20000);pg.wait_for_timeout(600);pg.screenshot(path=OUT+'/10_ftue_login.png')
        pg.click('[data-m=signup]');pg.fill('#em','shots@example.test');pg.fill('#pw','Pass123456');pg.click('#go')
        pg.wait_for_selector('#n1, [data-s]');pg.locator('[data-s]').first.click() if pg.locator('[data-s]').count() else None;pg.wait_for_selector('#n1');pg.wait_for_timeout(500);pg.screenshot(path=OUT+'/10_ftue_name.png')
        step1(pg,'دولة اللقطات','مدينة','حاكم');pg.wait_for_selector('#st .sc');pg.wait_for_timeout(500);pg.screenshot(path=OUT+'/10_ftue_style.png')
        pg.click('#st [data-v=economic]');pg.wait_for_selector('#fb');pg.wait_for_timeout(700);pg.screenshot(path=OUT+'/10_ftue_flag.png');pg.click('#nx')
        pg.wait_for_selector('#mp canvas');pg.wait_for_function("window.__exv2.S.fnd.sug&&window.__exv2.S.fnd.sug.length>0");pg.wait_for_timeout(900);pg.screenshot(path=OUT+'/10_ftue_land.png')
        pg.wait_for_function("!!window.__exv2.S.fnd.cell");pg.click('#go');pg.wait_for_selector('#ent');pg.wait_for_timeout(500);pg.screenshot(path=OUT+'/10_ftue_welcome.png');pg.click('#ent');pg.wait_for_selector('#cv');pg.wait_for_timeout(900)
        E=q("select id from empires where name='دولة اللقطات'");U=q("select user_id from empires where id='%s'"%E)
        q("update empire_state set onboarding_step=9, hq_level=12 where empire_id='%s'; update buildings set level=12 where empire_id='%s' and code='hq'"%(E,E))
        q("update v2_ftue set completed=true where true")
        pg.reload();pg.wait_for_selector('#cv');pg.wait_for_timeout(1500)
        pg.screenshot(path=OUT+'/01_city.png')
        def tab(t,name):
            pg.click('#nav [data-t=%s]'%t);pg.wait_for_timeout(1400);pg.screenshot(path=OUT+'/'+name+'.png')
        tab('world','02_world');tab('def','03_army');pg.evaluate("(document.querySelector('.milhero')||document.body).scrollIntoView({block:'start'})");pg.wait_for_timeout(500);pg.screenshot(path=OUT+'/03_army_units.png');tab('state','04_ministries_state')
        pg.click('#nav [data-t=more]');pg.wait_for_selector('.more-panel');pg.wait_for_timeout(500);pg.screenshot(path=OUT+'/06_more_top.png')
        pg.evaluate("document.querySelector('.more-panel').scrollTop=99999");pg.wait_for_timeout(300);pg.screenshot(path=OUT+'/06_more_bottom.png')
        def scr(i,name):
            clear(pg)
            if pg.locator('.more-panel').count()==0:pg.click('#nav [data-t=more]');pg.wait_for_selector('.more-panel')
            pg.click('#'+i);pg.wait_for_timeout(1000);pg.screenshot(path=OUT+'/'+name+'.png')
        for i,n in [('mg','04_ministry_governance'),('mfn','04_ministry_finance'),('mind','04_ministry_industry'),('mdp','04_ministry_defense'),('ms','05_advisor'),('bsh','07_shop'),('bn','08_notifications'),('be','09_indicators_explain'),('bx','09_exchange'),('bp','09_protection')]:
            try:scr(i,n)
            except Exception as e:print('SKIP',i,str(e)[:80])
        b.close()
main()
