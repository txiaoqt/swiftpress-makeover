BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();

-- The isolated SQL-only QA clone lacks Storage API provisioning. Create only
-- the private bucket needed by the frozen Tarpaulin fixtures. Everything is
-- rolled back with this test. Existing buckets are never overwritten.
INSERT INTO storage.buckets(id,name,public)
VALUES ('order-files','order-files',false)
ON CONFLICT (id) DO NOTHING;

SELECT is((SELECT count(*) FROM supabase_migrations.schema_migrations WHERE version='20261001122000'),1::bigint,'Tarpaulin correction migration applied once');
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),(CASE WHEN to_regclass('public.interbranch_stock_requests') IS NOT NULL AND to_regclass('public.interbranch_stock_events') IS NOT NULL
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_requests') AND relkind='r')
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_events') AND relkind='r') THEN 43
 WHEN to_regclass('public.interbranch_stock_requests') IS NULL AND to_regclass('public.interbranch_stock_events') IS NULL THEN 41
 ELSE -1 END)::bigint,'public application table count includes MR04 transfers');
SELECT ok((SELECT is_active AND allows_registered_orders AND NOT allows_walk_in_orders AND NOT requires_afa AND maximum_files=1 AND maximum_file_size_bytes=104857600 AND queue_lane='tarpaulin' AND estimate_mode='production_window' FROM public.services WHERE code='tarpaulin_printing'),'Registered-only Tarpaulin contract and exact 100 MiB limit remain');
SELECT is((SELECT allowed_extensions FROM public.services WHERE code='tarpaulin_printing'),ARRAY['pdf','docx','png','jpg','jpeg'],'customer artwork formats remain unchanged');
SELECT ok(NOT has_table_privilege('authenticated','public.order_files','SELECT') AND NOT has_table_privilege('service_role','public.order_files','SELECT'),'upload reason projection adds no direct browser or gateway file-table SELECT');
SELECT ok(has_column_privilege('swiftpress_function_owner','public.order_files','validation_message','SELECT') AND NOT has_table_privilege('swiftpress_function_owner','public.order_files','SELECT'),'upload-context owner has narrow validation reason column authority');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_function_owner' AND prosecdef AND proconfig @> ARRAY['search_path=pg_catalog'] FROM pg_proc WHERE oid='public.get_registered_customer_upload_context(uuid)'::regprocedure),'customer upload-context owner and security boundary preserved');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_registered_order_owner' AND prosecdef AND proconfig @> ARRAY['search_path=pg_catalog'] FROM pg_proc WHERE oid='public.get_branch_tarpaulin_queue()'::regprocedure),'Tarpaulin queue projection retains isolated owner and safe search path');
SELECT ok(NOT has_function_privilege('anon','public.get_tarpaulin_revision_recording_state(uuid,text)','EXECUTE') AND NOT has_function_privilege('authenticated','public.get_tarpaulin_revision_recording_state(uuid,text)','EXECUTE') AND has_function_privilege('service_role','public.get_tarpaulin_revision_recording_state(uuid,text)','EXECUTE'),'revision-state reader is service-role-only');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_registered_order_owner' AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid='public.get_tarpaulin_revision_recording_state(uuid,text)'::regprocedure),'revision-state reader uses the protected order owner');
SELECT ok((SELECT NOT public FROM storage.buckets WHERE id='order-files'),'order-files Storage bucket remains private');

-- In a database copied without its original pgsodium root key, the restored
-- Vault ciphertext is undecryptable. Never bypass the production encryption
-- helper. This test may instead create a random QA key ONLY inside BEGIN/
-- ROLLBACK, ONLY after the specific invalid-ciphertext error, and only when
-- there are no pre-existing active encrypted claim credentials.
DO $qa194_vault$
DECLARE v_key_count bigint; v_existing text; v_fresh text;
  v_error text; v_repair boolean:=false; v_deleted bigint;
