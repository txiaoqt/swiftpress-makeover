BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT plan(64);

SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),40::bigint,'public application table count remains 40');
SELECT is((SELECT count(*) FROM supabase_migrations.schema_migrations WHERE version='20260930100000'),1::bigint,'recovery migration applied once');
SELECT ok(EXISTS(SELECT 1 FROM pg_indexes WHERE schemaname='public' AND tablename='orders' AND indexname='one_order_per_guest_session_uidx'),'one order per Guest session index remains');
SELECT ok(EXISTS(SELECT 1 FROM pg_indexes WHERE schemaname='public' AND tablename='claim_tokens' AND indexname='one_active_claim_token_per_order_idx'),'one active token per order index remains');

CREATE TEMP TABLE recovery_191_functions(signature text PRIMARY KEY, owner_name text, volatility text, allowed_role text);
INSERT INTO recovery_191_functions VALUES
 ('public.recover_guest_canonical_order_engine(uuid,uuid)','swiftpress_registered_order_owner','s','swiftpress_function_owner'),
 ('public.recover_guest_canonical_order(uuid,text)','swiftpress_function_owner','s','service_role'),
 ('public.get_branch_admin_walk_in_claim_recovery_state(uuid)','swiftpress_registered_order_owner','s','authenticated'),
 ('public.regenerate_branch_admin_walk_in_claim_credential(uuid,integer)','swiftpress_registered_order_owner','v','authenticated');
SELECT is((SELECT count(*) FROM recovery_191_functions WHERE to_regprocedure(signature) IS NOT NULL),4::bigint,'all four exact signatures exist');
SELECT ok((SELECT bool_and(pg_get_userbyid(p.proowner)=f.owner_name AND p.provolatile::text=f.volatility AND p.prosecdef AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]) FROM recovery_191_functions f JOIN pg_proc p ON p.oid=to_regprocedure(f.signature)),'four functions have exact owners volatility SECURITY DEFINER and safe path');
SELECT ok((SELECT bool_and(has_function_privilege(allowed_role,signature,'EXECUTE')) FROM recovery_191_functions),'only intended caller roles have entry grants');
SELECT ok((SELECT bool_and(NOT has_function_privilege('anon',signature,'EXECUTE')) FROM recovery_191_functions),'anon cannot execute any recovery function');
SELECT ok((SELECT bool_and(NOT has_function_privilege('authenticated',signature,'EXECUTE')) FROM recovery_191_functions WHERE allowed_role<>'authenticated'),'authenticated cannot execute Guest recovery');
SELECT ok((SELECT bool_and(NOT has_function_privilege('service_role',signature,'EXECUTE')) FROM recovery_191_functions WHERE allowed_role<>'service_role'),'service role cannot execute Branch Admin or internal engine');
SELECT ok((SELECT bool_and(NOT EXISTS(SELECT 1 FROM aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a WHERE a.grantee=0 AND a.privilege_type='EXECUTE')) FROM recovery_191_functions f JOIN pg_proc p ON p.oid=to_regprocedure(f.signature)),'PUBLIC has no recovery EXECUTE');
SELECT ok(pg_get_functiondef('public.regenerate_branch_admin_walk_in_claim_credential(uuid,integer)'::regprocedure) LIKE '%public.swiftpress_claim_token_encryption_key()%' AND pg_get_functiondef('public.regenerate_branch_admin_walk_in_claim_credential(uuid,integer)'::regprocedure) NOT LIKE '%app.settings.jwt_secret%' AND pg_get_functiondef('public.regenerate_branch_admin_walk_in_claim_credential(uuid,integer)'::regprocedure) NOT LIKE '%vault.%','regeneration uses protected key helper without JWT secret or direct Vault read');

CREATE TEMP TABLE recovery_191_branches(label text PRIMARY KEY, branch_id uuid, admin_id uuid);
CREATE TEMP TABLE recovery_191_orders(label text PRIMARY KEY, order_id uuid, guest_id uuid, branch_id uuid, service_code text, pin text);
GRANT SELECT ON recovery_191_branches, recovery_191_orders TO authenticated, service_role;

ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.payments DISABLE TRIGGER USER;
ALTER TABLE public.claim_tokens DISABLE TRIGGER USER;

