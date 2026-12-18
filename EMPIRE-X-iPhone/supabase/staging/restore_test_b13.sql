-- اختبار استعادة معزول: ينشئ مخطط restore_test_b13 فقط، ولا يلمس public ولا bak_b13.
-- لا يحتوي DROP ولا DELETE ولا TRUNCATE ولا UPDATE. التنظيف لاحقًا بطلب موافقة منفصل.
create schema restore_test_b13;
revoke all on schema restore_test_b13 from public, anon, authenticated, service_role;
alter default privileges in schema restore_test_b13 revoke all on tables from anon, authenticated, service_role;

do $$
declare
  t text; r record; miss text := '';
  okt int := 0; oki int := 0; okr int := 0; okp int := 0; okg int := 0; okf int := 0; okd int := 0; okpk int := 0; okc int := 0; okfk int := 0; oktr int := 0; skfk int := 0; sktr int := 0;
  tbls text[] := array['alliance_members','alliances','blocks','chat_group_members','chat_groups','chat_sanctions','econ_ledger','friendships','gift_claims','gifts','land_cells','notifications','offers','purchases','reports','server_players','ticket_messages','v2_agreements','v2_alliance_chat','v2_alliance_members','v2_alliances','v2_entitlements','v2_event_claims','v2_exchange_day','v2_exchange_log','v2_intel_reports','v2_joint','v2_notif_hidden','v2_ops','v2_org_members','v2_org_motions','v2_org_votes','v2_purchases','v2_rel','v2_sanctions','v2_season_awards','v2_shop_defs','v2_sport_log','v2_subs','v2_threats','v2_trade_offers','v2_train_queue','v2_treaties','v2_wev_resp','world_events','empire_resources','game_settings','building_defs'];
  fns text[] := array['player_ticket_close','player_ticket_create2','player_ticket_reopen','v2_advisor_report','v2_attack','v2_defeat_count','v2_defeat_shield','v2_exch_price','v2_exchange','v2_exchange_quote','v2_explain','v2_notif_cat_of','v2_notif_count','v2_notif_delete','v2_notif_prefs','v2_notifications','v2_notify_cat','v2_protection_state','v2_purchase_confirm','v2_purchase_restore','v2_purchase_start','v2_same_device','v2_shop_list','v2_snapshot','v2_targets','v2_trg_battle_notify','v2_trg_build_notify','v2_trg_rsch_notify','v2_trg_trade_notify','v2_trg_treaty_notify'];
