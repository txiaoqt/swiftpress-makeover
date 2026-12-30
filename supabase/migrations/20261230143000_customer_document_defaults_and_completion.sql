-- Keep creation, admission and the first empty setup snapshot atomic.
-- INVOKER preserves the caller's RLS and existing protected RPC checks.
create or replace function public.initialize_customer_draft(
  p_branch_id uuid, p_service_code text, p_lifecycle boolean
) returns jsonb
language plpgsql volatile security invoker set search_path = ''
as $$
declare
  draft uuid;
  session_state text;
  retention jsonb;
  upload jsonb;
  preferences jsonb;
  branch jsonb;
  service jsonb;
begin
  select jsonb_build_object('id', b.id, 'name', b.name, 'address', b.address)
    into branch from public.public_active_branches b where b.id = p_branch_id;
  select jsonb_build_object('code', s.code, 'display_name', s.display_name,
    'allows_registered_orders', s.allows_registered_orders)
    into service from public.public_service_catalog s
    where s.code = p_service_code and s.allows_registered_orders;
  if branch is null or service is null then
    raise exception 'Unavailable branch or service' using errcode = 'P0002';
  end if;

  draft := case when p_lifecycle then
    public.create_registered_customer_ordering_session(p_branch_id, p_service_code)
    else public.create_registered_customer_submission(p_branch_id, p_service_code) end;
  session_state := public.open_customer_order_session(draft);
  retention := public.get_registered_draft_retention_state(draft);
  if session_state is distinct from 'active'
     or retention is distinct from '{"protocol":1,"can_continue":true}'::jsonb then
    raise exception 'Draft unavailable' using errcode = '55000';
  end if;

  upload := public.get_registered_customer_upload_context(draft);
  if upload->>'submission_id' is distinct from draft::text
     or upload->>'branch_id' is distinct from p_branch_id::text
     or upload->>'service_code' is distinct from p_service_code
     or upload->'files' is distinct from '[]'::jsonb then
    raise exception 'Invalid initial upload context' using errcode = '55000';
  end if;
  -- Seed only a newly created, empty document through the normal revision guard.
  if p_service_code in ('bw_print','colored_print','book_binding') then
    preferences := public.registered_document_preferences(draft);
    preferences := public.registered_document_preferences(draft,
      (preferences->'preferences') || '{"paperSize":"short","copies":"1"}'::jsonb,
      preferences->>'revision');
  end if;
  return jsonb_build_object(
    'id', draft, 'session', session_state, 'retention', retention,
    'upload', upload, 'branch', branch, 'service', service,
    'preferences', case
      when p_service_code in ('bw_print','colored_print','book_binding')
        then preferences
      when p_service_code = 'photo_print' then public.registered_photo_preferences(draft)
    end,
    'prices', case when p_service_code in ('bw_print','colored_print')
      then public.customer_finishing_prices() end
  );
end;
$$;
revoke all on function public.initialize_customer_draft(uuid,text,boolean) from public, anon;
grant execute on function public.initialize_customer_draft(uuid,text,boolean) to authenticated;

-- Called explicitly on completed analysis. Never reapply a client selection.
-- The existing protected calculator locks the draft and uses current saved options.
create function public.complete_customer_document_quote(p_submission_id uuid, p_service text)
returns jsonb language plpgsql volatile security invoker set search_path = ''
as $$
declare
  calculated jsonb;
  persisted jsonb;
begin
  case p_service
    when 'bw_print' then
      calculated := public.calculate_registered_customer_bw_print_cost(p_submission_id);
      persisted := public.get_registered_customer_bw_print_cost_preview(p_submission_id);
    when 'colored_print' then
      calculated := public.calculate_registered_customer_colored_print_cost(p_submission_id);
      persisted := public.get_registered_customer_colored_print_cost_preview(p_submission_id);
    when 'book_binding' then
      calculated := public.calculate_registered_customer_book_binding_cost(p_submission_id);
      persisted := public.get_registered_customer_book_binding_cost_preview(p_submission_id);
    else raise exception 'Unsupported document service' using errcode = '22023';
  end case;
  if persisted is distinct from calculated or persisted->>'submission_id' is distinct from p_submission_id::text
    or persisted#>>'{service,code}' is distinct from p_service or persisted->>'status' is distinct from 'draft'
    or persisted->'is_locked' is distinct from 'false'::jsonb then
    raise exception 'Quote changed during verification' using errcode = 'PT409';
  end if;
  return persisted;
end;
$$;
revoke all on function public.complete_customer_document_quote(uuid,text) from public, anon;
grant execute on function public.complete_customer_document_quote(uuid,text) to authenticated;
