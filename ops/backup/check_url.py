#!/usr/bin/env python3
# فحص شكل PROD_DB_URL دون طباعة أي جزء سري منه (نعم/لا فقط). لا يتصل بالقاعدة.
import os,re,sys,urllib.parse as U
REF=os.environ.get('PRODREF','rjkytwrgtxrnpwkalfyv'); raw=os.environ.get('PROD_DB_URL','')
bad=[];warn=[]
def chk(c,ok,msg,w=False):
    print(('✅ ' if ok else ('⚠️ ' if w else '❌ '))+msg)
    if not ok: (warn if w else bad).append(msg)
chk(True,raw!='' ,'الرابط موجود')
chk(raw==raw.strip(),raw==raw.strip(),'لا مسافات أو أسطر زائدة في بداية/نهاية الرابط (شائع عند النسخ من الجوال)')
s=raw.strip()
chk(True,s.startswith(('postgresql://','postgres://')),'يبدأ بـ postgresql://')
rest=s.split('://',1)[1] if '://' in s else s
chk(True,rest.count('@')==1,'علامة @ واحدة فقط (إن كانت في كلمة المرور فاكتبها %40)')
userinfo,_,hostpart=rest.rpartition('@')
user,_,pw=userinfo.partition(':')
chk(True,user==f'postgres.{REF}','اسم المستخدم بالصيغة postgres.<معرّف المشروع> (المطلوب لـ Session pooler)')
chk(True,pw!='','كلمة المرور موجودة')
chk(True,'YOUR-PASSWORD' not in pw.upper(),'تم استبدال [YOUR-PASSWORD] بكلمة المرور الفعلية')
chk(True,not(pw.startswith('[') or pw.endswith(']')),'كلمة المرور بلا أقواس [ ]')
chk(True,not re.search(r'%(?![0-9A-Fa-f]{2})',pw),'لا علامة % غير مرمّزة (اكتبها %25)')
chk(True,'/' not in pw,'لا علامة / غير مرمّزة في كلمة المرور (اكتبها %2F)')
if re.search(r'%[0-9A-Fa-f]{2}',pw): chk(True,False,'كلمة المرور تحتوي ترميزًا مثل %40 — صحيح فقط إن كان مقصودًا لرمز خاص؛ إن كانت كلمة المرور الأصلية تحتوي «%» فاكتبه %25',w=True)
hp=hostpart.split('/',1); host=hp[0]; db=(hp[1].split('?')[0] if len(hp)>1 else '')
h,_,port=host.rpartition(':')
chk(True,h.endswith('.pooler.supabase.com'),'الخادم Session pooler (…pooler.supabase.com)')
chk(True,port=='5432','المنفذ 5432 (Session) وليس 6543')
chk(True,db=='postgres','اسم القاعدة postgres')
print('\nالنتيجة: '+('شكل الرابط سليم — إن فشل الاتصال فكلمة مرور القاعدة نفسها غير صحيحة' if not bad else f'{len(bad)} مشكلة في شكل الرابط'))
sys.exit(1 if bad else 0)
