-- EMPIRE X — 0012: المحتوى الحي — الأحداث، المهام، الجوائز وأكواد الهدايا. كل الآثار تُطبَّق وتُتحقق على الخادم، ولا يُقبل أي كود من النماذج.
-- إضافي وآمن للتكرار. التسليم مرة واحدة فقط عبر قيود فريدة + قفل صف اللاعب + معرّف عملية في دفتر الاقتصاد.

insert into public.game_settings(key,value) values ('reward_max_each','100000'),('reward_max_diamonds','5000'),('event_res_max','50000'),('event_stock_pct_max','15'),
 ('reward_two_person','0'),('code_redeem_hour','10') on conflict (key) do nothing;

-- ===== التحقق من الحزم والآثار (قائمة بيضاء فقط)
create or replace function public._res_keys() returns text[] language sql immutable set search_path=public, pg_temp as $$
  select array['gold','food','wood','stone','iron','oil','power','water','fuel','meds','rp'] $$;
-- حزمة جائزة: {"gold":1000,"diamonds":50,"items":[{"type":"badge","id":"founder"}]}
create or replace function public._validate_bundle(b jsonb,p_allow_negative boolean default false) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare k text; v numeric; out jsonb:='{}'; it jsonb; items jsonb:='[]';
begin
  if b is null or jsonb_typeof(b)<>'object' then raise exception 'BAD_BUNDLE'; end if;
  for k in select jsonb_object_keys(b) loop
    if k='items' then
      if jsonb_typeof(b->'items')<>'array' or jsonb_array_length(b->'items')>10 then raise exception 'BAD_BUNDLE'; end if;
      for it in select * from jsonb_array_elements(b->'items') loop
        if coalesce(it->>'type','') not in ('badge','achievement','flag','emblem','cosmetic') or coalesce(it->>'id','') !~ '^[a-z0-9_-]{2,40}$' then raise exception 'BAD_ITEM'; end if;
        items:=items||jsonb_build_array(jsonb_build_object('type',it->>'type','id',it->>'id'));
      end loop;
    elsif k='diamonds' or k = any(public._res_keys()) then
      begin v:=(b->>k)::numeric; exception when others then raise exception 'BAD_BUNDLE'; end;
      if v is null or v<>trunc(v) or (v<0 and not p_allow_negative) or v=0 then raise exception 'BAD_AMOUNT:%',k; end if;
      if abs(v)>(case when k='diamonds' then public.setting('reward_max_diamonds') else public.setting('reward_max_each') end) then raise exception 'AMOUNT_TOO_LARGE:%',k; end if;
      out:=out||jsonb_build_object(k,v);
    else raise exception 'UNKNOWN_KEY:%',k; end if;
  end loop;
  if jsonb_array_length(items)>0 then out:=out||jsonb_build_object('items',items); end if;
  if out='{}'::jsonb then raise exception 'EMPTY_BUNDLE'; end if;
  return out;
end $$;

create table if not exists public.player_items(user_id uuid not null, item_type text not null, item_id text not null, source text, acquired_at timestamptz not null default now(), primary key(user_id,item_type,item_id));
alter table public.player_items enable row level security; revoke all on public.player_items from anon, authenticated;

-- تطبيق حزمة على لاعب في سيرفر: قفل الصف، لا رصيد سالب، معرّف عملية فريد، رفع إصدار الحفظ
create or replace function public._grant_bundle(p_user uuid,p_server uuid,p_bundle jsonb,p_kind text,p_op text,p_detail jsonb) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare r public.server_players; ex public.econ_ledger; st jsonb; k text; v numeric; o numeric; applied jsonb:='{}'; it jsonb; d int:=0;
begin
  select * into ex from public.econ_ledger where user_id=p_user and op_id=p_op; if found then return ex.result||jsonb_build_object('duplicate',true); end if;
  select * into r from public.server_players where user_id=p_user and server_id=p_server for update; if not found then raise exception 'NOT_JOINED'; end if;
  select * into ex from public.econ_ledger where user_id=p_user and op_id=p_op; if found then return ex.result||jsonb_build_object('duplicate',true); end if;
  if r.state is null and exists(select 1 from jsonb_object_keys(p_bundle) bk where bk = any(public._res_keys())) then raise exception 'NO_STATE'; end if;
  st:=coalesce(r.state,'{}'::jsonb); if jsonb_typeof(st->'res')<>'object' then st:=jsonb_set(st,'{res}','{}'::jsonb,true); end if;
  for k in select jsonb_object_keys(p_bundle) loop
    if k = any(public._res_keys()) then v:=(p_bundle->>k)::numeric; o:=coalesce((st->'res'->>k)::numeric,0);
      st:=jsonb_set(st,array['res',k],to_jsonb(greatest(0,o+v)),true); applied:=applied||jsonb_build_object(k,greatest(0,o+v)-o);
    elsif k='diamonds' then d:=(p_bundle->>k)::int; applied:=applied||jsonb_build_object('diamonds',greatest(0,r.diamonds+d)-r.diamonds);
    end if;
  end loop;
  update public.server_players set state=case when r.state is null then r.state else st end,state_version=state_version+1,diamonds=greatest(0,diamonds+d) where id=r.id;
  if p_bundle ? 'items' then for it in select * from jsonb_array_elements(p_bundle->'items') loop
    insert into public.player_items(user_id,item_type,item_id,source) values(p_user,it->>'type',it->>'id',p_kind) on conflict do nothing; applied:=applied||jsonb_build_object('items',p_bundle->'items'); end loop; end if;
  insert into public.econ_ledger(user_id,server_id,op_id,kind,detail,result) values(p_user,p_server,p_op,p_kind,coalesce(p_detail,'{}')||jsonb_build_object('bundle',p_bundle),jsonb_build_object('applied',applied,'version',r.state_version+1));
  return jsonb_build_object('applied',applied,'version',r.state_version+1);
end $$;

-- ===== الاستهداف المشترك {"servers":[uuid],"countries":["sa"],"players":[uuid],"min_level":1,"max_level":100,"new_days":7}
create or replace function public._validate_target(t jsonb) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare o jsonb:='{}'; x text;
begin if t is null then return o; end if; if jsonb_typeof(t)<>'object' then raise exception 'BAD_TARGET'; end if;
  if t ? 'servers' then if jsonb_typeof(t->'servers')<>'array' or jsonb_array_length(t->'servers')>50 then raise exception 'BAD_TARGET'; end if;
    for x in select jsonb_array_elements_text(t->'servers') loop if not exists(select 1 from public.servers where id::text=x) then raise exception 'BAD_TARGET:server'; end if; end loop; o:=o||jsonb_build_object('servers',t->'servers'); end if;
  if t ? 'countries' then if jsonb_typeof(t->'countries')<>'array' or jsonb_array_length(t->'countries')>174 then raise exception 'BAD_TARGET'; end if;
    for x in select jsonb_array_elements_text(t->'countries') loop if x !~ '^[a-z]{2}$' then raise exception 'BAD_TARGET:country'; end if; end loop; o:=o||jsonb_build_object('countries',t->'countries'); end if;
  if t ? 'players' then if jsonb_typeof(t->'players')<>'array' or jsonb_array_length(t->'players')>1000 then raise exception 'BAD_TARGET'; end if;
    for x in select jsonb_array_elements_text(t->'players') loop if not exists(select 1 from public.profiles where id::text=x) then raise exception 'BAD_TARGET:player'; end if; end loop; o:=o||jsonb_build_object('players',t->'players'); end if;
  if t ? 'min_level' then if (t->>'min_level')::int not between 1 and 100 then raise exception 'BAD_TARGET'; end if; o:=o||jsonb_build_object('min_level',(t->>'min_level')::int); end if;
  if t ? 'max_level' then if (t->>'max_level')::int not between 1 and 100 then raise exception 'BAD_TARGET'; end if; o:=o||jsonb_build_object('max_level',(t->>'max_level')::int); end if;
  if t ? 'new_days' then if (t->>'new_days')::int not between 1 and 365 then raise exception 'BAD_TARGET'; end if; o:=o||jsonb_build_object('new_days',(t->>'new_days')::int); end if;
  return o; end $$;
