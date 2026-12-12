-- 0123: تثبيت search_path لخمس دوال مساعدة (تحذير Supabase function_search_path_mutable). لا تغيير في المنطق ولا في البيانات.
alter function public.v2_fin_spend_pct(jsonb) set search_path = public, pg_temp;
alter function public.v2_period_key(text)     set search_path = public, pg_temp;
alter function public.v2_period_start(text)   set search_path = public, pg_temp;
alter function public.v2_rating_letter(numeric) set search_path = public, pg_temp;
alter function public.v2_slot()               set search_path = public, pg_temp;