BEGIN
  IF current_user IS DISTINCT FROM 'postgres'
    OR to_regprocedure('vault.create_secret(text,text,text,uuid)') IS NULL
    OR (SELECT pg_get_userbyid(proowner)='swiftpress_claim_secret_owner'
        AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[]
        FROM pg_proc WHERE oid='public.swiftpress_claim_token_encryption_key()'::regprocedure)
        IS DISTINCT FROM true
    OR NOT has_table_privilege('postgres','vault.secrets','DELETE')
  THEN RAISE EXCEPTION 'QA Vault prerequisite mismatch; refuse secret fixture'
    USING ERRCODE='55000'; END IF;
  SELECT count(*) INTO v_key_count FROM vault.secrets
    WHERE name='swiftpress_claim_token_encryption_key';
  IF v_key_count<>1 THEN RAISE EXCEPTION 'QA Vault requires exactly one claim key'
    USING ERRCODE='55000'; END IF;
  BEGIN
    SELECT min(decrypted_secret) INTO v_existing FROM vault.decrypted_secrets
      WHERE name='swiftpress_claim_token_encryption_key';
  EXCEPTION WHEN SQLSTATE '22000' THEN
    GET STACKED DIAGNOSTICS v_error=MESSAGE_TEXT;
    IF position('invalid ciphertext' IN v_error)=0
      OR position('pgsodium_crypto_aead_det_decrypt_by_id' IN v_error)=0
    THEN RAISE; END IF;
    v_repair:=true;
  END;
  IF v_repair THEN
    IF EXISTS(SELECT 1 FROM public.claim_tokens
      WHERE status='active' AND encrypted_token IS NOT NULL)
    THEN RAISE EXCEPTION 'QA Vault active claim credential exists; no key replacement'
      USING ERRCODE='55000'; END IF;
    DELETE FROM vault.secrets WHERE name='swiftpress_claim_token_encryption_key';
    GET DIAGNOSTICS v_deleted = ROW_COUNT;
    IF v_deleted<>1 THEN RAISE EXCEPTION 'QA Vault key deletion was not exactly one row'
      USING ERRCODE='55000'; END IF;
    v_fresh:=encode(extensions.gen_random_bytes(32),'hex');
    PERFORM vault.create_secret(v_fresh,'swiftpress_claim_token_encryption_key',
      'Random local QA-only key; discarded by transaction ROLLBACK',NULL);
    SELECT count(*),min(decrypted_secret) INTO v_key_count,v_existing
      FROM vault.decrypted_secrets WHERE name='swiftpress_claim_token_encryption_key';
    IF v_key_count<>1 OR v_existing IS DISTINCT FROM v_fresh THEN
      RAISE EXCEPTION 'QA Vault fresh ciphertext is not decryptable'
        USING ERRCODE='55000'; END IF;
    RAISE NOTICE 'QA-VAULT: repaired invalid cloned ciphertext within rollback-only test';
  ELSE
    IF v_existing IS NULL OR btrim(v_existing)='' OR length(v_existing)<32
    THEN RAISE EXCEPTION 'QA Vault existing key content invalid; no replacement'
      USING ERRCODE='55000'; END IF;
    RAISE NOTICE 'QA-VAULT: existing key decrypted, no replacement performed';
  END IF;
END $qa194_vault$;
SELECT is((SELECT count(*) FROM vault.secrets
    WHERE name='swiftpress_claim_token_encryption_key'),1::bigint,
  'one valid protected claim key identity exists before Ready');


-- The disposable SQL-only QA clone may predate the separately approved
-- retention payment parent-lock migration 20261201163000. The hosted DB has
-- this policy. Test-only parity is allowed ONLY if the migration ledger says
-- that prerequisite was never installed in the isolated clone. A ledger entry
-- without the policy is corruption, never silently repaired.
-- This compatibility DDL lives inside this test's BEGIN/ROLLBACK transaction.
SELECT diag(CASE
  WHEN EXISTS(SELECT 1 FROM pg_policy
       WHERE polrelid='public.order_submissions'::regclass
         AND polname='retention_registered_locked_parent_lock')
    THEN 'QA-BASELINE: approved retention parent-lock policy already exists'
  ELSE 'QA-BASELINE: checking retention predecessor before temporary rollback-only policy fixture'
END);

DO $qa194_retention_predecessor$
DECLARE
  v_migration_recorded boolean;
  v_policy_exists boolean;
