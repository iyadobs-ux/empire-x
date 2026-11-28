#!/usr/bin/env python3
# يولّد public/config.js من متغيرات البيئة أثناء بناء Vercel. إن لم تُضبط تبقى اللعبة بوضع التجربة المحلي.
import os,json
E=os.environ.get
u=(E('NEXT_PUBLIC_SUPABASE_URL') or E('SUPABASE_URL') or '').strip()
k=(E('NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY') or E('NEXT_PUBLIC_SUPABASE_ANON_KEY') or E('SUPABASE_PUBLISHABLE_KEY') or E('SUPABASE_ANON_KEY') or '').strip()
if k.startswith('sb_secret_') or (k.count('.')==2 and '"service_role"' in __import__('base64').urlsafe_b64decode(k.split('.')[1]+'==').decode('utf8','ignore')):
    raise SystemExit('ERROR: مفتاح سري (service_role/secret) لا يجوز وضعه في الواجهة الأمامية')
if u and k:
    c={"SUPABASE_URL":u,"SUPABASE_ANON_KEY":k,"GOOGLE":os.environ.get('GOOGLE_LOGIN','false').lower()=='true'}
    t=os.environ.get('TRANSLATE_URL','').strip()
    if t:c["TRANSLATE_URL"]=t
    open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'public','config.js'),'w').write('window.GAME_CONFIG='+json.dumps(c)+';\n');print('config.js written from env')
else:print('no env vars: config.js left unchanged (local mode)')