create or replace function public._target_match(t jsonb,sp public.server_players) returns boolean language plpgsql stable security definer set search_path=public, pg_temp as $$
declare lvl int;
begin if t is null or t='{}'::jsonb then return true; end if;
  if t ? 'servers' and not (t->'servers') ? sp.server_id::text then return false; end if;
  if t ? 'countries' and not (t->'countries') ? sp.country_id then return false; end if;
  if t ? 'players' and not (t->'players') ? sp.user_id::text then return false; end if;
  if t ? 'new_days' and sp.created_at<now()-make_interval(days=>(t->>'new_days')::int) then return false; end if;
  if t ? 'min_level' or t ? 'max_level' then lvl:=public.state_level(coalesce(sp.state,'{}'));
    if lvl<coalesce((t->>'min_level')::int,1) or lvl>coalesce((t->>'max_level')::int,100) then return false; end if; end if;
  return true; end $$;

-- ===== الأحداث
create table if not exists public.live_events(id uuid primary key default gen_random_uuid(),
  title_ar text not null, title_en text not null default '', desc_ar text not null default '', desc_en text not null default '', banner text,
  category text not null check (category in ('economic','political','disaster','health','sports','tournament','national','science','resources','energy','trade','seasonal','admin')),
  importance int not null default 2 check (importance between 1 and 4), starts_at timestamptz not null, ends_at timestamptz not null, tz text not null default 'Asia/Riyadh',
  target jsonb not null default '{}', effects jsonb not null default '[]', choices jsonb not null default '[]', notify_on_start boolean not null default true,
  recur text not null default 'none' check (recur in ('none','daily','weekly','monthly')), recur_count int not null default 1 check (recur_count between 1 and 52),
  state text not null default 'draft' check (state in ('draft','published','paused','archived')),
  created_by uuid, created_at timestamptz not null default now(), updated_by uuid, updated_at timestamptz not null default now(), published_by uuid, published_at timestamptz,
  check (ends_at>starts_at));
create table if not exists public.live_event_applied(event_id uuid references public.live_events(id) on delete cascade, occ int not null, server_id uuid not null, applied_at timestamptz not null default now(), primary key(event_id,occ,server_id));
create table if not exists public.live_event_responses(event_id uuid references public.live_events(id) on delete cascade, occ int not null, user_id uuid not null, server_id uuid not null,
  choice text not null, result jsonb, created_at timestamptz not null default now(), primary key(event_id,occ,user_id,server_id));
alter table public.live_events enable row level security; alter table public.live_event_applied enable row level security; alter table public.live_event_responses enable row level security;
revoke all on public.live_events, public.live_event_applied, public.live_event_responses from anon, authenticated;

-- الآثار المسموحة: resource (مرة واحدة لكل لاعب عند الاستجابة)، stock (تعديل أداء سهم/قطاع على الخادم ضمن الحدود)، news (خبر في موجز السيرفر)
create or replace function public._validate_effects(e jsonb,p_resource_only boolean default false) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare x jsonb; o jsonb:='[]'; t text; a numeric;
begin if e is null then return o; end if; if jsonb_typeof(e)<>'array' or jsonb_array_length(e)>8 then raise exception 'BAD_EFFECTS'; end if;
  for x in select * from jsonb_array_elements(e) loop t:=x->>'type';
    if t='resource' then
      if coalesce(x->>'resource','') <> all(public._res_keys()||array['diamonds']) then raise exception 'BAD_EFFECT:resource'; end if;
      begin a:=(x->>'amount')::numeric; exception when others then raise exception 'BAD_EFFECT:amount'; end;
      if a is null or a=0 or a<>trunc(a) or abs(a)>(case when x->>'resource'='diamonds' then public.setting('reward_max_diamonds') else public.setting('event_res_max') end) then raise exception 'BAD_EFFECT:amount'; end if;
      o:=o||jsonb_build_array(jsonb_build_object('type','resource','resource',x->>'resource','amount',a));
    elsif t='stock' and not p_resource_only then
      if not (coalesce(x->>'sector','') in ('national','foreign','all') or exists(select 1 from public.stock_catalog where sym=x->>'sym')) then raise exception 'BAD_EFFECT:stock'; end if;
      begin a:=(x->>'pct')::numeric; exception when others then raise exception 'BAD_EFFECT:pct'; end;
      if a is null or a=0 or abs(a)>public.setting('event_stock_pct_max') then raise exception 'BAD_EFFECT:pct'; end if;
      o:=o||jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('type','stock','sym',x->>'sym','sector',x->>'sector','pct',a)));
    elsif t='news' and not p_resource_only then
      if char_length(coalesce(x->>'text',''))>280 then raise exception 'BAD_EFFECT:news'; end if;
      o:=o||jsonb_build_array(jsonb_build_object('type','news','text',left(coalesce(x->>'text',''),280)));
    else raise exception 'BAD_EFFECT:%',coalesce(t,'?'); end if;
  end loop; return o; end $$;
create or replace function public._validate_choices(c jsonb) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare x jsonb; o jsonb:='[]'; ids text[]:='{}';
begin if c is null then return o; end if; if jsonb_typeof(c)<>'array' or jsonb_array_length(c)>4 then raise exception 'BAD_CHOICES'; end if;
  for x in select * from jsonb_array_elements(c) loop
    if coalesce(x->>'id','') !~ '^[a-z0-9_]{1,20}$' or x->>'id' = any(ids) or char_length(btrim(coalesce(x->>'label_ar','')))<1 or char_length(x->>'label_ar')>80 then raise exception 'BAD_CHOICE'; end if;
    ids:=ids||(x->>'id');
    o:=o||jsonb_build_array(jsonb_build_object('id',x->>'id','label_ar',btrim(x->>'label_ar'),'label_en',left(coalesce(x->>'label_en',''),80),'outcome_ar',left(coalesce(x->>'outcome_ar',''),200),'effects',public._validate_effects(x->'effects',true)));
  end loop; return o; end $$;
-- نافذة التكرار الحالية: occ=-1 إن لم يكن نشطًا
create or replace function public._event_window(e public.live_events,p_at timestamptz default now(),out occ int,out occ_start timestamptz,out occ_end timestamptz) language plpgsql stable set search_path=public, pg_temp as $$
declare step interval; dur interval:=e.ends_at-e.starts_at; k int;
begin occ:=-1; occ_start:=e.starts_at; occ_end:=e.ends_at;
  if e.recur='none' then if p_at>=e.starts_at and p_at<e.ends_at then occ:=0; end if; return; end if;
  step:=case e.recur when 'daily' then interval '1 day' when 'weekly' then interval '7 days' else interval '1 month' end;
  for k in 0..e.recur_count-1 loop
    occ_start:=e.starts_at+step*k; occ_end:=occ_start+dur;
    if p_at>=occ_start and p_at<occ_end then occ:=k; return; end if;
    if occ_start>p_at then return; end if;
  end loop; end $$;
create or replace function public._event_status(e public.live_events) returns text language plpgsql stable set search_path=public, pg_temp as $$
declare w record; last_end timestamptz;
begin if e.state<>'published' then return case e.state when 'draft' then 'draft' when 'paused' then 'paused' else 'archived' end; end if;
  select * into w from public._event_window(e); if w.occ>=0 then return 'active'; end if;
  last_end:=e.ends_at+(case e.recur when 'daily' then interval '1 day' when 'weekly' then interval '7 days' when 'monthly' then interval '1 month' else interval '0' end)*(e.recur_count-1);
  if now()>=last_end then return 'ended'; end if; return 'scheduled'; end $$;
