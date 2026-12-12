-- تراجع 0118: يعيد v2_allied (0106) وغلاف v2_settle_at (0117) ويحذف كائنات الأمن/الدبلوماسية/المنظمات وتأثيراتها (dip:/secx:/sab:/org:/orgm:).
begin;
drop trigger if exists v2_battle_dip on public.v2_battles; drop trigger if exists v2_aid_dip on public.v2_aid_log;
create or replace function public.v2_allied(x uuid, y uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from v2_alliance_members m1 join v2_alliance_members m2 on m1.alliance_id = m2.alliance_id where m1.empire_id = x and m2.empire_id = y)
      or exists (select 1 from v2_treaties t where t.status = 'active' and t.ends_at > now() and ((t.a = x and t.b = y) or (t.a = y and t.b = x))) $$;
create or replace function public.v2_settle_at(p_empire uuid, p_now timestamptz) returns void language plpgsql security definer set search_path = public as $$
begin perform v2_settle_core(p_empire, p_now); perform v2_ind_settle(p_empire); perform v2_mil_upkeep(p_empire); end $$;
revoke all on function public.v2_settle_at(uuid, timestamptz) from public, anon, authenticated;
delete from public.v2_effect_instances where source like 'dip:%' or source like 'secx:%' or source like 'sab:%' or source like 'org:%' or source like 'orgm:%';
drop function if exists public.v2_org_vote(bigint,boolean,text), public.v2_org_propose(text,text,uuid,text), public.v2_org_leave(text,text), public.v2_org_join(text,text), public.v2_org_state(), public.v2_threat_trace(bigint,text), public.v2_spy(uuid,text,text), public.v2_crackdown(text), public.v2_secx_up(text,text), public.v2_sec_state(), public.v2_sanction_lift(uuid,text), public.v2_sanction(uuid,text), public.v2_agree_cancel(bigint,text), public.v2_agree_respond(bigint,boolean,text), public.v2_agree_propose(uuid,text,text), public.v2_dip_state(), public.v2_org_fx(uuid), public.v2_org_lazy(uuid), public.v2_secx_settle(uuid), public.v2_dip_lazy(uuid), public.v2_agree_fx(uuid), public.v2_trg_aid(), public.v2_trg_battle(), public.v2_rep_of(uuid), public.v2_rel_of(uuid,uuid), public.v2_rel_add(uuid,uuid,numeric), public.v2_rep_add(uuid,numeric), public.v2_fx_put(uuid,text,numeric,text,timestamptz);
drop table if exists public.v2_org_votes, public.v2_org_motions, public.v2_org_members, public.v2_org_defs, public.v2_threat_src, public.v2_threats, public.v2_intel_reports, public.v2_ops, public.v2_secx, public.v2_sanctions, public.v2_agreements, public.v2_rel, public.v2_rep;
delete from public.game_settings where key in ('v2.sanction_cost','v2.sanction_hours','v2.sanction_max','v2.agree_days','v2.agree_max','v2.spy_base_gold','v2.recon_cost','v2.sabotage_cost','v2.crack_cost','v2.org_vote_h','v2.org_quorum','v2.org_motion_cost','v2.org_min_rep','v2.org_min_hq');
commit;
