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
