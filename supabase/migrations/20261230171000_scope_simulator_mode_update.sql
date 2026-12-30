begin;
create or replace function public.gcash_simulation_mode(p_enabled boolean default null)
returns boolean language plpgsql security definer set search_path = pg_catalog as $$
begin
 if p_enabled is not null then
   if public.current_user_role() is distinct from 'super_admin' or auth.uid() is null then
     raise insufficient_privilege;
   end if;
   perform pg_advisory_xact_lock(314521778);
   update swiftpress_sim.settings set enabled=p_enabled, changed_by=auth.uid(), changed_at=now() where singleton is true;
 end if;
 return (select enabled from swiftpress_sim.settings);
end $$;
commit;
