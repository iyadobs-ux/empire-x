#!/usr/bin/env python3
"""الدفعة 9: لقطات كل الشاشات الرئيسية على 5 مقاسات + قياس: تمرير أفقي، عناصر خارج الشاشة، أهداف لمس <40px، نص مقطوع. الاستخدام: shots_b9.py OUTDIR"""
import sys,os,json
sys.path.insert(0,os.path.dirname(__file__))
import run
from run import sh,shim,setup,sync_playwright
OUT=sys.argv[1] if len(sys.argv)>1 else '/tmp/b9shots'
ALL=[(360,800),(390,844),(412,915),(768,1024),(1440,900)];VPS=[ALL[int(os.environ['VP'])]] if 'VP' in os.environ else ALL

AXEJS=os.environ.get('AXEJS','/tmp/axe/node_modules/axe-core/axe.min.js')
def AXE(pg):
    try:
        if not pg.evaluate("typeof axe!=='undefined'"):pg.add_script_tag(path=AXEJS)
        r=pg.evaluate("axe.run(document,{runOnly:['wcag2a','wcag2aa','best-practice']}).then(function(r){return r.violations.map(function(v){return{id:v.id,impact:v.impact,n:v.nodes.length,t:v.nodes.slice(0,2).map(function(x){return x.target.join(' ')+' | '+(x.any[0]&&x.any[0].message||'').slice(0,90)})}})})")
        return r
    except Exception as ex:return 'AXE-ERR '+str(ex)[:80]
