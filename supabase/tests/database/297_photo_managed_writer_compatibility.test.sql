-- Catalog/security regressions. Actual provider lifecycle and physical erasure
-- are separately exercised by photo_writer_managed_lifecycle.mjs and its evidence.
BEGIN;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(10);
SELECT ok((SELECT proowner='swiftpress_function_owner'::regrole AND prosecdef
 AND proconfig=ARRAY['search_path=pg_catalog','lock_timeout=2s']
 FROM pg_proc WHERE oid='swiftpress_abandoned_drafts.register_upload(uuid)'::regprocedure),
 'managed registration retains its private owner, security mode and bounded lock wait');
SELECT ok(NOT has_function_privilege('anon','swiftpress_abandoned_drafts.register_upload(uuid)','EXECUTE')
 AND NOT has_function_privilege('authenticated','swiftpress_abandoned_drafts.register_upload(uuid)','EXECUTE')
 AND NOT has_function_privilege('service_role','swiftpress_abandoned_drafts.register_upload(uuid)','EXECUTE'),
 'private registration cannot be called directly by application roles');
SELECT ok((SELECT prosrc LIKE '%s.service_code NOT IN (''photo_print'',''bw_print'',''colored_print'',''book_binding'') AND v.logical_file_sequence>c.maximum_files%'
 AND prosrc LIKE '%f.submission_id=v.submission_id AND f.deleted_at IS NULL)>=c.maximum_files%'
 FROM pg_proc WHERE oid='swiftpress_abandoned_drafts.register_upload(uuid)'::regprocedure),
 'Photo and document services count active capacity; Tarpaulin retains its sequence boundary');
SELECT ok((SELECT prosrc LIKE '%assert_upload_open(v.submission_id)%'
 AND prosrc LIKE '%assert_storage_receipt(p_attempt_id)%' AND prosrc LIKE '%assert_portal_registration(p_attempt_id)%'
 AND prosrc LIKE '%Stale logical file generation%' AND prosrc LIKE '%o.version::text IS DISTINCT FROM v.storage_version%'
 FROM pg_proc WHERE oid='swiftpress_abandoned_drafts.register_upload(uuid)'::regprocedure),
 'parent eligibility, portal restrictions, stale generation and exact provider receipt remain');
SELECT ok((SELECT proowner='swiftpress_function_owner'::regrole AND prosecdef AND provolatile='s'
 AND proconfig=ARRAY['search_path=pg_catalog']
 FROM pg_proc WHERE oid='swiftpress_file_retention.classify(text)'::regprocedure),
 'classifier retains its private owner, fixed search path and stable security mode');
SELECT ok((SELECT prosrc LIKE '%SELECT f.id,f.file_sequence,f.deleted_at INTO removed_photo%'
 AND prosrc NOT LIKE '%SELECT f.* INTO removed_photo%'
 FROM pg_proc WHERE oid='swiftpress_file_retention.classify(text)'::regprocedure),
 'retired Photo projection uses only existing permitted columns');
SELECT ok(NOT has_table_privilege('swiftpress_function_owner','public.order_files','SELECT')
 AND has_column_privilege('swiftpress_function_owner','public.order_files','id','SELECT')
 AND has_column_privilege('swiftpress_function_owner','public.order_files','file_sequence','SELECT')
 AND has_column_privilege('swiftpress_function_owner','public.order_files','deleted_at','SELECT'),
 'projection correction needs no table-wide SELECT grant');
SELECT ok(NOT has_function_privilege('anon','swiftpress_file_retention.classify(text)','EXECUTE')
 AND NOT has_function_privilege('authenticated','swiftpress_file_retention.classify(text)','EXECUTE')
 AND NOT has_function_privilege('service_role','swiftpress_file_retention.classify(text)','EXECUTE'),
 'classifier is not a new public authorization path');
SELECT ok((SELECT prosrc LIKE '%managed_model_current(w.attempt_id)%'
 AND prosrc LIKE '%writer_finality_missing%' AND prosrc LIKE '%identity_or_shared_reference_review%'
 AND prosrc LIKE '%has_unresolved_draft_writes(sid,removed_photo.id)%'
 FROM pg_proc WHERE oid='swiftpress_file_retention.classify(text)'::regprocedure),
 'writer finality, exact identity, uncertain writes and shared references still protect cleanup');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole
 AND member='postgres'::regrole AND grantor='postgres'::regrole),
 'temporary installer membership is restored');
SELECT * FROM finish();
ROLLBACK;
