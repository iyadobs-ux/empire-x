# تقرير الأمان — Staging (2026-12-18)
Staging فقط (`mcsnjftcjagrlfnwxlqs`, PG17.12). Production لم يُلمس. اختبارات الكتابة نُفِّذت داخل معاملة أُلغيت عمدًا (تحقق لاحق: 0 صف في سجل التبادل، لا أثر على الأرصدة أو المفاتيح).

## نتائج الاختبار الفعلي على Staging (23/23 PASS)
quote، رفض NULL/سالب/اتجاه عكسي، حارس السعر PRICE_CHANGED، منع تعديل الرصيد المباشر، منع `v2_exch_price` و`v2_exchange_day` للاعب، protection_state، explain، notifications، notif_count، رفض تفضيل فئة خاطئة، ADVISOR_REQUIRED بلا اشتراك، purchase_restore، shop_list، SELF_ATTACK، targets، حد يومي (3 نجحت/11 رُفضت بـ DAILY_LIMIT مع سوق مستوى 1)، تكرار نفس مفتاح idempotency بلا خصم مزدوج، عزل سجل التبادل بين لاعبين (0 صف لغير المالك)، منع anon، لا أرصدة سالبة.
قيود: الاختبار تسلسلي داخل معاملة واحدة. **التزامن الحقيقي** (12 اتصالًا متوازيًا بمفاتيح مختلفة) أُثبت **محليًا فقط** على PG16 (3 نجحت/9 رُفضت، المستهلك 27,467 ≤ 30,000)؛ سببه قفل `v2_gov_idem` لصف `empire_state`. لم يُختبر التزامن على Staging.

## مراجعة الدوال الـ13 المتاحة للمصادَقين
player_ticket_create2/close/reopen، v2_advisor_report، v2_exchange، v2_exchange_quote، v2_explain، v2_notif_count/delete/prefs، v2_notifications، v2_protection_state، v2_purchase_restore.
كلها `security definer` بـ`search_path` ثابت، تشتق الهوية من `auth.uid()`/`v2_my_empire()`، لا تنفيذ لـ`anon`. الدوال الداخلية (v2_exch_price, v2_defeat_*, v2_same_device, v2_notify_cat, مشغّلات v2_trg_*) غير قابلة للتنفيذ من authenticated/anon (service_role فقط).

## unsupported_reg_types (تحذيران جديدان)
مصدرهما عمود `fn regprocedure` في جدول 0135 `v2_b8_acl_backup`؛ النوع يمنع pg_upgrade. **توصية (لا تُنفَّذ دون موافقة):** ترحيل لاحق يحوّل العمود إلى `text` (مثلًا `fn::text`). لا أثر تشغيلي الآن.

## Realtime
6 جداول منشورة: server_feed، friendships، messages، offers، deliveries، admin_live_signals — كلها RLS مفعّل وبسياسة SELECT. أربعة منها (friendships/messages/offers/deliveries) سياساتها لدور `public` لكن شرطها `auth.uid()`، فمع anon يرجع صفرًا؛ ويبقى `SELECT` على مستوى الجدول لـanon. **توصية (دفاع متعدد الطبقات، لا تُنفَّذ دون موافقة):** سحب SELECT من anon على هذه الجداول.
**اختبار Realtime الفعلي عبر WebSocket وRate Limiting عبر HTTP: متعذّر** — بيئة العمل تحجب `mcsnjftcjagrlfnwxlqs.supabase.co` (HTTP 403 من وكيل الشبكة). لا يُحتسب ناجحًا. يتطلب السماح بالنطاق في إعدادات الشبكة. ما يوجد: ضوابط خادمية داخل قاعدة البيانات (مفاتيح idempotency، تبريد الهجوم، حد التبادل اليومي، حد الإنفاق) مختبرة؛ حدود Supabase للمنصة (Auth/API) لم تُقَس.

## الفهارس الجديدة
49 فهرسًا (0138) لم تُحذف رغم عدّها unused (لم تُستخدم بعد؛ البيانات صغيرة).

## ملاحظة جودة بيانات
أرصدة بعض حسابات Staging القديمة بمنازل عشرية طويلة جدًا (numeric بدقة غير محدودة ناتجة عن `power()` في مسارات قديمة) — لا تؤثر على الصلاحيات لكنها تضخّم التخزين؛ توصية: `round()` عند الكتابة في ترحيل مستقبلي (بحاجة موافقة).

## حدود النسخة الاحتياطية
`bak_b13` داخل نفس قاعدة البيانات: تحمي من خطأ ترحيل لا من فقدان المشروع. لا نسخة مستقلة (PITR غير متاح على الخطة الحالية).
