\set ON_ERROR_STOP on
BEGIN;
-- Repeat the coordinator's identity and fixture guards inside this transaction
-- so direct setup execution cannot write over existing fixture records.
DO $guard$ BEGIN
 IF EXISTS(SELECT 1 FROM public.profiles WHERE role='super_admin'::public.user_role AND is_active)
 THEN RAISE EXCEPTION 'Unexpected active Super Admin; fixture setup refused' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM public.branches WHERE id BETWEEN '00000000-0000-4000-8000-000000208001' AND '00000000-0000-4000-8000-000000208003')
    OR EXISTS(SELECT 1 FROM auth.users WHERE id BETWEEN '00000000-0000-4000-8000-000000208011' AND '00000000-0000-4000-8000-000000208015'
      OR email IN ('qa208-source@example.invalid','qa208-destination@example.invalid','qa208-super@example.invalid','qa208-other@example.invalid','qa208-customer@example.invalid'))
    OR EXISTS(SELECT 1 FROM public.profiles WHERE id BETWEEN '00000000-0000-4000-8000-000000208011' AND '00000000-0000-4000-8000-000000208015')
    OR EXISTS(SELECT 1 FROM public.inventory_items WHERE id BETWEEN '00000000-0000-4000-8000-000000208021' AND '00000000-0000-4000-8000-000000208025'
      OR code IN ('qa208_restock','qa208_compete','qa208_duplicate','qa208_receipt','qa208_uncertain'))
    OR EXISTS(SELECT 1 FROM public.branch_inventory WHERE branch_id BETWEEN '00000000-0000-4000-8000-000000208001' AND '00000000-0000-4000-8000-000000208003')
    OR EXISTS(SELECT 1 FROM public.interbranch_stock_requests WHERE id BETWEEN '00000000-0000-4000-8000-000000208101' AND '00000000-0000-4000-8000-000000208106')
    OR EXISTS(SELECT 1 FROM public.interbranch_stock_events WHERE operation_id BETWEEN '00000000-0000-4000-8000-000000208101' AND '00000000-0000-4000-8000-000000208248'
      OR transfer_id BETWEEN '00000000-0000-4000-8000-000000208101' AND '00000000-0000-4000-8000-000000208106')
    OR EXISTS(SELECT 1 FROM public.inventory_transactions WHERE branch_id BETWEEN '00000000-0000-4000-8000-000000208001' AND '00000000-0000-4000-8000-000000208003'
      OR idempotency_key BETWEEN '00000000-0000-4000-8000-000000208201' AND '00000000-0000-4000-8000-000000208248'
      OR idempotency_key IN ('qa208-opening-qa208_compete','qa208-opening-qa208_duplicate','qa208-opening-qa208_receipt','qa208-opening-qa208_uncertain'))
 THEN RAISE EXCEPTION 'Fixture identity or code already exists; setup refused' USING ERRCODE='55000'; END IF;
