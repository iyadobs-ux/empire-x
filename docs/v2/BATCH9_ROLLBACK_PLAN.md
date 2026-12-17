# BATCH9 — خطة الرجوع
- **الكود:** وسم `pre-batch9-rollback` = `7ca8750` (batch8). الرجوع: `git checkout pre-batch9-rollback` أو حذف الفرع `batch9/visual-security-balance-qa`. لم يُدمج مع main.
- **الترحيلات الجديدة:** `0136_v2_batch9_trigger_acl.sql` فقط، تراجعه `supabase/rollback/rollback_0136.sql` (مُختبَر في v2-batch9-security). غير مطبّق على أي بيئة. لا تغيّر بيانات.
- **الواجهة:** تعديل `v2.css` فقط (كتلة «الدفعة 9» في آخر الملف)؛ الرجوع بإزالتها.
- Production وStaging لم يُلمسا؛ لا SQL خارجي.
