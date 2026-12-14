begin;
drop function if exists public.v2_exchange(text,text,numeric,numeric,text);
drop function if exists public.v2_exchange_quote(text,text,numeric);
drop function if exists public.v2_exch_price(uuid);
-- السجلات تُحفظ (لا حذف بيانات): أعد تسميتها بدل الإسقاط
alter table if exists public.v2_exchange_log rename to v2_exchange_log_rolledback;
alter table if exists public.v2_exchange_day rename to v2_exchange_day_rolledback;
delete from public.game_settings where key like 'v2.exch\_%' escape '\';
commit;