-- تفعيل آثار الخادم للأحداث النشطة (أسهم + أخبار + إشعار البداية) — مرة واحدة لكل تكرار وسيرفر
create or replace function public._activate_due_events() returns int language plpgsql security definer set search_path=public, pg_temp as $$
declare e public.live_events; w record; s record; x jsonb; n int:=0; f numeric;
begin
  for e in select * from public.live_events where state='published' and starts_at<=now() loop
    select * into w from public._event_window(e); if w.occ<0 then continue; end if;
    for s in select id from public.servers where not (e.target ? 'servers') or (e.target->'servers') ? id::text loop
      begin insert into public.live_event_applied(event_id,occ,server_id) values(e.id,w.occ,s.id); exception when unique_violation then continue; end;
      n:=n+1;
      for x in select * from jsonb_array_elements(e.effects) loop
        if x->>'type'='stock' then f:=1+(x->>'pct')::numeric/100;
          insert into public.stock_state(server_id,sym,perf,net_shares) select s.id,c.sym,1,0 from public.stock_catalog c
            where (x->>'sym' is not null and c.sym=x->>'sym') or (x->>'sector' in ('all') or c.kind=x->>'sector') on conflict(server_id,sym) do nothing;
          update public.stock_state ss set perf=least(1.6,greatest(0.6,ss.perf*f)),updated_at=now() from public.stock_catalog c
            where ss.server_id=s.id and c.sym=ss.sym and ((x->>'sym' is not null and c.sym=x->>'sym') or x->>'sector'='all' or c.kind=x->>'sector');
        elsif x->>'type'='news' then insert into public.server_feed(server_id,kind,body) values(s.id,'event','🌐 '||coalesce(nullif(x->>'text',''),e.title_ar));
        end if;
      end loop;
      if e.notify_on_start then perform public._notify('server',null,s.id,null,null,'event',left('🌐 '||e.title_ar,120),left(coalesce(nullif(e.desc_ar,''),e.title_ar),2000),null,w.occ_end,'event',e.id::text); end if;
    end loop;
  end loop; return n; end $$;

create or replace function public._event_norm(d jsonb) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare s timestamptz; e timestamptz; b text:=nullif(btrim(coalesce(d->>'banner','')),'');
begin
  if char_length(btrim(coalesce(d->>'title_ar',''))) not between 2 and 120 then raise exception 'BAD_TITLE'; end if;
  if char_length(coalesce(d->>'title_en',''))>120 or char_length(coalesce(d->>'desc_ar',''))>2000 or char_length(coalesce(d->>'desc_en',''))>2000 then raise exception 'BAD_TEXT'; end if;
  if b is not null and b !~ '^https://[A-Za-z0-9.-]+(/[A-Za-z0-9._~%/-]*)?(\?[A-Za-z0-9._~%=&-]*)?$' and char_length(b)>8 then raise exception 'BAD_BANNER'; end if;
  begin s:=(d->>'starts_at')::timestamptz; e:=(d->>'ends_at')::timestamptz; exception when others then raise exception 'BAD_DATE'; end;
  if s is null or e is null or e<=s or e-s>interval '90 days' then raise exception 'BAD_DATE'; end if;
  if coalesce(d->>'tz','Asia/Riyadh') !~ '^[A-Za-z_]+(/[A-Za-z_]+){0,2}$' then raise exception 'BAD_TZ'; end if;
  return jsonb_build_object('title_ar',btrim(d->>'title_ar'),'title_en',coalesce(d->>'title_en',''),'desc_ar',coalesce(d->>'desc_ar',''),'desc_en',coalesce(d->>'desc_en',''),'banner',b,
    'category',coalesce(d->>'category','admin'),'importance',coalesce((d->>'importance')::int,2),'starts_at',s,'ends_at',e,'tz',coalesce(d->>'tz','Asia/Riyadh'),
    'target',public._validate_target(d->'target'),'effects',public._validate_effects(d->'effects'),'choices',public._validate_choices(d->'choices'),
    'notify_on_start',coalesce((d->>'notify_on_start')::boolean,true),'recur',coalesce(d->>'recur','none'),'recur_count',coalesce((d->>'recur_count')::int,1));
end $$;
create or replace function public.admin_event_save(p_id uuid,p_def jsonb,p_reason text default null) returns uuid language plpgsql security definer set search_path=public, pg_temp as $$
declare n jsonb; old public.live_events; i uuid;
begin
  if p_id is null then perform public._admin_require('events.create'); else perform public._admin_require('events.edit'); end if;
  n:=public._event_norm(p_def);
  if p_id is null then
    insert into public.live_events(title_ar,title_en,desc_ar,desc_en,banner,category,importance,starts_at,ends_at,tz,target,effects,choices,notify_on_start,recur,recur_count,created_by,updated_by)
    values(n->>'title_ar',n->>'title_en',n->>'desc_ar',n->>'desc_en',n->>'banner',n->>'category',(n->>'importance')::int,(n->>'starts_at')::timestamptz,(n->>'ends_at')::timestamptz,n->>'tz',n->'target',n->'effects',n->'choices',(n->>'notify_on_start')::boolean,n->>'recur',(n->>'recur_count')::int,auth.uid(),auth.uid()) returning id into i;
    perform public._admin_audit('event.create','event',i::text,null,n,p_reason); return i;
  end if;
  select * into old from public.live_events where id=p_id for update; if not found then raise exception 'NOT_FOUND'; end if;
  if old.state='archived' then raise exception 'ARCHIVED'; end if;
  if old.state='published' and public._event_status(old) in ('active','ended') and (n->'effects' is distinct from old.effects or n->'choices' is distinct from old.choices) then raise exception 'LOCKED_WHILE_ACTIVE'; end if;
  update public.live_events set title_ar=n->>'title_ar',title_en=n->>'title_en',desc_ar=n->>'desc_ar',desc_en=n->>'desc_en',banner=n->>'banner',category=n->>'category',importance=(n->>'importance')::int,
    starts_at=(n->>'starts_at')::timestamptz,ends_at=(n->>'ends_at')::timestamptz,tz=n->>'tz',target=n->'target',effects=n->'effects',choices=n->'choices',notify_on_start=(n->>'notify_on_start')::boolean,
    recur=n->>'recur',recur_count=(n->>'recur_count')::int,updated_by=auth.uid(),updated_at=now() where id=p_id;
  perform public._admin_audit('event.edit','event',p_id::text,to_jsonb(old)-'created_at',n,p_reason); return p_id;
end $$;
create or replace function public.admin_event_state(p_id uuid,p_state text,p_reason text) returns text language plpgsql security definer set search_path=public, pg_temp as $$
declare old public.live_events; rs text:=public._admin_reason(p_reason);
begin
  if p_state='published' then perform public._admin_require('events.publish'); elsif p_state in ('paused','archived','draft') then perform public._admin_require('events.stop'); else raise exception 'BAD_VALUE'; end if;
  select * into old from public.live_events where id=p_id for update; if not found then raise exception 'NOT_FOUND'; end if;
  if old.state='archived' then raise exception 'ARCHIVED'; end if;
  if p_state='draft' and old.published_at is not null then raise exception 'BAD_VALUE'; end if;
  update public.live_events set state=p_state,published_by=case when p_state='published' then auth.uid() else published_by end,published_at=case when p_state='published' and published_at is null then now() else published_at end,updated_at=now() where id=p_id;
  perform public._admin_audit('event.state','event',p_id::text,jsonb_build_object('state',old.state),jsonb_build_object('state',p_state),rs);
  if p_state='published' then perform public._activate_due_events(); end if;
  return public._event_status((select e from public.live_events e where id=p_id));
