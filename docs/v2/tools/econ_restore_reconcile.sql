-- مصالحة سجل المكافآت بعد أي استعادة (0140/0141). محلي/يدوي: يُشغَّل بـ psql على القاعدة المستعادة بعد موافقة المالك. لا يحذف شيئًا ولا يمنح موارد ولا يحرم لاعبًا أبدًا.
-- قاعدة الأدلة: رصيد الحديد فوق 25000 وحده ليس دليلًا على استلام الحزمة ولا يؤدي أبدًا إلى وسم/حرمان. الحالات غير المؤكدة تُسجَّل فقط للمراجعة اليدوية (جدول v2_restore_review + تقرير)
--   بلا وسم starter_granted_at وبلا أي عقوبة. الوسم (منع إعادة المنح) يتم فقط بدليل قوي: صف في الدفتر الخارجي CSV أو الداخلي، أو إمبراطورية أقدم من نافذة الحزمة (لن تستلمها أصلًا).
-- الاستخدام (psql 16):
--   تركيب دفتر المكافآت الإلحاقي + المشغّل (مرة واحدة):  psql -v mode=install -f econ_restore_reconcile.sql
--   تصدير الدفتر خارج القاعدة (دوري، ثم sha256sum للملف): psql -q -v mode=export -f econ_restore_reconcile.sql > /safe/ledger.csv
--   معاينة المصالحة (افتراضي، لا تغيير):                   psql [-v ledger_csv=1 < /safe/ledger.csv] -f econ_restore_reconcile.sql   # الدفتر الخارجي عبر stdin
--   تطبيق المصالحة:                                       psql -v apply=1 [-v ledger_csv=1 < ledger.csv] -f econ_restore_reconcile.sql
--   تصدير قائمة المراجعة اليدوية CSV:                      psql -q -v mode=review -f econ_restore_reconcile.sql > review.csv
-- بعد المراجعة اليدوية: لإقرار منح سابق ضع الوسم يدويًا (insert into v2_econ_state(empire_id,starter_granted_at) values (...) on conflict (empire_id) do update set starter_granted_at=excluded.starter_granted_at)
--   ثم update v2_restore_review set resolved_at=now(), note='...' where empire_id=...  (الإجراء لا يفعل ذلك آليًا).
-- الإجراء يؤدي فقط إلى «وسم» الحالات القوية، ولا يغيّر أي رصيد.
\if :{?mode} \else \set mode reconcile \endif
\set ON_ERROR_STOP on

SELECT (:'mode' = 'install') AS m_install, (:'mode' = 'export') AS m_export, (:'mode' = 'review') AS m_review \gset
\if :m_install
begin;
create table if not exists public.v2_econ_state (empire_id uuid primary key references public.empires(id) on delete cascade, iron_settled_at timestamptz not null default now(), starter_granted_at timestamptz, iron_paid numeric not null default 0);
alter table public.v2_econ_state add column if not exists starter_iron_granted numeric not null default 0;   -- الممنوح فعليًا (موسوم مصالحة = 0 => لا قفل ولا حرمان)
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
\if :m_review
\copy (select empire_id, reason, iron, logged_at, resolved_at, note from public.v2_restore_review order by id) to pstdout csv header
\quit
\endif

-- ===== مصالحة =====
begin;
create table if not exists public.v2_econ_state (empire_id uuid primary key references public.empires(id) on delete cascade, iron_settled_at timestamptz not null default now(), starter_granted_at timestamptz, iron_paid numeric not null default 0);
alter table public.v2_econ_state add column if not exists starter_iron_granted numeric not null default 0;   -- الممنوح فعليًا (موسوم مصالحة = 0 => لا قفل ولا حرمان)
create temp table _rc_ledger (empire_id uuid, kind text, granted_at timestamptz) on commit drop;
\if :{?ledger_csv}
\copy _rc_ledger from pstdin csv header
\endif
create temp table _rc_dbl (empire_id uuid) on commit drop;
do $f$ begin if to_regclass('public.v2_reward_ledger') is not null then execute $q$insert into _rc_dbl select empire_id from public.v2_reward_ledger where kind = 'starter'$q$; end if; end $f$;
-- الأدلة القوية فقط تُوسَم: (1) في الدفتر الخارجي/الداخلي  (2) أقدم من نافذة الحزمة (لن تستلمها أصلًا)
create temp table _rc_targets on commit drop as
select e.id as empire_id,
  case when exists (select 1 from _rc_ledger l where l.empire_id = e.id and l.kind = 'starter') then 'ledger_csv'
       when exists (select 1 from _rc_dbl l where l.empire_id = e.id) then 'ledger_db'
       when now() > e.created_at + make_interval(days => coalesce((select (value #>> '{}')::numeric from public.game_settings where key = 'v2.econ_starter_days'), 14)::int) then 'older_than_window'
  end as reason,
  (select min(l.granted_at) from _rc_ledger l where l.empire_id = e.id and l.kind = 'starter') as ledger_ts
from public.empires e
left join public.v2_econ_state s on s.empire_id = e.id
where s.starter_granted_at is null;
delete from _rc_targets where reason is null;
-- غير مؤكد: حديد أعلى من حديد البداية بلا دليل قوي => مراجعة يدوية فقط (لا وسم، لا حرمان، لا تغيير رصيد)
create temp table _rc_review on commit drop as
select e.id as empire_id, 'iron_above_baseline'::text as reason, r.amount as iron
from public.empires e
join public.empire_resources r on r.empire_id = e.id and r.res_code = 'iron'
left join public.v2_econ_state s on s.empire_id = e.id
where s.starter_granted_at is null
  and r.amount > (select d.start_amount from public.resource_defs d where d.code = 'iron')
  and not exists (select 1 from _rc_targets t where t.empire_id = e.id);
\echo === معاينة: إمبراطوريات ستُوسَم بدليل قوي (لن تتلقى حزمة البداية مجددًا) حسب السبب ===
select reason, count(*) from _rc_targets group by 1 order by 1;
\echo === تقرير المراجعة اليدوية (غير مؤكد؛ لا وسم ولا عقوبة؛ تُسجَّل في v2_restore_review عند التطبيق) ===
select reason, count(*) as n, min(iron) as min_iron, max(iron) as max_iron from _rc_review group by 1;
\if :{?apply}
insert into public.v2_econ_state (empire_id, starter_granted_at)
  select empire_id, coalesce(ledger_ts, now()) from _rc_targets
  on conflict (empire_id) do update set starter_granted_at = excluded.starter_granted_at where public.v2_econ_state.starter_granted_at is null;
create table if not exists public.v2_restore_review (id bigserial primary key, empire_id uuid not null, reason text not null, iron numeric, logged_at timestamptz not null default now(), resolved_at timestamptz, note text, unique (empire_id, reason));
alter table public.v2_restore_review enable row level security; revoke all on public.v2_restore_review from public, anon, authenticated;
insert into public.v2_restore_review (empire_id, reason, iron) select empire_id, reason, iron from _rc_review on conflict (empire_id, reason) do nothing;
\echo === تم التطبيق (وُسمت الأدلة القوية فقط؛ وسُجّلت الحالات غير المؤكدة للمراجعة اليدوية دون أي أثر على اللاعبين) ===
commit;
\else
\echo === معاينة فقط: لم يتغيّر شيء (أضف -v apply=1 للتطبيق) ===
rollback;
\endif
