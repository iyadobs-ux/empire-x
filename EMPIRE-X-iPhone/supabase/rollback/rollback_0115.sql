-- تراجع 0115: يحذف كائنات الأبحاث وتأثيراتها (rsch:*). لا يمس موارد/مباني/دول. (مؤشرات ind.* المطبّقة سابقًا لا تُعكس تلقائيًا؛ تعود بالانجراف الطبيعي.)
begin;
delete from public.v2_effect_instances where source like 'rsch:%';
drop function if exists public.v2_rsch_up(text,text), public.v2_rsch_state(), public.v2_rsch_settle(uuid), public.v2_mil_mult(uuid), public.v2_rp_rate(uuid);
drop table if exists public.v2_rsch_pool, public.v2_rsch, public.v2_rsch_defs;
delete from public.game_settings where key in ('v2.rsch_base_rp','v2.rsch_rp_growth','v2.rsch_base_gold','v2.rsch_gold_growth','v2.rsch_pool_cap');
commit;
