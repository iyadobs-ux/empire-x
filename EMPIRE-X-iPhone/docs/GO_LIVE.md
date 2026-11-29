# الربط الفعلي: الدومين + Vercel + Resend + Supabase + Google (خطوات تحتاج حساباتك)

> **الحالة الصادقة:** لم أستطع الوصول إلى Vercel أو Supabase أو empirexgame.com من بيئتي، ولا إلى متصفحك. **لا شيء في هذه الوثيقة اختُبر فعليًا.** كل خطوة هنا تُنفَّذ من حساباتك، ثم تشغّل `tools/live_check.mjs` (للقراءة فقط) وترسل لي نتيجته لأتحقق.
> **سرية المفاتيح:** مفتاح Resend وسر Google يُدخلان في لوحة Supabase فقط. لا تلصقهما في المحادثة ولا في الكود ولا في `config.js`.

## 1) الدومين على Vercel (المشروع الحالي، بلا مشروع جديد)
1. Vercel → المشروع `empire-x` → **Settings → Domains → Add**: `empirexgame.com` ثم `www.empirexgame.com` (اجعل أحدهما يحوّل للآخر).
2. أضف سجلات DNS التي يعرضها Vercel بالضبط عند مزوّد الدومين (غالبًا: `A @ → 76.76.21.21` و`CNAME www → cname.vercel-dns.com`؛ اعتمد القيم الظاهرة في لوحة Vercel لأنها قد تتغير). انتظر حالة **Valid Configuration**.
3. **Settings → Git → Production Branch:** اجعله `main` (لن ندمج الآن؛ حتى ذلك الحين أنشر الإنتاج الأول من الفرع بـ Promote على المعاينة المعتمدة، أو أبقِ الدومين على آخر نشر ناجح).
4. **Root Directory** = `EMPIRE-X-iPhone/deploy` ومتغيرا البيئة `NEXT_PUBLIC_SUPABASE_URL` و`NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` (المفتاح العام فقط).
5. **الدخول دون حساب Vercel:** الدومين الإنتاجي عام. أما روابط المعاينة فقد تطلب تسجيل Vercel إذا كان Deployment Protection مفعّلًا (Settings → Deployment Protection) — اتركه على «Standard Protection» وأعط اللاعبين الدومين الإنتاجي فقط. أوقف Vercel Toolbar (Settings → General → Vercel Toolbar) لإخفاء الأيقونة السوداء.
6. تحقق: `SITE=https://empirexgame.com node tools/live_check.mjs` ثم افتح الموقع من نافذة خاصة، وتأكد أن التذييل/التشخيص `/diag.html` يعرض آخر نسخة.

## 2) Resend ⇄ Supabase (البريد)
1. Resend → **Domains → Add** `empirexgame.com` → أضف سجلات DNS (SPF/DKIM) كما تعرضها Resend → **Verify** (يجب أن تصبح Verified).
2. Supabase → **Authentication → Emails → SMTP Settings → Enable Custom SMTP:**
   - Sender email: `no-reply@empirexgame.com` · Sender name: `EMPIRE X | امباير اكس`
   - Host: `smtp.resend.com` · Port: `465` (أو 587) · Username: `resend` · Password: *مفتاح API الخاص بك* (يُلصق هنا فقط).
3. **Authentication → Providers → Email:** فعّل **Confirm email**. (يُفضّل رفع حد الإرسال من Rate Limits بعد تفعيل SMTP المخصص.)
4. **Authentication → Email Templates:** عرّب Confirm signup وReset password. مثال لنص التأكيد: «مرحبًا بك في EMPIRE X | امباير اكس — اضغط الرابط لتأكيد بريدك.» ونص الاستعادة: «طلبت استعادة كلمة المرور — اضغط الرابط لاختيار كلمة جديدة. إن لم تطلب ذلك فتجاهل الرسالة.»

## 3) روابط التوجيه (Auth → URL Configuration)
- **Site URL:** `https://empirexgame.com`
- **Redirect URLs:** `https://empirexgame.com/**` و`https://www.empirexgame.com/**` و`https://empire-x-*-empire-x3.vercel.app/**` (للمعاينة) و`http://localhost:*/**` للتطوير. عند بناء تطبيقي iOS/Android (Capacitor) أضف مخططهما لاحقًا (مثل `com.empirex.game://auth-callback`) — لم يُبنَيا بعد.

