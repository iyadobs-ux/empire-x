-- 0124: حماية جوائز الموسم من تعدد الحسابات دون معاقبة المشتركين في الشبكة.
-- المبادئ: (1) لا IP ولا شبكة؛ فقط إشارات سلوكية موجودة (0109) (2) المؤكَّد فقط يُستبعد، والمشتبه به يُعلَّق للمراجعة ولا يُحرم تلقائيًا
-- (3) جهاز مشترك داخل نفس الفئة العليا يعلّق الأدنى رتبة (قد يكون عائلة) حتى يراجعه المدير (4) حد أدنى لعمر الدولة ونشاطها.
alter table public.v2_season_awards add column if not exists status text not null default 'paid' check (status in ('paid','held','denied'));
alter table public.v2_season_awards add column if not exists note text;
alter table public.v2_season_awards add column if not exists resolved_at timestamptz;

create or replace function public.v2_season_eligible(p_empire uuid, p_endt timestamptz) returns text language plpgsql stable security definer set search_path = public as $$
declare e empires; begin
  select * into e from empires where id = p_empire; if not found then return 'denied'; end if;
  if exists (select 1 from v2_synthetic where user_id = e.user_id) then return 'denied'; end if;
  if exists (select 1 from v2_flags where empire_id = p_empire and kind = 'multi_account' and status = 'confirmed') then return 'denied'; end if;
  if e.created_at > p_endt - make_interval(days => v2_num('v2.season_min_age_days', 7)::int) then return 'young'; end if;
  if not exists (select 1 from empire_state s where s.empire_id = p_empire and s.last_seen_at > now() - make_interval(days => v2_num('v2.season_active_days', 14)::int)) then return 'inactive'; end if;
  if exists (select 1 from v2_flags where empire_id = p_empire and kind = 'multi_account' and status = 'open') then return 'held'; end if;
  return 'ok'; end $$;
revoke all on function public.v2_season_eligible(uuid, timestamptz) from public, anon, authenticated;

create or replace function public.v2_season_close(p_server uuid) returns int language plpgsql security definer set search_path = public as $$
declare created timestamptz; sd int := v2_num('v2.season_days', 90)::int; cur int; s int; c text; r record; n int := 0; rw numeric; endt timestamptz; cnt int; rk int; st text; uid uuid; claimed text[]; fps text[];
begin
 perform pg_advisory_xact_lock(hashtext('season' || p_server::text));
 select created_at into created from servers where id = p_server; if created is null then return 0; end if;
 cur := floor(extract(epoch from (now() - created)) / 86400)::int / sd + 1;
 for s in 1..(cur - 1) loop
  if exists (select 1 from v2_season_closed where server_id = p_server and season = s) then continue; end if;
  endt := created + make_interval(days => s * sd);
  select count(*) into cnt from empires where server_id = p_server and created_at < endt;
  if cnt < v2_num('v2.season_min_empires', 5) then insert into v2_season_closed values (p_server, s, false); continue; end if;
  foreach c in array array['mil','eco','pol','ind','tech'] loop
   rk := 0; claimed := '{}';
   for r in select e.id, e.user_id from empires e where e.server_id = p_server and e.created_at < endt order by v2_rank_score(e.id, c) desc, e.created_at, e.id limit 60 loop
    exit when rk >= 3;
    st := v2_season_eligible(r.id, endt);
    if st in ('denied', 'young', 'inactive') then continue; end if;
    select coalesce(array_agg(fp_hash), '{}') into fps from v2_devices where user_id = r.user_id;
    if st = 'ok' and fps && claimed then st := 'held'; end if;   -- جهاز مشترك مع فائز أعلى في نفس الفئة: تعليق للمراجعة لا حرمان
    claimed := claimed || fps; rk := rk + 1;
    rw := v2_num('v2.season_award_' || rk, 5000);
    if st = 'ok' then
     insert into v2_season_awards (server_id, season, cat, rank, empire_id, reward, status) values (p_server, s, c, rk, r.id, rw, 'paid') on conflict do nothing;
     if found then perform v2_ind_gold(r.id, rw); perform v2_rep_add(r.id, case rk when 1 then 2 when 2 then 1 else 0.5 end);
      perform v2_notify(r.id, 'reward', '🏅 وسام الموسم ' || s, 'المركز ' || rk || ' في تصنيف ' || c || ' (+' || rw || ' ذهب). تقدمك محفوظ بالكامل.', 'season:' || s); n := n + 1; end if;
    else
     insert into v2_season_awards (server_id, season, cat, rank, empire_id, reward, status, note) values (p_server, s, c, rk, r.id, rw, 'held', st) on conflict do nothing;
     if found then perform v2_notify(r.id, 'reward', '🏅 وسام الموسم ' || s, 'المركز ' || rk || ' في تصنيف ' || c || ': الجائزة قيد المراجعة الروتينية وستصلك عند اكتمالها. تقدمك محفوظ.', 'season:' || s); end if;
    end if;
   end loop;
  end loop;
  insert into v2_season_closed values (p_server, s, true);
 end loop;
 return n;
end $$;
revoke all on function public.v2_season_close(uuid) from public, anon, authenticated;

create or replace function public.v2_admin_season_held(p_server uuid) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
begin perform _admin_require('players.view');
  return coalesce((select jsonb_agg(jsonb_build_object('season', a.season, 'cat', a.cat, 'rank', a.rank, 'empire_id', a.empire_id, 'empire', e.name, 'reward', a.reward, 'note', a.note, 'at', a.at) order by a.at desc) from v2_season_awards a join empires e on e.id = a.empire_id where a.server_id = p_server and a.status = 'held'), '[]'); end $$;

create or replace function public.v2_admin_season_resolve(p_server uuid, p_season int, p_cat text, p_rank int, p_release boolean, p_reason text) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare a v2_season_awards; begin
  perform _admin_require('players.review'); perform _admin_reason(p_reason);
  select * into a from v2_season_awards where server_id = p_server and season = p_season and cat = p_cat and rank = p_rank for update;
  if not found or a.status <> 'held' then raise exception 'AWARD_NOT_HELD'; end if;
  if p_release then
    update v2_season_awards set status = 'paid', resolved_at = now() where server_id = p_server and season = p_season and cat = p_cat and rank = p_rank;
    perform v2_ind_gold(a.empire_id, a.reward); perform v2_rep_add(a.empire_id, case p_rank when 1 then 2 when 2 then 1 else 0.5 end);
    perform v2_notify(a.empire_id, 'reward', '🏅 اكتملت مراجعة جائزتك', 'صُرفت جائزة الموسم ' || p_season || ' (+' || a.reward || ' ذهب).', 'season:' || p_season);
  else update v2_season_awards set status = 'denied', resolved_at = now() where server_id = p_server and season = p_season and cat = p_cat and rank = p_rank; end if;
  perform _admin_audit('v2.season.resolve', 'season', p_server::text || ':' || p_season || ':' || p_cat || ':' || p_rank, null, to_jsonb(p_release), p_reason);
  return jsonb_build_object('ok', true, 'released', p_release); end $$;

-- صلاحيات: دوال الإدارة للمصادَقين فقط (الفحص الإداري داخلي)؛ ممنوعة على anon
revoke all on function public.v2_admin_season_held(uuid) from public, anon;
revoke all on function public.v2_admin_season_resolve(uuid, int, text, int, boolean, text) from public, anon;
grant execute on function public.v2_admin_season_held(uuid) to authenticated;
grant execute on function public.v2_admin_season_resolve(uuid, int, text, int, boolean, text) to authenticated;
