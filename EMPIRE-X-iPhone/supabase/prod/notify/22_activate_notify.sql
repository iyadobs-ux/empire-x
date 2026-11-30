-- EMPIRE X — إشعارات التسجيل على Production: ٣) التفعيل — بعد نجاح 21 ونشر الوظيفة وإدخال الأسرار.
-- المتطلبات (خارج SQL):
--   أ) نشر Edge Function «signup-notifications» (نفس الكود المختبر على Staging) على مشروع Production مع verify_jwt=true.
--   ب) أسرار الوظيفة على Production: RESEND_API_KEY و NOTIFY_TO (يدخلها المالك من لوحة Supabase؛ لا تُكتب هنا).
--      NOTIFY_FROM اختياري (الافتراضي notifications@empirexgame.com — النطاق موثّق في Resend).
-- الخطوة ١: مفتاح البوابة = مفتاح anon العام لمشروع Production (عام وليس سرًا؛ يُحفظ في Vault حتى لا يُكتب في الكود)
--   يُستبدل __PROD_ANON_JWT__ وقت التنفيذ بقيمة anon (legacy) لمشروع rjkytwrgtxrnpwkalfyv.
do $$ begin
  if not exists(select 1 from vault.secrets where name='signup_notify_gateway_key') then
    perform vault.create_secret('__PROD_ANON_JWT__','signup_notify_gateway_key','Production anon (public) JWT for Edge gateway verify_jwt'); end if; end $$;
-- الخطوة ٢: رسالة اختبار (تُسجّل في notify_email_log بنوع test) — قبل تفعيل الإرسال التلقائي
select net.http_post(url:='https://rjkytwrgtxrnpwkalfyv.supabase.co/functions/v1/signup-notifications', body:=jsonb_build_object('mode','test'),
  headers:=jsonb_build_object('Content-Type','application/json','x-cron-secret',(select decrypted_secret from vault.decrypted_secrets where name='signup_notify_cron_secret'),
    'Authorization','Bearer '||(select decrypted_secret from vault.decrypted_secrets where name='signup_notify_gateway_key'),'apikey',(select decrypted_secret from vault.decrypted_secrets where name='signup_notify_gateway_key')),
  timeout_milliseconds:=20000) as request_id;
-- تحقق: select status_code, content from net._http_response order by id desc limit 1;  ← يجب ok=true و resend_id
-- ثم يتحقق المالك من وصول الرسالة فعليًا (لوحة Resend / البريد) قبل الخطوة ٣.
-- الخطوة ٣ (بعد تأكيد وصول رسالة الاختبار): تفعيل الإرسال التلقائي للتسجيلات الجديدة فقط (الحسابات الحالية لا تُرسل)
-- select public.signup_notify_configure('https://rjkytwrgtxrnpwkalfyv.supabase.co/functions/v1/signup-notifications', true);
