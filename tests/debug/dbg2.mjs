process.argv[3]='lib';
const {ok,mk,port,b,srv,db}=await import('../browser.test.mjs');
const url=`http://localhost:${port}/`;
// A) boom
const ctx=await b.newContext({viewport:{width:390,height:844}});const p=await ctx.newPage();
await p.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:'window.GAME_CONFIG={};'}));
await p.route(u=>u.pathname=='/'||u.pathname=='/index.html',async r=>{const resp=await r.fetch();let t=await resp.text();console.log('has target',t.includes('let S={res:'));t=t.replace('let S={res:','throw new Error("boom-test");let S={res:');await r.fulfill({response:resp,body:t})});
p.on('pageerror',e=>console.log('PE',e.message));
await p.goto(url);await p.waitForTimeout(5500);console.log(await p.evaluate(()=>({g:JSON.stringify(window.__guard&&{e:__guard.errs,s:__guard.started,c:__guard.cloud,sh:__guard.shown,f:__guard.fatal}),mainlen:(document.getElementById('main')||{innerText:''}).innerText.length,gp:!!document.getElementById('gpanel')})));
await b.close();srv.close();process.exit(0)
