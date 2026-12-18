#!/usr/bin/env python3
"""معاينة محلية كاملة لواجهة v2 فوق PostgreSQL محلي (شيم الاختبار). لا اتصال بأي مشروع Supabase.
الاستخدام: PGHOST=/tmp/pg5461 PGPORT=5461 PGUSER=postgres UIDB=v2ui python3 tools/local_preview.py [port]
ثم افتح http://127.0.0.1:<port>/v2/ (زر «تجربة» يسجل حسابًا اصطناعيًا؛ لا كلمات سر حقيقية)."""
import sys,os
sys.path.insert(0,os.path.join(os.path.dirname(__file__),'..','tests','v2-ui'))
import shim
s=shim.start(int(sys.argv[1]) if len(sys.argv)>1 else 0)
print('http://127.0.0.1:%d/v2/'%s.server_port,flush=True)
import time
while True:time.sleep(3600)