begin
  foreach t in array tbls loop
    begin
      -- الجدول من النسخة الاحتياطية
      execute format('create table restore_test_b13.%I (like public.%I including defaults including constraints including indexes)', 'x_'||t, t);
      execute format('insert into restore_test_b13.%I select * from bak_b13.%I', 'x_'||t, 'd_'||t);
      okt := okt + 1;
      -- الفهارس غير الفريدة
      for r in select indexdef from bak_b13.cat_indexes where tablename = t and indexdef not ilike '%unique%' loop
        begin
          execute regexp_replace(replace(r.indexdef, 'public.'||t, 'restore_test_b13.x_'||t), 'INDEX \S+', 'INDEX rt_'||md5(r.indexdef));
          oki := oki + 1;
        exception when others then miss := miss||' idx:'||t||':'||sqlerrm; end;
      end loop;
      -- RLS والسياسات
      if (select relrowsecurity from bak_b13.cat_tables where relname = t) then
        execute format('alter table restore_test_b13.%I enable row level security', 'x_'||t); okr := okr + 1;
      end if;
      for r in select * from bak_b13.cat_policies where tablename = t loop
        begin
          execute format('create policy %I on restore_test_b13.%I as %s for %s to %s %s %s',
            'rt_'||r.policyname, 'x_'||t, r.permissive, r.cmd, array_to_string(r.roles, ','),
            case when r.qual is not null then 'using ('||replace(r.qual,'public.','restore_test_b13.x_')||')' else '' end,
            case when r.with_check is not null then 'with check ('||replace(r.with_check,'public.','restore_test_b13.x_')||')' else '' end);
          okp := okp + 1;
        exception when others then miss := miss||' pol:'||t||':'||sqlerrm; end;
      end loop;
      -- الصلاحيات: لا منح فعلي لأي مستخدم. فقط مقارنة ACL المسجّل في النسخة بالحي (للتوثيق)
      if (select acl from bak_b13.cat_tables where relname = t) is distinct from (select relacl::text from pg_class where oid = ('public.'||t)::regclass) then
        miss := miss||' acl_changed_since_backup:'||t;
      end if;
      okg := okg + 1;
      -- مطابقة البيانات والعدّ مع الأصل
      declare a bigint; c bigint; h1 text; h2 text; begin
        execute format('select count(*), coalesce(md5(string_agg(x::text,'''' order by x::text)),'''') from public.%I x', t) into a, h1;
        execute format('select count(*), coalesce(md5(string_agg(x::text,'''' order by x::text)),'''') from restore_test_b13.%I x', 'x_'||t) into c, h2;
        if a <> c or h1 <> h2 then miss := miss||' data_mismatch:'||t; else okd := okd + 1; end if;
      end;
    exception when others then miss := miss||' tbl:'||t||':'||sqlerrm; end;
  end loop;

  -- مفاتيح أساسية/قيود/أجنبية: مقارنة بالكتالوج + إعادة إنشاء FK داخل المخطط حين يكون الجدول المرجعي ضمن المجموعة
  for r in select * from bak_b13.cat_constraints where regexp_replace(tbl,'^public\.','') = any(tbls) loop
    declare tn text := regexp_replace(r.tbl,'^public\.',''); begin
      if r.def like 'PRIMARY KEY%' then okpk := okpk + 1;
      elsif r.def like 'FOREIGN KEY%' then
        declare ref text := substring(r.def from 'REFERENCES (?:public\.)?(\w+)'); begin
          if ref = any(tbls) then
            execute format('alter table restore_test_b13.%I add constraint %I %s', 'x_'||tn, 'rt_'||substr(md5(r.conname||tn),1,12), regexp_replace(r.def, 'REFERENCES (?:public\.)?(\w+)', 'REFERENCES restore_test_b13.x_\1'));
            okfk := okfk + 1;
          else skfk := skfk + 1; end if;
        exception when others then miss := miss||' fk:'||tn||'.'||r.conname||':'||sqlerrm; end;
      else okc := okc + 1; end if;
    end;
  end loop;
  -- مشغلات: التعريفات الموجودة فقط (الدوال المرتبطة تُستعاد في مرحلة الدوال)
  for r in select relname, tgname from bak_b13.cat_triggers where relname = any(tbls) loop oktr := oktr + 1; end loop;
  -- الدوال: إعادة إنشاء داخل المخطط المعزول فقط (الاسم يُستبدل لتفادي لمس public)
  foreach t in array fns loop
    for r in select def from bak_b13.cat_functions where sig like 'public.'||t||'(%' or sig like t||'(%' loop
      begin
        -- حارس أمان: لا ينفَّذ التعريف إلا إذا صار اسمه داخل المخطط المعزول، وإلا يُسجَّل خطأ ولا يُنفَّذ
        if replace(r.def, 'FUNCTION public.'||t, 'FUNCTION restore_test_b13.'||t) !~ '^CREATE OR REPLACE FUNCTION restore_test_b13\.' then
          miss := miss||' fn_guard:'||t;
        else
          execute replace(r.def, 'FUNCTION public.'||t, 'FUNCTION restore_test_b13.'||t);
          okf := okf + 1;
        end if;
      exception when others then miss := miss||' fn:'||t||':'||sqlerrm; end;
    end loop;
  end loop;

  create table restore_test_b13._result as
  select okt as tables_restored, array_length(tbls,1) as tables_expected, oki as indexes, okr as rls_tables,
         okp as policies, okg as acl_compared, okd as tables_data_identical, okpk as pks_seen, okc as other_constraints_seen, okfk as fks_restored, skfk as fks_skipped_ref_outside_set, oktr as triggers_seen, okf as functions_restored, array_length(fns,1) as functions_listed, miss as errors;
end $$;

select * from restore_test_b13._result;
