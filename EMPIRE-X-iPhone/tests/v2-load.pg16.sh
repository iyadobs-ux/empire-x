#!/bin/bash
# اختبار ضغط/تزامن: 100 لاعب افتراضي متزامنين على PG16 محلي (نسخة من قاعدة الاختبار v2t). لا Staging/Production.
set -e; export PGHOST=localhost PGPORT=${PGPORT:-5461} PGUSER=postgres; DB=v2load; DUR=${DUR:-40}
dropdb --if-exists $DB; createdb -T ${TEMPLATE:-v2t} $DB
psql -X -q -v ON_ERROR_STOP=1 -d $DB <<'SQL'
do $$ declare sv uuid; i int; u uuid; begin
 select server_id into sv from land_cells group by 1 order by count(*) desc limit 1; 
 perform v2_seed_land(sv, 90);
 for i in 1..100 loop
  u := ('00000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid;
  insert into auth.users(id,email) values (u,'load'||i||'@example.test') on conflict do nothing;
  insert into profiles(id,display_name) values (u,'load'||i) on conflict do nothing;
  perform set_config('request.jwt.claim.sub', u::text, true);
  update land_cells set reserved_by=u, reserved_until=now()+interval '1 hour' where id=(select id from land_cells where server_id=sv and owner_empire_id is null and terrain<>'water' and reserved_by is null and q%7=0 and r%7=0 and (q*q+r*r)>400 order by (q*q+r*r) desc offset i-1 limit 1);
  set local role authenticated;
  declare k int; sug jsonb; ok boolean := false; msg text; begin
   sug := (select jsonb_agg(jsonb_build_object('cell_id',id)) from (select id from land_cells where server_id=sv and reserved_by=u and reserved_until>now() limit 1) q);
   for k in 0..jsonb_array_length(sug)-1 loop
    begin
     perform v2_found_empire(sv,'دولة '||chr(1570+(i/20))||chr(1570+(i%20))||chr(1570+(i%7)),'نور'||chr(1570+(i%20)),'ملك','economic','{}','{}','{}',(sug->k->>'cell_id')::bigint,'load-found-'||lpad(i::text,6,'0')||'-'||k);
     ok := true; exit;
    exception when others then msg := sqlerrm; end;
   end loop;
   if not ok then raise exception 'found failed for % : %', i, msg; end if;
  end;
  reset role;
 end loop; end $$;
update empire_state set protection_state='ended', protection_ended_reason='time', protection_ends_at=now()-interval '1 day';
select 'empires:'||count(*) from empires where name like 'دولة %' and id in (select id from empires where created_at>now()-interval '1 hour');
SQL
cat > /tmp/load.sql <<'SQL'
\set uid 1 + (:client_id % 100)
begin;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-'||lpad(:uid::text,12,'0'), true);
set local role authenticated;
select v2_snapshot();
select v2_world_hub();
select v2_targets();
select v2_shop_list();
select v2_season_info();
commit;
SQL
psql -X -q -d $DB <<'SQL'
create table if not exists load_log(res text);
create or replace function load_w(u text) returns void language plpgsql as $f$ declare r text; begin
 perform set_config('request.jwt.claim.sub', u, true); set local role authenticated;
 begin perform v2_build_start((array['farm','lumberyard','quarry','treasury','warehouse'])[1+floor(random()*5)::int], 'ld-'||md5(random()::text||clock_timestamp()::text)); r:='ok';
 exception when others then r := sqlerrm; end; reset role; insert into load_log values (r); end $f$;
SQL
cat > /tmp/load_w.sql <<'SQL'
\set uid 1 + (:client_id % 100)
select load_w('00000000-0000-0000-0000-'||lpad(:uid::text,12,'0'));
SQL
echo "== قراءة: 100 عميل متزامن ${DUR}ث"; pgbench -n -c 100 -j 2 -T $DUR -f /tmp/load.sql $DB 2>&1 | grep -E "tps|latency|failed|transactions"
echo "== كتابة (بدء بناء بمفاتيح idempotency مختلفة، أخطاء منطقية متوقعة BUSY/موارد)"; pgbench -n -c 100 -j 2 -T $DUR -f /tmp/load_w.sql $DB 2>&1 | grep -E "tps|latency|failed|transactions"; psql -X -qtA -d $DB -c "select 'outcomes: '||res||' x'||count(*) from load_log group by res order by count(*) desc"
echo "== سلامة بعد الضغط"; psql -X -qtA -d $DB -c "select 'neg_resources:'||count(*) from empire_resources where amount<0; select 'dup_idem:'||count(*) from (select user_id,idem from v2_purchases group by 1,2 having count(*)>1) q; select 'empires:'||count(*) from empires; select 'multi_active_builds:'||count(*) from (select empire_id from build_queue where state='active' group by 1 having count(*)>1) q" 2>&1 | head
