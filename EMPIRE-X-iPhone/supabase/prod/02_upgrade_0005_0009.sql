-- ٢) ترقية Production من 0004 إلى 0009 — معاملة واحدة: إمّا تنجح كلها أو لا يتغير شيء.
-- خذ النسخة الاحتياطية أولًا (prod-backup) وتأكد من نجاحها. لا يحذف جدولًا ولا صفًا. الإنفاذ الاقتصادي يبقى 0.
-- شغّله كاملًا في Supabase → SQL Editor → New query → Run. إن ظهر خطأ: لم يتغير شيء، أرسل نص الخطأ.
begin;
set local lock_timeout = '15s';
set local statement_timeout = '5min';
create temp table _pre_counts on commit drop as
  select 'auth.users'::text t, count(*) n from auth.users
  union all select 'profiles', count(*) from public.profiles
  union all select 'server_players', count(*) from public.server_players
  union all select 'servers', count(*) from public.servers;
create temp table _pre_states on commit drop as select id, md5(coalesce(state::text,'')) h from public.server_players;
do $$ begin
  if to_regprocedure('public.save_state(uuid,jsonb,integer,numeric)') is null or pg_get_functiondef('public.save_state(uuid,jsonb,integer,numeric)'::regprocedure) not like '%''rejected'',true%'
  then raise exception 'PRECHECK: 0004 غير مطبقة على هذه القاعدة — توقف (لم يتغير شيء)'; end if; end $$;

-- EMPIRE X — 0005: سعة السيرفرات = عدد الدول (174، لاعب واحد لكل دولة) + تحقق مدخلات الإدارة
-- تحديث تدريجي آمن: لا يحذف جداول ولا بيانات لاعبين. يمكن تشغيله أكثر من مرة.

update public.servers set max_players=174 where max_players>174;
alter table public.servers alter column max_players set default 174;
alter table public.servers drop constraint if exists servers_max_players_check;
alter table public.servers add constraint servers_max_players_check check (max_players between 1 and 174);

create or replace function public.admin_create_server(p_name text,p_max int,p_private boolean,p_code text default null) returns uuid language plpgsql security definer set search_path=public as $$
declare i uuid; nm text:=btrim(coalesce(p_name,''));
begin perform public.admin_guard();
  if char_length(nm) not between 2 and 60 then raise exception 'BAD_NAME'; end if;
  if p_max is null or p_max<1 or p_max>174 then raise exception 'BAD_CAPACITY'; end if;
  if p_private and char_length(coalesce(p_code,''))<4 then raise exception 'BAD_CODE'; end if;
  insert into public.servers(name,max_players,is_private,join_code) values(nm,p_max,p_private,case when p_private then p_code end) returning id into i;
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'create_server',jsonb_build_object('id',i,'name',nm,'max',p_max,'private',p_private));
  return i;
end $$;

create or replace function public.admin_set_server(p_server uuid,p_status text,p_max int) returns void language plpgsql security definer set search_path=public as $$
declare n int;
begin perform public.admin_guard();
  if p_max is null or p_max<1 or p_max>174 then raise exception 'BAD_CAPACITY'; end if;
  select count(*) into n from public.server_players where server_id=p_server;
  if p_max<n then raise exception 'CAPACITY_BELOW_PLAYERS'; end if;
  update public.servers set status=p_status,max_players=p_max where id=p_server;
  if not found then raise exception 'NO_SERVER'; end if;
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'set_server',jsonb_build_object('id',p_server,'status',p_status,'max',p_max));
end $$;

revoke execute on function public.admin_create_server(text,int,boolean,text), public.admin_set_server(uuid,text,int) from public, anon;
grant execute on function public.admin_create_server(text,int,boolean,text), public.admin_set_server(uuid,text,int) to authenticated, service_role;

-- (تكرار آمن) get_stock_prices يتغير نوع إرجاعها في 0007، فتُحذف قبل إعادة تعريفها حتى يمكن تشغيل الملف أكثر من مرة
drop function if exists public.get_stock_prices(uuid);

-- EMPIRE X | امباير اكس — 0006: حماية الاقتصاد (الخادم هو المرجع)
-- لا يُشغَّل على القاعدة الحقيقية قبل موافقة المالك. إضافي فقط: لا حذف ولا تعديل لبيانات اللاعبين.
alter table public.server_players add column if not exists burst jsonb not null default '{}'::jsonb;
alter table public.server_players add column if not exists burst_at timestamptz;
insert into public.game_settings(key,value) values ('econ_enforce_shares','0'),('stock_max_qty','1000'),('stock_min_hold_sec','60'),('stock_depth','100000') on conflict do nothing;

-- دفتر الاقتصاد: سجل لا يُعدَّل للعمليات الحساسة، مع مفتاح عملية فريد لكل لاعب (منع التكرار)
create table if not exists public.econ_ledger(
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  server_id uuid not null references public.servers(id) on delete cascade,
  op_id text not null check(char_length(op_id) between 8 and 64),
  kind text not null,
  detail jsonb not null default '{}'::jsonb,
  result jsonb,
  created_at timestamptz not null default now(),
  unique(user_id,op_id)
);
create index if not exists econ_ledger_user_idx on public.econ_ledger(user_id,created_at desc);
alter table public.econ_ledger enable row level security;
drop policy if exists econ_ledger_own on public.econ_ledger;
create policy econ_ledger_own on public.econ_ledger for select to authenticated using(user_id=auth.uid());
revoke all on public.econ_ledger from anon, authenticated;
grant select on public.econ_ledger to authenticated;

-- كتالوج الأسهم + حالة السعر الموحّدة لكل خادم
create table if not exists public.stock_catalog(sym text primary key, kind text not null check(kind in('national','foreign')), base numeric not null check(base>0));
insert into public.stock_catalog(sym,kind,base) values
 ('cars','national',124.5),('planes','national',285),('petro','national',312),('elec','national',185),('food_p','national',82),('ships','national',215),('pharma','national',140),('defense','national',260),
 ('jp','foreign',150),('cn','foreign',95),('de','foreign',210),('us','foreign',340),('kr','foreign',120),('fr','foreign',260)
on conflict do nothing;
create table if not exists public.stock_state(server_id uuid not null references public.servers(id) on delete cascade, sym text not null references public.stock_catalog(sym), perf numeric not null default 1 check(perf between 0.3 and 3), net_shares bigint not null default 0, updated_at timestamptz not null default now(), primary key(server_id,sym));
alter table public.stock_catalog enable row level security; alter table public.stock_state enable row level security;
drop policy if exists stock_catalog_read on public.stock_catalog; create policy stock_catalog_read on public.stock_catalog for select to authenticated using(true);
drop policy if exists stock_state_read on public.stock_state; create policy stock_state_read on public.stock_state for select to authenticated using(true);
revoke all on public.stock_catalog, public.stock_state from anon, authenticated;
grant select on public.stock_catalog, public.stock_state to authenticated;

-- السعر الموحّد: الأساس × الأداء (أرباح/إنتاج/دين/أحداث تُدخَل عبر perf) × عامل العرض والطلب
create or replace function public.stock_price(p_server uuid,p_sym text) returns numeric language sql stable security definer set search_path=public as $$
  select round(c.base*coalesce(s.perf,1)*(1+greatest(-0.3,least(0.5,coalesce(s.net_shares,0)/setting('stock_depth'))))::numeric,2)
  from public.stock_catalog c left join public.stock_state s on s.server_id=p_server and s.sym=c.sym where c.sym=p_sym $$;

create or replace function public.get_stock_prices(p_server uuid) returns table(sym text,kind text,price numeric) language sql stable security definer set search_path=public as $$
  select c.sym,c.kind,public.stock_price(p_server,c.sym) from public.stock_catalog c where auth.uid() is not null order by c.sym $$;

create or replace function public.admin_set_stock_perf(p_server uuid,p_sym text,p_perf numeric) returns void language plpgsql security definer set search_path=public as $$
begin
  if not exists(select 1 from public.profiles where id=auth.uid() and is_admin) then raise exception 'ADMIN_ONLY'; end if;
  insert into public.stock_state(server_id,sym,perf) values(p_server,p_sym,p_perf) on conflict(server_id,sym) do update set perf=excluded.perf,updated_at=now();
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'stock_perf',jsonb_build_object('server',p_server,'sym',p_sym,'perf',p_perf));
end $$;

