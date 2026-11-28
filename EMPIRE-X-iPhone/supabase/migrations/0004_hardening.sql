-- EMPIRE X — 0004: تحصين (تحديث تدريجي آمن؛ لا يحذف ولا يعيد إنشاء أي جدول)
-- 1) رفض الحفظ المشبوه يُسجَّل فعلًا (العدّاد + audit_log) ويُرجع {rejected:true} بدل استثناء يُلغي التسجيل.
-- 2) سقف لاعبي السيرفرات = عدد الدول (174) لأن كل دولة تُحجز للاعب واحد.
-- 3) النقاط تُقيَّد بين 0 و1e9.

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
    -- لا نرمي استثناءً هنا: الاستثناء يُلغي المعاملة فيضيع عدّاد المخالفات وسجل التدقيق. نُرجع الرفض كنتيجة عادية.
    return jsonb_build_object('rejected',true,'violations',to_jsonb(viol),'flagged',(r.violations+1>=5),'version',r.state_version,'now',now());
  end if;
  -- الألماس: الخادم هو المرجع. زيادة العميل مسموحة حتى الحد اليومي (مكافآت مجانية فقط)
  cap:=setting('dia_free_daily')::int; used:=case when r.dia_day=current_date then r.dia_free_today else 0 end;
  begin cd:=((p_state->'st2'->>'dia')::numeric)::int-r.dia_seen; exception when others then cd:=0; end;
  if cd>0 then allowed:=least(cd,greatest(0,cap-used)); used:=used+allowed; else allowed:=cd; end if;
  newdia:=greatest(0,r.diamonds+allowed);
  p_state:=jsonb_set(p_state,'{st2,dia}',to_jsonb(newdia),true);
  update public.server_players set state=p_state,state_version=state_version+1,diamonds=newdia,dia_seen=newdia,dia_free_today=used,dia_day=current_date,score=least(greatest(coalesce(p_score,0),0),1e9),last_saved=now() where id=r.id;
  return jsonb_build_object('version',r.state_version+1,'dia',newdia,'now',now());
end $$;

update public.servers set max_players=least(max_players,174) where max_players>174;

-- الصلاحيات: save_state كانت ممنوحة لـ authenticated؛ إعادة تعريف الدالة تحافظ عليها، ونؤكدها صراحةً:
revoke execute on function public.save_state(uuid,jsonb,int,numeric) from public, anon;
grant execute on function public.save_state(uuid,jsonb,int,numeric) to authenticated, service_role;
