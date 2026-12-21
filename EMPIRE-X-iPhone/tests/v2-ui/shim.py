#!/usr/bin/env python3
"""شيم اختبار محلي فقط: يحاكي واجهة Supabase (auth + PostgREST الأدنى) فوق PostgreSQL محلي حقيقي.
الدوال RPC وسياسات RLS تُنفَّذ فعليًا في القاعدة بدور authenticated؛ لا منطق لعبة هنا. لا يُنشر أبدًا."""
import json,re,subprocess,base64,os,threading,uuid,time,urllib.parse
from http.server import ThreadingHTTPServer,BaseHTTPRequestHandler
PUB=os.environ.get('SHIM_PUB') or os.path.normpath(os.path.join(os.path.dirname(__file__),'..','..','deploy','public'))
ENV=dict(os.environ,PGHOST=os.environ.get('PGHOST','localhost'),PGPORT=os.environ.get('PGPORT','5461'),PGUSER=os.environ.get('PGUSER','postgres'))
DB=os.environ.get('UIDB','v2ui')
def psql(sql):
    p=subprocess.run(['psql','-X','-qtA','-v','ON_ERROR_STOP=1','-d',DB],input=sql+'\n',capture_output=True,text=True,env=ENV)
    return p.returncode,p.stdout.strip(),p.stderr.strip()
def lit(v):
    if v is None:return 'NULL'
    if isinstance(v,bool):return 'true' if v else 'false'
    if isinstance(v,(int,float)):return repr(v)
    if isinstance(v,list) and v and all(isinstance(x,(str,int)) and not isinstance(x,bool) for x in v):  # مصفوفة قيم بسيطة => literal مصفوفة PostgreSQL (كما يفعل PostgREST)
        return "'{"+','.join('"'+str(x).replace('\\','\\\\').replace('"','\\"')+'"' for x in v)+"}'"
    if isinstance(v,(dict,list)):v=json.dumps(v)
    return "'"+str(v).replace("'","''")+"'"
def jwt(uid):
    b=lambda d:base64.urlsafe_b64encode(json.dumps(d).encode()).rstrip(b'=').decode()
    return b({'alg':'none'})+'.'+b({'sub':uid,'role':'authenticated','exp':int(time.time())+3600})+'.x'
def uid_of(h):
    a=h.headers.get('Authorization','')
    if not a.startswith('Bearer '):return None
    try:
        p=a[7:].split('.')[1];p+='='*(-len(p)%4);return json.loads(base64.urlsafe_b64decode(p))['sub']
    except Exception:return None
