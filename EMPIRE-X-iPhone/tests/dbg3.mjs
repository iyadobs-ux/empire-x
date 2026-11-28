process.argv[3]='lib';
const {ok,mk,port,b,srv,db}=await import('./browser.test.mjs');
import {createRequire} from 'module';const require=createRequire('/home/claude/w/');const {devices}=require('playwright');
const url=`http://localhost:${port}/`;const C='#cloudov ';
const ctx=await b.newContext({...devices['iPhone 13']});const p=await ctx.newPage();p.on('pageerror',e=>console.log('PE',e.message));
await p.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:'window.GAME_CONFIG={SUPABASE_URL:"http://localhost:'+port+'",SUPABASE_ANON_KEY:"anon"};'}));
await p.goto(url);await p.waitForTimeout(1200);
await p.tap(C+'#sw');await p.fill(C+'#em','a@x.com');await p.fill(C+'#pw','secret1');await p.fill(C+'#dn','لاعب');await p.tap(C+'#go');await p.waitForTimeout(1500);await p.tap(C+'.pick');await p.waitForTimeout(700);await p.selectOption(C+'#cs','jp');await p.tap(C+'#jn');await p.waitForTimeout(3500);
await p.evaluate(()=>{S.res.gold=4321;save()});await p.evaluate(()=>window.__cloudSave());
console.log(await p.evaluate(()=>S.res.gold));
await p.evaluate(()=>document.getElementById('acbtn').click());await p.waitForTimeout(600);console.log('ac_s?',!!(await p.$('#ac_s')));await p.tap('#ac_s');await p.waitForTimeout(1500);
console.log((await db.query(`select state_version v,state->'res'->>'gold' g,flagged from public.server_players`)).rows, (await db.query(`select * from public.error_log order by 1 desc limit 3`).catch(()=>({rows:[]}))).rows);
await p.evaluate(()=>localStorage.removeItem('wk2'));await p.reload();await p.waitForTimeout(3500);
console.log('after reload',await p.evaluate(()=>({g:S.res.gold,ls:(localStorage.getItem('wk2')||'').slice(0,80),cl:JSON.stringify(window.__cloud),ge:__guard.errs})));
console.log((await db.query(`select state_version v,state->'res'->>'gold' g from public.server_players`)).rows);
await b.close();srv.close();process.exit(0)
