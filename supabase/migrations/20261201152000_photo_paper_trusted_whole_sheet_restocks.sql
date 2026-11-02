-- Photo Paper automatic verification for trusted whole-sheet restocks only.
-- Existing partial-first deductions, physical counts, audit ledger and other items remain unchanged.
BEGIN;
SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '60s';
-- Match the established owner-isolated migration choreography. The temporary
-- postgres-granted SET membership is removed before commit; no durable ACL change.
DO $photo_items$ BEGIN
 IF (SELECT count(*) FROM public.inventory_items
   WHERE code IN ('a4_glossy_photo_paper','a4_matte_photo_paper')
     AND base_unit='sheet'::public.inventory_unit AND reporting_unit IS NULL) <> 2
 THEN RAISE EXCEPTION 'Photo Paper item contract differs' USING ERRCODE='55000'; END IF;

END $photo_items$;
-- The existing private Photo Paper scope needs one durable receipt-provenance time.
-- No data is backfilled, and no other inventory table or column is touched.
CREATE TEMP TABLE photo_restocks_prior_members ON COMMIT DROP AS TABLE pg_auth_members;
GRANT swiftpress_super_admin_inventory_owner TO postgres
 WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
ALTER TABLE swiftpress_inventory_packages.photo_scopes ADD COLUMN auto_verified_at timestamptz;

DO $photo_patch$
DECLARE
 observer text;
 presenter text;
 anchor text;
 replacement text;
