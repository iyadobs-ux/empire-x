-- EMPIRE X — تراجع آمن عن 0015 (التحديث المستمر) وأجزاء 0014 الإضافية — لا يحذف أي جدول أو صف أو عمود
-- يُبقي عمدًا:
--   * heartbeat(p_server,p_state) بقيم افتراضية: يقبل الاستدعاء القديم بلا معاملات، فاللعبة تعمل قبل/بعد التراجع.
--   * إصلاح القراءة فقط (الدوال الإدارية VOLATILE + حارس الصلاحيات): التراجع عنه يعيد فشل صفحات اللوحة.
--   * جدول admin_live_signals والأعمدة الجديدة (presence_off, last_server): بيانات صغيرة غير ضارة.
begin;
-- 1) إيقاف كل مشغّلات الإشارات (لا كتابة إضافية على أي عملية للاعبين)
do $$ declare r record; begin
  for r in select c.relname from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace
           where n.nspname='public' and t.tgname='live_bump' loop
    execute format('drop trigger if exists live_bump on public.%I',r.relname);
  end loop; end $$;
-- 2) إخراج جدول الإشارات من Realtime
do $$ begin alter publication supabase_realtime drop table public.admin_live_signals; exception when others then null; end $$;
-- 3) سحب تنفيذ الدوال الجديدة من المسجّلين (تعود الواجهة للتحديث اليدوي)
revoke execute on function public.admin_live_stats() from authenticated;
revoke execute on function public.admin_errors(text,int) from authenticated;
revoke execute on function public.admin_name_maps() from authenticated;
commit;
-- تحقق (يجب أن يرجع 0): select count(*) from pg_trigger where tgname='live_bump';
