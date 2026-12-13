#!/usr/bin/env python3
"""قياس أداء الواجهة محليًا: زمن الفتح/التنقل، الذاكرة، عدد الطلبات، شبكة بطيئة وجهاز ضعيف (CDP)، انقطاع/عودة. محلي فقط."""
import sys,os,time,json
sys.path.insert(0,os.path.dirname(__file__))
import run
from run import setup,shim,sync_playwright
def main():
    setup();srv=shim.start();url='http://127.0.0.1:%d/v2/'%srv.server_port;out={}
    prof={'fast':(1,None),'cpu4x':(4,None),'slow3g+cpu4x':(4,{'latency':400,'down':400*1024/8*8,'up':400*1024/8})}
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
        for name,(cpu,net) in prof.items():
            ctx=b.new_context(viewport={'width':390,'height':844},locale='ar');pg=ctx.new_page();cd=ctx.new_cdp_session(pg)
            cd.send('Emulation.setCPUThrottlingRate',{'rate':cpu})
            if net:cd.send('Network.enable');cd.send('Network.emulateNetworkConditions',{'offline':False,'latency':net['latency'],'downloadThroughput':net['down'],'uploadThroughput':net['up']})
            reqs=[];pg.on('request',lambda r:reqs.append(r.url))
            t=time.time();pg.goto(url);pg.wait_for_selector('#sk',timeout=60000);t_open=time.time()-t
            pg.click('#sk');pg.wait_for_selector('#em');t_auth=time.time()-t
            heap=cd.send('Runtime.getHeapUsage')['usedSize']/1e6
            tr=sum(1 for u in reqs if 'localhost' in u or '127.0.0.1' in u)
            out[name]={'open_s':round(t_open,2),'to_login_s':round(t_auth,2),'heap_mb':round(heap,1),'requests':tr}
            ctx.close()
        # انقطاع/عودة: تُغطّيه run.py (offline banner)؛ هنا نقيس حجم الأصول
        import glob
        sz=sum(os.path.getsize(f) for f in glob.glob('deploy/public/v2/*') if os.path.isfile(f));out['assets_kb']=round(sz/1024)
        b.close()
    print(json.dumps(out,ensure_ascii=False,indent=1))
main()
