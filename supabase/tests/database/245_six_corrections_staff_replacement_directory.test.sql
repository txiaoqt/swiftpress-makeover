BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
INSERT INTO public.branches(id,name,address,is_active) VALUES
('00000000-0000-4000-8000-000000245001','Replacement QA','Isolated QA',false);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000024501'||n)::uuid,'authenticated','authenticated','replacement-qa-'||n||'@example.invalid','',now(),'{}','{}',now(),now() FROM generate_series(0,5) n;
UPDATE public.profiles SET is_active=false WHERE role='super_admin' AND is_active;
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
('00000000-0000-4000-8000-000000245010','Replacement QA Super','super_admin',NULL,true),
('00000000-0000-4000-8000-000000245011','Replacement QA Former','branch_admin','00000000-0000-4000-8000-000000245001',true),
('00000000-0000-4000-8000-000000245013','Replacement QA Eligible','branch_admin','00000000-0000-4000-8000-000000245001',false),
('00000000-0000-4000-8000-000000245014','Replacement QA Customer','customer',NULL,true),
('00000000-0000-4000-8000-000000245015','Replacement QA Unknown Legacy','branch_admin','00000000-0000-4000-8000-000000245001',false);
UPDATE public.branches SET is_active=true WHERE id='00000000-0000-4000-8000-000000245001';
-- Nonempty historical staff activity must survive replacement without rewriting.
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata)
SELECT '00000000-0000-4000-8000-000000245001',id,'manual_restock',0,1,1,
 '00000000-0000-4000-8000-000000245011','00000000-0000-4000-8000-000000245101','Isolated historical activity','{"source":"replacement_qa"}'::jsonb
 FROM public.inventory_items WHERE code='a4_bond_paper';
UPDATE public.branch_inventory SET quantity_on_hand=1 WHERE branch_id='00000000-0000-4000-8000-000000245001'
 AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='a4_bond_paper');
CREATE TEMP TABLE snapshot245 AS SELECT
 (SELECT jsonb_agg(to_jsonb(u) ORDER BY id) FROM auth.users u) identities,
 (SELECT jsonb_agg(to_jsonb(t) ORDER BY id) FROM public.inventory_transactions t) ledger,
 (SELECT to_jsonb(p)-'is_active'-'updated_at'-'staff_replaced_at' FROM public.profiles p WHERE id='00000000-0000-4000-8000-000000245011') former;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000245010',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000245010","role":"authenticated"}',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000245010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.replace_branch_admin('00000000-0000-4000-8000-000000245001','00000000-0000-4000-8000-000000245011','00000000-0000-4000-8000-000000245012','Replacement QA Current'),'00000000-0000-4000-8000-000000245012'::uuid,'actual authorized replacement succeeds');
SELECT ok(NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_super_admin_staff_management()->'staff') s WHERE s->>'profile_id'='00000000-0000-4000-8000-000000245011'),'replaced former administrator disappears from current directory');
SELECT ok(EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_super_admin_staff_management()->'staff') s WHERE s->>'profile_id'='00000000-0000-4000-8000-000000245012' AND (s->>'is_active')::boolean),'current replacement remains visible');
SELECT ok(EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_super_admin_staff_management()->'staff') s WHERE s->>'profile_id'='00000000-0000-4000-8000-000000245013' AND NOT (s->>'is_active')::boolean),'legitimate inactive administrator remains manageable despite another active admin in branch');
SELECT ok(EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_super_admin_staff_management()->'staff') s WHERE s->>'profile_id'='00000000-0000-4000-8000-000000245015'),'unproven legacy replacement status is not guessed or hidden');
SELECT is((public.get_super_admin_staff_management()->'counts'->>'total')::integer,
 jsonb_array_length(public.get_super_admin_staff_management()->'staff'),'counts describe exactly the current directory');
