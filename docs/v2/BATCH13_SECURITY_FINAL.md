# الدفعة 13 — التدقيق الأمني النهائي (محلي + قراءة كتالوج Staging فقط)
النطاق: v2b8 + 0127..0141 على PG16 محلي بأدوار حقيقية (anon/authenticated/service_role)، وقراءة كتالوج Staging (SELECT فقط). لم يُطبَّق شيء ولا دفع ولا Production. الاختبار: `tests/v2-sec-final.pg16.sh` (49/49)، `tests/v2-envguard.test.mjs` (28/28)، `tests/envbind.test.mjs` (36/36).

## 1) الجرد
| البند | النتيجة |
|---|---|
| دوال SECURITY DEFINER (محلي بعد 0141) | 406؛ كلها بـ`search_path` ثابت؛ المالك postgres؛ لا تنفيذ PUBLIC/anon لأي منها |
| Staging (قراءة) | 62 ترحيلًا؛ دوال DEFINER بلا search_path = 0؛ تنفيذ anon: `game_status` فقط؛ 300 دالة تنفذها authenticated |
| النوى والمساعدات (`*_core`, `v2_guard*`, `v2_fx_put`, `_admin_*`) | غير قابلة للاستدعاء من authenticated/anon (مُختبر بأدوار حقيقية) |
| RLS | مفعّل على كل جداول public في Staging؛ محليًا كل الجداول عدا أدوات `sim_*` (محاكاة محلية فقط، غير موجودة على Staging). 46 جدولًا RLS بلا سياسة = رفض كامل (مقصود: v2_econ_state, v2_guard_flow…) |
| كتابة مباشرة للاعبين | لا INSERT/UPDATE/DELETE/TRUNCATE لـauthenticated على أي جدول؛ استثناء أعمدة `profiles(display_name, avatar, show_last_seen)` فقط |
| الصلاحيات الافتراضية | Staging: `anon=SELECT` على الجداول و`rwU` على التسلسلات و`X` على الدوال (افتراضيات Supabase) — انظر F1 |
| قراءة بيانات الآخرين | مُختبر: empires/موارد/ملفات/مشتريات/صداقات/عروض/DM/دفتر = 0 صفوف لغير المالك. المكشوف عمدًا: سوق الخادم (`v2_trade_offers`)، التحالفات في نفس الخادم، جداول التعريفات، `v2_rep/v2_sanctions/v2_org_*/v2_season_*` (للمصادقين، بيانات عامة) |