end $$;
create or replace function public.admin_events() returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('events.view'); perform public._activate_due_events();
  return (select coalesce(jsonb_agg(to_jsonb(e)||jsonb_build_object('status',public._event_status(e),
     'responses',(select count(*) from public.live_event_responses r where r.event_id=e.id),
     'by_choice',(select coalesce(jsonb_object_agg(choice,c),'{}') from (select choice,count(*) c from public.live_event_responses r where r.event_id=e.id group by choice) q)) order by e.starts_at desc),'[]') from public.live_events e);
end $$;
create or replace function public.admin_event_preview(p_def jsonb) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare n jsonb; aud int;
begin perform public._admin_require('events.view');
  begin n:=public._event_norm(p_def); exception when others then return jsonb_build_object('error',sqlerrm); end;
  select count(*) into aud from public.server_players sp where public._target_match(n->'target',sp);
  return jsonb_build_object('event',n,'audience',aud); end $$;

-- ===== المهام
create table if not exists public.missions(id uuid primary key default gen_random_uuid(), name_ar text not null, name_en text not null default '', desc_ar text not null default '', desc_en text not null default '', icon text not null default '🎯',
  category text not null check (category in ('daily','weekly','monthly','seasonal','welcome','economic','military','industrial','diplomatic','sports','group','server','country','player')),
  difficulty int not null default 1 check (difficulty between 1 and 5), starts_at timestamptz not null default now(), ends_at timestamptz,
  target jsonb not null default '{}', conditions jsonb not null, reward jsonb not null, repeat text not null default 'none' check (repeat in ('none','daily','weekly','monthly')),
  prereq uuid references public.missions(id), chain text, chain_seq int, state text not null default 'draft' check (state in ('draft','published','paused','archived')),
  created_by uuid, created_at timestamptz not null default now(), updated_by uuid, updated_at timestamptz not null default now());
create table if not exists public.mission_claims(mission_id uuid references public.missions(id) on delete cascade, user_id uuid not null, server_id uuid not null, period text not null,
  reward jsonb, claimed_at timestamptz not null default now(), primary key(mission_id,user_id,server_id,period));
alter table public.missions enable row level security; alter table public.mission_claims enable row level security; revoke all on public.missions, public.mission_claims from anon, authenticated;

-- شروط تُحسب من حالة الخادم المعتمدة أو دفتر الاقتصاد أو جداول الخادم — لا من ادعاء المتصفح
create or replace function public._validate_conditions(c jsonb) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare x jsonb; o jsonb:='[]'; t text; n numeric;
begin if c is null or jsonb_typeof(c)<>'array' or jsonb_array_length(c) not between 1 and 5 then raise exception 'BAD_CONDITIONS'; end if;
  for x in select * from jsonb_array_elements(c) loop t:=x->>'type';
    begin n:=(x->>'target')::numeric; exception when others then raise exception 'BAD_CONDITION:target'; end;
    if n is null or n<1 or n>1e9 or n<>trunc(n) then raise exception 'BAD_CONDITION:target'; end if;
    if t in ('building_level','army_units','resource_amount') then
      if coalesce(x->>'key','') !~ '^[a-z0-9_]{1,30}$' then raise exception 'BAD_CONDITION:key'; end if;
      if t='resource_amount' and x->>'key' <> all(public._res_keys()) then raise exception 'BAD_CONDITION:key'; end if;
    elsif t='infra_level' then if coalesce(x->>'key','') !~ '^[a-z0-9_]{1,30}$' then raise exception 'BAD_CONDITION:key'; end if;
    elsif t in ('player_level','territories','companies','stock_buys','stock_holding','treaties','events_joined','missions_done') then null;
    else raise exception 'BAD_CONDITION:%',coalesce(t,'?'); end if;
    if t='player_level' and n>100 then raise exception 'BAD_CONDITION:target'; end if;
    o:=o||jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('type',t,'key',x->>'key','target',n,'label_ar',left(coalesce(x->>'label_ar',''),120))));
  end loop; return o; end $$;
create or replace function public._mission_period(m public.missions,p_at timestamptz default now()) returns text language sql stable set search_path=public, pg_temp as $$
  select case m.repeat when 'daily' then to_char(p_at at time zone 'utc','YYYY-MM-DD') when 'weekly' then to_char(p_at at time zone 'utc','IYYY-"W"IW') when 'monthly' then to_char(p_at at time zone 'utc','YYYY-MM') else 'once' end $$;
create or replace function public._mission_period_start(m public.missions,p_at timestamptz default now()) returns timestamptz language sql stable set search_path=public, pg_temp as $$
  select greatest(m.starts_at,case m.repeat when 'daily' then date_trunc('day',p_at at time zone 'utc') at time zone 'utc' when 'weekly' then date_trunc('week',p_at at time zone 'utc') at time zone 'utc'
    when 'monthly' then date_trunc('month',p_at at time zone 'utc') at time zone 'utc' else m.starts_at end) $$;
create or replace function public._cond_value(x jsonb,sp public.server_players,p_since timestamptz) returns numeric language plpgsql stable security definer set search_path=public, pg_temp as $$
declare st jsonb:=coalesce(sp.state,'{}'); t text:=x->>'type'; k text:=x->>'key';
begin
  return case t
    when 'building_level' then coalesce((st->'lv'->>k)::numeric,0)
    when 'army_units' then coalesce((st->'army'->>k)::numeric,0)
    when 'resource_amount' then coalesce((st->'res'->>k)::numeric,0)
    when 'infra_level' then coalesce(case jsonb_typeof(st->'inf'->k) when 'object' then (st->'inf'->k->>'lv')::numeric when 'number' then (st->'inf'->>k)::numeric end,0)
    when 'player_level' then public.state_level(st)
    when 'territories' then (select count(*) from jsonb_object_keys(case when jsonb_typeof(st->'own')='object' then st->'own' else '{}' end))
    when 'companies' then (select count(*) from jsonb_object_keys(case when jsonb_typeof(st->'comp')='object' then st->'comp' else '{}' end))
    when 'stock_buys' then (select count(*) from public.econ_ledger l where l.user_id=sp.user_id and l.server_id=sp.server_id and l.kind='stock_buy' and l.created_at>=p_since)
    when 'stock_holding' then coalesce((select sum(v::numeric) from jsonb_each_text(case when jsonb_typeof(st->'sh')='object' then st->'sh' else '{}' end) e(kk,v) where v ~ '^[0-9.]+$'),0)
    when 'treaties' then (select count(*) from public.treaties tr where tr.server_id=sp.server_id and (tr.a=sp.user_id or tr.b=sp.user_id))
    when 'events_joined' then (select count(*) from public.live_event_responses r where r.user_id=sp.user_id and r.server_id=sp.server_id and r.created_at>=p_since)
    when 'missions_done' then (select count(*) from public.mission_claims c where c.user_id=sp.user_id and c.server_id=sp.server_id and c.claimed_at>=p_since)
    else 0 end;
exception when others then return 0; end $$;
create or replace function public._mission_progress(m public.missions,sp public.server_players) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare x jsonb; v numeric; parts jsonb:='[]'; tot numeric:=0; n int:=0; since timestamptz:=public._mission_period_start(m);
begin for x in select * from jsonb_array_elements(m.conditions) loop v:=public._cond_value(x,sp,since); n:=n+1; tot:=tot+least(1,v/(x->>'target')::numeric);
    parts:=parts||jsonb_build_array(x||jsonb_build_object('value',v,'done',v>=(x->>'target')::numeric)); end loop;
  return jsonb_build_object('parts',parts,'pct',round(100*tot/greatest(n,1)),'complete',tot=n); end $$;
