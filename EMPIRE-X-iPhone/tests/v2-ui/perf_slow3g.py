#!/usr/bin/env python3
"""قياس Slow3G+CPU×4 للمدينة (نفس تعريف perf2: city_ready = #cv موجود + __exv2.S.snap + City.cfg). N تكرارات، تُعاد الوسيط. محلي فقط."""
import sys,os,time,json,statistics
sys.path.insert(0,os.path.dirname(__file__))
import run, perf2, perf3
from run import sh,setup,shim,sync_playwright
N=int(os.environ.get('N','3'));NET=os.environ.get('NET','slow3g')
NETS={'slow3g':{'offline':False,'latency':400,'downloadThroughput':int(400*1024/8),'uploadThroughput':int(400*1024/8)},'fast3g':{'offline':False,'latency':150,'downloadThroughput':int(1.6*1024*1024/8),'uploadThroughput':int(750*1024/8)}}
def main():
    setup();srv=shim.start();url='http://127.0.0.1:%d/v2/'%srv.server_port;res=[]
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox']);st=perf3.boot(pw,url,b)
        for i in range(N):
            c=b.new_context(viewport={'width':390,'height':844},locale='ar',storage_state=st);c.add_init_script(perf2.INIT);p=c.new_page();cd=c.new_cdp_session(p)
            cd.send('Network.enable');cd.send('Emulation.setCPUThrottlingRate',{'rate':4});cd.send('Network.emulateNetworkConditions',NETS[NET])
            sizes={'b':0};reqs=[];tl={};cd.on('Network.requestWillBeSent',lambda e:tl.setdefault(e['requestId'],[e['request']['url'].split('/v2/')[-1].split('/rest/v1/')[-1][:28],e['timestamp'],0,0]));cd.on('Network.loadingFinished',lambda e:tl[e['requestId']].__setitem__(2,e['timestamp']) if e['requestId'] in tl else 0);cd.on('Network.dataReceived',lambda e:tl[e['requestId']].__setitem__(3,tl[e['requestId']][3]+e.get('encodedDataLength',0)) if e['requestId'] in tl else 0);cd.on('Network.loadingFinished',lambda e:sizes.__setitem__('b',sizes['b']+e.get('encodedDataLength',0)));p.on('requestfinished',lambda r:reqs.append(r.url))
            t=time.time();p.goto(url,wait_until='commit');p.wait_for_selector('#cv',timeout=180000,state='attached');t_cv=time.time()-t
            p.wait_for_function("window.__exv2&&window.__exv2.S.snap&&window.City&&City.cfg",timeout=180000);t_snap=time.time()-t;p.wait_for_timeout(1000)
            nav=p.evaluate("(()=>{var n=performance.getEntriesByType('navigation')[0],o={dcl:Math.round(n.domContentLoadedEventEnd),load:Math.round(n.loadEventEnd)};performance.getEntriesByType('paint').forEach(function(x){o[x.name]=Math.round(x.startTime)});return o})()")
            r={'canvas_s':round(t_cv,2),'city_ready_s':round(t_snap,2),'dcl_ms':nav['dcl'],'load_ms':nav['load'],'fcp_ms':nav.get('first-contentful-paint'),'transfer_kb':round(sizes['b']/1024),'requests':len(reqs)}
            if os.environ.get('TL'):
                t0=min(v[1] for v in tl.values())
                for v in sorted(tl.values(),key=lambda v:v[1]):print('  %5.2f -> %5.2f  %6dB  %s'%(v[1]-t0,(v[2]-t0) if v[2] else -1,v[3],v[0]))
            if os.environ.get('WF'):r['reqs']=[u.split('/v2/')[-1][:50] for u in reqs]
            res.append(r);print(r,flush=True);c.close()
        b.close()
    print('MEDIAN city_ready_s',statistics.median(x['city_ready_s'] for x in res),'dcl_ms',statistics.median(x['dcl_ms'] for x in res))
if __name__=='__main__':main()