## 2) النتائج
| # | الوجه | الخطورة | الدليل | الحالة / الإصلاح |
|---|---|---|---|---|
| F1 | anon يملك SELECT على ~30 جدولًا (`v2_purchases, v2_troops, v2_battles, treaties, blocks, reports…`) بالصلاحيات الافتراضية؛ RLS وحدها تحجبها (سياسات `public` تعتمد `auth.uid()`؛ `gifts` للعموم و`world_events` العامة تظهر لـanon) | متوسطة (دفاع ناقص، ليس تسريبًا فعليًا) | استعلام كتالوج Staging؛ الاختبار "قبل" | **0142 (مسودة)**: REVOKE ALL من anon على الجداول/التسلسلات/الدوال + تغيير الافتراضيات لمستخدم postgres. سياسة servers كانت تفشل أصلًا لـanon (is_admin ممنوعة) فلا تراجع وظيفي |
| F2 | `v2_purchase_confirm` يستدعيها اللاعب بإيصاله الذاتي من `v2_purchase_start` ⇒ منتج مجاني | عالية عند تفعيل الدفع الحقيقي؛ مقبولة في Sandbox الحالي | الاختبار: لا فحص لـ`real_payments` في التأكيد | **0142**: التأكيد يتطلب `sandbox_payments=1 و real_payments=0`. شرط إطلاق: قبل الدفع الحقيقي يجب تأكيد عبر Webhook بـservice_role فقط |
| F3 | `log_error(p_ctx jsonb)` بلا سقف حجم (20 استدعاء/دقيقة × حجم غير محدود) ⇒ تضخيم تخزين | منخفضة-متوسطة | الاختبار "قبل": سياق 90KB يُخزَّن | **0142**: اقتطاع >4KB |
| F4 | `admin_set_setting` لمفاتيح غير مُدرجة (مثل `v2.real_payments`, `v2.guard_*`, `v2.econ_*`) نطاقها [0,1e12] وسجلها في `audit_log` بلا سبب | منخفضة (يتطلب مشرفًا) | قراءة الدالة | سجَّل؛ يُنصح بقائمة بيضاء ونطاق 0/1 للأعلام + `_admin_reason` — خارج 0142 لأن تعديل واجهة الإدارة |
| F5 | عميل v2 يمسح الجلسة عند أي فشل تجديد حتى 5xx من Auth | منخفضة (خروج قسري عند عطل) | api.js | **أُصلح** في api.js: لا مسح عند 5xx |
| F6 | `chan_ok(u,…)`, `v2_build_queue_for(p)` قابلتان للاستدعاء مع معرّف عشوائي | معلوماتية | `chan_ok` ترفض u≠auth.uid()؛ الثانية SECURITY INVOKER تحت RLS | لا إجراء |
| F7 | `sim_*` دوال/جداول في قاعدة الاختبار المحلية تُنفَّذ بـanon | لا شيء على Staging | غير موجودة على Staging | لا إجراء (تأكد ألا تُنشأ في ترحيل) |
| F8 | مدخلات عدائية (سالب/ضخم/NaN/Infinity/تجاوز bigint) على 28 استدعاء مالي/عسكري/تجاري، مع سوق مفعّل | — | `hostile()`: لا مكسب >500 للمستدعي ولا خسارة للضحية | سليم |
| F9 | idempotency: تكرار متتابع + 8 متزامنة لنفس المفتاح (`v2_exchange`) = أثر واحد؛ `v2_checkin` متزامن ≤ مكافأة واحدة | — | الاختبار | سليم |
| F10 | الإدارة: كل 91 دالة `admin_*/v2_admin_*` ترفض غير المشرف؛ دعوات مجزّأة SHA-256 ومربوطة بالبريد؛ لا ترقية ذاتية ولا منح رتبة ≥ رتبتك (`ESCALATION`)؛ `admin_audit` غير قابل للتعديل/الحذف/التفريغ (حتى service_role)؛ MFA/aal2 مفروض | — | الاختبار + قراءة `_admin_require/admin_set_member/admin_set_override/admin_invite` | سليم |
| F11 | حد المعدل في قاعدة البيانات: موجود لـ`send_message`, `send_friend_request` (30 معلّقًا)، البلاغات، التذاكر، `log_error`، `_admin_rate`؛ **لا حد عام** على RPC الاقتصاد (يعتمد على idempotency وسقوف اقتصادية). مُختبر: حد الصداقة | متوسطة | اختبار + grep | يحتاج HTTP على Staging: حد Auth (تسجيل/دخول/استعادة/OTP)، Realtime، سيل RPC من PostgREST. لا يمكن محليًا؛ اختبار حي مطلوب بعد موافقة |
| F12 | الأسرار: لا `sb_secret_`/service_role JWT/مفاتيح Resend/مفاتيح خاصة في الشجرة أو تاريخ الفرع؛ المطابقة الوحيدة مفتاح اختبار وهمي في `signup-notify.test.mjs`؛ `.env.example` بلا قيم | — | grep على الشجرة والتاريخ (-S/-G) | نظيف (trufflehog/gitleaks غير مثبّتين؛ فحص أنماط) |
| F13 | عزل المعاينة وقت التشغيل | عالية (وقائية) | `config.js` وحده كان خط الدفاع | **أُنجز**: `api.js` يرفض الإقلاع خارج الدومين الإنتاجي ما لم يكن المضيف `mcsnjftcjagrlfnwxlqs.supabase.co` بالتطابق التام (https، بلا لواحق)، ويرفض دائمًا أي رابط يحوي مرجع الإنتاج؛ شيم localhost مسموح؛ رسالة قاتلة عربي/إنجليزي ولا fetch. و`write-config.py` يشترط تطابقًا تامًا لـStaging في Preview/Development ويرفض مرجع الإنتاج خارج Production |
| F14 | TEMP | — | `BATCH13_REVOKE_TEMP.md` | **لا يُطبَّق**؛ يبقى موثقًا |

