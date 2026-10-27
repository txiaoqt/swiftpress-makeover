-- MR-09: accept the existing staff-attested GCash counter method without a QR.
-- Requires existing function-owner authority; changes no grants or memberships.
BEGIN;
SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '60s';
DO $migration$
DECLARE
  target oid := pg_catalog.to_regprocedure('public.confirm_manual_counter_order(uuid,uuid,public.payment_method,boolean,text)');
  original_row jsonb;
  final_row jsonb;
  original_source text;
  definition text;
  rejection text := $rejection$ -- No client input can activate an unapproved QR payment path.
 IF p_method='gcash_counter' THEN
  RAISE EXCEPTION 'Approved shop-owned GCash QR asset unavailable' USING ERRCODE='55000';
 END IF;
$rejection$;
BEGIN
  IF target IS NULL THEN
    RAISE EXCEPTION 'Manual counter confirmation predecessor missing' USING ERRCODE='55000';
  END IF;
  SELECT pg_catalog.to_jsonb(p),p.prosrc INTO original_row,original_source
  FROM pg_catalog.pg_proc p WHERE p.oid=target;
  IF pg_catalog.pg_get_userbyid((original_row->>'proowner')::oid)<>'swiftpress_registered_order_owner'
     OR (original_row->>'prosecdef')::boolean IS NOT TRUE
     OR original_row->'proconfig' IS DISTINCT FROM '["search_path=pg_catalog","lock_timeout=3s","statement_timeout=60s"]'::jsonb
     OR pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.replace(original_source,E'\r\n',E'\n'),'UTF8')),'hex')
        <> 'c00e45e6bb4c86ae22218e54f3b012d4c9c3e03e09e569110742d02f4e4c47b3' THEN
    RAISE EXCEPTION 'Manual counter confirmation predecessor differs' USING ERRCODE='55000';
  END IF;
  IF NOT pg_catalog.pg_has_role(current_user,(original_row->>'proowner')::oid,'USAGE') THEN
    RAISE EXCEPTION 'Existing Manual confirmation owner authority required; no privileges are changed' USING ERRCODE='42501';
  END IF;
  rejection:=pg_catalog.replace(rejection,E'\r\n',E'\n');
  IF pg_catalog.strpos(original_source,E'\r\n')>0 THEN
    rejection:=pg_catalog.replace(rejection,E'\n',E'\r\n');
  END IF;
  IF pg_catalog.length(original_source)-pg_catalog.length(pg_catalog.replace(original_source,rejection,''))
       <> pg_catalog.length(rejection) THEN
    RAISE EXCEPTION 'Manual GCash rejection must occur exactly once' USING ERRCODE='55000';
  END IF;
  definition:=pg_catalog.pg_get_functiondef(target);
  EXECUTE pg_catalog.replace(definition,rejection,'');
  SELECT pg_catalog.to_jsonb(p) INTO final_row FROM pg_catalog.pg_proc p WHERE p.oid=target;
  IF final_row->>'prosrc' IS DISTINCT FROM pg_catalog.replace(original_source,rejection,'')
     OR (final_row-'prosrc') IS DISTINCT FROM (original_row-'prosrc') THEN
    RAISE EXCEPTION 'Manual counter confirmation metadata preservation failed' USING ERRCODE='55000';
  END IF;
END
$migration$;
COMMIT;
