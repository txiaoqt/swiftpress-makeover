-- Isolated permanent security and cancellation regressions for corrected creation.
BEGIN; CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog; SELECT no_plan();
CREATE TEMP TABLE compat262_functions AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p WHERE pronamespace='public'::regnamespace;
CREATE TEMP TABLE compat262_triggers AS SELECT oid,to_jsonb(t) metadata FROM pg_trigger t;
CREATE TEMP TABLE compat262_members AS SELECT * FROM pg_auth_members;
-- Current active branch established using the actual protected onboarding path.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000025801'||n)::uuid,'authenticated','authenticated','backend-258-'||n||'@example.invalid','',now(),
 CASE WHEN n=3 THEN '{"swiftpress_staff_invitation_generation":"00000000-0000-4000-8000-000000258112"}'::jsonb ELSE '{}'::jsonb END,'{}',now(),now() FROM generate_series(2,3)n;
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000258012','Synthetic super','super_admin',true);
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258012"}',true);
CREATE TEMP TABLE backend258_branch(branch uuid);
GRANT SELECT,INSERT ON backend258_branch TO authenticated,service_role;
SET LOCAL ROLE authenticated;
INSERT INTO backend258_branch SELECT public.create_branch_with_invited_admin('Backend 258 synthetic','Synthetic',
 '00000000-0000-4000-8000-000000258013','Synthetic branch admin','00000000-0000-4000-8000-000000258112');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000258013',branch,
 '00000000-0000-4000-8000-000000258112','00000000-0000-4000-8000-000000258211',action)
 FROM backend258_branch CROSS JOIN unnest(ARRAY['accepted','setup','signout']) action;
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000258013',branch,
 '00000000-0000-4000-8000-000000258112','00000000-0000-4000-8000-000000258212','login') FROM backend258_branch;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000258010','authenticated','authenticated','backend258@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000258010','Synthetic customer','customer',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7)day)
 WHERE id=(SELECT branch FROM backend258_branch);

