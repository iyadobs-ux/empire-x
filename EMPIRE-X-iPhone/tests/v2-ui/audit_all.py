#!/usr/bin/env python3
"""مراجعة منظور اللاعب: يفتح كل شاشة في «المزيد»، يضغط كل زر مرئي، ويرصد: شاشة فارغة، undefined/NaN/null، خطأ RPC(4xx/5xx غير متوقع)، تمرير أفقي، أخطاء Console. قاعدة محلية PG16 (ليست Staging)."""
import sys,os,json,re,time
sys.path.insert(0,os.path.dirname(__file__))
import run
from run import sh,ck,SHOTS,shim,setup,snap,sync_playwright
BAD=re.compile(r'undefined|NaN|\[object|null\b|Infinity')
def main():
    setup();srv=shim.start();url='http://127.0.0.1:%d/v2/'%srv.server_port
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox']);ctx=b.new_context(viewport={'width':390,'height':844},locale='ar');pg=ctx.new_page()
        errs=[];rpcs=[]
        pg.on('pageerror',lambda e:errs.append(('PE',str(e)[:150])));pg.on('console',lambda m:errs.append(('CON',m.text[:150])) if m.type=='error' and 'Failed to load resource' not in m.text else None)
        pg.on('response',lambda r:rpcs.append((r.status,r.url.split('/rpc/')[-1][:40])) if '/rest/v1/' in r.url and r.status>=400 else None)
        pg.goto(url);pg.wait_for_selector('#sk');pg.click('#sk');pg.wait_for_selector('#em');pg.click('[data-m=signup]');pg.fill('#em','aud@example.test');pg.fill('#pw','Pass123456');pg.click('#go');pg.wait_for_selector('#n1, [data-s]');pg.locator('[data-s]').first.click() if pg.locator('[data-s]').count() else None;pg.wait_for_selector('#n1');pg.wait_for_timeout(700)
        pg.fill('#n1','دولة المراجعة');pg.fill('#n2','النسر');pg.fill('#n3','القائد');pg.click('#nx');pg.wait_for_selector('#st .sc');pg.click('#st [data-v=economic]');pg.wait_for_selector('#fb');pg.click('#nx')
        pg.wait_for_selector('#mp canvas');pg.wait_for_function("window.__exv2.S.fnd.sug&&window.__exv2.S.fnd.sug.length>1");pg.wait_for_timeout(800)
        ids=pg.evaluate("window.__exv2.S.fnd.sug.map(function(x){return x.cell_id})");xy=pg.evaluate("(id)=>window.__exv2.S.map.pt(id)",ids[0]);pg.mouse.click(xy[0],xy[1]);pg.wait_for_timeout(400);pg.click('#go');pg.wait_for_selector('#ent');pg.wait_for_timeout(2500);pg.click('#ent');pg.wait_for_selector('#cv');pg.wait_for_timeout(1500)
        # فتح اللاعب لكل الأنظمة (محاكاة تقدم): نُنهي التهيئة خادميًا في القاعدة المحلية
        sh('psql -X -q -d v2ui -c "update v2_ftue set completed=true where true" ')
        pg.reload();pg.wait_for_selector('#cv');pg.wait_for_timeout(1500)
        pg.click('#nav [data-t=more]');pg.wait_for_selector('.more-panel')
        ids=pg.evaluate("[].slice.call(document.querySelectorAll('.more-panel button[id]')).map(function(x){return x.id})")
        ids=[x for x in ids if x!='lo']+[x for x in ids if x=='lo']  # الخروج آخرًا: ضغطه يُنهي الجلسة فتفشل الشاشات التي بعده (سبب فشل سابق، لا خلل منتج)
        print('screens',len(ids),ids)
        rep=[]
        for sid in ids:
            if sid in('sn',):continue
            errs.clear();rpcs.clear()
            pg.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})")
            try:
                if pg.locator('.more-panel').count()==0:pg.click('#nav [data-t=more]');pg.wait_for_selector('.more-panel')
                pg.click('#'+sid);pg.wait_for_timeout(700)
            except Exception as e:rep.append((sid,'OPEN_FAIL',str(e)[:80]));continue
            txt=pg.evaluate("(document.querySelector('.ov')||document.querySelector('#main')||document.body).innerText")
            nb=pg.evaluate("document.querySelectorAll('.ov button, .ov .btn').length")
            ov=pg.evaluate("Math.max(document.documentElement.scrollWidth-innerWidth,0)")
            issues=[]
            if len(txt.strip())<25:issues.append('EMPTY')
            m=BAD.findall(txt)
            if m:issues.append('BADTXT:'+','.join(sorted(set(m))))
            if ov>1:issues.append('OVERFLOW%d'%ov)
            # ضغط كل زر مرئي (باستثناء الإغلاق)
            clicked=0;rpc_err=[]
            for i in range(min(nb,25)):
                try:
                    bt=pg.locator('.ov button, .ov .btn').nth(i)
                    if not bt.is_visible():continue
                    lab=(bt.inner_text() or '').strip()[:18]
                    if lab in('×','✕','إغلاق','x') or bt.get_attribute('class') and 'ax' in bt.get_attribute('class'):continue
                    before=len(rpcs);bt.click(timeout=1500);pg.wait_for_timeout(250);clicked+=1
                    if len(rpcs)>before:rpc_err+= [ '%s:%s@%s'%(s,n,lab) for s,n in rpcs[before:]]
                    if pg.locator('.ov').count()==0:
                        pg.click('#nav [data-t=more]');pg.wait_for_selector('.more-panel');pg.click('#'+sid);pg.wait_for_timeout(500)
                except Exception as e:pass
            rep.append((sid,len(txt),nb,clicked,issues,rpc_err[:6],[e for e in errs][:3]))
        for r in rep:print(r)
        b.close()
main()
