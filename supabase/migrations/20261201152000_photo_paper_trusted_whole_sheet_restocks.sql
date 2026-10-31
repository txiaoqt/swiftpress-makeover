-- Photo Paper automatic verification for trusted whole-sheet restocks only.
-- Existing partial-first deductions, physical counts, audit ledger and other items remain unchanged.
BEGIN;
SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '60s';

DO $photo_patch$
DECLARE
 observer text;
 presenter text;
 anchor text;
 replacement text;
BEGIN
 IF (SELECT count(*) FROM public.inventory_items
   WHERE code IN ('a4_glossy_photo_paper','a4_matte_photo_paper')
     AND base_unit='sheet'::public.inventory_unit AND reporting_unit IS NULL) <> 2
 THEN RAISE EXCEPTION 'Photo Paper item contract differs' USING ERRCODE='55000'; END IF;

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
 anchor:=$original$ IF s.base_balance IS DISTINCT FROM NEW.quantity_before OR NEW.quantity_before+NEW.quantity_delta<>NEW.quantity_after
 OR NEW.transaction_type<>'automatic_deduction'$original$;
 IF (length(observer)-length(replace(observer,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo observer guard anchor differs' USING ERRCODE='55000'; END IF;

 replacement:=$trusted$ IF NEW.transaction_type='manual_restock'
 AND NEW.quantity_delta>0 AND NEW.quantity_delta=trunc(NEW.quantity_delta)
 AND NEW.performed_by IS NOT NULL AND NEW.order_id IS NULL AND NEW.release_record_id IS NULL
 AND NEW.metadata->>'source'='physical_inventory_restock'
 AND NEW.metadata->>'selected_unit'='sheet'
 AND CASE WHEN coalesce(NEW.metadata->>'selected_quantity','') ~ '^[0-9]{1,10}
 AND NEW.quantity_before+NEW.quantity_delta=NEW.quantity_after THEN
  BEGIN
   IF s.base_balance IS DISTINCT FROM NEW.quantity_before THEN s.verified:=false;
   ELSIF NEW.quantity_before=0 OR s.verified THEN
    IF NEW.quantity_before=0 THEN next_groups:='[]'::jsonb;
    ELSE
     PERFORM swiftpress_inventory_packages.photo_count(s.current_groups,NEW.quantity_before);
     next_groups:=s.current_groups;
    END IF;
    next_groups:=next_groups||jsonb_build_array(jsonb_build_object(
      'unit','sheet','capacity',1,'count',NEW.quantity_delta,
      'remaining',1,'unopened',true,'whole',1,'partial_count',0));
    PERFORM swiftpress_inventory_packages.photo_count(next_groups,NEW.quantity_after);
    s.verified:=true;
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
 EXECUTE observer;

 presenter:=replace(pg_get_functiondef('swiftpress_inventory_packages.photo_presentation(uuid,uuid,numeric)'::regprocedure),E'\r\n',E'\n');
 anchor:=$declaration$observation jsonb;observed jsonb;$declaration$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo presentation declaration differs' USING ERRCODE='55000'; END IF;
 presenter:=replace(presenter,anchor,'observation jsonb;observed jsonb;restock_verified_at timestamptz;');

 anchor:=$read$ IF s.verified AND s.base_balance=p_balance THEN
  SELECT * INTO r FROM swiftpress_inventory_packages.reconciliations WHERE id=s.reconciliation_id AND branch_id=p_branch AND item_id=p_item;
  IF FOUND AND r.expected_version+1<=s.version THEN$read$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo verified-read anchor differs' USING ERRCODE='55000'; END IF;

 replacement:=$verified$ IF s.verified AND s.base_balance=p_balance THEN
  -- Preserve the prior physical-count observation and its immutable history.
  -- An exact whole-sheet restock starting from zero also proves physical stock.
  SELECT t.created_at INTO restock_verified_at
  FROM public.inventory_transactions t
  WHERE t.branch_id=p_branch AND t.inventory_item_id=p_item
    AND t.id<=s.last_transaction_id AND t.transaction_type='manual_restock'
    AND t.quantity_before=0 AND t.quantity_delta>0
    AND t.quantity_delta=trunc(t.quantity_delta) AND t.quantity_after=t.quantity_delta
    AND t.performed_by IS NOT NULL AND t.order_id IS NULL AND t.release_record_id IS NULL
    AND t.metadata->>'source'='physical_inventory_restock'
    AND t.metadata->>'selected_unit'='sheet'
    AND CASE WHEN coalesce(t.metadata->>'selected_quantity','') ~ '^[0-9]{1,10}
  ORDER BY t.id DESC LIMIT 1;
  IF (r.id IS NOT NULL AND r.expected_version+1<=s.version) OR restock_verified_at IS NOT NULL THEN$verified$;
 presenter:=replace(presenter,anchor,replacement);

 anchor:=$timestamp$'verified_at',CASE WHEN valid THEN r.recorded_at ELSE NULL END$timestamp$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo verification timestamp differs' USING ERRCODE='55000'; END IF;
 presenter:=replace(presenter,anchor,$new_timestamp$'verified_at',CASE WHEN valid THEN greatest(r.recorded_at,restock_verified_at) ELSE NULL END$new_timestamp$);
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
COMMIT;

   THEN (NEW.metadata->>'selected_quantity')::numeric=NEW.quantity_delta ELSE false END
 AND CASE WHEN coalesce(NEW.metadata->>'trusted_conversion','') ~ '^[0-9]{1,10}(\.[0-9]{1,4})?
 AND NEW.quantity_before+NEW.quantity_delta=NEW.quantity_after THEN
  BEGIN
   IF s.base_balance IS DISTINCT FROM NEW.quantity_before THEN s.verified:=false;
   ELSIF NEW.quantity_before=0 OR s.verified THEN
    IF NEW.quantity_before=0 THEN next_groups:='[]'::jsonb;
    ELSE
     PERFORM swiftpress_inventory_packages.photo_count(s.current_groups,NEW.quantity_before);
     next_groups:=s.current_groups;
    END IF;
    next_groups:=next_groups||jsonb_build_array(jsonb_build_object(
      'unit','sheet','capacity',1,'count',NEW.quantity_delta,
      'remaining',1,'unopened',true,'whole',1,'partial_count',0));
    PERFORM swiftpress_inventory_packages.photo_count(next_groups,NEW.quantity_after);
    s.verified:=true;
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
 EXECUTE observer;

 presenter:=replace(pg_get_functiondef('swiftpress_inventory_packages.photo_presentation(uuid,uuid,numeric)'::regprocedure),E'\r\n',E'\n');
 anchor:=$declaration$observation jsonb;observed jsonb;$declaration$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo presentation declaration differs' USING ERRCODE='55000'; END IF;
 presenter:=replace(presenter,anchor,'observation jsonb;observed jsonb;restock_verified_at timestamptz;');

 anchor:=$read$ IF s.verified AND s.base_balance=p_balance THEN
  SELECT * INTO r FROM swiftpress_inventory_packages.reconciliations WHERE id=s.reconciliation_id AND branch_id=p_branch AND item_id=p_item;
  IF FOUND AND r.expected_version+1<=s.version THEN$read$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo verified-read anchor differs' USING ERRCODE='55000'; END IF;

 replacement:=$verified$ IF s.verified AND s.base_balance=p_balance THEN
  -- Preserve the prior physical-count observation and its immutable history.
  -- An exact whole-sheet restock starting from zero also proves physical stock.
  SELECT t.created_at INTO restock_verified_at
  FROM public.inventory_transactions t
  WHERE t.branch_id=p_branch AND t.inventory_item_id=p_item
    AND t.id<=s.last_transaction_id AND t.transaction_type='manual_restock'
    AND t.quantity_before=0 AND t.quantity_delta>0
    AND t.quantity_delta=trunc(t.quantity_delta) AND t.quantity_after=t.quantity_delta
    AND t.performed_by IS NOT NULL AND t.order_id IS NULL AND t.release_record_id IS NULL
    AND t.metadata->>'source'='physical_inventory_restock'
    AND t.metadata->>'selected_unit'='sheet'
    AND coalesce(t.metadata->>'selected_quantity','') ~ '^[0-9]{1,10}$'
    AND coalesce(t.metadata->>'trusted_conversion','') ~ '^[0-9]{1,10}(\.[0-9]{1,4})?$'
    AND (t.metadata->>'trusted_conversion')::numeric=1
    AND (t.metadata->>'selected_quantity')::numeric=t.quantity_delta
  ORDER BY t.id DESC LIMIT 1;
  IF (r.id IS NOT NULL AND r.expected_version+1<=s.version) OR restock_verified_at IS NOT NULL THEN$verified$;
 presenter:=replace(presenter,anchor,replacement);

 anchor:=$timestamp$'verified_at',CASE WHEN valid THEN r.recorded_at ELSE NULL END$timestamp$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo verification timestamp differs' USING ERRCODE='55000'; END IF;
 presenter:=replace(presenter,anchor,$new_timestamp$'verified_at',CASE WHEN valid THEN greatest(r.recorded_at,restock_verified_at) ELSE NULL END$new_timestamp$);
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
COMMIT;

   THEN (NEW.metadata->>'trusted_conversion')::numeric=1 ELSE false END
 AND NEW.quantity_before+NEW.quantity_delta=NEW.quantity_after THEN
  BEGIN
   IF s.base_balance IS DISTINCT FROM NEW.quantity_before THEN s.verified:=false;
   ELSIF NEW.quantity_before=0 OR s.verified THEN
    IF NEW.quantity_before=0 THEN next_groups:='[]'::jsonb;
    ELSE
     PERFORM swiftpress_inventory_packages.photo_count(s.current_groups,NEW.quantity_before);
     next_groups:=s.current_groups;
    END IF;
    next_groups:=next_groups||jsonb_build_array(jsonb_build_object(
      'unit','sheet','capacity',1,'count',NEW.quantity_delta,
      'remaining',1,'unopened',true,'whole',1,'partial_count',0));
    PERFORM swiftpress_inventory_packages.photo_count(next_groups,NEW.quantity_after);
    s.verified:=true;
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
 EXECUTE observer;

 presenter:=replace(pg_get_functiondef('swiftpress_inventory_packages.photo_presentation(uuid,uuid,numeric)'::regprocedure),E'\r\n',E'\n');
 anchor:=$declaration$observation jsonb;observed jsonb;$declaration$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo presentation declaration differs' USING ERRCODE='55000'; END IF;
 presenter:=replace(presenter,anchor,'observation jsonb;observed jsonb;restock_verified_at timestamptz;');

 anchor:=$read$ IF s.verified AND s.base_balance=p_balance THEN
  SELECT * INTO r FROM swiftpress_inventory_packages.reconciliations WHERE id=s.reconciliation_id AND branch_id=p_branch AND item_id=p_item;
  IF FOUND AND r.expected_version+1<=s.version THEN$read$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo verified-read anchor differs' USING ERRCODE='55000'; END IF;

 replacement:=$verified$ IF s.verified AND s.base_balance=p_balance THEN
  -- Preserve the prior physical-count observation and its immutable history.
  -- An exact whole-sheet restock starting from zero also proves physical stock.
  SELECT t.created_at INTO restock_verified_at
  FROM public.inventory_transactions t
  WHERE t.branch_id=p_branch AND t.inventory_item_id=p_item
    AND t.id<=s.last_transaction_id AND t.transaction_type='manual_restock'
    AND t.quantity_before=0 AND t.quantity_delta>0
    AND t.quantity_delta=trunc(t.quantity_delta) AND t.quantity_after=t.quantity_delta
    AND t.performed_by IS NOT NULL AND t.order_id IS NULL AND t.release_record_id IS NULL
    AND t.metadata->>'source'='physical_inventory_restock'
    AND t.metadata->>'selected_unit'='sheet'
    AND coalesce(t.metadata->>'selected_quantity','') ~ '^[0-9]{1,10}$'
    AND coalesce(t.metadata->>'trusted_conversion','') ~ '^[0-9]{1,10}(\.[0-9]{1,4})?$'
    AND (t.metadata->>'trusted_conversion')::numeric=1
    AND (t.metadata->>'selected_quantity')::numeric=t.quantity_delta
  ORDER BY t.id DESC LIMIT 1;
  IF (r.id IS NOT NULL AND r.expected_version+1<=s.version) OR restock_verified_at IS NOT NULL THEN$verified$;
 presenter:=replace(presenter,anchor,replacement);

 anchor:=$timestamp$'verified_at',CASE WHEN valid THEN r.recorded_at ELSE NULL END$timestamp$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo verification timestamp differs' USING ERRCODE='55000'; END IF;
 presenter:=replace(presenter,anchor,$new_timestamp$'verified_at',CASE WHEN valid THEN greatest(r.recorded_at,restock_verified_at) ELSE NULL END$new_timestamp$);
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
COMMIT;

      THEN (t.metadata->>'selected_quantity')::numeric=t.quantity_delta ELSE false END
    AND CASE WHEN coalesce(t.metadata->>'trusted_conversion','') ~ '^[0-9]{1,10}(\.[0-9]{1,4})?
  ORDER BY t.id DESC LIMIT 1;
  IF (r.id IS NOT NULL AND r.expected_version+1<=s.version) OR restock_verified_at IS NOT NULL THEN$verified$;
 presenter:=replace(presenter,anchor,replacement);

 anchor:=$timestamp$'verified_at',CASE WHEN valid THEN r.recorded_at ELSE NULL END$timestamp$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo verification timestamp differs' USING ERRCODE='55000'; END IF;
 presenter:=replace(presenter,anchor,$new_timestamp$'verified_at',CASE WHEN valid THEN greatest(r.recorded_at,restock_verified_at) ELSE NULL END$new_timestamp$);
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
COMMIT;

   THEN (NEW.metadata->>'selected_quantity')::numeric=NEW.quantity_delta ELSE false END
 AND CASE WHEN coalesce(NEW.metadata->>'trusted_conversion','') ~ '^[0-9]{1,10}(\.[0-9]{1,4})?
 AND NEW.quantity_before+NEW.quantity_delta=NEW.quantity_after THEN
  BEGIN
   IF s.base_balance IS DISTINCT FROM NEW.quantity_before THEN s.verified:=false;
   ELSIF NEW.quantity_before=0 OR s.verified THEN
    IF NEW.quantity_before=0 THEN next_groups:='[]'::jsonb;
    ELSE
     PERFORM swiftpress_inventory_packages.photo_count(s.current_groups,NEW.quantity_before);
     next_groups:=s.current_groups;
    END IF;
    next_groups:=next_groups||jsonb_build_array(jsonb_build_object(
      'unit','sheet','capacity',1,'count',NEW.quantity_delta,
      'remaining',1,'unopened',true,'whole',1,'partial_count',0));
    PERFORM swiftpress_inventory_packages.photo_count(next_groups,NEW.quantity_after);
    s.verified:=true;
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
 EXECUTE observer;

 presenter:=replace(pg_get_functiondef('swiftpress_inventory_packages.photo_presentation(uuid,uuid,numeric)'::regprocedure),E'\r\n',E'\n');
 anchor:=$declaration$observation jsonb;observed jsonb;$declaration$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo presentation declaration differs' USING ERRCODE='55000'; END IF;
 presenter:=replace(presenter,anchor,'observation jsonb;observed jsonb;restock_verified_at timestamptz;');

 anchor:=$read$ IF s.verified AND s.base_balance=p_balance THEN
  SELECT * INTO r FROM swiftpress_inventory_packages.reconciliations WHERE id=s.reconciliation_id AND branch_id=p_branch AND item_id=p_item;
  IF FOUND AND r.expected_version+1<=s.version THEN$read$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo verified-read anchor differs' USING ERRCODE='55000'; END IF;

 replacement:=$verified$ IF s.verified AND s.base_balance=p_balance THEN
  -- Preserve the prior physical-count observation and its immutable history.
  -- An exact whole-sheet restock starting from zero also proves physical stock.
  SELECT t.created_at INTO restock_verified_at
  FROM public.inventory_transactions t
  WHERE t.branch_id=p_branch AND t.inventory_item_id=p_item
    AND t.id<=s.last_transaction_id AND t.transaction_type='manual_restock'
    AND t.quantity_before=0 AND t.quantity_delta>0
    AND t.quantity_delta=trunc(t.quantity_delta) AND t.quantity_after=t.quantity_delta
    AND t.performed_by IS NOT NULL AND t.order_id IS NULL AND t.release_record_id IS NULL
    AND t.metadata->>'source'='physical_inventory_restock'
    AND t.metadata->>'selected_unit'='sheet'
    AND coalesce(t.metadata->>'selected_quantity','') ~ '^[0-9]{1,10}$'
    AND coalesce(t.metadata->>'trusted_conversion','') ~ '^[0-9]{1,10}(\.[0-9]{1,4})?$'
    AND (t.metadata->>'trusted_conversion')::numeric=1
    AND (t.metadata->>'selected_quantity')::numeric=t.quantity_delta
  ORDER BY t.id DESC LIMIT 1;
  IF (r.id IS NOT NULL AND r.expected_version+1<=s.version) OR restock_verified_at IS NOT NULL THEN$verified$;
 presenter:=replace(presenter,anchor,replacement);

 anchor:=$timestamp$'verified_at',CASE WHEN valid THEN r.recorded_at ELSE NULL END$timestamp$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo verification timestamp differs' USING ERRCODE='55000'; END IF;
 presenter:=replace(presenter,anchor,$new_timestamp$'verified_at',CASE WHEN valid THEN greatest(r.recorded_at,restock_verified_at) ELSE NULL END$new_timestamp$);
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
COMMIT;

   THEN (NEW.metadata->>'trusted_conversion')::numeric=1 ELSE false END
 AND NEW.quantity_before+NEW.quantity_delta=NEW.quantity_after THEN
  BEGIN
   IF s.base_balance IS DISTINCT FROM NEW.quantity_before THEN s.verified:=false;
   ELSIF NEW.quantity_before=0 OR s.verified THEN
    IF NEW.quantity_before=0 THEN next_groups:='[]'::jsonb;
    ELSE
     PERFORM swiftpress_inventory_packages.photo_count(s.current_groups,NEW.quantity_before);
     next_groups:=s.current_groups;
    END IF;
    next_groups:=next_groups||jsonb_build_array(jsonb_build_object(
      'unit','sheet','capacity',1,'count',NEW.quantity_delta,
      'remaining',1,'unopened',true,'whole',1,'partial_count',0));
    PERFORM swiftpress_inventory_packages.photo_count(next_groups,NEW.quantity_after);
    s.verified:=true;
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
 EXECUTE observer;

 presenter:=replace(pg_get_functiondef('swiftpress_inventory_packages.photo_presentation(uuid,uuid,numeric)'::regprocedure),E'\r\n',E'\n');
 anchor:=$declaration$observation jsonb;observed jsonb;$declaration$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo presentation declaration differs' USING ERRCODE='55000'; END IF;
 presenter:=replace(presenter,anchor,'observation jsonb;observed jsonb;restock_verified_at timestamptz;');

 anchor:=$read$ IF s.verified AND s.base_balance=p_balance THEN
  SELECT * INTO r FROM swiftpress_inventory_packages.reconciliations WHERE id=s.reconciliation_id AND branch_id=p_branch AND item_id=p_item;
  IF FOUND AND r.expected_version+1<=s.version THEN$read$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo verified-read anchor differs' USING ERRCODE='55000'; END IF;

 replacement:=$verified$ IF s.verified AND s.base_balance=p_balance THEN
  -- Preserve the prior physical-count observation and its immutable history.
  -- An exact whole-sheet restock starting from zero also proves physical stock.
  SELECT t.created_at INTO restock_verified_at
  FROM public.inventory_transactions t
  WHERE t.branch_id=p_branch AND t.inventory_item_id=p_item
    AND t.id<=s.last_transaction_id AND t.transaction_type='manual_restock'
    AND t.quantity_before=0 AND t.quantity_delta>0
    AND t.quantity_delta=trunc(t.quantity_delta) AND t.quantity_after=t.quantity_delta
    AND t.performed_by IS NOT NULL AND t.order_id IS NULL AND t.release_record_id IS NULL
    AND t.metadata->>'source'='physical_inventory_restock'
    AND t.metadata->>'selected_unit'='sheet'
    AND coalesce(t.metadata->>'selected_quantity','') ~ '^[0-9]{1,10}$'
    AND coalesce(t.metadata->>'trusted_conversion','') ~ '^[0-9]{1,10}(\.[0-9]{1,4})?$'
    AND (t.metadata->>'trusted_conversion')::numeric=1
    AND (t.metadata->>'selected_quantity')::numeric=t.quantity_delta
  ORDER BY t.id DESC LIMIT 1;
  IF (r.id IS NOT NULL AND r.expected_version+1<=s.version) OR restock_verified_at IS NOT NULL THEN$verified$;
 presenter:=replace(presenter,anchor,replacement);

 anchor:=$timestamp$'verified_at',CASE WHEN valid THEN r.recorded_at ELSE NULL END$timestamp$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo verification timestamp differs' USING ERRCODE='55000'; END IF;
 presenter:=replace(presenter,anchor,$new_timestamp$'verified_at',CASE WHEN valid THEN greatest(r.recorded_at,restock_verified_at) ELSE NULL END$new_timestamp$);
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
COMMIT;

      THEN (t.metadata->>'trusted_conversion')::numeric=1 ELSE false END
  ORDER BY t.id DESC LIMIT 1;
  IF (r.id IS NOT NULL AND r.expected_version+1<=s.version) OR restock_verified_at IS NOT NULL THEN$verified$;
 presenter:=replace(presenter,anchor,replacement);

 anchor:=$timestamp$'verified_at',CASE WHEN valid THEN r.recorded_at ELSE NULL END$timestamp$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo verification timestamp differs' USING ERRCODE='55000'; END IF;
 presenter:=replace(presenter,anchor,$new_timestamp$'verified_at',CASE WHEN valid THEN greatest(r.recorded_at,restock_verified_at) ELSE NULL END$new_timestamp$);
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
COMMIT;

   THEN (NEW.metadata->>'selected_quantity')::numeric=NEW.quantity_delta ELSE false END
 AND CASE WHEN coalesce(NEW.metadata->>'trusted_conversion','') ~ '^[0-9]{1,10}(\.[0-9]{1,4})?
 AND NEW.quantity_before+NEW.quantity_delta=NEW.quantity_after THEN
  BEGIN
   IF s.base_balance IS DISTINCT FROM NEW.quantity_before THEN s.verified:=false;
   ELSIF NEW.quantity_before=0 OR s.verified THEN
    IF NEW.quantity_before=0 THEN next_groups:='[]'::jsonb;
    ELSE
     PERFORM swiftpress_inventory_packages.photo_count(s.current_groups,NEW.quantity_before);
     next_groups:=s.current_groups;
    END IF;
    next_groups:=next_groups||jsonb_build_array(jsonb_build_object(
      'unit','sheet','capacity',1,'count',NEW.quantity_delta,
      'remaining',1,'unopened',true,'whole',1,'partial_count',0));
    PERFORM swiftpress_inventory_packages.photo_count(next_groups,NEW.quantity_after);
    s.verified:=true;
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
 EXECUTE observer;

 presenter:=replace(pg_get_functiondef('swiftpress_inventory_packages.photo_presentation(uuid,uuid,numeric)'::regprocedure),E'\r\n',E'\n');
 anchor:=$declaration$observation jsonb;observed jsonb;$declaration$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo presentation declaration differs' USING ERRCODE='55000'; END IF;
 presenter:=replace(presenter,anchor,'observation jsonb;observed jsonb;restock_verified_at timestamptz;');

 anchor:=$read$ IF s.verified AND s.base_balance=p_balance THEN
  SELECT * INTO r FROM swiftpress_inventory_packages.reconciliations WHERE id=s.reconciliation_id AND branch_id=p_branch AND item_id=p_item;
  IF FOUND AND r.expected_version+1<=s.version THEN$read$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo verified-read anchor differs' USING ERRCODE='55000'; END IF;

 replacement:=$verified$ IF s.verified AND s.base_balance=p_balance THEN
  -- Preserve the prior physical-count observation and its immutable history.
  -- An exact whole-sheet restock starting from zero also proves physical stock.
  SELECT t.created_at INTO restock_verified_at
  FROM public.inventory_transactions t
  WHERE t.branch_id=p_branch AND t.inventory_item_id=p_item
    AND t.id<=s.last_transaction_id AND t.transaction_type='manual_restock'
    AND t.quantity_before=0 AND t.quantity_delta>0
    AND t.quantity_delta=trunc(t.quantity_delta) AND t.quantity_after=t.quantity_delta
    AND t.performed_by IS NOT NULL AND t.order_id IS NULL AND t.release_record_id IS NULL
    AND t.metadata->>'source'='physical_inventory_restock'
    AND t.metadata->>'selected_unit'='sheet'
    AND coalesce(t.metadata->>'selected_quantity','') ~ '^[0-9]{1,10}$'
    AND coalesce(t.metadata->>'trusted_conversion','') ~ '^[0-9]{1,10}(\.[0-9]{1,4})?$'
    AND (t.metadata->>'trusted_conversion')::numeric=1
    AND (t.metadata->>'selected_quantity')::numeric=t.quantity_delta
  ORDER BY t.id DESC LIMIT 1;
  IF (r.id IS NOT NULL AND r.expected_version+1<=s.version) OR restock_verified_at IS NOT NULL THEN$verified$;
 presenter:=replace(presenter,anchor,replacement);

 anchor:=$timestamp$'verified_at',CASE WHEN valid THEN r.recorded_at ELSE NULL END$timestamp$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo verification timestamp differs' USING ERRCODE='55000'; END IF;
 presenter:=replace(presenter,anchor,$new_timestamp$'verified_at',CASE WHEN valid THEN greatest(r.recorded_at,restock_verified_at) ELSE NULL END$new_timestamp$);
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
COMMIT;

   THEN (NEW.metadata->>'trusted_conversion')::numeric=1 ELSE false END
 AND NEW.quantity_before+NEW.quantity_delta=NEW.quantity_after THEN
  BEGIN
   IF s.base_balance IS DISTINCT FROM NEW.quantity_before THEN s.verified:=false;
   ELSIF NEW.quantity_before=0 OR s.verified THEN
    IF NEW.quantity_before=0 THEN next_groups:='[]'::jsonb;
    ELSE
     PERFORM swiftpress_inventory_packages.photo_count(s.current_groups,NEW.quantity_before);
     next_groups:=s.current_groups;
    END IF;
    next_groups:=next_groups||jsonb_build_array(jsonb_build_object(
      'unit','sheet','capacity',1,'count',NEW.quantity_delta,
      'remaining',1,'unopened',true,'whole',1,'partial_count',0));
    PERFORM swiftpress_inventory_packages.photo_count(next_groups,NEW.quantity_after);
    s.verified:=true;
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
 EXECUTE observer;

 presenter:=replace(pg_get_functiondef('swiftpress_inventory_packages.photo_presentation(uuid,uuid,numeric)'::regprocedure),E'\r\n',E'\n');
 anchor:=$declaration$observation jsonb;observed jsonb;$declaration$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo presentation declaration differs' USING ERRCODE='55000'; END IF;
 presenter:=replace(presenter,anchor,'observation jsonb;observed jsonb;restock_verified_at timestamptz;');

 anchor:=$read$ IF s.verified AND s.base_balance=p_balance THEN
  SELECT * INTO r FROM swiftpress_inventory_packages.reconciliations WHERE id=s.reconciliation_id AND branch_id=p_branch AND item_id=p_item;
  IF FOUND AND r.expected_version+1<=s.version THEN$read$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo verified-read anchor differs' USING ERRCODE='55000'; END IF;

 replacement:=$verified$ IF s.verified AND s.base_balance=p_balance THEN
  -- Preserve the prior physical-count observation and its immutable history.
  -- An exact whole-sheet restock starting from zero also proves physical stock.
  SELECT t.created_at INTO restock_verified_at
  FROM public.inventory_transactions t
  WHERE t.branch_id=p_branch AND t.inventory_item_id=p_item
    AND t.id<=s.last_transaction_id AND t.transaction_type='manual_restock'
    AND t.quantity_before=0 AND t.quantity_delta>0
    AND t.quantity_delta=trunc(t.quantity_delta) AND t.quantity_after=t.quantity_delta
    AND t.performed_by IS NOT NULL AND t.order_id IS NULL AND t.release_record_id IS NULL
    AND t.metadata->>'source'='physical_inventory_restock'
    AND t.metadata->>'selected_unit'='sheet'
    AND coalesce(t.metadata->>'selected_quantity','') ~ '^[0-9]{1,10}$'
    AND coalesce(t.metadata->>'trusted_conversion','') ~ '^[0-9]{1,10}(\.[0-9]{1,4})?$'
    AND (t.metadata->>'trusted_conversion')::numeric=1
    AND (t.metadata->>'selected_quantity')::numeric=t.quantity_delta
  ORDER BY t.id DESC LIMIT 1;
  IF (r.id IS NOT NULL AND r.expected_version+1<=s.version) OR restock_verified_at IS NOT NULL THEN$verified$;
 presenter:=replace(presenter,anchor,replacement);

 anchor:=$timestamp$'verified_at',CASE WHEN valid THEN r.recorded_at ELSE NULL END$timestamp$;
 IF (length(presenter)-length(replace(presenter,anchor,'')))/length(anchor) <> 1
 THEN RAISE EXCEPTION 'Photo verification timestamp differs' USING ERRCODE='55000'; END IF;
 presenter:=replace(presenter,anchor,$new_timestamp$'verified_at',CASE WHEN valid THEN greatest(r.recorded_at,restock_verified_at) ELSE NULL END$new_timestamp$);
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
COMMIT;
