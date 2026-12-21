#!/usr/bin/env python3
"""اختبار Playwright لشاشات 0112-0118 (مالية/بورصة/صناعة/أبحاث/تحصينات/جيش/دبلوماسية/أمن/منظمات) فوق PG16 محلي عبر الشيم."""
import sys,os,json
sys.path.insert(0,os.path.dirname(__file__))
import run
from run import sh,ck,SHOTS,shim,setup,snap,sync_playwright
def q(sql):return sh('psql -X -qtA -d v2ui -c "%s"'%sql.replace('"','\\"')).stdout.strip()
def opn(pg,mid,sel):
    pg.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})");pg.click('#nav [data-t=more]');pg.wait_for_selector('#'+mid);pg.click('#'+mid);pg.wait_for_selector(sel,state='attached',timeout=8000);pg.wait_for_timeout(250)
def closeov(pg):pg.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})")
def noof(pg,tag):
    out=[]
    for w,h in [(360,640),(390,844),(1280,800)]:
        pg.set_viewport_size({'width':w,'height':h});pg.wait_for_timeout(200);ov=pg.evaluate("Math.max(document.documentElement.scrollWidth-innerWidth,[].slice.call(document.querySelectorAll('.ov .frame')).reduce(function(m,e){return Math.max(m,e.scrollWidth-e.clientWidth)},0))");out.append(ov)
    pg.set_viewport_size({'width':390,'height':844});pg.wait_for_timeout(200);th=pg.evaluate("(function(){var t=document.querySelector('.ov .tabs2');if(!t)return 99;var b=t.querySelector('button');return Math.round(Math.min(t.getBoundingClientRect().height,b?b.getBoundingClientRect().height+8:99))})()");ck(th>=30,'%s: tabs bar not clipped (h=%s)'%(tag,th));pg.screenshot(path=SHOTS+'/v5-%s.png'%tag);ck(max(out)<=1,'%s: no horizontal overflow (%s)'%(tag,out))