-- تداول الأسهم: ذرّي، مقفل، idempotent، بسعر الخادم فقط
create or replace function public.trade_stock(p_server uuid,p_op text,p_sym text,p_qty int,p_side text,p_version int default null) returns jsonb language plpgsql security definer set search_path=public as $$
declare r public.server_players; me public.profiles; c public.stock_catalog; price numeric; amt numeric; gold numeric; hold numeric; shc numeric; avg numeric; ex public.econ_ledger; res jsonb; st jsonb; lastbuy timestamptz;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into me from public.profiles where id=auth.uid(); if me.banned then raise exception 'BANNED'; end if;
  if p_side not in('buy','sell') then raise exception 'BAD_SIDE'; end if;
  if p_qty is null or p_qty<1 or p_qty>setting('stock_max_qty') then raise exception 'BAD_QTY'; end if;
  select * into r from public.server_players where server_id=p_server and user_id=auth.uid() for update;
  if not found then raise exception 'NOT_JOINED'; end if;
  select * into ex from public.econ_ledger where user_id=auth.uid() and op_id=p_op;
  if found then return ex.result||jsonb_build_object('duplicate',true); end if;
  if r.state is null then raise exception 'NO_STATE'; end if;
  if p_version is not null and r.state_version<>p_version then raise exception 'VERSION_CONFLICT:%',r.state_version; end if;
  select * into c from public.stock_catalog where sym=p_sym; if not found then raise exception 'UNKNOWN_SYMBOL'; end if;
  st:=r.state; gold:=coalesce((st->'res'->>'gold')::numeric,0); hold:=coalesce((st->'sh'->>p_sym)::numeric,0); shc:=coalesce((st->'shc'->>p_sym)::numeric,0);
  price:=public.stock_price(p_server,p_sym);
  if p_side='buy' then
    if c.kind='national' and coalesce(st->'comp'->>p_sym,'')='' then raise exception 'NOT_LISTED'; end if;
    if c.kind='foreign' and p_sym=r.country_id then raise exception 'OWN_COUNTRY_COMPANY'; end if;
    amt:=round(price*p_qty*1.01,2);
    if gold<amt then raise exception 'INSUFFICIENT_FUNDS'; end if;
    st:=jsonb_set(st,'{res,gold}',to_jsonb(gold-amt),true);
    st:=jsonb_set(st,array['sh',p_sym],to_jsonb(hold+p_qty),true);
    st:=jsonb_set(st,array['shc',p_sym],to_jsonb(shc+amt),true);
    update public.server_players set state=st,state_version=state_version+1 where id=r.id;
    insert into public.stock_state(server_id,sym,net_shares) values(p_server,p_sym,p_qty) on conflict(server_id,sym) do update set net_shares=public.stock_state.net_shares+p_qty,updated_at=now();
  else
    if hold<p_qty then raise exception 'INSUFFICIENT_SHARES'; end if;
    -- منع الشراء ثم البيع الفوري للتلاعب بالسعر
    select max(created_at) into lastbuy from public.econ_ledger where user_id=auth.uid() and server_id=p_server and kind='stock_buy' and detail->>'sym'=p_sym;
    if lastbuy is not null and lastbuy>now()-make_interval(secs=>setting('stock_min_hold_sec')) then raise exception 'HOLD_PERIOD'; end if;
    amt:=round(price*p_qty*0.99,2); avg:=case when hold>0 then shc/hold else 0 end;
    st:=jsonb_set(st,'{res,gold}',to_jsonb(gold+amt),true);
    if hold-p_qty<=0 then st:=jsonb_set(st,'{sh}',(st->'sh')-p_sym); st:=jsonb_set(st,'{shc}',coalesce(st->'shc','{}'::jsonb)-p_sym);
    else st:=jsonb_set(st,array['sh',p_sym],to_jsonb(hold-p_qty),true); st:=jsonb_set(st,array['shc',p_sym],to_jsonb(avg*(hold-p_qty)),true); end if;
    update public.server_players set state=st,state_version=state_version+1 where id=r.id;
    insert into public.stock_state(server_id,sym,net_shares) values(p_server,p_sym,-p_qty) on conflict(server_id,sym) do update set net_shares=public.stock_state.net_shares-p_qty,updated_at=now();
  end if;
  res:=jsonb_build_object('ok',true,'side',p_side,'sym',p_sym,'qty',p_qty,'price',price,'amount',amt,'gold',(st->'res'->>'gold')::numeric,'hold',coalesce((st->'sh'->>p_sym)::numeric,0),'basis',coalesce((st->'shc'->>p_sym)::numeric,0),'version',r.state_version+1);
  insert into public.econ_ledger(user_id,server_id,op_id,kind,detail,result) values(auth.uid(),p_server,p_op,'stock_'||p_side,jsonb_build_object('sym',p_sym,'qty',p_qty,'price',price,'amount',amt,'gold_before',gold,'gold_after',(st->'res'->>'gold')::numeric),res);
  return res;
end $$;
revoke execute on function public.trade_stock(uuid,text,text,int,text,int),public.get_stock_prices(uuid),public.admin_set_stock_perf(uuid,text,numeric) from public, anon;
grant execute on function public.trade_stock(uuid,text,text,int,text,int),public.get_stock_prices(uuid),public.admin_set_stock_perf(uuid,text,numeric) to authenticated, service_role;
-- سجل عمليات التداول للاعب (قراءة فقط)
create or replace function public.my_trades(p_server uuid,p_limit int default 50) returns table(created_at timestamptz,kind text,sym text,qty int,price numeric,amount numeric) language sql stable security definer set search_path=public as $$
  select l.created_at,l.kind,l.detail->>'sym',(l.detail->>'qty')::int,(l.detail->>'price')::numeric,(l.detail->>'amount')::numeric
  from public.econ_ledger l where l.user_id=auth.uid() and l.server_id=p_server and l.kind like 'stock\_%' order by l.id desc limit least(greatest(p_limit,1),200) $$;
revoke execute on function public.my_trades(uuid,int) from public, anon; grant execute on function public.my_trades(uuid,int) to authenticated, service_role;
revoke execute on function public.stock_price(uuid,text) from public, anon, authenticated;

