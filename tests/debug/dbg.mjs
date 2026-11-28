import fs from 'fs';import {JSDOM} from 'jsdom';
const html=fs.readFileSync('../deploy/public/index.html','utf8').replace(/<script src="[^"]*"><\/script>/g,'');
const d=new JSDOM(html,{runScripts:'dangerously',url:'https://x.test/'});const w=d.window;
console.log(typeof w.toast, Object.getOwnPropertyDescriptor(w,'toast'));
w.toast=t=>console.log('HOOK',t);w.eval('toast("a")');console.log('typeof via eval',w.eval('toast.toString().slice(0,40)'));
