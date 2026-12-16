#!/usr/bin/env python3
"""اختبار لوحة الإدارة فعليًا في Chromium (حساب إداري اصطناعي محلي فوق PG16 عبر الشيم). لا شبكة خارجية، لا Staging."""
import os,sys,json,urllib.request
D=os.path.dirname(__file__);sys.path.insert(0,D)
src=open(os.path.join(D,'run.py'),encoding='utf-8').read();exec(src[:src.index('def main():')])
import shim
def post(url,path,body):
    r=urllib.request.Request(url+path,data=json.dumps(body).encode(),headers={'Content-Type':'application/json','apikey':'x'});return json.loads(urllib.request.urlopen(r).read())
def main():
    setup();srv=shim.start();base='http://localhost:%d'%srv.server_port
    for em in ('admin@example.test','analyst@example.test','plain@example.test'):post(base,'/auth/v1/signup',{'email':em,'password':'Pass123456'})
    def uid(em):return sh("psql -X -qtA -d v2ui -c \"select id from auth.users where email='%s'\""%em).stdout.strip()
    ua,un,up=uid('admin@example.test'),uid('analyst@example.test'),uid('plain@example.test')
    q="insert into profiles(id) values ('%s'),('%s'),('%s') on conflict do nothing; insert into admin_members(user_id,role,mfa_required) values ('%s','super_admin',false),('%s','analyst',false);"%(ua,un,up,ua,un)
    p=sh('psql -X -q -d v2ui -c "%s"'%q);print(p.stderr.strip()[:300])
    sh("""psql -X -q -d v2ui -c "insert into servers(id,name,max_players,status) values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb','سيرفر إدارة',100,'open') on conflict do nothing" """)
    # 0014 admin_name_maps يعتمد على كتالوجات v1؛ تُنشأ هنا بهيكلها فقط ليعمل الاستدعاء كما في Staging (كان 400 بسبب غيابها محليًا)
    sh("""psql -X -q -d v2ui -c "create table if not exists game_countries(code text primary key,name_ar text,name_en text,flag text); create table if not exists stock_catalog(sym text primary key,kind text,base numeric)" """)
    _m=open(os.path.join(R,'supabase','migrations','0014_admin_fixes.sql')).read();_i=_m.index('create or replace function public.admin_name_maps');_j=_m.index('grant execute on function public.admin_name_maps')
    open('/tmp/_nm.sql','w').write(_m[_i:_j]+"grant execute on function public.admin_name_maps() to authenticated;");sh('psql -X -q -d v2ui -f /tmp/_nm.sql')
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox']);errs=[]
        def login(em,w=1280,h=800):
            ctx=b.new_context(viewport={'width':w,'height':h},locale='ar');pg=ctx.new_page();pg.on('pageerror',lambda e:errs.append(str(e)));pg.on('response',lambda r:print('R',r.status,r.url[-70:]) if r.status>=400 or '/auth/' in r.url else None);pg.on('requestfailed',lambda r:print('RF',r.url[-70:]))
            pg.goto(base+'/admin/');pg.wait_for_selector('input[type=email]',timeout=8000);pg.fill('input[type=email]',em);pg.fill('input[type=password]','Pass123456');pg.keyboard.press('Enter');return pg
        pg=login('admin@example.test');pg.wait_for_timeout(2500);pg.wait_for_selector('nav.side a[data-id=v2_an]',timeout=10000);ck(True,'admin sees v2 sections in nav')
        ids=pg.eval_on_selector_all('nav.side a','e=>e.map(x=>x.dataset.id)');ck(all(x in ids for x in ('v2_an','v2_set','v2_ev','v2_shop','v2_pl','v2_sv','v2_fl')),'all 7 v2 sections for super_admin')
        for sid in ('v2_an','v2_set','v2_ev','v2_shop','v2_pl','v2_sv','v2_fl'):
            pg.click('nav.side a[data-id=%s]'%sid);pg.wait_for_timeout(900);pg.screenshot(path=SHOTS+'/admin-%s.png'%sid)
            ck(not pg.is_visible('.state.err'),'section %s renders without error'%sid)
        pg.click('nav.side a[data-id=v2_an]');pg.wait_for_timeout(700);ck('Empires' in pg.inner_text('#app') or 'الإمبراطوريات' in pg.inner_text('#app'),'analytics shows KPIs')
        # تغيير الموسم من اللوحة
        pg.click('nav.side a[data-id=v2_set]');pg.wait_for_timeout(800);inp=pg.locator('input[aria-label="v2.season_days"]');inp.fill('45');inp.locator('xpath=following-sibling::button').click();pg.wait_for_selector('.modal textarea');pg.fill('.modal textarea','اختبار من اللوحة');pg.click('.modal .btn:not(.s)');pg.wait_for_timeout(900)
        ck(sh("psql -X -qtA -d v2ui -c \"select value from game_settings where key='v2.season_days'\"").stdout.strip()=='45','season changed from admin UI')
        ck(sh("psql -X -qtA -d v2ui -c \"select count(*) from admin_audit where action='v2.setting.set'\"").stdout.strip()=='1','audit row written')
        # حدث: مسودة ثم نشر
        pg.click('nav.side a[data-id=v2_ev]');pg.wait_for_timeout(800);pg.fill('input[placeholder="العنوان بالعربية"]','حدث اللوحة');pg.click('text=إنشاء مسودة');pg.wait_for_selector('.modal textarea');pg.fill('.modal textarea','إنشاء');pg.click('.modal .btn:not(.s)');pg.wait_for_timeout(1500)
        ck(sh("psql -X -qtA -d v2ui -c \"select count(*) from v2_events where title_ar='حدث اللوحة' and state='draft'\"").stdout.strip()=='1','event draft created from UI')
        pg.click('nav.side a[data-id=v2_ctl]');pg.wait_for_selector('input[aria-label="v2_wev_defs.boom.value"]',timeout=8000);ck(True,'control center opens')
        inp=pg.locator('input[aria-label="v2_wev_defs.boom.value"]');inp.fill('0.05');inp.locator('xpath=ancestor::div[contains(@class,"card")]').locator('button').click();pg.wait_for_selector('.modal textarea');pg.fill('.modal textarea','اختبار من مركز التحكم');pg.click('.modal .btn:not(.s)');pg.wait_for_timeout(900)
        ck(sh("psql -X -qtA -d v2ui -c \"select value from v2_wev_defs where code='boom'\"").stdout.strip()=='0.05','event def edited from control center')
        ck(sh("psql -X -qtA -d v2ui -c \"select count(*) from admin_audit where action='v2.content.set'\"").stdout.strip()=='1','content edit audited')
        inp=pg.locator('input[aria-label="v2.wev_gap_h"]');inp.fill('3');inp.locator('xpath=following-sibling::button').click();pg.wait_for_selector('.modal textarea');pg.fill('.modal textarea','اختبار حدود');pg.click('.modal .btn:not(.s)');pg.wait_for_timeout(900)
        ck(sh("psql -X -qtA -d v2ui -c \"select value from game_settings where key='v2.wev_gap_h'\"").stdout.strip()=='3','bounded setting saved')
        sh("psql -X -q -d v2ui -c \"delete from v2_wev\"");pg.locator('.card select').last.select_option('boom');pg.click('text=إطلاق حدث الآن');pg.wait_for_selector('.modal textarea');pg.fill('.modal textarea','اختبار إطلاق');pg.click('.modal .btn:not(.s)');pg.wait_for_timeout(900)
        ck(sh("psql -X -qtA -d v2ui -c \"select count(*) from v2_wev where code='boom'\"").stdout.strip()=='1','event spawned from control center')
        pg.screenshot(path=SHOTS+'/admin-control-center.png')
        pg.close()
        # محلل: لا يرى الإعدادات ولا ينشر
        pa=login('analyst@example.test');pa.wait_for_selector('nav.side a',timeout=10000);ids=pa.eval_on_selector_all('nav.side a','e=>e.map(x=>x.dataset.id)')
        ck('v2_set' not in ids and 'v2_an' in ids,'analyst: no economy settings, has analytics');pa.screenshot(path=SHOTS+'/admin-analyst.png')
        pa.goto(base+'/admin/#/v2_set');pa.wait_for_timeout(1000);ck(sh("psql -X -qtA -d v2ui -c \"select value from game_settings where key='v2.season_days'\"").stdout.strip()=='45','analyst deep link cannot change settings')
        # لاعب عادي: لا دخول
        pp=login('plain@example.test');pp.wait_for_timeout(1800);ck(pp.locator('nav.side').count()==0,'non-admin gets no admin shell');pp.screenshot(path=SHOTS+'/admin-nonadmin.png')
        pe=login('admin@example.test',390,844);pe.wait_for_selector('nav.side',timeout=10000);pe.screenshot(path=SHOTS+'/admin-mobile.png')
        ck(not errs,'no page errors: %s'%errs[:2])
        b.close()
    print('admin-ui: pass=%d fail=%d'%(P,F));sys.exit(1 if F else 0)
main()
