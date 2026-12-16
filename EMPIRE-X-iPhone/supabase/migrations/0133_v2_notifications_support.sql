-- 0133: الإشعارات (فئات، قراءة/حذف، إعدادات، أحداث فعلية) + الدعم (أولوية عند الإنشاء، إغلاق/إعادة فتح من اللاعب).
-- يتطلب 0010/0011/0013 (RBAC + الإشعارات الكاملة + التذاكر). لا يغيّر الاقتصاد.
begin;
alter table public.notifications add column if not exists cat text;
create table if not exists public.v2_notif_hidden (user_id uuid not null, notification_id bigint not null, at timestamptz not null default now(), primary key (user_id, notification_id));
alter table public.v2_notif_hidden enable row level security; revoke all on public.v2_notif_hidden from anon, authenticated;
create index if not exists notifications_player_idx on public.notifications (user_id, scheduled_at desc) where target = 'player';

create or replace function public.v2_notify_cat(p_empire uuid, p_cat text, p_title text, p_body text, p_ref text) returns void language plpgsql security definer set search_path = public as $$
begin
  insert into notifications (target, user_id, kind, title, body, ref_type, ref_id, cat)
  select 'player', e.user_id, case when p_cat = 'attack' then 'warning' else 'system' end, p_title, p_body, 'v2', p_ref, p_cat from empires e where e.id = p_empire;
end $$;
revoke all on function public.v2_notify_cat(uuid,text,text,text,text) from public, anon, authenticated;

create or replace function public.v2_notif_cat_of(p_kind text, p_cat text) returns text language sql immutable set search_path=public, pg_temp as $$
  select coalesce(p_cat, case p_kind when 'event' then 'event' when 'reward' then 'event' when 'mission' then 'event' when 'warning' then 'attack' else 'system' end) $$;

-- القائمة: الفئة اختيارية، مع استبعاد المحذوف والفئات المكتومة
create or replace function public.v2_notifications(p_cat text default null, p_unread boolean default false, p_limit int default 50) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid(); muted jsonb;
begin
  if uid is null then raise exception 'AUTH_REQUIRED'; end if;
  select coalesce(prefs->'notif_muted', '[]') into muted from v2_prefs where user_id = uid; muted := coalesce(muted, '[]');
  return coalesce((select jsonb_agg(x order by x.at desc) from (
    select n.id, n.title, n.body, n.scheduled_at at, v2_notif_cat_of(n.kind, n.cat) cat, n.ref_id,
           exists (select 1 from notification_reads r where r.notification_id = n.id and r.user_id = uid) as read
      from notifications n
     where n.canceled_at is null and n.scheduled_at <= now() and (n.expires_at is null or n.expires_at > now())
       and (n.kind <> 'marketing' or coalesce((select marketing from player_prefs where user_id = uid), false))
       and ((n.target = 'player' and n.user_id = uid) or n.target = 'all'
            or (n.target = 'server' and exists (select 1 from server_players sp where sp.user_id = uid and sp.server_id = n.server_id))
            or (n.target = 'country' and exists (select 1 from server_players sp where sp.user_id = uid and sp.country_id = n.country_id and (n.server_id is null or sp.server_id = n.server_id))))
       and not exists (select 1 from v2_notif_hidden h where h.user_id = uid and h.notification_id = n.id)
       and (p_cat is null or v2_notif_cat_of(n.kind, n.cat) = p_cat)
       and not (muted ? v2_notif_cat_of(n.kind, n.cat))
       and (not p_unread or not exists (select 1 from notification_reads r where r.notification_id = n.id and r.user_id = uid))
     order by n.scheduled_at desc limit least(greatest(coalesce(p_limit, 50), 1), 100)) x), '[]');
end $$;

create or replace function public.v2_notif_count() returns int language plpgsql stable security definer set search_path = public as $$
begin return coalesce(jsonb_array_length(v2_notifications(null, true, 100)), 0); end $$;

create or replace function public.v2_notif_delete(p_ids bigint[]) returns int language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); n int;
begin
  if uid is null then raise exception 'AUTH_REQUIRED'; end if;
  if p_ids is null or cardinality(p_ids) > 200 then raise exception 'BAD_VALUE'; end if;
  insert into v2_notif_hidden (user_id, notification_id) select uid, id from notifications where id = any (p_ids) and (user_id = uid or target <> 'player') on conflict do nothing;
  get diagnostics n = row_count; return n;
end $$;

create or replace function public.v2_notif_prefs(p_muted text[] default null) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); allc text[] := array['build','research','attack','trade','event','system'];
begin
  if uid is null then raise exception 'AUTH_REQUIRED'; end if;
  if p_muted is not null then
    if exists (select 1 from unnest(p_muted) c where c <> all (allc)) then raise exception 'BAD_VALUE'; end if;
    insert into v2_prefs (user_id, prefs) values (uid, jsonb_build_object('notif_muted', to_jsonb(p_muted)))
      on conflict (user_id) do update set prefs = v2_prefs.prefs || jsonb_build_object('notif_muted', to_jsonb(p_muted)), updated_at = now();
  end if;
  return jsonb_build_object('categories', to_jsonb(allc), 'muted', coalesce((select prefs->'notif_muted' from v2_prefs where user_id = uid), '[]'));
