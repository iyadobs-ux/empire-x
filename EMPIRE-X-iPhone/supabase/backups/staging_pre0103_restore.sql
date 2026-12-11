-- نقطة استعادة Staging (mcsnjftcjagrlfnwxlqs = empire-x-staging) قبل 0103، مأخوذة قراءةً فقط 2026-12-11.
-- الحالة: building_defs 7 صفوف g_cost=1.19 لكلها؛ v2_accrue md5=51a139a2e0c293d602b620ac38b356f0 (= تعريف 0100)؛ empires=2 buildings=14 res=22 users=6.
-- الاستعادة: نفّذ rollback_0103.sql (يعيد g_cost ويحذف المباني الجديدة بمستوى 0 ويعيد v2_accrue من 0100).
update public.building_defs set g_cost = 1.19 where g_cost = 1.45;
