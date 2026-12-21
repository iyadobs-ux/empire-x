#!/usr/bin/env python3
"""اختبار رحلة لاعب جديد كاملة (Playwright + Chromium) على واجهة v2 فوق PG16 محلي حقيقي عبر الشيم. لا شبكة خارجية."""
import subprocess,os,sys,time,re,json
sys.path.insert(0,os.path.dirname(__file__))
import shim
from playwright.sync_api import sync_playwright
R=os.path.normpath(os.path.join(os.path.dirname(__file__),'..','..'));SHOTS=os.path.join(R,'..','docs','v2','screens');os.makedirs(SHOTS,exist_ok=True)
E=dict(os.environ,PGHOST='localhost',PGPORT=os.environ.get('PGPORT','5461'),PGUSER='postgres')
def sh(cmd):return subprocess.run(cmd,shell=True,env=E,capture_output=True,text=True)
def setup():
    sh('dropdb --if-exists v2ui;createdb v2ui')
    pre="""do $$ begin create role anon nologin; exception when duplicate_object then null; end $$;do $$ begin create role authenticated nologin; exception when duplicate_object then null; end $$;do $$ begin create role service_role nologin; exception when duplicate_object then null; end $$;
create schema auth;create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,encrypted_password text default 'X',raw_user_meta_data jsonb default '{}',raw_app_meta_data jsonb default '{"provider":"email"}',last_sign_in_at timestamptz,email_confirmed_at timestamptz,created_at timestamptz default now());
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;grant usage on schema public,auth to anon,authenticated,service_role;create publication supabase_realtime;"""
    open('/tmp/_pre.sql','w').write(pre)
    open('/tmp/_notif.sql','w').write(open(R+'/supabase/migrations/0011_admin_ops.sql').read())
    for f in ['/tmp/_pre.sql','/tmp/_notif.sql',R+'/supabase/prod/_baseline_production_0001_0004.sql',R+'/supabase/prod/02_upgrade_0005_0009.sql',R+'/supabase/migrations/0100_v2_foundation.sql',R+'/supabase/migrations/0101_v2_decisions_quests.sql',R+'/supabase/migrations/0102_v2_protection_ready_gate.sql',R+'/supabase/migrations/0103_v2_economy_effects.sql',R+'/supabase/migrations/0105_v2_military.sql',R+'/supabase/migrations/0106_v2_alliances_trade.sql',R+'/supabase/migrations/0107_v2_events_quests_season.sql',R+'/supabase/migrations/0010_admin_rbac.sql',R+'/supabase/migrations/0108_v2_shop_admin.sql',R+'/supabase/migrations/0109_v2_synthetic_abuse.sql',R+'/supabase/migrations/0110_v2_loot_cap_suggest.sql',R+'/supabase/migrations/0111_v2_governance.sql',R+'/supabase/migrations/0112_v2_economy_finance.sql',R+'/supabase/migrations/0113_v2_bourse.sql',R+'/supabase/migrations/0114_v2_industry.sql',R+'/supabase/migrations/0115_v2_research.sql',R+'/supabase/migrations/0116_v2_army_expansion.sql',R+'/supabase/migrations/0117_v2_army_complete.sql',R+'/supabase/migrations/0118_v2_security_diplomacy.sql',R+'/supabase/migrations/0119_v2_rank_tour_sport.sql',R+'/supabase/migrations/0120_v2_events_ach_season.sql',R+'/supabase/migrations/0121_v2_social_shop_hardening.sql',R+'/supabase/migrations/0122_v2_decisions_deleg_biz.sql',R+'/supabase/migrations/0123_v2_search_path_hardening.sql',R+'/supabase/migrations/0124_v2_season_award_guard.sql',R+'/supabase/migrations/0125_v2_tax_range_fix.sql',R+'/supabase/migrations/0126_v2_gold_sinks.sql',R+'/supabase/migrations/0127_v2_build_queue.sql',R+'/supabase/migrations/0128_v2_resource_exchange.sql',R+'/supabase/migrations/0129_v2_urban_projects.sql',R+'/supabase/migrations/0130_v2_resource_balance.sql',R+'/supabase/migrations/0131_v2_defeat_protection.sql',R+'/supabase/migrations/0132_v2_store_trial.sql',R+'/supabase/migrations/0134_v2_indicator_explain.sql',R+'/supabase/migrations/0143_v2_i18n_en_DRAFT.sql']:
        p=sh('psql -X -q -v ON_ERROR_STOP=1 -d v2ui -f '+f)
        if p.returncode and 'baseline' not in f and '02_upgrade' not in f and '_notif' not in f:print(p.stderr);sys.exit(2)
    for f in ('0011_admin_ops.sql','0013_admin_business.sql','0133_v2_notifications_support.sql','0144_v2_ally_info_flag_DRAFT.sql'):
        pp=sh('psql -X -q -v ON_ERROR_STOP=1 -d v2ui -f '+R+'/supabase/migrations/'+f)
        if pp.returncode and (f.startswith('0133') or f.startswith('0144')):print(pp.stderr);sys.exit(2)  # الإشعارات الكاملة + التذاكر بعد RBAC (0010)
    for f in [x for x in os.environ.get('EXTRA_MIG','').split(',') if x]:   # اختبار فوق الترحيلات المرشّحة (مثلًا 0140..0142) بالأعلام الافتراضية
        pp=sh('psql -X -q -v ON_ERROR_STOP=1 -d v2ui -f '+R+'/supabase/migrations/'+f)
        if pp.returncode:print(pp.stderr);sys.exit(2)
    if os.environ.get('SBX_CONFIRM')=='1': sh("psql -X -q -d v2ui -c \"update game_settings set value='1'::jsonb where key='v2.sandbox_confirm_ok'\"")   # محلي فقط
    sh("""psql -X -q -d v2ui -c "insert into servers(id,name,max_players,status) values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','سيرفر الاختبار',100,'open'); update servers set status='open'; select v2_seed_land(id,10) from servers;" """)
