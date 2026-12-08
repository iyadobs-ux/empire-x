-- تراجع 0021: يحذف جدول أحداث التحليلات ودالتيه فقط. لا يمس أي بيانات لاعبين.
begin;
drop function if exists public.admin_ux_metrics(int);
drop function if exists public.log_ux_events(jsonb,text,jsonb);
drop table if exists public.player_ux_events;
commit;
