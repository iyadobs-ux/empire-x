#!/usr/bin/env python3
"""Production connection diagnostic for prod-backup. Prints NO secret: never the password, never the full URL.
Stages: secrets passing -> parse (incl. invisible/non-ASCII chars) -> project/target guard -> DNS -> TCP -> TLS
        -> authentication (separate parameters + private pgpass, raw server message shown) -> permissions.
On success writes $RUNNER_TEMP/pg/{env,pgpass} for snapshot_dump.sh (connection by parameters, not URI).
Exit 0 = ready to back up; non-zero = stage that failed (documented in the summary)."""
import os,sys,re,socket,ssl,struct,subprocess,time,unicodedata,urllib.parse as U,json
REF=os.environ.get('PRODREF','rjkytwrgtxrnpwkalfyv'); STAGING=os.environ.get('STAGINGREF','mcsnjftcjagrlfnwxlqs')
TMP=os.environ.get('RUNNER_TEMP') or os.environ.get('TMPDIR','/tmp'); PGBIN=os.environ.get('PGBIN','/usr/lib/postgresql/17/bin')
TEST=os.environ.get('BACKUP_TEST_MODE')=='1'      # local tests only: allows localhost; never set by the workflow
RETRY_WAIT=int(os.environ.get('AUTH_RETRY_WAIT','150'))
lines=[]; summary=[]
def out(s): print(s,flush=True); lines.append(s)
def stage(name,ok,detail='',hint=''):
    mark='✅' if ok is True else ('⚠️' if ok is None else '❌')
    out(f"{mark} [{name}] {detail}"+(f"\n   ↳ {hint}" if hint else '')); summary.append((mark,name,detail,hint))
def finish(code,verdict):
    out('\nالنتيجة: '+verdict)
    p=os.environ.get('GITHUB_STEP_SUMMARY')
    if p:
        with open(p,'a',encoding='utf-8') as f:
            f.write('### فحص اتصال قاعدة الإنتاج\n\n| | المرحلة | التفاصيل |\n|---|---|---|\n')
            for m,n,d,h in summary: f.write(f"| {m} | {n} | {d}{(' — '+h) if h else ''} |\n")
            f.write(f"\n**النتيجة:** {verdict}\n")
    sys.exit(code)
def mask(v):
    if v and not TEST: print('::add-mask::'+v,flush=True)
INVIS=re.compile('[ ­؜᠎​-‏ -  -⁯﻿]')
def charreport(s):
    """classes only, never the characters themselves"""
    inv=len(INVIS.findall(s)); nonascii=sum(1 for c in s if ord(c)>126 and not INVIS.match(c)); ctrl=sum(1 for c in s if ord(c)<32 or ord(c)==127); ws=sum(1 for c in s if c==' ')
    return inv,nonascii,ctrl,ws
# ---------- 1) secrets passing
raw=os.environ.get('PROD_DB_URL',''); pw_sep=os.environ.get('PROD_DB_PASSWORD','')
stage('تمرير الأسرار', bool(raw), 'PROD_DB_URL '+('موجود' if raw else 'فارغ')+' • PROD_DB_PASSWORD '+('موجود (سيُستخدم بدل كلمة مرور الرابط)' if pw_sep else 'غير مضبوط (تُستخدم كلمة مرور الرابط)'),
      '' if raw else 'السر غير متاح لهذه المهمة: تأكد أنه في Environment «production-backup» (أسرار البيئة تتقدّم على أسرار المستودع بنفس الاسم)')
if not raw: finish(10,'الأسرار لا تصل إلى المهمة')
# ---------- 2) parse
inv,na,ctrl,ws=charreport(raw)
stage('محارف مخفية في الرابط', inv==0 and ctrl==0, f'مخفية/اتجاه={inv} • تحكّم/أسطر={ctrl} • غير ASCII={na} • مسافات={ws}',
      '' if inv==0 and ctrl==0 else 'يوجد محرف غير مرئي (شائع عند النسخ من جوال بالعربية: علامات اتجاه U+200E/U+200F أو مسافة غير منكسرة). أعد كتابة السر يدويًا أو استخدم PROD_DB_PASSWORD')
s=raw.strip()
if 'YOUR-PASSWORD' in s.upper() or re.search(r':\[[^\]@]*\]@',s):
    stage('كلمة المرور (فحص شكلي فقط)',False,'الرابط ما زال يحتوي قالب [YOUR-PASSWORD] أو كلمة مرور بين أقواس [ ]','ضع كلمة المرور الفعلية مكان [YOUR-PASSWORD] بلا أقواس — أو ضعها وحدها في السر PROD_DB_PASSWORD')
    if not pw_sep: finish(21,'قالب كلمة المرور لم يُستبدل — لم تتم محاولة الاتصال')
    s=re.sub(r':\[[^\]@]*\]@',':x@',s)
