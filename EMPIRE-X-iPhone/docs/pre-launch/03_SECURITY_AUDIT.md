# 03 — التدقيق الأمني (20 نقطة) — 2026-12-07

البيئات: Production = فحوص قراءة غير تدخلية فقط (HTTP HEAD/GET للصفحات العامة + استعلامات قراءة للبيانات الوصفية). Staging = اختبارات نشطة داخل معاملات تُلغى. Local = مخطط كامل (pglite) + Chromium.
لم يُعرض أي سر في هذا التقرير.

| # | النقطة | قبل | الدليل | الخطورة | الإجراء | بعد |
|---|---|---|---|---|---|---|
| SEC-01 | كشف الأسرار | PASS | `git grep` + كامل `git log -p` بحثًا عن sb_secret/sk_/re_/مفاتيح خاصة/JWT service_role: 0؛ `config.js` المنشور يحتوي مفتاح publishable فقط؛ الحزمة تحتوي فقط حارسًا يرفض `sb_secret_`؛ لا source maps منشورة | — | — | **PASS** |
| SEC-02 | الملفات الحساسة | PASS | `.env`, `.env.local`, `.env.production`, `.git/config`, `.git/HEAD`, `backup.sql`, `dump.sql`, `package.json`, `vercel.json`, `write-config.py`, `*.map` ⇒ 404 نصي (المحتوى فُحص، ليس SPA fallback) | — | — | **PASS** |
| SEC-03 | تدوير الأسرار | PASS | لا سر مسرب في التاريخ ⇒ لا تدوير مطلوب | — | لا شيء | **PASS** |
| SEC-04 | MFA للإدارة | PASS | AAL2 مفروض على الخادم في دوال الإدارة (`admin.test` 214/214)؛ مفعّل لحساب المالك (تقرير الإغلاق) | — | — | **PASS** |
| SEC-05 | Rate limiting | PARTIAL | حدود داخل الدوال: `admin_rate`, `code_attempts`، حدود Supabase Auth الافتراضية؛ الرسائل مقيدة بالخادم | P2 | اختبار بوابة Auth نفسها يتطلب حمل شبكة على Staging — لم يُنفذ | **PARTIAL** |
| SEC-06 | أقل صلاحية/RBAC | FAIL (Staging) | Production: 0 صلاحيات كتابة مباشرة. Staging: 84 صلاحية INSERT/UPDATE/DELETE لـanon/authenticated على 14 جدولًا | P2 | سحبها على Staging (`sql/0023_revoke_direct_table_writes.sql`) ⇒ 0 | **FIXED** (Staging)؛ Production كان سليمًا |
| SEC-07 | IDOR/BOLA | PASS | محليًا 54/54 (`audit-security`)؛ Staging (معاملة ملغاة): إدراج رسالة مباشر ⇒ 42501، تعديل server_players ⇒ 42501، قراءة admin_members ⇒ 42501، purchases ⇒ 0 صفوف، `is_admin=true` ⇒ 42501 | — | — | **PASS** |
| SEC-08 | HTTPS/HSTS | PARTIAL | HSTS `max-age=31536000` بلا includeSubDomains على اللعبة؛ admin 63072000 | P2 | `max-age=31536000; includeSubDomains` (بلا preload) | **FIXED في الفرع** (غير منشور). تحويل HTTP⇒HTTPS: BLOCKED (المنفذ 80 محجوب في بيئتي؛ Vercel يفرضه افتراضيًا) |
| SEC-09 | CSP | FAIL | لا CSP على اللعبة؛ اللوحة: meta CSP فقط | P1 | CSP مفروضة للعبة (connect-src لنطاقي Supabase بالاسم لا Wildcard، object-src none، frame-ancestors none، form-action self). `unsafe-inline` للسكربت **مطلوب** لأن اللعبة تحقن كودها من `<script type=text/plain>`؛ لا `unsafe-eval`. Header CSP للوحة أيضًا | **FIXED في الفرع** — اختُبر في Chromium: 0 انتهاكات، والفرض مؤكد بمسبار |
| SEC-10 | Clickjacking | PARTIAL | اللعبة SAMEORIGIN، اللوحة DENY | P3 | DENY + `frame-ancestors 'none'` (لا iframes داخلية — فُحص) | **FIXED في الفرع** |
| SEC-11 | هيدرز الأمان | PARTIAL | nosniff/Referrer موجودة؛ لا Permissions-Policy على اللعبة | P3 | Permissions-Policy (camera, mic, geo, payment, usb)، COOP `same-origin-allow-popups` (متوافق مع OAuth). `Access-Control-Allow-Origin: *` على الملفات الثابتة (افتراضي Vercel، لا كوكيز) — مقبول | **FIXED في الفرع** |
| SEC-12 | الجلسات | PASS (موثق) | مصادقة Bearer من supabase-js، تخزين localStorage (تصميم Supabase)، لا كوكيز مصادقة ⇒ CSRF غير منطبق؛ CSP الجديدة تقلل خطر سرقة الرمز عبر XSS | P3 | لا تغيير (تغيير آلية الجلسات خارج النطاق) | **PASS** |
| SEC-13 | الاعتماديات | PASS | `npm audit` 0 ثغرات؛ `supabase-js` 2.119.2 (أحدث 2.120.0 — طفيف) | P3 | تحديث اختياري | **PASS** |
| SEC-14 | اعتماديات غير مستخدمة | PASS | الواجهة بلا npm؛ اعتماديات الاختبار الثلاث مستخدمة | — | — | **PASS** |
| SEC-15 | سلسلة التوريد | PASS | مكتبة واحدة للإنتاج مستضافة ذاتيًا (لا CDN)؛ lockfile موجود؛ لا install scripts | — | — | **PASS** |
| SEC-16 | المدخلات/الحقن | PASS | دوال بمعاملات؛ `esc()` للنصوص؛ اختبارات حقن محلية | — | — | **PASS** |
| SEC-17 | رفع الملفات | N/A | 0 Storage buckets على البيئتين؛ لا وظيفة رفع | — | — | **NOT APPLICABLE** |
| SEC-18 | كشف المعلومات | PASS | `Server: Vercel` فقط، لا X-Powered-By؛ صفحة 404 نصية؛ الأخطاء تُنقّى قبل `error_log` | — | — | **PASS** |
| SEC-19 | النسخ الاحتياطي | PARTIAL | خط نسخ مشفر AES-256 + استعادة مختبرة في GitHub Actions (`prod-backup`)؛ آخر نسخة متحققة `empirex-prod-backup-20261130-1740`؛ الخطة المجانية بلا PITR | P2 | تشغيل نسخة جديدة قبل أي نشر حساس (يتطلب تشغيل سير العمل) | **PARTIAL** |
| SEC-20 | بريد الدومين | BLOCKED | DNS محجوب في بيئتي؛ موصل Resend يحتاج إعادة ربط بصلاحيات | — | تحقق يدوي من SPF/DKIM/DMARC؛ اقتراح `v=DMARC1; p=none; rua=…` ثم quarantine ثم reject بعد موافقتك | **BLOCKED** |

