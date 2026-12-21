# نصوص 0140 و0141 و0142 والتراجع والمصالحة — كاملة (مُولَّدة آليًا)

> كلها مسودات محلية غير مطبّقة. لا تطبيق على Staging/Production دون موافقة صريحة مستقلة لكل ترحيل وبأعلام مغلقة. الترتيب: 0140 ← تحقق ← 0141 ← تحقق ← 0142. التراجع بعكس الترتيب.

## البصمات الكاملة SHA-256

- `EMPIRE-X-iPhone/supabase/migrations/0140_v2_econ_closure_DRAFT.sql` — `a00a8ac4caab5857c20fdc182060c07efda93394bc8bb485780664433c8f6164`
- `EMPIRE-X-iPhone/supabase/rollback/rollback_0140.sql` — `358fda084362d088d6caa1dbe8d28a8d51fb2553465d6b260f458d5a6b1f7561`
- `EMPIRE-X-iPhone/supabase/migrations/0141_v2_econ_exploit_guard_DRAFT.sql` — `fd1a823aeb73ec90b4fd001a5f77c02954e3947a444ffbe7f58e70ec0089921d`
- `EMPIRE-X-iPhone/supabase/rollback/rollback_0141.sql` — `e8cd59513be150e03b208d112b81279249780b20f58c31e4951464ae59eb9bcd`
- `EMPIRE-X-iPhone/supabase/migrations/0142_v2_security_hardening_DRAFT.sql` — `0c1124d37dfc60a527c28dad02ac0add65db99235be1fd51526ebeabadfb8e13`
- `EMPIRE-X-iPhone/supabase/rollback/rollback_0142.sql` — `2c7471da69b5c8d0ba7792b0af43a4972cb1427948f01b348af7b858828fdb1f`
- `docs/v2/tools/econ_restore_reconcile.sql` — `2f607c2cdeb6265288a32c39fc8fc86ee824a8d068eab145a3b12dce3ed9add7`

## 0140 (ترحيل)
`EMPIRE-X-iPhone/supabase/migrations/0140_v2_econ_closure_DRAFT.sql`  
SHA-256: `a00a8ac4caab5857c20fdc182060c07efda93394bc8bb485780664433c8f6164`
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
 ('v2.guard_ally_cooldown_on','0'),('v2.guard_ally_cooldown_h','72'),
 ('v2.econ_repeat_cd_on','0'),('v2.econ_repeat_cd_h','48')   -- [جولة 4] تبريد تكرار استهداف نفس المدافع من نفس المهاجم (علم مغلق افتراضيًا)   -- تبريد الهجوم على أعضاء تحالف سابقين (خيانة الحلفاء)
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
  -- [جولة 4] تبريد تكرار الاستهداف: نفس المهاجم لا يضرب نفس المدافع قبل H ساعة من آخر هجوم ناجح عليه (يحدّ نهب الحسابات المتعددة المتكرر دون منع الحرب مع الآخرين)
  if v2_num('v2.econ_repeat_cd_on',0) = 1 and eid is not null and p_target is not null and p_target <> eid
     and not (uid is not null and p_idem is not null and exists (select 1 from v2_idem where user_id = uid and fn = 'attack' and key = p_idem)) then
    perform 1 from empire_state where empire_id in (eid, p_target) order by empire_id for update;   -- تسلسل الطلبات المتزامنة (نفس ترتيب النواة)
    if exists (select 1 from v2_battles b where b.attacker = eid and b.defender = p_target and b.win
               and b.at > now() - make_interval(hours => v2_num('v2.econ_repeat_cd_h',48)::int)) then raise exception 'TARGET_REPEAT_COOLDOWN'; end if;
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

## rollback_0140
`EMPIRE-X-iPhone/supabase/rollback/rollback_0140.sql`  
SHA-256: `358fda084362d088d6caa1dbe8d28a8d51fb2553465d6b260f458d5a6b1f7561`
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
delete from public.game_settings where key in ('v2.econ_defeat_cap_on','v2.econ_defeat_cap_n','v2.econ_defeat_cap_h','v2.econ_iron_on','v2.econ_iron_exempt_days','v2.econ_iron_tiers','v2.econ_starter_on','v2.econ_starter_iron','v2.econ_starter_days','v2.econ_young_target_on','v2.guard_ally_cooldown_on','v2.guard_ally_cooldown_h','v2.econ_repeat_cd_on','v2.econ_repeat_cd_h');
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

