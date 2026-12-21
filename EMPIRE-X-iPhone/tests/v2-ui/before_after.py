#!/usr/bin/env python3
"""لقطات قبل/بعد: يخدم الشيم نسخة public من SHIM_PUB (قديمة عبر git worktree) أو الحالية. TAG=before|after OUT=مجلد.
الشاشات: الاستقبال، اختيار الأرض/العاصمة، المدينة، طاولة الحرب، الخريطة. المقاسان 390 و1440."""
import sys,os
sys.path.insert(0,os.path.dirname(__file__))
import run
from run import setup,shim,sync_playwright,sh
TAG=os.environ.get('TAG','after');OUT=os.environ.get('OUT','/tmp/ba');os.makedirs(OUT,exist_ok=True)
INIT="try{localStorage.setItem('exv2.advintro.v1','1')}catch(e){}"
def main():
    setup();srv=shim.start();url='http://127.0.0.1:%d/v2/'%srv.server_port
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
        for (w,h) in [(390,844),(1440,900)]:
            ctx=b.new_context(viewport={'width':w,'height':h},locale='ar');ctx.add_init_script(INIT);pg=ctx.new_page()
            def S(n):pg.wait_for_timeout(700);pg.screenshot(path='%s/%s_%s_%d.png'%(OUT,TAG,n,w))
            pg.goto(url);pg.wait_for_selector('#sk');pg.wait_for_timeout(1500);S('01_welcome')
            pg.click('#sk');pg.wait_for_selector('#em');pg.click('[data-m=signup]');pg.fill('#em','ba%d@example.test'%w);pg.fill('#pw','Pass123456');pg.click('#go');pg.wait_for_selector('#n1, [data-s]')
            if pg.locator('[data-s]').count():pg.locator('[data-s]').first.click()
            pg.fill('#n1','دولة الاختبار %d'%w);pg.fill('#n2','الصقر');pg.fill('#n3','الملك');pg.click('#nx');pg.wait_for_selector('#st .sc');pg.click('#st [data-v=military]');pg.wait_for_selector('#fb');pg.click('#nx')
            pg.wait_for_selector('#mp canvas');pg.wait_for_function("window.__exv2.S.fnd.sug&&window.__exv2.S.fnd.sug.length>1");pg.wait_for_timeout(1500);S('02_capital_pick')
            pg.wait_for_timeout(300);pg.evaluate("document.getElementById('go').click()");pg.wait_for_selector('#ent');pg.wait_for_timeout(2500);pg.click('#ent');pg.wait_for_selector('#nav');pg.wait_for_timeout(2500);S('03_city_first')
            for t,n in [('def','04_war_table'),('world','05_world_map'),('state','06_state')]:
                pg.evaluate("(t)=>{var b=document.querySelector('#nav [data-t='+t+']');b&&b.click()}",t);pg.wait_for_timeout(1800);S(n)
            if os.environ.get('PANELS','1')=='1':
                sh("psql -X -q -d v2ui -c \"update empire_resources set amount=500000\"")
                for fn,n in [('openEcon','07_economy'),('openAlly','08_alliance'),('openShop','09_shop'),('openSeason','10_season')]:
                    pg.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})");pg.evaluate("(function(){var f=window.__exv2['%s'];if(f)return f();document.querySelector('#nav [data-t=more]').click();setTimeout(function(){document.getElementById('msn').click()},400)})()"%fn);pg.wait_for_selector('.ov .frame, .ov .pk, .ov .row',timeout=8000);S(n)
            ctx.close()
        b.close()
if __name__=='__main__':main()
