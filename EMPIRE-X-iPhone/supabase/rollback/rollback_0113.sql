-- تراجع 0113: يعيد v2_fin_idem وv2_bond_issue لتعريف 0112 ويحذف كائنات البورصة فقط
begin;
delete from public.v2_effect_instances where source like 'bourse:%';
create or replace function public.v2_fin_idem(p_fn text, p_idem text, out uid uuid, out eid uuid, out cached jsonb) returns record
language plpgsql security definer set search_path = public as $$
begin
  select * into uid, eid, cached from v2_gov_idem(p_fn, p_idem);
  if cached is null then perform v2_fin_settle(eid); end if;
end $$;
create or replace function public.v2_bond_issue(p_amt numeric, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; f v2_fin; s empire_state; cap numeric; out jsonb;
begin
  select * into uid, eid, cached from v2_fin_idem('bond_issue', p_idem); if cached is not null then return cached; end if;
  select * into f from v2_fin where empire_id = eid; select * into s from empire_state where empire_id = eid;
  if p_amt is null or p_amt < 1000 or p_amt <> trunc(p_amt) then raise exception 'BOND_AMOUNT_INVALID'; end if;
  if f.arrears > 0 then raise exception 'ARREARS_OUTSTANDING'; end if;
  cap := v2_num('v2.bond_cap_per_hq', 25000) * s.hq_level - coalesce((select sum(amt) from v2_bonds where empire_id = eid and state = 'active'), 0);
  if p_amt > cap then raise exception 'BOND_CAP_EXCEEDED'; end if;
  insert into v2_bonds (empire_id, amt, rate, until) values (eid, p_amt, f.rate + 2, now() + make_interval(hours => v2_num('v2.bond_hours', 48)::int));
  update empire_resources set amount = amount + p_amt where empire_id = eid and res_code = 'gold';
  insert into v2_gov_log (empire_id, kind, detail) values (eid, 'bond', jsonb_build_object('amt', p_amt, 'rate', f.rate + 2));
  insert into audit_log (actor, action, detail) values (uid, 'v2.bond', jsonb_build_object('empire', eid, 'amt', p_amt));
  out := jsonb_build_object('ok', true, 'amt', p_amt); insert into v2_idem values (uid, 'bond_issue', p_idem, out); return out;
end $$;
drop function if exists public.v2_rsv_move(text,text,numeric,text), public.v2_stk_list(text,text), public.v2_stk_sell(text,bigint,text), public.v2_stk_buy(text,bigint,text),
  public.v2_bourse_state(), public.v2_bourse_settle(uuid), public.v2_rating_spread(uuid), public.v2_rating_letter(numeric), public.v2_rating_score(uuid),
  public.v2_rsv_total(uuid), public.v2_slot(), public.v2_stk_px(text,uuid,bigint);
drop table if exists public.v2_bourse, public.v2_rsv, public.v2_stk_listed, public.v2_stk_hold, public.v2_stk_defs;
delete from public.game_settings where key in ('v2.stk_list_cost','v2.stk_div_h','v2.stk_fee','v2.stk_list_fx','v2.rsv_step');
commit;