create or replace function public.admin_mission_save(p_id uuid,p_def jsonb,p_reason text default null) returns uuid language plpgsql security definer set search_path=public, pg_temp as $$
declare old public.missions; i uuid; c jsonb; r jsonb; t jsonb; s timestamptz; e timestamptz;
begin
  if p_id is null then perform public._admin_require('missions.create'); else perform public._admin_require('missions.edit'); end if;
  if char_length(btrim(coalesce(p_def->>'name_ar',''))) not between 2 and 120 or char_length(coalesce(p_def->>'desc_ar',''))>1000 then raise exception 'BAD_TITLE'; end if;
  c:=public._validate_conditions(p_def->'conditions'); r:=public._validate_bundle(p_def->'reward',false); t:=public._validate_target(p_def->'target');
  begin s:=coalesce((p_def->>'starts_at')::timestamptz,now()); e:=(p_def->>'ends_at')::timestamptz; exception when others then raise exception 'BAD_DATE'; end;
  if e is not null and e<=s then raise exception 'BAD_DATE'; end if;
  if p_def->>'prereq' is not null and not exists(select 1 from public.missions where id=(p_def->>'prereq')::uuid) then raise exception 'BAD_PREREQ'; end if;
  if p_id is not null and p_def->>'prereq'=p_id::text then raise exception 'BAD_PREREQ'; end if;
  if p_id is null then
    insert into public.missions(name_ar,name_en,desc_ar,desc_en,icon,category,difficulty,starts_at,ends_at,target,conditions,reward,repeat,prereq,chain,chain_seq,created_by,updated_by)
    values(btrim(p_def->>'name_ar'),coalesce(p_def->>'name_en',''),coalesce(p_def->>'desc_ar',''),coalesce(p_def->>'desc_en',''),left(coalesce(nullif(p_def->>'icon',''),'🎯'),8),coalesce(p_def->>'category','economic'),coalesce((p_def->>'difficulty')::int,1),
      s,e,t,c,r,coalesce(p_def->>'repeat','none'),(p_def->>'prereq')::uuid,nullif(p_def->>'chain',''),(p_def->>'chain_seq')::int,auth.uid(),auth.uid()) returning id into i;
    perform public._admin_audit('mission.create','mission',i::text,null,p_def,p_reason); return i;
  end if;
  select * into old from public.missions where id=p_id for update; if not found then raise exception 'NOT_FOUND'; end if; if old.state='archived' then raise exception 'ARCHIVED'; end if;
  update public.missions set name_ar=btrim(p_def->>'name_ar'),name_en=coalesce(p_def->>'name_en',''),desc_ar=coalesce(p_def->>'desc_ar',''),desc_en=coalesce(p_def->>'desc_en',''),icon=left(coalesce(nullif(p_def->>'icon',''),'🎯'),8),
    category=coalesce(p_def->>'category',category),difficulty=coalesce((p_def->>'difficulty')::int,difficulty),starts_at=s,ends_at=e,target=t,conditions=c,reward=r,repeat=coalesce(p_def->>'repeat',repeat),
    prereq=(p_def->>'prereq')::uuid,chain=nullif(p_def->>'chain',''),chain_seq=(p_def->>'chain_seq')::int,updated_by=auth.uid(),updated_at=now() where id=p_id;
  perform public._admin_audit('mission.edit','mission',p_id::text,to_jsonb(old),p_def,p_reason); return p_id;
end $$;
create or replace function public.admin_mission_state(p_id uuid,p_state text,p_reason text) returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare old public.missions; rs text:=public._admin_reason(p_reason);
begin if p_state='published' then perform public._admin_require('missions.publish'); elsif p_state in ('paused','archived') then perform public._admin_require('missions.stop'); else raise exception 'BAD_VALUE'; end if;
  select * into old from public.missions where id=p_id for update; if not found then raise exception 'NOT_FOUND'; end if; if old.state='archived' then raise exception 'ARCHIVED'; end if;
  update public.missions set state=p_state,updated_at=now(),updated_by=auth.uid() where id=p_id;
  perform public._admin_audit('mission.state','mission',p_id::text,jsonb_build_object('state',old.state),jsonb_build_object('state',p_state),rs); end $$;
create or replace function public.admin_missions() returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('missions.view');
  return (select coalesce(jsonb_agg(to_jsonb(m)||jsonb_build_object('claims',(select count(*) from public.mission_claims c where c.mission_id=m.id),
    'claims_today',(select count(*) from public.mission_claims c where c.mission_id=m.id and c.claimed_at>now()-interval '1 day'),
    'live',m.state='published' and m.starts_at<=now() and (m.ends_at is null or m.ends_at>now())) order by m.created_at desc),'[]') from public.missions m); end $$;

-- ===== الجوائز والأكواد
create table if not exists public.reward_campaigns(id uuid primary key default gen_random_uuid(), name text not null, kind text not null default 'resource' check (kind in ('resource','cosmetic','badge','compensation','promo')),
  bundle jsonb not null, reason text not null, audience jsonb not null, expires_at timestamptz, max_recipients int check (max_recipients is null or max_recipients>0), claims_per_user int not null default 1 check (claims_per_user between 1 and 5),
  auto_claim boolean not null default false, budget jsonb, spent jsonb not null default '{}', recipients int not null default 0,
  state text not null default 'draft' check (state in ('draft','approved','active','paused','ended')), created_by uuid, created_at timestamptz not null default now(), approved_by uuid, approved_at timestamptz, activated_by uuid, activated_at timestamptz);
create table if not exists public.reward_claims(campaign_id uuid references public.reward_campaigns(id), user_id uuid not null, server_id uuid not null, n int not null default 1, applied jsonb, via text, claimed_at timestamptz not null default now(),
  primary key(campaign_id,user_id,server_id,n));
create table if not exists public.reward_codes(id uuid primary key default gen_random_uuid(), campaign_id uuid not null references public.reward_campaigns(id), code_hash text not null unique, hint text, max_uses int not null default 1, uses int not null default 0,
  expires_at timestamptz, active boolean not null default true, created_by uuid, created_at timestamptz not null default now());
create table if not exists public.code_attempts(user_id uuid not null, at timestamptz not null default now(), ok boolean not null);
create index if not exists code_attempts_idx on public.code_attempts(user_id,at desc);
alter table public.reward_campaigns enable row level security; alter table public.reward_claims enable row level security; alter table public.reward_codes enable row level security; alter table public.code_attempts enable row level security;
revoke all on public.reward_campaigns, public.reward_claims, public.reward_codes, public.code_attempts from anon, authenticated;

-- الجمهور: {"type":"all|server|country|player|new_players|mission|event|segment", ...الاستهداف المشترك, "mission_id","event_id"}
create or replace function public._validate_audience(a jsonb) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare t text:=coalesce(a->>'type',''); o jsonb;
begin if t not in ('all','server','country','player','new_players','mission','event','segment') then raise exception 'BAD_AUDIENCE'; end if;
  o:=public._validate_target(a-'type'-'mission_id'-'event_id')||jsonb_build_object('type',t);
  if t='server' and not (o ? 'servers') then raise exception 'BAD_AUDIENCE:servers'; end if;
  if t='country' and not (o ? 'countries') then raise exception 'BAD_AUDIENCE:countries'; end if;
  if t='player' and not (o ? 'players') then raise exception 'BAD_AUDIENCE:players'; end if;
  if t='new_players' and not (o ? 'new_days') then o:=o||'{"new_days":7}'; end if;
  if t='mission' then if not exists(select 1 from public.missions where id::text=a->>'mission_id') then raise exception 'BAD_AUDIENCE:mission'; end if; o:=o||jsonb_build_object('mission_id',a->>'mission_id'); end if;
  if t='event' then if not exists(select 1 from public.live_events where id::text=a->>'event_id') then raise exception 'BAD_AUDIENCE:event'; end if; o:=o||jsonb_build_object('event_id',a->>'event_id'); end if;
  return o; end $$;
