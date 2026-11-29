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