create or replace function public.save_state(p_server uuid,p_state jsonb,p_version int,p_score numeric default 0) returns jsonb language plpgsql security definer set search_path=public as $$
declare r public.server_players; me public.profiles; el numeric; k text; ov numeric; nv numeric; lim numeric; viol text[]:='{}'; cd int; allowed int; used int; cap int; newdia int; last_ms numeric; skew numeric; bu jsonb:='{}'; ex numeric; used_b numeric; sk text; osh numeric; nsh numeric; enf boolean:=coalesce(setting('econ_enforce_shares'),0)=1;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into me from public.profiles where id=auth.uid();
  if me.banned then raise exception 'BANNED'; end if;
  select * into r from public.server_players where server_id=p_server and user_id=auth.uid() for update;
  if not found then raise exception 'NOT_JOINED'; end if;
  if r.state_version<>p_version then raise exception 'VERSION_CONFLICT:%',r.state_version; end if;
  if p_state is null or jsonb_typeof(p_state)<>'object' then raise exception 'BAD_STATE'; end if;
  if pg_column_size(p_state)>setting('max_state_bytes') then raise exception 'STATE_TOO_LARGE'; end if;
  el:=greatest(0,extract(epoch from (now()-r.last_saved))/3600.0);
  if r.state is not null and jsonb_typeof(p_state->'res')='object' then
    if r.burst_at is null or r.burst_at<now()-interval '1 hour' then bu:='{}'::jsonb; else bu:=coalesce(r.burst,'{}'::jsonb); end if;
    for k in select jsonb_object_keys(p_state->'res') loop
      begin nv:=(p_state->'res'->>k)::numeric; exception when others then nv:=null; end;
      if nv is null or nv<0 then viol:=viol||('bad_'||k); continue; end if;
      ov:=coalesce((r.state->'res'->>k)::numeric,0);
      ex:=nv-(ov+el*setting('res_max_hourly'));
      if ex>0 then
        -- الدفعة الاستثنائية (res_burst) تُحسب تراكميًا لكل ساعة، لا لكل حفظ (ثغرة التكرار)
        used_b:=coalesce((bu->>k)::numeric,0);
        if used_b+ex>setting('res_burst') then viol:=viol||('res_'||k); else bu:=jsonb_set(bu,array[k],to_jsonb(used_b+ex),true); end if;
      end if;
    end loop;
  end if;
  -- فحص بيانات البنية التحتية الوطنية (الخادم لا يقبل مستويات أو كفاءات أو استثمارات غير منطقية)
  viol:=viol||public.infra_violations(r.state->'inf',p_state->'inf',el,coalesce((r.state->'res'->>'gold')::numeric,0)+setting('res_burst')+el*setting('res_max_hourly'));
  -- حراسة الأسهم والشركات المدرجة: الزيادة لا تأتي إلا من trade_stock / found_company. وضع المراقبة افتراضي (econ_enforce_shares=0)
  if r.state is not null and jsonb_typeof(p_state->'sh')='object' then
    for sk in select jsonb_object_keys(p_state->'sh') loop
      begin nsh:=(p_state->'sh'->>sk)::numeric; exception when others then nsh:=-1; end;
      osh:=coalesce((r.state->'sh'->>sk)::numeric,0);
      if nsh<0 or nsh>osh then
        if enf then viol:=viol||('sh_'||sk);
        else insert into public.audit_log(actor,action,detail) values(auth.uid(),'econ_monitor',jsonb_build_object('server',p_server,'kind','shares_up','sym',sk,'old',osh,'new',nsh)); end if;
      end if;
    end loop;
  end if;
  if r.state is not null and jsonb_typeof(p_state->'comp')='object' then
    for sk in select jsonb_object_keys(p_state->'comp') loop
      if coalesce(r.state->'comp'->>sk,'')='' then
        if enf then viol:=viol||('comp_'||sk);
        else insert into public.audit_log(actor,action,detail) values(auth.uid(),'econ_monitor',jsonb_build_object('server',p_server,'kind','comp_new','sym',sk)); end if;
      end if;
    end loop;
  end if;
  -- منع إرجاع الزمن أو تقديمه
  begin last_ms:=(p_state->>'last')::numeric; exception when others then last_ms:=null; end;
  if last_ms is not null then
    skew:=abs(last_ms/1000.0-extract(epoch from now()));
    if skew>setting('max_clock_skew_sec') then viol:=array_append(viol,'clock_skew'); end if;
  end if;
  if r.state is not null and (r.state->>'start') is not null and (p_state->>'start') is distinct from (r.state->>'start') then viol:=array_append(viol,'start_changed'); end if;
  if array_length(viol,1)>0 then
    update public.server_players set violations=violations+1,flagged=(violations+1>=5) where id=r.id;
    insert into public.audit_log(actor,action,detail) values(auth.uid(),'save_rejected',jsonb_build_object('server',p_server,'violations',viol));
    -- لا نرمي استثناءً هنا: الاستثناء يُلغي المعاملة فيضيع عدّاد المخالفات وسجل التدقيق. نُرجع الرفض كنتيجة عادية.
    return jsonb_build_object('rejected',true,'violations',to_jsonb(viol),'flagged',(r.violations+1>=5),'version',r.state_version,'now',now());
  end if;
  -- الألماس: الخادم هو المرجع. زيادة العميل مسموحة حتى الحد اليومي (مكافآت مجانية فقط)
  cap:=setting('dia_free_daily')::int; used:=case when r.dia_day=current_date then r.dia_free_today else 0 end;
  begin cd:=((p_state->'st2'->>'dia')::numeric)::int-r.dia_seen; exception when others then cd:=0; end;
  if cd>0 then allowed:=least(cd,greatest(0,cap-used)); used:=used+allowed; else allowed:=cd; end if;
  newdia:=greatest(0,r.diamonds+allowed);
  p_state:=jsonb_set(p_state,'{st2,dia}',to_jsonb(newdia),true);
  update public.server_players set burst=bu,burst_at=case when r.burst_at is null or r.burst_at<now()-interval '1 hour' then now() else r.burst_at end,state=p_state,state_version=state_version+1,diamonds=newdia,dia_seen=newdia,dia_free_today=used,dia_day=current_date,score=least(greatest(coalesce(p_score,0),0),1e9),last_saved=now() where id=r.id;
  return jsonb_build_object('version',r.state_version+1,'dia',newdia,'now',now());
end $$;
revoke execute on function public.save_state(uuid,jsonb,int,numeric) from public, anon;
grant execute on function public.save_state(uuid,jsonb,int,numeric) to authenticated, service_role;

-- EMPIRE X | امباير اكس — 0007: أداء الأسهم التلقائي، أسعار موحدة بإحصاءات، عرض سعر قبل التأكيد، إيقاف تداول، حد حيازة، حفظ أول آمن
-- يُشغَّل بعد 0006. لا يُشغَّل على القاعدة الحقيقية قبل موافقة المالك. إضافي: لا حذف لبيانات اللاعبين.
insert into public.game_settings(key,value) values ('stock_max_hold','5000'),('stock_slip','0.02'),('stock_halt','0.25'),('perf_step','0.05'),('first_save_res_max','5000'),('stock_refresh_sec','300'),('stock_daily_vol','250000') on conflict do nothing;

create table if not exists public.stock_snap(server_id uuid not null references public.servers(id) on delete cascade, sym text not null, ts timestamptz not null, price numeric not null, primary key(server_id,sym,ts));
create table if not exists public.stock_meta(server_id uuid primary key references public.servers(id) on delete cascade, refreshed_at timestamptz not null default 'epoch', last_factors jsonb);
alter table public.stock_snap enable row level security; alter table public.stock_meta enable row level security;
revoke all on public.stock_snap, public.stock_meta from anon, authenticated;

