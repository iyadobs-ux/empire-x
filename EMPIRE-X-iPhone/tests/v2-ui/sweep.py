#!/usr/bin/env python3
"""مسح وظيفي شامل (Batch13): يفتح كل شاشة/تبويب في واجهة v2 ويضغط كل زر آمن ويسجّل:
أخطاء JS غير ملتقطة، console.error، رفض وعود، طلبات API فاشلة (4xx/5xx)، لوحات فارغة، أزرار ميتة، نص مقتطع/متراكب،
وفي الإنجليزية: نص عربي مُدمج. يعمل محليًا فقط (شيم + PG16). SWEEP_LANG=ar|en|both  SWEEP_OUT=/tmp/sweep.json"""
import sys,os,json,re,time
sys.path.insert(0,os.path.dirname(__file__))
import run
from run import sh,SHOTS,shim,setup,snap,sync_playwright
def q(sql):return sh('psql -X -qtA -d v2ui -c "%s"'%sql.replace('"','\\"')).stdout.strip()
SKIP=re.compile(r'تسجيل الخروج|Log out|^×$|^x$|attack|هجوم|حذف|Delete|Reset|إعادة ضبط',re.I)
INIT="""window.__sw={rej:[],cerr:[]};window.addEventListener('unhandledrejection',function(e){window.__sw.rej.push(String(e.reason&&e.reason.message||e.reason))});
var _ce=console.error;console.error=function(){try{window.__sw.cerr.push([].slice.call(arguments).map(String).join(' ').slice(0,200))}catch(x){}return _ce.apply(console,arguments)};
try{localStorage.setItem('exv2.advintro.v1','1')}catch(e){}"""
LISTJS="""(()=>{var ov=document.querySelector('.ov:last-of-type')||document.querySelector('.ov');var root=ov||document.getElementById('main')||document.body;
var out=[];root.querySelectorAll('button,[role=button],a[href]:not([target=_blank]),[data-t],.row[style*=pointer]').forEach(function(e,i){var r=e.getBoundingClientRect();if(r.width<2||r.height<2||e.disabled||e.getAttribute('aria-disabled')==='true')return;var cs=getComputedStyle(e);if(cs.visibility==='hidden'||cs.display==='none'||cs.pointerEvents==='none')return;
e.setAttribute('data-sw',String(i));out.push({i:i,t:(e.innerText||e.getAttribute('aria-label')||e.id||'').trim().slice(0,40),id:e.id||'',tab:!!e.closest('.tabs2,#gt')})});return out})()"""
TXTJS="""(()=>{var res={ar:0,clip:[],ovf:0,empty:false,len:0,txt:''};var root=document.querySelector('.ov')||document.getElementById('main')||document.body;var tx=root.innerText||'';res.len=tx.trim().length;res.txt=tx.slice(0,4000);
res.ovf=Math.max(0,document.documentElement.scrollWidth-innerWidth);
root.querySelectorAll('*').forEach(function(e){if(e.children.length>0&&!/^(B|SPAN|SMALL|BUTTON|DIV|LABEL|P)$/.test(e.tagName))return;var t=(e.textContent||'').trim();if(!t||e.children.length>2)return;var cs=getComputedStyle(e);var r=e.getBoundingClientRect();if(r.width<2)return;
if((cs.overflow==='hidden'||cs.overflowX==='hidden')&&cs.textOverflow!=='ellipsis'&&e.scrollWidth>e.clientWidth+2&&!/canvas|svg/i.test(e.tagName))res.clip.push(t.slice(0,30)+'|'+e.className);
var rr=r.right,ll=r.left;if((rr>innerWidth+2||ll<-2)&&r.width>0&&cs.position!=='fixed'&&!e.closest('canvas,svg,.tabs2,#gt'))res.clip.push('OFF:'+t.slice(0,30))});return res})()"""
def main():
    langs=['ar','en'] if os.environ.get('SWEEP_LANG','both')=='both' else [os.environ['SWEEP_LANG']]
    setup();srv=shim.start();base='http://127.0.0.1:%d'%srv.server_port;url=base+'/v2/'
    D=[];ARALL={}   # defects
    stats={'screens':0,'buttons':0,'tabs':0}
    cur={'lang':'','screen':''}
    def add(kind,detail):
        k=(cur['lang'],cur['screen'],kind,str(detail)[:400])
        if k not in {(d['lang'],d['screen'],d['kind'],d['detail']) for d in D}:D.append({'lang':cur['lang'],'screen':cur['screen'],'kind':kind,'detail':str(detail)[:400]})
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
        ctx=b.new_context(viewport={'width':390,'height':844},locale='ar');ctx.add_init_script(INIT);pg=ctx.new_page()
        pg.on('pageerror',lambda e:add('pageerror',str(e)+' @ '+' '.join(str(getattr(e,'stack','') or '').split())[:250]))
        pg.on('console',lambda m:None)
        reqc={'n':0}
        def onresp(r):
            u=r.url
            if r.status>=400 and base in u and '/auth/v1/' not in u:
                try:body=r.request.post_data or ''
                except Exception:body=''
                add('api%d'%r.status,u.split('/rest/v1/')[-1][:60]+' '+body[:50])
        pg.on('response',onresp);pg.on('request',lambda r:reqc.__setitem__('n',reqc['n']+1))
        # ===== تجهيز حساب وعاصمة وموارد (كما run2) =====
        pg.goto(url);pg.wait_for_selector('#sk');pg.click('#sk');pg.wait_for_selector('#em');pg.click('[data-m=signup]');pg.fill('#em','p1@example.test');pg.fill('#pw','Pass123456');pg.click('#go');pg.wait_for_selector('#n1, [data-s]');pg.locator('[data-s]').first.click() if pg.locator('[data-s]').count() else None;pg.wait_for_selector('#n1');pg.wait_for_timeout(700)
        pg.fill('#n1','دولة الاختبار');pg.fill('#n2','الصقر');pg.fill('#n3','الملك');pg.click('#nx');pg.wait_for_selector('#st .sc');pg.click('#st [data-v=military]');pg.wait_for_selector('#fb');pg.click('#nx')
        pg.wait_for_selector('#mp canvas');pg.wait_for_function("window.__exv2.S.fnd.sug&&window.__exv2.S.fnd.sug.length>1");pg.wait_for_timeout(800)
        ids=pg.evaluate("window.__exv2.S.fnd.sug.map(function(x){return x.cell_id})");xy=pg.evaluate("(id)=>window.__exv2.S.map.pt(id)",ids[0]);pg.mouse.click(xy[0],xy[1]);pg.wait_for_timeout(400);pg.click('#go');pg.wait_for_selector('#ent');pg.wait_for_timeout(2500);pg.click('#ent');pg.wait_for_selector('#cv');pg.wait_for_timeout(1500)
        s=snap(pg);eid=s['empire']['id'];srvid=s['empire']['server_id']
        sh("""psql -X -q -d v2ui -c "insert into auth.users(id,email) values ('22222222-2222-2222-2222-222222222222','p2@example.test')" """)
        cands=[x for x in q("select id from land_cells where server_id='%s' and owner_empire_id is null and reserved_by is null order by id desc limit 60"%srvid).split() if x]
        for cid in cands:
            sh("""psql -X -q -d v2ui -c "update land_cells set reserved_by='22222222-2222-2222-2222-222222222222', reserved_until=now()+interval '1 hour' where id=%s" """%cid)
            r=sh("""psql -X -qtA -d v2ui -c "set role authenticated; select set_config('request.jwt.claim.sub','22222222-2222-2222-2222-222222222222',false); select v2_found_empire('%s','دولة الخصم','الخصم','الملك2','economic','{}'::jsonb,'{}'::jsonb,'{}'::jsonb,%s,'abcdefgh7777')" """%(srvid,cid))
            if r.returncode==0:break
        e2=q("select id from empires where name='دولة الخصم'")
        sh("""psql -X -q -d v2ui -c "update empire_state set protection_state='ended', hq_level=10; update empire_resources set amount=900000" """)
        sh("""psql -X -q -d v2ui -c "insert into v2_secx(empire_id,spy) values ('%s',3) on conflict (empire_id) do update set spy=3; update buildings set level=8 where code='barracks' and empire_id='%s'" """%(eid,eid))
        sh("""psql -X -q -d v2ui -c "select v2_wev_spawn((select server_id from empires where id='%s'),'harvest')" """%eid)
        sh("""psql -X -q -d v2ui -c "insert into v2_troops(empire_id,code,n) values ('%s','infantry',400) on conflict (empire_id,code) do update set n=400; insert into v2_alliances(id,server_id,name,tag,owner_empire) select '99999999-9999-9999-9999-999999999999',server_id,'تحالف','TT','%s' from empires where id='%s' on conflict do nothing; insert into v2_alliance_members(alliance_id,empire_id) values ('99999999-9999-9999-9999-999999999999','%s'),('99999999-9999-9999-9999-999999999999','%s') on conflict do nothing" """%(eid,eid,eid,eid,e2))
        sh("""psql -X -q -d v2ui -c "insert into friendships(requester,addressee,status) select '22222222-2222-2222-2222-222222222222',user_id,'accepted' from empires where id='%s'" """%eid)
        MORE=[x for x in (os.environ.get('SWEEP_ONLY','').split(',') if os.environ.get('SWEEP_ONLY') else [])] or ['mg','mfn','mbs','mind','mrs','mdp','msc','mog','mrk','mtr','msp','mwe','mac','msn','mfr','mdc','mbz','mec','mft','ma2','mh','ma','mk','ms','mf','ml','mq']
        TABS=['city','state','def','world','more']
        def closeov():pg.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})")
        def chash():return pg.evaluate("(function(){var r=document.querySelector('.ov:last-of-type')||document.getElementById('main')||document.body;var t=document.getElementById('toast');return (r.innerHTML.length)+'|'+(r.innerText||'').length+'|'+document.querySelectorAll('.ov').length+'|'+(t?t.innerText:'')+'|'+location.hash})()")
        def go_tab(t):
            closeov();pg.evaluate("(t)=>{var b=document.querySelector('#nav [data-t='+t+']');b&&b.click()}",t);pg.wait_for_timeout(500)
        def open_more(mid):
            closeov();pg.evaluate("var x=document.getElementById('x');x&&x.click()");go_tab('more')
            if not pg.locator('#'+mid).count():return False
            pg.evaluate("(m)=>document.getElementById(m).click()",mid);pg.wait_for_timeout(700);return True
        def check_text(lang,screen):
            r=pg.evaluate(TXTJS);cur['screen']=screen
            if r['len']<12:add('empty-panel','len=%d'%r['len'])
            if r['ovf']>1:add('h-overflow',r['ovf'])
            for c in r['clip'][:4]:add('clipped-text',c)
            if lang=='en':
                ar=re.findall(r'[\u0600-\u06FF][\u0600-\u06FF ،.:()\-/%0-9]*',r['txt'])
                # تجاهل أسماء اللاعبين/الدول الاصطناعية
                ar=[a.strip() for a in ar if not re.search(r'دولة|الصقر|الملك|الخصم|تحالف|سيرفر|إمبراطور|^عربي$',a)]
                if ar:add('untranslated-ar',' / '.join(ar[:3]));ARALL.setdefault(cur['screen'],[]).extend(ar)
            if lang=='ar':
                en=re.findall(r'\b[A-Za-z]{4,}(?: [A-Za-z]{3,})+\b',r['txt'])
                en=[x for x in en if not re.search(r'EMPIRE|Staging|example|test|TT|HQ|Pass|PvP|OK|RP',x)]
                if en:add('untranslated-en',' / '.join(en[:3]))
        def sweep_buttons(screen,reopen):
            tabs=pg.evaluate(LISTJS);seen_txt=set()
            # تبويبات داخلية أولًا
            tabbtns=[x for x in tabs if x['tab']]
            groups=[None]+[x['t'] for x in tabbtns]
            for gi,g in enumerate(groups):
                if g is not None:
                    stats['tabs']+=1;cur['screen']=screen+'›'+g
                    try:
                        pg.evaluate("(t)=>{var bs=[].slice.call(document.querySelectorAll('.ov .tabs2 button,.ov #gt button'));var b=bs.filter(function(x){return (x.innerText||'').trim().slice(0,40)===t})[0];b&&b.click()}",g);pg.wait_for_timeout(450)
                    except Exception as ex:add('tab-click',str(ex)[:80]);continue
                    check_text(cur['lang'],screen+'›'+g)
                else:cur['screen']=screen;check_text(cur['lang'],screen)
                btns=pg.evaluate(LISTJS)
                for x in btns:
                    if x['tab'] or SKIP.search(x['t']) or x['id'] in ('lo','lg','bn','bm') :continue
                    key=(g,x['t'],x['id'])
                    if key in seen_txt:continue
                    seen_txt.add(key)
                    try:
                        loc=pg.locator('[data-sw="%d"]'%x['i']).first
                        if not loc.count() or not loc.is_visible():continue
                        h0=chash();pg.wait_for_timeout(250);hd=chash();drift=(h0!=hd);n0=reqc['n'];h0=hd
                        loc.click(timeout=6000,no_wait_after=True);pg.wait_for_timeout(450);stats['buttons']+=1
                        h1=chash()
                        if h1==h0 and reqc['n']==n0 and not drift and x['id'] not in ('zi','zo','zr','cs','sg','shf_all') and not (screen=='more:ml'):add('dead-button','«%s» %s'%(x['t'],x['id']))
                        # أغلق التراكبات الزائدة / أعد فتح الشاشة إن أُغلقت
                        base_ov=1
                        cnt=pg.evaluate("document.querySelectorAll('.ov').length")
                        if cnt>base_ov:pg.evaluate("(n)=>{var o=document.querySelectorAll('.ov');for(var i=o.length-1;i>=n;i--)o[i].remove()}",base_ov)
                        elif cnt==0:
                            reopen()
                            if g is not None:pg.evaluate("(t)=>{var bs=[].slice.call(document.querySelectorAll('.ov .tabs2 button,.ov #gt button'));var b=bs.filter(function(x){return (x.innerText||'').trim().slice(0,40)===t})[0];b&&b.click()}",g);pg.wait_for_timeout(400)
                        # أعد ترقيم الأزرار بعد إعادة الرسم
                        pg.evaluate(LISTJS)
                    except Exception as ex:
                        add('click-error','«%s» %s'%(x['t'],' '.join(str(ex).split())[:300]))
                        try:pg.evaluate("document.querySelectorAll('.ov').length>1&&document.querySelector('.ov:last-of-type').remove()")
                        except Exception:pass
                if g is None:pass
        for lang in langs:
            cur['lang']=lang
            pg.evaluate("(l)=>{localStorage.setItem('exv2.lang',l);return window.API.rpc('v2_prefs_set',{p_prefs:{sound:false,quality:'auto',lang:l}}).catch(function(){})}",lang);pg.reload();pg.wait_for_selector('#cv');pg.wait_for_function("window.__exv2&&window.__exv2.S.snap");pg.wait_for_timeout(1200)
            ck_dir=pg.evaluate("[document.documentElement.dir,document.documentElement.lang,getComputedStyle(document.body).direction]")
            if ck_dir[0]!=('rtl' if lang=='ar' else 'ltr') or ck_dir[2]!=('rtl' if lang=='ar' else 'ltr'):add('direction',ck_dir)
            pg.evaluate("window.__sw.rej=[];window.__sw.cerr=[]")
            # الشاشات الرئيسية
            for t in TABS:
                stats['screens']+=1;go_tab(t);cur['screen']='tab:'+t;check_text(lang,'tab:'+t)
                if t=='more':continue
                sweep_buttons('tab:'+t,lambda t=t:go_tab(t))
            # شاشات «المزيد»
            for mid in MORE:
                stats['screens']+=1
                if not open_more(mid):add('missing-entry','#'+mid);continue
                if mid=='mf' or mid=='ml':pass
                sweep_buttons('more:'+mid,lambda mid=mid:open_more(mid))
                closeov();pg.evaluate("var x=document.getElementById('x');x&&x.click()")
            # الجرس والرسائل والبروفايل
            for sel,nm in (('#bn','notifications'),('#bm','messages'),('#hud .pcard','profile')):
                stats['screens']+=1;closeov();go_tab('city')
                try:pg.click(sel,timeout=2500);pg.wait_for_timeout(800);sweep_buttons('hud:'+nm,lambda sel=sel:pg.click(sel))
                except Exception as ex:add('open-error',nm+' '+' '.join(str(ex).split())[:380])
                closeov()
            # لقطات مباني المدينة
            go_tab('city')
            for code in [x['code'] for x in snap(pg)['buildings']][:8]:
                try:
                    run.tap(pg,code);pg.wait_for_timeout(600);cur['screen']='building:'+code
                    r=pg.evaluate("(document.getElementById('sheet')||{}).innerText||''")
                    if len(r.strip())<8:add('empty-panel','building sheet '+code)
                except Exception as ex:add('city-error',str(ex)[:80])
            for k in ('rej','cerr'):
                for m in set(pg.evaluate("window.__sw.%s"%k)):
                    cur['screen']='(global)';add('unhandled-rejection' if k=='rej' else 'console-error',m)
            # ===== حالات الانقطاع =====
            cur['screen']='offline'
            ctx.set_offline(True)
            for mid in ['mfn','mbs','mrk','mfr','mh']:
                if open_more(mid):
                    pg.wait_for_timeout(1500);r=pg.evaluate(TXTJS)
                    if r['len']<12:add('offline-empty','#'+mid)
                    elif re.search(r'undefined|NaN|\[object',r['txt']):add('offline-garbage','#'+mid)
                closeov()
            go_tab('city');pg.wait_for_timeout(500)
            ctx.set_offline(False);pg.evaluate("window.__exv2.sync()");pg.wait_for_timeout(1200)
            # undefined/NaN في كل الشاشات
        # ===== لوحة الإدارة =====
        b.close()
    out={'defects':D,'stats':stats,'ar_all':{k:sorted(set(v)) for k,v in ARALL.items()}}
    json.dump(out,open(os.environ.get('SWEEP_OUT','/tmp/sweep.json'),'w'),ensure_ascii=False,indent=1)
    from collections import Counter
    c=Counter((d['lang'],d['kind']) for d in D)
    print('sweep:',stats,'defects=%d'%len(D))
    for k,v in sorted(c.items()):print(' ',k,v)
    for d in D[:80]:print('  -',d['lang'],d['screen'],d['kind'],d['detail'])
if __name__=='__main__':main()
