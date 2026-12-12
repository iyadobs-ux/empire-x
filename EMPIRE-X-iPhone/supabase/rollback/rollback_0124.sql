-- التراجع: استعادة v2_season_close من 0121 وحذف الدوال الجديدة (أعمدة status/note تبقى؛ لا حذف بيانات)
drop function if exists public.v2_admin_season_resolve(uuid, int, text, int, boolean, text);
drop function if exists public.v2_admin_season_held(uuid);
drop function if exists public.v2_season_eligible(uuid, timestamptz);
create or replace function public.v2_season_close(p_server uuid) returns int language plpgsql security definer set search_path = public as $$
declare created timestamptz; sd int := v2_num('v2.season_days', 90)::int; cur int; s int; c text; r record; n int := 0; rw numeric; endt timestamptz; cnt int;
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
   for r in select e.id, row_number() over (order by v2_rank_score(e.id, c) desc, e.created_at) rk from empires e where e.server_id = p_server and e.created_at < endt order by 2 limit 3 loop
    rw := v2_num('v2.season_award_' || r.rk, 5000);
    insert into v2_season_awards (server_id, season, cat, rank, empire_id, reward) values (p_server, s, c, r.rk, r.id, rw) on conflict do nothing;
    perform v2_ind_gold(r.id, rw); perform v2_rep_add(r.id, case r.rk when 1 then 2 when 2 then 1 else 0.5 end);
    perform v2_notify(r.id, 'reward', '🏅 وسام الموسم ' || s, 'المركز ' || r.rk || ' في تصنيف ' || c || ' (+' || rw || ' ذهب). تقدمك محفوظ بالكامل.', 'season:' || s); n := n + 1;
   end loop;
  end loop;
  insert into v2_season_closed values (p_server, s, true);
 end loop;
 return n;
end $$;
revoke all on function public.v2_season_close(uuid) from public, anon, authenticated;