P=F=0
def ck(c,msg):
    global P,F
    if c:P+=1
    else:F+=1;print('FAIL',msg)
def tap(pg,code):
    pg.evaluate("(c)=>City.focus(c)",code);pg.wait_for_timeout(150)
    r=pg.evaluate("(c)=>{var p=City.pos(c),b=City.cv.getBoundingClientRect();return[b.left+p[0],b.top+p[1]]}",code)
    pg.mouse.click(r[0],r[1])
def snap(pg):return pg.evaluate("window.__exv2.S.snap")
def govtest(pg):

    sh("psql -X -q -d v2ui -c \"update empire_resources set amount=900000 where res_code='gold'\"")
    pg.set_viewport_size({'width':390,'height':844});pg.click('#nav [data-t=more]');pg.wait_for_selector('#mg');pg.click('#mg');pg.wait_for_selector('#gt');pg.wait_for_timeout(500)
    ck(pg.locator('#gt button').count()==5,'gov: 5 tabs');ck(pg.locator('.bar').count()>=9,'gov: indicator bars');pg.screenshot(path=SHOTS+'/v4-gov-indicators.png')
    pg.click('#gt [data-g=cab]');pg.wait_for_selector('[data-hire]',state='attached');ck(pg.locator('details').count()==8,'gov: 8 ministries')
    pg.locator('details summary').nth(1).click();pg.wait_for_timeout(200);pg.screenshot(path=SHOTS+'/v4-gov-cabinet.png')
    pg.locator('[data-hire=fin]').first.click();pg.wait_for_function("document.querySelectorAll('[data-hire]').length==24");pg.wait_for_timeout(500)
    ck(sh("psql -X -qtA -d v2ui -c \"select count(*) from v2_cabinet where ministry='fin' and sal>0\"").stdout.strip()=='1','gov: hire persisted server-side')
    ck(sh("psql -X -qtA -d v2ui -c \"select count(*) from v2_effect_instances where source='cab:fin'\"").stdout.strip()=='1','gov: minister effect applied')
    pg.click('#gt [data-g=par]');pg.wait_for_selector('[data-law]');
    try:pg.wait_for_function("document.querySelectorAll('[data-law]').length===8",timeout=10000)
    except Exception:pass
    ck(pg.locator('[data-law]').count()==8,'gov: 8 laws')
    sh("psql -X -q -d v2ui -c \"update v2_gov set par_sup=100; update empire_state set stability=100\"")
    for i in range(25):
        sh("psql -X -q -d v2ui -c \"update v2_gov set par_last=null\"");pg.locator('[data-law=inv]').click();pg.wait_for_timeout(400)
        if sh("psql -X -qtA -d v2ui -c \"select count(*) from v2_laws\"").stdout.strip()=='1':break
        pg.click('#gt [data-g=par]')
    ck(sh("psql -X -qtA -d v2ui -c \"select count(*) from v2_laws where law_id='inv'\"").stdout.strip()=='1','gov: law passed & persisted');pg.screenshot(path=SHOTS+'/v4-gov-parliament.png')
    pg.click('#gt [data-g=pol]');pg.wait_for_selector('[data-pol]');pg.click('[data-pol=ind]');pg.wait_for_timeout(700)
    ck(sh("psql -X -qtA -d v2ui -c \"select pol from v2_gov\"").stdout.strip()=='ind','gov: orientation persisted');pg.screenshot(path=SHOTS+'/v4-gov-politics.png')
    pg.click('#gt [data-g=med]');pg.wait_for_selector('[data-camp]');pg.click('[data-camp=speech]');pg.wait_for_timeout(700)
    ck(sh("psql -X -qtA -d v2ui -c \"select count(*) from v2_camp_log\"").stdout.strip()=='1','gov: campaign persisted');pg.screenshot(path=SHOTS+'/v4-gov-media.png')
    for w,h,n in [(360,640,'s'),(1280,800,'d')]:
        pg.set_viewport_size({'width':w,'height':h});pg.wait_for_timeout(300);ov=pg.evaluate("document.documentElement.scrollWidth-window.innerWidth");ck(ov<=1,'gov: no overflow %dx%d'%(w,h));pg.screenshot(path=SHOTS+'/v4-gov-%s.png'%n)
    pg.keyboard.press('Escape');pg.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})");pg.set_viewport_size({'width':390,'height':844})

