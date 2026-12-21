#!/usr/bin/env python3
"""تكرار انقطاع/عودة الاتصال في كل مرحلة من رحلة اللاعب الجديد مع التقاط pageerror. يطبع عدد الدورات والأخطاء ومرحلة التوقف."""
import sys,os
sys.path.insert(0,os.path.dirname(__file__))
import run
from run import setup,shim,sync_playwright
INIT="try{localStorage.setItem('exv2.advintro.v1','1')}catch(e){}"
def main():
    setup();srv=shim.start();url='http://127.0.0.1:%d/v2/'%srv.server_port;errs=[];stage=['boot'];N=int(os.environ.get('CYC','6'));ck=[0]
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
        ctx=b.new_context(viewport={'width':390,'height':844},locale='ar');ctx.add_init_script(INIT);pg=ctx.new_page()
        pg.on('pageerror',lambda e:errs.append((stage[0],str(e),' '.join(str(getattr(e,'stack','') or '').split())[:300])))
        def cyc(n=N):
            for i in range(n):
                ctx.set_offline(True);pg.wait_for_timeout(700+150*i)
                ctx.set_offline(False);pg.evaluate("window.__exv2&&window.__exv2.sync&&window.__exv2.sync()");pg.wait_for_timeout(700);ck[0]+=1
        def journey():
            pg.goto(url);pg.wait_for_selector('#sk');stage[0]='welcome';cyc()
            pg.click('#sk');pg.wait_for_selector('#em');stage[0]='auth';cyc(3)
            pg.click('[data-m=signup]');pg.fill('#em','o1@example.test');pg.fill('#pw','Pass123456');pg.click('#go');pg.wait_for_selector('#n1, [data-s]')
            if pg.locator('[data-s]').count():pg.locator('[data-s]').first.click()
            pg.wait_for_selector('#n1');stage[0]='found1';cyc(3)
            pg.fill('#n1','دولة الاختبار');pg.fill('#n2','الصقر');pg.fill('#n3','الملك');pg.click('#nx');pg.wait_for_selector('#st .sc');stage[0]='found2';cyc(3)
            pg.click('#st [data-v=military]');pg.wait_for_selector('#fb');pg.click('#nx');pg.wait_for_selector('#mp canvas');pg.wait_for_function("window.__exv2.S.fnd.sug&&window.__exv2.S.fnd.sug.length>1");pg.wait_for_timeout(800);stage[0]='found3-map';cyc(4)
            ids=pg.evaluate("window.__exv2.S.fnd.sug.map(function(x){return x.cell_id})");xy=pg.evaluate("(id)=>window.__exv2.S.map.pt(id)",ids[0]);pg.mouse.click(xy[0],xy[1]);pg.wait_for_timeout(400);pg.click('#go');pg.wait_for_selector('#ent');stage[0]='fly';cyc(2);pg.wait_for_timeout(2500)
            pg.click('#ent');pg.wait_for_selector('#nav');pg.wait_for_timeout(1500)
            for t in ['city','state','def','world','more','city']:
                stage[0]='tab-'+t;pg.evaluate("(t)=>{var b=document.querySelector('#nav [data-t='+t+']');b&&b.click()}",t);pg.wait_for_timeout(500);cyc(3)
            # فحص حتمي لخطأ reading 'flag': لقطة بلا empire يجب ألا تنهار أي شاشة (قبل الإصلاح تنهار paintTop/vState/vWorld/openProfile)
            stage[0]='nullprobe'
            pg.evaluate("(()=>{var S=window.__exv2.S,e=S.snap.empire;S.snap.empire=null;['state','world','city','def'].forEach(function(t){var b=document.querySelector('#nav [data-t='+t+']');b&&b.click()});try{window.__exv2.openProfile()}catch(x){window.__probeerr=String(x)}setTimeout(function(){S.snap.empire=e},300)})()");pg.wait_for_timeout(900)
            print('probe_err',pg.evaluate("window.__probeerr||null"))
        try:journey()
        except Exception as ex:
            print('STOPPED at',stage[0],str(ex)[:100]);print(pg.evaluate('document.body.innerText.slice(0,300)'));print(pg.evaluate('JSON.stringify(window.__exv2.S.snap&&Object.keys(window.__exv2.S.snap))'), pg.evaluate('window.__exv2.API.rpc("v2_snapshot").then(function(x){return JSON.stringify(Object.keys(x||{}))}).catch(function(e){return "ERR "+e.message})'))
        b.close()
    print('cycles',ck[0],'pageerrors',len(errs))
    for e in errs:print(' ',e)
if __name__=='__main__':main()