BEGIN
  SELECT EXISTS(SELECT 1 FROM supabase_migrations.schema_migrations
    WHERE version='20261201163000') INTO v_migration_recorded;
  SELECT EXISTS(SELECT 1 FROM pg_policy
    WHERE polrelid='public.order_submissions'::regclass
      AND polname='retention_registered_locked_parent_lock') INTO v_policy_exists;

  IF v_migration_recorded AND NOT v_policy_exists THEN
    RAISE EXCEPTION 'QA clone drift: migration 20261201163000 recorded but its locked-parent RLS policy missing'
      USING ERRCODE='55000';
  END IF;

  IF NOT v_policy_exists THEN
    IF CURRENT_USER<>'postgres'
      OR to_regnamespace('swiftpress_file_retention') IS NULL
      OR (SELECT relrowsecurity AND NOT relforcerowsecurity
          FROM pg_class WHERE oid='public.order_submissions'::regclass)
          IS DISTINCT FROM true
      OR (SELECT pg_get_userbyid(proowner)='swiftpress_function_owner' AND prosecdef
          FROM pg_proc WHERE oid='public.guard_absolute_draft_deadline()'::regprocedure)
          IS DISTINCT FROM true
      OR NOT EXISTS(SELECT 1 FROM swiftpress_file_retention.control
         WHERE singleton AND NOT maintenance_enabled AND NOT deletion_enabled)
      OR EXISTS(SELECT 1 FROM swiftpress_file_retention.control
         WHERE maintenance_enabled OR deletion_enabled)
    THEN RAISE EXCEPTION 'QA clone retention baseline not compatible; do not create test policy'
      USING ERRCODE='55000'; END IF;

    -- Exact approved policy definition from migration 20261201163000.
    -- No application grants, table changes, payment behavior, or hosted writes.
    CREATE POLICY retention_registered_locked_parent_lock
      ON public.order_submissions FOR UPDATE TO swiftpress_function_owner
      USING (
        order_type='registered'::public.order_type
        AND customer_id IS NOT NULL AND guest_session_id IS NULL
        AND origin IS DISTINCT FROM 'staff_initiated'
        AND configuration_locked_at IS NOT NULL
        AND (
          (public.current_user_role()='customer'::public.user_role
            AND customer_id=public.current_profile_id())
          OR public.is_branch_admin_for(branch_id)
          OR public.is_super_admin()
        )
      ) WITH CHECK (false);
    RAISE NOTICE 'QA-BASELINE: temporary exact approved parent-lock policy created; test ROLLBACK will remove it';
  END IF;

  IF NOT EXISTS(SELECT 1 FROM pg_policy p
    WHERE p.polrelid='public.order_submissions'::regclass
      AND p.polname='retention_registered_locked_parent_lock'
      AND p.polcmd='w' AND p.polpermissive
      AND p.polroles=ARRAY['swiftpress_function_owner'::regrole]::oid[]
      AND pg_get_expr(p.polwithcheck,p.polrelid)='false'
      AND position('configuration_locked_at IS NOT NULL' IN
        pg_get_expr(p.polqual,p.polrelid))>0
      AND position('current_profile_id()' IN
        pg_get_expr(p.polqual,p.polrelid))>0
      AND position('is_branch_admin_for' IN
        pg_get_expr(p.polqual,p.polrelid))>0)
  THEN RAISE EXCEPTION 'QA parent-lock RLS policy differs from reviewed approved contract'
    USING ERRCODE='55000'; END IF;
END $qa194_retention_predecessor$;


