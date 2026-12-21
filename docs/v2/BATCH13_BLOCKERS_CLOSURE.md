# إغلاق العوائق المتبقية — Batch 13 (2026-12-21)

## 1) الوصول إلى Vercel
فُحص: لا Vercel CLI مثبّت، لا VERCEL_TOKEN، لا VERCEL_OIDC_TOKEN، لا جلسة دخول (`~/.vercel` غير موجود) — لذا `vercel whoami/curl` غير ممكنة ولن أستخدم تسجيل دخول تفاعليًا (حسابك). المعاينة تحوّل إلى صفحة Vercel Login (SSO). لم أعطّل الحماية ولم أحفظ رموزًا.
**الطريقة المعتمدة (متاحة في كل الخطط — Vercel Docs):**
1. لوحة Vercel → المشروع → Deployments → اختر نشر المعاينة (`empire-p2cptiy3u…` أو الأحدث للفرع).
2. زر **Share** → من القائمة اختر **Anyone with the link** → انسخ الرابط (يحوي `?_vercel_share=…`).
3. أرسله لي هنا. (Hobby: رابط واحد فقط للحساب كله.) للإلغاء: Share → Only people with access. الإدارة: Settings → Deployment Protection → Access → Shareable Links.
الرابط سريّ: لا يُحفظ في GitHub.

## 2) الأمان
- **0147** (جاهز محليًا، غير مطبّق): تثبيت search_path للدالتين `v2_guard_flow_ro` و`v2_guard_ref`. SHA الترحيل `be2d3e6fa1f52178547b63febf4f4676d3e38fd2aab0f34745b23924c4f73c0d`، التراجع `1c49c4d551a8bb6d22a93adcb5e8b78e2c9afecad31cac45fe2b5eb4db5217e6`. اختبار `tests/v2-0147.pg16.sh` 11/11 (ACL لم يتغيّر، idempotent، تراجع، إعادة تطبيق، العلم 0).
- **مراجعة 298 دالة SECURITY DEFINER** (متاحة لـauthenticated) على نسخة محلية مطابقة (0127–0147؛ لا كتابة على Staging): استدعاء كل دالة بدور authenticated (أ) بلا هوية (uid فارغ) و(ب) بمستخدم بلا ملف/دولة، داخل معاملة تُلغى. النتيجة: **0 دالة نجحت** بلا هوية؛ كل الدوال رفضت (AUTH/NO_EMPIRE/BANNED/NOT_JOINED/ADMIN_ONLY…). بتمرير نصوص صالحة لدوال admin_* ما زالت ترفض (ADMIN_ONLY). الدوال التي رفضت بخطأ تحقق مدخلات (COUNT_INVALID…) فُحص نصها: كلها تستدعي `auth.uid()` أو `v2_my_empire()` أو `admin_guard`. حدود المنهج: مدخلات null/نص ثابت لا تغطي كل المسارات؛ الاختبارات الوظيفية (v2-sec-hardening 136) تغطي المسارات الإيجابية والسلبية. لا دالة تحتاج سحب EXECUTE من authenticated؛ كلها واجهات لاعبين/إدارة مقصودة.
- **حماية كلمات المرور المسرّبة**: ميزة HaveIBeenPwned في Supabase **للخطة Pro فأعلى فقط** — لا يمكن تفعيلها مجانًا. البدائل المجانية: (أ) Auth → Sign In / Providers → Email: ارفع **Minimum password length** إلى 10 على Staging والإنتاج (يدويًا من لوحة Supabase)؛ (ب) أبقِ التحذير كمخاطرة مقبولة موثقة حتى الترقية؛ (ج) فحص عميل بنقطة k-anonymity المجانية `api.pwnedpasswords.com/range` — ميزة جديدة خارج النطاق، لا أنفذها دون طلبك.

## 3) حسابات الاختبار (لا تُنشأ قبل موافقتك)
- لاعبان: `b13-test-a@…` و`b13-test-b@…` (بريد تملكه أو alias)، يُسجَّلان عبر الواجهة، كلمة المرور تُدخلها أنت. معرّفاتهما تُسجَّل في المصفوفة للتنظيف لاحقًا (بمعاينة وموافقة، وبمعرّفات صريحة فقط).
- مشرف معزول بأقل صلاحية: دور `moderator` (30) عبر دعوة من حسابك (`admin_invite` ثم `admin_accept_invite`) لاختبار حدود الصلاحيات (يجب أن يُمنع من الإعدادات والمالية)؛ اختبار الإعدادات والتدقيق يتم بحسابك الإداري أنت. لا ترقية فوق ما يلزم.
- لا لمس للحسابات الثلاثة (اياد، دولة الاختبار، مملكة التجربة).
- **Google OAuth على Staging فقط:** في Google Cloud Console (مجاني) أنشئ OAuth Client (Web): Authorized redirect URI = `https://mcsnjftcjagrlfnwxlqs.supabase.co/auth/v1/callback`؛ ثم في Supabase (مشروع Staging) → Authentication → Providers → Google: فعّل وأدخل Client ID/Secret بنفسك؛ وفي URL Configuration أضف رابط المعاينة (والـ share) لقائمة Redirect URLs. لا شيء من هذا على Production، ولا أسرار في GitHub، ولا أطلب الأسرار في المحادثة.

## 4) المتصفحات
Playwright 1.63 مثبّت لكن تنزيل Firefox/WebKit **محجوب** (`cdn.playwright.dev` و`playwright.download.prss.microsoft.com` غير مسموحين). لفتحهما: claude.ai → Settings → Capabilities → Allowed domains: أضف هذين النطاقين، ثم أثبّتهما محليًا مجانًا. WebKit ليس بديلًا كاملًا عن Safari الحقيقي (اختبار iPhone/Safari الفعلي يدوي منك).

## 5) أداء المدينة على Slow3G (هدف <5ث)
قيد التنفيذ بواسطة وكيل منفصل (واجهة فقط، بلا ميزات)؛ النتيجة تُلحق عند الانتهاء.