CREATE FUNCTION pg_temp.recovery_191_branch(p_label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE b uuid:=gen_random_uuid(); a uuid:=gen_random_uuid();
BEGIN
 INSERT INTO public.branches(id,name,address,is_active) VALUES(b,'Recovery 191 '||p_label,'Test Address',true);
 INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES(a,'authenticated','authenticated',p_label||'@recovery-191.invalid','',now(),'{}','{}',now(),now());
 INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES(a,'Recovery Admin '||p_label,'branch_admin',b,true);
 INSERT INTO recovery_191_branches VALUES(p_label,b,a);
END;$f$;

CREATE FUNCTION pg_temp.recovery_191_order(p_label text,p_branch text,p_service text,p_type public.order_type,p_status public.order_status,p_paid boolean,p_session_status public.guest_session_status DEFAULT 'terminated') RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE b uuid; a uuid; g uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); o uuid:=gen_random_uuid(); c uuid; v_pin text:='617191';
BEGIN
 SELECT branch_id,admin_id INTO b,a FROM recovery_191_branches WHERE label=p_branch;
 IF p_type='registered' THEN c:='00000000-0000-0000-0000-000000191099'; g:=NULL; END IF;
 IF g IS NOT NULL THEN
   INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at,anchored_at,fallback_expires_at,terminated_at,termination_reason,sanitized_at,created_at)
   VALUES(g,b,CASE WHEN p_session_status='terminated' THEN 'sanitized:'||g::text ELSE extensions.crypt(repeat('a',64),extensions.gen_salt('bf',10)) END,p_session_status,now()+interval '1 hour',CASE WHEN p_session_status='open' THEN NULL ELSE now()-interval '1 hour' END,CASE WHEN p_session_status='open' THEN NULL WHEN p_session_status='anchored' THEN now()+interval '71 hours' ELSE now()-interval '30 minutes' END,CASE WHEN p_session_status='terminated' THEN now()-interval '20 minutes' END,CASE WHEN p_session_status='terminated' THEN 'fallback_timeout'::public.guest_session_termination_reason END,CASE WHEN p_session_status='terminated' THEN now()-interval '20 minutes' END,now()-interval '2 hours');
 END IF;
 INSERT INTO public.order_submissions(id,branch_id,customer_id,guest_session_id,service_code,order_type,status,paper_size,quantity,total_pages,subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at)
 VALUES(s,b,c,g,p_service,p_type,'converted',CASE WHEN p_service IN ('photo_print','tarpaulin_printing') THEN NULL ELSE 'a4'::public.paper_size END,1,CASE WHEN p_service IN ('photo_print','tarpaulin_printing') THEN NULL ELSE 1 END,10,10,'{}',now()-interval '1 hour');
 INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,guest_session_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,created_at,confirmed_at,processing_started_at,ready_at)
 VALUES(o,'REC-191-'||p_label,s,b,c,g,p_service,p_type,p_status,CASE WHEN p_service='tarpaulin_printing' THEN 'tarpaulin'::public.queue_lane ELSE 'standard'::public.queue_lane END,1,CASE WHEN p_service IN ('photo_print','tarpaulin_printing') THEN NULL ELSE 'a4'::public.paper_size END,CASE WHEN p_service IN ('photo_print','tarpaulin_printing') THEN NULL ELSE 1 END,10,'Recovery Customer',p_service,'{}',now()-interval '1 hour',CASE WHEN p_status<>'pending' THEN now()-interval '50 minutes' END,CASE WHEN p_status IN ('processing','ready_for_claiming') THEN now()-interval '40 minutes' END,CASE WHEN p_status='ready_for_claiming' THEN now()-interval '30 minutes' END);
 INSERT INTO public.payments(id,submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at)
 VALUES(gen_random_uuid(),s,o,b,'cash',CASE WHEN p_paid THEN 'successful'::public.payment_status ELSE 'pending'::public.payment_status END,10,'recovery-191-'||p_label,CASE WHEN p_paid THEN now()-interval '50 minutes' END);
 IF p_status='ready_for_claiming' THEN
   INSERT INTO public.claim_tokens(order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint,generated_by)
   VALUES(o,1,'active',extensions.crypt(v_pin,extensions.gen_salt('bf',10)),pg_catalog.encode(extensions.pgp_sym_encrypt(v_pin,repeat('z',64),'cipher-algo=aes256,compress-algo=0'),'base64'),pg_catalog.substr(pg_catalog.encode(extensions.digest(v_pin,'sha256'),'hex'),1,12),a);
 END IF;
 INSERT INTO recovery_191_orders VALUES(p_label,o,g,b,p_service,v_pin);
 RETURN o;
