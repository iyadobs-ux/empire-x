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
