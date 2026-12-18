# خطة تنظيف بيانات Staging الاصطناعية (للعرض فقط — لم تُنفَّذ)

## الجرد الحالي على Staging (قراءة فقط، 2026-12-18)
| دولة | مستخدم | بريد | ملاحظة |
|---|---|---|---|
| دولة الاختبار 4c91e2ed… | 9999…9999 | v2-smoke@example.invalid | اصطناعية قديمة (دفعات سابقة) |
| اياد 6be9ca82… | 2619fba3… | tester.v2@empirex-test.dev | تبدو للمالك — **لا تُلمس** |
| مملكة التجربة 74c75b2d… | af4ac7a1… | tester.v2@empirex-staging.test | اصطناعية قديمة |
لا معارك مسجلة. لا بيانات حقيقية أخرى.

## النطاق الوحيد المسموح للتنظيف
فقط حسابات الاختبار الحي الجديدة التي **تُنشأ في هذه الجولة** وبشكل قطعي التعريف: بريد `b13live-<run>@example.invalid` (run = معرّف عشوائي يُسجَّل قبل البدء)، ويُحدَّد بـ user_id الدقيقة المسجّلة، لا بنمط LIKE واسع.

## القواعد
1. قبل الاختبار: تسجيل قائمة user_id/empire_id المنشأة فعليًا في ملف.
2. خطوة معاينة (SELECT/`count`) لكل جدول تُظهر أن الصفوف المستهدفة ⊆ القائمة وأن عدد الصفوف المتوقع مطابق؛ أي تجاوز ⇒ إيقاف.
3. التنفيذ في معاملة واحدة، `where user_id = any(:ids)` فقط، ثم تحقق أن الحسابات الثلاثة أعلاه ما زالت بنفس بياناتها (count + hash للصفوف).
4. لا TRUNCATE ولا حذف جماعي ولا تعديل لأرصدة أو لـ bak_b13 أو لإعدادات.
5. الحسابان الاصطناعيان القديمان (9999… وaf4ac7a1…) لا يُحذفان إلا بموافقة منفصلة؛ سكربت `staging_cleanup_smoke.sql` القديم يخص 9999 فقط ولن يُشغَّل ضمن هذه الخطة.
6. تُنفَّذ أي كتابة بعد موافقتك الصريحة على نص الخطة والمعرّفات النهائية.

## SQL القالب (يُعبَّأ بالمعرّفات بعد الاختبار)
```sql
-- 1) معاينة
select 'empires',count(*) from empires where user_id = any(:ids)
union all select 'land_cells',count(*) from land_cells where owner_empire_id in (select id from empires where user_id=any(:ids));
-- 2) تنفيذ (بعد الموافقة)
begin;
update land_cells set owner_empire_id=null,reserved_by=null,reserved_until=null
 where owner_empire_id in (select id from empires where user_id=any(:ids)) or reserved_by=any(:ids);
delete from v2_idem where user_id=any(:ids);
delete from auth.users where id=any(:ids);   -- يتتالى عبر FK؛ يتحقق العدّاد أدناه
-- تحقق: الحسابات الأخرى سليمة
select count(*) from empires where user_id in ('99999999-9999-9999-9999-999999999999','2619fba3-de0f-4f83-ae8d-c9bf3292f373','af4ac7a1-0fa2-4449-8a3f-b662195fced9'); -- يجب 3
commit;
```
قبل التنفيذ يُفحص أن FK من empires إلى auth.users يتتالى فعلًا (وإلا تُحذف الجداول الفرعية صراحة بنفس الشرط).