-- This regression tests stock/queue behavior, not initial staff onboarding.
-- The later protected onboarding guard intentionally forces newly inserted
-- real branches inactive. Bootstrap only the synthetic fixture rows with the
-- trigger disabled within this ROLLBACK-only transaction, then immediately
-- restore it BEFORE any application RPC is exercised.
ALTER TABLE public.branches DISABLE TRIGGER six_initial_branch_onboarding;
INSERT INTO public.branches(id,name,address,is_active) VALUES
('00000000-0000-4000-8000-000000194001','Tarpaulin Branch 194','Branch 194',true),
('00000000-0000-4000-8000-000000194002','Other Branch 194','Other 194',true);
ALTER TABLE public.branches ENABLE TRIGGER six_initial_branch_onboarding;
SELECT ok((SELECT tgenabled='O' FROM pg_trigger
  WHERE tgrelid='public.branches'::regclass AND tgname='six_initial_branch_onboarding'),
  'protected branch onboarding trigger restored before behavior checks');
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
('00000000-0000-4000-8000-000000194011','authenticated','authenticated','customer-194@example.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-4000-8000-000000194012','authenticated','authenticated','admin-194@example.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-4000-8000-000000194013','authenticated','authenticated','other-admin-194@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
('00000000-0000-4000-8000-000000194011','Customer 194','customer',NULL,true),
('00000000-0000-4000-8000-000000194012','Admin 194','branch_admin','00000000-0000-4000-8000-000000194001',true),
('00000000-0000-4000-8000-000000194013','Other Admin 194','branch_admin','00000000-0000-4000-8000-000000194002',true);
UPDATE public.branch_inventory SET quantity_on_hand=10000 WHERE branch_id='00000000-0000-4000-8000-000000194001';
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,branch_locked_at)
SELECT ('00000000-0000-4000-8000-00000019410'||n)::uuid,'00000000-0000-4000-8000-000000194001','00000000-0000-4000-8000-000000194011','tarpaulin_printing','registered','draft',1,now() FROM generate_series(1,4) n;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,validation_status,page_count)
SELECT ('00000000-0000-4000-8000-00000019420'||n)::uuid,('00000000-0000-4000-8000-00000019410'||n)::uuid,1,'registered','artwork-'||n||'.pdf','application/pdf','pdf',4096,repeat('a',64),repeat('a',64),'order-files','registered/tarpaulin-test-194/'||n,'valid',1
FROM generate_series(1,3) n;
INSERT INTO storage.objects(bucket_id,name) SELECT original_bucket,original_object_path FROM public.order_files WHERE id IN
('00000000-0000-4000-8000-000000194201','00000000-0000-4000-8000-000000194202','00000000-0000-4000-8000-000000194203');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,original_bucket,original_object_path,validation_status,validation_message)
VALUES('00000000-0000-4000-8000-000000194204','00000000-0000-4000-8000-000000194104',1,'registered','invalid-artwork.pdf','application/pdf','pdf',4096,repeat('b',64),'order-files','registered/tarpaulin-test-194/4','invalid','Tarpaulin files must contain exactly one printable page or design.');

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000194011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_registered_customer_upload_context('00000000-0000-4000-8000-000000194104')->'files'->0->>'validation_message'),'Tarpaulin files must contain exactly one printable page or design.','trusted persisted invalid reason appears in active-file context');
SELECT is((public.get_registered_customer_upload_context('00000000-0000-4000-8000-000000194104')->>'maximum_file_size_bytes')::bigint,104857600::bigint,'upload context preserves exact Tarpaulin file ceiling');
RESET ROLE;
UPDATE public.order_files SET deleted_at=now(),deletion_reason='customer_removed_before_proceed' WHERE id='00000000-0000-4000-8000-000000194204';
SET LOCAL ROLE authenticated;
SELECT is(jsonb_array_length(public.get_registered_customer_upload_context('00000000-0000-4000-8000-000000194104')->'files'),0,'tombstoned file is absent from active-file projection');
SELECT is(jsonb_array_length(public.get_registered_customer_upload_context('00000000-0000-4000-8000-000000194104')->'pending_removals'),1,'pending-removal quarantine remains projected');
SELECT ok((public.get_registered_customer_upload_context('00000000-0000-4000-8000-000000194104')->>'can_upload_more')::boolean=false AND public.get_registered_customer_upload_context('00000000-0000-4000-8000-000000194104')->'next_storage_object_name'='null'::jsonb,'pending removal blocks replacement admission');
RESET ROLE;

