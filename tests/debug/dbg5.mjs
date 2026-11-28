process.argv[3]='lib';
const {ok,mk,port,b,srv,db}=await import('../browser.test.mjs');
const url=`http://localhost:${port}/`;const C='#cloudov ';
const {ctx,p,errs}=await mk();p.on('console',m=>console.log('C',m.text().slice(0,150)));
await p.goto(url);await p.waitForTimeout(1200);await p.click(C+'#sw');await p.fill(C+'#em','d@x.com');await p.fill(C+'#pw','secret1');await p.fill(C+'#dn','دد');await p.click(C+'#go');await p.waitForTimeout(1200);await p.click(C+'.pick');await p.waitForTimeout(600);await p.selectOption(C+'#cs','eg');await p.click(C+'#jn');await p.waitForTimeout(3000);
await p.evaluate(()=>{S.res.gold=1e12;save()});
const before=(await db.query(`select violations from public.server_players`)).rows[0];
await p.evaluate(()=>document.getElementById('acbtn').click());await p.waitForTimeout(500);await p.click('#ac_s');await p.waitForTimeout(2000);
console.log(before,(await db.query(`select violations,state->'res'->>'gold' g,state_version from public.server_players`)).rows,errs);
await b.close();srv.close();process.exit(0)
