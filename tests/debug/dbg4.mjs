import {JSDOM} from 'jsdom';import fs from 'fs';
const html=fs.readFileSync('../deploy/public/index.html','utf8').replace('<script src="config.js"></script>','').replace('<script src="vendor/supabase.js"></script>','').replace(/<script src="(cloud|social)\.js"><\/script>/g,'').replace(/<script>if\("serviceWorker"[^]*?<\/script>/,'');
const d=new JSDOM(html,{runScripts:'dangerously',pretendToBeVisual:true,url:'https://x.test/',beforeParse(w){w.addEventListener('error',e=>console.log('ERR',e.message,e.error&&e.error.stack&&e.error.stack.split('\n').slice(0,4).join('|')))}});
setTimeout(()=>process.exit(),1500);
