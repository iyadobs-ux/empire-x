#!/usr/bin/env python3
# يولّد docs/v2/BATCH13_MIGRATIONS_FULL_TEXT.md: النص الكامل + SHA-256 الكامل لـ0140/0141/0142 وتراجعاتها وسكربت المصالحة. أعد تشغيله بعد أي تعديل.
import hashlib,os
R=os.path.dirname(os.path.abspath(__file__))+'/../../..'
S=R+'/EMPIRE-X-iPhone/supabase'
items=[('0140 (ترحيل)',S+'/migrations/0140_v2_econ_closure_DRAFT.sql'),('rollback_0140',S+'/rollback/rollback_0140.sql'),
 ('0141 (ترحيل)',S+'/migrations/0141_v2_econ_exploit_guard_DRAFT.sql'),('rollback_0141',S+'/rollback/rollback_0141.sql'),
 ('0142 (ترحيل أمني)',S+'/migrations/0142_v2_security_hardening_DRAFT.sql'),('rollback_0142',S+'/rollback/rollback_0142.sql'),
 ('econ_restore_reconcile.sql (مصالحة الاستعادة، معاينة افتراضيًا)',R+'/docs/v2/tools/econ_restore_reconcile.sql')]
out=['# نصوص 0140 و0141 و0142 والتراجع والمصالحة — كاملة (مُولَّدة آليًا)\n','> كلها مسودات محلية غير مطبّقة. لا تطبيق على Staging/Production دون موافقة صريحة مستقلة لكل ترحيل وبأعلام مغلقة. الترتيب: 0140 ← تحقق ← 0141 ← تحقق ← 0142. التراجع بعكس الترتيب.\n',
 '## البصمات الكاملة SHA-256\n']
body=[]
for n,p in items:
    b=open(p,'rb').read();h=hashlib.sha256(b).hexdigest();rel=os.path.relpath(p,R)
    out.append(f'- `{rel}` — `{h}`')
    body.append(f'\n## {n}\n`{rel}`  \nSHA-256: `{h}`\n```sql\n{b.decode()}\n```\n')
open(R+'/docs/v2/BATCH13_MIGRATIONS_FULL_TEXT.md','w').write('\n'.join(out)+'\n'+''.join(body))
print('\n'.join(out))
