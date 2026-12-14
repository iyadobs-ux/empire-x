begin;
drop trigger if exists v2_build_done_notify on public.build_queue; drop trigger if exists v2_battle_notify on public.v2_battles; drop trigger if exists v2_rsch_notify on public.v2_rsch;
drop trigger if exists v2_trade_notify on public.v2_trade_offers; drop trigger if exists v2_treaty_notify on public.v2_treaties;
drop function if exists public.v2_trg_build_notify(), public.v2_trg_battle_notify(), public.v2_trg_rsch_notify(), public.v2_trg_trade_notify(), public.v2_trg_treaty_notify();
drop function if exists public.v2_notifications(text,boolean,int), public.v2_notif_count(), public.v2_notif_delete(bigint[]), public.v2_notif_prefs(text[]), public.v2_notify_cat(uuid,text,text,text,text), public.v2_notif_cat_of(text,text);
drop function if exists public.player_ticket_create2(text,text,text,text,uuid), public.player_ticket_close(bigint), public.player_ticket_reopen(bigint);
commit; -- الجداول/الأعمدة تبقى (لا حذف بيانات)
