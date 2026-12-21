-- rollback_0143: يزيل الدالة والجدول (إضافية فقط؛ لا بيانات لاعبين).
begin;
drop function if exists public.v2_i18n_en();
drop table if exists public.v2_i18n_en;
commit;
