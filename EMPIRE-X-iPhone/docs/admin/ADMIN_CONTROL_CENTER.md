# EMPIRE X — مركز التحكم الإداري (Admin Control Center)

الفرع: `admin/control-center` (من `a7d139d`). **غير مدموج في main، لم يُطبَّق على Production، لم يُنشر على الدومين الرسمي.**
الرابط المستقبلي: `https://admin.empirexgame.com` — يُبنى داخل نفس مشروع Vercel تحت `/admin/`.

## 1) بنية قاعدة البيانات (0010–0013)

| الملف | الجداول الجديدة | الغرض |
|---|---|---|
| `0010_admin_rbac.sql` | admin_roles, admin_permissions, admin_role_perms, admin_members, admin_member_overrides, admin_invites, admin_audit, admin_access_log, admin_rate | الأدوار والصلاحيات، الدعوات (تُخزَّن بصمة sha256 فقط)، سجل تدقيق غير قابل للتعديل أو الحذف (مشغّل يرفض UPDATE/DELETE/TRUNCATE)، سجل محاولات الدخول، حد المعدّل للعمليات الحساسة |
| `0011_admin_ops.sql` | player_activity, player_sessions, admin_notes, notifications, notification_reads, player_prefs + أعمدة: profiles.warnings/suspended_until، servers.opens_at/note | إجراءات اللاعبين، تتبّع النشاط اليومي والجلسات (مشغّل على server_players يبدأ من تاريخ التطبيق)، الإشعارات وموافقة التسويق، تحرير السيرفرات |
| `0012_live_content.sql` | live_events, live_event_applied, live_event_responses, missions, mission_claims, reward_campaigns, reward_claims, reward_codes, code_attempts, player_items | الأحداث الحية، المهام، الجوائز والأكواد — كلها تُطبَّق على الخادم عبر `_grant_bundle` مع قفل صف اللاعب ومعرّف عملية فريد في `econ_ledger` (لا تكرار مهما تعددت الأجهزة أو الضغطات) |
| `0013_admin_business.sql` | game_countries (174), game_flags, econ_snapshots, econ_setting_bounds, store_products, store_promos, refund_requests, tickets, ticket_messages | الدول، حالة اللعبة، الاقتصاد ضمن حدود آمنة، المتجر والمالية (تسجيل فقط، بلا بوابات)، الدعم الفني، واجهات القراءة (المؤشرات، التحليلات، الملفات) |

**مبادئ مشتركة:** كل دالة `SECURITY DEFINER` مع `search_path=public, pg_temp`؛ كل دالة إدارية تبدأ بـ `_admin_require('area.action')` التي تتحقق من العضوية النشطة + الصلاحية + **MFA (aal2)**؛ في نهاية كل ملف تُسحب صلاحية التنفيذ من PUBLIC وanon (الدالة الوحيدة المتاحة للزوار: `game_status()`)؛ الجداول الجديدة مقفلة بـ RLS بلا سياسات (لا وصول مباشر إطلاقًا، فقط عبر الدوال). لا تُعرض كلمات المرور أو رموز الجلسات: `admin_player` يقرأ من auth.users البريد وتاريخ الإنشاء وآخر دخول والمزوّد فقط، والبريد مُقنَّع لمن لا يملك `players.pii`.

**الإنفاذ الاقتصادي:** `admin_econ_set` ترفض `econ_enforce_shares` برسالة `REQUIRES_SEPARATE_APPROVAL`؛ القيمة الحالية (0) لا تتغير بأي إجراء من اللوحة.

## 2) جدول الأدوار والصلاحيات

قواعد منع التصعيد: لا يغيّر أحد دوره أو صلاحياته؛ لا يُعيَّن دور برتبة مساوية أو أعلى من رتبتك؛ لا تُمنح صلاحية لا تملكها؛ `team.manage` و`legacy.full` لا تُمنحان بالتخصيص أبدًا؛ الإيقاف فوري (أول طلب بعده يُرفض).