CREATE TEMP TABLE tarpaulin_194(n integer PRIMARY KEY,submission_id uuid,payment_id uuid,order_id uuid,amount_centavos bigint);
GRANT SELECT,UPDATE ON tarpaulin_194 TO authenticated,service_role;
INSERT INTO tarpaulin_194(n,submission_id) SELECT n,('00000000-0000-4000-8000-00000019410'||n)::uuid FROM generate_series(1,3) n;
CREATE TEMP TABLE config_194(size_id uuid,material_id uuid);
INSERT INTO config_194 SELECT s.id,m.id FROM public.tarpaulin_sizes s CROSS JOIN public.tarpaulin_materials m WHERE s.short_side_ft=3 AND s.long_side_ft=6 AND m.is_default AND m.is_active;
GRANT SELECT ON config_194 TO authenticated;
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.set_registered_customer_tarpaulin_configuration(submission_id,(SELECT size_id FROM config_194),(SELECT material_id FROM config_194),false,1,'four_corner_eyelets',false,n>1) FROM tarpaulin_194 ORDER BY n$$,'canonical Tarpaulin configuration accepts print-ready and layout orders');
SELECT lives_ok($$SELECT public.calculate_registered_customer_tarpaulin_cost(submission_id) FROM tarpaulin_194 ORDER BY n$$,'canonical Tarpaulin cost succeeds');
SELECT lives_ok($$SELECT public.proceed_registered_customer_tarpaulin_submission(submission_id) FROM tarpaulin_194 ORDER BY n$$,'canonical Tarpaulin Proceed locks source artifacts');
-- A lives_ok() result alone does not prove the correct state was persisted.
-- Verify that all three synthetic parents entered the locked payment state.
RESET ROLE;
SELECT is((SELECT count(*) FROM public.order_submissions s
  JOIN tarpaulin_194 t ON t.submission_id=s.id
  WHERE s.status='payment_pending' AND s.configuration_locked_at IS NOT NULL),3::bigint,
  'three Tarpaulin parents are locked and payment-pending after Proceed');
SELECT ok(EXISTS(SELECT 1 FROM pg_policy p
  WHERE p.polrelid='public.order_submissions'::regclass
    AND p.polname='retention_registered_locked_parent_lock'
    AND p.polcmd='w' AND p.polpermissive
    AND 'swiftpress_function_owner'::regrole=ANY(p.polroles)
    AND pg_get_expr(p.polwithcheck,p.polrelid)='false'),
  'approved locked-parent retention RLS policy is present in QA clone');

-- The payment trigger runs as swiftpress_function_owner and takes a row
-- lock (SELECT ... FOR UPDATE). Probe exactly that protected-owner operation
-- under the same customer JWT, without widening application permissions.
-- All transient membership changes are contained in this test transaction,
-- revoked before payment, and ultimately rolled back.
SELECT set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000194011","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000194011',true);
SELECT is(public.current_profile_id(),'00000000-0000-4000-8000-000000194011'::uuid,
  'customer JWT remains valid before payment creation');
GRANT swiftpress_function_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
DO $qa_194_lock$
DECLARE visible_rows integer;
BEGIN
  SELECT count(*) INTO visible_rows
  FROM (SELECT s.id FROM public.order_submissions s
    WHERE s.id IN (
      '00000000-0000-4000-8000-000000194101'::uuid,
      '00000000-0000-4000-8000-000000194102'::uuid,
      '00000000-0000-4000-8000-000000194103'::uuid)
    FOR UPDATE OF s) locked;
  IF visible_rows<>3 THEN
    RAISE EXCEPTION 'QA clone payment guard cannot lock registered submissions: % of 3 visible to swiftpress_function_owner; inspect protected parent-lock RLS baseline',
      visible_rows USING ERRCODE='55000';
  END IF;
