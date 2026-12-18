# المعاينة: الحالة والبدائل
**الحالة:** رابط Vercel Preview مرتبط بـStaging **لم يُنشأ** — الشبكة تحجب `*.supabase.co` (Staging) وVercel من بيئة التنفيذ (HTTP 403). لا حساب تجريبي على Staging لأن تسجيل الدخول يحتاج وصول الشبكة (ولا تُكتب كلمات سر).
## ما أفعله الآن (محلي كامل)
`EMPIRE-X-iPhone/tools/local_preview.py` يشغّل الواجهة v2 فوق PostgreSQL محلي حقيقي (الدوال وRLS تُنفَّذ فعليًا)، وهو نفس ما تعتمد عليه اختبارات Playwright. الحساب الاصطناعي يُنشأ بزر «تجربة».
## حزمة النشر (Preview على Vercel → Staging فقط)
1. `python3 EMPIRE-X-iPhone/deploy/build.py` يولّد `deploy/public`.
2. في Vercel: مشروع للفرع `batch13/visual-completion-staging`؛ متغيرات بيئة **Preview فقط**: `NEXT_PUBLIC_SUPABASE_URL=https://mcsnjftcjagrlfnwxlqs.supabase.co` و`NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY=<المفتاح العام>`. `deploy/write-config.py` يرفض أي مفتاح سري ويرفض ربط Preview بمرجع الإنتاج.
3. لا تربط نطاق Production بهذا الفرع.
## المطلوب منك لفتح الاتصال
- في claude.ai > Settings > Capabilities (أو إعدادات المنظمة): السماح بالنطاقين `mcsnjftcjagrlfnwxlqs.supabase.co` ونطاق Vercel (`*.vercel.app`/`vercel.com`) فقط. بعدها أنفّذ: اختبار Realtime WebSocket وRate Limiting، وتحقق رابط Preview.
- ربط مستودع GitHub بمشروع Vercel (لا أملك صلاحية ذلك).
