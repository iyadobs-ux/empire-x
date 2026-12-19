-- مصالحة سجل المكافآت بعد أي استعادة (0140/0141). محلي/يدوي: يُشغَّل بـ psql على القاعدة المستعادة بعد موافقة المالك. لا يحذف شيئًا ولا يمنح موارد أبدًا.
-- الاستخدام (psql 16):
--   تركيب دفتر المكافآت الإلحاقي + المشغّل (مرة واحدة):  psql -v mode=install -f econ_restore_reconcile.sql
--   تصدير الدفتر خارج القاعدة (دوري، ثم sha256sum للملف): psql -q -v mode=export -f econ_restore_reconcile.sql > /safe/ledger.csv
--   معاينة المصالحة (افتراضي، لا تغيير):                   psql [-v ledger_csv=1 < /safe/ledger.csv] -f econ_restore_reconcile.sql   # الدفتر الخارجي عبر stdin
--   تطبيق المصالحة:                                       psql -v apply=1 [-v ledger_csv=1 < ledger.csv] -f econ_restore_reconcile.sql
-- القاعدة الوحيدة: الإجراء يؤدي فقط إلى «وسم» starter_granted_at (يمنع إعادة المنح) ولا يغيّر أي رصيد.
\if :{?mode} \else \set mode reconcile \endif
\set ON_ERROR_STOP on

SELECT (:'mode' = 'install') AS m_install, (:'mode' = 'export') AS m_export \gset
\if :m_install
begin;
create table if not exists public.v2_econ_state (empire_id uuid primary key references public.empires(id) on delete cascade, iron_settled_at timestamptz not null default now(), starter_granted_at timestamptz, iron_paid numeric not null default 0);
create table if not exists public.v2_reward_ledger (id bigserial primary key, empire_id uuid not null, kind text not null, granted_at timestamptz not null, recorded_at timestamptz not null default now(), unique (empire_id, kind));
alter table public.v2_reward_ledger enable row level security; revoke all on public.v2_reward_ledger from public, anon, authenticated;
create or replace function public.v2_reward_ledger_ro() returns trigger language plpgsql as $f$ begin raise exception 'REWARD_LEDGER_APPEND_ONLY'; end $f$;
revoke all on function public.v2_reward_ledger_ro() from public, anon, authenticated;
drop trigger if exists v2_reward_ledger_ro on public.v2_reward_ledger;
create trigger v2_reward_ledger_ro before update or delete on public.v2_reward_ledger for each row execute function public.v2_reward_ledger_ro();
create or replace function public.v2_reward_ledger_fill() returns trigger language plpgsql security definer set search_path = public as $f$
begin
  if new.starter_granted_at is not null then
    insert into v2_reward_ledger (empire_id, kind, granted_at) values (new.empire_id, 'starter', new.starter_granted_at) on conflict do nothing;
  end if; return new;
end $f$;
revoke all on function public.v2_reward_ledger_fill() from public, anon, authenticated;
drop trigger if exists v2_reward_ledger_fill on public.v2_econ_state;
create trigger v2_reward_ledger_fill after insert or update of starter_granted_at on public.v2_econ_state for each row execute function public.v2_reward_ledger_fill();
insert into public.v2_reward_ledger (empire_id, kind, granted_at) select empire_id, 'starter', starter_granted_at from public.v2_econ_state where starter_granted_at is not null on conflict do nothing;
commit;
\quit
\endif
\if :m_export
\copy (select empire_id, kind, granted_at from public.v2_reward_ledger order by id) to pstdout csv header
\quit
\endif

-- ===== مصالحة =====
begin;
create table if not exists public.v2_econ_state (empire_id uuid primary key references public.empires(id) on delete cascade, iron_settled_at timestamptz not null default now(), starter_granted_at timestamptz, iron_paid numeric not null default 0);
create temp table _rc_ledger (empire_id uuid, kind text, granted_at timestamptz) on commit drop;
\if :{?ledger_csv}
\copy _rc_ledger from pstdin csv header
\endif
create temp table _rc_dbl (empire_id uuid) on commit drop;
do $f$ begin if to_regclass('public.v2_reward_ledger') is not null then execute $q$insert into _rc_dbl select empire_id from public.v2_reward_ledger where kind = 'starter'$q$; end if; end $f$;
-- المرشحون: (1) في الدفتر الخارجي/الداخلي  (2) أقدم من نافذة الحزمة  (3) حديدهم أعلى من حديد البداية (دليل منح أو إنتاج)
create temp table _rc_targets on commit drop as
select e.id as empire_id,
  case when exists (select 1 from _rc_ledger l where l.empire_id = e.id and l.kind = 'starter') then 'ledger_csv'
       when exists (select 1 from _rc_dbl l where l.empire_id = e.id) then 'ledger_db'
       when now() > e.created_at + make_interval(days => coalesce((select (value #>> '{}')::numeric from public.game_settings where key = 'v2.econ_starter_days'), 14)::int) then 'older_than_window'
       when coalesce((select r.amount from public.empire_resources r where r.empire_id = e.id and r.res_code = 'iron'), 0) > (select d.start_amount from public.resource_defs d where d.code = 'iron') then 'iron_above_baseline'
  end as reason,
  (select min(l.granted_at) from _rc_ledger l where l.empire_id = e.id and l.kind = 'starter') as ledger_ts
from public.empires e
left join public.v2_econ_state s on s.empire_id = e.id
where s.starter_granted_at is null;
delete from _rc_targets where reason is null;
\echo === معاينة: إمبراطوريات ستُوسَم (لن تتلقى حزمة البداية مجددًا) حسب السبب ===
select reason, count(*) from _rc_targets group by 1 order by 1;
\if :{?apply}
insert into public.v2_econ_state (empire_id, starter_granted_at)
  select empire_id, coalesce(ledger_ts, now()) from _rc_targets
  on conflict (empire_id) do update set starter_granted_at = excluded.starter_granted_at where public.v2_econ_state.starter_granted_at is null;
\echo === تم التطبيق ===
commit;
\else
\echo === معاينة فقط: لم يتغيّر شيء (أضف -v apply=1 للتطبيق) ===
rollback;
\endif
