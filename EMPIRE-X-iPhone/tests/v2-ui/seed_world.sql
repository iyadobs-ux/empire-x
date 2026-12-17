-- بيانات اصطناعية محلية فقط: 9 إمبراطوريات + تحالف يضم صاحب الحساب وحليفين
do $$ declare me uuid; sv uuid; mq int; mr int; i int; u uuid; c bigint; e uuid; al uuid; leader uuid; begin
 select id,server_id,cell_id into me,sv,c from empires order by created_at limit 1;
 select q,r into mq,mr from land_cells where id=c;
 for i in 1..9 loop
  u:=('00000000-0000-0000-0000-'||lpad((7000+i)::text,12,'0'))::uuid;
  insert into auth.users(id,email) values(u,'wm'||i||'@example.test') on conflict do nothing;
  insert into profiles(id,display_name) values(u,'wm'||i) on conflict do nothing;
  select id into c from land_cells where server_id=sv and owner_empire_id is null and terrain<>'water'
    and abs(q-mq)+abs(r-mr) between case when i<=4 then 3 else 12 end and case when i<=4 then 7 else 22 end order by (q*31+r*17+i)%13 limit 1;
  insert into empires(user_id,server_id,name,name_norm,capital,ruler_name,ruler_style,cell_id)
   values(u,sv,'دولة اختبار '||i,'wm'||i,'عاصمة '||i,'حاكم '||i,'economic',c) returning id into e;
  update land_cells set owner_empire_id=e where id=c;
  if i=1 then leader:=e; insert into v2_alliances(server_id,name,tag,owner_empire) values(sv,'حلف الاختبار','TST',e) returning id into al;
   insert into v2_alliance_members(empire_id,alliance_id,role) values(e,al,'leader'),(me,al,'member'); end if;
  if i=2 then insert into v2_alliance_members(empire_id,alliance_id,role) values(e,al,'member'); end if;
 end loop; end $$;