MEASURE="""()=>{const W=innerWidth,H=innerHeight;const r={hscroll:Math.max(document.documentElement.scrollWidth-W,0),off:[],small:[],clip:[]};
const root=document.querySelector('.ov')||document.body;
root.querySelectorAll('button,.btn,a,[role=button],input,select').forEach(e=>{const b=e.getBoundingClientRect();if(!b.width||!b.height)return;const cs=getComputedStyle(e);if(cs.visibility==='hidden'||cs.display==='none')return;
 if(b.right>W+1||b.left<-1)r.off.push((e.id||e.className||e.tagName).toString().slice(0,24));
 if((b.height<36||b.width<36)&&!e.closest('canvas'))r.small.push(((e.id||e.className||e.tagName)+':'+Math.round(b.width)+'x'+Math.round(b.height)).toString().slice(0,32))});
root.querySelectorAll('*').forEach(e=>{if(!e.classList.contains('srh')&&e.scrollWidth>e.clientWidth+2&&['hidden','clip'].includes(getComputedStyle(e).overflowX)&&e.clientWidth>0&&e.children.length===0&&e.textContent.trim())r.clip.push((e.className||e.tagName).toString().slice(0,24)+':'+e.textContent.trim().slice(0,14))});
for(const k of['off','small','clip'])r[k]=[...new Set(r[k])].slice(0,8);return r}"""
EXPECT={'b13_buy_skin_gold':('ok',),'b13_buy_season_pass_1':('ok',),'b13_rebuy':('ALREADY_OWNED',)}  # نتائج متوقعة (ليست أخطاء)
def main():
    setup();srv=shim.start();url='http://127.0.0.1:%d/v2/'%srv.server_port;res={}
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
        for vi,(w,h) in enumerate(VPS):
            d=f'{OUT}/{w}x{h}';os.makedirs(d,exist_ok=True)
            ctx=b.new_context(viewport={'width':w,'height':h},locale='ar',**({'record_video_dir':os.environ['VIDEO'],'record_video_size':{'width':w,'height':h}} if os.environ.get('VIDEO') else {}));ctx.add_init_script("try{localStorage.setItem('exv2.advintro.v1','1')}catch(e){}");pg=ctx.new_page()
            pg.goto(url);pg.wait_for_selector('#sk');pg.shot=lambda n,pg=pg,d=d:pg.screenshot(path=f'{d}/{n}.png')
            pg.click('#sk');pg.wait_for_selector('#em');pg.click('[data-m=signup]');pg.fill('#em',f'b9v{os.environ.get("VP",vi)}@example.test');pg.fill('#pw','Pass123456')
            pg.shot('01_login')
            pg.click('#go');pg.wait_for_selector('#n1, [data-s]');pg.locator('[data-s]').first.click() if pg.locator('[data-s]').count() else None;pg.wait_for_selector('#n1');pg.wait_for_timeout(700)
            pg.fill('#n1','دولة المراجعة');pg.fill('#n2','النسر');pg.fill('#n3','القائد');pg.shot('02_create');pg.click('#nx');pg.wait_for_selector('#st .sc');pg.shot('03_advisor');pg.click('#st [data-v=economic]');pg.wait_for_selector('#fb');pg.click('#nx')
            pg.wait_for_selector('#mp canvas');pg.wait_for_function("window.__exv2.S.fnd.sug&&window.__exv2.S.fnd.sug.length>1");pg.wait_for_timeout(800);pg.shot('04_capital')
            ids=pg.evaluate("window.__exv2.S.fnd.sug.map(function(x){return x.cell_id})");xy=pg.evaluate("(id)=>window.__exv2.S.map.pt(id)",ids[0]);pg.mouse.click(xy[0],xy[1]);pg.wait_for_timeout(400);pg.click('#go');pg.wait_for_selector('#ent');pg.wait_for_timeout(2500);pg.click('#ent');pg.wait_for_selector('#cv');pg.wait_for_timeout(1500)
            sh('psql -X -q -d v2ui -c "update empire_state set ftue_completed_at=now(), onboarding_step=99" ')
            sh('psql -X -q -d v2ui -f '+__import__('os').path.join(__import__('os').path.dirname(__file__),'seed_world.sql')) if __import__('os').environ.get('SEEDW','1')=='1' else None
            pg.reload();pg.wait_for_selector('#cv');pg.wait_for_timeout(1500)
            m={}
            def meas(name):
                pg.wait_for_timeout(500);pg.shot(name);m[name]=pg.evaluate(MEASURE);m[name+'_axe']=AXE(pg)
            meas('05_city')
            if os.environ.get('EVOLVE','1')=='1':
                sh("psql -X -q -d v2ui -c \"update buildings set level=case code when 'hq' then 20 when 'treasury' then 12 when 'market' then 9 when 'farm' then 7 when 'lumberyard' then 6 when 'quarry' then 5 when 'mine' then 8 when 'warehouse' then 6 when 'barracks' then 11 when 'energy_plant' then 14 when 'water_well' then 3 when 'pharmacy' then 6 else level end\"")
                pg.reload();pg.wait_for_selector('#cv');pg.wait_for_timeout(1500)
                try:pg.evaluate("API.rpc('v2_build_start',{p_code:'farm',p_idem:API.idem()}).catch(function(){})");pg.wait_for_timeout(1800)
                except Exception:pass
                meas('05b_city_evolved')
                fps=pg.evaluate("new Promise(r=>{var n=0,t0=performance.now();function f(){n++;if(performance.now()-t0<3000)requestAnimationFrame(f);else r(n/3)}requestAnimationFrame(f)})")
                p=pg.evaluate("(()=>{var q=City.pos('hq'),r=City.cv.getBoundingClientRect();return[q[0]+r.left,q[1]+r.top]})()");pg.mouse.click(p[0],p[1]+10);pg.wait_for_timeout(700)
                opened=pg.evaluate("!!(document.querySelector('#sheet.open')||document.querySelector('#sheet .h'))");dbg=pg.evaluate("[City.pos('hq'),document.getElementById('cv').getBoundingClientRect().toJSON(),(document.getElementById('sheet')||{}).className,innerWidth]")
                px=pg.evaluate("(()=>{var c=document.getElementById('cv'),g=c.getContext('2d'),d=g.getImageData(0,c.height*.3,c.width,Math.max(2,c.height*.3)).data,s=new Set();for(var i=0;i<d.length;i+=4*97)s.add((d[i]>>4)+','+(d[i+1]>>4)+','+(d[i+2]>>4));return s.size})()")
                m['_city']={'fps_headless':round(fps,1),'hq_tap_opens_sheet':opened,'distinct_colors':px}
                print('CITY',w,h,m['_city'],dbg,p)
            if os.environ.get('B13SHOP','1')=='1':
                sh("psql -X -q -d v2ui -c \"insert into notifications(target,user_id,kind,title,body,ref_type,ref_id,cat) select 'player',e.user_id,'system',c.t,'نص اختبار للفئة '||c.c,'v2','t:'||c.c,c.c from empires e, (values ('build','🏗️ اكتمل البناء'),('research','🔬 اكتمل بحث'),('attack','⚔️ تعرّضت لهجوم'),('trade','💱 صفقة تجارية'),('event','🎉 حدث عالمي'),('system','⚙️ إشعار نظام')) c(c,t) where e.name='دولة المراجعة' \"")
                try:
                    pg.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})");pg.evaluate("window.__exv2.openNotes()");pg.wait_for_selector('.nitem');pg.wait_for_timeout(500);pg.shot('b13_notes');m['b13_notes']=pg.evaluate("[...document.querySelectorAll('.nitem')].map(function(x){return x.dataset.cat+':'+getComputedStyle(x).getPropertyValue('--nc')})")
                    try:
                        for pc in ('skin_gold','season_pass_1'):
                            r=pg.evaluate("(c)=>window.__exv2.API.rpc('v2_purchase_start',{p_product:c,p_idem:window.__exv2.API.idem()}).then(function(r){return window.__exv2.API.rpc('v2_purchase_confirm',{p_id:r.id,p_receipt:r.receipt})}).then(function(){return 'ok'}).catch(function(e){return String(e.message||e)})",pc);m.setdefault('b13_store',{})['buy_'+pc]=r
                        m.setdefault('b13_store',{})['rebuy']=pg.evaluate("window.__exv2.API.rpc('v2_purchase_start',{p_product:'skin_gold',p_idem:window.__exv2.API.idem()}).then(function(){return 'NO_ERROR'}).catch(function(e){return String(e.message||e)})")
                    except Exception as ex2:m['b13_buy_err']=str(ex2)[:100]
                    pg.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})");pg.evaluate("window.__exv2.openShop()");pg.wait_for_selector('.pk');pg.wait_for_timeout(600)
                    m['b13_shop']=pg.evaluate("[...document.querySelectorAll('.pk')].map(function(x){return x.className+'|'+x.querySelector('b').textContent+'|'+x.querySelector('.pkg').textContent+'|'+x.querySelector('.pkp').textContent.trim()+'|'+x.querySelector('button').textContent})")
                    sc=pg.evaluate("(()=>{var o=document.querySelector('.ov .panel,.ov>div');var n=[...document.querySelectorAll('.ov *')].filter(e=>e.scrollHeight>e.clientHeight+20&&['auto','scroll'].includes(getComputedStyle(e).overflowY));return n.length?n[0]:null})()")
                    for i,y in enumerate([0,1,2,3]):
                        pg.evaluate("(y)=>{var n=[...document.querySelectorAll('.ov *')].filter(e=>e.scrollHeight>e.clientHeight+20&&['auto','scroll'].includes(getComputedStyle(e).overflowY))[0];if(n)n.scrollTop=y*n.clientHeight*.8}",y);pg.wait_for_timeout(250);pg.shot(f'b13_shop{i}')
                    m['b13_shop_meas']=pg.evaluate(MEASURE)
                except Exception as ex:m['b13_err']=str(ex)[:120]
            if os.environ.get('B13SCR','1')=='1':
                for nm,js in (('b13_profile',"window.__exv2.openProfile()"),('b13_econ',"window.__exv2.openEcon()"),('b13_bourse',"window.__exv2.openBourse('mkt')"),('b13_ally',"window.__exv2.openAlly()")):
                    try:
                        pg.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})");pg.evaluate(js);pg.wait_for_timeout(1200);m[nm]=pg.evaluate(MEASURE);m[nm+'_axe']=AXE(pg);m[nm]['txt']=pg.evaluate("(document.querySelector('.ov')||document.body).innerText.slice(0,160)");pg.shot(nm)
                    except Exception as ex:m[nm]='ERR '+str(ex)[:80]
                pg.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})")
            if os.environ.get('B13OFF','1')=='1':
                try:
                    m['axe_city']=AXE(pg)
                    pg.context.set_offline(True)
                    pg.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})");pg.evaluate("window.__exv2.openEcon()");pg.wait_for_timeout(2500)
                    m['offline']={'txt':pg.evaluate("document.body.innerText.slice(0,0)+((document.getElementById('offb')||document.querySelector('.errb')||document.querySelector('.toast')||{}).innerText||'NO_ERROR_UI')"),'ov':pg.evaluate("!!document.querySelector('.ov')"),'alive':pg.evaluate("!!document.querySelector('#hud')")}
                    pg.shot('b13_offline')
                    pg.context.set_offline(False);pg.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})");pg.evaluate("window.__exv2.openEcon()");pg.wait_for_timeout(1500)
                    m['offline']['recovered']=pg.evaluate("!!document.querySelector('.ov .mc')")
                    pg.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})")
                except Exception as ex:m['offline']='ERR '+str(ex)[:100];pg.context.set_offline(False)
            tabs=pg.evaluate("[].slice.call(document.querySelectorAll('#nav [data-t]')).map(function(x){return x.getAttribute('data-t')})")
            for t in tabs:
                if t=='more':continue
                try:pg.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})");pg.click(f'#nav [data-t={t}]');meas('06_tab_'+t);(pg.wait_for_timeout(900),pg.evaluate("var o=document.querySelector('.opsroom');if(o)o.scrollIntoView({block:'center'})"),meas('06_tab_def_ops')) if t=='def' else None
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
        hs=[k for k,v in m.items() if isinstance(v,dict) and 'hscroll' in v and v['hscroll']>1];off=sum(len(v['off']) for v in m.values() if isinstance(v,dict) and 'hscroll' in v);sm=sum(len(v['small']) for v in m.values() if isinstance(v,dict) and 'hscroll' in v);cl=sum(len(v['clip']) for v in m.values() if isinstance(v,dict) and 'hscroll' in v)
        print(vp,'screens',len(m),'hscroll:',hs,'offscreen:',off,'small:',sm,'clipped:',cl,'errs:',[k for k,v in m.items() if isinstance(v,str) and v not in EXPECT.get(k,())])
main()
