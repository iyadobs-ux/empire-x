-- يعيد v2_attack إلى تعريف 0117 (شغّل ملف 0117 للدالة فقط) ويحذف الدوال الجديدة
begin;
drop function if exists public.v2_protection_state(); drop function if exists public.v2_defeat_shield(uuid); drop function if exists public.v2_defeat_count(uuid); drop function if exists public.v2_same_device(uuid,uuid);
delete from public.game_settings where key in ('v2.protect_pct','v2.shield_h_per_defeat','v2.defeat_window_h','v2.match_min_ratio');
commit;
-- ثم: \i migrations/0117_v2_army_complete.sql  (يعيد تعريف v2_attack الأصلي؛ الدالة تُعرَّف بـcreate or replace ويتجاوز بقية الملف إن كانت العناصر موجودة)