| الدور | الرتبة | العدد | الصلاحيات |
|---|---|---|---|
| المالك (`super_admin`) | 100 | 60 | كل الصلاحيات |
| المدير العام (`general_manager`) | 90 | 60 | كل الصلاحيات |
| مدير التشغيل (`operations_manager`) | 70 | 31 | analytics.view, audit.view, countries.view, dashboard.view, economy.view, events.view, game.maintenance, game.view, missions.view, notify.send, notify.view, players.ban, players.chat, players.message, players.note, players.pii, players.review, players.suspend, players.view, players.warn, rewards.view, servers.create, servers.edit, servers.maintenance, servers.notify, servers.view, support.assign, support.manage, support.reply, support.view, team.view |
| مدير المحتوى والأحداث (`content_manager`) | 60 | 20 | analytics.view, countries.edit, countries.view, dashboard.view, events.create, events.edit, events.publish, events.stop, events.view, game.view, missions.create, missions.edit, missions.publish, missions.stop, missions.view, notify.send, notify.view, rewards.create, rewards.view, servers.view |
| المدير المالي (`finance_manager`) | 59 | 14 | analytics.export, analytics.view, audit.view, dashboard.view, economy.view, finance.export, finance.refunds, finance.view, players.view, rewards.approve, rewards.view, store.edit, store.publish, store.view |
| مدير التسويق (`marketing_manager`) | 50 | 12 | analytics.export, analytics.view, dashboard.view, events.view, missions.view, notify.broadcast, notify.send, notify.view, rewards.codes, rewards.create, rewards.view, store.view |
| خدمة العملاء (`customer_support`) | 40 | 11 | dashboard.view, players.chat, players.message, players.note, players.pii, players.view, players.warn, servers.view, support.assign, support.reply, support.view |
| المشرف (`moderator`) | 30 | 10 | dashboard.view, players.chat, players.note, players.review, players.suspend, players.view, players.warn, servers.view, support.reply, support.view |
| المحلل (`analyst`) | 20 | 12 | analytics.export, analytics.view, countries.view, dashboard.view, economy.view, events.view, finance.view, missions.view, players.view, rewards.view, servers.view, store.view |
| مشاهدة فقط (`read_only`) | 10 | 13 | analytics.view, countries.view, dashboard.view, economy.view, events.view, game.view, missions.view, notify.view, players.view, rewards.view, servers.view, store.view, support.view |

الصلاحيات الحساسة (🔒 تتطلب سببًا، وبعضها كلمة تأكيد، وتخضع لحد المعدّل): audit.export, economy.settings, events.publish, finance.export, finance.refunds, finance.view, game.flags, game.maintenance, legacy.full, missions.publish, notify.broadcast, players.balance, players.ban, players.export, players.pii, players.reward, players.suspend, rewards.approve, rewards.codes, rewards.distribute, servers.create, servers.edit, servers.maintenance, store.publish, team.manage.

## 3) دليل إنشاء الأحداث والمهام والجوائز

**حدث حي** (الأحداث الحية ← ＋ حدث جديد): العنوان والوصف والفئة والأهمية، البداية والنهاية والتكرار، الجمهور (الكل/سيرفر/دولة/لاعب)، ثم **الخيارات**: لكل خيار معرّف ونص ونتيجة وحزمة موارد. الآثار المسموحة على الخادم فقط: موارد للاعب عند الاستجابة، أداء سهم (محصور 0.6–1.6 وبحد `event_stock_pct_max`)، خبر في موجز السيرفر. لا يُقبل أي كود JS/SQL. اضغط **معاينة** لترى البطاقة كما تظهر للاعب وعدد الجمهور، ثم احفظ (مسودة) ثم **نشر** مع سبب. الحالات: مسودة، مجدول، نشط، موقوف، منتهٍ، مؤرشف. التفعيل كسول (عند أول قراءة بعد موعده) — لا يحتاج cron.

