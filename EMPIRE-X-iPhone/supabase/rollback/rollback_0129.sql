begin;
delete from public.v2_proj_defs where id in ('roads','powergrid','watergrid','schools','hospitals','parks','indzone','malls','tourism','steel','metro')
  and not exists (select 1 from public.v2_projects p where p.proj = v2_proj_defs.id);
commit;