try:
    p=U.urlsplit(s); user=U.unquote(p.username or ''); pw=U.unquote(p.password or ''); host=p.hostname or ''; port=p.port or 5432; db=(p.path or '/').lstrip('/') or 'postgres'
except Exception as e:
    stage('تحليل الرابط',False,'تعذّر تحليل الرابط: '+type(e).__name__,'انسخ رابط Session pooler من Supabase ← Connect كما هو'); finish(20,'رابط غير صالح')
if pw_sep: pw=pw_sep
mask(pw); mask(U.quote(pw,safe=''))   # the full secret is already masked by GitHub; never echo the URL
stage('تحليل الرابط', p.scheme in('postgresql','postgres') and bool(host) and bool(user), f'المخطط={p.scheme or "-"} • المستخدم={"postgres."+REF if user=="postgres."+REF else ("postgres.<غير معروف>" if user.startswith("postgres.") else "صيغة أخرى")} • المنفذ={port} • القاعدة={db}')
pinv,pna,pctrl,pws=charreport(pw)
pw_ok=bool(pw) and pinv==0 and pctrl==0 and 'YOUR-PASSWORD' not in pw.upper() and not (pw.startswith('[') or pw.endswith(']'))
stage('كلمة المرور (فحص شكلي فقط)', pw_ok, f'موجودة={"نعم" if pw else "لا"} • مخفية/اتجاه={pinv} • تحكّم={pctrl} • غير ASCII={pna} • مسافات={pws} • قوالب [ ]={"نعم" if ("[" in pw or "]" in pw) else "لا"}',
      '' if pw_ok else 'كلمة المرور تحتوي محارف لا تُرى أو بقايا قالب. أعد إدخالها يدويًا (يفضَّل حروفًا وأرقامًا) — أو ضعها وحدها في السر PROD_DB_PASSWORD')
if pna and pw_ok: stage('كلمة المرور غير ASCII',None,f'{pna} محرف غير لاتيني','مقبول تقنيًا لكن لوحة الجوال قد تُدخل شكلًا مختلفًا للحرف؛ يفضَّل حروف وأرقام لاتينية')
# ---------- 3) target guard
if REF not in user and not TEST: stage('المشروع المستهدف',False,'المستخدم لا يخص مشروع الإنتاج','الرابط يجب أن يكون لمشروع الإنتاج فقط'); finish(30,'مشروع غير مصرّح به')
if STAGING in s: stage('المشروع المستهدف',False,'الرابط يشير إلى Staging','النسخ لهذا السير للإنتاج فقط'); finish(30,'مشروع غير مصرّح به')
pool=host.endswith('.pooler.supabase.com'); direct=host==f'db.{REF}.supabase.co'
if not (pool or direct or TEST): stage('المشروع المستهدف',False,'الخادم ليس Supabase pooler ولا اتصالًا مباشرًا للمشروع'); finish(30,'خادم غير مصرّح به')
stage('المشروع المستهدف',True,f'مشروع الإنتاج ({REF[:4]}…) • النوع={"Session pooler" if pool and port==5432 else ("Transaction pooler" if pool else ("اتصال مباشر" if direct else "اختبار محلي"))}')
if pool and port==6543: stage('نوع الاتصال',False,'Transaction pooler (6543) لا يدعم اللقطة المشتركة','استخدم Session pooler (5432)'); finish(31,'منفذ غير مناسب')
if pw_ok is False: finish(21,'شكل كلمة المرور غير صالح (انظر أعلاه) — لم تتم محاولة الاتصال تفاديًا لحظر الـpooler بعد محاولات فاشلة')
# ---------- 4) DNS
try:
    infos=socket.getaddrinfo(host,port,proto=socket.IPPROTO_TCP); v4=sorted({i[4][0] for i in infos if i[0]==socket.AF_INET}); v6=sorted({i[4][0] for i in infos if i[0]==socket.AF_INET6})
    stage('DNS',bool(v4) or bool(v6),f'IPv4={len(v4)} • IPv6={len(v6)}', 'الاتصال المباشر في الخطة المجانية IPv6 فقط و GitHub Actions يدعم IPv4 فقط: استخدم Session pooler' if direct and not v4 else '')
    if direct and not v4: finish(40,'الاتصال المباشر غير ممكن من GitHub Actions (IPv6 فقط)')