create or replace function public._audience_match(a jsonb,sp public.server_players) returns boolean language plpgsql stable security definer set search_path=public, pg_temp as $$
begin if not public._target_match(a-'type'-'mission_id'-'event_id',sp) then return false; end if;
  if a->>'type'='mission' then return exists(select 1 from public.mission_claims c where c.mission_id=(a->>'mission_id')::uuid and c.user_id=sp.user_id and c.server_id=sp.server_id); end if;
  if a->>'type'='event' then return exists(select 1 from public.live_event_responses r where r.event_id=(a->>'event_id')::uuid and r.user_id=sp.user_id and r.server_id=sp.server_id); end if;
  return true; end $$;
create or replace function public.admin_reward_save(p_id uuid,p_def jsonb) returns uuid language plpgsql security definer set search_path=public, pg_temp as $$
declare b jsonb; a jsonb; i uuid; old public.reward_campaigns; bud jsonb; k text;
begin perform public._admin_require('rewards.create');
  if char_length(btrim(coalesce(p_def->>'name',''))) not between 2 and 120 then raise exception 'BAD_NAME'; end if;
  perform public._admin_reason(p_def->>'reason');
  b:=public._validate_bundle(p_def->'bundle',false); a:=public._validate_audience(p_def->'audience');
  if p_def ? 'budget' and p_def->'budget'<>'null'::jsonb then bud:=public._validate_bundle(p_def->'budget',false)-'items';
    for k in select jsonb_object_keys(b-'items') loop if not (bud ? k) then raise exception 'BUDGET_MISSING:%',k; end if; end loop; end if;
  if p_id is null then
    insert into public.reward_campaigns(name,kind,bundle,reason,audience,expires_at,max_recipients,claims_per_user,auto_claim,budget,created_by)
    values(btrim(p_def->>'name'),coalesce(p_def->>'kind','resource'),b,btrim(p_def->>'reason'),a,(p_def->>'expires_at')::timestamptz,(p_def->>'max_recipients')::int,coalesce((p_def->>'claims_per_user')::int,1),coalesce((p_def->>'auto_claim')::boolean,false),bud,auth.uid()) returning id into i;
    perform public._admin_audit('reward.create','reward',i::text,null,p_def,p_def->>'reason'); return i; end if;
  select * into old from public.reward_campaigns where id=p_id for update; if not found then raise exception 'NOT_FOUND'; end if;
  if old.state<>'draft' then raise exception 'LOCKED_AFTER_APPROVAL'; end if;
  update public.reward_campaigns set name=btrim(p_def->>'name'),kind=coalesce(p_def->>'kind',kind),bundle=b,reason=btrim(p_def->>'reason'),audience=a,expires_at=(p_def->>'expires_at')::timestamptz,
    max_recipients=(p_def->>'max_recipients')::int,claims_per_user=coalesce((p_def->>'claims_per_user')::int,1),auto_claim=coalesce((p_def->>'auto_claim')::boolean,false),budget=bud where id=p_id;
  perform public._admin_audit('reward.edit','reward',p_id::text,to_jsonb(old),p_def,p_def->>'reason'); return p_id; end $$;
create or replace function public.admin_reward_preview(p_audience jsonb,p_bundle jsonb default null) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare a jsonb; n int; b jsonb; tot jsonb:='{}'; k text;
begin perform public._admin_require('rewards.view');
  begin a:=public._validate_audience(p_audience); if p_bundle is not null then b:=public._validate_bundle(p_bundle,false); end if; exception when others then return jsonb_build_object('error',sqlerrm); end;
  select count(*) into n from public.server_players sp join public.profiles p on p.id=sp.user_id where not p.banned and public._audience_match(a,sp);
  if b is not null then for k in select jsonb_object_keys(b-'items') loop tot:=tot||jsonb_build_object(k,(b->>k)::numeric*n); end loop; end if;
  return jsonb_build_object('recipients',n,'total',tot); end $$;
create or replace function public.admin_reward_state(p_id uuid,p_state text,p_reason text) returns text language plpgsql security definer set search_path=public, pg_temp as $$
declare c public.reward_campaigns; rs text:=public._admin_reason(p_reason);
begin select * into c from public.reward_campaigns where id=p_id for update; if not found then raise exception 'NOT_FOUND'; end if;
  if p_state='approved' then perform public._admin_require('rewards.approve'); if c.state<>'draft' then raise exception 'BAD_STATE'; end if;
    if public.setting('reward_two_person')=1 and c.created_by=auth.uid() then raise exception 'SECOND_APPROVER_REQUIRED'; end if;
    update public.reward_campaigns set state='approved',approved_by=auth.uid(),approved_at=now() where id=p_id;
  elsif p_state='active' then perform public._admin_require('rewards.distribute'); if c.state not in ('approved','paused') then raise exception 'NOT_APPROVED'; end if;
    update public.reward_campaigns set state='active',activated_by=auth.uid(),activated_at=coalesce(activated_at,now()) where id=p_id;
  elsif p_state in ('paused','ended') then perform public._admin_require('rewards.distribute'); if c.state not in ('active','approved','paused') then raise exception 'BAD_STATE'; end if;
    update public.reward_campaigns set state=p_state where id=p_id;
  else raise exception 'BAD_VALUE'; end if;
  perform public._admin_audit('reward.state','reward',p_id::text,jsonb_build_object('state',c.state),jsonb_build_object('state',p_state),rs); return p_state; end $$;
create or replace function public.admin_rewards() returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('rewards.view');
  return jsonb_build_object('campaigns',(select coalesce(jsonb_agg(to_jsonb(c)||jsonb_build_object('creator',(select display_name from public.profiles where id=c.created_by),'approver',(select display_name from public.profiles where id=c.approved_by),
      'codes',(select count(*) from public.reward_codes rc where rc.campaign_id=c.id)) order by c.created_at desc),'[]') from public.reward_campaigns c),
    'codes',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'campaign_id',campaign_id,'hint',hint,'max_uses',max_uses,'uses',uses,'expires_at',expires_at,'active',active,'created_at',created_at) order by created_at desc),'[]') from public.reward_codes)); end $$;
-- إنشاء كود: يظهر مرة واحدة ويُخزّن مُجزّأ فقط
create or replace function public.admin_reward_code(p_campaign uuid,p_code text,p_max_uses int,p_expires timestamptz) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare c text:=upper(btrim(coalesce(p_code,''))); i uuid;
begin perform public._admin_require('rewards.codes');
  if not exists(select 1 from public.reward_campaigns where id=p_campaign and kind='promo') then raise exception 'CAMPAIGN_NOT_PROMO'; end if;
  if c='' then c:=upper(substr(replace(gen_random_uuid()::text,'-',''),1,10)); end if;
  if c !~ '^[A-Z0-9-]{6,32}$' then raise exception 'BAD_CODE'; end if;
  if p_max_uses not between 1 and 1000000 then raise exception 'OUT_OF_RANGE'; end if;
  insert into public.reward_codes(campaign_id,code_hash,hint,max_uses,expires_at,created_by) values(p_campaign,encode(sha256(convert_to(c,'UTF8')),'hex'),left(c,3)||'…',p_max_uses,p_expires,auth.uid()) returning id into i;
  perform public._admin_audit('reward.code','reward',p_campaign::text,null,jsonb_build_object('code_id',i,'hint',left(c,3)||'…','max_uses',p_max_uses),null);
  return jsonb_build_object('id',i,'code',c);