## rollback_0141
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

## 0142 (ترحيل أمني)
`EMPIRE-X-iPhone/supabase/migrations/0142_v2_security_hardening_DRAFT.sql`  
SHA-256: `0c1124d37dfc60a527c28dad02ac0add65db99235be1fd51526ebeabadfb8e13`
```sql
-- 0142_v2_security_hardening_DRAFT — مسودة (غير مطبّقة). لا تُطبَّق دون موافقة المالك. تُنفَّذ كمعاملة واحدة.
-- يجب تطبيقها بعد 0140 و0141 (تغليف تحديد المعدل يُتخطّى بإشعار إن لم تكونا مطبّقتين؛ أعد التطبيق بعدهما — idempotent).
-- كل الأعلام الجديدة معطّلة افتراضيًا: v2.rl_on=0, v2.sandbox_confirm_ok=0.
begin;
-- (1) anon: لا وصول لأي جدول/تسلسل (سياسة servers تستدعي is_admin() المسحوبة من anon أصلًا فالقراءة كانت تفشل) — على Staging تمنح الصلاحيات الافتراضية anon=SELECT على الجداول (RLS تحجبها، لكنها طبقة دفاع ناقصة)
do $$ declare r record; begin
  for r in select c.oid::regclass as t, c.relkind k from pg_class c where c.relnamespace='public'::regnamespace and c.relkind in ('r','p','v','m','S') loop
    if r.k='S' then execute format('revoke all on sequence %s from anon', r.t);
    else execute format('revoke all on table %s from anon', r.t); end if;
  end loop;
end $$;
-- (2) صلاحيات افتراضية للكائنات المستقبلية التي ينشئها postgres
alter default privileges for role postgres in schema public revoke all on tables from anon;
alter default privileges for role postgres in schema public revoke all on sequences from anon;
alter default privileges for role postgres in schema public revoke all on functions from anon;
-- (3) الدوال: لا تنفيذ لـanon إلا game_status
do $$ declare r record; begin
  for r in select p.oid::regprocedure f from pg_proc p where p.pronamespace='public'::regnamespace and p.prokind='f' and p.proname<>'game_status' loop
    execute format('revoke execute on function %s from anon, public', r.f); end loop; end $$;
-- (3ب) النوى الداخلية (*_core): service_role كان يحتفظ بالتنفيذ على v2_attack_core وv2_settle_core و_trade_stock_core — تُستدعى من دوال DEFINER فقط
do $$ declare r record; begin
  for r in select p.oid::regprocedure f from pg_proc p where p.pronamespace='public'::regnamespace and p.proname ~ '_core$' loop
    execute format('revoke all on function %s from public, anon, authenticated, service_role', r.f); end loop; end $$;
-- (4) F4: إعدادات اللوحة القديمة — قائمة مفاتيح معتمدة بحدود مستقلة لكل مفتاح، سبب إلزامي، تدقيق غير قابل للتعديل
insert into public.v2_setting_bounds (key, lo, hi, grp, note) values
 ('stock_daily_vol',10000,5000000,'legacy',null),('stock_max_hold',100,50000,'legacy',null),('stock_max_qty',1,5000,'legacy',null),('stock_slip',0.005,0.2,'legacy',null),
 ('stock_halt',0.1,0.9,'legacy',null),('perf_step',0.01,0.15,'legacy',null),('stock_min_hold_sec',0,3600,'legacy',null),('stock_refresh_sec',60,3600,'legacy',null),
 ('stock_depth',1000,10000000,'legacy',null),('first_save_res_max',1000,50000,'legacy',null),('res_max_hourly',1,1000000,'legacy',null),('res_burst',1,1000000,'legacy',null),
 ('dia_free_daily',0,100000,'legacy',null),('max_state_bytes',100000,10000000,'legacy',null),('max_clock_skew_sec',10,86400,'legacy',null),
 ('gift_cap_each',0,100000,'legacy',null),('gift_cap_daily',0,500000,'legacy',null),('gift_min_age_hours',0,720,'legacy',null),('msg_rate_10s',1,100,'legacy',null),
 ('notify_marketing_weekly',0,14,'legacy',null),('notify_player_daily',0,50,'legacy',null),('offer_hours',1,168,'legacy',null),
 ('admin_balance_max',0,1000000,'legacy',null),('admin_rate_sensitive_hour',1,1000,'legacy',null),
 ('v2.rl_on',0,1,'security','تحديد معدل RPC الاقتصاد (0=معطّل)'),('v2.rl_max_attack',1,1000,'security',null),('v2.rl_max_trade_post',1,1000,'security',null),('v2.rl_max_trade_buy',1,1000,'security',null),
 ('v2.rl_max_aid_send',1,1000,'security',null),('v2.rl_max_purchase_start',1,1000,'security',null),('v2.rl_max_purchase_confirm',1,1000,'security',null),('v2.rl_max_gems_speedup',1,1000,'security',null),('v2.rl_max_treaty',1,1000,'security',null)
 on conflict (key) do nothing;
-- مفاتيح غير مدرجة عمدًا (لا تُعدَّل من أي لوحة): econ_enforce_shares, admin_require_mfa, legacy_admin_flag, last_backup_at, v2.sandbox_payments, v2.real_payments, v2.sandbox_confirm_ok
insert into public.game_settings (key, value) values ('v2.rl_on','0'),('v2.sandbox_confirm_ok','0'),('v2.rl_max_attack','20'),('v2.rl_max_trade_post','30'),('v2.rl_max_trade_buy','30'),('v2.rl_max_aid_send','30'),
 ('v2.rl_max_purchase_start','10'),('v2.rl_max_purchase_confirm','20'),('v2.rl_max_gems_speedup','20'),('v2.rl_max_treaty','20') on conflict (key) do nothing;
-- النسخة ذات الوسيطين لم تعد تعدّل شيئًا (تفشل بوضوح لأي عميل قديم)
CREATE OR REPLACE FUNCTION public.admin_set_setting(p_key text, p_value jsonb) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','pg_temp' AS $f$
begin perform public.admin_guard(); raise exception 'REASON_REQUIRED'; end $f$;
CREATE OR REPLACE FUNCTION public.admin_set_setting(p_key text, p_value jsonb, p_reason text) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','pg_temp' AS $f$
declare v numeric; b public.v2_setting_bounds; old jsonb; why text;
begin perform public.admin_guard(); why := public._admin_reason(p_reason);
  select * into b from public.v2_setting_bounds where key = p_key; if not found then raise exception 'KEY_NOT_ALLOWED'; end if;
  select value into old from public.game_settings where key = p_key; if old is null then raise exception 'UNKNOWN_SETTING'; end if;
  if jsonb_typeof(p_value) is distinct from 'number' then raise exception 'BAD_VALUE'; end if;
  v := (p_value#>>'{}')::numeric;
  if v is null or v = 'NaN'::numeric or v < b.lo or v > b.hi then raise exception 'OUT_OF_RANGE:%..%', b.lo, b.hi; end if;
  update public.game_settings set value = to_jsonb(v) where key = p_key;
  perform public._admin_audit('legacy.setting.set','setting',p_key,old,to_jsonb(v),why);
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'set_setting',jsonb_build_object('key',p_key,'before',old,'after',to_jsonb(v),'reason',why));
end $f$;
-- قراءة للوحة القديمة: القيمة + الحدود + هل هي قابلة للتعديل
CREATE OR REPLACE FUNCTION public.admin_settings_bounded() RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public','pg_temp' AS $f$
begin perform public.admin_guard();
 return coalesce((select jsonb_agg(jsonb_build_object('key',g.key,'value',g.value,'lo',b.lo,'hi',b.hi,'editable',b.key is not null) order by g.key) from public.game_settings g left join public.v2_setting_bounds b on b.key=g.key),'[]'); end $f$;
revoke all on function public.admin_set_setting(text,jsonb), public.admin_set_setting(text,jsonb,text), public.admin_settings_bounded() from public, anon;
grant execute on function public.admin_set_setting(text,jsonb), public.admin_set_setting(text,jsonb,text), public.admin_settings_bounded() to authenticated;

-- (5) F2: التأكيد الذاتي بإيصال العميل — Sandbox فقط + اشتراك صريح (v2.sandbox_confirm_ok=1 لا يُعدَّل من أي لوحة)، قائمة بيضاء لمفاتيح المنح، إيصالات غير قابلة للتخمين
create or replace function public.v2_grant_ok(p_grants jsonb) returns boolean language sql immutable set search_path to 'public' as $f$
 select p_grants is not null and jsonb_typeof(p_grants)='object' and not exists (
  select 1 from jsonb_each(p_grants) e where not (
   (e.key in ('skin','pass') and jsonb_typeof(e.value)='string' and length(e.value#>>'{}') between 1 and 40)
   or (e.key in ('vip_days','royal_days','advisor_days') and jsonb_typeof(e.value)='number' and (e.value#>>'{}')::numeric between 1 and 365)
   or (e.key='gems' and jsonb_typeof(e.value)='number' and (e.value#>>'{}')::numeric between 1 and 100000)
   or (e.key='speedup_min' and jsonb_typeof(e.value)='number' and (e.value#>>'{}')::numeric between 1 and 1440))) $f$;
create or replace function public.v2_shop_defs_chk() returns trigger language plpgsql set search_path to 'public' as $f$
begin if not public.v2_grant_ok(new.grants) then raise exception 'GRANT_KEY_FORBIDDEN'; end if; return new; end $f$;
drop trigger if exists v2_shop_defs_chk on public.v2_shop_defs;
create trigger v2_shop_defs_chk before insert or update of grants on public.v2_shop_defs for each row execute function public.v2_shop_defs_chk();
create or replace function public.v2_purchases_receipt() returns trigger language plpgsql set search_path to 'public' as $f$
begin new.receipt := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''); return new; end $f$;
drop trigger if exists v2_purchases_receipt on public.v2_purchases;
create trigger v2_purchases_receipt before insert on public.v2_purchases for each row execute function public.v2_purchases_receipt();

-- (6) تحديد معدل: نافذة منزلقة لكل (مستخدم، دلو). معطّل افتراضيًا (v2.rl_on=0). الطلبات الفاشلة تُعاد معاملتها فلا تُحتسب (حدّ صريح).
create table if not exists public.v2_rl_hits (user_id uuid not null, bucket text not null, ts timestamptz not null default clock_timestamp());
create index if not exists v2_rl_hits_idx on public.v2_rl_hits (user_id, bucket, ts);
alter table public.v2_rl_hits enable row level security; revoke all on public.v2_rl_hits from public, anon, authenticated;
create or replace function public.v2_rl_check(p_bucket text, p_default int default 30, p_win int default 60) returns void language plpgsql security definer set search_path to 'public','pg_temp' as $f$
declare uid uuid := auth.uid(); mx int; n int;
begin if uid is null or public.v2_num('v2.rl_on',0) <> 1 then return; end if;
  mx := public.v2_num('v2.rl_max_'||p_bucket, p_default)::int;
  perform pg_advisory_xact_lock(hashtext('rl'||uid::text||p_bucket));
  delete from public.v2_rl_hits where user_id = uid and bucket = p_bucket and ts < clock_timestamp() - make_interval(secs => p_win);
  select count(*) into n from public.v2_rl_hits where user_id = uid and bucket = p_bucket;
  if n >= mx then raise exception 'RATE_LIMITED'; end if;
  insert into public.v2_rl_hits (user_id, bucket) values (uid, p_bucket); end $f$;
revoke all on function public.v2_rl_check(text,int,int) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.v2_purchase_confirm(p_id bigint, p_receipt text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
declare uid uuid := auth.uid(); r v2_purchases; d v2_shop_defs; k text; v numeric; kd text; base timestamptz; fin timestamptz; mx int := v2_num('v2.sub_max_days', 365)::int; begin
  if uid is null then raise exception 'AUTH_REQUIRED'; end if;
  if v2_num('v2.sandbox_payments',1) <> 1 or v2_num('v2.real_payments',0) <> 0 or v2_num('v2.sandbox_confirm_ok',0) <> 1 then raise exception 'PAYMENTS_DISABLED'; end if;
  perform public.v2_rl_check('purchase_confirm', 20, 60);
  select * into r from v2_purchases where id = p_id and user_id = uid for update; if not found then raise exception 'PURCHASE_NOT_FOUND'; end if;
  if r.status = 'paid' then return jsonb_build_object('ok', true, 'already', true); end if;
  if r.status <> 'pending' or r.receipt is distinct from p_receipt or p_receipt is null or r.created_at < now() - interval '30 minutes' then raise exception 'RECEIPT_INVALID'; end if;
  select * into d from v2_shop_defs where code = r.product;
  if not found or not public.v2_grant_ok(d.grants) then raise exception 'GRANT_KEY_FORBIDDEN'; end if;
  for k, v in select key, case when key in ('skin','pass') then 0 else value::numeric end from jsonb_each_text(d.grants) loop
    if k in ('skin','pass') then
      insert into v2_entitlements (empire_id, kind, code, purchase_id) values (r.empire_id, k, d.grants->>k, r.id) on conflict do nothing;
    elsif k in ('vip_days','royal_days','advisor_days') then
      kd := case k when 'vip_days' then 'vip' when 'advisor_days' then 'advisor' else 'royal' end; base := greatest(now(), coalesce((select ends_at from v2_subs where empire_id = r.empire_id and kind = kd), now()));
      fin := least(base + make_interval(days => v::int), now() + make_interval(days => mx));
      insert into v2_subs (empire_id, kind, ends_at) values (r.empire_id, kd, fin) on conflict (empire_id, kind) do update set ends_at = excluded.ends_at;
      if kd = 'vip' then perform v2_fx_put(r.empire_id, 'mod.prod_mult', v2_num('v2.vip_prod_bonus',0.05), 'sub:vip', fin); end if;
      if kd = 'royal' then perform v2_fx_put(r.empire_id, 'mod.prod_mult', v2_num('v2.royal_prod_bonus',0.10), 'sub:royal_p', fin); perform v2_fx_put(r.empire_id, 'mod.tax_mult', v2_num('v2.royal_tax_bonus',0.10), 'sub:royal_t', fin); end if;
    else update empire_resources set amount = amount + v where empire_id = r.empire_id and res_code = k; end if;
  end loop;
  update v2_purchases set status = 'paid', paid_at = now() where id = r.id; return jsonb_build_object('ok', true); end $function$;
revoke all on function public.v2_purchase_confirm(bigint,text) from public, anon; grant execute on function public.v2_purchase_confirm(bigint,text) to authenticated;

-- (7) تغليف RPC الاقتصاد الحساسة بتحديد المعدل (يتطلب 0141). النواة تُعاد تسميتها *_rl_core وتُغلق عن كل الأدوار.
do $$ declare t record; begin
 if to_regprocedure('public.v2_trade_post_core(text,bigint,bigint)') is null or to_regprocedure('public.v2_attack_core(uuid,jsonb,text)') is null then
   raise notice '0142: تغليف تحديد المعدل مُتخطّى (0140/0141 غير مطبّقتين) — أعد تطبيق 0142 بعدهما'; return; end if;
 for t in select * from (values
  ('v2_attack','uuid,jsonb,text','p_target uuid, p_troops jsonb, p_idem text','p_target, p_troops, p_idem','attack',20),
  ('v2_trade_post','text,bigint,bigint','p_res text, p_n bigint, p_price bigint','p_res, p_n, p_price','trade_post',30),
  ('v2_trade_buy','bigint','p_id bigint','p_id','trade_buy',30),
  ('v2_aid_send','uuid,text,bigint','p_to uuid, p_res text, p_n bigint','p_to, p_res, p_n','aid_send',30),
  ('v2_purchase_start','text,text','p_product text, p_idem text','p_product, p_idem','purchase_start',10),
  ('v2_gems_speedup','integer','p_gems integer','p_gems','gems_speedup',20),
  ('v2_treaty_propose','uuid','p_target uuid','p_target','treaty',20)) x(fn,types,args,call,bucket,def) loop
  if to_regprocedure(format('public.%s_rl_core(%s)',t.fn,t.types)) is null then
    execute format('alter function public.%s(%s) rename to %s_rl_core',t.fn,t.types,t.fn);
    execute format('create function public.%s(%s) returns jsonb language plpgsql security definer set search_path to public, pg_temp as $b$ begin perform public.v2_rl_check(%L,%s,60); return public.%s_rl_core(%s); end $b$',t.fn,t.args,t.bucket,t.def,t.fn,t.call);
    execute format('revoke all on function public.%s_rl_core(%s) from public, anon, authenticated, service_role',t.fn,t.types);
    execute format('revoke all on function public.%s(%s) from public, anon',t.fn,t.types);
    execute format('grant execute on function public.%s(%s) to authenticated',t.fn,t.types);
  end if;
 end loop; end $$;

create index if not exists error_log_user_ts_idx on public.error_log (user_id, created_at);
-- (8) log_error: سقف حجم السياق (4KB) + معدل: 20/دقيقة و200/ساعة و1000/يوم لكل مستخدم + سقف طول الرسالة
CREATE OR REPLACE FUNCTION public.log_error(p_msg text, p_ctx jsonb DEFAULT NULL::jsonb)
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public', 'pg_temp'
AS $function$
declare uid uuid := auth.uid();
begin
  if uid is null or p_msg is null then return; end if;
  if (select count(*) from public.error_log where user_id=uid and created_at>now()-interval '1 minute')>=20 then return; end if;
  if (select count(*) from public.error_log where user_id=uid and created_at>now()-interval '1 hour')>=200 then return; end if;
  if (select count(*) from public.error_log where user_id=uid and created_at>now()-interval '1 day')>=1000 then return; end if;
  if p_ctx is not null and pg_column_size(p_ctx)>4096 then p_ctx:=jsonb_build_object('truncated',true); end if;
  insert into public.error_log(user_id,message,context) values(uid,left(p_msg,500),p_ctx);
end $function$;
revoke all on function public.log_error(text,jsonb) from public, anon; grant execute on function public.log_error(text,jsonb) to authenticated;
commit;

```

