-- 0109: استبعاد الحسابات الاصطناعية من التحليلات (دون حذفها) + إشارات سلوكية لاكتشاف الحسابات المتعددة (مراجعة بشرية فقط، لا حظر تلقائي ولا اعتماد على IP وحده).
begin;
create table if not exists public.v2_synthetic (user_id uuid primary key, note text, created_at timestamptz not null default now());
alter table public.v2_synthetic enable row level security;
revoke all on public.v2_synthetic from anon, authenticated;
insert into public.v2_synthetic(user_id,note) values ('99999999-9999-9999-9999-999999999999','v2-smoke synthetic test account') on conflict do nothing;

create table if not exists public.v2_devices (user_id uuid not null, fp_hash text not null, first_at timestamptz not null default now(), last_at timestamptz not null default now(), hits int not null default 1, primary key (user_id, fp_hash));
create table if not exists public.v2_flags (id bigserial primary key, empire_id uuid not null references public.empires(id) on delete cascade, kind text not null, score int not null, detail jsonb not null default '{}', status text not null default 'open' check (status in ('open','cleared','confirmed')),
  created_at timestamptz not null default now(), resolved_at timestamptz, resolved_note text, unique (empire_id, kind, status));
alter table public.v2_devices enable row level security; alter table public.v2_flags enable row level security;
revoke all on public.v2_devices, public.v2_flags from anon, authenticated;

-- العميل يرسل بصمة جهاز غير شخصية (تُجزَّأ على الخادم). مجرد إشارة، لا تُستخدم وحدها لأي عقوبة.
create or replace function public.v2_device_ping(p_fp text) returns void language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); h text; begin
  if uid is null or p_fp is null or length(p_fp) < 8 or length(p_fp) > 200 then return; end if;
  h := md5('v2dev:' || p_fp);
  insert into v2_devices(user_id, fp_hash) values (uid, h) on conflict (user_id, fp_hash) do update set last_at = now(), hits = v2_devices.hits + 1; end $$;

-- مسح الإشارات: يجمع عدة مؤشرات سلوكية، ويسجّل علمًا للمراجعة عند تجاوز حد النقاط (>=3 مؤشرات مستقلة تمنح 60+)
create or replace function public.v2_scan_abuse() returns int language plpgsql security definer set search_path = public, pg_temp as $$
declare n int := 0; r record; sc int; det jsonb; begin
  perform _admin_require('players.view');
  for r in select e.id eid, e.user_id uid from empires e where e.user_id not in (select user_id from v2_synthetic) loop
    sc := 0; det := '{}';
    -- 1) جهاز مشترك مع حساب آخر (25)
    if exists (select 1 from v2_devices a join v2_devices b on b.fp_hash = a.fp_hash and b.user_id <> a.user_id where a.user_id = r.uid) then sc := sc + 25; det := det || '{"shared_device":true}'; end if;
    -- 2) مساعدات أحادية الاتجاه متكررة إلى نفس الإمبراطورية (>=5 عمليات و>=90% من مساعداته لمتلقٍ واحد) (25)
    if (select count(*) from v2_aid_log where from_empire = r.eid and at > now() - interval '7 days') >= 5
       and (select max(c)::numeric / sum(c) from (select count(*) c from v2_aid_log where from_empire = r.eid and at > now() - interval '7 days' group by to_empire) q) >= 0.9
       and not exists (select 1 from v2_aid_log x where x.to_empire = r.eid and x.at > now() - interval '7 days') then sc := sc + 25; det := det || '{"one_way_aid":true}'; end if;
    -- 3) تجارة متكررة مع نفس الطرف بأسعار على حافة النطاق (>=4 صفقات مع طرف واحد) (20)
    if (select coalesce(max(c),0) from (select count(*) c from v2_trade_offers where seller = r.eid and status = 'sold' and closed_at > now() - interval '7 days' group by buyer) q) >= 4 then sc := sc + 20; det := det || '{"repeat_trade_partner":true}'; end if;
    -- 4) هجمات مزرعة: >=5 انتصارات على نفس المدافع الأضعف خلال 7 أيام (20)
    if (select coalesce(max(c),0) from (select count(*) c from v2_battles where attacker = r.eid and win and at > now() - interval '7 days' group by defender) q) >= 5 then sc := sc + 20; det := det || '{"farming":true}'; end if;
    -- 5) ساكن بلا نشاط ويستقبل موارد (نشاط منخفض + استلام مساعدات) (15)
    if exists (select 1 from v2_aid_log where to_empire = r.eid and at > now() - interval '7 days') and not exists (select 1 from empire_state s where s.empire_id = r.eid and s.last_seen_at > now() - interval '3 days') then sc := sc + 15; det := det || '{"idle_receiver":true}'; end if;
    if sc >= 60 then
      insert into v2_flags(empire_id, kind, score, detail) values (r.eid, 'multi_account', sc, det) on conflict (empire_id, kind, status) do update set score = excluded.score, detail = excluded.detail; n := n + 1; end if;
  end loop; return n; end $$;