## 4) تسجيل الدخول بـ Google
1. Google Cloud Console → مشروع → **OAuth consent screen** (External، اسم التطبيق EMPIRE X، النطاق `empirexgame.com`) → **Credentials → Create OAuth client ID (Web)**.
2. **Authorized redirect URI:** `https://rjkytwrgtxrnpwkalfyv.supabase.co/auth/v1/callback` · **Authorized JavaScript origins:** `https://empirexgame.com`.
3. Supabase → **Authentication → Providers → Google:** فعّل والصق Client ID وClient Secret (هناك فقط).
4. الواجهة تحتوي زر Google جاهزًا (`signInWithOAuth`) لكنه لم يُجرَّب فعليًا. جرّبه بعد الإعداد وأرسل لي النتيجة.

## 5) ترتيب الاختبار الفعلي (بعد 1–4، وبعد مراجعتك لـ `docs/SQL_ROLLOUT.md`)
1. **نسخة احتياطية** ثم تطبيق 0005 → 0006 → 0007 على **Staging أولًا** (انظر SQL_ROLLOUT.md).
2. إنشاء حساب ببريد حقيقي → وصول رسالة التأكيد → فتح الرابط → الدخول.
3. «نسيت كلمة المرور» → وصول الرسالة → تعيين كلمة جديدة → الدخول.
4. حفظ التقدم ثم الدخول من جهاز/متصفح آخر واستعادته.
5. حسابان بدولتين مختلفتين في سيرفر واحد؛ تداول أسهم من كليهما معًا.
6. اختبار ضغط تدريجي (10 → 50 → 100 → 174 حسابًا) يحتاج حسابات اختبار؛ لا أنشئها أنا على القاعدة الحقيقية دون موافقتك. بدلها: ننفّذه على Staging بسكربت يستخدم حسابات اختبار مخصصة.
7. قياس زمن الاستجابة: `tools/live_check.mjs` يقيس أساسًا (health) ويُشغَّل من جهازك؛ قياس التداول الحقيقي يتم أثناء اختبار الضغط على Staging.

## 6) بنية مشتركة للموقع وتطبيقي iOS/Android
كلها تستخدم نفس مشروع Supabase والحسابات والسيرفرات؛ اللعبة تقرأ `SUPABASE_URL` والمفتاح العام من `config.js`/المتغيرات، ولا منطق مرتبط بنطاق الموقع. المطلوب لاحقًا فقط: مخطط روابط التوجيه للتطبيقات (البند 3) وإعداد Google OAuth لكل منصة. لا تغيير في قاعدة البيانات مطلوب لذلك.

## 7) اعتماد الدومين الرسمي في الكود (نُفِّذ ومُختبر محليًا — الأثر الفعلي يظهر بعد النشر)
- الرابط الرسمي: `https://empirexgame.com` (canonical وog:url وog:image مطلق، robots.txt وsitemap.xml).
- `www.empirexgame.com` يحوَّل دائمًا (308) إلى الدومين الرئيسي من `vercel.json`، وأُضيف HSTS.
- روابط تأكيد البريد واستعادة كلمة المرور وGoogle تُبنى من `siteBase()`: الدومين الرسمي في الإنتاج، `localhost` للتطوير، ومعاينات `empire-x*.vercel.app` تبقى على نفسها، وأي نطاق غريب يعود للرسمي (لا يمكن تسريب رابط تأكيد إلى نطاق آخر).
- لا نطاق قديم ثابت في الكود المنشور؛ الـmanifest نسبي فيعمل كما هو داخل تطبيقي iOS/Android لاحقًا.
- **خطوات يدوية مرتبطة (Supabase → Authentication → URL Configuration):** Site URL = `https://empirexgame.com`؛ Redirect URLs = `https://empirexgame.com/**` + `https://empire-x-*-empire-x3.vercel.app/**` + `http://localhost:*/**`. (لا حاجة لإضافة `www` لأنه يحوَّل قبل الدخول.) بدون هذه الخطوة سيفشل رابط التأكيد.
- **Google:** Authorized JavaScript origins = `https://empirexgame.com` فقط؛ redirect URI = رابط callback الخاص بـSupabase (انظر القسم 4).
- **Vercel:** اجعل `empirexgame.com` هو Primary Domain؛ ولا تحذف نطاق `*.vercel.app` (يستخدمه Vercel للمعاينات).