**مهمة** (المهام): الفئة (يومية، أسبوعية، شهرية، موسمية، ترحيبية، اقتصادية، عسكرية، صناعية، دبلوماسية، رياضية، سيرفر، دولة، لاعب)، التكرار (بلا/يومي/أسبوعي/شهري)، والسلسلة عبر شرط «إكمال مهمة سابقة»، شروط تُحسب من حالة الخادم (مستوى مبنى، بنية تحتية، جيش، موارد، مستوى اللاعب، أقاليم، شركات، شراء أسهم، معاهدات، أحداث، مهام سابقة)، والجائزة. الإكمال يُتحقق منه على الخادم عند المطالبة؛ لا عقوبة على الغياب. **غير منجز:** مهام جماعية تجميعية.

**حملة جوائز** (الجوائز والأكواد): الاسم والسبب، الحزمة لكل لاعب (ضمن `reward_max_each`/`reward_max_diamonds`)، ميزانية قصوى اختيارية، حد المستفيدين، الجمهور، تاريخ الانتهاء. **معاينة المستفيدين** ← حفظ (مسودة) ← **اعتماد** (`rewards.approve`؛ يمكن فرض شخصين مختلفين بـ `reward_two_person=1`) ← **إطلاق** بكلمة `LAUNCH`. الأكواد تُخزَّن كبصمة، ومحاولات الاسترداد محدودة (`code_redeem_hour`). اللاعب يستلم من زر 🎯 في اللعبة؛ الاستلام مرة واحدة مهما تكرر الطلب.

## 4) تفعيل حساب المالك الأول (آمن، بموافقتك)

لا يوجد تسجيل عام ولا رابط مخفي. الطريقة الوحيدة: SQL Editor في Supabase (يتطلب دخولك لحساب Supabase نفسه).
1. سجّل في اللعبة بالبريد الذي سيكون مالكًا (أو استخدم حسابك الحالي).
2. في SQL Editor: `select public.admin_bootstrap_owner('your@email.com');` — ترفض إذا وُجد مالك مسبقًا، وتُسجَّل في التدقيق. الدالة مسحوبة من authenticated فلا يمكن استدعاؤها من المتصفح.
3. فعّل MFA (TOTP) في Supabase ← Authentication ← Multi-Factor (مجاني).
4. افتح `/admin/`، سجّل الدخول، امسح رمز QR بتطبيق مصادقة، أدخل الرمز.
5. بعد التأكد أن كل المسؤولين القدامى صاروا أعضاء في الفريق: `update public.game_settings set value='0' where key='legacy_admin_flag';` لإلغاء التوافق مع علامة is_admin القديمة.

## 5) خطة النشر الرسمية (لا تُنفَّذ قبل موافقتك)

1. **Staging أولًا:** طبّق 0010→0013 بالترتيب على `mcsnjftcjagrlfnwxlqs` (SQL Editor). تحقق: `select count(*) from admin_permissions` = 60، و`select count(*) from game_countries` = 174.
2. Vercel: متغيرات Preview للفرع `admin/control-center` تشير إلى Staging (نفس متغيرات الفرع التجريبي السابق). افتح رابط Preview ← `/admin/`.
3. على Staging: bootstrap للمالك ← MFA ← نفّذ قائمة الاختبار اليدوي (القسم 9).
4. بعد الموافقة: نسخة احتياطية مشفرة جديدة للإنتاج (سير العمل الحالي) ← تطبيق 0010→0013 على Production ← دمج PR في main ← إضافة النطاق `admin.empirexgame.com` في Vercel (Settings ← Domains) + سجل CNAME `admin` → `cname.vercel-dns.com` لدى مزوّد الدومين.
5. `econ_enforce_shares` يبقى 0. المرحلة الرابعة (تجربة اللاعبين) لا تبدأ.