def main():
    setup();srv=shim.start();url='http://127.0.0.1:%d/v2/'%srv.server_port
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox']);ctx=b.new_context(viewport={'width':390,'height':844},locale='ar');ctx.add_init_script("try{localStorage.setItem('exv2.advintro.v1','1')}catch(e){}");pg=ctx.new_page();errs=[];pg.on('pageerror',lambda e:(errs.append(str(e)),print('PE',e)))
        pg.goto(url);pg.wait_for_selector('#sk');pg.click('#sk');pg.wait_for_selector('#em');pg.click('[data-m=signup]');pg.fill('#em','p1@example.test');pg.fill('#pw','Pass123456');pg.click('#go');pg.wait_for_selector('#n1, [data-s]');pg.locator('[data-s]').first.click() if pg.locator('[data-s]').count() else None;pg.wait_for_selector('#n1');pg.wait_for_timeout(700)
        pg.fill('#n1','دولة الاختبار');pg.fill('#n2','الصقر');pg.fill('#n3','الملك');pg.click('#nx');pg.wait_for_selector('#st .sc');pg.click('#st [data-v=military]');pg.wait_for_selector('#fb');pg.click('#nx')
        pg.wait_for_selector('#mp canvas');pg.wait_for_function("window.__exv2.S.fnd.sug&&window.__exv2.S.fnd.sug.length>1");pg.wait_for_timeout(800)
        ids=pg.evaluate("window.__exv2.S.fnd.sug.map(function(x){return x.cell_id})");xy=pg.evaluate("(id)=>window.__exv2.S.map.pt(id)",ids[0]);pg.mouse.click(xy[0],xy[1]);pg.wait_for_timeout(400);pg.click('#go');pg.wait_for_selector('#ent');pg.wait_for_timeout(2500);pg.click('#ent');pg.wait_for_selector('#cv');pg.wait_for_timeout(1500)
        s=snap(pg);eid=s['empire']['id'];srvid=s['empire']['server_id']
        # دولة ثانية (مستخدم اصطناعي محلي) على نفس الخادم
        sh("""psql -X -q -d v2ui -c "insert into auth.users(id,email) values ('22222222-2222-2222-2222-222222222222','p2@example.test')" """)
        cands=[x for x in q("select id from land_cells where server_id='%s' and owner_empire_id is null and reserved_by is null order by id desc limit 60"%srvid).split() if x]
        for cid in cands:
            sh("""psql -X -q -d v2ui -c "update land_cells set reserved_by='22222222-2222-2222-2222-222222222222', reserved_until=now()+interval '1 hour' where id=%s" """%cid)
            r=sh("""psql -X -qtA -d v2ui -c "set role authenticated; select set_config('request.jwt.claim.sub','22222222-2222-2222-2222-222222222222',false); select v2_found_empire('%s','دولة الخصم','الخصم','الملك2','economic','{}'::jsonb,'{}'::jsonb,'{}'::jsonb,%s,'abcdefgh7777')" """%(srvid,cid))
            if r.returncode==0:break
        ck(r.returncode==0,'second empire seeded: '+r.stderr[:120])
        e2=q("select id from empires where name='دولة الخصم'");ck(len(e2)==36,'e2 exists')
        # تجهيز: إنهاء الحماية، موارد، مقر
        sh("""psql -X -q -d v2ui -c "update empire_state set protection_state='ended', hq_level=10; update empire_resources set amount=900000; update v2_secx set spy=3 where empire_id='%s'" """%eid)
        q("insert into v2_secx(empire_id,spy) values ('%s',3) on conflict (empire_id) do update set spy=3"%eid)
        pg.reload();pg.wait_for_selector('#cv');pg.wait_for_function("window.__exv2&&window.__exv2.S.snap");pg.wait_for_timeout(800)
        # ===== المالية =====
        opn(pg,'mfn','#gt');ck(pg.locator('#gt button').count()==4,'fin: 4 tabs');noof(pg,'fin-bank')
        pg.click('[data-rate="-0.5"]');pg.wait_for_timeout(700);ck(q("select count(*) from v2_fin")!='0','fin: state row persisted')
        pg.click('#gt [data-g=bud]');pg.wait_for_selector('#tx');ck(pg.locator('.bk').count()>=5,'fin: budget sliders');noof(pg,'fin-budget')
        pg.click('#gt [data-g=debt]');pg.wait_for_timeout(300);noof(pg,'fin-debt')
        pg.click('#gt [data-g=swf]');pg.wait_for_selector('[data-swf=in]');pg.click('[data-swf=in]');pg.wait_for_timeout(700);ck(float(q("select coalesce(swf,0) from v2_fin limit 1") or 0)>=5000,'fin: wealth fund deposit persisted');noof(pg,'fin-swf');closeov(pg)
        # ===== البورصة =====
        opn(pg,'mbs','[data-tp], [data-list], .tabs2, #px');noof(pg,'bourse');closeov(pg)
        # ===== الصناعة =====
        opn(pg,'mind','#px');noof(pg,'industry');pg.locator('[data-fac]').first.click() if pg.locator('[data-fac]').count() else None;pg.wait_for_timeout(500);closeov(pg)
        # ===== الأبحاث =====
        opn(pg,'mrs','[data-rs]');ck(pg.locator('[data-rs]').count()==8,'rsch: 8 tracks');pg.evaluate("1");q("update v2_rsch_pool set rp=100000")
        pg.click('#mrs',timeout=500) if False else None
        closeov(pg);opn(pg,'mrs','[data-rs]');pg.locator('[data-rs]').first.click();pg.wait_for_timeout(800);ck(int(q("select coalesce(sum(level),0) from v2_rsch") or 0)>=1,'rsch: upgrade persisted');noof(pg,'research');closeov(pg)
        # ===== التحصينات =====
        opn(pg,'mft','[data-ft]');ck(pg.locator('[data-ft]').count()>=3,'fort: items');pg.locator('[data-ft]').first.click();pg.wait_for_timeout(800);ck(int(q("select coalesce(sum(level),0) from v2_fort") or 0)>=1,'fort: upgrade persisted');noof(pg,'fort');closeov(pg)
        # ===== المعنويات والعمليات المشتركة =====
        opn(pg,'ma2','#px');noof(pg,'army2');closeov(pg)
        # ===== الأمن والمخابرات =====
        opn(pg,'msc','#crk');pg.click('[data-up=police]');pg.wait_for_timeout(700);ck(q("select police from v2_secx where empire_id='%s'"%eid)=='1','sec: police upgrade persisted')
        pg.click('#crk');pg.wait_for_timeout(700);ck(q("select count(*) from v2_secx where empire_id='%s' and last_crack is not null"%eid)=='1','sec: crackdown persisted')
        pg.locator('[data-rc]').first.click();pg.wait_for_timeout(900);ck(q("select count(*) from v2_ops where kind='recon'")=='1','sec: recon op recorded');noof(pg,'security')
        sh("psql -X -q -d v2ui -c \"update v2_ops set at=now()-interval '3 hours'\"");pg.locator('[data-sb]').first.click();pg.wait_for_timeout(900);ck(q("select count(*) from v2_ops where kind='sabotage'")=='1','sec: sabotage op recorded (spy lvl>=2)');closeov(pg)
        # ===== الدبلوماسية =====
        q("delete from v2_rel")
        opn(pg,'mdp','[data-tr]');pg.locator('[data-tr]').first.click();pg.wait_for_timeout(700);ck(q("select count(*) from v2_agreements where kind='trade'")=='1','dip: trade proposal persisted')
        pg.locator('[data-sc]').first.click();pg.wait_for_timeout(700);ck(q("select count(*) from v2_sanctions where active")=='1','dip: sanction persisted');ck(float(q("select score from v2_rel limit 1") or 0)<0,'dip: relations dropped after sanction');noof(pg,'diplomacy')
        pg.locator('[data-lf]').first.click();pg.wait_for_timeout(700);ck(q("select count(*) from v2_sanctions where active")=='0','dip: sanction lifted');closeov(pg)
        # ===== المنظمات =====
        opn(pg,'mog','[data-jn]');pg.locator('[data-jn=wto]').click();pg.wait_for_timeout(700);ck(q("select count(*) from v2_org_members")=='1','org: joined');pg.wait_for_selector('[data-pr]');pg.locator('[data-pr$=trade_boom]').first.click();pg.wait_for_timeout(700);ck(q("select count(*) from v2_org_motions")=='1','org: motion created');noof(pg,'orgs');closeov(pg)
        # ===== إجراءات البورصة من الواجهة =====
        opn(pg,'mbs','[data-buy]');g0=float(q("select amount from empire_resources where res_code='gold' and empire_id='%s'"%eid))
        pg.locator('[data-buy]').first.click();pg.wait_for_timeout(900);ck(q("select coalesce(sum(qty),0) from v2_stk_hold where empire_id='%s'"%eid)!='0','bourse: buy persisted');ck(float(q("select amount from empire_resources where res_code='gold' and empire_id='%s'"%eid))<g0,'bourse: gold deducted')
        pg.wait_for_selector('[data-sell]');pg.locator('[data-sell]').first.click();pg.wait_for_timeout(900);ck(q("select coalesce(sum(qty),0) from v2_stk_hold where empire_id='%s'"%eid) in ('0',''),'bourse: sell persisted')
        pg.click('#gt [data-g=rsv]');pg.wait_for_selector('[data-rin]');pg.locator('[data-rin]').first.click();pg.wait_for_timeout(900);ck(q("select count(*) from v2_rsv where empire_id='%s' and amount>0"%eid)!='0','bourse: reserve deposit persisted');closeov(pg)
        # ===== إجراءات الصناعة =====
        opn(pg,'mind','[data-fac]');pg.locator('[data-fac]:not([disabled])').first.click();pg.wait_for_timeout(900);ck(int(q("select coalesce(sum(level),0) from v2_factories where empire_id='%s'"%eid) or 0)>=1,'industry: factory upgrade persisted')
        pg.click('#gt [data-g=inf]');pg.wait_for_selector('[data-inf]');pg.locator('[data-inf]:not([disabled])').first.click();pg.wait_for_timeout(900);ck(int(q("select coalesce(sum(level),0) from v2_infra where empire_id='%s'"%eid) or 0)>=1,'industry: infrastructure upgrade persisted')
        pg.click('#gt [data-g=prj]');pg.wait_for_selector('[data-prj]');pg.locator('[data-prj]:not([disabled])').first.click();pg.wait_for_timeout(900);ck(int(q("select count(*) from v2_projects where empire_id='%s'"%eid) or 0)>=1,'industry: project started & persisted');closeov(pg)
        # ===== إجراءات الجيش: تدريب + عمليات مشتركة =====
        sh("""psql -X -q -d v2ui -c "update buildings set level=8 where code='barracks' and empire_id='%s'" """%eid)
        pg.click('#nav [data-t=def]');pg.wait_for_selector('#army [data-tr]',timeout=8000);t0=int(q("select coalesce(sum(n),0) from v2_train_queue where empire_id='%s'"%eid) or 0)+int(q("select coalesce(sum(n),0) from v2_troops where empire_id='%s'"%eid) or 0)
        pg.locator('#army [data-tr]').first.click();pg.wait_for_timeout(1000);t1=int(q("select coalesce(sum(n),0) from v2_train_queue where empire_id='%s'"%eid) or 0)+int(q("select coalesce(sum(n),0) from v2_troops where empire_id='%s'"%eid) or 0);ck(t1>t0,'army: training persisted (%d->%d) toast=%s'%(t0,t1,pg.inner_text('#toast')))
        pg.wait_for_timeout(400);n_t=pg.locator('#army .tgc').count()
        if n_t:
            pg.click('#army [data-dep="50"]');pg.wait_for_timeout(500);ck(pg.get_attribute('#army [data-dep="50"]','aria-pressed')=='true','deploy 50% selected');ck(pg.locator('#army .tgc .bst').count()==1,'one best-target badge');ck(pg.locator('#army .tgc .tgb u').count()==n_t,'odds bar per target');ck(pg.locator('#army .blip').count()==n_t,'radar blip per target');pg.locator('#army .blip').first.click();pg.wait_for_timeout(500);ck(pg.locator('#army .tgc.flash').count()==1,'blip click highlights its card')
        else:ck(True,'no targets in seed (deploy test skipped)')
        pg.evaluate("document.getElementById('adv')&&document.getElementById('adv').setAttribute('data-mood','alert')");ck(pg.evaluate("!document.getElementById('adv')||getComputedStyle(document.querySelector('#adv .exA')).display==='block'"),'advisor alert expression shown')
        sh("""psql -X -q -d v2ui -c "insert into v2_troops(empire_id,code,n) values ('%s','infantry',400) on conflict (empire_id,code) do update set n=400; insert into v2_alliances(id,server_id,name,tag,owner_empire) select '99999999-9999-9999-9999-999999999999',server_id,'تحالف','TT','%s' from empires where id='%s' on conflict do nothing; insert into v2_alliance_members(alliance_id,empire_id) values ('99999999-9999-9999-9999-999999999999','%s'),('99999999-9999-9999-9999-999999999999','%s') on conflict do nothing" """%(eid,eid,eid,eid,e2))
        # عدادات المتجر من الخادم: شراء تجريبي ثم مطابقة العداد المعروض لقيم v2_purchase_history
        sh("""psql -X -q -d v2ui -c "insert into game_settings(key,value) values ('v2.spend_cap_sar_daily','123') on conflict (key) do update set value=excluded.value" """)
        pg.evaluate("window.__exv2.API.rpc('v2_purchase_start',{p_product:(window.__exv2.API.rpc('v2_shop_list').then(function(){return null})&&'gems_s'),p_idem:'ui-spend-0001'}).catch(function(){})")
        pg.evaluate("window.__exv2.openShop()");pg.wait_for_selector('#spn',timeout=5000)
        hh=pg.evaluate("window.__exv2.API.rpc('v2_purchase_history')");txt=pg.inner_text('#spn').replace('\u200e','').replace('\u200f','').replace(',','')
        ck(str(int(hh['cap_day'])) in txt and '123' in txt,'shop: daily cap meter equals server setting (123)')
        ck(str(int(hh['spent_day'])) in txt,'shop: spent meter equals server value');closeov(pg)
        sh("""psql -X -q -d v2ui -c "delete from game_settings where key='v2.spend_cap_sar_daily'" """)
        # إشعار مغادرة التحالف يعكس العلم الفعلي (بلا ادعاء حماية غير مفعّلة)
        def lvtxt():
            pg.evaluate("window.__exv2.openAlly()");pg.wait_for_selector('#lv',timeout=5000);pg.click('#lv');pg.wait_for_timeout(200);x=pg.inner_text('#lv');closeov(pg);return x
        sh("""psql -X -q -d v2ui -c "delete from game_settings where key in ('v2.guard_ally_cooldown_on','v2.guard_ally_cooldown_h')" """)
        x0=lvtxt();ck('72' not in x0,'ally leave notice: no 72h claim while flag off')
        sh("""psql -X -q -d v2ui -c "insert into game_settings(key,value) values ('v2.guard_ally_cooldown_on','1'),('v2.guard_ally_cooldown_h','72') on conflict (key) do update set value=excluded.value" """)
        x1=lvtxt();ck('72' in x1,'ally leave notice: shows 72h when flag on')
        sh("""psql -X -q -d v2ui -c "update game_settings set value='0' where key='v2.guard_ally_cooldown_on'" """)
        opn(pg,'ma2','#px');pg.locator('[data-pl]').first.click();pg.wait_for_timeout(1000);ck(q("select count(*) from v2_joint")!='0','army: joint pledge persisted');pg.wait_for_selector('[data-wd]',timeout=5000);pg.locator('[data-wd]').first.click();pg.wait_for_timeout(900);ck(True,'army: withdraw clicked');closeov(pg)
        # ===== التصنيفات / السياحة / الدوري =====
        opn(pg,'mrk','#gt');ck(pg.locator('#gt button').count()==5,'rank: 5 categories');ck(pg.locator('.ov .pd,.ov .rkr,.ov .row').count()>=3,'rank: rows from server')
        for c in ['mil','eco','pol','ind','tech']:
            if c!='mil':pg.click('#gt [data-g=%s]'%c);pg.wait_for_function("document.querySelector('#gt [data-g=%s].on')"%c);pg.wait_for_timeout(300)
            r=pg.evaluate("(c)=>window.__exv2.API.rpc('v2_rank_state',{p_cat:c}).then(function(st){var pd=[].slice.call(document.querySelectorAll('.ov .pd')),by={};pd.forEach(function(e){by[e.className.match(/p(\\d)/)[1]]=[e.querySelector('b').textContent,e.querySelector('small').textContent.replace(/[^0-9]/g,'')]});var rk=[].slice.call(document.querySelectorAll('.ov .rkr')).map(function(e){return[e.querySelector('.sp').textContent.trim(),e.querySelector('b').textContent.replace(/[^0-9]/g,'')]});return{top:st.top.map(function(x){return[x.name,String(Math.round(x.score)),!!x.me]}),by:by,rk:rk,me:st.me,total:st.total,txt:document.querySelector('.ov').innerText}})",c)
            top=r['top'];ok=True
            for i in range(min(3,len(top))):
                p=r['by'].get(str(i+1));ok=ok and p is not None and p[0].strip()==top[i][0].strip() and p[1]==top[i][1].replace(',','')
            ck(ok,'rank %s: podium names+scores match server order'%c)
            rest=top[3:];ck(len(r['rk'])>=len(rest) and all(r['rk'][i][0].endswith(rest[i][0].strip()) and r['rk'][i][1]==rest[i][1] for i in range(len(rest))),'rank %s: rows 4+ match server order/scores'%c)
            ck(('#'+str(r['me']['rank']) in r['txt'].replace(' ','')) or str(r['me']['rank']) in r['txt'],'rank %s: my rank shown'%c)
            if any(x[2] for x in top):ck(pg.locator('.ov .pd.me,.ov .rkr.me').count()>=1,'rank %s: my row highlighted'%c)
        for c in ['eco','pol','ind','tech']:
            pg.click('#gt [data-g=%s]'%c);pg.wait_for_function("document.querySelector('#gt [data-g=%s].on')"%c);ck('#' in pg.inner_text('.ov'),'rank %s shows ranks'%c)
        noof(pg,'rank');closeov(pg)
        for w,ap,dp in ((True,1200,800),(False,500,1500)):
            pg.evaluate("(a)=>window.__exv2.battleReport({win:a[0],att_power:a[1],def_power:a[2],loot:a[0]?{gold:555}:{},att_loss:{infantry:3},def_loss:{archer:9}},'خصم')",[w,ap,dp]);pg.wait_for_timeout(1400)
            r=pg.evaluate("({cls:document.querySelector('.brp').className,w:document.querySelector('.bbar i').style.width,t:document.querySelector('.brp').innerText})")
            ck(('win' in r['cls'].split()) if w else ('lose' in r['cls'].split()),'battle report %s banner'%('win' if w else 'loss'));ck(r['w']==('60%' if w else '25%'),'battle report power bar %s'%r['w'])
            ck('3' in r['t'] and '9' in r['t'] and (('555' in r['t']) if w else True),'battle report loot/losses shown');pg.click('#brx');ck(pg.locator('.brp').count()==0,'battle report closes')
        pg.click('#hud .pcard');pg.wait_for_selector('.pfk',timeout=6000);pg.wait_for_timeout(500)
        rr=pg.evaluate("Promise.all(['mil','eco','pol','ind','tech'].map(function(c){return window.__exv2.API.rpc('v2_rank_state',{p_cat:c})})).then(function(a){return{srv:a.map(function(x){return String(x.me.rank)+'/'+String(x.total)}),dom:[].slice.call(document.querySelectorAll('.pfk')).map(function(e){return e.querySelector('b').textContent.replace('#','')+'/'+e.querySelector('small').textContent.split('/')[1].trim()}),name:document.querySelector('.pfn').textContent}})")
        ck(rr['dom']==rr['srv'],'profile: 5 ranks match server (%s)'%rr['dom']);ck(len(rr['name'])>0,'profile: name shown');closeov(pg)
        opn(pg,'mtr','[data-lm]');rp0=float(q("select coalesce((select rep from v2_rep where empire_id='%s'),50)"%eid));pg.locator('[data-lm]:not([disabled])').first.click();pg.wait_for_timeout(900);ck(int(q("select coalesce(sum(level),0) from v2_lm where empire_id='%s'"%eid) or 0)==1,'tour: landmark upgrade persisted');ck(float(q("select rep from v2_rep where empire_id='%s'"%eid))>rp0,'tour: reputation rose')
        sh("psql -X -q -d v2ui -c \"update v2_tour set last_claim=now()-interval '6 hours' where empire_id='%s'\""%eid);sh("psql -X -q -d v2ui -c \"update empire_resources set amount=1000 where res_code='gold' and empire_id='%s'\""%eid);closeov(pg);opn(pg,'mtr','#tcl');g0=float(q("select amount from empire_resources where res_code='gold' and empire_id='%s'"%eid));pg.click('#tcl:not([disabled])');pg.wait_for_timeout(900);ck(float(q("select amount from empire_resources where res_code='gold' and empire_id='%s'"%eid))>g0+10,'tour: claim added gold');noof(pg,'tour');closeov(pg);sh("psql -X -q -d v2ui -c \"update empire_resources set amount=500000 where res_code='gold' and empire_id='%s'\""%eid)
        opn(pg,'msp','[data-sp]');pg.locator('[data-su=stadium]').click();pg.wait_for_timeout(900);ck(q("select stadium from v2_sport where empire_id='%s'"%eid)=='1','sport: stadium upgrade persisted')
        pg.locator('[data-sp]').first.click();pg.wait_for_timeout(1000);ck(q("select count(*) from v2_sport_log")=='1','sport: match recorded');ck(int(q("select coalesce(sum(pts),0) from v2_sport_pts") or 0) in (0,3),'sport: league points');noof(pg,'sport');closeov(pg)
        # ===== أثر المعركة على السمعة والعلاقات (قاعدة حقيقية) =====
        sh("psql -X -q -d v2ui -c \"update empire_state set protection_state='ended'; delete from v2_rep; delete from v2_rel; insert into v2_battles(server_id,attacker,defender,att_power,def_power,win) select server_id,'%s','%s',100,50,true from empires where id='%s'\" 2>&1"%(eid,e2,eid))
        ck(float(q("select rep from v2_rep where empire_id='%s'"%eid) or 50)==48,'battle: attacker rep -2');ck(float(q("select rep from v2_rep where empire_id='%s'"%e2) or 50)==51,'battle: defender rep +1');ck(float(q("select score from v2_rel limit 1") or 0)==-25,'battle: relations -25')
        opn(pg,'mdp','[data-tr]');ck('48' in pg.inner_text('.ov'),'battle: UI shows reputation 48');closeov(pg)
        # ===== 0120: أحداث/إنجازات/مواسم/تنبيهات =====
        sh("psql -X -q -d v2ui -c \"delete from v2_wev; delete from v2_effect_instances where source like 'wev%%'; update empire_resources set amount=300000 where res_code='gold'; insert into v2_sport_log(a,b,win,sa,sb) select '%s','%s',true,1,0 from generate_series(1,2)\""%(eid,e2))
        sh("psql -X -q -d v2ui -c \"select v2_wev_spawn((select server_id from empires where id='%s'),'harvest')\""%eid)
        try:opn(pg,'mwe','#wr')
        except Exception:print('DUMP',pg.evaluate("API.rpc('v2_wev_state').then(function(r){return JSON.stringify(r).slice(0,300)},function(e){return 'ERR '+(e.message||JSON.stringify(e))})"));raise
        noof(pg,'wev');pg.click('#wr');pg.wait_for_timeout(1000);ck(q("select count(*) from v2_wev_resp")=='1','wev: respond recorded');ck('تمت الاستجابة' in pg.inner_text('.ov'),'wev: UI shows responded');closeov(pg)
        opn(pg,'mac','[data-ac]');noof(pg,'ach');pg.locator('[data-ac=champion]').click();pg.wait_for_timeout(1000);ck(q("select count(*) from v2_ach where code='champion'")=='1','ach: claimed');closeov(pg)
        sh("psql -X -q -d v2ui -c \"update game_settings set value=\'1\' where key=\'v2.season_min_empires\'; update empires set created_at=now()-interval '120 days'; update servers set created_at=now()-interval '100 days' where id=(select server_id from empires where id='%s')\""%eid)
        opn(pg,'msn','#px');pg.wait_for_timeout(500);ck(int(q("select count(*) from v2_season_awards"))>0,'season: awards issued');noof(pg,'season');closeov(pg)
        pg.click('#nav [data-t=more]') if False else None
        pg.evaluate("document.querySelectorAll('.ov').forEach(function(x){x.remove()})")
        pg.click('#bn');pg.wait_for_selector('#alr',timeout=8000);ck(pg.locator('[data-go]').count()>0,'alerts: shown with actions');pg.locator('[data-go]').first.click();pg.wait_for_timeout(600);closeov(pg)
        # ===== 0121: أصدقاء/محادثات/تفضيلات/متجر =====
        opn(pg,'mfr','#sct');noof(pg,'social');pg.click('[data-st=search]');pg.wait_for_selector('#sg')
        pg.fill('#sq','p2');pg.click('#sg');pg.wait_for_selector('[data-ad]',timeout=8000);pg.click('[data-ad]');pg.wait_for_timeout(800)
        ck(q("select count(*) from friendships")=='1','social: friend request stored')
        sh("psql -X -q -d v2ui -c \"update friendships set status='accepted'\"")
        pg.click('[data-st=friends]');pg.wait_for_selector('[data-dm]',timeout=8000);pg.click('[data-dm]');pg.wait_for_selector('#cd',timeout=8000)
        pg.fill('#cm','مرحبا صديقي');pg.click('#cd');pg.wait_for_timeout(1000);ck(q("select count(*) from messages where channel like 'dm:%'")=='1','social: DM sent');ck('مرحبا صديقي' in pg.inner_text('.ov'),'social: DM shown')
        pg.click('[data-bl]');pg.wait_for_selector('[data-ub]',timeout=8000);ck(q("select count(*) from blocks")=='1','social: block stored');pg.click('[data-ub]');pg.wait_for_timeout(600);ck(q("select count(*) from blocks")=='0','social: unblock')
        pg.click('[data-st=pub]');pg.wait_for_selector('#cs',timeout=8000);pg.fill('#cm','أهلا بالجميع');pg.click('#cs');pg.wait_for_timeout(900);ck('أهلا بالجميع' in pg.inner_text('.ov'),'social: public chat');closeov(pg)
        pg.click('#nav [data-t=more]');pg.click('#sn');pg.wait_for_timeout(1200);ck(q("select prefs->>'sound' from v2_prefs")in('false','true'),'prefs: synced to server')
        opn(pg,'mfr','#sct');closeov(pg)
        # ===== 0122: قرارات/تفويض/أعمال/اقتصاد =====
        sh("psql -X -q -d v2ui -c \"update empire_resources set amount=500000 where res_code='gold'; update empire_state set satisfaction=70\"")
        opn(pg,'mdc','[data-dc]');noof(pg,'dec');ck('الفعالية' in pg.inner_text('.ov'),'dec: multiplier shown')
        n0=int(q("select count(*) from v2_decision_log"));pg.locator('[data-dc]:not([disabled])').first.click();pg.wait_for_timeout(1200)
        ck(int(q("select count(*) from v2_decision_log"))==n0+1,'dec: decision executed')
        pg.click('[data-dt=dg]');pg.wait_for_selector('[data-dg]',timeout=8000);ck(pg.locator('[data-dg]').count()>=8,'dec: 8 ministries listed')
        sh("psql -X -q -d v2ui -c \"update v2_cabinet set loy=80,comp=70\"")
        pg.locator('[data-dg]').first.click();pg.wait_for_timeout(1000);ck(int(q("select count(*) from v2_deleg"))==1,'deleg: enabled');closeov(pg)
        opn(pg,'mbz','[data-bz]');noof(pg,'biz');pg.locator('[data-bz]:not([disabled])').first.click();pg.wait_for_timeout(1000)
        ck(int(q("select coalesce(sum(level),0) from v2_biz"))>=1,'biz: upgraded');closeov(pg)
        opn(pg,'mec','.ov .frame');noof(pg,'econ');ck('سوق الخادم' in pg.inner_text('.ov'),'econ: market shown');closeov(pg)
        ck(not errs,'no page errors: %s'%errs[:2]);b.close()
    print('v2-ui2: pass=%d fail=%d'%(run.P,run.F));sys.exit(1 if run.F else 0)
if __name__=='__main__':main()
