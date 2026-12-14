-- 0126: مصارف ذهب دائمة (إضافية وغير هدّامة). تعالج تخمة الذهب (175م/سنة لنشط مجاني) دون المساس بالجدد:
--  (1) صيانة إدارية تتصاعد مع مجموع مستويات المباني  (2) ضريبة ثروة تدريجية على الذهب فوق حد يتناسب مع القصر.
-- كل القيم في game_settings وقابلة للتعديل؛ ضبط v2.sink_enabled=0 يعطّلها فورًا. لا حذف ولا تعديل لبيانات قائمة.
insert into public.game_settings (key,value) values
 ('v2.sink_enabled','0'),   -- معطّل افتراضيًا حتى موافقة المالك (قرار 2026-12-14)
 ('v2.sink_floor_per_hq','150000'),   -- حد الثروة المعفى = هذا × مستوى القصر
 ('v2.sink_wealth_rate_h','0.004'),   -- نسبة الساعة من الذهب فوق الحد
 ('v2.sink_maint_coef','2'),          -- صيانة/ساعة = معامل × (مجموع مستويات المباني)^1.3
 ('v2.sink_max_hours','12')
on conflict (key) do nothing;

create table if not exists public.v2_sink_state (
  empire_id uuid primary key references public.empires(id) on delete cascade,
  settled_at timestamptz not null default now(),
  total_maint numeric not null default 0,
  total_levy numeric not null default 0
);
alter table public.v2_sink_state enable row level security;
revoke all on public.v2_sink_state from anon, authenticated;
create policy v2_sink_state_own_read on public.v2_sink_state for select to authenticated using (empire_id in (select id from public.empires where user_id = auth.uid()));
grant select on public.v2_sink_state to authenticated;

create or replace function public.v2_treasury_sink(p_empire uuid) returns void
language plpgsql security definer set search_path = public as $$
declare st v2_sink_state; h int; hq int; lv numeric; gold numeric; floor_g numeric; maint numeric; levy numeric; i int; t_m numeric := 0; t_l numeric := 0;
begin
  if v2_num('v2.sink_enabled',1) < 1 then return; end if;
  insert into v2_sink_state (empire_id) values (p_empire) on conflict do nothing;
  select * into st from v2_sink_state where empire_id = p_empire for update;
  h := least(v2_num('v2.sink_max_hours',12)::int, floor(extract(epoch from (now() - st.settled_at)) / 3600)::int);
  if h < 1 then return; end if;
  select hq_level into hq from empire_state where empire_id = p_empire;
  select coalesce(sum(level),0) into lv from buildings where empire_id = p_empire;
  maint := v2_num('v2.sink_maint_coef',2) * power(greatest(lv - 10, 0), 1.3);   -- أول 10 مستويات معفاة (حماية الجدد)
  for i in 1..h loop
    select amount into gold from empire_resources where empire_id = p_empire and res_code = 'gold'; gold := coalesce(gold,0);
    floor_g := v2_num('v2.sink_floor_per_hq',150000) * coalesce(hq,1);
    levy := greatest(0, gold - floor_g) * v2_num('v2.sink_wealth_rate_h',0.004);
    update empire_resources set amount = greatest(0, amount - least(gold, maint + levy)) where empire_id = p_empire and res_code = 'gold';
    t_m := t_m + least(gold, maint); t_l := t_l + levy;
  end loop;
  update v2_sink_state set settled_at = settled_at + make_interval(hours => h), total_maint = total_maint + t_m, total_levy = total_levy + t_l where empire_id = p_empire;
end $$;
revoke all on function public.v2_treasury_sink(uuid) from public, anon, authenticated;

create or replace function public.v2_settle_at(p_empire uuid, p_now timestamptz) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform v2_settle_core(p_empire, p_now);
  perform v2_ind_settle(p_empire);
  perform v2_mil_upkeep(p_empire);
  perform v2_secx_settle(p_empire);
  perform v2_treasury_sink(p_empire);
end $$;
