# نصوص 0140 و0141 والتراجع والمصالحة — كاملة (الإغلاق النهائي: starter_iron_granted، تسوية الغياب ≤12س، سجل التحالفات بعلم، v2.young_days موحّد؛ غير مطبقة)

## 0140 (ترحيل)
`EMPIRE-X-iPhone/supabase/migrations/0140_v2_econ_closure_DRAFT.sql`  
SHA-256: `6fbd923ccaf70383dc8c0204abb35a83de36a652f2da49934c46aebd7519b509`
```sql
-- 0140 (مسودة محلية — لا تُطبَّق على Staging/Production دون موافقة المالك الصريحة)
-- إغلاق الاقتصاد (الدفعة 13): (1) سقف هزائم مؤثرة لكل مدافع خلال 72س، (2) حديد صيانة متدرج حسب مجموع المستويات،
-- (3) حزمة حديد للمبتدئين (مرة واحدة)، (4) إعفاء من صيانة الحديد أول 14 يومًا من إنشاء الإمبراطورية.
-- كل شيء خلف أعلام قيمتها الافتراضية 0 => التطبيق بلا أي تغيير سلوكي حتى يفعّلها المالك. لا لمس لـ econ_enforce_shares.
-- التصميم: v2_attack الحالية (0131) تُعاد تسميتها v2_attack_core دون تعديل جسمها، ويُنشأ غلاف v2_attack يفحص السقف فقط عند تفعيله.
-- حماية المبتدئين (ATTACKER_PROTECTED/TARGET_PROTECTED) تبقى في النواة: المحمي لا يهاجم أصلًا (لا هجوم دون فقدان الحماية، لأن الهجوم محظور عليه).
-- v2_econ_state سجل دائم لعدم تكرار الحزمة (يبقى بعد التراجع عمدًا).
begin;
insert into public.game_settings (key,value) values
 ('v2.econ_defeat_cap_on','0'),('v2.econ_defeat_cap_n','2'),('v2.econ_defeat_cap_h','72'),
 ('v2.econ_iron_on','0'),('v2.econ_iron_exempt_days','14'),
 ('v2.econ_iron_tiers','[[60,40],[120,100],[180,160],[240,220],[1000000,280]]'::jsonb),   -- [أقصى مجموع مستويات, حديد/مستوى/يوم]
 ('v2.econ_starter_on','0'),('v2.econ_starter_iron','10000'),('v2.econ_starter_days','14'),
 ('v2.econ_young_target_on','0'),('v2.young_days','28'),   -- مفتاح واحد لنافذة «الحساب الحديث» (حارس 0141 + TARGET_YOUNG)؛ نوافذ الحزمة/الإعفاء/القفل (14) منفصلة عمدًا. سدّ ثغرة نهب الحسابات الحديثة التي أنهت حمايتها مبكرًا (انظر BATCH13_SECURITY_AUDIT_0140_0141.md)
 ('v2.guard_ally_cooldown_on','0'),('v2.guard_ally_cooldown_h','72')   -- تبريد الهجوم على أعضاء تحالف سابقين (خيانة الحلفاء)
on conflict (key) do nothing;

create table if not exists public.v2_econ_state (
  empire_id uuid primary key references public.empires(id) on delete cascade,
  iron_settled_at timestamptz not null default now(),
  starter_granted_at timestamptz,
  iron_paid numeric not null default 0,
  starter_iron_granted numeric not null default 0   -- الحديد الممنوح فعليًا (بعد سقف المخزن) — أساس قفل حديد الحزمة
);
alter table public.v2_econ_state add column if not exists starter_iron_granted numeric not null default 0;
alter table public.v2_econ_state enable row level security;
revoke all on public.v2_econ_state from public, anon, authenticated;

-- حديد الصيانة + حزمة البداية. لا أثر البتة عندما يكون العلمان 0 (لا إنشاء صفوف ولا قراءة موارد).
create or replace function public.v2_econ_settle(p_empire uuid) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare st v2_econ_state; born timestamptz; tot int; u numeric := 0; t jsonb; h int; start_at timestamptz; hrs int; cost numeric; have numeric; pk numeric; eh int; h2 timestamptz; old_amt numeric; new_amt numeric; gr numeric := 0;
begin
  if v2_num('v2.econ_iron_on',0) <> 1 and v2_num('v2.econ_starter_on',0) <> 1 then return; end if;
  select created_at into born from empires where id = p_empire; if born is null then return; end if;
  insert into v2_econ_state (empire_id) values (p_empire) on conflict do nothing;
  select * into st from v2_econ_state where empire_id = p_empire for update;
  -- حزمة البداية: مرة واحدة، خلال النافذة، بسقف سعة المخزن
  if v2_num('v2.econ_starter_on',0) = 1 and st.starter_granted_at is null then
    if now() <= born + make_interval(days => v2_num('v2.econ_starter_days',14)::int) then
      select amount into old_amt from empire_resources where empire_id = p_empire and res_code = 'iron' for update;
      if old_amt is not null then
        new_amt := greatest(old_amt, least(v2_cap(p_empire,'iron'), old_amt + greatest(0, v2_num('v2.econ_starter_iron',10000))));   -- لا نقص أبدًا؛ المخزن الممتلئ = 0 ممنوح
        update empire_resources set amount = new_amt where empire_id = p_empire and res_code = 'iron';
        gr := new_amt - old_amt;
      end if;
    end if;
    update v2_econ_state set starter_granted_at = now(), starter_iron_granted = gr where empire_id = p_empire;   -- تُسجَّل حتى لو انقضت النافذة (لا منح متأخر)
  end if;
  if v2_num('v2.econ_iron_on',0) = 1 then
    eh := floor(extract(epoch from (now() - st.iron_settled_at)) / 3600)::int;
    if eh >= 1 then
      -- سقف 12 ساعة لكل تسوية: ما زاد عن 12س من غياب طويل يُعفى (لا دين متراكم يُستنزف لاحقًا). المؤشر يتقدم لكل الساعات الكاملة المنقضية.
      h := least(12, eh); h2 := st.iron_settled_at + make_interval(hours => eh);
      start_at := greatest(h2 - make_interval(hours => h), born + make_interval(days => v2_num('v2.econ_iron_exempt_days',14)::int));
      hrs := greatest(0, least(h, floor(extract(epoch from (h2 - start_at)) / 3600)::int));
      if hrs > 0 then
        select coalesce(sum(level),0) into tot from buildings where empire_id = p_empire;
        t := coalesce((select value from game_settings where key = 'v2.econ_iron_tiers'), '[[1000000,175]]'::jsonb);
        select (e->>1)::numeric into u from jsonb_array_elements(t) e where tot <= (e->>0)::numeric order by (e->>0)::numeric limit 1;
        if u is null then select (e->>1)::numeric into u from jsonb_array_elements(t) e order by (e->>0)::numeric desc limit 1; end if;
        cost := coalesce(u,0) * tot / 24.0 * hrs;
        select amount into have from empire_resources where empire_id = p_empire and res_code = 'iron';
        pk := least(coalesce(have,0), cost);
        if pk > 0 then update empire_resources set amount = amount - pk where empire_id = p_empire and res_code = 'iron'; end if;
        update v2_econ_state set iron_paid = iron_paid + pk where empire_id = p_empire;
      end if;
      update v2_econ_state set iron_settled_at = h2 where empire_id = p_empire;
    end if;
  end if;
end $$;
revoke all on function public.v2_econ_settle(uuid) from public, anon, authenticated;

-- سجل مغادرة التحالفات (إلحاقي، بلا FK عمدًا). يُسجَّل فقط عندما يكون v2.guard_ally_cooldown_on = 1 (أعلام مغلقة = بلا أي أثر جانبي؛ التاريخ يبدأ من لحظة التفعيل).
create table if not exists public.v2_ally_history (
  id bigserial primary key, empire_id uuid not null, alliance_id uuid not null, joined_at timestamptz not null, left_at timestamptz not null default now());
create index if not exists v2_ally_history_emp on public.v2_ally_history (empire_id, left_at desc);
alter table public.v2_ally_history enable row level security;
revoke all on public.v2_ally_history from public, anon, authenticated;
create or replace function public.v2_ally_history_trg() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if v2_num('v2.guard_ally_cooldown_on',0) = 1 then insert into v2_ally_history (empire_id, alliance_id, joined_at) values (old.empire_id, old.alliance_id, old.joined_at); end if;
  return old;
end $$;
revoke all on function public.v2_ally_history_trg() from public, anon, authenticated;
drop trigger if exists v2_ally_history_trg on public.v2_alliance_members;
create trigger v2_ally_history_trg after delete on public.v2_alliance_members for each row execute function public.v2_ally_history_trg();
-- هل كان a وb عضوين معًا في تحالف وانتهى ذلك (غادر أحدهما أو كلاهما) خلال الساعات الأخيرة؟ (الاثنان الحاليان في نفس التحالف = ALLIED_TARGET في النواة)
create or replace function public.v2_ally_cooldown(a uuid, b uuid) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  with s as (select empire_id, alliance_id, joined_at, null::timestamptz as left_at from v2_alliance_members where empire_id in (a, b)
             union all select empire_id, alliance_id, joined_at, left_at from v2_ally_history where empire_id in (a, b))
  select exists (select 1 from s x join s y on x.alliance_id = y.alliance_id and x.empire_id = a and y.empire_id = b
    where greatest(x.joined_at, y.joined_at) <= least(coalesce(x.left_at, 'infinity'), coalesce(y.left_at, 'infinity'))
      and least(coalesce(x.left_at, 'infinity'), coalesce(y.left_at, 'infinity')) > now() - make_interval(hours => v2_num('v2.guard_ally_cooldown_h',72)::int)
      and least(coalesce(x.left_at, 'infinity'), coalesce(y.left_at, 'infinity')) <> 'infinity') $$;
revoke all on function public.v2_ally_cooldown(uuid,uuid) from public, anon, authenticated;

-- نفس جسم v2_settle_at (0126) + استدعاء v2_econ_settle في النهاية
create or replace function public.v2_settle_at(p_empire uuid, p_now timestamptz) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform v2_settle_core(p_empire, p_now);
  perform v2_ind_settle(p_empire);
  perform v2_mil_upkeep(p_empire);
  perform v2_secx_settle(p_empire);
  perform v2_treasury_sink(p_empire);
  perform v2_econ_settle(p_empire);
end $$;
revoke all on function public.v2_settle_at(uuid, timestamptz) from public, anon, authenticated;

-- عدد الهزائم المؤثرة (فوز مع غنيمة فعلية) على المدافع خلال النافذة، من كل المهاجمين (تحالفات/تناوب مهاجمين لا يتجاوزان السقف)
create or replace function public.v2_econ_defeats_recent(p_emp uuid) returns int language sql stable security definer set search_path = public, pg_temp as $$
  select count(*)::int from v2_battles b where b.defender = p_emp and b.win and b.loot <> '{}'::jsonb
    and b.at > now() - make_interval(hours => v2_num('v2.econ_defeat_cap_h',72)::int) $$;
revoke all on function public.v2_econ_defeats_recent(uuid) from public, anon, authenticated;

do $$ begin
  if to_regprocedure('public.v2_attack_core(uuid,jsonb,text)') is null then
    alter function public.v2_attack(uuid,jsonb,text) rename to v2_attack_core;
  end if;
end $$;
revoke all on function public.v2_attack_core(uuid,jsonb,text) from public, anon, authenticated;

create or replace function public.v2_attack(p_target uuid, p_troops jsonb, p_idem text) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare uid uuid := auth.uid(); eid uuid := v2_my_empire();
begin
  -- الغنائم لا تمر عبر سجل 0141: الهدف الأصغر من N يومًا (حتى لو أنهى حمايته مبكرًا) لا يُهاجَم، فلا يُستخدم النهب لتمرير موارد الحسابات الحديثة
  if v2_num('v2.econ_young_target_on',0) = 1 and p_target is not null and p_target <> coalesce(eid, '00000000-0000-0000-0000-000000000000'::uuid)
     and not (uid is not null and p_idem is not null and exists (select 1 from v2_idem where user_id = uid and fn = 'attack' and key = p_idem))
     and exists (select 1 from empires e where e.id = p_target and now() < e.created_at + make_interval(days => v2_num('v2.young_days',28)::int)) then
    raise exception 'TARGET_YOUNG';
  end if;
  if v2_num('v2.guard_ally_cooldown_on',0) = 1 and eid is not null and p_target is not null and p_target <> eid
     and not (uid is not null and p_idem is not null and exists (select 1 from v2_idem where user_id = uid and fn = 'attack' and key = p_idem))
     and v2_ally_cooldown(eid, p_target) then
    raise exception 'GUARD_ALLY_COOLDOWN';
  end if;
  if v2_num('v2.econ_defeat_cap_on',0) = 1 and uid is not null and eid is not null and p_target is not null and p_target <> eid
     and p_idem is not null and length(p_idem) >= 8
     and not exists (select 1 from v2_idem where user_id = uid and fn = 'attack' and key = p_idem) then
    -- نفس ترتيب القفل في النواة (empire_id) لمنع التشابك، ويسلسل المهاجمين المتزامنين على نفس الهدف
    perform 1 from empire_state where empire_id in (eid, p_target) order by empire_id for update;
    if v2_econ_defeats_recent(p_target) >= v2_num('v2.econ_defeat_cap_n',2) then raise exception 'TARGET_DEFEAT_CAP'; end if;
  end if;
  return v2_attack_core(p_target, p_troops, p_idem);
end $$;
revoke all on function public.v2_attack(uuid,jsonb,text) from public, anon; grant execute on function public.v2_attack(uuid,jsonb,text) to authenticated;
commit;
```
## rollback 0140
`EMPIRE-X-iPhone/supabase/rollback/rollback_0140.sql`  
SHA-256: `df4f594f3ddb259714fdb8289c39de8642a5b29811f9b4090fd33c5108d2f8a5`
```sql
-- تراجع 0140: يعيد v2_attack الأصلية (0131) وv2_settle_at (0126) ويزيل الأعلام والحالة. صارم: أي فشل يُلغي المعاملة.
begin;
create or replace function public.v2_settle_at(p_empire uuid, p_now timestamptz) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform v2_settle_core(p_empire, p_now);
  perform v2_ind_settle(p_empire);
  perform v2_mil_upkeep(p_empire);
  perform v2_secx_settle(p_empire);
  perform v2_treasury_sink(p_empire);
end $$;
revoke all on function public.v2_settle_at(uuid, timestamptz) from public, anon, authenticated;
drop trigger if exists v2_ally_history_trg on public.v2_alliance_members;
drop function if exists public.v2_ally_history_trg();
drop function if exists public.v2_ally_cooldown(uuid,uuid);
drop function if exists public.v2_econ_settle(uuid);
drop function if exists public.v2_econ_defeats_recent(uuid);
drop function if exists public.v2_attack(uuid,jsonb,text);
do $$ begin
  if to_regprocedure('public.v2_attack_core(uuid,jsonb,text)') is null then raise exception 'rollback_0140: v2_attack_core missing'; end if;
  alter function public.v2_attack_core(uuid,jsonb,text) rename to v2_attack;
end $$;
revoke all on function public.v2_attack(uuid,jsonb,text) from public, anon; grant execute on function public.v2_attack(uuid,jsonb,text) to authenticated;
-- v2_ally_history (سجل مغادرة إلحاقي) تبقى أيضًا عمدًا؛ المشغّل يُزال فيتوقف التسجيل حتى إعادة التطبيق.
-- v2_econ_state تبقى عمدًا (محمية بـRLS وبلا صلاحيات): تمنع إعادة منح حزمة البداية بعد تراجع ثم إعادة تطبيق. إزالتها يدويًا فقط بقرار المالك.
delete from public.game_settings where key in ('v2.econ_defeat_cap_on','v2.econ_defeat_cap_n','v2.econ_defeat_cap_h','v2.econ_iron_on','v2.econ_iron_exempt_days','v2.econ_iron_tiers','v2.econ_starter_on','v2.econ_starter_iron','v2.econ_starter_days','v2.econ_young_target_on','v2.guard_ally_cooldown_on','v2.guard_ally_cooldown_h');
-- v2.young_days مشترك مع 0141: يُحذف فقط إن لم يبقَ 0141 مطبّقًا (الافتراضي في الكود 28 على أي حال).
delete from public.game_settings where key = 'v2.young_days' and to_regprocedure('public.v2_guard_young(uuid)') is null;
commit;
```
## 0141 (ترحيل)
`EMPIRE-X-iPhone/supabase/migrations/0141_v2_econ_exploit_guard_DRAFT.sql`  
SHA-256: `fd1a823aeb73ec90b4fd001a5f77c02954e3947a444ffbe7f58e70ec0089921d`
```sql
-- 0141 (مسودة محلية — لا تُطبَّق على Staging/Production دون موافقة المالك الصريحة)
-- حارس استغلال الاقتصاد (الدفعة 13): يسدّ ثغرة نقل القيمة من حسابات جديدة (alt) إلى حساب رئيسي عبر التجارة والمساعدة (انظر BATCH13_MULTIACCOUNT_AUDIT.md).
-- كل الأعلام مستقلة وافتراضيها 0 => سلوك v2_trade_post/v2_trade_buy/v2_aid_send مطابق تمامًا لما قبل 0141 (لا قراءة ولا كتابة إضافية).
-- التصميم: الدوال الحالية تُعاد تسميتها *_core دون تعديل جسمها، وتُنشأ أغلفة بنفس التواقيع (SECURITY DEFINER) تفحص ثم تستدعي النواة.
-- التزامن: قفل استشاري (pg_advisory_xact_lock) على الإمبراطوريتين بترتيب uuid ثابت قبل أي قراءة للسقوف => لا تجاوز بالتوازي ولا تشابك.
-- لا اعتماد على IP ولا خدمات خارجية. متوافق مع 0140 (أعلامه تعمل أو لا تعمل). v2_guard_flow سجل إلحاقي فقط.
-- الوحدة: «قيمة بما يعادل الحديد» = max(n × سعر مرجعي بالذهب, سعر الصفقة) / 2 (الحديد = 2 ذهب).
begin;
insert into public.game_settings (key,value) values
 ('v2.guard_trade_on','0'),('v2.guard_aid_on','0'),('v2.guard_price_on','0'),('v2.guard_relay_on','0'),('v2.guard_starter_lock_on','0'),
 ('v2.young_days','28'),                  -- «حديث» = عمر الإمبراطورية أقل من هذا (أو تحت الحماية). مفتاح موحّد مع TARGET_YOUNG في 0140. نوافذ 14 (الحزمة/الإعفاء/القفل) منفصلة
 ('v2.guard_young_daily_cap','1000'),     -- سقف قيمة تجارة+مساعدة/24س لكل طرف حديث (0 = حظر كامل)
 ('v2.guard_young_total_cap','5000'),     -- سقف إجمالي طوال فترة الحداثة
 ('v2.guard_young_offer_pct','0.3'),      -- أقصى حجم عرض للبائع الحديث كنسبة من مخزونه
 ('v2.guard_lock_days','14'),             -- قفل حديد الحزمة بعد منحها
 ('v2.guard_price_factor','1.5'),         -- السعر ضمن [مرجع/عامل, مرجع×عامل]
 ('v2.guard_price_party_cap','2'),        -- أقصى عدد عيّنات لكل حساب (كبائع وكمشترٍ على حدة) في وسيط المرجع
 ('v2.guard_price_min_samples','5'),('v2.guard_price_min_parties','6'),      -- أقل صفقات مباعة (7 أيام) لاعتماد الوسيط كمرجع
 ('v2.guard_relay_h','48'),('v2.guard_relay_min','1500'),('v2.guard_relay_free','1500')
on conflict (key) do nothing;

-- يُنشأ هنا أيضًا (نفس تعريف 0140، idempotent) ليعمل 0141 مع 0140 أو بدونه
create table if not exists public.v2_econ_state (
  empire_id uuid primary key references public.empires(id) on delete cascade,
  iron_settled_at timestamptz not null default now(),
  starter_granted_at timestamptz,
  iron_paid numeric not null default 0,
  starter_iron_granted numeric not null default 0
);
alter table public.v2_econ_state add column if not exists starter_iron_granted numeric not null default 0;
alter table public.v2_econ_state enable row level security;
revoke all on public.v2_econ_state from public, anon, authenticated;

create table if not exists public.v2_guard_flow (
  id bigserial primary key, at timestamptz not null default now(), kind text not null,
  party uuid not null, peer uuid, res text, n bigint,
  cap_val numeric not null default 0, out_val numeric not null default 0, in_val numeric not null default 0, cp_young boolean not null default false);
create index if not exists v2_guard_flow_party_at on public.v2_guard_flow (party, at desc);
alter table public.v2_guard_flow enable row level security;
revoke all on public.v2_guard_flow from public, anon, authenticated;
create or replace function public.v2_guard_flow_ro() returns trigger language plpgsql as $$ begin raise exception 'GUARD_LEDGER_APPEND_ONLY'; end $$;
drop trigger if exists v2_guard_flow_ro on public.v2_guard_flow;
revoke all on function public.v2_guard_flow_ro() from public, anon, authenticated;
create trigger v2_guard_flow_ro before update or delete on public.v2_guard_flow for each row execute function public.v2_guard_flow_ro();

-- رسائل الرفض للواجهة (ar/en)
create table if not exists public.v2_guard_msgs (code text primary key, ar text not null, en text not null);
alter table public.v2_guard_msgs enable row level security;
drop policy if exists v2_guard_msgs_read on public.v2_guard_msgs;
create policy v2_guard_msgs_read on public.v2_guard_msgs for select to authenticated using (true);
revoke all on public.v2_guard_msgs from public, anon; grant select on public.v2_guard_msgs to authenticated;
insert into public.v2_guard_msgs (code,ar,en) values
 ('GUARD_YOUNG_ACCOUNT','الحسابات الجديدة لا تتبادل الموارد بعد','New accounts cannot trade or send aid yet'),
 ('GUARD_PROTECTED','التبادل غير متاح أثناء حماية المبتدئين','Trading is unavailable during newbie protection'),
 ('GUARD_DAILY_CAP','بلغت الحد اليومي للتبادل للحسابات الجديدة','Daily exchange limit for new accounts reached'),
 ('GUARD_TOTAL_CAP','بلغت حد التبادل الكلي للحسابات الجديدة','Total exchange limit for new accounts reached'),
 ('GUARD_PRICE_BAND','السعر بعيد عن سعر السوق','Price is too far from the market price'),
 ('GUARD_RELAY','لا يمكن إعادة تمرير موارد وصلت من حسابات جديدة','Resources received from new accounts cannot be forwarded yet'),
 ('GUARD_STARTER_LOCK','حديد حزمة البداية مقفل مؤقتًا','Starter-pack iron is temporarily locked'),
 ('GUARD_OFFER_SIZE','حجم العرض كبير جدًا نسبةً لمخزونك','Offer too large relative to your stock'),
 ('GUARD_ALLY_COOLDOWN','لا يمكن مهاجمة عضو تحالف سابق قبل مرور فترة التبريد','You cannot attack a former alliance member until the cooldown ends')
on conflict (code) do update set ar=excluded.ar, en=excluded.en;

-- ===== مساعدات =====
create or replace function public.v2_guard_ref(p_res text) returns numeric language sql immutable as $$
  select case p_res when 'food' then 1 when 'wood' then 1.2 when 'stone' then 1.5 else 2 end::numeric $$;
-- 'protected' | 'young' | null
create or replace function public.v2_guard_young(p_e uuid) returns text language sql stable security definer set search_path = public, pg_temp as $$
  select case when es.protection_state = 'active' then 'protected'
              when now() < e.created_at + make_interval(days => v2_num('v2.young_days',28)::int) then 'young' end
  from empires e left join empire_state es on es.empire_id = e.id where e.id = p_e $$;
create or replace function public.v2_guard_lock(p_xor uuid, p_yor uuid) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare a uuid := least(p_xor, p_yor); b uuid := greatest(p_xor, p_yor);
begin
  perform pg_advisory_xact_lock(hashtextextended(a::text, 141));
  if b <> a then perform pg_advisory_xact_lock(hashtextextended(b::text, 141)); end if;
end $$;
-- سقف الطرف الحديث (يرفع استثناءً برمز واضح)
create or replace function public.v2_guard_cap(p_e uuid, p_val numeric) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare y text := v2_guard_young(p_e); cap numeric := v2_num('v2.guard_young_daily_cap',1000);
begin
  if y is null then return; end if;
  if cap <= 0 then raise exception '%', case y when 'protected' then 'GUARD_PROTECTED' else 'GUARD_YOUNG_ACCOUNT' end; end if;
  if (select coalesce(sum(cap_val),0) from v2_guard_flow where party = p_e and at > now() - interval '24 hours') + p_val > cap then raise exception 'GUARD_DAILY_CAP'; end if;
  if (select coalesce(sum(cap_val),0) from v2_guard_flow where party = p_e) + p_val > v2_num('v2.guard_young_total_cap',5000) then raise exception 'GUARD_TOTAL_CAP'; end if;
end $$;
-- قيمة واردة من مصادر حديثة/ملوّثة خلال النافذة
create or replace function public.v2_guard_taint(p_e uuid) returns numeric language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(sum(in_val),0) from v2_guard_flow where party = p_e and cp_young and at > now() - make_interval(hours => v2_num('v2.guard_relay_h',48)::int) $$;
-- منع إعادة التمرير: طرف ناضج استلم قيمة ≥ الحد من مصادر حديثة/ملوّثة لا يُخرج أكثر من الحد الحر في النافذة
create or replace function public.v2_guard_relay(p_e uuid, p_val numeric) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if v2_guard_young(p_e) is not null then return; end if;
  if v2_guard_taint(p_e) >= v2_num('v2.guard_relay_min',1500)
     and (select coalesce(sum(out_val),0) from v2_guard_flow where party = p_e and at > now() - make_interval(hours => v2_num('v2.guard_relay_h',48)::int)) + p_val > v2_num('v2.guard_relay_free',1500)
  then raise exception 'GUARD_RELAY'; end if;
end $$;
-- حديد الحزمة المقفل = الممنوح فعليًا (starter_iron_granted بعد سقف المخزن) − ما استُهلك من الصيانة، خلال guard_lock_days من المنح.
-- لا قفل إلا لحزمة مُنحت فعلًا: 0140 يسجّل starter_granted_at أيضًا للقدامى/المتأخرين دون منح (لا منح بعد النافذة)، وتلك الوسوم تأتي بعد نهاية النافذة (created_at + starter_days) فتُستثنى.
create or replace function public.v2_guard_locked_iron(p_e uuid) returns numeric language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce((select greatest(0, s.starter_iron_granted - s.iron_paid) from v2_econ_state s join empires e on e.id = s.empire_id
    where s.empire_id = p_e and s.starter_granted_at is not null
      and s.starter_granted_at <= e.created_at + make_interval(days => v2_num('v2.econ_starter_days',14)::int)
      and now() < s.starter_granted_at + make_interval(days => v2_num('v2.guard_lock_days',14)::int)), 0) $$;
-- سعر مرجعي للوحدة: وسيط الصفقات «النظيفة» المباعة خلال 7 أيام، مقيَّد بـ[0.75,1.34]× السعر الثابت (يُرجَع الثابت إن لم تكفِ العيّنات).
-- الصفقة النظيفة (ضد التلاعب بالوسيط): الطرفان ناضجان وقت الإغلاق، ليسا حليفين، ولا يشتركان في جهاز. ويُشترط ≥ guard_price_min_parties حسابًا مختلفًا (بائعًا+مشتريًا) بين العيّنات.
-- سقف تأثير الحساب: كل حساب يساهم بعيّنتين كحدٍّ أقصى (كبائع وكمشترٍ) فلا تُغرق حلقةٌ صغيرة نافذة الـ25. (حسابان متواطئان أو حلقة صغيرة أو حسابات حديثة لا تحرّك المرجع؛ حلقة ≥6 حسابات ناضجة تحرّكه حتى الحد 1.34 فقط، وهم غير مقيّدين أصلًا.)
create or replace function public.v2_guard_ref_price(p_res text) returns numeric language plpgsql stable security definer set search_path = public, pg_temp as $$
declare r numeric := v2_guard_ref(p_res); m numeric; c int; np int; yd interval := make_interval(days => v2_num('v2.young_days',28)::int);
begin
  with c as (
    select o.price_gold, o.n, o.seller, o.buyer, o.closed_at from (
      select * from v2_trade_offers where res = p_res and status = 'sold' and closed_at > now() - interval '7 days' order by closed_at desc limit 100) o
    join empires es on es.id = o.seller join empires eb on eb.id = o.buyer
    where es.created_at <= o.closed_at - yd and eb.created_at <= o.closed_at - yd
      and not v2_allied(o.seller, o.buyer) and not v2_same_device(o.seller, o.buyer)),
  r2 as (select c.*, row_number() over (partition by seller order by closed_at desc) rs, row_number() over (partition by buyer order by closed_at desc) rb from c),
  t as (select price_gold, n, seller, buyer from r2 where rs <= v2_num('v2.guard_price_party_cap',2) and rb <= v2_num('v2.guard_price_party_cap',2) order by closed_at desc limit 25)
  select count(*), percentile_cont(0.5) within group (order by price_gold::numeric / n),
         (select count(*) from (select seller from t union select buyer from t) z) into c, m, np from t;
  if c >= v2_num('v2.guard_price_min_samples',5) and np >= v2_num('v2.guard_price_min_parties',6) and m is not null then return least(r * 1.34, greatest(r * 0.75, m)); end if;
  return r;
end $$;
create or replace function public.v2_guard_price_ok(p_res text, p_n bigint, p_price bigint) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select (p_price::numeric / p_n) between v2_guard_ref_price(p_res) / v2_num('v2.guard_price_factor',1.5) and v2_guard_ref_price(p_res) * v2_num('v2.guard_price_factor',1.5) $$;
revoke all on function public.v2_guard_ref(text), public.v2_guard_young(uuid), public.v2_guard_lock(uuid,uuid), public.v2_guard_cap(uuid,numeric), public.v2_guard_taint(uuid),
  public.v2_guard_relay(uuid,numeric), public.v2_guard_locked_iron(uuid), public.v2_guard_ref_price(text), public.v2_guard_price_ok(text,bigint,bigint) from public, anon, authenticated;

-- ===== إجراء تفعيل الحماية: إلغاء العروض المفتوحة القائمة مع إعادة الضمان كاملًا (إدارة/service_role فقط، مستقل عن الأعلام) =====
-- p_mode: 'young' = عروض البائعين الحديثين/المحميين فقط، 'all' = كل العروض المفتوحة. p_apply=false (الافتراضي) معاينة بلا أي تعديل.
-- الإرجاع للبائع بلا سقف مخزن (لا يضيع شيء حتى لو امتلأ المخزن)؛ كل عرض يُقفل بـFOR UPDATE بنفس ترتيب الشراء (العرض أولًا) فلا تشابك، ومن اشتراه مسبقًا يُتخطّى.
create or replace function public.v2_econ_cancel_open_offers(p_mode text default 'young', p_apply boolean default false) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare o v2_trade_offers; ids bigint[]; i bigint; canc int := 0; skip int := 0; esc jsonb := '{}'::jsonb; cand int; cand_esc jsonb;
begin
  if p_mode not in ('young','all') then raise exception 'BAD_MODE'; end if;
  select coalesce(array_agg(t.id order by t.id), '{}') into ids from v2_trade_offers t where t.status = 'open' and (p_mode = 'all' or v2_guard_young(t.seller) is not null);
  cand := coalesce(array_length(ids, 1), 0);
  select coalesce(jsonb_object_agg(res, n), '{}') into cand_esc from (select res, sum(n) n from v2_trade_offers where id = any(ids) group by res) z;
  if not p_apply then return jsonb_build_object('mode', p_mode, 'applied', false, 'candidates', cand, 'escrow', cand_esc); end if;
  foreach i in array ids loop
    select * into o from v2_trade_offers where id = i for update;
    if not found or o.status <> 'open' then skip := skip + 1; continue; end if;
    update empire_resources set amount = amount + o.n where empire_id = o.seller and res_code = o.res;
    if not found then raise exception 'ESCROW_RETURN_FAILED'; end if;
    update v2_trade_offers set status = 'cancelled', closed_at = now() where id = o.id;
    insert into v2_guard_flow (kind, party, res, n) values ('admin_cancel', o.seller, o.res, o.n);
    canc := canc + 1; esc := jsonb_set(esc, array[o.res], to_jsonb(coalesce((esc->>o.res)::numeric, 0) + o.n));
  end loop;
  return jsonb_build_object('mode', p_mode, 'applied', true, 'candidates', cand, 'cancelled', canc, 'skipped_already_closed', skip, 'escrow_returned', esc);
end $$;
revoke all on function public.v2_econ_cancel_open_offers(text,boolean) from public, anon, authenticated;
grant execute on function public.v2_econ_cancel_open_offers(text,boolean) to service_role;

-- ===== إعادة تسمية النوى (مرة واحدة) =====
do $$ begin
  if to_regprocedure('public.v2_trade_post_core(text,bigint,bigint)') is null then alter function public.v2_trade_post(text,bigint,bigint) rename to v2_trade_post_core; end if;
  if to_regprocedure('public.v2_trade_buy_core(bigint)') is null then alter function public.v2_trade_buy(bigint) rename to v2_trade_buy_core; end if;
  if to_regprocedure('public.v2_aid_send_core(uuid,text,bigint)') is null then alter function public.v2_aid_send(uuid,text,bigint) rename to v2_aid_send_core; end if;
end $$;
revoke all on function public.v2_trade_post_core(text,bigint,bigint), public.v2_trade_buy_core(bigint), public.v2_aid_send_core(uuid,text,bigint) from public, anon, authenticated, service_role;

create or replace function public.v2_trade_post(p_res text, p_n bigint, p_price bigint) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare eid uuid := v2_my_empire(); bal numeric; val numeric; r jsonb; tr boolean := v2_num('v2.guard_trade_on',0) = 1; pr boolean := v2_num('v2.guard_price_on',0) = 1;
        lk boolean := v2_num('v2.guard_starter_lock_on',0) = 1; rl boolean := v2_num('v2.guard_relay_on',0) = 1;
begin
  if not (tr or pr or lk or rl) or eid is null or p_res not in ('food','wood','stone','iron') or p_n < 1 or p_price < 1 then return v2_trade_post_core(p_res, p_n, p_price); end if;
  perform v2_guard_lock(eid, eid);
  val := greatest(p_n * v2_guard_ref(p_res), p_price) / 2;
  perform v2_settle_at(eid, now());
  select amount into bal from empire_resources where empire_id = eid and res_code = p_res;
  if pr and not v2_guard_price_ok(p_res, p_n, p_price) then raise exception 'GUARD_PRICE_BAND'; end if;
  if tr and v2_guard_young(eid) is not null then
    perform v2_guard_cap(eid, val);
    if p_n > floor(coalesce(bal,0) * v2_num('v2.guard_young_offer_pct',0.3)) then raise exception 'GUARD_OFFER_SIZE'; end if;
  end if;
  if lk and p_res = 'iron' and coalesce(bal,0) - p_n < v2_guard_locked_iron(eid) then raise exception 'GUARD_STARTER_LOCK'; end if;
  if rl then perform v2_guard_relay(eid, val); end if;
  r := v2_trade_post_core(p_res, p_n, p_price);
  insert into v2_guard_flow (kind, party, res, n, cap_val, out_val) values ('trade_post', eid, p_res, p_n, val, val);
  return r;
end $$;

create or replace function public.v2_trade_buy(p_id bigint) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare eid uuid := v2_my_empire(); o v2_trade_offers; val numeric; r jsonb; tr boolean := v2_num('v2.guard_trade_on',0) = 1; pr boolean := v2_num('v2.guard_price_on',0) = 1;
        rl boolean := v2_num('v2.guard_relay_on',0) = 1; s_y boolean; b_y boolean;
begin
  if not (tr or pr or rl) or eid is null then return v2_trade_buy_core(p_id); end if;
  select * into o from v2_trade_offers where id = p_id and status = 'open';
  if not found or o.seller = eid then return v2_trade_buy_core(p_id); end if;
  perform v2_guard_lock(eid, o.seller);
  select * into o from v2_trade_offers where id = p_id and status = 'open';
  if not found then return v2_trade_buy_core(p_id); end if;
  val := greatest(o.n * v2_guard_ref(o.res), o.price_gold) / 2;
  if pr and not v2_guard_price_ok(o.res, o.n, o.price_gold) then raise exception 'GUARD_PRICE_BAND'; end if;
  if tr and v2_guard_young(eid) is not null then perform v2_guard_cap(eid, val); end if;
  if rl then perform v2_guard_relay(eid, val); end if;
  b_y := v2_guard_young(eid) is not null or v2_guard_taint(eid) >= v2_num('v2.guard_relay_min',1500);
  s_y := v2_guard_young(o.seller) is not null or v2_guard_taint(o.seller) >= v2_num('v2.guard_relay_min',1500);
  r := v2_trade_buy_core(p_id);
  insert into v2_guard_flow (kind, party, peer, res, n, cap_val, out_val, in_val, cp_young) values
    ('trade_buy', eid, o.seller, o.res, o.n, val, val, val, s_y),
    ('trade_sell', o.seller, eid, o.res, o.n, 0, 0, val, b_y);
  return r;
end $$;

create or replace function public.v2_aid_send(p_to uuid, p_res text, p_n bigint) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare eid uuid := v2_my_empire(); bal numeric; val numeric; r jsonb; ad boolean := v2_num('v2.guard_aid_on',0) = 1; lk boolean := v2_num('v2.guard_starter_lock_on',0) = 1;
        rl boolean := v2_num('v2.guard_relay_on',0) = 1; s_y boolean; b_y boolean;
begin
  if not (ad or lk or rl) or eid is null or p_to is null or p_to = eid or p_res not in ('food','wood','stone','iron') or p_n < 1 then return v2_aid_send_core(p_to, p_res, p_n); end if;
  perform v2_guard_lock(eid, p_to);
  val := p_n * v2_guard_ref(p_res) / 2;
  perform v2_settle_at(eid, now());
  select amount into bal from empire_resources where empire_id = eid and res_code = p_res;
  if ad then perform v2_guard_cap(eid, val); perform v2_guard_cap(p_to, val); end if;
  if lk and p_res = 'iron' and coalesce(bal,0) - p_n < v2_guard_locked_iron(eid) then raise exception 'GUARD_STARTER_LOCK'; end if;
  if rl then perform v2_guard_relay(eid, val); end if;
  s_y := v2_guard_young(eid) is not null or v2_guard_taint(eid) >= v2_num('v2.guard_relay_min',1500);
  r := v2_aid_send_core(p_to, p_res, p_n);
  insert into v2_guard_flow (kind, party, peer, res, n, cap_val, out_val) values ('aid_out', eid, p_to, p_res, p_n, val, val);
  insert into v2_guard_flow (kind, party, peer, res, n, cap_val, in_val, cp_young) values ('aid_in', p_to, eid, p_res, p_n, val, val, s_y);
  return r;
end $$;
revoke all on function public.v2_trade_post(text,bigint,bigint), public.v2_trade_buy(bigint), public.v2_aid_send(uuid,text,bigint) from public, anon;
grant execute on function public.v2_trade_post(text,bigint,bigint), public.v2_trade_buy(bigint), public.v2_aid_send(uuid,text,bigint) to authenticated, service_role;
commit;
```
## rollback 0141
`EMPIRE-X-iPhone/supabase/rollback/rollback_0141.sql`  
SHA-256: `e8cd59513be150e03b208d112b81279249780b20f58c31e4951464ae59eb9bcd`
```sql
-- تراجع 0141: يعيد v2_trade_post/v2_trade_buy/v2_aid_send الأصلية، ويزيل الأعلام والمساعدات والرسائل. صارم: أي فشل يُلغي المعاملة.
-- v2_guard_flow (سجل إلحاقي) تبقى عمدًا: إعادة التطبيق تستأنف السقوف دون «تصفير» تاريخ التدفقات. إزالتها يدويًا بقرار المالك.
begin;
drop function if exists public.v2_trade_post(text,bigint,bigint);
drop function if exists public.v2_trade_buy(bigint);
drop function if exists public.v2_aid_send(uuid,text,bigint);
do $$ begin
  if to_regprocedure('public.v2_trade_post_core(text,bigint,bigint)') is null or to_regprocedure('public.v2_trade_buy_core(bigint)') is null or to_regprocedure('public.v2_aid_send_core(uuid,text,bigint)') is null
  then raise exception 'rollback_0141: core function missing'; end if;
  alter function public.v2_trade_post_core(text,bigint,bigint) rename to v2_trade_post;
  alter function public.v2_trade_buy_core(bigint) rename to v2_trade_buy;
  alter function public.v2_aid_send_core(uuid,text,bigint) rename to v2_aid_send;
end $$;
revoke all on function public.v2_trade_post(text,bigint,bigint), public.v2_trade_buy(bigint), public.v2_aid_send(uuid,text,bigint) from public, anon;
grant execute on function public.v2_trade_post(text,bigint,bigint), public.v2_trade_buy(bigint), public.v2_aid_send(uuid,text,bigint) to authenticated, service_role;
drop function if exists public.v2_econ_cancel_open_offers(text,boolean);
drop function if exists public.v2_guard_price_ok(text,bigint,bigint);
drop function if exists public.v2_guard_ref_price(text);
drop function if exists public.v2_guard_locked_iron(uuid);
drop function if exists public.v2_guard_relay(uuid,numeric);
drop function if exists public.v2_guard_taint(uuid);
drop function if exists public.v2_guard_cap(uuid,numeric);
drop function if exists public.v2_guard_lock(uuid,uuid);
drop function if exists public.v2_guard_young(uuid);
drop function if exists public.v2_guard_ref(text);
drop table if exists public.v2_guard_msgs;
-- v2_guard_flow_ro (دالة المشغّل الإلحاقي) تبقى مع الجدول.
delete from public.game_settings where key like 'v2.guard\_%' and key not like 'v2.guard\_ally\_cooldown%';  -- أعلام التبريد تخص 0140
delete from public.game_settings where key = 'v2.young_days' and to_regprocedure('public.v2_attack_core(uuid,jsonb,text)') is null;
commit;
```
## مصالحة الاستعادة
`docs/v2/tools/econ_restore_reconcile.sql`  
SHA-256: `2f607c2cdeb6265288a32c39fc8fc86ee824a8d068eab145a3b12dce3ed9add7`
```sql
-- مصالحة سجل المكافآت بعد أي استعادة (0140/0141). محلي/يدوي: يُشغَّل بـ psql على القاعدة المستعادة بعد موافقة المالك. لا يحذف شيئًا ولا يمنح موارد ولا يحرم لاعبًا أبدًا.
-- قاعدة الأدلة: رصيد الحديد فوق 25000 وحده ليس دليلًا على استلام الحزمة ولا يؤدي أبدًا إلى وسم/حرمان. الحالات غير المؤكدة تُسجَّل فقط للمراجعة اليدوية (جدول v2_restore_review + تقرير)
--   بلا وسم starter_granted_at وبلا أي عقوبة. الوسم (منع إعادة المنح) يتم فقط بدليل قوي: صف في الدفتر الخارجي CSV أو الداخلي، أو إمبراطورية أقدم من نافذة الحزمة (لن تستلمها أصلًا).
-- الاستخدام (psql 16):
--   تركيب دفتر المكافآت الإلحاقي + المشغّل (مرة واحدة):  psql -v mode=install -f econ_restore_reconcile.sql
--   تصدير الدفتر خارج القاعدة (دوري، ثم sha256sum للملف): psql -q -v mode=export -f econ_restore_reconcile.sql > /safe/ledger.csv
--   معاينة المصالحة (افتراضي، لا تغيير):                   psql [-v ledger_csv=1 < /safe/ledger.csv] -f econ_restore_reconcile.sql   # الدفتر الخارجي عبر stdin
--   تطبيق المصالحة:                                       psql -v apply=1 [-v ledger_csv=1 < ledger.csv] -f econ_restore_reconcile.sql
--   تصدير قائمة المراجعة اليدوية CSV:                      psql -q -v mode=review -f econ_restore_reconcile.sql > review.csv
-- بعد المراجعة اليدوية: لإقرار منح سابق ضع الوسم يدويًا (insert into v2_econ_state(empire_id,starter_granted_at) values (...) on conflict (empire_id) do update set starter_granted_at=excluded.starter_granted_at)
--   ثم update v2_restore_review set resolved_at=now(), note='...' where empire_id=...  (الإجراء لا يفعل ذلك آليًا).
-- الإجراء يؤدي فقط إلى «وسم» الحالات القوية، ولا يغيّر أي رصيد.
\if :{?mode} \else \set mode reconcile \endif
\set ON_ERROR_STOP on

SELECT (:'mode' = 'install') AS m_install, (:'mode' = 'export') AS m_export, (:'mode' = 'review') AS m_review \gset
\if :m_install
begin;
create table if not exists public.v2_econ_state (empire_id uuid primary key references public.empires(id) on delete cascade, iron_settled_at timestamptz not null default now(), starter_granted_at timestamptz, iron_paid numeric not null default 0);
alter table public.v2_econ_state add column if not exists starter_iron_granted numeric not null default 0;   -- الممنوح فعليًا (موسوم مصالحة = 0 => لا قفل ولا حرمان)
create table if not exists public.v2_reward_ledger (id bigserial primary key, empire_id uuid not null, kind text not null, granted_at timestamptz not null, recorded_at timestamptz not null default now(), unique (empire_id, kind));
alter table public.v2_reward_ledger enable row level security; revoke all on public.v2_reward_ledger from public, anon, authenticated;
create or replace function public.v2_reward_ledger_ro() returns trigger language plpgsql as $f$ begin raise exception 'REWARD_LEDGER_APPEND_ONLY'; end $f$;
revoke all on function public.v2_reward_ledger_ro() from public, anon, authenticated;
drop trigger if exists v2_reward_ledger_ro on public.v2_reward_ledger;
create trigger v2_reward_ledger_ro before update or delete on public.v2_reward_ledger for each row execute function public.v2_reward_ledger_ro();
create or replace function public.v2_reward_ledger_fill() returns trigger language plpgsql security definer set search_path = public as $f$
begin
  if new.starter_granted_at is not null then
    insert into v2_reward_ledger (empire_id, kind, granted_at) values (new.empire_id, 'starter', new.starter_granted_at) on conflict do nothing;
  end if; return new;
end $f$;
revoke all on function public.v2_reward_ledger_fill() from public, anon, authenticated;
drop trigger if exists v2_reward_ledger_fill on public.v2_econ_state;
create trigger v2_reward_ledger_fill after insert or update of starter_granted_at on public.v2_econ_state for each row execute function public.v2_reward_ledger_fill();
insert into public.v2_reward_ledger (empire_id, kind, granted_at) select empire_id, 'starter', starter_granted_at from public.v2_econ_state where starter_granted_at is not null on conflict do nothing;
commit;
\quit
\endif
\if :m_export
\copy (select empire_id, kind, granted_at from public.v2_reward_ledger order by id) to pstdout csv header
\quit
\endif
\if :m_review
\copy (select empire_id, reason, iron, logged_at, resolved_at, note from public.v2_restore_review order by id) to pstdout csv header
\quit
\endif

-- ===== مصالحة =====
begin;
create table if not exists public.v2_econ_state (empire_id uuid primary key references public.empires(id) on delete cascade, iron_settled_at timestamptz not null default now(), starter_granted_at timestamptz, iron_paid numeric not null default 0);
alter table public.v2_econ_state add column if not exists starter_iron_granted numeric not null default 0;   -- الممنوح فعليًا (موسوم مصالحة = 0 => لا قفل ولا حرمان)
create temp table _rc_ledger (empire_id uuid, kind text, granted_at timestamptz) on commit drop;
\if :{?ledger_csv}
\copy _rc_ledger from pstdin csv header
\endif
create temp table _rc_dbl (empire_id uuid) on commit drop;
do $f$ begin if to_regclass('public.v2_reward_ledger') is not null then execute $q$insert into _rc_dbl select empire_id from public.v2_reward_ledger where kind = 'starter'$q$; end if; end $f$;
-- الأدلة القوية فقط تُوسَم: (1) في الدفتر الخارجي/الداخلي  (2) أقدم من نافذة الحزمة (لن تستلمها أصلًا)
create temp table _rc_targets on commit drop as
select e.id as empire_id,
  case when exists (select 1 from _rc_ledger l where l.empire_id = e.id and l.kind = 'starter') then 'ledger_csv'
       when exists (select 1 from _rc_dbl l where l.empire_id = e.id) then 'ledger_db'
       when now() > e.created_at + make_interval(days => coalesce((select (value #>> '{}')::numeric from public.game_settings where key = 'v2.econ_starter_days'), 14)::int) then 'older_than_window'
  end as reason,
  (select min(l.granted_at) from _rc_ledger l where l.empire_id = e.id and l.kind = 'starter') as ledger_ts
from public.empires e
left join public.v2_econ_state s on s.empire_id = e.id
where s.starter_granted_at is null;
delete from _rc_targets where reason is null;
-- غير مؤكد: حديد أعلى من حديد البداية بلا دليل قوي => مراجعة يدوية فقط (لا وسم، لا حرمان، لا تغيير رصيد)
create temp table _rc_review on commit drop as
select e.id as empire_id, 'iron_above_baseline'::text as reason, r.amount as iron
from public.empires e
join public.empire_resources r on r.empire_id = e.id and r.res_code = 'iron'
left join public.v2_econ_state s on s.empire_id = e.id
where s.starter_granted_at is null
  and r.amount > (select d.start_amount from public.resource_defs d where d.code = 'iron')
  and not exists (select 1 from _rc_targets t where t.empire_id = e.id);
\echo === معاينة: إمبراطوريات ستُوسَم بدليل قوي (لن تتلقى حزمة البداية مجددًا) حسب السبب ===
select reason, count(*) from _rc_targets group by 1 order by 1;
\echo === تقرير المراجعة اليدوية (غير مؤكد؛ لا وسم ولا عقوبة؛ تُسجَّل في v2_restore_review عند التطبيق) ===
select reason, count(*) as n, min(iron) as min_iron, max(iron) as max_iron from _rc_review group by 1;
\if :{?apply}
insert into public.v2_econ_state (empire_id, starter_granted_at)
  select empire_id, coalesce(ledger_ts, now()) from _rc_targets
  on conflict (empire_id) do update set starter_granted_at = excluded.starter_granted_at where public.v2_econ_state.starter_granted_at is null;
create table if not exists public.v2_restore_review (id bigserial primary key, empire_id uuid not null, reason text not null, iron numeric, logged_at timestamptz not null default now(), resolved_at timestamptz, note text, unique (empire_id, reason));
alter table public.v2_restore_review enable row level security; revoke all on public.v2_restore_review from public, anon, authenticated;
insert into public.v2_restore_review (empire_id, reason, iron) select empire_id, reason, iron from _rc_review on conflict (empire_id, reason) do nothing;
\echo === تم التطبيق (وُسمت الأدلة القوية فقط؛ وسُجّلت الحالات غير المؤكدة للمراجعة اليدوية دون أي أثر على اللاعبين) ===
commit;
\else
\echo === معاينة فقط: لم يتغيّر شيء (أضف -v apply=1 للتطبيق) ===
rollback;
\endif
```