END $guard$;
INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-4000-8000-000000208001','QA208 Source','QA208',true),
 ('00000000-0000-4000-8000-000000208002','QA208 Destination','QA208',true),
 ('00000000-0000-4000-8000-000000208003','QA208 Other','QA208',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('00000000-0000-4000-8000-000000208011','authenticated','authenticated','qa208-source@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000208012','authenticated','authenticated','qa208-destination@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000208013','authenticated','authenticated','qa208-super@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000208014','authenticated','authenticated','qa208-other@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000208015','authenticated','authenticated','qa208-customer@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-4000-8000-000000208011','QA208 Source','branch_admin','00000000-0000-4000-8000-000000208001',true),
 ('00000000-0000-4000-8000-000000208012','QA208 Destination','branch_admin','00000000-0000-4000-8000-000000208002',true),
 ('00000000-0000-4000-8000-000000208013','QA208 Super','super_admin',NULL,true),
 ('00000000-0000-4000-8000-000000208014','QA208 Other','branch_admin','00000000-0000-4000-8000-000000208003',true),
 ('00000000-0000-4000-8000-000000208015','QA208 Customer','customer',NULL,true);
INSERT INTO public.inventory_items(id,code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_active,is_provisional) VALUES
 ('00000000-0000-4000-8000-000000208021','qa208_restock','QA208 Restock','paper','sheet',NULL,1,0,true,false),
 ('00000000-0000-4000-8000-000000208022','qa208_compete','QA208 Compete','paper','sheet',NULL,1,0,true,false),
 ('00000000-0000-4000-8000-000000208023','qa208_duplicate','QA208 Duplicate','paper','sheet',NULL,1,0,true,false),
 ('00000000-0000-4000-8000-000000208024','qa208_receipt','QA208 Receipt','paper','sheet',NULL,1,0,true,false),
 ('00000000-0000-4000-8000-000000208025','qa208_uncertain','QA208 Uncertain','paper','sheet',NULL,1,0,true,false);
INSERT INTO public.branch_inventory(branch_id,inventory_item_id,quantity_on_hand,minimum_threshold)
SELECT b.id,i.id,0,0
FROM public.branches b CROSS JOIN public.inventory_items i
WHERE b.id IN ('00000000-0000-4000-8000-000000208001','00000000-0000-4000-8000-000000208002')
 AND i.id BETWEEN '00000000-0000-4000-8000-000000208021' AND '00000000-0000-4000-8000-000000208025'
ON CONFLICT(branch_id,inventory_item_id) DO NOTHING;
UPDATE public.branch_inventory SET quantity_on_hand=10
WHERE branch_id='00000000-0000-4000-8000-000000208001'
 AND inventory_item_id IN ('00000000-0000-4000-8000-000000208022','00000000-0000-4000-8000-000000208023','00000000-0000-4000-8000-000000208024','00000000-0000-4000-8000-000000208025');
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
SELECT b.branch_id,b.inventory_item_id,'system_adjustment',10,0,10,NULL,'qa208-opening-'||i.code,'QA208 isolated opening','{"source":"qa208_fixture"}'::jsonb
FROM public.branch_inventory b JOIN public.inventory_items i ON i.id=b.inventory_item_id
WHERE b.branch_id='00000000-0000-4000-8000-000000208001'
 AND i.id IN ('00000000-0000-4000-8000-000000208022','00000000-0000-4000-8000-000000208023','00000000-0000-4000-8000-000000208024','00000000-0000-4000-8000-000000208025');
-- Existing whitelisted package item; only its synthetic branch balance is new.
INSERT INTO public.branch_inventory(branch_id,inventory_item_id,quantity_on_hand,minimum_threshold)
SELECT '00000000-0000-4000-8000-000000208003',id,0,0 FROM public.inventory_items WHERE code='lamination_unit'
ON CONFLICT(branch_id,inventory_item_id) DO NOTHING;
DO $$ BEGIN
 IF (SELECT count(*) FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000208003' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='lamination_unit') AND quantity_on_hand=0)<>1
 THEN RAISE EXCEPTION 'Lamination unit prerequisite missing'; END IF;
END $$;
COMMIT;

-- Protected transfer setup. Transaction-local claims and role match Test 207.
BEGIN;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000208012',true);
SET LOCAL ROLE authenticated;
SELECT public.request_interbranch_stock('00000000-0000-4000-8000-000000208001','00000000-0000-4000-8000-000000208022','sheet',8,'00000000-0000-4000-8000-000000208101');
SELECT public.request_interbranch_stock('00000000-0000-4000-8000-000000208001','00000000-0000-4000-8000-000000208022','sheet',8,'00000000-0000-4000-8000-000000208102');
SELECT public.request_interbranch_stock('00000000-0000-4000-8000-000000208001','00000000-0000-4000-8000-000000208023','sheet',4,'00000000-0000-4000-8000-000000208103');
SELECT public.request_interbranch_stock('00000000-0000-4000-8000-000000208001','00000000-0000-4000-8000-000000208024','sheet',5,'00000000-0000-4000-8000-000000208104');
SELECT public.request_interbranch_stock('00000000-0000-4000-8000-000000208001','00000000-0000-4000-8000-000000208025','sheet',3,'00000000-0000-4000-8000-000000208105');
SELECT public.request_interbranch_stock('00000000-0000-4000-8000-000000208001','00000000-0000-4000-8000-000000208025','sheet',2,'00000000-0000-4000-8000-000000208106');
COMMIT;
BEGIN;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000208013',true);
SET LOCAL ROLE authenticated;
SELECT public.decide_interbranch_stock('00000000-0000-4000-8000-000000208101','approve',8,'00000000-0000-4000-8000-000000208111',NULL);
SELECT public.decide_interbranch_stock('00000000-0000-4000-8000-000000208102','approve',8,'00000000-0000-4000-8000-000000208112',NULL);
SELECT public.decide_interbranch_stock('00000000-0000-4000-8000-000000208103','approve',4,'00000000-0000-4000-8000-000000208113',NULL);
SELECT public.decide_interbranch_stock('00000000-0000-4000-8000-000000208104','approve',5,'00000000-0000-4000-8000-000000208114',NULL);
SELECT public.decide_interbranch_stock('00000000-0000-4000-8000-000000208105','approve',3,'00000000-0000-4000-8000-000000208115',NULL);
SELECT public.decide_interbranch_stock('00000000-0000-4000-8000-000000208106','approve',2,'00000000-0000-4000-8000-000000208116',NULL);
COMMIT;