## 6) خطة التراجع

- **الواجهة:** إعادة نشر الإصدار السابق في Vercel (Promote) أو حذف نطاق admin. اللعبة لا تعتمد على اللوحة؛ زر 🎯 يختفي تلقائيًا إذا لم تكن الدوال متاحة.
- **قاعدة البيانات:** `supabase/rollback/rollback_0010_0013.sql` — **لا يحذف أي جدول أو صف أو عمود**: يعيد `admin_guard` القديم (is_admin)، يزيل مشغّل التتبع، يسحب تنفيذ كل الدوال الجديدة، ويحوّل السيرفرات `scheduled` إلى `closed`. مُختبَر على PostgreSQL 16: البيانات محفوظة، المسؤول القديم يعمل، والدوال الجديدة مرفوضة، وإعادة تطبيق 0010–0013 بعده تعيد كل شيء (`tests/rollback.pg16.sh`).
- **الطوارئ القصوى:** الاستعادة من النسخة الاحتياطية المشفرة المأخوذة قبل التطبيق.

## 7) التكاليف المحتملة

لا تكاليف متوقعة: MFA (TOTP) مجاني في خطة Supabase المجانية؛ النطاق الفرعي ضمن نفس مشروع Vercel مجاني؛ لا خدمات خارجية جديدة، لا cron، لا بوابات دفع. الحجم الإضافي في القاعدة صغير (سجل النشاط ينمو صفًا لكل لاعب/سيرفر/يوم). إذا تجاوزت القاعدة 500MB لاحقًا في الخطة المجانية فهذا قرار منفصل.

## 8) تقرير الاختبار الفعلي (محلي — ليس تحققًا على Staging أو Production)

البيئة: Postgres حقيقي (pglite، و PostgreSQL 16 لاختبارات التزامن والتراجع) + Chrome حقيقي (Playwright) + خادم مصادقة تجريبي يحاكي Supabase Auth بما فيه MFA. **28 مجموعة، 1201 فحصًا ناجحًا، 0 فشل** (تاريخ 2026-11-29).

| المجموعة | النتيجة | ما تغطيه |
|---|---|---|
| admin.test | 179/179 | الصلاحيات، MFA، منع التصعيد، التدقيق غير القابل للتعديل، كل العمليات، المحتوى، الجوائز، الإشعارات، الدعم، الاقتصاد، المؤشرات، ومسح 79 دالة إدارية كلاعب عادي (كلها مرفوضة) |
| admin-ui.test | 48/48 | في Chrome: لاعب عادي ممنوع ومسجّل؛ MFA (QR، رمز خاطئ مرفوض)؛ المؤشر = القاعدة؛ ملف لاعب + تحذير + تدقيق؛ إنشاء حدث ومعاينته ونشره ← ظهوره في اللعبة ← الاستجابة على الخادم (+300 مرة واحدة)؛ حملة جوائز مسودة ← اعتماد ← إطلاق ← استلام مرة واحدة رغم الضغط المزدوج؛ دعوة ← قبول ← MFA ← أقسام محدودة ← إيقاف فوري يغلق الجلسة المفتوحة؛ العربية/الإنجليزية، RTL/LTR، الوضع النهاري، تصدير CSV؛ Pixel 7 وiPhone 14 بلا تمرير أفقي والقائمة تعمل؛ بلا أخطاء JS/CSP |
| security | 102/102 | search_path، RLS، لا دوال للزوار سوى game_status، لا أسرار في الواجهة |
| rollback.pg16.sh | 10/10 | التراجع بلا فقدان بيانات، المسؤول القديم يعمل، الدوال الجديدة مرفوضة، إعادة التطبيق تعمل |
| تزامن PG16 (يدوي) | ✓ | 20 استلامًا متزامنًا لنفس الجائزة ← نجاح واحد؛ 10 لاعبين على حملة حدها 3 ← 3 بالضبط؛ 20 مطالبة مهمة متزامنة ← نجاح واحد؛ 0 deadlocks |
| باقي المجموعات (25) | 862/862 | اللعبة، المصادقة، الخروج، الأجهزة، الاقتصاد، التداول، الاجتماعي، الضغط، Service Worker، فصل البيئات — بلا تراجع |

