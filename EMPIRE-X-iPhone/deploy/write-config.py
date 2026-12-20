#!/usr/bin/env python3
# يولّد public/config.js أثناء بناء Vercel مع ربط صارم للبيئة:
#  - Production يستخدم مشروع الإنتاج فقط، وPreview/Development لا يجوز أن تشير إلى قاعدة الإنتاج أبدًا.
#  - إن غابت المتغيرات: Production يعود لإعدادات الإنتاج المعتمدة (config.production.js)، وPreview/Development إلى Staging (config.staging.js)؛ أي بناء آخر يُكتب له إعداد فارغ.
import os,json,re,base64
E=os.environ.get
HERE=os.path.dirname(os.path.abspath(__file__))
PRODREF='rjkytwrgtxrnpwkalfyv';STGREF='mcsnjftcjagrlfnwxlqs'
VE=(E('VERCEL_ENV') or '').strip().lower()   # production | preview | development | ''
u=(E('NEXT_PUBLIC_SUPABASE_URL') or E('SUPABASE_URL') or '').strip()
k=(E('NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY') or E('NEXT_PUBLIC_SUPABASE_ANON_KEY') or E('SUPABASE_PUBLISHABLE_KEY') or E('SUPABASE_ANON_KEY') or '').strip()
def ref(x):
    m=re.match(r'https?://([a-z0-9]+)\.supabase\.co',x or '');return m.group(1) if m else ''
if k.startswith('sb_secret_') or (k.count('.')==2 and '"service_role"' in base64.urlsafe_b64decode(k.split('.')[1]+'==').decode('utf8','ignore')):
    raise SystemExit('ERROR: مفتاح سري (service_role/secret) لا يجوز وضعه في الواجهة الأمامية')
src='env'
if not (u and k):
    if VE=='production':
        t=open(os.path.join(HERE,'config.production.js'),encoding='utf-8').read()
        mu=re.search(r'SUPABASE_URL:"([^"]+)"',t);mk=re.search(r'SUPABASE_ANON_KEY:"([^"]+)"',t)
        u=mu.group(1) if mu else '';k=mk.group(1) if mk else '';src='config.production.js'
    elif VE in('preview','development'):
        # معاينات الفروع بلا متغيرات (مثل متغيرات مقيّدة بفروع معينة): تُربط بـStaging فقط، وليس بالإنتاج أبدًا
        t=open(os.path.join(HERE,'config.staging.js'),encoding='utf-8').read()
        mu=re.search(r'SUPABASE_URL:"([^"]+)"',t);mk=re.search(r'SUPABASE_ANON_KEY:"([^"]+)"',t)
        u=mu.group(1) if mu else '';k=mk.group(1) if mk else '';src='config.staging.js'
        if ref(u)!=STGREF:raise SystemExit('ERROR: config.staging.js لا يشير إلى مشروع Staging')
    else:
        u=k=''
r=ref(u)
if VE in('preview','development') and r==PRODREF:
    raise SystemExit('ERROR: بيئة %s تشير إلى قاعدة الإنتاج (%s…). اضبط متغيرات Vercel لهذه البيئة على مشروع Staging.'%(VE,PRODREF[:4]))
if VE in('preview','development') and u and (r!=STGREF or not re.match(r'^https://'+STGREF+r'\.supabase\.co/?$',u)):
    raise SystemExit('ERROR: بيئة %s لا تقبل إلا مشروع Staging (%s) بالتطابق التام؛ وُجد ref=%r'%(VE,STGREF,r))
if PRODREF in (u or '') and VE!='production':
    raise SystemExit('ERROR: رابط يحتوي مرجع الإنتاج خارج بيئة Production')
if VE=='production' and r and r!=PRODREF:
    raise SystemExit('ERROR: بيئة Production تشير إلى مشروع غير الإنتاج (%s…). صحّح متغيرات Production.'%r[:4])
out=os.path.join(HERE,'public','config.js')
if u and k:
    env=(E('APP_ENV') or ('production' if VE=='production' else 'staging')).strip().lower()
    c={"SUPABASE_URL":u,"SUPABASE_ANON_KEY":k,"GOOGLE":E('GOOGLE_LOGIN','false').lower()=='true',"ENV":env}
    t=E('TRANSLATE_URL','').strip()
    if t:c["TRANSLATE_URL"]=t
    open(out,'w',encoding='utf-8').write('window.GAME_CONFIG='+json.dumps(c)+';\n');print('config.js written (%s) env=%s project=%s…'%(src,env,r[:4]))
else:
    open(out,'w',encoding='utf-8').write('window.GAME_CONFIG={};\n');print('no config for VERCEL_ENV=%r: empty config (game stops safely on hosted domains)'%VE)