SELECT is((public.get_super_admin_staff_management()->'counts'->>'active')::integer,1,'one active administrator remains');
SELECT is((public.get_super_admin_staff_management()->'counts'->>'inactive')::integer,2,'only eligible/unknown inactive accounts count in current directory');
SELECT throws_ok($$SELECT public.replace_branch_admin('00000000-0000-4000-8000-000000245001','00000000-0000-4000-8000-000000245011','00000000-0000-4000-8000-000000245013',NULL)$$,'PT409',NULL::text,'stale replacement fails without changing authority');
RESET ROLE;
SELECT ok((SELECT NOT is_active AND staff_replaced_at IS NOT NULL FROM public.profiles WHERE id='00000000-0000-4000-8000-000000245011'),'former administrator remains inactive with actual replacement evidence');
SELECT is((SELECT to_jsonb(p)-'is_active'-'updated_at'-'staff_replaced_at' FROM public.profiles p WHERE id='00000000-0000-4000-8000-000000245011'),(SELECT former FROM snapshot245),'former identity, role, branch and creation history preserved');
SELECT is((SELECT jsonb_agg(to_jsonb(u) ORDER BY id) FROM auth.users u),(SELECT identities FROM snapshot245),'all Auth identities remain byte-equivalent as JSON, without deletion');
SELECT is((SELECT jsonb_agg(to_jsonb(t) ORDER BY id) FROM public.inventory_transactions t),(SELECT ledger FROM snapshot245),'existing inventory history remains untouched');
SELECT ok(EXISTS(SELECT 1 FROM public.inventory_transactions WHERE performed_by='00000000-0000-4000-8000-000000245011'),'former administrator historical activity remains linked to the preserved profile');
SELECT is((SELECT count(*) FROM public.profiles WHERE role='branch_admin' AND is_active AND branch_id='00000000-0000-4000-8000-000000245001'),1::bigint,'one-active-admin invariant preserved');
SELECT ok((SELECT staff_replaced_at IS NULL FROM public.profiles WHERE id='00000000-0000-4000-8000-000000245015'),'unknown historical inactive account has no fabricated marker');
SET LOCAL ROLE authenticated;
SELECT is(public.replace_branch_admin('00000000-0000-4000-8000-000000245001','00000000-0000-4000-8000-000000245012','00000000-0000-4000-8000-000000245013',NULL),'00000000-0000-4000-8000-000000245013'::uuid,'existing Activate / Assign still handles a legitimate inactive account');
SELECT ok(NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_super_admin_staff_management()->'staff') s WHERE s->>'profile_id'='00000000-0000-4000-8000-000000245012'),'second actual replacement is also hidden');
RESET ROLE;
UPDATE public.branches SET is_active=false WHERE id='00000000-0000-4000-8000-000000245001';
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.deactivate_branch_admin('00000000-0000-4000-8000-000000245013')$$,'ordinary deactivation preserves existing lifecycle authorization');
SELECT ok(EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_super_admin_staff_management()->'staff') s WHERE s->>'profile_id'='00000000-0000-4000-8000-000000245013' AND NOT (s->>'is_active')::boolean),'ordinary inactive account stays visible and eligible');
RESET ROLE;
SELECT ok((SELECT staff_replaced_at IS NULL FROM public.profiles WHERE id='00000000-0000-4000-8000-000000245013'),'ordinary deactivation is not misrepresented as replacement');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000245014',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000245014","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_super_admin_staff_management()$$,'42501',NULL::text,'customer cannot read staff directory');
SELECT throws_ok($$SELECT public.replace_branch_admin('00000000-0000-4000-8000-000000245001',NULL,'00000000-0000-4000-8000-000000245015',NULL)$$,'42501',NULL::text,'customer cannot replace staff');
SELECT throws_ok($$UPDATE public.profiles SET staff_replaced_at=now() WHERE id='00000000-0000-4000-8000-000000245015'$$,'42501',NULL::text,'normal authenticated callers cannot fabricate markers');
RESET ROLE;
SELECT ok(NOT has_column_privilege('authenticated','public.profiles','staff_replaced_at','UPDATE') AND NOT has_column_privilege('anon','public.profiles','staff_replaced_at','SELECT'),'marker has no browser read/write grants');
SELECT ok(has_column_privilege('swiftpress_super_admin_staff_owner','public.profiles','staff_replaced_at','UPDATE') AND NOT has_table_privilege('swiftpress_super_admin_staff_owner','public.profiles','UPDATE'),'owner receives only narrow new-column authority');
SELECT ok(NOT has_function_privilege('anon','public.replace_branch_admin(uuid,uuid,uuid,text)','EXECUTE') AND NOT has_function_privilege('service_role','public.replace_branch_admin(uuid,uuid,uuid,text)','EXECUTE'),'replacement gateway grants stay narrow');
SELECT * FROM finish();
ROLLBACK;