**أخطاء حقيقية اكتشفها الاختبار وأُصلحت:** شريط اللوحة العلوي على الجوال كان يغطي زر القائمة (Android/iPhone)؛ شعار EMPIRE X كان يُقص؛ دوال المعاينة كانت تبتلع خطأ الصلاحية؛ `admin_ticket_update` كانت تكشف وجود التذكرة قبل فحص الصلاحية؛ دوال 0011–0013 كانت قابلة للتنفيذ من anon قبل إضافة السحب.

## 9) قائمة الاختبار اليدوي على Staging (بعد تطبيق 0010–0013)

1. لاعب عادي يفتح `/admin/` ← «ليس من فريق الإدارة». 2. Bootstrap المالك ← MFA بتطبيق حقيقي (Google Authenticator). 3. أرقام لوحة المؤشرات تطابق `select count(*) from profiles`. 4. إنشاء حدث ← يظهر في اللعبة من زر 🎯 ← الاستجابة تضيف الموارد مرة واحدة. 5. حملة جوائز ← الاستلام من جهازين بنفس الحساب ← مرة واحدة. 6. دعوة عضو بدور خدمة العملاء ← لا يرى الاقتصاد/المتجر/الفريق ← إيقافه أثناء جلسته. 7. وضع الصيانة من «حالة اللعبة» ← اللاعب يرى شاشة الصيانة، والفريق يدخل. 8. تجربة الجوال (Android وiPhone) والكمبيوتر.

## 10) تقرير الأمان والثغرات المتبقية

**مطبّق:** MFA إلزامي (aal2) لكل دالة إدارية؛ فحص الصلاحية على الخادم في كل دالة (الواجهة تخفي فقط)؛ RLS على كل الجداول الجديدة بلا وصول مباشر؛ سحب التنفيذ من PUBLIC/anon؛ search_path محصّن؛ سجل تدقيق غير قابل للتعديل (قبل/بعد + سبب + IP)؛ حد معدّل للعمليات الحساسة ومحاولات الأكواد؛ تأكيد بسبب وكلمة للعمليات الخطرة؛ بصمات فقط للدعوات والأكواد؛ لا كلمات مرور ولا رموز ولا مفاتيح في أي واجهة؛ CSP صارم (`script-src 'self'`)، `X-Frame-Options: DENY`، `no-store`؛ عرض النصوص عبر textContent فقط (منع XSS)؛ لا SQL نصي من الواجهة (منع الحقن)؛ CSRF غير منطبق (رمز Bearer وليس كوكيز)؛ مهلة خمول 30 دقيقة؛ تخزين جلسة الإدارة منفصل عن اللعبة؛ حارس بيئة يرفض قاعدة الإنتاج على نطاق غير رسمي؛ CSV محمي من حقن الصيغ.

**متبقٍّ / قيود معروفة (بصراحة):**
- الصيانة وإغلاق التسجيل مُطبَّقان في واجهة اللعبة فقط؛ الحفظ على الخادم يستمر أثناء الصيانة (لا فقدان تقدم). منع الانضمام لسيرفر جديد عند إغلاق التسجيل مطبّق.
- محاولات الاستدعاء المباشر المرفوضة لدوال الإدارة لا تُسجَّل في القاعدة (الرفض يلغي المعاملة)؛ محاولات الدخول عبر `admin_session` تُسجَّل.
- رفع الإيقاف المؤقت كسول (عند دخول اللاعب أو عرض المسؤول) — لا cron.
- لا تنبيه تلقائي لتسجيل دخول مشبوه خارج سجل المحاولات؛ Supabase لا يمرر موقع الجهاز.
- 74 ملاحظة SECURITY DEFINER في Advisor متوقعة بالتصميم (كل الوصول عبر دوال مُحكمة).
- `players.pii` (البريد الكامل) ممنوحة لخدمة العملاء افتراضيًا — يمكن سحبها من مصفوفة الأدوار إن رغبت.

