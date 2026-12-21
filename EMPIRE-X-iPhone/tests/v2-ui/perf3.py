#!/usr/bin/env python3
"""قياس أداء (Batch13 final): MODE=soak (SOAK_S ثانية، افتراضي 1800) | tiers (مستويات الجودة، rAF مقابل معدل الرسم الفعلي، مع/بدون خنق CPU).
محلي فقط. معدل الرسم الفعلي = عدّاد draws في City.stats() (يُحقن في النسخة القديمة بنفس السطر دون تغيير سلوك) مقابل معدل rAF للمتصفح. المخرج JSON إلى PERF_OUT."""
import sys,os,time,json
sys.path.insert(0,os.path.dirname(__file__))
import run
from run import sh,setup,shim,sync_playwright
import perf2
from perf2 import FPS,pan,heap
MODE=os.environ.get('MODE','tiers');SOAK=int(os.environ.get('SOAK_S','1800'));OUT=os.environ.get('PERF_OUT','/tmp/perf3.json')
CNT="""(function(){window.__dr=0;var o=CanvasRenderingContext2D.prototype.setTransform;CanvasRenderingContext2D.prototype.setTransform=function(){if(this.canvas&&this.canvas.id==='cv')window.__dr++;return o.apply(this,arguments)}})();"""
def boot(pw,url,b):
    ctx=b.new_context(viewport={'width':390,'height':844},locale='ar');ctx.add_init_script(perf2.INIT);pg=ctx.new_page()
    pg.goto(url);pg.wait_for_selector('#sk');pg.click('#sk');pg.wait_for_selector('#em');pg.click('[data-m=signup]');pg.fill('#em','perf3@example.test');pg.fill('#pw','Pass123456');pg.click('#go');pg.wait_for_selector('#n1, [data-s]')
    if pg.locator('[data-s]').count():pg.locator('[data-s]').first.click()
    pg.wait_for_selector('#n1');pg.wait_for_timeout(700)
    pg.fill('#n1','دولة القياس');pg.fill('#n2','الصقر');pg.fill('#n3','الملك');pg.click('#nx');pg.wait_for_selector('#st .sc');pg.click('#st [data-v=military]');pg.wait_for_selector('#fb');pg.click('#nx')
    pg.wait_for_selector('#mp canvas');pg.wait_for_function("window.__exv2.S.fnd.sug&&window.__exv2.S.fnd.sug.length>1");pg.wait_for_timeout(800)
    ids=pg.evaluate("window.__exv2.S.fnd.sug.map(function(x){return x.cell_id})");xy=pg.evaluate("(id)=>window.__exv2.S.map.pt(id)",ids[0]);pg.mouse.click(xy[0],xy[1]);pg.wait_for_timeout(400);pg.click('#go');pg.wait_for_selector('#ent');pg.wait_for_timeout(2500);pg.click('#ent');pg.wait_for_selector('#cv');pg.wait_for_timeout(1500)
    sh("""psql -X -q -d v2ui -c "update empire_state set protection_state='ended', hq_level=10; update empire_resources set amount=900000" """)
    st=ctx.storage_state();ctx.close();return st
def main():
    setup();srv=shim.start();url='http://127.0.0.1:%d/v2/'%srv.server_port;R={}
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox']);st=boot(pw,url,b)
        def page(cpu=1,q=None):
            c=b.new_context(viewport={'width':390,'height':844},locale='ar',storage_state=st);c.add_init_script(perf2.INIT+CNT)
            if q:c.add_init_script("try{localStorage.setItem('exv2.q','%s')}catch(e){}"%q)
            p=c.new_page();cd=c.new_cdp_session(p);cd.send('Emulation.setCPUThrottlingRate',{'rate':cpu});p.goto(url);p.wait_for_selector('#cv',state='attached',timeout=120000);p.wait_for_function("window.__exv2&&window.__exv2.S.snap&&window.City&&City.cfg",timeout=120000);p.wait_for_timeout(1500);return c,p,cd
        if MODE=='tiers':
            R['tiers']={}
            for cpu in (1,4):
                for q in (None,'high','mid','low','min'):
                    c,p,cd=page(cpu,q);p.wait_for_timeout(500)
                    D="(window.City&&City.stats?City.stats().draws:0)"
                    d0=p.evaluate(D);raf=p.evaluate(FPS,4000);d=p.evaluate(D)-d0
                    if q is None:p.wait_for_timeout(8000);d0=p.evaluate(D);raf2=p.evaluate(FPS,4000);d2=p.evaluate(D)-d0
                    lv=p.evaluate("window.City&&City.stats?City.stats():null")
                    k='cpu%d_%s'%(cpu,q or 'auto');R['tiers'][k]={'raf_fps':raf['fps'],'draw_fps':round(d/4.0,1),'worst_ms':raf['worst_ms'],'stats':lv}
                    if q is None:R['tiers'][k+'_settled']={'raf_fps':raf2['fps'],'draw_fps':round(d2/4.0,1),'stats':p.evaluate("window.City&&City.stats?City.stats():null")}
                    c.close();print(k,R['tiers'][k],flush=True)
        else:
            c,p,cd=page();cd.send('HeapProfiler.enable');samples=[dict(t=0,**heap(cd))];t0=time.time();tabs=['city','state','def','world','more'];i=0;nxt=60
            while time.time()-t0<SOAK:
                t=tabs[i%5];i+=1
                try:
                    p.evaluate("(t)=>{document.querySelectorAll('.ov').forEach(function(x){x.remove()});var b=document.querySelector('#nav [data-t='+t+']');b&&b.click()}",t);p.wait_for_timeout(1500)
                    if t=='more':
                        for mid in ('mfn','mbs','mrk','ma','mind'):
                            p.evaluate("(m)=>{var b=document.getElementById(m);b&&b.click()}",mid);p.wait_for_timeout(800);p.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})")
                    if t in('city','world'):pan(p,'#cv' if t=='city' else '#wm canvas',20)
                except Exception as ex:print('soak step',str(ex)[:80],flush=True)
                if time.time()-t0>=nxt:samples.append(dict(t=round(time.time()-t0),**heap(cd)));nxt+=60;print(samples[-1],flush=True)
            samples.append(dict(t=round(time.time()-t0),**heap(cd)))
            h=[s['heap_mb'] for s in samples];n=[s['nodes'] for s in samples];R['soak']={'seconds':SOAK,'samples':samples,'heap_first':h[0],'heap_last':h[-1],'heap_max':max(h),'nodes_first':n[0],'nodes_last':n[-1],'longtask_total_ms':p.evaluate("window.__lt.reduce(function(a,b){return a+b},0)|0")}
        b.close()
    json.dump(R,open(OUT,'w'),ensure_ascii=False,indent=1);print('DONE',json.dumps(R,ensure_ascii=False)[:1500])
if __name__=='__main__':main()
