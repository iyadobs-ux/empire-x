// تحميل playwright من الحزم المحلية أو العامة، ومسار Chrome من CHROME_PATH أو المسارات المعروفة.
import {createRequire} from 'module';import {execSync} from 'child_process';import fs from 'fs';
const require=createRequire(import.meta.url);let pw;
try{pw=require('playwright')}catch(e){const g=execSync('npm root -g').toString().trim();pw=require(g+'/playwright')}
export const {chromium,devices}=pw;
export const chromePath=[process.env.CHROME_PATH,'/usr/bin/google-chrome','/opt/pw-browsers/chromium'].find(p=>p&&fs.existsSync(p)&&fs.statSync(p).isFile());
export const launch=(o={})=>chromium.launch({...(chromePath?{executablePath:chromePath}:{}),args:['--no-sandbox'],...o});
