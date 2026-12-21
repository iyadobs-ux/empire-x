#!/usr/bin/env python3
"""تحديد مصدر نمو عدد عقد DOM/المستمعين: يكرر كل إجراء (تبويب/لوحة) 15 مرة ويطبع الفرق في nodes/listeners. محلي فقط."""
import sys,os,json
sys.path.insert(0,os.path.dirname(__file__))
import run,perf2,perf3
from run import setup,shim,sync_playwright
def main():
    setup();srv=shim.start();url='http://127.0.0.1:%d/v2/'%srv.server_port;res={}
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox']);st=perf3.boot(pw,url,b)
        c=b.new_context(viewport={'width':390,'height':844},locale='ar',storage_state=st);c.add_init_script(perf2.INIT);p=c.new_page();cd=c.new_cdp_session(p);p.goto(url);p.wait_for_selector('#cv',state='attached');p.wait_for_function("window.__exv2&&window.__exv2.S.snap&&window.City&&City.cfg");p.wait_for_timeout(1500);cd.send('HeapProfiler.enable')
        def cnt():
            return perf2.heap(cd)
        acts={'tab_city':"var b=document.querySelector('#nav [data-t=city]');b.click()",'tab_state':"document.querySelector('#nav [data-t=state]').click()",'tab_def':"document.querySelector('#nav [data-t=def]').click()",'tab_world':"document.querySelector('#nav [data-t=world]').click()",'tab_more':"document.querySelector('#nav [data-t=more]').click()",
              'openEcon':"window.__exv2.openEcon()",'openAlly':"window.__exv2.openAlly()",'openShop':"window.__exv2.openShop()",'openBourse':"window.__exv2.openBourse()",'openProfile':"window.__exv2.openProfile()",'openNotes':"window.__exv2.openNotes()"}
        for k,js in acts.items():
            if os.environ.get('ONLY') and k not in os.environ['ONLY'].split(','):continue
            for _ in range(2):p.evaluate("(j)=>{document.querySelectorAll('.ov').forEach(function(x){x.remove()});"+js.replace('"',"'")+"}" if False else "()=>{}");
            def run1():
                p.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})");p.evaluate("()=>{"+js+"}");p.wait_for_timeout(500)
            for _ in range(3):run1()
            a=cnt()
            for _ in range(15):run1()
            z=cnt();p.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})");z2=cnt()
            res[k]={'d_nodes':z2['nodes']-a['nodes'],'d_listeners':z2['listeners']-a['listeners'],'d_heap_mb':round(z2['heap_mb']-a['heap_mb'],2)};print(k,res[k],flush=True)
        b.close()
    json.dump(res,open('/tmp/leak.json','w'),indent=1)
if __name__=='__main__':main()