create or replace function public.v2_admin_flags() returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
begin perform _admin_require('players.view');
  return coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'empire', e.name, 'kind', f.kind, 'score', f.score, 'detail', f.detail, 'status', f.status, 'at', f.created_at) order by f.created_at desc) from v2_flags f join empires e on e.id = f.empire_id), '[]'); end $$;

create or replace function public.v2_admin_flag_resolve(p_id bigint, p_status text, p_reason text) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
begin perform _admin_require('players.review'); perform _admin_reason(p_reason);
  if p_status not in ('cleared','confirmed') then raise exception 'STATE_INVALID'; end if;
  update v2_flags set status = p_status, resolved_at = now(), resolved_note = p_reason where id = p_id and status = 'open'; if not found then raise exception 'FLAG_NOT_FOUND'; end if;
  perform _admin_audit('v2.flag.resolve','flag',p_id::text,null,to_jsonb(p_status),p_reason); return jsonb_build_object('ok', true); end $$;

-- استبعاد الاصطناعي من التحليلات وقوائم اللاعبين (يعاد تعريف الدالتين)
create or replace function public.v2_admin_analytics() returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members; tot int; r jsonb; begin
  m := _admin_require('analytics.view'); select count(*) into tot from empires where user_id not in (select user_id from v2_synthetic);
  r := jsonb_build_object('empires', tot, 'excluded_synthetic', (select count(*) from v2_synthetic),
   'dau', (select count(*) from empire_state s join empires e on e.id=s.empire_id where e.user_id not in (select user_id from v2_synthetic) and s.last_seen_at > now() - interval '24 hours'),
   'wau', (select count(*) from empire_state s join empires e on e.id=s.empire_id where e.user_id not in (select user_id from v2_synthetic) and s.last_seen_at > now() - interval '7 days'),
   'mau', (select count(*) from empire_state s join empires e on e.id=s.empire_id where e.user_id not in (select user_id from v2_synthetic) and s.last_seen_at > now() - interval '30 days'),
   'retention_note', 'تقريبي: عودة اللاعب بعد n يوم من التأسيس (آخر ظهور ≥ تأسيس+n)',
   'd1', (select count(*) from empires e join empire_state s on s.empire_id = e.id where e.user_id not in (select user_id from v2_synthetic) and e.created_at < now() - interval '1 day' and s.last_seen_at >= e.created_at + interval '1 day'), 'd1_base', (select count(*) from empires e where e.user_id not in (select user_id from v2_synthetic) and e.created_at < now() - interval '1 day'),
   'd7', (select count(*) from empires e join empire_state s on s.empire_id = e.id where e.user_id not in (select user_id from v2_synthetic) and e.created_at < now() - interval '7 days' and s.last_seen_at >= e.created_at + interval '7 days'), 'd7_base', (select count(*) from empires e where e.user_id not in (select user_id from v2_synthetic) and e.created_at < now() - interval '7 days'),
   'd30', (select count(*) from empires e join empire_state s on s.empire_id = e.id where e.user_id not in (select user_id from v2_synthetic) and e.created_at < now() - interval '30 days' and s.last_seen_at >= e.created_at + interval '30 days'), 'd30_base', (select count(*) from empires e where e.user_id not in (select user_id from v2_synthetic) and e.created_at < now() - interval '30 days'),
   'revenue_sandbox_sar', (select coalesce(sum(amount_sar),0) from v2_purchases where status = 'paid' and user_id not in (select user_id from v2_synthetic)), 'paying', (select count(distinct user_id) from v2_purchases where status = 'paid' and user_id not in (select user_id from v2_synthetic)),
   'arpu_sandbox', case when tot = 0 then 0 else round((select coalesce(sum(amount_sar),0) from v2_purchases where status = 'paid' and user_id not in (select user_id from v2_synthetic)) / tot, 2) end,
   'battles_24h', (select count(*) from v2_battles b join empires e on e.id=b.attacker where e.user_id not in (select user_id from v2_synthetic) and b.at > now() - interval '24 hours'),
   'trades_24h', (select count(*) from v2_trade_offers t join empires e on e.id=t.seller where e.user_id not in (select user_id from v2_synthetic) and t.status = 'sold' and t.closed_at > now() - interval '24 hours'),
   'alliances', (select count(*) from v2_alliances), 'protected', (select count(*) from empire_state s join empires e on e.id=s.empire_id where e.user_id not in (select user_id from v2_synthetic) and s.protection_state in ('active','expiring')),
   'ftue_done', (select count(*) from empire_state s join empires e on e.id=s.empire_id where e.user_id not in (select user_id from v2_synthetic) and s.ftue_completed_at is not null),
   'open_flags', (select count(*) from v2_flags where status = 'open'));
  return r; end $$;

