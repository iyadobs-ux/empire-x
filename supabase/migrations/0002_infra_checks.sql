-- EMPIRE X | امباير اكس — 0002: التحقق من بيانات البنية التحتية الوطنية على الخادم
create or replace function public.infra_violations(o jsonb,n jsonb,el numeric,gold_allow numeric) returns text[] language plpgsql immutable as $f$
declare v text[]:='{}'; k text; p jsonb; sl_n numeric:=0; sl_o numeric:=0; inv_n numeric:=0; inv_o numeric:=0; dn numeric; do_ numeric; ql int:=0; lv numeric; ef numeric; x numeric;
 ids text[]:=array['road_hw','road_tun','rail_p','rail_f','rail_m','air_dom','air_int','air_cargo','port_c','port_o','pow_gas','pow_sol','pow_nuc','pow_grid','wat_des','wat_dam','wat_net','tel_fib','tel_5g','tel_dc','hea_h','hea_med','hea_em','edu_s','edu_u','edu_r','urb_smart','urb_park','urb_sport','urb_zone'];
begin
  if n is null or n='null'::jsonb then return v; end if;
  if jsonb_typeof(n)<>'object' then return array['inf_type']; end if;
  if jsonb_typeof(n->'P')='object' then
    for k,p in select * from jsonb_each(n->'P') loop
      begin
        if jsonb_typeof(p)<>'object' then v:=array_append(v,'inf_entry_type'); continue; end if;
        lv:=(p->>'lv')::numeric; ef:=(p->>'eff')::numeric;
        if lv<0 or lv>10 or lv<>floor(lv) then v:=array_append(v,'inf_level_range'); end if;
        if ef<-0.01 or ef>100.01 then v:=array_append(v,'inf_eff_range'); end if;
        if not ((p->>'id')=any(ids)) then v:=array_append(v,'inf_unknown_project'); end if;
        if k !~ '^c[0-9]{1,2}[|]' then v:=array_append(v,'inf_bad_key'); end if;
        sl_n:=sl_n+lv;
        if coalesce((p->>'mig')::int,0)=0 then inv_n:=inv_n+coalesce((p->>'inv')::numeric,0); end if;
      exception when others then v:=array_append(v,'inf_bad_entry'); end;
    end loop;
  end if;
  if jsonb_typeof(n->'J')='array' then
    if jsonb_array_length(n->'J')>6 then v:=array_append(v,'inf_too_many_joint'); end if;
    for p in select * from jsonb_array_elements(n->'J') loop
      begin x:=(p->>'sh')::numeric; if x<30 or x>80 then v:=array_append(v,'inf_joint_share'); end if; exception when others then v:=array_append(v,'inf_joint_bad'); end;
    end loop;
  end if;
  if jsonb_typeof(n->'q')='array' and jsonb_array_length(n->'q')>4 then v:=array_append(v,'inf_queue_len'); end if;
  if jsonb_typeof(n->'co')='array' and jsonb_array_length(n->'co')>6 then v:=array_append(v,'inf_companies'); end if;
  begin x:=coalesce((n->>'mb')::numeric,1); if x<0 or x>2 then v:=array_append(v,'inf_budget'); end if; exception when others then v:=array_append(v,'inf_budget'); end;
  if jsonb_typeof(n->'ct')='object' then
    for k,p in select * from jsonb_each(n->'ct') loop
      begin x:=(p->>'r')::numeric; if x<0 or x>100 then v:=array_append(v,'inf_rating'); end if; exception when others then v:=array_append(v,'inf_rating'); end;
    end loop;
  end if;
  if o is not null and jsonb_typeof(o)='object' then
    if jsonb_typeof(o->'P')='object' then
      for k,p in select * from jsonb_each(o->'P') loop
        begin sl_o:=sl_o+(p->>'lv')::numeric; if coalesce((p->>'mig')::int,0)=0 then inv_o:=inv_o+coalesce((p->>'inv')::numeric,0); end if; exception when others then null; end;
      end loop;
    elsif jsonb_typeof(o->'lv')='object' then
      for k,p in select * from jsonb_each(o->'lv') loop begin sl_o:=sl_o+p::text::numeric; exception when others then null; end; end loop;
    end if;
    begin dn:=coalesce((n->>'done')::numeric,0); do_:=coalesce((o->>'done')::numeric,0);
      if dn<do_ then v:=array_append(v,'inf_done_back'); end if;
      if jsonb_typeof(o->'q')='array' then ql:=jsonb_array_length(o->'q'); end if;
      if dn-do_>4+ql+floor(el*30) then v:=array_append(v,'inf_done_jump'); end if;
      if sl_n-sl_o>greatest(0,dn-do_) then v:=array_append(v,'inf_levels_free'); end if;
    exception when others then v:=array_append(v,'inf_done_bad'); end;
    if inv_n-inv_o>gold_allow then v:=array_append(v,'inf_invest_exceeds'); end if;
  end if;
  return v;
end $f$;

create or replace function public.save_state(p_server uuid,p_state jsonb,p_version int,p_score numeric default 0) returns jsonb language plpgsql security definer set search_path=public as $$
declare r public.server_players; me public.profiles; el numeric; k text; ov numeric; nv numeric; lim numeric; viol text[]:='{}'; cd int; allowed int; used int; cap int; newdia int; last_ms numeric; skew numeric;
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
    for k in select jsonb_object_keys(p_state->'res') loop
      begin nv:=(p_state->'res'->>k)::numeric; exception when others then nv:=null; end;
      if nv is null or nv<0 then viol:=viol||('bad_'||k); continue; end if;
      ov:=coalesce((r.state->'res'->>k)::numeric,0);
      lim:=ov+setting('res_burst')+el*setting('res_max_hourly');
      if nv>lim then viol:=viol||('res_'||k); end if;
    end loop;
  end if;
  -- فحص بيانات البنية التحتية الوطنية (الخادم لا يقبل مستويات أو كفاءات أو استثمارات غير منطقية)
  viol:=viol||public.infra_violations(r.state->'inf',p_state->'inf',el,coalesce((r.state->'res'->>'gold')::numeric,0)+setting('res_burst')+el*setting('res_max_hourly'));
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
    raise exception 'REJECTED:%',array_to_string(viol,',');
  end if;
  -- الألماس: الخادم هو المرجع. زيادة العميل مسموحة حتى الحد اليومي (مكافآت مجانية فقط)
  cap:=setting('dia_free_daily')::int; used:=case when r.dia_day=current_date then r.dia_free_today else 0 end;
  begin cd:=((p_state->'st2'->>'dia')::numeric)::int-r.dia_seen; exception when others then cd:=0; end;
  if cd>0 then allowed:=least(cd,greatest(0,cap-used)); used:=used+allowed; else allowed:=cd; end if;
  newdia:=greatest(0,r.diamonds+allowed);
  p_state:=jsonb_set(p_state,'{st2,dia}',to_jsonb(newdia),true);
  update public.server_players set state=p_state,state_version=state_version+1,diamonds=newdia,dia_seen=newdia,dia_free_today=used,dia_day=current_date,score=coalesce(p_score,0),last_saved=now() where id=r.id;
  return jsonb_build_object('version',r.state_version+1,'dia',newdia,'now',now());
end $$;