## 8) Redirect URLs المطلوبة فعليًا من الكود (مستخرجة من `siteBase()`)
الكود يطلب الرجوع إلى هذه العناوين فقط:
| العملية | العنوان المُرسَل | يطابق |
|---|---|---|
| تأكيد البريد بعد التسجيل (`emailRedirectTo`) | `https://empirexgame.com/` | `https://empirexgame.com/**` |
| استعادة كلمة المرور (`resetPasswordForEmail`) | `https://empirexgame.com/` (ثم `#…type=recovery`) | نفسه |
| Google OAuth (`signInWithOAuth`) | `https://empirexgame.com/` | نفسه |
| من رابط معاينة Vercel | العنوان نفسه (`https://empire-x-git-…-empire-x3.vercel.app/`) | `https://empire-x-*-empire-x3.vercel.app/**` |
| تطوير محلي | `http://localhost:<port>/` | `http://localhost:*/**` |
**القائمة النهائية في Supabase:** Site URL = `https://empirexgame.com` — Redirect URLs = `https://empirexgame.com/**` · `https://empire-x-*-empire-x3.vercel.app/**` · `http://localhost:*/**`. لا حاجة لـ `www` (يحوَّل قبل الدخول). إن لم يُطابق العنوان قائمة Supabase فسيعيد التوجيه إلى Site URL.

## 9) الجلسة والدخول (ما غُيّر بعد ملاحظتك)
- **السبب المحتمل للدخول التلقائي دون شاشة تسجيل:** مساران: (أ) جلسة Supabase محفوظة في المتصفح (سلوك متوقع: `persistSession`)، (ب) **ثغرة وجدتها:** إن لم تُحمَّل مكتبة Supabase أو كانت الإعدادات خاطئة كانت اللعبة تبدأ بالوضع المحلي بتقدم محفوظ في المتصفح دون مصادقة. أُصلحت: **فشل مغلق** (شاشة خطأ بزر إعادة محاولة، ولا وضع محلي على `empirexgame.com`).
- الاستئناف التلقائي لا يتم إلا بعد التحقق من الجلسة من الخادم (`getUser`)؛ جلسة منتهية/ملغاة → شاشة الدخول مع رسالة.
- كل البيانات الحساسة على الخادم محمية بـ `auth.uid()`؛ لا يمكن استدعاء دوال اللعبة دون جلسة (ويفحص `live_check.mjs`/`diag.html` ذلك).
- **تبديل الحساب / تسجيل الخروج** ظاهران في شاشة السيرفرات وفي قائمة 👤. الخروج يزامن أولًا ثم يحفظ نسخة احتياطية محلية `wk2_bak_<uid>` ويزيل `wk2`.
- **Local Storage:** `wk2` موسوم بمالكه (`wk2_owner`)؛ تقدم حساب آخر أو الوضع المحلي القديم **لا يُنقل ولا يُحذف**: يُنسخ احتياطيًا في `wk2_bak_<owner|local>` ولا يدخل الحساب الجديد. مفتاح السيرفر الأخير صار لكل حساب `wk_server_<uid>`.
- **diag.html:** البريد مقنّع ولا يظهر معرّف المستخدم، الأخطاء مقطوعة الطول، `noindex` + `X-Robots-Tag` + `no-store`، لا مفاتيح ولا أسرار، ولا تعرض إلا ما يراه اللاعب أصلًا بعد دخوله. الصفحة عامة (تعرض إعدادات Auth العامة وهي متاحة أصلًا عبر `/auth/v1/settings`).

## 10) خطة الاختبار التجريبي (Staging) قبل الإنتاج — تحلّ محل «Promote to Production»

> **مهم:** لم يعد «Promote to Production» لنسخة معاينة صالحًا: نسخة المعاينة مبنية على قاعدة Staging، والواجهة **تتوقف عمدًا** إن فُتحت على `empirexgame.com` وهي مربوطة بغير قاعدة الإنتاج. لا تُرقِّ أي نسخة الآن.