## المرحلة 4
| البند | الحالة |
|---|---|
| 4.1 Directory listing | PASS (Vercel لا يعرض الفهارس؛ مسارات المجلدات ⇒ 404) |
| 4.2 security.txt | **BLOCKED**: يتطلب جهة اتصال حقيقية (بريد/رابط). لم أخترع بريدًا. القالب جاهز أدناه |
| 4.3 WAF/DDoS | حماية DDoS الافتراضية في Vercel مفعّلة تلقائيًا؛ Vercel Firewall (قواعد مخصصة/Rate limit) يتطلب لوحة Vercel — لم يُعدل |
| 4.4 المراقبة | موجود: `error_log`، `admin_access_log`، `admin_audit` غير قابل للتعديل، إشارات `admin_live_signals`. تنبيهات توقف خارجية: غير موجودة (اقتراح: UptimeRobot مجاني — يحتاج موافقة) |
| 4.5 CORS | Supabase يدير CORS لـREST؛ لا كوكيز ⇒ لا خطر Wildcard+Credentials |

قالب security.txt (يُنشر في `deploy/public/.well-known/security.txt` بعد تحديد جهة الاتصال):
```
Contact: mailto:<بريد أمني حقيقي>
Expires: 2027-12-07T00:00:00.000Z
Preferred-Languages: ar, en
Canonical: https://empirexgame.com/.well-known/security.txt
```
