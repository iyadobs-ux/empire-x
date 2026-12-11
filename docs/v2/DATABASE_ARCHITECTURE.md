# معمارية قاعدة البيانات — EMPIRE X 2.0

## 1. الوضع الحالي (Production `rjkytwrgtxrnpwkalfyv`، قراءة فقط)
66 جدولًا بـRLS مفعّل على الكل. 6 migrations مسجّلة. Edge Function واحدة `signup-notifications`. بيانات حية: 12 حسابًا، 2 سيرفر، 9 `server_players`.
Staging `mcsnjftcjagrlfnwxlqs`: نسخة أصغر + `player_ux_events` (غير موجود في Production — ينتظر نشر 0021/0024).
ملاحظة: ملفات ترحيل المستودع (`supabase/supabase/migrations/0001–0004`) أقل مما سُجّل في Production (حزم Production تُبنى من `supabase/prod/*` عبر `tools/build_prod_*.py`). **قبل أي migration**: مطابقة قائمة الترحيلات في المستودع مع `supabase_migrations` الفعلية.

## 2. مبادئ
1. الخادم مصدر الحقيقة؛ العميل يرسل **نوايا** (intents) لا حالات.
2. كل تعديل حساس عبر `SECURITY DEFINER` RPC مع `search_path` مثبّت، `REVOKE` من `anon/authenticated` على الجداول مباشرةً.
3. معاملات ذرية + `idempotency_keys(player_id, key, request_hash, response, created_at)` مع `UNIQUE(player_id,key)`.
4. **تسوية كسولة** (lazy settlement): لا cron لكل لاعب. عند أي قراءة/كتابة: `settle_state(player)` تحسب الإنتاج/الاستهلاك/المؤشرات من `last_settled_at` حتى `now()` (وقت الخادم) بخطوات ساعة، بسقف الغياب. cron واحد فقط للأحداث/المواسم/الترتيب.
5. إضافي فقط (additive): لا حذف أعمدة/جداول؛ الجديد بـ`ALTER ... ADD` وجداول جديدة؛ ترقيم ترحيلات v2 بدءًا من `0100` في `supabase/v2/migrations/`.
6. RLS: القراءة للمالك (`auth.uid()`) أو العامة المقيّدة؛ الكتابة محظورة مباشرةً.

## 3. جداول جديدة (مسودة، تُنفَّذ على Staging فقط)
```sql
-- الدول المخصصة
empires(id, user_id, server_id, name, name_norm, capital, ruler_name, ruler_style, flag jsonb, emblem jsonb,
        colors jsonb, land_cell_id, created_at, name_changed_at, status,
        UNIQUE(server_id, name_norm))
land_cells(id, server_id, q, r, terrain, resource_type, owner_empire_id null, reserved_by null, reserved_until, UNIQUE(server_id,q,r))
-- الحالة
empire_state(empire_id PK, level, power, satisfaction, stability, army_loyalty, unemployment, threat, prosperity,
             tax_rate, pop, last_settled_at, protection_state, protection_ends_at, protection_ended_reason, onboarding_step)
empire_resources(empire_id, res_code, amount numeric CHECK(amount>=0), cap, rate_net, PRIMARY KEY(empire_id,res_code))
resource_defs(code PK, kind, base_cap, premium bool)
-- البناء
building_defs(code PK, base_cost jsonb, base_time_s, base_output jsonb, g_cost, g_time, g_out, unlock_hq, max_level)
buildings(empire_id, code, level, state, upgrade_ends_at, PRIMARY KEY(empire_id,code))
build_queue(id, empire_id, kind, target, from_lvl, to_lvl, ends_at, slot, speedups jsonb, idem_key)
-- القرارات
decision_defs(id, sector, def jsonb, enabled, version) ; decision_log(id, empire_id, decision_id, option_id, preview jsonb, applied jsonb, idem_key, created_at)
effect_instances(id, empire_id, source, effect jsonb, started_at, expires_at)
-- الجيش والمعارك (server-side)
unit_defs(...), units(empire_id, code, tier, count), training_queue(...), battle_reports(id, attacker, defender, seed, inputs jsonb, result jsonb, created_at)
-- المواسم والسيرفر
seasons(id, server_id, idx, starts_at, ends_at, config jsonb), season_progress(empire_id, season_id, points, ticket_tier)
server_lifecycle(server_id, starts_at, ends_at, capacity, status) -- امتداد لـservers
-- المتجر/المدفوعات
store_products(…إضافات: platform_sku, price_tier, daily_cap, per_account_cap, grants jsonb scaled bool)
payment_receipts(id, user_id, platform, product_id, platform_txn_id UNIQUE, status, raw_hash, verified_at, granted_at, refunded_at)
purchase_limits(user_id, day, product_id, count) ; entitlements(user_id, kind, source_txn, expires_at, revoked_at)
-- التحليلات
analytics_events(id, ts, session_hash, event, props jsonb) -- لا معرّفات شخصية؛ احتفاظ 90 يومًا (بالتوافق مع 0024)
ftue_progress(empire_id, step, entered_at, completed_at, skipped)
-- الانتقال
migration_map(old_profile_id, user_id, status, migrated_at, notes)  -- خريطة ترحيل
```
استخدام الجداول الموجودة: `profiles, servers, server_players, alliances*, chat_*, messages, friendships, blocks, reports, treaties, offers, deliveries, missions*, live_events*, reward_*, store_*, purchases, refund_requests, tickets*, admin_*, audit_log, error_log, stock_*, game_settings, econ_*` — تُوسَّع ولا تُستبدل. `game_countries` تبقى (غير مستخدمة في التجربة الجديدة).