exception when unique_violation then raise exception 'CODE_EXISTS'; end $$;
-- منح هدية مباشرة للاعب (players.reward): معرّف عملية فريد، سبب، إشعار
create or replace function public.admin_grant_player(p_user uuid,p_server uuid,p_bundle jsonb,p_reason text,p_op text) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare rs text:=public._admin_reason(p_reason); b jsonb; r jsonb;
begin perform public._admin_require('players.reward'); perform public._admin_rate('grant',public.setting('admin_rate_sensitive_hour')::int);
  if p_op is null or p_op !~ '^[A-Za-z0-9_:.-]{8,40}$' then raise exception 'BAD_OP'; end if;
  b:=public._validate_bundle(p_bundle,false);
  r:=public._grant_bundle(p_user,p_server,b,'admin_gift','gift:'||p_op,jsonb_build_object('by',auth.uid(),'reason',rs));
  if not coalesce((r->>'duplicate')::boolean,false) then
    perform public._admin_audit('player.gift','player',p_user::text,null,jsonb_build_object('server',p_server,'bundle',b,'applied',r->'applied'),rs);
    perform public._notify('player',p_user,p_server,null,null,'reward','🎁 هدية من الإدارة',rs,null,null,'gift',p_op); end if;
  return r; end $$;

-- استلام جائزة (يدوي أو تلقائي): قفل الحملة يمنع تجاوز الحد والميزانية، والقيد الفريد يمنع التكرار من جهازين
create or replace function public._claim_campaign(c_id uuid,sp public.server_players,p_via text) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare c public.reward_campaigns; cnt int; r jsonb; k text; sp2 jsonb;
begin
  select * into c from public.reward_campaigns where id=c_id for update; if not found then raise exception 'NO_REWARD'; end if;
  if c.state<>'active' or (c.expires_at is not null and c.expires_at<=now()) then raise exception 'REWARD_INACTIVE'; end if;
  if (select banned from public.profiles where id=sp.user_id) then raise exception 'BANNED'; end if;
  if p_via<>'code' and not public._audience_match(c.audience,sp) then raise exception 'NOT_ELIGIBLE'; end if;
  select count(*) into cnt from public.reward_claims where campaign_id=c.id and user_id=sp.user_id; if cnt>=c.claims_per_user then raise exception 'ALREADY_CLAIMED'; end if;
  if cnt=0 and c.max_recipients is not null and c.recipients>=c.max_recipients then raise exception 'REWARD_EXHAUSTED'; end if;
  if c.budget is not null then for k in select jsonb_object_keys(c.bundle-'items') loop
    if coalesce((c.spent->>k)::numeric,0)+(c.bundle->>k)::numeric>(c.budget->>k)::numeric then raise exception 'BUDGET_EXHAUSTED'; end if; end loop; end if;
  begin insert into public.reward_claims(campaign_id,user_id,server_id,n,via) values(c.id,sp.user_id,sp.server_id,cnt+1,p_via);
  exception when unique_violation then raise exception 'ALREADY_CLAIMED'; end;
  r:=public._grant_bundle(sp.user_id,sp.server_id,c.bundle,'reward','rw:'||c.id::text||':'||(cnt+1)::text,jsonb_build_object('campaign',c.id,'via',p_via));
  update public.reward_claims set applied=r->'applied' where campaign_id=c.id and user_id=sp.user_id and server_id=sp.server_id and reward_claims.n=cnt+1;
  sp2:=c.spent; for k in select jsonb_object_keys(c.bundle-'items') loop sp2:=sp2||jsonb_build_object(k,coalesce((sp2->>k)::numeric,0)+(c.bundle->>k)::numeric); end loop;
  update public.reward_campaigns set spent=sp2,recipients=recipients+case when cnt=0 then 1 else 0 end where id=c.id;
  return jsonb_build_object('campaign',c.id,'name',c.name,'applied',r->'applied','version',r->'version');
end $$;
create or replace function public.player_reward_claim(p_campaign uuid,p_server uuid) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare sp public.server_players;
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into sp from public.server_players where user_id=auth.uid() and server_id=p_server; if not found then raise exception 'NOT_JOINED'; end if;
  return public._claim_campaign(p_campaign,sp,'manual'); end $$;
create or replace function public.player_redeem_code(p_code text,p_server uuid) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare sp public.server_players; rc public.reward_codes; r jsonb; tries int;
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select count(*) into tries from public.code_attempts where user_id=auth.uid() and at>now()-interval '1 hour' and not ok;
  if tries>=public.setting('code_redeem_hour') then raise exception 'RATE_LIMIT'; end if;
  select * into sp from public.server_players where user_id=auth.uid() and server_id=p_server; if not found then raise exception 'NOT_JOINED'; end if;
  select * into rc from public.reward_codes where code_hash=encode(sha256(convert_to(upper(btrim(coalesce(p_code,''))),'UTF8')),'hex') for update;
  if not found or not rc.active or (rc.expires_at is not null and rc.expires_at<=now()) or rc.uses>=rc.max_uses then
    insert into public.code_attempts(user_id,ok) values(auth.uid(),false); return jsonb_build_object('error','BAD_CODE'); end if;
  r:=public._claim_campaign(rc.campaign_id,sp,'code');
  update public.reward_codes set uses=uses+1 where id=rc.id; insert into public.code_attempts(user_id,ok) values(auth.uid(),true);
  return r; end $$;
create or replace function public.player_mission_claim(p_mission uuid,p_server uuid) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare m public.missions; sp public.server_players; pr jsonb; per text; r jsonb;
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into sp from public.server_players where user_id=auth.uid() and server_id=p_server for update; if not found then raise exception 'NOT_JOINED'; end if;
  if (select banned from public.profiles where id=auth.uid()) then raise exception 'BANNED'; end if;
  select * into m from public.missions where id=p_mission; if not found or m.state<>'published' or m.starts_at>now() or (m.ends_at is not null and m.ends_at<=now()) then raise exception 'MISSION_INACTIVE'; end if;
  if not public._target_match(m.target,sp) then raise exception 'NOT_ELIGIBLE'; end if;
  if m.prereq is not null and not exists(select 1 from public.mission_claims c where c.mission_id=m.prereq and c.user_id=sp.user_id and c.server_id=sp.server_id) then raise exception 'PREREQ_REQUIRED'; end if;
  per:=public._mission_period(m);
  if exists(select 1 from public.mission_claims where mission_id=m.id and user_id=sp.user_id and server_id=sp.server_id and period=per) then raise exception 'ALREADY_CLAIMED'; end if;
  pr:=public._mission_progress(m,sp); if not (pr->>'complete')::boolean then raise exception 'NOT_COMPLETE'; end if;
  begin insert into public.mission_claims(mission_id,user_id,server_id,period,reward) values(m.id,sp.user_id,sp.server_id,per,m.reward);
  exception when unique_violation then raise exception 'ALREADY_CLAIMED'; end;
  r:=public._grant_bundle(sp.user_id,sp.server_id,m.reward,'mission','ms:'||m.id::text||':'||per,jsonb_build_object('mission',m.id,'period',per));
  return jsonb_build_object('mission',m.id,'applied',r->'applied','version',r->'version'); end $$;