### 10.1 فصل البيئات (مُنفَّذ في الكود ومختبر محليًا)
| البيئة | النطاق | قاعدة Supabase | ماذا يحدث عند الخطأ |
|---|---|---|---|
| Production | `empirexgame.com` | `rjky…fyv` (الإنتاج) | أي مشروع آخر ← توقف بشاشة خطأ |
| Preview / Staging | `empire-x-*.vercel.app`، `staging.empirexgame.com` | `mcsn…lqs` (Staging) | قاعدة الإنتاج ← **يفشل البناء** في Vercel، وإن وصلت للمتصفح ← توقف |
| بلا متغيرات | معاينة | — | إعداد فارغ ← فشل مغلق (لا رجوع للإنتاج، لا وضع محلي) |
| تطوير محلي | `localhost` | — | الوضع المحلي فقط بلا إعدادات |

- `config.js` المرفوع في المستودع صار فارغًا؛ إعدادات الإنتاج المعتمدة في `deploy/config.production.js` ولا تُستخدم إلا في بناء `VERCEL_ENV=production`.
- أسماء المتغيرات المقبولة في Vercel: `NEXT_PUBLIC_SUPABASE_URL` أو `SUPABASE_URL`، و`NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` أو `NEXT_PUBLIC_SUPABASE_ANON_KEY` أو `SUPABASE_PUBLISHABLE_KEY` أو `SUPABASE_ANON_KEY` (Publishable فقط؛ المفتاح السري يُفشل البناء). اختياري: `APP_ENV=staging`.
- شريط أحمر «🧪 STAGING» أعلى اللعبة وعنوان الصفحة `[STAGING]` في أي نسخة غير رسمية؛ لا يظهر على الدومين الرسمي.
- روابط Google وإعادة التعيين وتأكيد البريد تعود لنفس نطاق المعاينة/Staging، لا للدومين الرسمي.
- `config.js` لا يمر عبر Service Worker ولا يُخزَّن (`no-store`)، فلا تُستخدم إعدادات اتصال قديمة.

### 10.2 التحقق بعد كل نشر معاينة
1. Vercel ← Deployments ← نشر الفرع ← Build Logs: يجب أن يظهر `config.js written (env) env=staging project=mcsn…`.
2. افتح `<رابط المعاينة>/diag.html`: «البيئة: … Staging» و«التطابق: نسخة غير رسمية ↔ Staging (صحيح)» ورقم build.
3. افتح اللعبة: الشريط الأحمر STAGING ظاهر.

### 10.3 قاعدة Staging
- طبّق `0008_security_hardening.sql` ثم `0009_trade_input_validation.sql` على **Staging فقط** (انظر `SQL_ROLLOUT.md` القسم 4ب).
- نفّذ اختبارات `STAGING_TESTS.md` (حسابان أو أكثر: تداول، حفظ، تعدد لاعبين، منع التكرار والتلاعب).

### 10.4 الانتقال للإنتاج — التفاصيل الكاملة في `PROD_RELEASE.md` (نسخة احتياطية، فحص، ترقية ذرّية، نشر، تراجع)
1. نسخة احتياطية لقاعدة الإنتاج ← تطبيق 0005→0009 بالترتيب مع استعلامات التحقق.
2. التأكد أن متغيرات **Production** في Vercel تشير لمشروع الإنتاج (أو غير مضبوطة فيُستخدم `config.production.js`).
3. الدمج في `main` (أو تغيير Production Branch) **بقرارك** ← بناء Production جديد ← `empirexgame.com/diag.html` يعرض «الدومين الرسمي ↔ قاعدة الإنتاج».
4. اختبارات `MOBILE_TESTS.md` على الدومين الرسمي. الإنفاذ الاقتصادي يبقى معطّلًا حتى قرار منفصل.

**مسح كاش الجوال إن بقيت شاشة فارغة:** زر «🧹 تحديث النسخة» في شاشة الخطأ أو `diag.html` (يمسح الذاكرة المؤقتة فقط، التقدم على الخادم)، أو تبويب خاص.