END $qa_194_lock$;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
SET LOCAL ROLE authenticated;
UPDATE tarpaulin_194 SET payment_id=(public.get_or_create_registered_customer_paymongo_payment(submission_id)->>'payment_id')::uuid;
SELECT lives_ok($$SELECT public.attach_registered_customer_paymongo_checkout(payment_id,'cs_tarp194'||n,'https://checkout.paymongo.com/cs_tarp194'||n) FROM tarpaulin_194 ORDER BY n$$,'existing checkout attachment succeeds');
RESET ROLE;
UPDATE tarpaulin_194 t SET amount_centavos=round(s.total_amount*100)::bigint FROM public.order_submissions s WHERE s.id=t.submission_id;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok($$SELECT public.confirm_registered_customer_paymongo_payment(payment_id,'cs_tarp194'||n,'pay_tarp194'||n,amount_centavos,now(),'evt_tarp194'||n,false) FROM tarpaulin_194 ORDER BY n$$,'trusted finalization creates three paid Tarpaulin orders');
RESET ROLE;
UPDATE tarpaulin_194 t SET order_id=o.id FROM public.orders o WHERE o.submission_id=t.submission_id;
SELECT is((SELECT count(*) FROM tarpaulin_194 WHERE order_id IS NOT NULL),3::bigint,'three Tarpaulin orders exist for queue-gap regression');
UPDATE public.queue_entries SET position=9 WHERE order_id=(SELECT order_id FROM tarpaulin_194 WHERE n=3);
UPDATE public.queue_entries SET position=5 WHERE order_id=(SELECT order_id FROM tarpaulin_194 WHERE n=2);
UPDATE public.queue_entries SET position=2 WHERE order_id=(SELECT order_id FROM tarpaulin_194 WHERE n=1);
SELECT is((SELECT array_agg(position ORDER BY position) FROM public.queue_entries WHERE order_id IN(SELECT order_id FROM tarpaulin_194)),ARRAY[2,5,9],'persisted Tarpaulin FIFO evidence retains gaps');

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000194013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(jsonb_array_length(public.get_branch_tarpaulin_queue()),0,'other-branch staff cannot view Tarpaulin queue');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000194012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT array_agg((row->>'position')::integer ORDER BY (row->>'position')::integer) FROM jsonb_array_elements(public.get_branch_tarpaulin_queue()) row),ARRAY[1,2,3],'active persisted gaps 2/5/9 display as ranks 1/2/3');
SELECT is((SELECT (row->>'position')::integer FROM jsonb_array_elements(public.get_branch_tarpaulin_queue()) row WHERE (row->>'id')::uuid=(SELECT order_id FROM tarpaulin_194 WHERE n=1)),1,'first active waiting Tarpaulin displays Queue #1');
SELECT lives_ok($$SELECT public.start_next_tarpaulin_order(order_id) FROM tarpaulin_194 WHERE n=1$$,'Tarpaulin Start still chooses persisted FIFO first candidate');
SELECT is((SELECT row->'position' FROM jsonb_array_elements(public.get_branch_tarpaulin_queue()) row WHERE (row->>'id')::uuid=(SELECT order_id FROM tarpaulin_194 WHERE n=1)),'null'::jsonb,'Processing order has no waiting queue number');
SELECT is((SELECT array_agg((row->>'position')::integer ORDER BY (row->>'position')::integer) FROM jsonb_array_elements(public.get_branch_tarpaulin_queue()) row WHERE row->>'status'='confirmed'),ARRAY[1,2],'remaining waiting orders rerank contiguously');
SELECT lives_ok($$SELECT public.mark_tarpaulin_order_ready(order_id) FROM tarpaulin_194 WHERE n=1$$,'print-ready order reaches Ready without changing Tarpaulin FIFO history');
-- Administrative assertions inspect protected tables as the test administrator,
-- never as a browser user; restore the Branch Admin role before exercising queue RPCs.
RESET ROLE;
SELECT is((SELECT o.status::text FROM public.orders o
  WHERE o.id=(SELECT order_id FROM tarpaulin_194 WHERE n=1)),
  'ready_for_claiming','Ready transition stores ready-for-claiming state');
SELECT is((SELECT count(*) FROM public.claim_tokens
  WHERE order_id=(SELECT order_id FROM tarpaulin_194 WHERE n=1)
    AND status='active' AND encrypted_token IS NOT NULL),1::bigint,
  'Ready transition creates one active encrypted customer PIN');