-- حساب perf تلقائيًا من بيانات الخادم؛ لكل شركة حركتها (ضجيج حتمي مستقل لكل رمز) وبحدود: خطوة ≤ perf_step لكل تحديث، والمدى 0.6–1.6
create or replace function public.refresh_stock_perf(p_server uuid) returns void language plpgsql security definer set search_path=public as $$
declare c record; s public.stock_state; target numeric; ev numeric; stab numeric; fac numeric; debt numeric; noise numeric; np numeric; n int; slot bigint; factors jsonb:='{}'; ref timestamptz; cnt int;
begin
  perform pg_advisory_xact_lock(hashtext('stock_refresh_'||p_server::text));
  select refreshed_at into ref from public.stock_meta where server_id=p_server;
  if ref is not null and ref>now()-make_interval(secs=>setting('stock_refresh_sec')) then return; end if;
  slot:=(extract(epoch from now())::bigint/300);
  -- استقرار الدولة (تقدير من مستويات الأسوار/الداخلية والضرائب والأمن في الحالة المحفوظة، مقيّد 0–100)
  select count(*) into cnt from public.server_players where server_id=p_server and state is not null;
  for c in select * from public.stock_catalog order by sym loop
    ev:=1; stab:=0.65; fac:=0; debt:=0;
    -- الأحداث العالمية النشطة (عامة أو للسيرفر): مفاتيح اختيارية في payload: oil/food/stk
    select coalesce(exp(sum(ln(greatest(0.7,least(1.3,coalesce((payload->>(case c.sym when 'petro' then 'oil' when 'food_p' then 'food' else 'stk' end))::numeric,1)))))),1) into ev
      from public.world_events where (server_id is null or server_id=p_server) and starts_at<=now() and (ends_at is null or ends_at>now());
    if c.kind='national' then
      select avg(least(30,greatest(0,coalesce((state->'fac'->>c.sym)::numeric,0))))/30.0,
             avg(least(100,greatest(0,65+2*coalesce((state->'lv'->>'wall')::numeric,0)+3*coalesce((state->'lv'->>'interior')::numeric,0)-greatest(0,coalesce((state->'bud'->>'tax')::numeric,30)-30)*2+(coalesce((state->'bud'->>'sec')::numeric,10)-10)*0.5))/100.0),
             avg(least(1,coalesce((state->'loan'->>'debt')::numeric,0)/greatest(1000,coalesce((state->'res'->>'gold')::numeric,0)+1000)))
        into fac,stab,debt from public.server_players where server_id=p_server and state is not null and coalesce(state->'comp'->>c.sym,'')<>'';
      if fac is null then fac:=0; stab:=0.65; debt:=0; end if;
    else
      select avg(least(100,greatest(0,65+2*coalesce((state->'lv'->>'wall')::numeric,0)+3*coalesce((state->'lv'->>'interior')::numeric,0)))/100.0),
             avg(least(1,coalesce((state->'loan'->>'debt')::numeric,0)/greatest(1000,coalesce((state->'res'->>'gold')::numeric,0)+1000)))
        into stab,debt from public.server_players where server_id=p_server and state is not null and country_id=c.sym;
      if stab is null then stab:=0.65; debt:=0; end if;
      fac:=0;
    end if;
    noise:=0;
    target:=ev*(0.85+0.3*stab)*(1+0.15*fac)*(1-0.1*coalesce(debt,0))*(1+noise);
    target:=greatest(0.6,least(1.6,target));
    select * into s from public.stock_state where server_id=p_server and sym=c.sym;
    np:=coalesce(s.perf,1);
    -- الأساسيات تسحب ببطء (≤20% من الخطوة) + مشي عشوائي مستقل لكل شركة: لا اتجاه متوقع للمراجحة، والحركة الكلية ≤ perf_step
    np:=np+greatest(-setting('perf_step')*0.2,least(setting('perf_step')*0.2,target-np))+(random()-0.5)*setting('perf_step')*0.6;
    np:=greatest(0.6,least(1.6,np));
    insert into public.stock_state(server_id,sym,perf,updated_at) values(p_server,c.sym,round(np,4),now()) on conflict(server_id,sym) do update set perf=excluded.perf,updated_at=now();
    factors:=factors||jsonb_build_object(c.sym,jsonb_build_object('target',round(target,4),'ev',round(ev,3),'stab',round(stab,3),'fac',round(coalesce(fac,0),3),'debt',round(coalesce(debt,0),3)));
  end loop;
  insert into public.stock_meta(server_id,refreshed_at,last_factors) values(p_server,now(),factors) on conflict(server_id) do update set refreshed_at=now(),last_factors=excluded.last_factors;
  insert into public.stock_snap(server_id,sym,ts,price) select p_server,sym,to_timestamp(floor(extract(epoch from now())/300)*300),public.stock_price(p_server,sym) from public.stock_catalog on conflict do nothing;
end $$;
revoke execute on function public.refresh_stock_perf(uuid) from public, anon, authenticated;

drop function if exists public.get_stock_prices(uuid);
create or replace function public.get_stock_prices(p_server uuid) returns table(sym text,kind text,price numeric,chg numeric,open_day numeric,high_day numeric,low_day numeric,net_shares bigint,halted boolean) language plpgsql security definer set search_path=public as $$
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if not exists(select 1 from public.server_players where server_id=p_server and user_id=auth.uid()) then raise exception 'NOT_JOINED'; end if;
  perform public.refresh_stock_perf(p_server);
  return query
  select c.sym,c.kind,public.stock_price(p_server,c.sym) pr,
    coalesce(round(public.stock_price(p_server,c.sym)/nullif((select s.price from public.stock_snap s where s.server_id=p_server and s.sym=c.sym and s.ts<=now()-interval '1 hour' order by s.ts desc limit 1),0)-1,4),
             round(public.stock_price(p_server,c.sym)/nullif((select s.price from public.stock_snap s where s.server_id=p_server and s.sym=c.sym order by s.ts limit 1),0)-1,4),0) chg,
    coalesce((select s.price from public.stock_snap s where s.server_id=p_server and s.sym=c.sym and s.ts>=date_trunc('day',now()) order by s.ts limit 1),public.stock_price(p_server,c.sym)),
    greatest(public.stock_price(p_server,c.sym),coalesce((select max(s.price) from public.stock_snap s where s.server_id=p_server and s.sym=c.sym and s.ts>=date_trunc('day',now())),0)),
    least(public.stock_price(p_server,c.sym),coalesce((select min(s.price) from public.stock_snap s where s.server_id=p_server and s.sym=c.sym and s.ts>=date_trunc('day',now())),1e12)),
    coalesce((select st.net_shares from public.stock_state st where st.server_id=p_server and st.sym=c.sym),0),
    public.stock_halted(p_server,c.sym)
  from public.stock_catalog c order by c.sym;
end $$;
revoke execute on function public.get_stock_prices(uuid) from public, anon; grant execute on function public.get_stock_prices(uuid) to authenticated, service_role;

-- إيقاف التداول عند تغير غير طبيعي خلال ساعة
create or replace function public.stock_halted(p_server uuid,p_sym text) returns boolean language sql stable security definer set search_path=public as $$
  select coalesce(abs(public.stock_price(p_server,p_sym)/nullif((select s.price from public.stock_snap s where s.server_id=p_server and s.sym=p_sym and s.ts<=now()-interval '1 hour' order by s.ts desc limit 1),0)-1)>setting('stock_halt'),false) $$;
revoke execute on function public.stock_halted(uuid,text) from public, anon, authenticated;

-- عرض سعر الصفقة قبل التأكيد
create or replace function public.quote_stock(p_server uuid,p_sym text,p_qty int,p_side text) returns jsonb language plpgsql security definer set search_path=public as $$
declare pr numeric;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if not exists(select 1 from public.server_players where server_id=p_server and user_id=auth.uid()) then raise exception 'NOT_JOINED'; end if;
  if not exists(select 1 from public.stock_catalog where sym=p_sym) then raise exception 'UNKNOWN_SYMBOL'; end if;
  perform public.refresh_stock_perf(p_server);
  pr:=public.stock_price(p_server,p_sym);
  return jsonb_build_object('price',pr,'amount',round(pr*p_qty*(case when p_side='buy' then 1.01 else 0.99 end),2),'halted',public.stock_halted(p_server,p_sym),'at',now());
end $$;
revoke execute on function public.quote_stock(uuid,text,int,text) from public, anon; grant execute on function public.quote_stock(uuid,text,int,text) to authenticated, service_role;

-- المدير: تغيير الأداء يتطلب سببًا ويُسجَّل (before/after)
drop function if exists public.admin_set_stock_perf(uuid,text,numeric);
create or replace function public.admin_set_stock_perf(p_server uuid,p_sym text,p_perf numeric,p_reason text) returns void language plpgsql security definer set search_path=public as $$
declare old numeric;
begin
  if not exists(select 1 from public.profiles where id=auth.uid() and is_admin) then raise exception 'ADMIN_ONLY'; end if;
  if p_reason is null or char_length(trim(p_reason))<5 then raise exception 'REASON_REQUIRED'; end if;
  if not exists(select 1 from public.stock_catalog where sym=p_sym) then raise exception 'UNKNOWN_SYMBOL'; end if;
  select perf into old from public.stock_state where server_id=p_server and sym=p_sym;
  insert into public.stock_state(server_id,sym,perf) values(p_server,p_sym,p_perf) on conflict(server_id,sym) do update set perf=excluded.perf,updated_at=now();
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'stock_perf',jsonb_build_object('server',p_server,'sym',p_sym,'before',old,'after',p_perf,'reason',p_reason));
end $$;
revoke execute on function public.admin_set_stock_perf(uuid,text,numeric,text) from public, anon; grant execute on function public.admin_set_stock_perf(uuid,text,numeric,text) to authenticated, service_role;

