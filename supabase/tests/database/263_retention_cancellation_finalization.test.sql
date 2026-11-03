-- Known failing current-workflow regression. Preserve pending Architecture resolution.
-- Exercises SQL only; never invokes the application's legacy Storage.remove path.
BEGIN; CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog; SELECT no_plan();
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

CREATE TEMP TABLE compat263_ids(service text PRIMARY KEY,id uuid);
GRANT SELECT,INSERT ON compat263_ids TO authenticated,service_role;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258010"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO compat263_ids SELECT service,public.create_registered_customer_submission((SELECT branch FROM backend258_branch),service) FROM unnest(ARRAY['photo_print','tarpaulin_printing'])service;
RESET ROLE;
INSERT INTO storage.buckets(id,name,public) VALUES('order-files','order-files',false) ON CONFLICT(id) DO NOTHING;
INSERT INTO storage.objects(bucket_id,name,owner_id,metadata)
SELECT 'order-files','registered/00000000-0000-4000-8000-000000258010/'||id||'/1','00000000-0000-4000-8000-000000258010',
jsonb_build_object('size',2048,'mimetype',CASE WHEN service='photo_print' THEN 'image/jpeg' ELSE 'application/pdf' END) FROM compat263_ids;
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.register_registered_customer_staged_file(%L,%L)','registered/00000000-0000-4000-8000-000000258010/'||id||'/1',CASE WHEN service='photo_print' THEN 'synthetic263.jpg' ELSE 'synthetic263.pdf' END),'actual upload registration: '||service) FROM compat263_ids;
SELECT is(public.request_registered_customer_active_order_cancellation(id)->>'status','accepted','owning Customer cancellation request: '||service) FROM compat263_ids;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.finalize_registered_customer_active_order_cancellation(%L::uuid)',id),'service finalizes accepted cancellation: '||service) FROM compat263_ids;
RESET ROLE;
SELECT ok((SELECT bool_and(f.deleted_at IS NOT NULL AND f.deletion_reason='active_order_canceled') FROM public.order_files f WHERE f.submission_id=i.id),'accepted cancellation closes file metadata: '||service) FROM compat263_ids i;
SELECT is((SELECT count(*) FROM storage.objects WHERE bucket_id='order-files'),2::bigint,'no physical Storage removal was attempted');
SELECT ok((SELECT NOT maintenance_enabled AND NOT deletion_enabled FROM swiftpress_file_retention.control),'cleanup remains disabled');
SELECT * FROM finish(); ROLLBACK;