BEGIN
 IF NOT EXISTS (SELECT 1 FROM pg_proc WHERE oid='swiftpress_inventory_packages.photo_observe_ledger()'::regprocedure
   AND pg_get_userbyid(proowner)='swiftpress_super_admin_inventory_owner'
   AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']
   AND md5(replace(prosrc,E'\r\n',E'\n'))='7fa34c6cc0530aaea7462e6212e2ce6f')
 OR NOT EXISTS (SELECT 1 FROM pg_proc WHERE oid='swiftpress_inventory_packages.photo_presentation(uuid,uuid,numeric)'::regprocedure
   AND pg_get_userbyid(proowner)='swiftpress_super_admin_inventory_owner'
   AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']
   AND md5(replace(prosrc,E'\r\n',E'\n'))='11ffd6df6563913da6bc266f7fa224fe')
 THEN RAISE EXCEPTION 'Unreviewed Photo Paper prerequisite; migration refused' USING ERRCODE='55000'; END IF;

 observer:=replace(pg_get_functiondef('swiftpress_inventory_packages.photo_observe_ledger()'::regprocedure),E'\r\n',E'\n');
 -- Restrict the existing trigger's new local state to this restock branch.
 anchor:=$decl$partial_groups jsonb:='[]';$decl$;
 IF (length(observer)-length(replace(observer,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo observer declaration differs' USING ERRCODE='55000'; END IF;
 observer:=replace(observer,anchor,$new_decl$partial_groups jsonb:='[]';found_whole_sheet_group boolean:=false;$new_decl$);
 anchor:=replace($original$ IF s.base_balance IS DISTINCT FROM NEW.quantity_before OR NEW.quantity_before+NEW.quantity_delta<>NEW.quantity_after
 OR NEW.transaction_type<>'automatic_deduction'$original$,E'\r\n',E'\n');
 IF (length(observer)-length(replace(observer,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo observer guard anchor differs' USING ERRCODE='55000'; END IF;

 replacement:=$trusted$ IF NEW.transaction_type='manual_restock'
 AND NEW.quantity_delta>0 AND NEW.quantity_delta=trunc(NEW.quantity_delta)
 AND NEW.performed_by IS NOT NULL AND NEW.order_id IS NULL AND NEW.release_record_id IS NULL
 AND NEW.metadata->>'source'='physical_inventory_restock'
 AND NEW.metadata->>'selected_unit'='sheet'
 AND (CASE WHEN coalesce(NEW.metadata->>'selected_quantity','') ~ '^[0-9]{1,10}$'
   THEN (NEW.metadata->>'selected_quantity')::numeric=NEW.quantity_delta ELSE false END)
 AND (CASE WHEN coalesce(NEW.metadata->>'trusted_conversion','') ~ '^[0-9]{1,10}(\.[0-9]{1,4})?$'
   THEN (NEW.metadata->>'trusted_conversion')::numeric=1 ELSE false END)
 AND NEW.quantity_before+NEW.quantity_delta=NEW.quantity_after THEN
  BEGIN
   IF s.base_balance IS DISTINCT FROM NEW.quantity_before THEN s.verified:=false;
   ELSIF NEW.quantity_before=0 OR s.verified THEN
    IF NEW.quantity_before=0 THEN
     next_groups:='[]'::jsonb;
    ELSE
     PERFORM swiftpress_inventory_packages.photo_count(s.current_groups,NEW.quantity_before);
     -- Coalesce only already-whole loose sheets. Preserve every partial/pack
     -- group and its remaining area exactly, avoiding unbounded restock groups.
     FOR e IN SELECT value FROM jsonb_array_elements(s.current_groups) LOOP
      IF NOT found_whole_sheet_group AND e->>'unit'='sheet'
       AND (e->>'unopened')::boolean AND (e->>'capacity')::numeric=1 THEN
       e:=e||jsonb_build_object('count',(e->>'count')::numeric+NEW.quantity_delta);
       found_whole_sheet_group:=true;
      END IF;
      next_groups:=next_groups||jsonb_build_array(e);
     END LOOP;
    END IF;
    IF NOT found_whole_sheet_group THEN
     next_groups:=next_groups||jsonb_build_array(jsonb_build_object(
       'unit','sheet','capacity',1,'count',NEW.quantity_delta,
       'remaining',1,'unopened',true,'whole',1,'partial_count',0));
    END IF;
    PERFORM swiftpress_inventory_packages.photo_count(next_groups,NEW.quantity_after);
    s.verified:=true;
    -- A new trusted zero-stock epoch gets one durable verification timestamp.
    IF NEW.quantity_before=0 THEN s.auto_verified_at:=statement_timestamp(); END IF;
   END IF;
  EXCEPTION WHEN SQLSTATE '22023' THEN s.verified:=false;
  END;
 ELSE
$trusted$;
 observer:=replace(observer,anchor,replacement||anchor);
 anchor:=$update$ UPDATE swiftpress_inventory_packages.photo_scopes SET base_balance=NEW.quantity_after,version=s.version+1,$update$;
 IF (length(observer)-length(replace(observer,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo observer update anchor differs' USING ERRCODE='55000'; END IF;
 observer:=replace(observer,anchor,' END IF;'||E'\n'||anchor);
 anchor:=$last_update$version=s.version+1,$last_update$;
 IF (length(observer)-length(replace(observer,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo observer version update differs' USING ERRCODE='55000'; END IF;
 observer:=replace(observer,anchor,$restock_stamp$version=s.version+1,auto_verified_at=CASE WHEN s.verified THEN s.auto_verified_at ELSE NULL END,$restock_stamp$);
 EXECUTE observer;

 presenter:=replace(pg_get_functiondef('swiftpress_inventory_packages.photo_presentation(uuid,uuid,numeric)'::regprocedure),E'\r\n',E'\n');
 anchor:=replace($read$ IF s.verified AND s.base_balance=p_balance THEN
  SELECT * INTO r FROM swiftpress_inventory_packages.reconciliations WHERE id=s.reconciliation_id AND branch_id=p_branch AND item_id=p_item;
  IF FOUND AND r.expected_version+1<=s.version THEN$read$,E'\r\n',E'\n');
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo verified-read anchor differs' USING ERRCODE='55000'; END IF;

 replacement:=$verified$ IF s.verified AND s.base_balance=p_balance THEN
  -- Original physical count and its immutable observation stay unchanged.
  -- The durable receipt timestamp is independent provenance for zero-stock
  -- whole-sheet restocks; both still require exact validated current groups.
  IF (r.id IS NOT NULL AND r.expected_version+1<=s.version)
     OR s.auto_verified_at IS NOT NULL THEN$verified$;
 presenter:=replace(presenter,anchor,replacement);

 anchor:=$timestamp$'verified_at',CASE WHEN valid THEN r.recorded_at ELSE NULL END$timestamp$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo verification timestamp differs' USING ERRCODE='55000'; END IF;
 presenter:=replace(presenter,anchor,$new_timestamp$'verified_at',CASE WHEN valid THEN greatest(r.recorded_at,s.auto_verified_at) ELSE NULL END$new_timestamp$);
 EXECUTE presenter;

 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='swiftpress_inventory_packages.photo_observe_ledger()'::regprocedure
   AND pg_get_userbyid(proowner)='swiftpress_super_admin_inventory_owner'
   AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']
   AND NOT has_function_privilege('anon',oid,'EXECUTE')
   AND NOT has_function_privilege('authenticated',oid,'EXECUTE')
   AND NOT has_function_privilege('service_role',oid,'EXECUTE'))
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='swiftpress_inventory_packages.photo_presentation(uuid,uuid,numeric)'::regprocedure
   AND pg_get_userbyid(proowner)='swiftpress_super_admin_inventory_owner'
   AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']
   AND NOT has_function_privilege('anon',oid,'EXECUTE')
   AND NOT has_function_privilege('authenticated',oid,'EXECUTE')
   AND NOT has_function_privilege('service_role',oid,'EXECUTE')
   AND has_function_privilege('swiftpress_function_owner',oid,'EXECUTE'))
 THEN RAISE EXCEPTION 'Photo Paper privilege or owner drift' USING ERRCODE='55000'; END IF;
END $photo_patch$;
RESET ROLE;
REVOKE swiftpress_super_admin_inventory_owner FROM postgres GRANTED BY postgres;
DO $restore_membership$
BEGIN
 IF EXISTS (
  (SELECT * FROM pg_auth_members EXCEPT SELECT * FROM photo_restocks_prior_members)
  UNION ALL
  (SELECT * FROM photo_restocks_prior_members EXCEPT SELECT * FROM pg_auth_members)
 ) THEN RAISE EXCEPTION 'Photo Paper migration role membership drift' USING ERRCODE='55000'; END IF;
END $restore_membership$;
COMMIT;
