begin;
update land_cells set owner_empire_id = null, reserved_by = null, reserved_until = null
 where owner_empire_id in (select id from empires where user_id = '99999999-9999-9999-9999-999999999999') or reserved_by = '99999999-9999-9999-9999-999999999999';
delete from v2_idem where user_id = '99999999-9999-9999-9999-999999999999';
delete from auth.users where id = '99999999-9999-9999-9999-999999999999';
select (select count(*) from empires where user_id='99999999-9999-9999-9999-999999999999') empires_left, (select count(*) from profiles where id='99999999-9999-9999-9999-999999999999') profiles_left, (select count(*) from land_cells where owner_empire_id is not null) owned_cells_left;
commit;