create or replace function public.player_event_respond(p_event uuid,p_server uuid,p_choice text) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare e public.live_events; sp public.server_players; w record; ch jsonb; eff jsonb; b jsonb:='{}'; r jsonb; x jsonb;
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into sp from public.server_players where user_id=auth.uid() and server_id=p_server; if not found then raise exception 'NOT_JOINED'; end if;
  if (select banned from public.profiles where id=auth.uid()) then raise exception 'BANNED'; end if;
  select * into e from public.live_events where id=p_event and state='published'; if not found then raise exception 'EVENT_INACTIVE'; end if;
  select * into w from public._event_window(e); if w.occ<0 then raise exception 'EVENT_INACTIVE'; end if;
  if not public._target_match(e.target,sp) then raise exception 'NOT_ELIGIBLE'; end if;
  if jsonb_array_length(e.choices)>0 then select c into ch from jsonb_array_elements(e.choices) c where c->>'id'=p_choice; if ch is null then raise exception 'BAD_CHOICE'; end if; eff:=ch->'effects';
  else if coalesce(p_choice,'ok')<>'ok' then raise exception 'BAD_CHOICE'; end if; eff:=(select coalesce(jsonb_agg(z),'[]') from jsonb_array_elements(e.effects) z where z->>'type'='resource'); end if;
  begin insert into public.live_event_responses(event_id,occ,user_id,server_id,choice) values(e.id,w.occ,sp.user_id,sp.server_id,coalesce(p_choice,'ok'));
  exception when unique_violation then raise exception 'ALREADY_RESPONDED'; end;
  for x in select * from jsonb_array_elements(coalesce(eff,'[]')) loop if x->>'type'='resource' then b:=b||jsonb_build_object(x->>'resource',coalesce((b->>(x->>'resource'))::numeric,0)+(x->>'amount')::numeric); end if; end loop;
  if b<>'{}'::jsonb then r:=public._grant_bundle(sp.user_id,sp.server_id,b,'event','ev:'||e.id::text||':'||w.occ,jsonb_build_object('event',e.id,'occ',w.occ,'choice',p_choice));
    update public.live_event_responses set result=r->'applied' where event_id=e.id and occ=w.occ and user_id=sp.user_id and server_id=sp.server_id; end if;
  return jsonb_build_object('event',e.id,'choice',coalesce(p_choice,'ok'),'applied',coalesce(r->'applied','{}'),'version',r->'version','outcome',ch->>'outcome_ar'); end $$;

-- ===== محتوى اللاعب في نداء واحد (يُطبّق الجوائز التلقائية ويُفعّل الأحداث المستحقة)
create or replace function public.player_content(p_server uuid) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare sp public.server_players; c record; auto jsonb:='[]'; r jsonb;
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into sp from public.server_players where user_id=auth.uid() and server_id=p_server; if not found then raise exception 'NOT_JOINED'; end if;
  perform public._activate_due_events(); perform public._apply_server_schedule();
  if not (select banned from public.profiles where id=auth.uid()) then
    for c in select id from public.reward_campaigns rc where state='active' and auto_claim and (expires_at is null or expires_at>now())
       and not exists(select 1 from public.reward_claims x where x.campaign_id=rc.id and x.user_id=sp.user_id) loop
      begin r:=public._claim_campaign(c.id,sp,'auto'); auto:=auto||jsonb_build_array(r); exception when others then null; end;
    end loop;
    select * into sp from public.server_players where id=sp.id;
  end if;
  return jsonb_build_object('now',now(),'version',sp.state_version,'auto_rewards',auto,
    'events',(select coalesce(jsonb_agg(jsonb_build_object('id',e.id,'title_ar',e.title_ar,'title_en',e.title_en,'desc_ar',e.desc_ar,'banner',e.banner,'category',e.category,'importance',e.importance,
        'ends_at',(public._event_window(e)).occ_end,'choices',(select coalesce(jsonb_agg(jsonb_build_object('id',ch->>'id','label_ar',ch->>'label_ar','label_en',ch->>'label_en')),'[]') from jsonb_array_elements(e.choices) ch),
        'has_effects',exists(select 1 from jsonb_array_elements(e.effects) z where z->>'type'='resource'),
        'responded',(select r2.choice from public.live_event_responses r2 where r2.event_id=e.id and r2.occ=(public._event_window(e)).occ and r2.user_id=sp.user_id and r2.server_id=sp.server_id)) order by e.importance desc,e.starts_at),'[]')
       from public.live_events e where e.state='published' and (public._event_window(e)).occ>=0 and public._target_match(e.target,sp)),
    'missions',(select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'name_ar',m.name_ar,'name_en',m.name_en,'desc_ar',m.desc_ar,'icon',m.icon,'category',m.category,'difficulty',m.difficulty,'repeat',m.repeat,'reward',m.reward,'ends_at',m.ends_at,
        'progress',public._mission_progress(m,sp),'claimed',exists(select 1 from public.mission_claims x where x.mission_id=m.id and x.user_id=sp.user_id and x.server_id=sp.server_id and x.period=public._mission_period(m)),
        'locked',m.prereq is not null and not exists(select 1 from public.mission_claims x where x.mission_id=m.prereq and x.user_id=sp.user_id and x.server_id=sp.server_id)) order by m.chain nulls last,m.chain_seq nulls last,m.created_at),'[]')
       from public.missions m where m.state='published' and m.starts_at<=now() and (m.ends_at is null or m.ends_at>now()) and public._target_match(m.target,sp)),
    'rewards',(select coalesce(jsonb_agg(jsonb_build_object('id',rc.id,'name',rc.name,'bundle',rc.bundle,'expires_at',rc.expires_at)),'[]') from public.reward_campaigns rc
       where rc.state='active' and not rc.auto_claim and rc.kind<>'promo' and (rc.expires_at is null or rc.expires_at>now()) and (rc.max_recipients is null or rc.recipients<rc.max_recipients)
       and (select count(*) from public.reward_claims x where x.campaign_id=rc.id and x.user_id=sp.user_id)<rc.claims_per_user and public._audience_match(rc.audience,sp)),
    'items',(select coalesce(jsonb_agg(jsonb_build_object('type',item_type,'id',item_id)),'[]') from public.player_items where user_id=sp.user_id),
    'unread',(select count(*) from jsonb_array_elements(public.my_notifications(p_server,100)) n where not (n->>'read')::boolean));
end $$;

grant execute on function public.admin_event_save(uuid,jsonb,text), public.admin_event_state(uuid,text,text), public.admin_events(), public.admin_event_preview(jsonb),
  public.admin_mission_save(uuid,jsonb,text), public.admin_mission_state(uuid,text,text), public.admin_missions(),
  public.admin_reward_save(uuid,jsonb), public.admin_reward_preview(jsonb,jsonb), public.admin_reward_state(uuid,text,text), public.admin_rewards(), public.admin_reward_code(uuid,text,int,timestamptz), public.admin_grant_player(uuid,uuid,jsonb,text,text),
  public.player_reward_claim(uuid,uuid), public.player_redeem_code(text,uuid), public.player_mission_claim(uuid,uuid), public.player_event_respond(uuid,uuid,text), public.player_content(uuid) to authenticated;
revoke execute on function public._res_keys(), public._validate_bundle(jsonb,boolean), public._grant_bundle(uuid,uuid,jsonb,text,text,jsonb), public._validate_target(jsonb), public._target_match(jsonb,public.server_players),
  public._validate_effects(jsonb,boolean), public._validate_choices(jsonb), public._event_window(public.live_events,timestamptz), public._event_status(public.live_events), public._activate_due_events(), public._event_norm(jsonb),
  public._validate_conditions(jsonb), public._mission_period(public.missions,timestamptz), public._mission_period_start(public.missions,timestamptz), public._cond_value(jsonb,public.server_players,timestamptz),
  public._mission_progress(public.missions,public.server_players), public._validate_audience(jsonb), public._audience_match(jsonb,public.server_players), public._claim_campaign(uuid,public.server_players,text) from public, anon, authenticated;
grant execute on all functions in schema public to service_role;

-- لا تنفيذ لأي دالة من الدور العام أو الزائر (Supabase يمنح PUBLIC افتراضيًا عند الإنشاء)
revoke execute on all functions in schema public from public, anon;