CREATE TEMP TABLE compat262_id(id uuid); GRANT SELECT,INSERT ON compat262_id TO authenticated;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258010"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO compat262_id SELECT public.create_registered_customer_submission((SELECT branch FROM backend258_branch),'photo_print');
SELECT throws_ok($$UPDATE public.order_submissions SET status='expired' WHERE id=(SELECT id FROM compat262_id)$$,'42501',NULL,'browser cannot directly change newly created status');
SELECT lives_ok($$SELECT public.cancel_registered_draft_for_exit((SELECT id FROM compat262_id))$$,'owning Customer can cancel an actual newly created draft');
RESET ROLE;
SELECT ok((SELECT expires_at=created_at+interval '24 hours' FROM public.order_submissions WHERE id=(SELECT id FROM compat262_id)),'cancellation does not extend deadline');
UPDATE public.profiles SET is_active=false WHERE id='00000000-0000-4000-8000-000000258010';
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.create_registered_customer_submission((SELECT branch FROM backend258_branch),'book_binding')$$,'42501',NULL,'inactive Customer cannot create');
RESET ROLE;
UPDATE public.profiles SET is_active=true WHERE id='00000000-0000-4000-8000-000000258010';
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258012"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.create_registered_customer_submission((SELECT branch FROM backend258_branch),'book_binding')$$,'42501',NULL,'Super Admin cannot impersonate a Registered Customer creation');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000258013','session_id','00000000-0000-4000-8000-000000258212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000258013'))::text,true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.create_registered_customer_submission((SELECT branch FROM backend258_branch),'book_binding')$$,'42501',NULL,'Branch Admin cannot impersonate a Registered Customer creation');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true); SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.create_registered_customer_submission((SELECT branch FROM backend258_branch),'book_binding')$$,'42501',NULL,'service cannot invoke browser creation contract');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258010"}',true);
UPDATE public.branches SET is_active=false WHERE id=(SELECT branch FROM backend258_branch);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.create_registered_customer_submission((SELECT branch FROM backend258_branch),'book_binding')$$,'55000',NULL,'inactive branch remains rejected');
RESET ROLE;
UPDATE public.branches SET is_active=true WHERE id=(SELECT branch FROM backend258_branch);
SET LOCAL ROLE authenticated;
INSERT INTO compat262_id SELECT public.create_registered_customer_submission((SELECT branch FROM backend258_branch),'book_binding');
RESET ROLE;
SELECT throws_ok($$UPDATE public.order_submissions SET created_at=created_at-interval '1 hour' WHERE service_code='book_binding' AND id IN(SELECT id FROM compat262_id)$$,'55000','Draft creation time is immutable','original creation time cannot move');
UPDATE public.order_submissions SET expires_at=created_at+interval '48 hours' WHERE service_code='book_binding' AND id IN(SELECT id FROM compat262_id);
SELECT ok((SELECT bool_and(expires_at=created_at+interval '24 hours') FROM public.order_submissions WHERE id IN(SELECT id FROM compat262_id)),'trigger prevents deadline extension even for installer update');
SELECT ok((SELECT NOT rolcanlogin AND NOT rolbypassrls AND NOT rolsuper FROM pg_roles WHERE rolname='swiftpress_function_owner'),'protected owner remains NOLOGIN and NOBYPASSRLS');
SELECT ok((SELECT relrowsecurity AND NOT relforcerowsecurity FROM pg_class WHERE oid='public.order_submissions'::regclass),'original RLS configuration unchanged');
SELECT ok(NOT has_table_privilege('swiftpress_function_owner','public.order_submissions','UPDATE'),'no table-wide owner UPDATE');
SELECT ok(NOT has_column_privilege('swiftpress_function_owner','public.order_submissions','created_at','INSERT'),'owner cannot choose creation time');
SELECT ok(has_column_privilege('swiftpress_function_owner','public.order_submissions','expires_at','INSERT'),'existing Guest-compatible expiry INSERT grant retained; deadline remains trigger-authoritative');
SELECT is((SELECT pg_get_expr(polwithcheck,polrelid) FROM pg_policy WHERE polname='retention_registered_locked_parent_lock'),'false','previous row-lock correction unchanged');
SELECT ok((SELECT NOT polpermissive FROM pg_policy WHERE polname='mr09_owner_manual_service_no_mutation'),'Manual restrictive authority preserved');
SELECT ok(NOT EXISTS(SELECT 1 FROM compat262_functions b FULL JOIN (SELECT oid,to_jsonb(p) metadata FROM pg_proc p WHERE pronamespace='public'::regnamespace)p USING(oid) WHERE b.metadata IS DISTINCT FROM p.metadata),'workflow does not change protected function metadata');
SELECT ok(NOT EXISTS(SELECT 1 FROM compat262_triggers b FULL JOIN pg_trigger t USING(oid) WHERE b.metadata IS DISTINCT FROM to_jsonb(t)),'workflow does not change trigger definitions');
SELECT ok(NOT EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM compat262_members) UNION ALL (SELECT * FROM compat262_members EXCEPT SELECT * FROM pg_auth_members)),'no persistent membership changes');
SELECT ok((SELECT NOT maintenance_enabled AND NOT deletion_enabled FROM swiftpress_file_retention.control),'cleanup controls remain disabled');

-- Exercise actual uploaded Photo cancellation, including the retention child trigger.
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258010"}',true);
CREATE TEMP TABLE compat262_photo(id uuid); GRANT SELECT,INSERT ON compat262_photo TO authenticated;
SET LOCAL ROLE authenticated;
INSERT INTO compat262_photo SELECT public.create_registered_customer_submission((SELECT branch FROM backend258_branch),'photo_print');
RESET ROLE;
INSERT INTO storage.buckets(id,name,public) VALUES('order-files','order-files',false) ON CONFLICT(id) DO NOTHING;
INSERT INTO storage.objects(bucket_id,name,owner_id,metadata)
SELECT 'order-files','registered/00000000-0000-4000-8000-000000258010/'||id||'/1','00000000-0000-4000-8000-000000258010','{"size":2048,"mimetype":"image/jpeg"}' FROM compat262_photo;
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.register_registered_customer_staged_file('registered/00000000-0000-4000-8000-000000258010/'||(SELECT id FROM compat262_photo)||'/1','synthetic262.jpg')$$,'Registered Photo upload registration works before cancellation');
SELECT lives_ok($$SELECT public.request_registered_customer_active_order_cancellation((SELECT id FROM compat262_photo))$$,'owning Customer can cancel actual uploaded Photo draft');
RESET ROLE;
SELECT * FROM finish(); ROLLBACK;



