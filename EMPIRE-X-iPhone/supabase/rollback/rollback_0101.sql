-- تراجع 0101: يزيل كائنات القرارات/المهام/FTUE المنشأة حديثًا فقط (بيانات v2 فقط).
begin;
drop function if exists public.v2_ftue_state(), public.v2_advisor(), public.v2_ftue_skip(text), public.v2_ftue_welcome(),
  public.v2_quest_claim(text,text), public.v2_apply_decision(text,text,text), public.v2_preview_decision(text,text),
  public.v2_decision_run(uuid,text,text,boolean), public.v2_ftue_sync(uuid), public.v2_quest_met(uuid,jsonb);
drop table if exists public.v2_quest_progress, public.v2_quest_defs, public.v2_decision_log, public.v2_decision_defs;
alter table public.empire_state drop column if exists ftue_welcomed;
commit;