## 3) النسخ الاحتياطي والاستعادة (وثائق فقط)
- `prod-backup.yml` (workflow) + `bak_b13` على Staging (171 جدولًا، تطابق count+MD5، `restore_test_b13.sql`): حماية من خطأ ترحيل لا من فقدان المشروع (PITR غير متاح).
- التراجع: `rollback_0138/0139/0140/0141` موجودة؛ **مضاف** `rollback_0142.sql` (يعيد دالتين؛ سحب anon لا يُعكس تلقائيًا عمدًا).
- 0140: `BATCH13_0140_RESTORE_NOTES.md` + `econ_restore_reconcile.sql` (بقاء `v2_econ_state` بعد التراجع لمنع تكرار المكافآت).
- 0139/0141: الاستعادة بإعادة تشغيل rollback ثم الترحيل السابق؛ لا بيانات لاعبين تتأثر (دوال/صلاحيات/أعلام).

## 4) المخاطر المتبقية
1. اختبارات حية على Staging (HTTP): حدود Auth، Realtime، تعدد الاتصالات، Google login — لم تُنفَّذ.
2. الدفع الحقيقي: ممنوع تفعيله قبل Webhook خادمي (F2).
3. F4 (قائمة بيضاء لـadmin_set_setting).
4. `tests/v2-ui/run.py` لم يعمل في هذه الجلسة (مهلة انتظار `#cv`) حتى مع إلغاء تعديلي في api.js ⇒ ليس من التغيير؛ لم يُتحقق منه.
5. صلاحيات الافتراضيات لمستخدم supabase_admin لا يمكن تعديلها من postgres؛ تُعالَج بسحب صريح عند كل ترحيل.

## تحديث الإغلاق (0142 المحدَّث) — F1–F4 + تحديد المعدل
- F1: سحب anon (جداول/تسلسلات/دوال) + سحب service_role من كل `*_core` (كانت v2_attack_core وv2_settle_core و_trade_stock_core تحتفظ به).
- F2: التأكيد الذاتي يتطلب `sandbox_payments=1` و`real_payments=0` **و** `v2.sandbox_confirm_ok=1` (افتراضي 0، خارج كل قوائم اللوحات؛ يُضبط يدويًا على Staging فقط بموافقة). قائمة بيضاء لمفاتيح المنح (دالة + محفز على v2_shop_defs)، إيصال 64 hex من gen_random_uuid. **ثغرة جديدة F6 أُصلحت:** إيصال NULL كان يتجاوز مقارنة الإيصال (NULL<>x).
- F3: log_error: سياق ≤4KB، رسالة ≤500، 20/د و200/س و1000/يوم لكل مستخدم + فهرس.
- F4: admin_set_setting(3 وسائط): قائمة مفاتيح معتمدة (v2_setting_bounds) بحدود مستقلة، سبب ≥3 أحرف، تدقيق في admin_audit وaudit_log، رفض غير الرقمي/NaN؛ النسخة القديمة (وسيطان) تفشل REASON_REQUIRED. خارج القائمة: econ_enforce_shares, admin_require_mfa, legacy_admin_flag, last_backup_at, v2.sandbox_*, v2.real_payments. واجهتا اللوحة (القديمة والجديدة) تتحققان من الحدود والسبب.
- تحديد المعدل: جدول v2_rl_hits (نافذة منزلقة 60ث، قفل استشاري)، أغلفة لـ7 RPC (attack, trade_post, trade_buy, aid_send, purchase_start, gems_speedup, treaty) + purchase_confirm، `v2.rl_on=0` افتراضيًا، حدود قابلة للضبط 1..1000. حد معروف: الطلب الفاشل يُتراجع معه سجله فلا يُحتسب. ترتيب التطبيق: بعد 0141؛ التراجع: 0142 ثم 0141 ثم 0140.
- لا يُستعاد تلقائيًا عند rollback_0142: سحب anon، الصلاحيات الافتراضية، سحب service_role من النوى، فهرس error_log، صفوف الحدود/الإعدادات/جدول v2_rl_hits.
- واجهة اللاعب: لم تُضف رسالة لخطأ RATE_LIMITED في app.js (خارج النطاق، يظهر الرمز الخام) — تُضاف قبل تفعيل rl_on.
- الاختبارات: tests/v2-sec-hardening.pg16.sh (136) + v2-sec-final (50) + admin-ui (22).