## rollback_0142
`EMPIRE-X-iPhone/supabase/rollback/rollback_0142.sql`  
SHA-256: `2c7471da69b5c8d0ba7792b0af43a4972cb1427948f01b348af7b858828fdb1f`
```sql
-- rollback_0142 — مسودة (غير مطبّقة). لا تُطبَّق دون موافقة المالك. تُنفَّذ كمعاملة واحدة. يجب تنفيذه قبل rollback_0141 وrollback_0140.
begin;
-- (أ) إزالة تغليف تحديد المعدل وإعادة الأسماء الأصلية
do $$ declare t record; begin
 for t in select * from (values ('v2_attack','uuid,jsonb,text'),('v2_trade_post','text,bigint,bigint'),('v2_trade_buy','bigint'),('v2_aid_send','uuid,text,bigint'),('v2_purchase_start','text,text'),('v2_gems_speedup','integer'),('v2_treaty_propose','uuid')) x(fn,types) loop
  if to_regprocedure(format('public.%s_rl_core(%s)',t.fn,t.types)) is not null then
    execute format('drop function public.%s(%s)',t.fn,t.types);
    execute format('alter function public.%s_rl_core(%s) rename to %s',t.fn,t.types,t.fn);
    execute format('revoke all on function public.%s(%s) from public, anon',t.fn,t.types);
    execute format('grant execute on function public.%s(%s) to authenticated',t.fn,t.types);
  end if; end loop; end $$;
-- (ب) إزالة المحفزات والدوال المساعدة (جدول v2_rl_hits والإعدادات تبقى — بلا أثر والأعلام معطّلة)
drop trigger if exists v2_shop_defs_chk on public.v2_shop_defs; drop trigger if exists v2_purchases_receipt on public.v2_purchases;
drop function if exists public.v2_shop_defs_chk(); drop function if exists public.v2_purchases_receipt(); drop function if exists public.v2_grant_ok(jsonb);
-- (ج) إعدادات اللوحة القديمة: إعادة النسخة السابقة من admin_set_setting(2 args) ؛ حذف الجديدة
drop function if exists public.admin_set_setting(text,jsonb,text); drop function if exists public.admin_settings_bounded(); drop function if exists public.v2_rl_check(text,int,int);
CREATE OR REPLACE FUNCTION public.admin_set_setting(p_key text, p_value jsonb) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','pg_temp' AS $f$
declare v numeric; lo numeric; hi numeric; old jsonb;
begin perform public.admin_guard();
  select value into old from public.game_settings where key=p_key;
  if old is null then raise exception 'UNKNOWN_SETTING'; end if;
  begin v:=(p_value#>>'{}')::numeric; exception when others then raise exception 'BAD_VALUE'; end;
  select b[1],b[2] into lo,hi from (select case p_key
    when 'stock_daily_vol' then array[10000,5000000] when 'stock_max_hold' then array[100,50000] when 'stock_max_qty' then array[1,5000]
    when 'stock_slip' then array[0.005,0.2] when 'stock_halt' then array[0.1,0.9] when 'perf_step' then array[0.01,0.15]
    when 'stock_min_hold_sec' then array[0,3600] when 'stock_refresh_sec' then array[60,3600] when 'first_save_res_max' then array[1000,50000]
    when 'econ_enforce_shares' then array[0,1] when 'res_max_hourly' then array[1,1000000] when 'res_burst' then array[1,1000000]
    when 'dia_free_daily' then array[0,100000] when 'max_state_bytes' then array[100000,10000000] when 'max_clock_skew_sec' then array[10,86400]
    else array[0,1e12] end::numeric[] b) x;
  if v<lo or v>hi then raise exception 'OUT_OF_RANGE:%..%',lo,hi; end if;
  update public.game_settings set value=to_jsonb(v) where key=p_key;
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'set_setting',jsonb_build_object('key',p_key,'before',old,'after',to_jsonb(v)));
end $f$;
revoke all on function public.admin_set_setting(text,jsonb) from public, anon; grant execute on function public.admin_set_setting(text,jsonb) to authenticated;
-- (د) الدوال المعدَّلة تعود لتعريفاتها السابقة (قبل 0142)
CREATE OR REPLACE FUNCTION public.v2_purchase_confirm(p_id bigint, p_receipt text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare uid uuid := auth.uid(); r v2_purchases; d v2_shop_defs; k text; v numeric; kd text; base timestamptz; fin timestamptz; mx int := v2_num('v2.sub_max_days', 365)::int; begin
  select * into r from v2_purchases where id = p_id and user_id = uid for update; if not found then raise exception 'PURCHASE_NOT_FOUND'; end if;
  if r.status = 'paid' then return jsonb_build_object('ok', true, 'already', true); end if;
  if r.status <> 'pending' or r.receipt <> p_receipt or r.created_at < now() - interval '30 minutes' then raise exception 'RECEIPT_INVALID'; end if;
  select * into d from v2_shop_defs where code = r.product;
  for k, v in select key, case when key in ('skin','pass') then 0 else value::numeric end from jsonb_each_text(d.grants) loop
    if k in ('skin','pass') then
      insert into v2_entitlements (empire_id, kind, code, purchase_id) values (r.empire_id, k, d.grants->>k, r.id) on conflict do nothing;
    elsif k in ('vip_days','royal_days','advisor_days') then
      kd := case k when 'vip_days' then 'vip' when 'advisor_days' then 'advisor' else 'royal' end; base := greatest(now(), coalesce((select ends_at from v2_subs where empire_id = r.empire_id and kind = kd), now()));
      fin := least(base + make_interval(days => v::int), now() + make_interval(days => mx));
      insert into v2_subs (empire_id, kind, ends_at) values (r.empire_id, kd, fin) on conflict (empire_id, kind) do update set ends_at = excluded.ends_at;
      if kd = 'vip' then perform v2_fx_put(r.empire_id, 'mod.prod_mult', v2_num('v2.vip_prod_bonus',0.05), 'sub:vip', fin); end if;
      if kd = 'royal' then perform v2_fx_put(r.empire_id, 'mod.prod_mult', v2_num('v2.royal_prod_bonus',0.10), 'sub:royal_p', fin); perform v2_fx_put(r.empire_id, 'mod.tax_mult', v2_num('v2.royal_tax_bonus',0.10), 'sub:royal_t', fin); end if;
    else update empire_resources set amount = amount + v where empire_id = r.empire_id and res_code = k; end if;
  end loop;
  update v2_purchases set status = 'paid', paid_at = now() where id = r.id; return jsonb_build_object('ok', true); end $function$
;
CREATE OR REPLACE FUNCTION public.log_error(p_msg text, p_ctx jsonb DEFAULT NULL::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if auth.uid() is null then return; end if;
  if (select count(*) from public.error_log where user_id=auth.uid() and created_at>now()-interval '1 minute')>20 then return; end if;
  insert into public.error_log(user_id,message,context) values(auth.uid(),left(p_msg,500),p_ctx);
end $function$
;

revoke all on function public.v2_purchase_confirm(bigint,text) from public, anon; grant execute on function public.v2_purchase_confirm(bigint,text) to authenticated;
revoke all on function public.log_error(text,jsonb) from public, anon; grant execute on function public.log_error(text,jsonb) to authenticated;
-- لا تُستعاد تلقائيًا (بقرار): (1) سحب صلاحيات anon من الجداول/التسلسلات/الدوال (2) الصلاحيات الافتراضية للكائنات المستقبلية (3) فهرس error_log_user_ts_idx (4) صفوف v2_setting_bounds المضافة وجدول v2_rl_hits والمفاتيح v2.rl_* وv2.sandbox_confirm_ok.
commit;

```

## econ_restore_reconcile.sql (مصالحة الاستعادة، معاينة افتراضيًا)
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