-- إعدادات المالك: تحقق من الحدود (يمنع قيمة غير رقمية أو متطرفة تكسر الاقتصاد) + تسجيل before/after. الحد اليومي stock_daily_vol قابل للتعديل من لوحة المالك.
create or replace function public.admin_set_setting(p_key text,p_value jsonb) returns void language plpgsql security definer set search_path=public as $$
declare v numeric; lo numeric; hi numeric; old jsonb;
begin perform public.admin_guard();
  select value into old from public.game_settings where key=p_key;
  if old is null then raise exception 'UNKNOWN_SETTING'; end if;
  begin v:=(p_value#>>'{}')::numeric; exception when others then raise exception 'BAD_VALUE'; end;
  select b[1],b[2] into lo,hi from (select case p_key
    when 'stock_daily_vol' then array[10000,5000000] when 'stock_max_hold' then array[100,50000] when 'stock_max_qty' then array[1,5000]
    when 'stock_slip' then array[0.005,0.2] when 'stock_halt' then array[0.1,0.9] when 'perf_step' then array[0.01,0.15]
    when 'stock_min_hold_sec' then array[0,3600] when 'stock_refresh_sec' then array[60,3600] when 'first_save_res_max' then array[1000,50000]
    when 'econ_enforce_shares' then array[0,1] when 'res_max_hourly' then array[1,1000000] when 'res_burst' then array[1,1000000]
    when 'dia_free_daily' then array[0,100000] when 'max_state_bytes' then array[100000,10000000] when 'max_clock_skew_sec' then array[10,86400]
    else array[0,1e12] end::numeric[] b) x;
  if v<lo or v>hi then raise exception 'OUT_OF_RANGE:%..%',lo,hi; end if;
  update public.game_settings set value=to_jsonb(v) where key=p_key;
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'set_setting',jsonb_build_object('key',p_key,'before',old,'after',to_jsonb(v)));
end $$;

-- التداول: يضيف حد الحيازة، إيقاف التداول، تحمّل انزلاق السعر (إعادة موافقة)، وسقف المخزن
drop function if exists public.trade_stock(uuid,text,text,int,text,int);
create or replace function public.trade_stock(p_server uuid,p_op text,p_sym text,p_qty int,p_side text,p_version int default null,p_expect numeric default null) returns jsonb language plpgsql security definer set search_path=public as $$
declare r public.server_players; me public.profiles; c public.stock_catalog; price numeric; amt numeric; gold numeric; hold numeric; shc numeric; avg numeric; ex public.econ_ledger; res jsonb; st jsonb; lastbuy timestamptz; cap numeric; newgold numeric; lost numeric:=0;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into me from public.profiles where id=auth.uid(); if me.banned then raise exception 'BANNED'; end if;
  if p_side not in('buy','sell') then raise exception 'BAD_SIDE'; end if;
  if p_qty is null or p_qty<1 or p_qty>setting('stock_max_qty') then raise exception 'BAD_QTY'; end if;
  select * into r from public.server_players where server_id=p_server and user_id=auth.uid() for update;
  if not found then raise exception 'NOT_JOINED'; end if;
  select * into ex from public.econ_ledger where user_id=auth.uid() and op_id=p_op;
  if found then return ex.result||jsonb_build_object('duplicate',true); end if;
  if r.state is null then raise exception 'NO_STATE'; end if;
  if r.flagged then raise exception 'ACCOUNT_UNDER_REVIEW'; end if;
  if p_version is not null and r.state_version<>p_version then raise exception 'VERSION_CONFLICT:%',r.state_version; end if;
  select * into c from public.stock_catalog where sym=p_sym; if not found then raise exception 'UNKNOWN_SYMBOL'; end if;
  perform public.refresh_stock_perf(p_server);
  if public.stock_halted(p_server,p_sym) then raise exception 'HALTED'; end if;
  st:=r.state; gold:=coalesce((st->'res'->>'gold')::numeric,0); hold:=coalesce((st->'sh'->>p_sym)::numeric,0); shc:=coalesce((st->'shc'->>p_sym)::numeric,0);
  price:=public.stock_price(p_server,p_sym);
  if p_expect is not null and abs(price/nullif(p_expect,0)-1)>setting('stock_slip') then raise exception 'PRICE_MOVED:%',price; end if;
  if p_side='buy' then
    if c.kind='national' and coalesce(st->'comp'->>p_sym,'')='' then raise exception 'NOT_LISTED'; end if;
    if c.kind='foreign' and p_sym=r.country_id then raise exception 'OWN_COUNTRY_COMPANY'; end if;
    if hold+p_qty>setting('stock_max_hold') then raise exception 'HOLD_LIMIT'; end if;
    -- الحد اليومي لحجم الشراء (يحدّ من المراجحة)؛ البيع لا يُحظر أبدًا حتى لا يُحبَس اللاعب في مركز خاسر
    if coalesce((select sum((detail->>'amount')::numeric) from public.econ_ledger where user_id=auth.uid() and kind='stock_buy' and created_at>now()-interval '24 hours'),0)+price*p_qty>setting('stock_daily_vol') then raise exception 'DAILY_LIMIT'; end if;
    amt:=round(price*p_qty*1.01,2);
    if gold<amt then raise exception 'INSUFFICIENT_FUNDS'; end if;
    newgold:=gold-amt;
    st:=jsonb_set(st,'{res,gold}',to_jsonb(newgold),true);
    st:=jsonb_set(st,array['sh',p_sym],to_jsonb(hold+p_qty),true);
    st:=jsonb_set(st,array['shc',p_sym],to_jsonb(shc+amt),true);
    update public.server_players set state=st,state_version=state_version+1 where id=r.id;
    insert into public.stock_state(server_id,sym,net_shares) values(p_server,p_sym,p_qty) on conflict(server_id,sym) do update set net_shares=public.stock_state.net_shares+p_qty,updated_at=now();
  else
    if hold<p_qty then raise exception 'INSUFFICIENT_SHARES'; end if;
    select max(created_at) into lastbuy from public.econ_ledger where user_id=auth.uid() and server_id=p_server and kind='stock_buy' and detail->>'sym'=p_sym;
    if lastbuy is not null and lastbuy>now()-make_interval(secs=>setting('stock_min_hold_sec')) then raise exception 'HOLD_PERIOD'; end if;
    amt:=round(price*p_qty*0.99,2); avg:=case when hold>0 then shc/hold else 0 end;
    -- سقف المخزن (نفس قاعدة اللعبة: 50000×1.35^مستوى المخزن، مستوى ≤ 40): الزيادة فوق السقف تُفقد كما في اللعبة
    cap:=50000*power(1.35,least(40,greatest(0,coalesce((st->'lv'->>'wh')::numeric,0))));
    newgold:=least(cap,gold+amt); if gold+amt>cap then lost:=gold+amt-cap; end if; newgold:=greatest(newgold,gold);
    st:=jsonb_set(st,'{res,gold}',to_jsonb(newgold),true);
    if hold-p_qty<=0 then st:=jsonb_set(st,'{sh}',(st->'sh')-p_sym); st:=jsonb_set(st,'{shc}',coalesce(st->'shc','{}'::jsonb)-p_sym);
    else st:=jsonb_set(st,array['sh',p_sym],to_jsonb(hold-p_qty),true); st:=jsonb_set(st,array['shc',p_sym],to_jsonb(avg*(hold-p_qty)),true); end if;
    update public.server_players set state=st,state_version=state_version+1 where id=r.id;
    insert into public.stock_state(server_id,sym,net_shares) values(p_server,p_sym,-p_qty) on conflict(server_id,sym) do update set net_shares=public.stock_state.net_shares-p_qty,updated_at=now();
  end if;
  res:=jsonb_build_object('ok',true,'side',p_side,'sym',p_sym,'qty',p_qty,'price',price,'amount',amt,'gold',newgold,'lost_over_cap',lost,'hold',coalesce((st->'sh'->>p_sym)::numeric,0),'basis',coalesce((st->'shc'->>p_sym)::numeric,0),'version',r.state_version+1);
  insert into public.econ_ledger(user_id,server_id,op_id,kind,detail,result) values(auth.uid(),p_server,p_op,'stock_'||p_side,jsonb_build_object('sym',p_sym,'qty',p_qty,'price',price,'amount',amt,'gold_before',gold,'gold_after',newgold,'lost_over_cap',lost),res);
  return res;