def main():
    setup();srv=shim.start();url='http://127.0.0.1:%d/v2/'%srv.server_port
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox']);ctx=b.new_context(viewport={'width':390,'height':844},locale='ar');pg=ctx.new_page();errs=[];pg.on('pageerror',lambda e:(errs.append(str(e)),print('PE',e)));pg.on('response',lambda r:print('R',r.status,r.url[-70:]) if r.status>=400 else None)
        pg.goto(url);pg.wait_for_selector('#sk');pg.wait_for_timeout(2500);pg.screenshot(path=SHOTS+'/v2-00-intro.png');ck(pg.is_visible('#st'),'intro start button');pg.click('#sk');pg.wait_for_selector('#em');pg.wait_for_timeout(600);pg.screenshot(path=SHOTS+'/v2-01-login.png');ck(pg.evaluate("localStorage.getItem('exv2.intro')")=='1','intro skip remembered')
        pg.click('[data-m=signup]');pg.fill('#em','dup@example.test');pg.fill('#pw','Pass123456');pg.click('#go');pg.wait_for_selector('[data-s]');pg.evaluate("API.logout();location.reload()");pg.wait_for_selector('#em')
        pg.click('[data-m=signup]');pg.fill('#em','dup@example.test');pg.fill('#pw','Otherpass12');pg.click('#go');pg.wait_for_function("document.querySelector('#er').textContent.includes('مسجّل مسبقًا')");ck(True,'repeated signup -> Arabic message')
        pg.click('[data-m=login]');pg.fill('#em','nobody@example.test');pg.fill('#pw','whatever123');pg.click('#go');pg.wait_for_function("document.querySelector('#er').textContent.includes('غير صحيحة')");ck(True,'invalid login Arabic message')
        pg.click('#eye');ck(pg.get_attribute('#pw','type')=='text','show password');pg.click('#fp');pg.wait_for_function("document.querySelector('#er').textContent.includes('رابط الاستعادة')");ck(True,'forgot password flow')
        pg.click('[data-m=signup]');pg.fill('#em','player1@example.test');pg.fill('#pw','Pass123456');pg.click('#go')
        pg.wait_for_selector('#n1, [data-s]');pg.locator('[data-s]').first.click() if pg.locator('[data-s]').count() else None;pg.wait_for_selector('#n1');ck(True,'server step passed (auto-select when single open server, else pick)');pg.screenshot(path=SHOTS+'/v2-02-servers.png')
        pg.wait_for_timeout(700);pg.screenshot(path=SHOTS+'/v2-03a-servers.png');pg.fill('#n1','دولة الصقر');pg.wait_for_selector('#fprev');pg.fill('#n2','الصقر');pg.fill('#n3','الملك');pg.wait_for_timeout(500);pg.screenshot(path=SHOTS+'/v2-03b-identity.png');pg.click('#nx')
        pg.wait_for_selector('#st .sc');pg.click('#st [data-v=military]');ck(pg.evaluate("window.__exv2.S.fnd.style")=='military','ruler style chosen');pg.wait_for_timeout(500);pg.screenshot(path=SHOTS+'/v2-03c-ruler.png')
        pg.wait_for_selector('#fb');pg.click('#p1 button:nth-child(3)');pg.click('#pt [data-v=cross]');pg.wait_for_timeout(1500);pg.screenshot(path=SHOTS+'/v2-03d-flag.png');pg.click('#nx')
        pg.wait_for_selector('#mp canvas');pg.wait_for_function("window.__exv2.S.fnd.sug&&window.__exv2.S.fnd.sug.length>0");pg.wait_for_timeout(800)
        ck(not pg.is_disabled('#go') and pg.evaluate("!!window.__exv2.S.fnd.cell"),'best suggested site auto-selected (found button enabled)')
        pt=pg.evaluate("(()=>{var id=window.__exv2.S.fnd.sug[0].cell_id;return[id]})()")
        xy=pg.evaluate("(id)=>{var m=window.__exv2.S.map;return m&&m.pt?m.pt(id):null}",pt[0]);pg.mouse.click(xy[0],xy[1]);pg.wait_for_timeout(500);ck(not pg.is_disabled('#go'),'enabled after selecting');pg.screenshot(path=SHOTS+'/v2-03e-land.png');ctx.set_offline(True);pg.click('#go');pg.wait_for_timeout(1200);ck(pg.inner_text('#er').strip()!='' and not pg.is_disabled('#go'),'founding offline: error shown, retry allowed');ctx.set_offline(False);pg.click('#go')
        pg.wait_for_selector('#ent');pg.wait_for_timeout(3500);pg.screenshot(path=SHOTS+'/v2-04-founded.png');pg.click('#ent');pg.wait_for_timeout(1700);pg.screenshot(path=SHOTS+'/v2-04b-transition.png')
        pg.wait_for_selector('#cv');pg.wait_for_selector('#advin');ck(pg.locator('#advin .advd i').count()==3,'advisor intro has 3 beats');pg.screenshot(path=SHOTS+'/v2-04c-advisor-intro.png')
        for _ in range(3):pg.click('#advn');pg.wait_for_timeout(250)
        pg.wait_for_timeout(600);ck(pg.locator('#advin').count()==0 and pg.evaluate("localStorage.getItem('exv2.advintro.v1')")=='1','advisor intro dismissed and saved (no repeat on resume)');pg.wait_for_selector('#adv:not([hidden])');pg.reload();pg.wait_for_selector('#cv');pg.wait_for_selector('#adv:not([hidden])');pg.wait_for_timeout(2500);ck(pg.locator('#advin').count()==0 and pg.locator('#adv .ftr .c').count()==1,'journey resumes after reload: rail kept, intro not repeated');pg.wait_for_timeout(4500);pg.screenshot(path=SHOTS+'/v2-05-city-start.png');ck('lk' in pg.get_attribute('#nav [data-t=state]','class'),'state locked during onboarding');pg.click('#nav [data-t=state]');ck(pg.evaluate('window.__exv2.S.tab')=='city','locked tab does not open');pg.click('#bn');pg.wait_for_selector('.ov');pg.screenshot(path=SHOTS+'/v2-05b-notifications.png');pg.click('#px');pg.click('.rs >> nth=0');pg.wait_for_selector('.ov');pg.screenshot(path=SHOTS+'/v2-05c-resource.png');pg.click('#rx')
        ck(pg.locator('#adv .ftr i').count()==5 and pg.locator('#adv .ftr .c').count()==1,'FTUE rail 5 steps, one current')
        s=snap(pg);ck(s['empire']['name']=='دولة الصقر','empire name from server');ck(s['protection']['state']=='active','protection active')
        ck(float(s['resources']['gold']['amount'])>=100000,'start gold from server')
        if os.environ.get('GOV_ONLY'):
            try:govtest(pg)
            except Exception as ex:
                import traceback;print('DBG',[l for l in traceback.format_exc().splitlines() if 'run.py' in l][-2:]);print('DBG nav',pg.evaluate("document.querySelector('#nav').outerHTML.slice(0,500)"));print('DBG tab',pg.evaluate('window.__exv2.S.tab'));print('DBG ov',pg.evaluate("document.querySelectorAll('.ov').length"));print('DBG errs',errs[:3]);print('DBG rpc',pg.evaluate("(async()=>{try{var r=await API.rpc('v2_gov_state');return 'ok '+Object.keys(r).join()}catch(e){return 'ERR '+(e.code||'')+' '+(e.message||JSON.stringify(e))}})()"));print('DBG toast',pg.evaluate("document.querySelector('#toast').textContent"));pg.screenshot(path='/tmp/dbg.png')
            ck(not errs,'no page errors: %s'%errs[:2]);b.close();print('v2-ui(gov): pass=%d fail=%d'%(P,F));sys.exit(1 if F else 0)
        # أول بناء: القصر
        tap(pg,'hq');pg.wait_for_timeout(500);pg.wait_for_selector('#bu');ctx.set_offline(True);pg.click('#bu');pg.wait_for_timeout(700);ck(pg.evaluate("window.__exv2.S.snap.queue.length")==0,'first build offline: nothing queued yet, no progress lost');ctx.set_offline(False);pg.wait_for_function("window.__exv2.S.snap.queue.length===1",timeout=15000);pg.wait_for_timeout(2500);ck(pg.evaluate("window.__exv2.S.snap.queue.length")==1,'build auto-retried with same key after reconnect: queued exactly once')
        pg.wait_for_timeout(3500);pg.wait_for_function("window.__exv2.sync().then(()=>window.__exv2.S.snap.buildings.find(b=>b.code==='hq').level>=2)",timeout=15000);ck(True,'hq lv2 after time')
        pg.wait_for_selector('#cq.pulse');pg.screenshot(path=SHOTS+'/v2-06-quest-ready.png');pg.click('#cq');ctx.set_offline(True);pg.click('[data-q=ftue_q1]');pg.wait_for_timeout(700);ck(pg.evaluate("!window.__exv2.S.ftue.quests.find(q=>q.code==='ftue_q1').claimed"),'reward claim offline: not claimed yet');ctx.set_offline(False);pg.wait_for_function("window.__exv2.S.ftue.quests.find(q=>q.code==='ftue_q1').claimed",timeout=15000);g0=pg.evaluate("JSON.stringify(window.__exv2.S.snap.resources)");r=pg.evaluate("window.API.rpc('v2_quest_claim',{p_code:'ftue_q1'}).then(()=>'ok',e=>'rejected')");ck(r=='rejected','duplicate reward claim rejected by server');ck(True,'q1 claimed')
        g=float(snap(pg)['resources']['gems']['amount']);ck(g>=520,'gems reward server-side %s'%g)
        tap(pg,'farm');pg.wait_for_selector('#bu');pg.click('#bu');pg.wait_for_function("window.__exv2.S.snap.queue.length===1");pg.wait_for_timeout(2500)
        pg.wait_for_function("window.__exv2.sync().then(()=>window.__exv2.S.snap.buildings.find(b=>b.code==='farm').level>=1)",timeout=15000);ck(True,'farm built')
        pg.click('#nav [data-t=state]');pg.wait_for_selector('[data-d=ftue_direction]');pg.screenshot(path=SHOTS+'/v2-07-decision.png');pg.click('[data-d=ftue_direction][data-o=industrial]')
        pg.wait_for_function("window.__exv2.S.snap.state.direction==='industrial'");ck(True,'direction applied')
        pg.click('#nav [data-t=state]');pg.wait_for_selector('.tile');pg.wait_for_timeout(700);pg.screenshot(path=SHOTS+'/v3-state.png')
        ck(pg.locator('.tile').count()==6,'six sector tiles')
        pg.click('.tile.t-prog');pg.wait_for_selector('.ov');pg.wait_for_timeout(300);pg.screenshot(path=SHOTS+'/v3-window-events.png');pg.keyboard.press('Escape')
        pg.evaluate("document.querySelectorAll('.ov').forEach(o=>o.remove())")
        pg.click('.tile.t-def');pg.wait_for_selector('#nav [data-t=def].on');ck(True,'tile def -> defense tab')
        pg.click('#nav [data-t=state]');pg.wait_for_selector('.tile');pg.click('.tile.t-dip');pg.wait_for_selector('.ov');pg.wait_for_timeout(300);pg.screenshot(path=SHOTS+'/v3-window-ally.png');pg.evaluate("document.querySelectorAll('.ov').forEach(o=>o.remove())")
        pg.set_viewport_size({'width':844,'height':390});pg.wait_for_timeout(500);pg.screenshot(path=SHOTS+'/v3-state-landscape.png');pg.click('#nav [data-t=city]');pg.wait_for_timeout(900);pg.screenshot(path=SHOTS+'/v3-city-landscape.png')
        ck(pg.evaluate("document.documentElement.scrollWidth<=innerWidth+1"),'landscape no horizontal overflow')
        pg.set_viewport_size({'width':390,'height':844});pg.wait_for_timeout(500)
        pg.click('#nav [data-t=city]');pg.click('#cq');pg.click('[data-q=ftue_q2]');pg.wait_for_selector('.ov');pg.wait_for_timeout(300);pg.screenshot(path=SHOTS+'/v2-08-achievement.png');ck(True,'celebration shown');pg.click('#okc')
        ck(snap(pg)['state']['onboarding_step']==6,'ftue step 6')
        # الحماية
        pg.click('#nav [data-t=def]');pg.wait_for_selector('#ep');ck(pg.is_disabled('#ep'),'manual end locked before readiness');pg.wait_for_selector('#army [data-tr]',timeout=8000);ck(pg.locator('#army [data-tr]').count()>=3,'army panel: trainable units from server (>=3)');pg.click('#nav [data-t=more]');pg.click('#ma');pg.wait_for_selector('#an',timeout=8000);ck(True,'alliance panel opens from server');pg.fill('#an','UiTestAlly');pg.fill('#at','UT');pg.click('#ac');pg.wait_for_selector('#lv',timeout=8000);ck(True,'alliance created via server RPC');pg.click('.ov #px');pg.click('#mk');pg.wait_for_selector('#mpst',timeout=8000);ck(True,'market panel opens from server');pg.click('.ov #px');pg.click('#mh');pg.wait_for_selector('[data-pq]',timeout=8000);ck(pg.locator('[data-pq]').count()==16,'hub: 16 periodic quests from server');pg.click('.ov #px');pg.click('#ms');pg.wait_for_selector('[data-bp]',timeout=8000);ck(pg.locator('[data-bp]').count()==10,'shop: 10 products from server (6 + advisor, skin, season pass, seasonal offer)');pg.screenshot(path=SHOTS+'/v2-10-shop.png');pg.click('[data-bp=gems_s]');pg.wait_for_selector('text=مكتمل (تجريبي)',timeout=8000);ck(True,'sandbox purchase confirmed server-side');pg.click('.ov #px');pg.click('#nav [data-t=def]');pg.wait_for_selector('#ep');pg.screenshot(path=SHOTS+'/v2-09-protection.png')
        pg.click('#nav [data-t=world]');pg.wait_for_selector('#wm canvas');pg.wait_for_timeout(1800);pg.screenshot(path=SHOTS+'/v2-10-world.png')
        pg.click('#nav [data-t=more]');pg.wait_for_selector('#ql');pg.screenshot(path=SHOTS+'/v2-11b-more-quality.png')
        q=pg.evaluate("(()=>{var o={};['low','mid','high'].forEach(k=>{City.setQuality(k);o[k]=[City.cfg.fps,City.cfg.K,City.cfg.dpr,City.cfg.ppl]});City.setQuality('auto');return o})()")
        ck(q['low'][0]==30 and q['high'][1]==2 and q['mid'][2]==1.5 and q['low'][3]<q['high'][3],'quality levels differ: %s'%q)
        # إعادة تحميل
        gold_before=snap(pg)['resources']['gold']['amount'];hq=[x for x in snap(pg)['buildings'] if x['code']=='hq'][0]['level']
        pg.reload();pg.wait_for_selector('#cv');pg.wait_for_function("window.__exv2&&window.__exv2.S.snap");s2=snap(pg)
        ck([x for x in s2['buildings'] if x['code']=='hq'][0]['level']==hq,'reload keeps hq level');ck(s2['empire']['name']=='دولة الصقر','reload keeps empire');ck(float(s2['resources']['gold']['amount'])>=float(gold_before)-1,'gold persists')
        pg.evaluate("window.API.logout()");pg.reload();pg.wait_for_selector('#em');ck(pg.evaluate("!localStorage.getItem('exv2.session')"),'logout clears session');pg.fill('#em','player1@example.test');pg.fill('#pw','Pass123456');pg.click('#go');pg.wait_for_selector('#cv',timeout=15000);pg.wait_for_function("window.__exv2&&window.__exv2.S.snap");s3=snap(pg)
        ck(s3['empire']['name']=='دولة الصقر' and [x for x in s3['buildings'] if x['code']=='hq'][0]['level']==hq,'progress kept after logout and login')
        # انقطاع
        ctx.set_offline(True);pg.evaluate("window.__exv2.sync()");pg.wait_for_function("!document.querySelector('#off').hidden",timeout=8000);ck(True,'offline banner');pg.screenshot(path=SHOTS+'/v2-11-offline.png')
        ctx.set_offline(False);pg.evaluate("window.__exv2.sync()");pg.wait_for_function("document.querySelector('#off').hidden",timeout=8000);ck(True,'reconnected banner hidden')
        # تلاعب
        r=pg.evaluate("""async()=>{var A=window.__exv2.API,o={};var q=window.__exv2.S.snap;
          try{await A.rpc('v2_build_start',{p_code:'hq',p_idem:'short'});o.noidem='ok'}catch(e){o.noidem=e.message}
          try{await A.rpc('v2_speedup',{p_queue:'00000000-0000-0000-0000-000000000000',p_minutes:99999,p_idem:'abcdefgh1234'});o.sp='ok'}catch(e){o.sp=e.message}
          try{await fetch(A.url+'/rest/v1/empire_resources',{method:'PATCH',headers:{apikey:'x','Content-Type':'application/json',Authorization:'Bearer '+A.session.access_token},body:JSON.stringify({amount:1e9})}).then(async r=>{o.patch=r.status+' '+(await r.text())})}catch(e){o.patch='err'}
          try{await A.rpc('v2_found_empire',{p_server:window.__exv2.S.snap.empire.server_id,p_name:'ثانية',p_capital:'xx',p_ruler:'yy',p_style:'economic',p_flag:{},p_emblem:{},p_colors:{},p_cell:1,p_idem:'abcdefgh9999'});o.found2='ok'}catch(e){o.found2=e.message}
          window.__exv2.S.snap.resources.gold.amount=9e9;await window.__exv2.sync();o.goldAfter=window.__exv2.S.snap.resources.gold.amount;return o}""")
        print(json.dumps(r,ensure_ascii=False))
        ck('IDEM_REQUIRED' in r['noidem'],'build without idem rejected');ck(r['sp']!='ok','speedup invalid rejected');ck(r['patch'].startswith('403') or 'permission' in r['patch'],'direct table write denied: '+r['patch'][:60]);ck(r['found2']!='ok','second empire rejected')
        ck(float(r['goldAfter'])<1e8,'client-side tamper reverted by server sync')
        govtest(pg)
        # تجاوب
        for w,h,n in [(360,640,'s'),(390,844,'m'),(768,1024,'t'),(1280,800,'d')]:
            pg.set_viewport_size({'width':w,'height':h});pg.click('#nav [data-t=city]');pg.wait_for_timeout(500)
            ov=pg.evaluate("document.documentElement.scrollWidth-window.innerWidth");ck(ov<=1,'no horizontal overflow %dx%d (%d)'%(w,h,ov));pg.screenshot(path=SHOTS+'/v2-resp-%s.png'%n)
        ck(not errs,'no page errors: %s'%errs[:2])
        b.close()
    print('v2-ui: pass=%d fail=%d'%(P,F));sys.exit(1 if F else 0)
if __name__=='__main__':main()
