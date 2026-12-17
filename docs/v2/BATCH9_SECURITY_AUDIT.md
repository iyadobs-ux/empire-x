# BATCH9 — تدقيق الأمان (محلي PG16؛ لا اتصال بقواعد خارجية)
## فحص الكتالوج على قاعدة كاملة (420 دالة عامة) بعد 0135+0136
| الفحص | النتيجة |
|---|---|
| دوال SECURITY DEFINER بلا search_path | 0 من 447 تعريفًا |
| دوال ينفّذها anon (عدا game_status) | 0 (قبل 0135: 5 دوال مشغّلات) |
| دوال المشغّلات ينفّذها authenticated | 0 بعد 0136 (كان 5) |
| جداول عامة بلا RLS | 0 (جداول sim_* مؤقتة من الاختبارات فقط) |
| صلاحيات كتابة مباشرة لـ anon/authenticated | 0 |
| سياسات كتابة `true` | 0 |
| Views بلا security_invoker | 0 |
| RPC تعتمد هوية المتصل | كل 110 RPC بلا `auth.uid()` مباشر تستخدم `v2_my_empire()` أو `need_auth()` أو مفتاح idempotency؛ راجعت يدويًا v2_treaty_respond / v2_trade_cancel / v2_aid_send / v2_ally_join (مقيّدة بهوية المتصل) |
## الإصلاحات
- **0136 (جديد، غير مطبّق):** سحب EXECUTE من دوال المشغّلات (5 دوال v2_trg_* ظلت قابلة للنداء من authenticated بعد 0135). تراجع: `rollback_0136.sql`. اختبار: `tests/v2-batch9-security.pg16.sh` (10/10 بما فيه التراجع).
## اختبارات قاعدة البيانات المحلية (كلها ناجحة)
v2-foundation 794 · v2-batch7 36 · v2-batch8 10 · v2-tamper · v2-interlink 8 · v2-gold-sinks 10 · v2-exchange 32 · v2-store 36 · v2-city-build · v2-notif-support 34 · v2-social-notify 40 · v2-rollback 15 · prod-admin 96 · prod-notify 34. اختبارات JS: security 134، audit-security 54، admin 214، db 71، economy 78 وغيرها (40 ملفًا بلا فشل).
## لم يتحقق (عوائق)
- أعداد تحذيرات Supabase الحالية (338/236) وتصنيفها: تحتاج `get_advisors` على المشروع (اتصال خارجي، لم أنفّذه).
- تسجيل الدخول بـ Google: `accounts.google.com` محجوب في هذه البيئة.
- Rate limiting على طبقة HTTP، فحص مكتبات npm (npm audit) والأسرار: **لم تُنفَّذ** هذه الدفعة.
- فرض كلمة المرور على الخادم ينتظر قرارك.
- `admin_run`/`admin-roles.pg16.sh` الأخير فشل في هذه الجلسة لأنه يعتمد على قالب prodadm (لم يُشغَّل بعد prod-admin بنفس الترتيب)؛ لم أعد تشغيله.
## تقييم: ≈80/100 (الهدف 95 لم يتحقق: لا فحص حي، لا فحص مكتبات/أسرار، لا HTTP rate-limit).
