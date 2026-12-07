# 09 — النشر والتراجع

## قبل النشر
1. تشغيل `prod-backup` (GitHub Actions) والتحقق من نجاح الاستعادة.
2. مراجعة Preview لفرع `release/pre-launch-hardening` (Vercel ينشئه تلقائيًا ويربطه بـStaging فقط عبر `write-config.py`).
3. على Preview: تسجيل دخول بريد + Google، فتح كل التبويبات، لوحة الإدارة + MFA، فتح DevTools ⇒ Console: لا «Content Security Policy».

## النشر (بعد موافقتك فقط)
- دمج PR إلى `main` ⇒ Vercel ينشر Production. لا ترحيلات قاعدة بيانات مطلوبة لهذا الإصدار.
- إن دُمج `ux/phase-2-2-uipro` أيضًا: حل تعارض `deploy/public/index.html` و`sw.js` بإعادة `python3 EMPIRE-X-iPhone/deploy/build.py`.

## التحقق بعد النشر (5 دقائق)
`curl -sI https://empirexgame.com/` ⇒ وجود `content-security-policy`, `strict-transport-security: …includeSubDomains`؛ فتح اللعبة على الجوال؛ `error_log` بلا أخطاء جديدة.

## التراجع
- الأسرع: Vercel ⇒ Deployments ⇒ Promote النشر السابق (ثوانٍ).
- Git: `git revert` لدمج الإصدار.
- إن كسرت CSP شيئًا فقط: revert للالتزام `841ddf6` وحده (هيدرز) دون الواجهة.
- Staging (سحب الصلاحيات): التراجع بـ`grant insert, update, delete on <table> to authenticated` — غير مستحسن.
