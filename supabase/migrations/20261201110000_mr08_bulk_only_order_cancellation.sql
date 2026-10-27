-- MR-08: new administrator cancellations require canonical bulk eligibility.
-- Uses CREATE OR REPLACE from pg_get_functiondef; no privilege changes.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';
DO $migration$
DECLARE
 target oid:=pg_catalog.to_regprocedure('public.close_mr08_order_with_reason(uuid,text,boolean)');
 before_row jsonb;
 after_row jsonb;
 original_source text;
 definition text;
 anchor text:=$anchor$ IF o.status='processing' AND p_confirm_physical_safe_stop IS DISTINCT FROM true THEN
$anchor$;
 bulk_guard text:=$guard$ IF public.swiftpress_bulk_eligible(o.order_type, o.service_code, o.quantity) IS NOT TRUE THEN
  RAISE EXCEPTION 'Only bulk-eligible orders can be cancelled' USING ERRCODE='55000'; END IF;
$guard$;
BEGIN
 IF target IS NULL THEN RAISE EXCEPTION 'MR-08 closure predecessor missing' USING ERRCODE='55000'; END IF;
 SELECT pg_catalog.to_jsonb(p),p.prosrc INTO before_row,original_source FROM pg_catalog.pg_proc p WHERE p.oid=target;
 IF pg_catalog.pg_get_userbyid((before_row->>'proowner')::oid)<>'swiftpress_registered_order_owner'
  OR (before_row->>'prosecdef')::boolean IS NOT TRUE
  OR before_row->'proconfig' IS DISTINCT FROM '["search_path=pg_catalog"]'::jsonb
  OR pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(pg_catalog.replace(original_source,E'\r\n',E'\n'),'UTF8')),'hex')<>'7a8d16ce6c5514227ebb8c34008d2b27453040bca342921dd40f9a2209e7b5c7' THEN
  RAISE EXCEPTION 'MR-08 closure predecessor differs' USING ERRCODE='55000';
 END IF;
 IF NOT pg_catalog.pg_has_role(current_user,(before_row->>'proowner')::oid,'USAGE') THEN
  RAISE EXCEPTION 'Existing MR-08 closure owner authority required; no privileges are changed' USING ERRCODE='42501';
 END IF;
 anchor:=pg_catalog.replace(anchor,E'\r\n',E'\n');
 bulk_guard:=pg_catalog.replace(bulk_guard,E'\r\n',E'\n');
 IF pg_catalog.strpos(original_source,E'\r\n')>0 THEN
  anchor:=pg_catalog.replace(anchor,E'\n',E'\r\n');
  bulk_guard:=pg_catalog.replace(bulk_guard,E'\n',E'\r\n');
 END IF;
 IF pg_catalog.length(original_source)-pg_catalog.length(pg_catalog.replace(original_source,anchor,''))<>pg_catalog.length(anchor) THEN
  RAISE EXCEPTION 'MR-08 closure insertion point must occur exactly once' USING ERRCODE='55000';
 END IF;
 definition:=pg_catalog.pg_get_functiondef(target);
 IF pg_catalog.strpos(definition,'CREATE OR REPLACE FUNCTION public.close_mr08_order_with_reason(')<>1 THEN
  RAISE EXCEPTION 'MR-08 closure replacement definition differs' USING ERRCODE='55000';
 END IF;
 EXECUTE pg_catalog.replace(definition,anchor,bulk_guard||anchor);
 SELECT pg_catalog.to_jsonb(p) INTO after_row FROM pg_catalog.pg_proc p WHERE p.oid=target;
 IF after_row->>'prosrc' IS DISTINCT FROM pg_catalog.replace(original_source,anchor,bulk_guard||anchor)
  OR (after_row-'prosrc') IS DISTINCT FROM (before_row-'prosrc') THEN
  RAISE EXCEPTION 'MR-08 closure metadata preservation failed' USING ERRCODE='55000';
 END IF;
END $migration$;
COMMIT;