end $$;

-- أحداث فعلية (محفّزات) — لا تغيّر منطق اللعبة
create or replace function public.v2_trg_build_notify() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.state = 'done' and old.state is distinct from 'done' then
    perform v2_notify_cat(new.empire_id, 'build', '🏗️ اكتمل البناء', coalesce((select name_ar from building_defs where code = new.building_code), new.building_code) || ' → مستوى ' || new.to_level, 'build:' || new.id);
  end if; return new;
end $$;
drop trigger if exists v2_build_done_notify on public.build_queue;
create trigger v2_build_done_notify after update of state on public.build_queue for each row execute function public.v2_trg_build_notify();

create or replace function public.v2_trg_battle_notify() returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform v2_notify_cat(new.defender, 'attack', case when new.win then '⚔️ تعرّضت لهجوم ناجح' else '🛡️ صددت هجومًا' end,
    case when new.win then 'خسرت جزءًا من الموارد والجنود — راجع الدفاع والدرع' else 'فشل المهاجم أمام دفاعاتك' end, 'battle:' || new.id);
  return new;
end $$;
drop trigger if exists v2_battle_notify on public.v2_battles;
create trigger v2_battle_notify after insert on public.v2_battles for each row execute function public.v2_trg_battle_notify();

create or replace function public.v2_trg_rsch_notify() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.level > coalesce(old.level, 0) then perform v2_notify_cat(new.empire_id, 'research', '🔬 اكتمل بحث', 'المسار ' || new.track || ' → مستوى ' || new.level, 'rsch:' || new.track || ':' || new.level); end if; return new;
end $$;
drop trigger if exists v2_rsch_notify on public.v2_rsch;
create trigger v2_rsch_notify after update of level on public.v2_rsch for each row execute function public.v2_trg_rsch_notify();

create or replace function public.v2_trg_trade_notify() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status <> 'open' and old.status = 'open' then perform v2_notify_cat(new.seller, 'trade', '🤝 تحديث عرض تجاري', 'العرض أصبح: ' || new.status, 'trade:' || new.id); end if; return new;
end $$;
drop trigger if exists v2_trade_notify on public.v2_trade_offers;
create trigger v2_trade_notify after update of status on public.v2_trade_offers for each row execute function public.v2_trg_trade_notify();

create or replace function public.v2_trg_treaty_notify() returns trigger language plpgsql security definer set search_path = public as $$
begin perform v2_notify_cat(new.b, 'trade', '📜 اقتراح معاهدة', 'وصلك اقتراح معاهدة جديد', 'treaty:' || new.id); return new; end $$;
drop trigger if exists v2_treaty_notify on public.v2_treaties;
create trigger v2_treaty_notify after insert on public.v2_treaties for each row when (new.status = 'pending') execute function public.v2_trg_treaty_notify();

-- الدعم: أولوية عند الإنشاء (urgent للموظفين فقط) + إغلاق/إعادة فتح من اللاعب
create or replace function public.player_ticket_create2(p_category text, p_subject text, p_body text, p_priority text default 'normal', p_server uuid default null) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare r jsonb;
begin
  if p_priority not in ('low','normal','high') then raise exception 'BAD_VALUE'; end if;
  r := player_ticket_create(p_category, p_subject, p_body, p_server);
  update tickets set priority = p_priority where id = (r->>'id')::bigint and user_id = auth.uid();
  return r || jsonb_build_object('priority', p_priority);
end $$;
create or replace function public.player_ticket_close(p_ticket bigint) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  update tickets set status = 'closed', updated_at = now(), resolved_at = coalesce(resolved_at, now()) where id = p_ticket and user_id = auth.uid() and status <> 'closed';
  if not found then raise exception 'NOT_FOUND'; end if;
end $$;
create or replace function public.player_ticket_reopen(p_ticket bigint) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare t tickets;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into t from tickets where id = p_ticket and user_id = auth.uid() for update; if not found then raise exception 'NOT_FOUND'; end if;
  if t.status not in ('closed','resolved') then raise exception 'NOT_CLOSED'; end if;
  if t.updated_at < now() - interval '7 days' then raise exception 'REOPEN_WINDOW'; end if;
  if (select count(*) from ticket_messages where ticket_id = p_ticket and author = auth.uid() and body = '[reopen]') >= 3 then raise exception 'REOPEN_LIMIT'; end if;
  insert into ticket_messages (ticket_id, author, body) values (p_ticket, auth.uid(), '[reopen]');
  update tickets set status = 'open', updated_at = now() where id = p_ticket;
end $$;
revoke all on function public.v2_notifications(text,boolean,int), public.v2_notif_count(), public.v2_notif_delete(bigint[]), public.v2_notif_prefs(text[]),
  public.player_ticket_create2(text,text,text,text,uuid), public.player_ticket_close(bigint), public.player_ticket_reopen(bigint) from public, anon;
grant execute on function public.v2_notifications(text,boolean,int), public.v2_notif_count(), public.v2_notif_delete(bigint[]), public.v2_notif_prefs(text[]),
  public.player_ticket_create2(text,text,text,text,uuid), public.player_ticket_close(bigint), public.player_ticket_reopen(bigint) to authenticated;
commit;