def asu(uid,body):return "set role authenticated; select set_config('request.jwt.claim.sub',%s,false) \\g /dev/null\n"%lit(uid)+body
class H(BaseHTTPRequestHandler):
    def log_message(self,*a):pass
    def send(self,code,obj,ctype='application/json'):
        b=obj if isinstance(obj,bytes) else json.dumps(obj).encode();enc=None
        if not os.environ.get('SHIM_NOGZIP') and len(b)>1400 and 'gzip' in (self.headers.get('Accept-Encoding') or '') and (ctype.startswith('text/') or 'javascript' in ctype or 'svg' in ctype or 'json' in ctype):
            if os.environ.get('SHIM_BR') and 'br' in (self.headers.get('Accept-Encoding') or ''):
                import brotli;b=brotli.compress(b,quality=5);enc='br'  # Vercel يقدّم brotli لـChrome (قياس إضافي اختياري)
            else:
                import gzip;b=gzip.compress(b,6);enc=1  # يحاكي ضغط Vercel للنصوص (يقاس النقل المضغوط)
        self.send_response(code);self.send_header('Content-Type',ctype)
        if enc:self.send_header('Content-Encoding','br' if enc=='br' else 'gzip');self.send_header('Vary','Accept-Encoding')
        self.send_header('Content-Length',str(len(b)));self.send_header('Access-Control-Allow-Origin','*');self.send_header('Access-Control-Allow-Headers','*');self.send_header('Access-Control-Allow-Methods','*');self.end_headers();self.wfile.write(b)
    def body(self):
        n=int(self.headers.get('Content-Length') or 0);return json.loads(self.rfile.read(n) or b'{}') if n else {}
    def do_OPTIONS(self):self.send(204,b'')
    def sess(self,uid,email):
        return {'access_token':jwt(uid),'refresh_token':'r.'+uid,'expires_in':3600,'user':{'id':uid,'email':email}}
    def auth(self,path,b):
        if path.startswith('/auth/v1/logout'):return self.send(204,b'')
        if path.startswith('/auth/v1/signup'):
            uid=str(uuid.uuid4());rc,o,e=psql("insert into auth.users(id,email) values (%s,%s)"%(lit(uid),lit(b['email'])))
            if rc:return self.send(200,{'id':str(uuid.uuid4()),'email':b['email'],'identities':[]})
            psql("insert into profiles(id,display_name) values (%s,%s) on conflict do nothing"%(lit(uid),lit(b['email'].split('@')[0])))
            return self.send(200,self.sess(uid,b['email']))
        if path.startswith('/auth/v1/recover'):return self.send(200,{})
        if 'grant_type=password' in path:
            rc,o,e=psql("select id from auth.users where email=%s"%lit(b['email']))
            if not o:return self.send(400,{'error_code':'invalid_credentials','msg':'Invalid login credentials'})
            return self.send(200,self.sess(o,b['email']))
        if 'grant_type=refresh_token' in path:
            uid=b['refresh_token'][2:];rc,o,e=psql("select email from auth.users where id=%s"%lit(uid))
            return self.send(200,self.sess(uid,o)) if o else self.send(400,{'error_description':'bad refresh'})
    def rest(self,method,path,b):
        uid=uid_of(self)
        if not uid:return self.send(401,{'message':'JWT required'})
        u=urllib.parse.urlparse(path);name=u.path[len('/rest/v1/'):]
        if name.startswith('rpc/'):
            fn=name[4:]
            if not re.fullmatch(r'[a-z0-9_]+',fn):return self.send(404,{})
            args=','.join('%s=>%s'%(k,lit(v)) for k,v in b.items()) if all(re.fullmatch(r'[a-z0-9_]+',k) for k in b) else None
            _rc,_o,_e=psql("select coalesce(bool_or(proretset),false) from pg_proc where proname=%s and pronamespace='public'::regnamespace"%lit(fn))
            if _o.strip()=='t':rc,o,e=psql(asu(uid,"select coalesce(json_agg(t),'[]') from public.%s(%s) t"%(fn,args)))
            else:rc,o,e=psql(asu(uid,"select to_json(public.%s(%s))"%(fn,args)))
        else:
            if not re.fullmatch(r'[a-z0-9_]+',name):return self.send(404,{})
            q=urllib.parse.parse_qs(u.query)
            if method=='GET':
                cols=q.get('select',['*'])[0];w=[]
                for k,v in q.items():
                    if k in('select','order','limit'):continue
                    m=re.fullmatch(r'eq\.(.*)',v[0])
                    if m and re.fullmatch(r'[a-z0-9_]+',k):w.append('%s=%s'%(k,lit(m.group(1))))
                if not re.fullmatch(r'[a-z0-9_,*]+',cols):return self.send(400,{})
                od=re.fullmatch(r'([a-z_]+)\.(asc|desc)',q.get('order',[''])[0]);lim=int(q.get('limit',['1000'])[0])
                sql="select coalesce(json_agg(t),'[]') from (select %s from public.%s%s%s limit %d) t"%(cols,name,(' where '+' and '.join(w)) if w else '',(' order by %s %s'%od.groups()) if od else '',lim)
                rc,o,e=psql(asu(uid,sql))
            elif method=='PATCH':
                sets=','.join('%s=%s'%(k,lit(v)) for k,v in b.items() if re.fullmatch(r'[a-z0-9_]+',k))
                rc,o,e=psql(asu(uid,"update public.%s set %s"%(name,sets)))
                if not rc:o='[]'
            else:return self.send(405,{})
        if rc:
            m=re.search(r'ERROR:\s+(.*)',e);msg=m.group(1).strip() if m else e[:200]
            return self.send(403 if 'permission denied' in msg else 400,{'message':msg,'code':'P0001'})
        self.send(200,json.loads(o) if o else None)
    def do_POST(self):
        p=self.path;b=self.body()
        if p.startswith('/auth/v1/'):return self.auth(p,b)
        return self.rest('POST',p,b)
    def do_PATCH(self):return self.rest('PATCH',self.path,self.body())
    def do_GET(self):
        if self.path.startswith('/auth/v1/user'):
            u=uid_of(self);rc,o,e=psql("select email from auth.users where id=%s"%lit(u)) if u else (1,'','')
            return self.send(200,{'id':u,'email':o,'aud':'authenticated','role':'authenticated','app_metadata':{'provider':'email'},'user_metadata':{}}) if o else self.send(401,{'msg':'bad jwt'})
        if self.path.startswith('/rest/v1/'):return self.rest('GET',self.path,{})
        p=urllib.parse.urlparse(self.path).path
        if p=='/config.js':return self.send(200,('window.GAME_CONFIG={SUPABASE_URL:"http://localhost:%d",SUPABASE_ANON_KEY:"local-test-key"};'%self.server.server_port).encode(),'application/javascript')
        if p.endswith('/'):p+='index.html'
        f=os.path.normpath(os.path.join(PUB,p.lstrip('/')))
        if not f.startswith(PUB) or not os.path.isfile(f):return self.send(404,b'nf','text/plain')
        ct={'.js':'application/javascript','.css':'text/css','.html':'text/html; charset=utf-8','.png':'image/png','.svg':'image/svg+xml','.woff2':'font/woff2'}.get(os.path.splitext(f)[1],'application/octet-stream')
        self.send(200,open(f,'rb').read(),ct)
def start(port=0):
    s=ThreadingHTTPServer(('127.0.0.1',port),H);threading.Thread(target=s.serve_forever,daemon=True).start();return s
