#!/usr/bin/env python3
"""الدفعة 9: لقطات كل الشاشات الرئيسية على 5 مقاسات + قياس: تمرير أفقي، عناصر خارج الشاشة، أهداف لمس <40px، نص مقطوع. الاستخدام: shots_b9.py OUTDIR"""
import sys,os,json
sys.path.insert(0,os.path.dirname(__file__))
import run
from run import sh,shim,setup,sync_playwright
OUT=sys.argv[1] if len(sys.argv)>1 else '/tmp/b9shots'
ALL=[(360,800),(390,844),(412,915),(768,1024),(1440,900)];VPS=[ALL[int(os.environ['VP'])]] if 'VP' in os.environ else ALL
MEASURE="""()=>{const W=innerWidth,H=innerHeight;const r={hscroll:Math.max(document.documentElement.scrollWidth-W,0),off:[],small:[],clip:[]};
const root=document.querySelector('.ov')||document.body;
root.querySelectorAll('button,.btn,a,[role=button],input,select').forEach(e=>{const b=e.getBoundingClientRect();if(!b.width||!b.height)return;const cs=getComputedStyle(e);if(cs.visibility==='hidden'||cs.display==='none')return;
 if(b.right>W+1||b.left<-1)r.off.push((e.id||e.className||e.tagName).toString().slice(0,24));
 if((b.height<36||b.width<36)&&!e.closest('canvas'))r.small.push(((e.id||e.className||e.tagName)+':'+Math.round(b.width)+'x'+Math.round(b.height)).toString().slice(0,32))});
root.querySelectorAll('*').forEach(e=>{if(e.scrollWidth>e.clientWidth+2&&['hidden','clip'].includes(getComputedStyle(e).overflowX)&&e.clientWidth>0&&e.children.length===0&&e.textContent.trim())r.clip.push((e.className||e.tagName).toString().slice(0,24)+':'+e.textContent.trim().slice(0,14))});
for(const k of['off','small','clip'])r[k]=[...new Set(r[k])].slice(0,8);return r}"""
def main():
    setup();srv=shim.start();url='http://127.0.0.1:%d/v2/'%srv.server_port;res={}
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
        for vi,(w,h) in enumerate(VPS):
            d=f'{OUT}/{w}x{h}';os.makedirs(d,exist_ok=True)
            ctx=b.new_context(viewport={'width':w,'height':h},locale='ar');pg=ctx.new_page()
            pg.goto(url);pg.wait_for_selector('#sk');pg.shot=lambda n,pg=pg,d=d:pg.screenshot(path=f'{d}/{n}.png')
            pg.click('#sk');pg.wait_for_selector('#em');pg.click('[data-m=signup]');pg.fill('#em',f'b9v{os.environ.get("VP",vi)}@example.test');pg.fill('#pw','Pass123456')
            pg.shot('01_login')
            pg.click('#go');pg.wait_for_selector('#n1, [data-s]');pg.locator('[data-s]').first.click() if pg.locator('[data-s]').count() else None;pg.wait_for_selector('#n1');pg.wait_for_timeout(700)
            pg.fill('#n1','دولة المراجعة');pg.fill('#n2','النسر');pg.fill('#n3','القائد');pg.shot('02_create');pg.click('#nx');pg.wait_for_selector('#st .sc');pg.shot('03_advisor');pg.click('#st [data-v=economic]');pg.wait_for_selector('#fb');pg.click('#nx')
            pg.wait_for_selector('#mp canvas');pg.wait_for_function("window.__exv2.S.fnd.sug&&window.__exv2.S.fnd.sug.length>1");pg.wait_for_timeout(800);pg.shot('04_capital')
            ids=pg.evaluate("window.__exv2.S.fnd.sug.map(function(x){return x.cell_id})");xy=pg.evaluate("(id)=>window.__exv2.S.map.pt(id)",ids[0]);pg.mouse.click(xy[0],xy[1]);pg.wait_for_timeout(400);pg.click('#go');pg.wait_for_selector('#ent');pg.wait_for_timeout(2500);pg.click('#ent');pg.wait_for_selector('#cv');pg.wait_for_timeout(1500)
            sh('psql -X -q -d v2ui -c "update v2_ftue set completed=true where true" ')
            pg.reload();pg.wait_for_selector('#cv');pg.wait_for_timeout(1500)
            m={}
            def meas(name):
                pg.wait_for_timeout(500);pg.shot(name);m[name]=pg.evaluate(MEASURE)
            meas('05_city')
            tabs=pg.evaluate("[].slice.call(document.querySelectorAll('#nav [data-t]')).map(function(x){return x.getAttribute('data-t')})")
            for t in tabs:
                if t=='more':continue
                try:pg.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})");pg.click(f'#nav [data-t={t}]');meas('06_tab_'+t)
                except Exception as e:m['tab_'+t]='ERR '+str(e)[:60]
            pg.click('#nav [data-t=more]');pg.wait_for_selector('.more-panel');pg.shot('07_more')
            ids=pg.evaluate("[].slice.call(document.querySelectorAll('.more-panel button[id]')).map(function(x){return x.id})");ids=[x for x in ids if x not in('lo','sn')]
            for sid in ids:
                try:
                    pg.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})")
                    if pg.locator('.more-panel').count()==0:pg.click('#nav [data-t=more]');pg.wait_for_selector('.more-panel')
                    pg.click('#'+sid);meas('08_'+sid)
                except Exception as e:m['screen_'+sid]='ERR '+str(e)[:60]
            res[f'{w}x{h}']=m;ctx.close()
        b.close()
    json.dump(res,open(f'{OUT}/measure_{os.environ.get("VP","all")}.json','w'),ensure_ascii=False,indent=1)
    for vp,m in res.items():
        hs=[k for k,v in m.items() if isinstance(v,dict) and v['hscroll']>1];off=sum(len(v['off']) for v in m.values() if isinstance(v,dict));sm=sum(len(v['small']) for v in m.values() if isinstance(v,dict));cl=sum(len(v['clip']) for v in m.values() if isinstance(v,dict))
        print(vp,'screens',len(m),'hscroll:',hs,'offscreen:',off,'small:',sm,'clipped:',cl,'errs:',[k for k,v in m.items() if isinstance(v,str)])
main()
