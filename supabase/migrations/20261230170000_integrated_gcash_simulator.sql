begin;
create schema swiftpress_sim;
revoke all on schema swiftpress_sim from public, anon, authenticated;
create table swiftpress_sim.settings (
 singleton boolean primary key default true check(singleton),
 enabled boolean not null default false, changed_by uuid, changed_at timestamptz default now()
);
insert into swiftpress_sim.settings default values;
alter table swiftpress_sim.settings enable row level security;
revoke all on swiftpress_sim.settings from public,anon,authenticated;

create function public.gcash_simulation_mode(p_enabled boolean default null)
returns boolean language plpgsql security definer set search_path = pg_catalog as $$
begin
 if p_enabled is not null then
   if public.current_user_role() is distinct from 'super_admin' or auth.uid() is null then
     raise insufficient_privilege;
   end if;
   perform pg_advisory_xact_lock(314521778);
   update swiftpress_sim.settings set enabled=p_enabled, changed_by=auth.uid(), changed_at=now();
 end if;
 return (select enabled from swiftpress_sim.settings);
end $$;
revoke all on function public.gcash_simulation_mode(boolean) from public,anon;
grant execute on function public.gcash_simulation_mode(boolean) to authenticated;

-- Only the authenticated server action supplies the customer identity.
-- No client-controlled amount, payment reference, branch, or order status.
create function public.settle_gcash_simulation(p_customer uuid,p_submission uuid,p_payment uuid)
returns uuid language plpgsql security definer set search_path=pg_catalog as $$
declare
 s public.order_submissions;
 p public.payments;
 ref text := 'SIM'||replace(p_payment::text,'-','');
 result jsonb;
 oid uuid;
begin
 if not public.swiftpress_is_service_role_request() or not exists(
  select 1 from public.profiles where id=p_customer and is_active and role='customer'
 ) then raise insufficient_privilege; end if;
 perform pg_advisory_xact_lock_shared(314521778);
 if public.gcash_simulation_mode() is not true then raise exception 'Simulation is disabled'; end if;
 select * into strict s from public.order_submissions where id=p_submission and customer_id=p_customer
  and order_type='registered' and guest_session_id is null for update;
 select * into strict p from public.payments where id=p_payment and submission_id=s.id
  and method='gcash_online' and provider='paymongo' and branch_id=s.branch_id for update;
 if p.status='successful' and p.metadata->>'simulation'='true' then return p.order_id; end if;
 if p.status<>'pending' or p.provider_reference is not null or p.metadata ? 'noncollectible_resolution_reference'
  or exists(select 1 from swiftpress_customer_exit.checkouts where payment_id=p.id
   and (state<>'rejected' or uncertain or checkout_id is not null))
  or not public.customer_checkout_open(s.id)
  or (p.installment_kind='balance' and not exists(select 1 from public.payments d where d.submission_id=s.id
     and d.installment_kind='deposit' and d.status='successful' and d.metadata->>'simulation'='true'))
 then raise exception 'Ineligible payment'; end if;
 update public.payments set provider_reference='cs_'||ref,
   metadata=metadata||jsonb_build_object('simulation',true,'payment_source','gcash_simulator')
 where id=p.id;
 result:=public.confirm_registered_customer_paymongo_payment(p.id,'cs_'||ref,'pay_'||ref,
   (p.amount*100)::bigint,clock_timestamp(),'evt_'||ref,false);
 oid:=(result->>'order_id')::uuid;
 if not exists(select 1 from public.orders o join public.payments t on t.order_id=o.id
  where o.id=oid and o.submission_id=s.id and o.branch_id=s.branch_id and t.id=p.id and t.status='successful'
  and t.metadata->>'simulation'='true' and not t.exceptional_receipt
  and (p.installment_kind='balance' or (o.status='confirmed' and exists(
    select 1 from public.queue_entries q where q.order_id=o.id and q.branch_id=o.branch_id))))
 then raise exception 'Order handoff incomplete'; end if;
 return oid;
end $$;
revoke all on function public.settle_gcash_simulation(uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.settle_gcash_simulation(uuid,uuid,uuid) to service_role;

grant execute on function public.gcash_simulation_mode(boolean) to swiftpress_registered_order_owner;
do $$ begin
 if has_schema_privilege('swiftpress_registered_order_owner','public','CREATE') or exists(
 select 1 from pg_auth_members where roleid='swiftpress_registered_order_owner'::regrole
 and member='postgres'::regrole and grantor='postgres'::regrole) then raise exception 'Unexpected owner grants'; end if;
end $$;
grant swiftpress_registered_order_owner to postgres with admin false,inherit false,set true granted by postgres;
grant create on schema public to swiftpress_registered_order_owner;
alter function public.settle_gcash_simulation(uuid,uuid,uuid) owner to swiftpress_registered_order_owner;
revoke create on schema public from swiftpress_registered_order_owner;
revoke swiftpress_registered_order_owner from postgres granted by postgres;

create function public.admin_transaction_page(p_page int default 0,p_branch text default '',p_status text default '',p_day date default null,p_search text default '')
returns jsonb language plpgsql stable security definer set search_path=pg_catalog as $$
begin
 if public.current_user_role() is distinct from 'super_admin' or auth.uid() is null then raise insufficient_privilege; end if;
 if p_page is null or p_page not between 0 and 100000 then raise exception 'Invalid page'; end if;
 return jsonb_build_object('branches',(select jsonb_agg(name order by name) from public.branches),
 'items',coalesce((select jsonb_agg(t) from (
 select p.id,coalesce(p.provider_reference,p.id::text) as reference,o.order_reference as code,
 coalesce(o.customer_display_name_snapshot,c.full_name,'Walk-in') as customer,b.name as branch,
 coalesce(o.service_display_name_snapshot,s.service_code::text) as service,p.status as payment,
 o.status as stage,coalesce(p.paid_at,p.created_at) as stamp,p.amount,p.method,p.installment_kind as kind,
 coalesce(o.total_amount,s.total_amount) as total,
 (select coalesce(sum(v.amount),0) from public.payments v where v.submission_id=p.submission_id
   and v.status='successful' and not v.exceptional_receipt) as paid
 from public.payments p join public.branches b on b.id=p.branch_id
 left join public.order_submissions s on s.id=p.submission_id left join public.profiles c on c.id=s.customer_id
 left join public.orders o on o.id=p.order_id
 where (p_branch='' or b.name=p_branch) and (p_status='' or p.status::text=p_status)
 and (p_day is null or (coalesce(p.paid_at,p.created_at) at time zone 'Asia/Manila')::date=p_day)
 and (p_search='' or strpos(lower(concat_ws(' ',o.order_reference,p.provider_reference,p.id,c.full_name,o.customer_display_name_snapshot)),lower(p_search))>0)
 order by coalesce(p.paid_at,p.created_at) desc,p.id limit 26 offset p_page*25
 ) t),'[]'::jsonb));
end $$;
revoke all on function public.admin_transaction_page(int,text,text,date,text) from public,anon;
grant execute on function public.admin_transaction_page(int,text,text,date,text) to authenticated;
commit;