SET LOCAL ROLE authenticated;
SELECT is((SELECT row->'position' FROM jsonb_array_elements(public.get_branch_tarpaulin_queue()) row WHERE (row->>'id')::uuid=(SELECT order_id FROM tarpaulin_194 WHERE n=1)),'null'::jsonb,'Ready order has no waiting queue number');
RESET ROLE;
SELECT is((SELECT array_agg(position ORDER BY position) FROM public.queue_entries WHERE order_id IN(SELECT order_id FROM tarpaulin_194)),ARRAY[2,5,9],'display reads do not renumber persisted positions');
SELECT is((SELECT count(*) FROM public.queue_entries WHERE branch_id='00000000-0000-4000-8000-000000194001' AND queue_lane='standard'),0::bigint,'Tarpaulin queue operations never create Standard lane entries');

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT ok((public.get_tarpaulin_revision_recording_state((SELECT order_id FROM tarpaulin_194 WHERE n=2),'tarpaulin-revisions/'||(SELECT order_id FROM tarpaulin_194 WHERE n=2)::text||'/test-194.pdf')->>'recording_eligible')::boolean,'paid unapproved layout order is eligible for revision recording');
SELECT is((public.get_tarpaulin_revision_recording_state((SELECT order_id FROM tarpaulin_194 WHERE n=2),'tarpaulin-revisions/'||(SELECT order_id FROM tarpaulin_194 WHERE n=2)::text||'/test-194.pdf')->>'version')::integer,0,'revision-state reader returns current version without mutation');
SELECT throws_ok($$SELECT public.get_tarpaulin_revision_recording_state('00000000-0000-4000-8000-000000194999','tarpaulin-revisions/00000000-0000-4000-8000-000000194999/test.pdf')$$,'P0002',NULL,'revision-state reader rejects missing order');
RESET ROLE;
INSERT INTO storage.objects(bucket_id,name) SELECT 'order-files','tarpaulin-revisions/'||order_id::text||'/test-194.pdf' FROM tarpaulin_194 WHERE n=2;
SET LOCAL ROLE service_role;
SELECT is((public.record_tarpaulin_layout_revision((SELECT order_id FROM tarpaulin_194 WHERE n=2),'00000000-0000-4000-8000-000000194012',0,'test-194.pdf','tarpaulin-revisions/'||(SELECT order_id FROM tarpaulin_194 WHERE n=2)::text||'/test-194.pdf','application/pdf',4096,repeat('c',64))->>'version')::integer,1,'frozen trusted revision recorder remains canonical authority');
SELECT ok((public.get_tarpaulin_revision_recording_state((SELECT order_id FROM tarpaulin_194 WHERE n=2),'tarpaulin-revisions/'||(SELECT order_id FROM tarpaulin_194 WHERE n=2)::text||'/test-194.pdf')->>'is_canonical')::boolean,'reader identifies recorded canonical object before cleanup');
SELECT ok(NOT (public.get_tarpaulin_revision_recording_state((SELECT order_id FROM tarpaulin_194 WHERE n=2),'tarpaulin-revisions/'||(SELECT order_id FROM tarpaulin_194 WHERE n=2)::text||'/other-194.pdf')->>'is_canonical')::boolean,'reader distinguishes unrecorded temporary object');
SELECT throws_ok($$SELECT public.record_tarpaulin_layout_revision((SELECT order_id FROM tarpaulin_194 WHERE n=2),'00000000-0000-4000-8000-000000194012',0,'test-194.pdf','tarpaulin-revisions/'||(SELECT order_id FROM tarpaulin_194 WHERE n=2)::text||'/test-194.pdf','application/pdf',4096,repeat('c',64)) FROM tarpaulin_194 WHERE n=2$$,'PT409',NULL,'expected-version replay remains rejected');
RESET ROLE;
SELECT is((SELECT tarpaulin_layout_revision_version FROM public.order_files WHERE order_id=(SELECT order_id FROM tarpaulin_194 WHERE n=2)),1,'state reads and stale replay leave canonical version unchanged');
SELECT ok((SELECT bool_and(relrowsecurity) FROM pg_class WHERE oid IN('public.order_files'::regclass,'public.orders'::regclass,'public.payments'::regclass,'public.queue_entries'::regclass)),'Tarpaulin evidence tables retain RLS');
SELECT ok(NOT has_function_privilege('anon','public.get_branch_tarpaulin_queue()','EXECUTE') AND NOT has_function_privilege('service_role','public.get_branch_tarpaulin_queue()','EXECUTE'),'queue read remains authenticated Branch Admin only');
SELECT * FROM finish();
ROLLBACK;
