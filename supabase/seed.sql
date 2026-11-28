insert into public.servers(name,max_players) select 'السيرفر الأول — الشرق الأوسط',174 where not exists(select 1 from public.servers);
insert into public.servers(name,max_players) select 'السيرفر الثاني — العالم',174 where (select count(*) from public.servers)=1;
-- لتعيين أول مدير بعد تسجيل حسابك: 
-- update public.profiles set is_admin=true where id=(select id from auth.users where email='you@example.com');