end $$;
revoke execute on function public.trade_stock(uuid,text,text,int,text,int,numeric) from public, anon; grant execute on function public.trade_stock(uuid,text,text,int,text,int,numeric) to authenticated, service_role;

create or replace function public.save_state(p_server uuid,p_state jsonb,p_version int,p_score numeric default 0) returns jsonb language plpgsql security definer set search_path=public as $$
declare r public.server_players; me public.profiles; el numeric; k text; ov numeric; nv numeric; lim numeric; viol text[]:='{}'; cd int; allowed int; used int; cap int; newdia int; last_ms numeric; skew numeric; bu jsonb:='{}'; ex numeric; used_b numeric; sk text; osh numeric; nsh numeric; enf boolean:=coalesce(setting('econ_enforce_shares'),0)=1;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into me from public.profiles where id=auth.uid();
  if me.banned then raise exception 'BANNED'; end if;
  select * into r from public.server_players where server_id=p_server and user_id=auth.uid() for update;
  if not found then raise exception 'NOT_JOINED'; end if;
  if r.state_version<>p_version then raise exception 'VERSION_CONFLICT:%',r.state_version; end if;
  if p_state is null or jsonb_typeof(p_state)<>'object' then raise exception 'BAD_STATE'; end if;
  if pg_column_size(p_state)>setting('max_state_bytes') then raise exception 'STATE_TOO_LARGE'; end if;
  el:=greatest(0,extract(epoch from (now()-r.last_saved))/3600.0);
  -- أول حفظ: لا حالة سابقة للمقارنة، فنقبل فقط حالة بداية معقولة (يمنع إنشاء حساب بأرصدة/أسهم/شركات مضخّمة أو نقل أرصدة النسخة المستقلة)
  if r.state is null then
    if jsonb_typeof(p_state->'res')='object' then
      for k in select jsonb_object_keys(p_state->'res') loop
        begin nv:=(p_state->'res'->>k)::numeric; exception when others then nv:=null; end;
        if nv is null or nv<0 or nv>setting('first_save_res_max') then viol:=viol||('first_'||k); end if;
      end loop;
    end if;
    if jsonb_typeof(p_state->'sh')='object' and p_state->'sh'<>'{}'::jsonb then viol:=array_append(viol,'first_sh'); end if;
    if jsonb_typeof(p_state->'comp')='object' and p_state->'comp'<>'{}'::jsonb then viol:=array_append(viol,'first_comp'); end if;
  end if;
  if r.state is not null and jsonb_typeof(p_state->'res')='object' then
    if r.burst_at is null or r.burst_at<now()-interval '1 hour' then bu:='{}'::jsonb; else bu:=coalesce(r.burst,'{}'::jsonb); end if;
    for k in select jsonb_object_keys(p_state->'res') loop
      begin nv:=(p_state->'res'->>k)::numeric; exception when others then nv:=null; end;
      if nv is null or nv<0 then viol:=viol||('bad_'||k); continue; end if;
      ov:=coalesce((r.state->'res'->>k)::numeric,0);
      ex:=nv-(ov+el*setting('res_max_hourly'));
      if ex>0 then
        -- الدفعة الاستثنائية (res_burst) تُحسب تراكميًا لكل ساعة، لا لكل حفظ (ثغرة التكرار)
        used_b:=coalesce((bu->>k)::numeric,0);
        if used_b+ex>setting('res_burst') then viol:=viol||('res_'||k); else bu:=jsonb_set(bu,array[k],to_jsonb(used_b+ex),true); end if;
      end if;
    end loop;
  end if;
  -- فحص بيانات البنية التحتية الوطنية (الخادم لا يقبل مستويات أو كفاءات أو استثمارات غير منطقية)
  viol:=viol||public.infra_violations(r.state->'inf',p_state->'inf',el,coalesce((r.state->'res'->>'gold')::numeric,0)+setting('res_burst')+el*setting('res_max_hourly'));
  -- حراسة الأسهم والشركات المدرجة: الزيادة لا تأتي إلا من trade_stock / found_company. وضع المراقبة افتراضي (econ_enforce_shares=0)
  if r.state is not null and jsonb_typeof(p_state->'sh')='object' then
    for sk in select jsonb_object_keys(p_state->'sh') loop
      begin nsh:=(p_state->'sh'->>sk)::numeric; exception when others then nsh:=-1; end;
      osh:=coalesce((r.state->'sh'->>sk)::numeric,0);
      if nsh<0 or nsh>osh then
        if enf then viol:=viol||('sh_'||sk);
        else insert into public.audit_log(actor,action,detail) values(auth.uid(),'econ_monitor',jsonb_build_object('server',p_server,'kind','shares_up','sym',sk,'old',osh,'new',nsh)); end if;
      end if;
    end loop;
  end if;
  if r.state is not null and jsonb_typeof(p_state->'comp')='object' then
    for sk in select jsonb_object_keys(p_state->'comp') loop
      if coalesce(r.state->'comp'->>sk,'')='' then
        if enf then viol:=viol||('comp_'||sk);
        else insert into public.audit_log(actor,action,detail) values(auth.uid(),'econ_monitor',jsonb_build_object('server',p_server,'kind','comp_new','sym',sk)); end if;
      end if;
    end loop;
  end if;
  -- منع إرجاع الزمن أو تقديمه
  begin last_ms:=(p_state->>'last')::numeric; exception when others then last_ms:=null; end;
  if last_ms is not null then
    skew:=abs(last_ms/1000.0-extract(epoch from now()));
    if skew>setting('max_clock_skew_sec') then viol:=array_append(viol,'clock_skew'); end if;
  end if;
  if r.state is not null and (r.state->>'start') is not null and (p_state->>'start') is distinct from (r.state->>'start') then viol:=array_append(viol,'start_changed'); end if;
  if array_length(viol,1)>0 then
    update public.server_players set violations=violations+1,flagged=(violations+1>=5) where id=r.id;
    insert into public.audit_log(actor,action,detail) values(auth.uid(),'save_rejected',jsonb_build_object('server',p_server,'violations',viol));
    -- لا نرمي استثناءً هنا: الاستثناء يُلغي المعاملة فيضيع عدّاد المخالفات وسجل التدقيق. نُرجع الرفض كنتيجة عادية.
    return jsonb_build_object('rejected',true,'violations',to_jsonb(viol),'flagged',(r.violations+1>=5),'version',r.state_version,'now',now());
  end if;
  -- الألماس: الخادم هو المرجع. زيادة العميل مسموحة حتى الحد اليومي (مكافآت مجانية فقط)
  cap:=setting('dia_free_daily')::int; used:=case when r.dia_day=current_date then r.dia_free_today else 0 end;
  begin cd:=((p_state->'st2'->>'dia')::numeric)::int-r.dia_seen; exception when others then cd:=0; end;
  if cd>0 then allowed:=least(cd,greatest(0,cap-used)); used:=used+allowed; else allowed:=cd; end if;
  newdia:=greatest(0,r.diamonds+allowed);
  p_state:=jsonb_set(p_state,'{st2,dia}',to_jsonb(newdia),true);
  update public.server_players set burst=bu,burst_at=case when r.burst_at is null or r.burst_at<now()-interval '1 hour' then now() else r.burst_at end,state=p_state,state_version=state_version+1,diamonds=newdia,dia_seen=newdia,dia_free_today=used,dia_day=current_date,score=least(greatest(coalesce(p_score,0),0),1e9),last_saved=now() where id=r.id;
  return jsonb_build_object('version',r.state_version+1,'dia',newdia,'now',now());
end $$;
revoke execute on function public.save_state(uuid,jsonb,int,numeric) from public, anon;
grant execute on function public.save_state(uuid,jsonb,int,numeric) to authenticated, service_role;

-- 0008: تحصين أمني (يُطبَّق بعد 0007). آمن للتكرار. لا يمسّ أي بيانات.
-- 1) search_path ثابت للدوال الست التي حذّر منها Supabase Linter
alter function public.server_now() set search_path = public, pg_temp;
alter function public.state_level(jsonb) set search_path = public, pg_temp;
alter function public.dm_channel(uuid,uuid) set search_path = public, pg_temp;
alter function public.infra_violations(jsonb,jsonb,numeric,numeric) set search_path = public, pg_temp;
alter function public.profiles_pid() set search_path = public, pg_temp;
alter function public.need_auth() set search_path = public, pg_temp;

