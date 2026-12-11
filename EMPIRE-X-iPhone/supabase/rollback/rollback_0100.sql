-- تراجع 0100: يزيل كائنات v2 المنشأة حديثًا فقط. لا يلمس أي جدول/بيانات قديمة.
-- تحذير: يحذف بيانات v2 (دول/أراضٍ/مباني). نفّذه فقط على Staging أو بعد قرار المالك وبنسخة احتياطية.
begin;
drop function if exists public.v2_snapshot(), public.v2_speedup(uuid,numeric,text), public.v2_build_start(text,text), public.v2_build_cost(text,int),
  public.v2_end_protection_early(text), public.v2_can_attack(uuid,uuid), public.v2_is_protected(uuid), public.v2_my_empire(),
  public.v2_settle_at(uuid,timestamptz), public.v2_accrue(uuid,numeric,timestamptz), public.v2_cap(uuid,text),
  public.v2_found_empire(uuid,text,text,text,text,jsonb,jsonb,jsonb,bigint,text), public.v2_suggest_cells(uuid,int),
  public.v2_seed_land(uuid,int), public.v2_hex_dist(int,int,int,int), public.v2_num(text,numeric);
alter table if exists public.land_cells drop constraint if exists land_cells_owner_fk;
drop table if exists public.v2_effect_instances, public.build_queue, public.buildings, public.empire_resources, public.empire_state, public.empires,
  public.land_cells, public.building_defs, public.resource_defs, public.v2_reserved_names, public.v2_idem;
delete from public.game_settings where key like 'v2.%';
commit;
