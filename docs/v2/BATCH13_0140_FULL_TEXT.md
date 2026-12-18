# 0140 — النص الكامل (SQL + التراجع) — حرفيًا

> مسودة محلية؛ لا تُطبَّق قبل موافقة المالك. SHA-256 للترحيل: `1d83b0a0d5058167c91b1364a879c259b26495a7ddfa4b4a23fddd0a790d060d` — للتراجع: `8917a239f02b741841c1b6387d69a3c6299b541a362115d450d066ba1e7de63a`

## `supabase/migrations/0140_v2_econ_closure_DRAFT.sql`
````sql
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
 ('v2.econ_starter_on','0'),('v2.econ_starter_iron','10000'),('v2.econ_starter_days','14')
on conflict (key) do nothing;

create table if not exists public.v2_econ_state (
  empire_id uuid primary key references public.empires(id) on delete cascade,
  iron_settled_at timestamptz not null default now(),
  starter_granted_at timestamptz,
  iron_paid numeric not null default 0
);
alter table public.v2_econ_state enable row level security;
revoke all on public.v2_econ_state from public, anon, authenticated;

-- حديد الصيانة + حزمة البداية. لا أثر البتة عندما يكون العلمان 0 (لا إنشاء صفوف ولا قراءة موارد).
create or replace function public.v2_econ_settle(p_empire uuid) returns void language plpgsql security definer set search_path = public as $$
declare st v2_econ_state; born timestamptz; tot int; u numeric := 0; t jsonb; h int; start_at timestamptz; hrs int; cost numeric; have numeric; pk numeric;
begin
  if v2_num('v2.econ_iron_on',0) <> 1 and v2_num('v2.econ_starter_on',0) <> 1 then return; end if;
  select created_at into born from empires where id = p_empire; if born is null then return; end if;
  insert into v2_econ_state (empire_id) values (p_empire) on conflict do nothing;
  select * into st from v2_econ_state where empire_id = p_empire for update;
  -- حزمة البداية: مرة واحدة، خلال النافذة، بسقف سعة المخزن
  if v2_num('v2.econ_starter_on',0) = 1 and st.starter_granted_at is null then
    if now() <= born + make_interval(days => v2_num('v2.econ_starter_days',14)::int) then
      update empire_resources set amount = greatest(amount, least(v2_cap(p_empire,'iron'), amount + v2_num('v2.econ_starter_iron',10000))) where empire_id = p_empire and res_code = 'iron';
    end if;
    update v2_econ_state set starter_granted_at = now() where empire_id = p_empire;   -- تُسجَّل حتى لو انقضت النافذة (لا منح متأخر)
  end if;
  if v2_num('v2.econ_iron_on',0) = 1 then
    h := least(12, floor(extract(epoch from (now() - st.iron_settled_at)) / 3600)::int);
    if h >= 1 then
      start_at := greatest(st.iron_settled_at, born + make_interval(days => v2_num('v2.econ_iron_exempt_days',14)::int));
      hrs := greatest(0, least(h, floor(extract(epoch from (st.iron_settled_at + make_interval(hours => h) - start_at)) / 3600)::int));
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
      update v2_econ_state set iron_settled_at = st.iron_settled_at + make_interval(hours => h) where empire_id = p_empire;
    end if;
  end if;
end $$;
revoke all on function public.v2_econ_settle(uuid) from public, anon, authenticated;

-- نفس جسم v2_settle_at (0126) + استدعاء v2_econ_settle في النهاية
create or replace function public.v2_settle_at(p_empire uuid, p_now timestamptz) returns void
language plpgsql security definer set search_path = public as $$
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
create or replace function public.v2_econ_defeats_recent(p_emp uuid) returns int language sql stable security definer set search_path = public as $$
  select count(*)::int from v2_battles b where b.defender = p_emp and b.win and b.loot <> '{}'::jsonb
    and b.at > now() - make_interval(hours => v2_num('v2.econ_defeat_cap_h',72)::int) $$;
revoke all on function public.v2_econ_defeats_recent(uuid) from public, anon, authenticated;

do $$ begin
  if to_regprocedure('public.v2_attack_core(uuid,jsonb,text)') is null then
    alter function public.v2_attack(uuid,jsonb,text) rename to v2_attack_core;
  end if;
end $$;
revoke all on function public.v2_attack_core(uuid,jsonb,text) from public, anon, authenticated;

create or replace function public.v2_attack(p_target uuid, p_troops jsonb, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); eid uuid := v2_my_empire();
begin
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
````

## `supabase/rollback/rollback_0140.sql`
````sql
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
drop function if exists public.v2_econ_settle(uuid);
drop function if exists public.v2_econ_defeats_recent(uuid);
drop function if exists public.v2_attack(uuid,jsonb,text);
do $$ begin
  if to_regprocedure('public.v2_attack_core(uuid,jsonb,text)') is null then raise exception 'rollback_0140: v2_attack_core missing'; end if;
  alter function public.v2_attack_core(uuid,jsonb,text) rename to v2_attack;
end $$;
revoke all on function public.v2_attack(uuid,jsonb,text) from public, anon; grant execute on function public.v2_attack(uuid,jsonb,text) to authenticated;
-- v2_econ_state تبقى عمدًا (محمية بـRLS وبلا صلاحيات): تمنع إعادة منح حزمة البداية بعد تراجع ثم إعادة تطبيق. إزالتها يدويًا فقط بقرار المالك.
delete from public.game_settings where key in ('v2.econ_defeat_cap_on','v2.econ_defeat_cap_n','v2.econ_defeat_cap_h','v2.econ_iron_on','v2.econ_iron_exempt_days','v2.econ_iron_tiers','v2.econ_starter_on','v2.econ_starter_iron','v2.econ_starter_days');
commit;
````
