process.argv[3]='lib';
const {ok,port,b,srv,db}=await import('./browser.test.mjs');
const url=`http://localhost:${port}/`;
const uid=(await db.query(`insert into auth.users(email,password) values('r@x.com','old') returning id`)).rows[0].id;
const ctx=await b.newContext({serviceWorkers:'block'});await ctx.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:`window.GAME_CONFIG={SUPABASE_URL:"http://localhost:${port}",SUPABASE_ANON_KEY:"k"};`}));
const p=await ctx.newPage();p.on('pageerror',e=>console.log('PE',e.message));p.on('console',m=>{if(!/WebSocket|DOM/.test(m.text()))console.log('C',m.text().slice(0,200))});p.on('request',r=>{if(/auth/.test(r.url()))console.log('REQ',r.method(),r.url().replace(/http:\/\/localhost:\d+/,''))});
const b64=o=>Buffer.from(JSON.stringify(o)).toString('base64url');const tok=b64({alg:'none'})+'.'+b64({sub:uid,role:'authenticated',exp:Math.floor(Date.now()/1000)+3600})+'.x';
await p.goto(url+'#access_token='+tok+'&refresh_token=r&expires_in=3600&token_type=bearer&type=recovery');await p.waitForTimeout(3000);
console.log((await p.textContent('#cloudov')).replace(/\s+/g,' ').slice(0,200));
await b.close();srv.close();process.exit(0)