except socket.gaierror as e:
    stage('DNS',False,'تعذّر حل اسم الخادم ('+str(e.errno)+')','تحقق من اسم الخادم (المنطقة aws-0/aws-1-<region>) كما في Supabase ← Connect'); finish(40,'مشكلة DNS')
# ---------- 5) TCP
addr=(v4 or v6)[0]
try:
    t=time.time(); c=socket.create_connection((addr,port),timeout=10); rtt=(time.time()-t)*1000
    stage('الشبكة (TCP)',True,f'المنفذ {port} مفتوح • {rtt:.0f} ms')
except (socket.timeout,TimeoutError): stage('الشبكة (TCP)',False,'انتهت المهلة','الخادم لا يستجيب: قد يكون حظر IP مؤقت بعد محاولات فاشلة (Network Bans في إعدادات القاعدة) أو مشكلة شبكة'); finish(50,'مشكلة شبكة/مهلة')
except ConnectionRefusedError: stage('الشبكة (TCP)',False,'رُفض الاتصال','قد يكون IP محظورًا مؤقتًا بعد محاولات فاشلة (Database Settings ← Network Bans)'); finish(50,'رفض الاتصال')
except OSError as e: stage('الشبكة (TCP)',False,'خطأ شبكة: '+(e.strerror or type(e).__name__)); finish(50,'مشكلة شبكة')
# ---------- 6) TLS (Postgres SSLRequest)
try:
    c.sendall(struct.pack('!ii',8,80877103)); r=c.recv(1)
    if r==b'S':
        ctx=ssl.create_default_context(); ctx.check_hostname=False; ctx.verify_mode=ssl.CERT_NONE
        tl=ctx.wrap_socket(c,server_hostname=host); ver=tl.version(); tl.close(); stage('TLS',True,f'التشفير مدعوم ({ver})'); sslmode='require'
    else:
        c.close(); NOTLS=TEST and os.environ.get('ALLOW_NO_TLS')=='1'
        stage('TLS',None if NOTLS else False,'الخادم لا يدعم TLS', '' if NOTLS else 'Supabase يدعم TLS دائمًا؛ الخادم المستهدف ليس Supabase أو الاتصال معترَض'); sslmode='disable'
        if not NOTLS: finish(60,'مشكلة SSL')
except Exception as e:
    stage('TLS',False,'فشل مصافحة TLS: '+type(e).__name__); finish(60,'مشكلة SSL')
# ---------- 7) authentication (separate parameters, private pgpass)
d=os.path.join(TMP,'pg'); os.makedirs(d,mode=0o700,exist_ok=True)
pgpass=os.path.join(d,'pgpass'); esc=lambda v:v.replace('\\','\\\\').replace(':','\\:')
fd=os.open(pgpass,os.O_WRONLY|os.O_CREAT|os.O_TRUNC,0o600)
with os.fdopen(fd,'w') as f: f.write(f"{esc(host)}:{port}:*:{esc(user)}:{esc(pw)}\n")
env=dict(os.environ,PGHOST=host,PGHOSTADDR=addr,PGPORT=str(port),PGUSER=user,PGDATABASE=db,PGSSLMODE=sslmode,PGPASSFILE=pgpass,PGCONNECT_TIMEOUT='15',PGAPPNAME='empirex-backup-check')
for k in('PROD_DB_URL','PROD_DB_PASSWORD','BACKUP_PASSPHRASE','PGPASSWORD'): env.pop(k,None)
def classify(m):
    t=m.lower()
    if 'tenant or user not found' in t: return 'user','اسم المستخدم أو منطقة الخادم لا تطابق المشروع','انسخ رابط Session pooler كما هو من Supabase ← Connect (المستخدم postgres.<ref> والخادم بمنطقة المشروع)'
    if 'circuit breaker' in t or 'too many authentication' in t: return 'breaker','الـpooler حظر هذا الـIP مؤقتًا بعد محاولات فاشلة متكررة','انتظر 2–5 دقائق قبل المحاولة التالية'
    if 'password authentication failed' in t or '28p01' in t: return 'password','الخادم تعرّف على المشروع والمستخدم ورفض كلمة المرور','إما أن القيمة المخزّنة تختلف عن كلمة المرور الحالية، أو أن الـpooler ما زال يستخدم بيانات مخزّنة مؤقتًا بعد تغيير كلمة المرور'
    if 'no pg_hba.conf entry' in t or 'ssl' in t and ('required' in t or 'off' in t): return 'ssl','رُفض الاتصال بسبب إعدادات SSL',''
    if 'does not exist' in t and 'database' in t: return 'db','اسم القاعدة غير صحيح','استخدم postgres'
    if 'timeout' in t or 'timed out' in t: return 'network','انتهت مهلة الاتصال',''
    if 'refused' in t: return 'network','رُفض الاتصال (قد يكون حظر IP)',''
    if 'authentication query failed' in t or 'eauthquery' in t: return 'pooler','الـpooler لم يستطع قراءة بيانات المستخدم من القاعدة','حالة نادرة: راجع دعم Supabase (Supavisor auth query)'
    return 'other','خطأ غير مصنّف',''
