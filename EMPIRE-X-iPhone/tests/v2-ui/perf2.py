#!/usr/bin/env python3
"""قياس الأداء (Batch13) عبر Playwright + CDP على 390x844 و1440x900: تحميل، FPS للمدينة والخريطة (خامل/سحب)، خنق CPU 4x،
شبكة 3G، ذاكرة بعد soak (SOAK_S ثانية، الافتراضي 300)، انقطاع/عودة. محلي فقط، Chrome headless بلا GPU. المخرج JSON إلى PERF_OUT."""
import sys,os,time,json
sys.path.insert(0,os.path.dirname(__file__))
import run
from run import sh,setup,shim,snap,sync_playwright
SOAK=int(os.environ.get('SOAK_S','300'));OUT=os.environ.get('PERF_OUT','/tmp/perf.json')
INIT="try{localStorage.setItem('exv2.advintro.v1','1')}catch(e){};window.__lt=[];try{new PerformanceObserver(function(l){l.getEntries().forEach(function(e){window.__lt.push(e.duration)})}).observe({type:'longtask',buffered:true})}catch(e){}"
FPS="""(ms)=>new Promise(function(res){var n=0,t0=performance.now(),worst=0,last=t0;function f(t){n++;worst=Math.max(worst,t-last);last=t;if(t-t0<ms)requestAnimationFrame(f);else res({fps:Math.round(n/((t-t0)/1000)*10)/10,worst_ms:Math.round(worst)})}requestAnimationFrame(f)})"""
def pan(pg,sel,steps=40):
    bb=pg.locator(sel).first.bounding_box();cx=bb['x']+bb['width']/2;cy=bb['y']+bb['height']/2
    pg.mouse.move(cx,cy);pg.mouse.down()
    for i in range(steps):pg.mouse.move(cx+(i%20)*6-60,cy+((i*3)%20)*4-40);pg.wait_for_timeout(30)
    pg.mouse.up()
def heap(cd):
    try:cd.send('HeapProfiler.collectGarbage')
    except Exception:pass
    h=cd.send('Runtime.getHeapUsage')['usedSize']/1e6;d=cd.send('Memory.getDOMCounters')
    return {'heap_mb':round(h,1),'nodes':d['nodes'],'listeners':d['jsEventListeners']}