## 4. RPCs الأساسية (قائمة العقود)
`found_empire(name,capital,ruler,flag,emblem,colors,cell_id,idem)`، `reserve_cells(server_id)`, `settle_state(empire)`, `build_start/upgrade/cancel/speedup`, `train_units`, `preview_decision/apply_decision`, `start_attack(target,units,idem)` (يتحقق من الحماية/المدى/التبريد ثم يحسم المعركة في الخادم), `protection_end_early`, `claim_mission/claim_daily/claim_season_reward`, `store_create_order`, `store_verify_receipt` (Edge Function), `get_empire_snapshot()` (قراءة واحدة مجمّعة لتقليل الطلبات).
كل RPC: يتحقق `auth.uid()`، يقيّد المعدل (`admin_rate`/جدول جديد)، يسجّل `audit` للأحداث الحساسة، يعيد JSON ثابت المخطط.

## 5. الفهارس والأداء
`empire_state(server_id, power DESC)` للترتيب (عرض مادّي `leaderboard_mv` يُحدَّث كل 5 د)، `land_cells(server_id, q, r)`، `build_queue(ends_at) WHERE completed=false`، فهارس جزئية على الأحداث النشطة. التحجيم: ≤ 50 ألف لاعب/سيرفر ⚙ بلا تقسيم؛ لاحقًا تقسيم `analytics_events` بالشهر.

## 6. المواسم والأحداث (cron واحد)
`pg_cron` كل دقيقة: يفعّل/ينهي `live_events` و`seasons`، يحدّث الترتيب. المواعيد من الجداول لا من الكود. يتطلب `pg_cron` (مثبّت لإشعارات التسجيل). كل مهمة idempotent.

## 7. الأمان
- `REVOKE ALL ON ... FROM anon, authenticated` ثم `GRANT EXECUTE` على RPC فقط.
- اختبار RLS آلي لكل جدول جديد (قراءة الغير مسموحة تفشل).
- مفاتيح Service Role على Edge Functions فقط؛ التحقق من إيصالات Apple/Google في Edge Function.
- `ALTER TABLE ... ENABLE RLS` شرط في CI قبل الدمج.

## 8. التحليلات (أحداث UX الأساسية)
`ftue_step_enter/complete/skip`, `first_achievement_ms`, `exit_point`, `session_start/end`, `build_start`, `decision_apply`, `store_open/purchase_start/verified`, `event_join`. المؤشرات المشتقة (DAU/MAU/D1/D7/D30/ARPU/ARPPU/التحويل) تُحسب بعروض (views) مجمّعة، **بلا بيانات شخصية**.

## 9. الترحيل
انظر MIGRATION_AND_ROLLBACK_PLAN.md.

## 10. معايير القبول
- كل جدول جديد: RLS + اختبار وصول + فهرس + تعليق.
- كل RPC: اختبار idempotency + تزامن (قفل) + حدود.
- `settle_state` حتمية: نفس (الحالة، الوقت) ⇒ نفس النتيجة؛ تُختبر بمنح ساعة جهاز مزيفة (لا تأثير).