-- 2) كل دالة في public كان search_path فيها 'public' فقط: أضف pg_temp في النهاية صراحةً
--    (وإلا يُبحث في المخطط المؤقت أولًا ويمكن لمستخدم إنشاء جدول مؤقت يحجب جدولًا حقيقيًا)
do $$ declare r record; begin
 for r in select p.oid::regprocedure as f from pg_proc p join pg_namespace n on n.oid=p.pronamespace
   where n.nspname='public' and p.prokind='f' and exists(select 1 from pg_options_to_table(p.proconfig) o where o.option_name='search_path' and o.option_value in ('public','"public"'))
 loop execute format('alter function %s set search_path = public, pg_temp', r.f); end loop; end $$;

-- 3) setting(text): تكشف عتبات الحماية لأي مستخدم ولا تستخدمها الواجهة. تبقى متاحة للدوال الداخلية وللخدمة فقط
revoke execute on function public.setting(text) from public, anon, authenticated;
grant execute on function public.setting(text) to service_role;

-- 4) chan_ok(u,...): لا تُجيب عن عضوية مستخدم آخر لمن يستدعيها مباشرة (تبقى سياسات RLS والدوال تعمل لأن u = auth.uid())
create or replace function public.chan_ok(u uuid,ch text,w boolean default false) returns boolean language plpgsql stable security definer set search_path=public, pg_temp as $$
declare k text:=split_part(ch,':',1); a text:=split_part(ch,':',2); b text:=split_part(ch,':',3); uu text:='^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
begin
  if u is null or ch is null then return false; end if;
  if auth.uid() is not null and u is distinct from auth.uid() then return false; end if;
  if k in('pub','trd','dip','off') then
    if a !~ uu then return false; end if;
    if k='off' and w then return exists(select 1 from public.profiles where id=u and is_admin); end if;
    return exists(select 1 from public.server_players where server_id=a::uuid and user_id=u);
  elsif k='all' then
    if a !~ uu then return false; end if;
    return exists(select 1 from public.alliance_members where alliance_id=a::uuid and user_id=u);
  elsif k='dm' then
    if a !~ uu or b !~ uu or not (a<b) then return false; end if;
    return a::uuid=u or b::uuid=u;
  elsif k='grp' then
    if a !~ uu then return false; end if;
    return exists(select 1 from public.chat_group_members where group_id=a::uuid and user_id=u);
  end if;
  return false;
end $$;
revoke execute on function public.chan_ok(uuid,text,boolean) from public, anon;
grant execute on function public.chan_ok(uuid,text,boolean) to authenticated, service_role;

-- 0009: التحقق من مدخلات التداول وعرض السعر + حدّ حجم الحفظ الحقيقي (يُطبَّق بعد 0008). آمن للتكرار، لا يمسّ بيانات.
-- 5) التحقق من مدخلات التداول وعرض السعر
-- trade_stock الأصلية تصبح دالة داخلية (للخادم فقط) ويُنشأ غلاف يتحقق من المدخلات أولًا
do $$ begin
 if to_regprocedure('public._trade_stock_core(uuid,text,text,integer,text,integer,numeric)') is null then
   alter function public.trade_stock(uuid,text,text,int,text,int,numeric) rename to _trade_stock_core;
 end if; end $$;
revoke execute on function public._trade_stock_core(uuid,text,text,int,text,int,numeric) from public, anon, authenticated;
grant execute on function public._trade_stock_core(uuid,text,text,int,text,int,numeric) to service_role;
create or replace function public.trade_stock(p_server uuid,p_op text,p_sym text,p_qty int,p_side text,p_version int default null,p_expect numeric default null) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if p_server is null then raise exception 'NO_SERVER'; end if;
  if p_op is null or length(p_op)<8 or length(p_op)>64 or p_op !~ '^[A-Za-z0-9_:.-]+$' then raise exception 'BAD_OP'; end if;
  if p_sym is null or p_sym !~ '^[A-Za-z0-9_]{1,16}$' then raise exception 'UNKNOWN_SYMBOL'; end if;
  if p_side is null or p_side not in('buy','sell') then raise exception 'BAD_SIDE'; end if;
  if p_qty is null or p_qty<1 then raise exception 'BAD_QTY'; end if;
  if p_expect is not null and (p_expect<=0 or p_expect>1000000000) then raise exception 'BAD_VALUE'; end if;
  return public._trade_stock_core(p_server,p_op,p_sym,p_qty,p_side,p_version,p_expect);
end $$;
revoke execute on function public.trade_stock(uuid,text,text,int,text,int,numeric) from public, anon;
grant execute on function public.trade_stock(uuid,text,text,int,text,int,numeric) to authenticated, service_role;

create or replace function public.quote_stock(p_server uuid,p_sym text,p_qty int,p_side text) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare pr numeric; me public.profiles;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into me from public.profiles where id=auth.uid(); if coalesce(me.banned,true) then raise exception 'BANNED'; end if;
  if p_side is null or p_side not in('buy','sell') then raise exception 'BAD_SIDE'; end if;
  if p_qty is null or p_qty<1 or p_qty>public.setting('stock_max_qty') then raise exception 'BAD_QTY'; end if;
  if not exists(select 1 from public.server_players where server_id=p_server and user_id=auth.uid()) then raise exception 'NOT_JOINED'; end if;
  if p_sym is null or not exists(select 1 from public.stock_catalog where sym=p_sym) then raise exception 'UNKNOWN_SYMBOL'; end if;
  perform public.refresh_stock_perf(p_server);
  pr:=public.stock_price(p_server,p_sym);
  return jsonb_build_object('price',pr,'amount',round(pr*p_qty*(case when p_side='buy' then 1.01 else 0.99 end),2),'halted',public.stock_halted(p_server,p_sym),'at',now());
end $$;
revoke execute on function public.quote_stock(uuid,text,int,text) from public, anon;
grant execute on function public.quote_stock(uuid,text,int,text) to authenticated, service_role;