## 11) المكتمل وغير المكتمل

**مكتمل ومختبر:** الدخول + MFA + الدعوات + 10 أدوار و60 صلاحية + منع التصعيد + الإيقاف الفوري؛ لوحة المؤشرات بفترات ومقارنة؛ إدارة اللاعبين (بحث، فلاتر، ملف بتبويبات، رسالة، تحذير، إيقاف، حظر، تقييد محادثة، مراجعة، ملاحظات داخلية، تعديل موارد على الخادم بسبب وقبل/بعد)؛ السيرفرات (إنشاء، تعديل، سعة ≤174، فتح/إغلاق/صيانة/جدولة، إشعار — بلا حذف)؛ الدول (بيانات أساسية منفصلة)؛ الأحداث الحية؛ المهام؛ الجوائز والأكواد؛ الإشعارات (جدولة، معاينة، إلغاء، موافقة تسويق، حد أسبوعي)؛ الدعم الفني (أرقام مرجعية، أولوية، إسناد، ردود، ملاحظات داخلية، زمن الاستجابة)؛ التحليلات (DAU/WAU/MAU، الاحتفاظ، ARPU؛ «غير متاح» بدل الأصفار الوهمية) + تصدير CSV/Excel/PDF(طباعة)؛ الاقتصاد (مراقبة + إعدادات ضمن حدود، الإنفاذ مقفل)؛ المتجر والمالية (منتجات وعروض وقرارات استرداد — تسجيل فقط)؛ حالة اللعبة (صيانة، تسجيل، أعلام، رسالة تحديث، شريط عام، أخطاء)؛ سجل التدقيق؛ مركز المحتوى 🎯 داخل اللعبة.

**غير مكتمل:** مهام جماعية تجميعية؛ مضاعِفات الإنتاج كأثر حدث (لا يمكن فرضها على الخادم حاليًا)؛ اللعبة لا تقرأ بيانات الدول من القاعدة بعد؛ منتجات المتجر لا تظهر في اللعبة ولا بوابة دفع (بانتظار موافقتك)؛ وقت آخر نسخة احتياطية لا يُسجَّل تلقائيًا في القاعدة؛ مصدر الاكتساب غير متاح؛ مدة الجلسة تقديرية؛ النشاط اليومي يبدأ من تاريخ تطبيق 0011 (لا بيانات تاريخية قبله).

## 12) قائمة إجراءات ChatGPT (Supabase / Vercel / GitHub)

**Supabase — Staging فقط (`mcsnjftcjagrlfnwxlqs`):**
1. SQL Editor: تشغيل `0010_admin_rbac.sql` ثم `0011` ثم `0012` ثم `0013` بالترتيب (من الفرع `admin/control-center`).
2. تحقق: `select count(*) from public.admin_permissions;` = 60 · `select count(*) from public.game_countries;` = 174 · `select public.game_status();` يرجع JSON.
3. Authentication ← Multi-Factor: تفعيل TOTP (مجاني).
4. `select public.admin_bootstrap_owner('<بريد المالك>');` — بموافقة المالك.
5. **لا شيء على Production.**

**Vercel:**
1. التأكد أن Preview للفرع `admin/control-center` يأخذ متغيرات Staging (نفس إعداد الفرع التجريبي)، ثم فتح `<preview-url>/admin/`.
2. **لا** إضافة نطاق `admin.empirexgame.com` قبل الموافقة على النشر الرسمي.

**GitHub:**
1. مراجعة PR من `admin/control-center` إلى main — **بدون دمج**.