create or replace function public.v2_admin_players_all(p_q text, p_include_synthetic boolean) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members; begin m := _admin_require('players.view');
  return coalesce((select jsonb_agg(x) from (select jsonb_build_object('id', e.id, 'name', e.name, 'server', e.server_id, 'style', e.ruler_style, 'hq', s.hq_level, 'power', s.power, 'protection', s.protection_state, 'created', e.created_at, 'last_seen', s.last_seen_at, 'synthetic', e.user_id in (select user_id from v2_synthetic)) x
    from empires e join empire_state s on s.empire_id = e.id where (p_include_synthetic or e.user_id not in (select user_id from v2_synthetic)) and (p_q is null or e.name ilike '%' || p_q || '%') order by s.power desc limit 50) q), '[]'); end $$;
create or replace function public.v2_admin_players(p_q text) returns jsonb language sql security definer set search_path = public, pg_temp as $$ select public.v2_admin_players_all(p_q, false) $$;
revoke all on function public.v2_device_ping(text), public.v2_scan_abuse(), public.v2_admin_flags(), public.v2_admin_flag_resolve(bigint,text,text), public.v2_admin_players_all(text,boolean), public.v2_admin_players(text) from public, anon;
grant execute on function public.v2_device_ping(text), public.v2_scan_abuse(), public.v2_admin_flags(), public.v2_admin_flag_resolve(bigint,text,text), public.v2_admin_players_all(text,boolean), public.v2_admin_players(text) to authenticated;

-- قراءة إدارية عبر RPC (RLS يمنع الإدارة من قراءة بيانات الغير مباشرة)
create or replace function public.v2_admin_settings() returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
begin perform _admin_require('economy.view'); return coalesce((select jsonb_object_agg(key, value) from game_settings where key like 'v2.%'), '{}'); end $$;
create or replace function public.v2_admin_events() returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
begin perform _admin_require('events.view'); return coalesce((select jsonb_agg(to_jsonb(e) order by e.id desc) from (select * from v2_events order by id desc limit 50) e), '[]'); end $$;
create or replace function public.v2_admin_shop() returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
begin perform _admin_require('store.view'); return jsonb_build_object('defs', coalesce((select jsonb_agg(to_jsonb(d) order by d.sort) from v2_shop_defs d), '[]'),
  'purchases', coalesce((select jsonb_agg(to_jsonb(p) - 'receipt' order by p.id desc) from (select * from v2_purchases order by id desc limit 50) p), '[]')); end $$;
revoke all on function public.v2_admin_settings(), public.v2_admin_events(), public.v2_admin_shop() from public, anon;
grant execute on function public.v2_admin_settings(), public.v2_admin_events(), public.v2_admin_shop() to authenticated;
commit;