def try_auth():
    r=subprocess.run([os.path.join(PGBIN,'psql'),'-X','-At','-v','ON_ERROR_STOP=1','-c',"select current_user||'|'||current_database()||'|'||current_setting('server_version')"],env=env,capture_output=True,text=True,timeout=40)
    return r.returncode,(r.stdout.strip(),(r.stderr or '').strip())
def sanitize(m):
    for v in (pw,s,U.quote(pw,safe='')):
        if v: m=m.replace(v,'***')
    m=re.sub(r'connection to server at "[^"]*" \([^)]*\), ','',m)
    return m.splitlines()[-1][:220] if m else ''
rc,(so,se)=try_auth()
if rc!=0:
    kind,why,hint=classify(se)
    stage('المصادقة',False,f'{why} • رسالة الخادم: «{sanitize(se)}»',hint)
    if kind=='password' and RETRY_WAIT>0:
        out(f'   ↳ إعادة محاولة واحدة بعد {RETRY_WAIT} ثانية للتمييز عن ذاكرة الـpooler المؤقتة (موثّق من Supabase)…')
        time.sleep(RETRY_WAIT); rc,(so,se)=try_auth()
        if rc==0: stage('المصادقة (إعادة)',True,'نجحت بعد الانتظار ⇒ السبب: ذاكرة الـpooler المؤقتة بعد تغيير كلمة المرور (لا مشكلة في السر)')
        else:
            k2,w2,_=classify(se); stage('المصادقة (إعادة)',False,f'{w2} • «{sanitize(se)}»','القيمة المخزّنة في السر لا تطابق كلمة مرور قاعدة الإنتاج الحالية' if k2=='password' else '')
            finish(70 if k2=='password' else 71,{'password':'كلمة المرور المرسلة لا تطابق كلمة مرور قاعدة الإنتاج (المحاولتان رُفضتا؛ شكل الرابط والمستخدم والخادم والشبكة وTLS سليمة)','breaker':'حظر مؤقت من الـpooler بعد محاولات متكررة'}.get(k2,'فشل المصادقة'))
    if rc!=0: finish({'user':72,'breaker':73,'ssl':60,'db':74,'network':50}.get(kind,79),why)
cu,cdb,ver=(so.split('|')+['','',''])[:3]
stage('المصادقة',True,f'تم الدخول • المستخدم={"postgres" if cu=="postgres" else cu} • القاعدة={cdb} • PostgreSQL {ver.split()[0] if ver else "?"}')
# ---------- 8) permissions needed by pg_dump
q="""select coalesce(string_agg(format('%I.%I',n.nspname,c.relname),',' order by c.relkind='S', 1),'') from pg_class c join pg_namespace n on n.oid=c.relnamespace
 where c.relkind in ('r','p','S') and (n.nspname='public' or (n.nspname='auth' and c.relname in ('users','identities')))
 and not has_table_privilege(c.oid,'select')"""
r=subprocess.run([os.path.join(PGBIN,'psql'),'-X','-At','-c',q],env=env,capture_output=True,text=True,timeout=40)
missing=[x for x in r.stdout.strip().split(',') if x]
n=subprocess.run([os.path.join(PGBIN,'psql'),'-X','-At','-c',"select count(*) from pg_tables where schemaname='public'"],env=env,capture_output=True,text=True,timeout=40).stdout.strip()
stage('الصلاحيات',r.returncode==0 and not missing,f'جداول public={n} • غير قابلة للقراءة={len(missing)}'+(f' ({",".join(missing[:8])}{"…" if len(missing)>8 else ""})' if missing else ''),'' if not missing else 'المستخدم لا يملك قراءة كل الجداول؛ استخدم المستخدم postgres من رابط Supabase')
if r.returncode!=0 or missing: finish(80,'صلاحيات غير كافية للنسخ')
with open(os.path.join(d,'env'),'w') as f:
    for k in('PGHOST','PGHOSTADDR','PGPORT','PGUSER','PGDATABASE','PGSSLMODE','PGPASSFILE'): f.write(f"export {k}={env[k]!r}\n".replace("'",'"'))
finish(0,'الاتصال جاهز للنسخ الاحتياطي')
