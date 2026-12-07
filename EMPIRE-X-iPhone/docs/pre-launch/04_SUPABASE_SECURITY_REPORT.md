# 04 — أمان Supabase وقاعدة البيانات

| البند | Production (قراءة) | Staging | النتيجة |
|---|---|---|---|
| جداول / بلا RLS | 68 / 0 | 69 / 0 | PASS |
| سياسات مفتوحة (`true`) لـanon/public | 0 | 0 | PASS |
| سياسات الكتابة | لا يوجد (كل السياسات SELECT) | لا يوجد | PASS — الكتابة عبر RPC فقط |
| صلاحيات كتابة مباشرة anon/authenticated | 0 | 84 ⇒ **0** (أُصلح) | FIXED |
| DEFINER بلا search_path | 0 | 0 | PASS |
| DEFINER قابلة للتنفيذ من الزوار | `game_status` فقط | `game_status` فقط | PASS (عامة مقصودة) |
| Supabase Advisor | rls_enabled_no_policy (مقصود)، DEFINER للمسجلين (واجهة RPC — 148/150 تتحقق من الهوية)، pg_net في public (منخفض)، Leaked Password Protection (خطة Pro) | — | معروف/مقبول |
| Realtime | 6 جداول: server_feed, friendships, messages, offers, deliveries, admin_live_signals — محكومة بسياسات SELECT (مالك/عضو قناة) | نفسها | PASS (اختبار `chan_ok` بمعرّف لاعب آخر مرفوض — 0008) |
| Storage | 0 buckets | 0 | N/A |
| `econ_enforce_shares` | 0 | — | لم يُغيّر (قرار المالك) |

RPC الحرجة: `join_server` (حجز ذري، رفض الدولة المحجوزة، إعادة الانضمام تعيد الدولة الأصلية)، `load_state`/`save_state` (ملكية + عضوية سيرفر + حدود قيم + `clock_skew`)، `trade_stock` (السعر من الخادم)، كلها مغطاة في `audit-security`, `db`, `economy`, `auth` — ناجحة.

انحراف Staging الآخر: ترحيلات 0020/0021/0021b/(0022) من فرع `ux/phase-2-2-uipro` غير المدمج مطبقة على Staging فقط — مقصودة لتلك المرحلة.

إجراء منفذ على Staging (غير مدمر، قابل للتراجع بـGRANT): `sql/0023_revoke_direct_table_writes.sql`. **لم يُنفذ على Production** (الحالة هناك سليمة أصلًا: 0).