def main():
    setup();srv=shim.start();url='http://127.0.0.1:%d/v2/'%srv.server_port;R={}
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
        ctx=b.new_context(viewport={'width':390,'height':844},locale='ar');ctx.add_init_script(INIT);pg=ctx.new_page()
        pg.goto(url);pg.wait_for_selector('#sk');pg.click('#sk');pg.wait_for_selector('#em');pg.click('[data-m=signup]');pg.fill('#em','perf@example.test');pg.fill('#pw','Pass123456');pg.click('#go');pg.wait_for_selector('#n1, [data-s]');pg.locator('[data-s]').first.click() if pg.locator('[data-s]').count() else None;pg.wait_for_selector('#n1');pg.wait_for_timeout(700)
        pg.fill('#n1','دولة القياس');pg.fill('#n2','الصقر');pg.fill('#n3','الملك');pg.click('#nx');pg.wait_for_selector('#st .sc');pg.click('#st [data-v=military]');pg.wait_for_selector('#fb');pg.click('#nx')
        pg.wait_for_selector('#mp canvas');pg.wait_for_function("window.__exv2.S.fnd.sug&&window.__exv2.S.fnd.sug.length>1");pg.wait_for_timeout(800)
        ids=pg.evaluate("window.__exv2.S.fnd.sug.map(function(x){return x.cell_id})");xy=pg.evaluate("(id)=>window.__exv2.S.map.pt(id)",ids[0]);pg.mouse.click(xy[0],xy[1]);pg.wait_for_timeout(400);pg.click('#go');pg.wait_for_selector('#ent');pg.wait_for_timeout(2500);pg.click('#ent');pg.wait_for_selector('#cv');pg.wait_for_timeout(1500)
        sh("""psql -X -q -d v2ui -c "update empire_state set protection_state='ended', hq_level=10; update empire_resources set amount=900000" """)
        state=ctx.storage_state();ctx.close()
        def load(vp,cpu=1,net=None,tag=''):
            c=b.new_context(viewport=vp,locale='ar',storage_state=state);c.add_init_script(INIT);p=c.new_page();cd=c.new_cdp_session(p)
            cd.send('Network.enable');cd.send('Emulation.setCPUThrottlingRate',{'rate':cpu})
            if net:cd.send('Network.emulateNetworkConditions',net)
            reqs=[];sizes={'b':0};p.on('requestfinished',lambda r:reqs.append(r.url))
            cd.on('Network.loadingFinished',lambda e:sizes.__setitem__('b',sizes['b']+e.get('encodedDataLength',0)))
            t=time.time();p.goto(url,wait_until='commit');p.wait_for_selector('#cv',timeout=120000,state='attached');t_cv=time.time()-t
            p.wait_for_function("window.__exv2&&window.__exv2.S.snap&&window.City&&City.cfg",timeout=120000);t_snap=time.time()-t
            p.wait_for_timeout(1500)
            nav=p.evaluate("(()=>{var n=performance.getEntriesByType('navigation')[0],pp=performance.getEntriesByType('paint');var o={dcl:Math.round(n.domContentLoadedEventEnd),load:Math.round(n.loadEventEnd)};pp.forEach(function(x){o[x.name]=Math.round(x.startTime)});return o})()")
            lt=p.evaluate("window.__lt.reduce(function(a,b){return a+b},0)|0")
            return c,p,cd,{'canvas_s':round(t_cv,2),'city_ready_s':round(t_snap,2),'dcl_ms':nav['dcl'],'load_ms':nav['load'],'fcp_ms':nav.get('first-contentful-paint'),'longtask_ms':lt,'transfer_kb':round(sizes['b']/1024),'requests':len(reqs)}
        for name,vp in (('mobile_390x844',{'width':390,'height':844}),('desktop_1440x900',{'width':1440,'height':900})):
            r={}
            c,p,cd,m=load(vp);r['load']=m
            r['fps_city_idle']=p.evaluate(FPS,3000)
            pan(p,'#cv');r['fps_city_pan']=None
            import threading
            def bg():pan(p,'#cv',60)
            th=threading.Thread(target=bg);r['fps_city_pan']=p.evaluate("(ms)=>window.__fp=1")  # placeholder
            # قياس FPS أثناء السحب: نبدأ rAF counter ثم نسحب
            p.evaluate("window.__fpsP=new Promise(function(res){var n=0,t0=performance.now(),last=t0,w=0;function f(t){n++;w=Math.max(w,t-last);last=t;if(t-t0<2500)requestAnimationFrame(f);else res({fps:Math.round(n/((t-t0)/1000)*10)/10,worst_ms:Math.round(w)})}requestAnimationFrame(f)})")
            pan(p,'#cv',60);r['fps_city_pan']=p.evaluate("window.__fpsP")
            p.evaluate("document.querySelector('#nav [data-t=world]').click()");p.wait_for_selector('#wm canvas');p.wait_for_timeout(2000)
            r['fps_world_idle']=p.evaluate(FPS,3000)
            p.evaluate("window.__fpsP=new Promise(function(res){var n=0,t0=performance.now(),last=t0,w=0;function f(t){n++;w=Math.max(w,t-last);last=t;if(t-t0<2500)requestAnimationFrame(f);else res({fps:Math.round(n/((t-t0)/1000)*10)/10,worst_ms:Math.round(w)})}requestAnimationFrame(f)})")
            pan(p,'#wm canvas',60);r['fps_world_pan']=p.evaluate("window.__fpsP")
            # FPS في تبويب خفي/غير المدينة: هل تتوقف الحلقات؟
            p.evaluate("document.querySelector('#nav [data-t=state]').click()");p.wait_for_timeout(1500)
            r['fps_raf_other_tab']=p.evaluate(FPS,2000)
            r['city_loop_alive_when_hidden']=p.evaluate("window.City&&City.running?City.running():null")
            c.close();R[name]=r
        # خنق CPU 4x
        r={}
        c,p,cd,m=load({'width':390,'height':844},cpu=4);r['load']=m;r['fps_city_idle']=p.evaluate(FPS,3000)
        p.evaluate("window.__fpsP=new Promise(function(res){var n=0,t0=performance.now(),last=t0,w=0;function f(t){n++;w=Math.max(w,t-last);last=t;if(t-t0<2500)requestAnimationFrame(f);else res({fps:Math.round(n/((t-t0)/1000)*10)/10,worst_ms:Math.round(w)})}requestAnimationFrame(f)})");pan(p,'#cv',60);r['fps_city_pan']=p.evaluate("window.__fpsP")
        p.evaluate("document.querySelector('#nav [data-t=world]').click()");p.wait_for_selector('#wm canvas');p.wait_for_timeout(2000);r['fps_world_idle']=p.evaluate(FPS,3000);c.close();R['mobile_cpu4x']=r
        # شبكات بطيئة
        for nm,net in (('slow3g',{'offline':False,'latency':400,'downloadThroughput':int(400*1024/8),'uploadThroughput':int(400*1024/8)}),('fast3g',{'offline':False,'latency':150,'downloadThroughput':int(1.6*1024*1024/8),'uploadThroughput':int(750*1024/8)})):
            c,p,cd,m=load({'width':390,'height':844},cpu=4,net=net);R['net_'+nm+'_cpu4x']={'load':m};c.close()
        # soak
        c,p,cd,m=load({'width':390,'height':844});cd.send('HeapProfiler.enable');cd.send('Memory.getDOMCounters')
        samples=[dict(t=0,**heap(cd))];t0=time.time();tabs=['city','state','def','world','more'];i=0;nxt=30
        while time.time()-t0<SOAK:
            t=tabs[i%5];i+=1
            try:
                p.evaluate("(t)=>{document.querySelectorAll('.ov').forEach(function(x){x.remove()});var b=document.querySelector('#nav [data-t='+t+']');b&&b.click()}",t);p.wait_for_timeout(1500)
                if t=='more':
                    for mid in ('mfn','mbs','mrk'):
                        p.evaluate("(m)=>{var b=document.getElementById(m);b&&b.click()}",mid);p.wait_for_timeout(800);p.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})")
                if t in('city','world'):pan(p,'#cv' if t=='city' else '#wm canvas',20)
            except Exception as ex:print('soak step',str(ex)[:80])
            if time.time()-t0>=nxt:samples.append(dict(t=round(time.time()-t0),**heap(cd)));nxt+=30
        samples.append(dict(t=round(time.time()-t0),**heap(cd)));R['soak']={'seconds':SOAK,'samples':samples,'longtask_total_ms':p.evaluate("window.__lt.reduce(function(a,b){return a+b},0)|0")}
        # انقطاع/عودة
        c.set_offline(True);p.evaluate("window.__exv2.sync()");t1=time.time();p.wait_for_function("!document.querySelector('#off').hidden",timeout=20000);off_s=time.time()-t1
        c.set_offline(False);t1=time.time();p.evaluate("window.__exv2.sync()");p.wait_for_function("document.querySelector('#off').hidden",timeout=20000);on_s=time.time()-t1;R['offline']={'banner_s':round(off_s,2),'recover_s':round(on_s,2)}
        import glob
        files={f:os.path.getsize(f) for f in glob.glob(os.path.join(run.R,'deploy/public/v2/**/*'),recursive=True) if os.path.isfile(f)}
        R['assets']={'total_kb':round(sum(files.values())/1024),'top':sorted([(os.path.relpath(k,os.path.join(run.R,'deploy/public/v2')),round(v/1024)) for k,v in files.items()],key=lambda x:-x[1])[:8]}
        b.close()
    json.dump(R,open(OUT,'w'),ensure_ascii=False,indent=1);print(json.dumps(R,ensure_ascii=False)[:3000])
if __name__=='__main__':main()