END;$f$;

SELECT pg_temp.recovery_191_branch('A');
SELECT pg_temp.recovery_191_branch('B');
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-0000-0000-000000191099','authenticated','authenticated','customer@recovery-191.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-0000-0000-000000191099','Recovery Customer','customer',true);
SELECT pg_temp.recovery_191_order('anchor','A','bw_print','walk_in','pending',false,'anchored');
SELECT pg_temp.recovery_191_order('other-anchor','A','bw_print','walk_in','pending',false,'anchored');
SELECT pg_temp.recovery_191_order('open','A','bw_print','walk_in','pending',false,'open');
SELECT pg_temp.recovery_191_order('expired','A','bw_print','walk_in','pending',false,'anchored');
UPDATE public.guest_sessions SET fallback_expires_at=now()-interval '30 minutes'
WHERE id=(SELECT guest_id FROM recovery_191_orders WHERE label='expired');
SELECT pg_temp.recovery_191_order('book','A','book_binding','walk_in','ready_for_claiming',true);
SELECT pg_temp.recovery_191_order('color','A','colored_print','walk_in','ready_for_claiming',true);
SELECT pg_temp.recovery_191_order('photo','A','photo_print','walk_in','ready_for_claiming',true);
SELECT pg_temp.recovery_191_order('bw','A','bw_print','walk_in','ready_for_claiming',true);
SELECT pg_temp.recovery_191_order('cross','B','bw_print','walk_in','ready_for_claiming',true);
SELECT pg_temp.recovery_191_order('registered','A','bw_print','registered','ready_for_claiming',true);
SELECT pg_temp.recovery_191_order('unpaid','A','bw_print','walk_in','ready_for_claiming',false);
SELECT pg_temp.recovery_191_order('confirmed','A','bw_print','walk_in','confirmed',true);
SELECT pg_temp.recovery_191_order('tarp','A','tarpaulin_printing','registered','ready_for_claiming',true);

ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.payments ENABLE TRIGGER USER;
ALTER TABLE public.claim_tokens ENABLE TRIGGER USER;

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is((public.recover_guest_canonical_order((SELECT guest_id FROM recovery_191_orders WHERE label='anchor'),repeat('a',64))->>'order_id'),(SELECT order_id::text FROM recovery_191_orders WHERE label='anchor'),'anchored Guest recovers canonical order without order ID');
SELECT is((public.recover_guest_canonical_order((SELECT guest_id FROM recovery_191_orders WHERE label='anchor'),repeat('a',64))->>'order_reference'),'REC-191-anchor','recovery reuses canonical tracking reference');
SELECT is((public.recover_guest_canonical_order((SELECT guest_id FROM recovery_191_orders WHERE label='anchor'),repeat('a',64))->>'status'),'pending','recovery reuses canonical tracking status');
SELECT throws_ok(format('SELECT public.recover_guest_canonical_order(%L,%L)',(SELECT guest_id FROM recovery_191_orders WHERE label='anchor'),repeat('b',64)),'28000',NULL,'wrong Guest token rejected');
SELECT throws_ok(format('SELECT public.recover_guest_canonical_order(%L,%L)',(SELECT guest_id FROM recovery_191_orders WHERE label='book'),repeat('a',64)),'28000',NULL,'terminated sanitized Guest session rejected');
SELECT throws_ok(format('SELECT public.recover_guest_canonical_order(%L,%L)',(SELECT guest_id FROM recovery_191_orders WHERE label='expired'),repeat('a',64)),'28000',NULL,'expired anchored Guest credential rejected');
SELECT throws_ok(format('SELECT public.recover_guest_canonical_order(%L,%L)',(SELECT guest_id FROM recovery_191_orders WHERE label='open'),repeat('a',64)),'P0002',NULL,'open nonanchored session cannot recover');
SELECT is((public.recover_guest_canonical_order((SELECT guest_id FROM recovery_191_orders WHERE label='other-anchor'),repeat('a',64))->>'order_id'),(SELECT order_id::text FROM recovery_191_orders WHERE label='other-anchor'),'each anchored session resolves only its own canonical order');
RESET ROLE;
SELECT is((SELECT status::text FROM public.orders WHERE id=(SELECT order_id FROM recovery_191_orders WHERE label='anchor')),'pending','Guest recovery did not mutate order');
SELECT is((SELECT status::text FROM public.payments WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='anchor')),'pending','Guest recovery did not mutate payment');
SELECT is((SELECT status::text FROM public.guest_sessions WHERE id=(SELECT guest_id FROM recovery_191_orders WHERE label='anchor')),'anchored','Guest recovery did not mutate session');
SELECT is((SELECT count(*) FROM public.claim_tokens WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='anchor')),0::bigint,'Guest recovery did not create claim token');
SELECT is((SELECT count(*) FROM public.release_records WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='anchor')),0::bigint,'Guest recovery did not append audit');

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM recovery_191_branches WHERE label='A'),true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_branch_admin_walk_in_claim_recovery_state((SELECT order_id FROM recovery_191_orders WHERE label='book'))->>'generation_number')::integer,1,'assigned admin sees generation one despite expired Guest session');
SELECT is((SELECT array_agg(key ORDER BY key) FROM jsonb_object_keys(public.get_branch_admin_walk_in_claim_recovery_state((SELECT order_id FROM recovery_191_orders WHERE label='book'))) key),ARRAY['generation_number','order_id','order_reference','service_code']::text[],'read state contains only safe fields');
SELECT throws_ok(format('SELECT public.get_branch_admin_walk_in_claim_recovery_state(%L)',(SELECT order_id FROM recovery_191_orders WHERE label='cross')),'P0002',NULL,'cross branch recovery read rejected');
SELECT throws_ok(format('SELECT public.get_branch_admin_walk_in_claim_recovery_state(%L)',(SELECT order_id FROM recovery_191_orders WHERE label='registered')),'P0002',NULL,'Registered order rejected');
SELECT throws_ok(format('SELECT public.get_branch_admin_walk_in_claim_recovery_state(%L)',(SELECT order_id FROM recovery_191_orders WHERE label='unpaid')),'P0002',NULL,'unpaid Walk-in rejected');
SELECT throws_ok(format('SELECT public.get_branch_admin_walk_in_claim_recovery_state(%L)',(SELECT order_id FROM recovery_191_orders WHERE label='confirmed')),'P0002',NULL,'wrong status rejected');
SELECT throws_ok(format('SELECT public.get_branch_admin_walk_in_claim_recovery_state(%L)',(SELECT order_id FROM recovery_191_orders WHERE label='tarp')),'P0002',NULL,'Tarpaulin rejected');
SELECT throws_ok(format('SELECT public.regenerate_branch_admin_walk_in_claim_credential(%L,1)',(SELECT order_id FROM recovery_191_orders WHERE label='cross')),'P0002',NULL,'cross branch regeneration rejected');
SELECT throws_ok(format('SELECT public.regenerate_branch_admin_walk_in_claim_credential(%L,1)',(SELECT order_id FROM recovery_191_orders WHERE label='unpaid')),'P0002',NULL,'unpaid regeneration rejected');
SELECT throws_ok(format('SELECT public.regenerate_branch_admin_walk_in_claim_credential(%L,1)',(SELECT order_id FROM recovery_191_orders WHERE label='registered')),'P0002',NULL,'Registered Ready order regeneration rejected');
SELECT throws_ok(format('SELECT public.regenerate_branch_admin_walk_in_claim_credential(%L,1)',(SELECT order_id FROM recovery_191_orders WHERE label='confirmed')),'P0002',NULL,'Confirmed Walk-in order regeneration rejected');
SELECT throws_ok(format('SELECT public.regenerate_branch_admin_walk_in_claim_credential(%L,1)',(SELECT order_id FROM recovery_191_orders WHERE label='tarp')),'P0002',NULL,'Tarpaulin order regeneration rejected');
RESET ROLE;

