#!/usr/bin/env python3
"""انحدار: زر الإغلاق (#px) في لوحة مفتوحة فوق لوحة أخرى يجب أن يغلق اللوحة العليا (كان $('#px') يربط أول لوحة في الصفحة فيموت الزر)."""
import sys,os
sys.path.insert(0,os.path.dirname(__file__))
import run
from run import setup,shim,sync_playwright
INIT="try{localStorage.setItem('exv2.advintro.v1','1')}catch(e){}"
def main():
    setup();srv=shim.start();url='http://127.0.0.1:%d/v2/'%srv.server_port;res=[]
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
        ctx=b.new_context(viewport={'width':390,'height':844},locale='ar');ctx.add_init_script(INIT);pg=ctx.new_page()
        pg.goto(url);pg.wait_for_selector('#sk');pg.click('#sk');pg.wait_for_selector('#em')
        pg.click('[data-m=signup]');pg.fill('#em','nc1@example.test');pg.fill('#pw','Pass123456');pg.click('#go');pg.wait_for_selector('#n1, [data-s]')
        if pg.locator('[data-s]').count():pg.locator('[data-s]').first.click()
        pg.wait_for_selector('#n1');pg.fill('#n1','دولة الاختبار');pg.wait_for_selector('#fprev');pg.fill('#n2','الصقر');pg.fill('#n3','الملك');pg.click('#nx');pg.wait_for_selector('#st .sc')
        pg.click('#st [data-v=military]');pg.wait_for_selector('#fb');pg.click('#p1 button:nth-child(3)');pg.click('#pt [data-v=cross]');pg.wait_for_timeout(800);pg.click('#nx');pg.wait_for_selector('#mp canvas')
        pg.wait_for_function("window.__exv2.S.fnd.sug&&window.__exv2.S.fnd.sug.length");ids=pg.evaluate("window.__exv2.S.fnd.sug.map(function(x){return x.cell_id})")
        xy=pg.evaluate("(id)=>window.__exv2.S.map.pt(id)",ids[0]);pg.mouse.click(xy[0],xy[1]);pg.wait_for_timeout(600);pg.click('#go');pg.wait_for_selector('#ent',timeout=20000);pg.wait_for_timeout(2500);pg.click('#ent');pg.wait_for_selector('#nav');pg.wait_for_timeout(1200)
        n=lambda:pg.evaluate("document.querySelectorAll('.ov').length")
        pg.evaluate("window.__exv2.openNotes()");pg.wait_for_timeout(400);base=n()
        pg.evaluate("window.__exv2.openShop()");pg.wait_for_timeout(600);two=n()
        res.append(('opened-two',two==base+1))
        pg.locator('.ov').last.locator('#px').click();pg.wait_for_timeout(400)
        res.append(('top-closed',n()==base))
        pg.locator('.ov').last.locator('#px').click();pg.wait_for_timeout(400)
        res.append(('bottom-closed',n()==base-1))
        b.close()
    bad=[k for k,v in res if not v];print(res);print('nested_close: pass=%d fail=%d'%(len(res)-len(bad),len(bad)))
if __name__=='__main__':main()