-- 6) حدّ حجم الحفظ: pg_column_size يقيس الحجم المضغوط فيمكن تمرير بيانات مكررة كبيرة. نقيس الحجم النصي الفعلي
create or replace function public.save_state(p_server uuid,p_state jsonb,p_version int,p_score numeric default 0) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare r public.server_players; me public.profiles; el numeric; k text; ov numeric; nv numeric; lim numeric; viol text[]:='{}'; cd int; allowed int; used int; cap int; newdia int; last_ms numeric; skew numeric; bu jsonb:='{}'; ex numeric; used_b numeric; sk text; osh numeric; nsh numeric; enf boolean:=coalesce(setting('econ_enforce_shares'),0)=1;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into me from public.profiles where id=auth.uid();
  if me.banned then raise exception 'BANNED'; end if;
  select * into r from public.server_players where server_id=p_server and user_id=auth.uid() for update;
  if not found then raise exception 'NOT_JOINED'; end if;
  if r.state_version<>p_version then raise exception 'VERSION_CONFLICT:%',r.state_version; end if;
  if p_state is null or jsonb_typeof(p_state)<>'object' then raise exception 'BAD_STATE'; end if;
  if octet_length(p_state::text)>setting('max_state_bytes') then raise exception 'STATE_TOO_LARGE'; end if;
  el:=greatest(0,extract(epoch from (now()-r.last_saved))/3600.0);
  -- أول حفظ: لا حالة سابقة للمقارنة، فنقبل فقط حالة بداية معقولة (يمنع إنشاء حساب بأرصدة/أسهم/شركات مضخّمة أو نقل أرصدة النسخة المستقلة)
  if r.state is null then
    if jsonb_typeof(p_state->'res')='object' then
      for k in select jsonb_object_keys(p_state->'res') loop
        begin nv:=(p_state->'res'->>k)::numeric; exception when others then nv:=null; end;
        if nv is null or nv<0 or nv>setting('first_save_res_max') then viol:=viol||('first_'||k); end if;
      end loop;
    end if;
    if jsonb_typeof(p_state->'sh')='object' and p_state->'sh'<>'{}'::jsonb then viol:=array_append(viol,'first_sh'); end if;
    if jsonb_typeof(p_state->'comp')='object' and p_state->'comp'<>'{}'::jsonb then viol:=array_append(viol,'first_comp'); end if;
  end if;
  if r.state is not null and jsonb_typeof(p_state->'res')='object' then
    if r.burst_at is null or r.burst_at<now()-interval '1 hour' then bu:='{}'::jsonb; else bu:=coalesce(r.burst,'{}'::jsonb); end if;
    for k in select jsonb_object_keys(p_state->'res') loop
      begin nv:=(p_state->'res'->>k)::numeric; exception when others then nv:=null; end;
      if nv is null or nv<0 then viol:=viol||('bad_'||k); continue; end if;
      ov:=coalesce((r.state->'res'->>k)::numeric,0);
      ex:=nv-(ov+el*setting('res_max_hourly'));
      if ex>0 then
        -- الدفعة الاستثنائية (res_burst) تُحسب تراكميًا لكل ساعة، لا لكل حفظ (ثغرة التكرار)
        used_b:=coalesce((bu->>k)::numeric,0);
        if used_b+ex>setting('res_burst') then viol:=viol||('res_'||k); else bu:=jsonb_set(bu,array[k],to_jsonb(used_b+ex),true); end if;
      end if;
    end loop;
  end if;
  -- فحص بيانات البنية التحتية الوطنية (الخادم لا يقبل مستويات أو كفاءات أو استثمارات غير منطقية)
  viol:=viol||public.infra_violations(r.state->'inf',p_state->'inf',el,coalesce((r.state->'res'->>'gold')::numeric,0)+setting('res_burst')+el*setting('res_max_hourly'));
  -- حراسة الأسهم والشركات المدرجة: الزيادة لا تأتي إلا من trade_stock / found_company. وضع المراقبة افتراضي (econ_enforce_shares=0)
  if r.state is not null and jsonb_typeof(p_state->'sh')='object' then
    for sk in select jsonb_object_keys(p_state->'sh') loop
      begin nsh:=(p_state->'sh'->>sk)::numeric; exception when others then nsh:=-1; end;
      osh:=coalesce((r.state->'sh'->>sk)::numeric,0);
      if nsh<0 or nsh>osh then
        if enf then viol:=viol||('sh_'||sk);
        else insert into public.audit_log(actor,action,detail) values(auth.uid(),'econ_monitor',jsonb_build_object('server',p_server,'kind','shares_up','sym',sk,'old',osh,'new',nsh)); end if;
      end if;
    end loop;
  end if;
  if r.state is not null and jsonb_typeof(p_state->'comp')='object' then
    for sk in select jsonb_object_keys(p_state->'comp') loop
      if coalesce(r.state->'comp'->>sk,'')='' then
        if enf then viol:=viol||('comp_'||sk);
        else insert into public.audit_log(actor,action,detail) values(auth.uid(),'econ_monitor',jsonb_build_object('server',p_server,'kind','comp_new','sym',sk)); end if;
      end if;
    end loop;
  end if;
  -- منع إرجاع الزمن أو تقديمه
  begin last_ms:=(p_state->>'last')::numeric; exception when others then last_ms:=null; end;
  if last_ms is not null then
    skew:=abs(last_ms/1000.0-extract(epoch from now()));
    if skew>setting('max_clock_skew_sec') then viol:=array_append(viol,'clock_skew'); end if;
  end if;
  if r.state is not null and (r.state->>'start') is not null and (p_state->>'start') is distinct from (r.state->>'start') then viol:=array_append(viol,'start_changed'); end if;
  if array_length(viol,1)>0 then
    update public.server_players set violations=violations+1,flagged=(violations+1>=5) where id=r.id;
    insert into public.audit_log(actor,action,detail) values(auth.uid(),'save_rejected',jsonb_build_object('server',p_server,'violations',viol));
    -- لا نرمي استثناءً هنا: الاستثناء يُلغي المعاملة فيضيع عدّاد المخالفات وسجل التدقيق. نُرجع الرفض كنتيجة عادية.
    return jsonb_build_object('rejected',true,'violations',to_jsonb(viol),'flagged',(r.violations+1>=5),'version',r.state_version,'now',now());
  end if;
  -- الألماس: الخادم هو المرجع. زيادة العميل مسموحة حتى الحد اليومي (مكافآت مجانية فقط)
  cap:=setting('dia_free_daily')::int; used:=case when r.dia_day=current_date then r.dia_free_today else 0 end;
  begin cd:=((p_state->'st2'->>'dia')::numeric)::int-r.dia_seen; exception when others then cd:=0; end;
  if cd>0 then allowed:=least(cd,greatest(0,cap-used)); used:=used+allowed; else allowed:=cd; end if;
  newdia:=greatest(0,r.diamonds+allowed);
  p_state:=jsonb_set(p_state,'{st2,dia}',to_jsonb(newdia),true);
  update public.server_players set burst=bu,burst_at=case when r.burst_at is null or r.burst_at<now()-interval '1 hour' then now() else r.burst_at end,state=p_state,state_version=state_version+1,diamonds=newdia,dia_seen=newdia,dia_free_today=used,dia_day=current_date,score=least(greatest(coalesce(p_score,0),0),1e9),last_saved=now() where id=r.id;
  return jsonb_build_object('version',r.state_version+1,'dia',newdia,'now',now());
end $$;
revoke execute on function public.save_state(uuid,jsonb,int,numeric) from public, anon;
grant execute on function public.save_state(uuid,jsonb,int,numeric) to authenticated, service_role;


-- ===== تحقق نهائي داخل المعاملة: أي فشل يلغي الترقية كلها =====
do $$ declare x record; c bigint; bad int; begin
  for x in select * from _pre_counts loop
    execute case x.t when 'auth.users' then 'select count(*) from auth.users' else format('select count(*) from public.%I',x.t) end into c;
    if c < x.n then raise exception 'POSTCHECK: نقص في % (% → %)', x.t, x.n, c; end if; end loop;
  select count(*) into bad from _pre_states p join public.server_players s using(id) where md5(coalesce(s.state::text,''))<>p.h;
  if bad>0 then raise exception 'POSTCHECK: تغيّرت حالة % لاعب أثناء الترقية', bad; end if;
  if (select count(*) from public.server_players)<(select count(*) from _pre_states) then raise exception 'POSTCHECK: لاعبون مفقودون'; end if;
  if coalesce((select value::text from public.game_settings where key='econ_enforce_shares'),'0') not in ('0','"0"') then raise exception 'POSTCHECK: الإنفاذ ليس 0'; end if;
  if to_regprocedure('public._trade_stock_core(uuid,text,text,integer,text,integer,numeric)') is null or to_regprocedure('public.quote_stock(uuid,text,integer,text)') is null or to_regclass('public.econ_ledger') is null
  then raise exception 'POSTCHECK: دوال/جداول ناقصة'; end if;
  if has_function_privilege('authenticated','public._trade_stock_core(uuid,text,text,integer,text,integer,numeric)','execute') or has_function_privilege('authenticated','public.setting(text)','execute')
  then raise exception 'POSTCHECK: دالة داخلية مكشوفة'; end if;
  if exists(select 1 from pg_proc p where pronamespace='public'::regnamespace and prokind='f' and not exists(select 1 from pg_options_to_table(p.proconfig) o where o.option_name='search_path' and o.option_value like '%pg_temp'))
  then raise exception 'POSTCHECK: دالة بلا search_path آمن'; end if;
  if exists(select 1 from pg_class where relnamespace='public'::regnamespace and relkind='r' and not relrowsecurity) then raise exception 'POSTCHECK: جدول بلا RLS'; end if;
  raise notice 'EMPIRE X: الترقية 0005→0009 نجحت والتحقق سليم';
end $$;
commit;
select 'UPGRADE OK' as result, (select count(*) from public.server_players) players, (select count(*) from auth.users) users,
  (select value::text from public.game_settings where key='econ_enforce_shares') econ_enforce_shares;