INSERT INTO public.branch_inventory(branch_id,inventory_item_id,quantity_on_hand,minimum_threshold)
SELECT b.branch_id,i.id,10000,0 FROM recovery_191_branches b CROSS JOIN public.inventory_items i
WHERE b.label='A' AND i.is_active
ON CONFLICT(branch_id,inventory_item_id) DO UPDATE SET quantity_on_hand=excluded.quantity_on_hand;

CREATE TEMP TABLE recovery_191_before AS SELECT
 (SELECT count(*) FROM public.order_status_history WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book')) history_count,
 (SELECT count(*) FROM public.inventory_transactions WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book')) inventory_count,
 (SELECT count(*) FROM public.queue_entries WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book')) queue_count,
 (SELECT count(*) FROM public.order_files WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book')) file_count,
 (SELECT to_jsonb(p) FROM public.payments p WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book')) payment,
 (SELECT to_jsonb(g) FROM public.guest_sessions g WHERE id=(SELECT guest_id FROM recovery_191_orders WHERE label='book')) guest;

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM recovery_191_branches WHERE label='A'),true);
SET LOCAL ROLE authenticated;
CREATE TEMP TABLE recovery_191_result AS SELECT public.regenerate_branch_admin_walk_in_claim_credential((SELECT order_id FROM recovery_191_orders WHERE label='book'),1) value;
GRANT SELECT ON recovery_191_result TO authenticated;
SELECT throws_ok(format('SELECT public.regenerate_branch_admin_walk_in_claim_credential(%L,1)',(SELECT order_id FROM recovery_191_orders WHERE label='book')),'40001',NULL,'stale generation replay fails closed');
RESET ROLE;

SELECT is((SELECT (value->>'generation_number')::integer FROM recovery_191_result),2,'regeneration returns generation two');
SELECT is((SELECT value->>'order_reference' FROM recovery_191_result),'REC-191-book','regeneration returns the canonical order reference');
SELECT is((SELECT value->>'service_code' FROM recovery_191_result),'book_binding','regeneration returns the canonical service');
SELECT ok((SELECT value->>'token' ~ '^[0-9]{6}$' AND value->>'token'<>'617191' FROM recovery_191_result),'new six digit PIN differs from prior PIN');
SELECT ok((SELECT count(*)=1 AND bool_and(status='invalidated' AND encrypted_token IS NULL AND invalidation_reason='regenerated' AND invalidated_by=(SELECT admin_id FROM recovery_191_branches WHERE label='A')) FROM public.claim_tokens WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book') AND generation_number=1),'old credential is invalidated and ciphertext cleared');
SELECT ok((SELECT count(*)=1 AND bool_and(status='active' AND encrypted_token IS NOT NULL AND generated_by=(SELECT admin_id FROM recovery_191_branches WHERE label='A')) FROM public.claim_tokens WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book') AND generation_number=2),'one generated credential is active');
SELECT ok((SELECT extensions.crypt((SELECT value->>'token' FROM recovery_191_result),token_hash)=token_hash FROM public.claim_tokens WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book') AND generation_number=2),'new credential hash matches the immediate regeneration response');
SELECT is((SELECT count(*) FROM public.claim_tokens WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book') AND generation_number=3),0::bigint,'stale replay created no generation three');
SELECT ok((SELECT count(*)=1 AND bool_and(action_type='token_regenerated' AND verification_method IS NULL AND performed_by=(SELECT admin_id FROM recovery_191_branches WHERE label='A') AND branch_id=(SELECT branch_id FROM recovery_191_branches WHERE label='A') AND order_reference_snapshot='REC-191-book' AND token_fingerprint=(SELECT token_fingerprint FROM public.claim_tokens WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book') AND generation_number=2) AND metadata->>'recovery_reason'='guest_access_unavailable' AND metadata::text NOT LIKE '%'||(SELECT value->>'token' FROM recovery_191_result)||'%') FROM public.release_records WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book')),'one safe append-only regeneration audit with new fingerprint');
SELECT is((SELECT status::text FROM public.orders WHERE id=(SELECT order_id FROM recovery_191_orders WHERE label='book')),'ready_for_claiming','regeneration does not release order');
SELECT is((SELECT count(*) FROM public.order_status_history WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book')),(SELECT history_count FROM recovery_191_before),'regeneration does not add status history');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book')),(SELECT inventory_count FROM recovery_191_before),'regeneration does not deduct inventory');
SELECT is((SELECT count(*) FROM public.queue_entries WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book')),(SELECT queue_count FROM recovery_191_before),'regeneration does not mutate queue');
SELECT is((SELECT count(*) FROM public.order_files WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book')),(SELECT file_count FROM recovery_191_before),'regeneration does not mutate files');
SELECT is((SELECT count(*) FROM public.notifications WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book')),0::bigint,'regeneration creates no notification');
SELECT is((SELECT to_jsonb(p) FROM public.payments p WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book')),(SELECT payment FROM recovery_191_before),'regeneration does not mutate payment');
SELECT is((SELECT to_jsonb(g) FROM public.guest_sessions g WHERE id=(SELECT guest_id FROM recovery_191_orders WHERE label='book')),(SELECT guest FROM recovery_191_before),'expired sanitized session remains unchanged');

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM recovery_191_branches WHERE label='A'),true);
SET LOCAL ROLE authenticated;
SELECT is(public.match_branch_admin_claim_credential('617191',(SELECT order_id FROM recovery_191_orders WHERE label='book'))->>'reason','no_match','old PIN cannot match');
SELECT is(public.match_branch_admin_claim_credential((SELECT value->>'token' FROM recovery_191_result),(SELECT order_id FROM recovery_191_orders WHERE label='book'))->>'matched','true','new PIN matches existing verifier');
SELECT is(public.release_book_binding_order((SELECT order_id FROM recovery_191_orders WHERE label='book'),(SELECT value->>'token' FROM recovery_191_result),'pin_entry')->>'status','completed','existing Book Binding release accepts generation two');
RESET ROLE;
SELECT is((SELECT status::text FROM public.orders WHERE id=(SELECT order_id FROM recovery_191_orders WHERE label='book')),'completed','normal release completes order');
SELECT ok((SELECT status='invalidated' AND invalidation_reason='order_completed' FROM public.claim_tokens WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book') AND generation_number=2),'normal release invalidates generation two');
SELECT ok((SELECT count(*)=1 AND bool_and(action_type='order_released') FROM public.release_records WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book') AND action_type='order_released'),'normal release appends release audit');
SELECT ok((SELECT count(*)>0 FROM public.inventory_transactions WHERE order_id=(SELECT order_id FROM recovery_191_orders WHERE label='book')),'normal release performs configured inventory deduction');

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM recovery_191_branches WHERE label='A'),true);
SET LOCAL ROLE authenticated;
CREATE TEMP TABLE recovery_191_other AS SELECT label, public.regenerate_branch_admin_walk_in_claim_credential(order_id,1) value FROM recovery_191_orders WHERE label IN ('bw','color','photo');
RESET ROLE;
SELECT is((SELECT count(*) FROM recovery_191_other WHERE (value->>'generation_number')::integer=2 AND value->>'token' ~ '^[0-9]{6}$'),3::bigint,'one shared regeneration accepts other three Standard services');
SELECT ok((SELECT count(*)=3 AND bool_and(status='active') FROM public.claim_tokens WHERE order_id IN (SELECT order_id FROM recovery_191_orders WHERE label IN ('bw','color','photo')) AND generation_number=2),'all four supported services now have generation two');

SELECT * FROM finish();
ROLLBACK;
