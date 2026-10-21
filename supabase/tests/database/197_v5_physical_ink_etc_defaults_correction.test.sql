BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
GRANT USAGE ON SCHEMA extensions TO swiftpress_inventory_finishing_owner;
SELECT plan(128);
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),(CASE WHEN to_regclass('public.interbranch_stock_requests') IS NOT NULL AND to_regclass('public.interbranch_stock_events') IS NOT NULL
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_requests') AND relkind='r')
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_events') AND relkind='r') THEN 43
 WHEN to_regclass('public.interbranch_stock_requests') IS NULL AND to_regclass('public.interbranch_stock_events') IS NULL THEN 41
 ELSE -1 END)::bigint,'exactly 43 public base tables with MR04 transfers');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_items WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink','tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink') AND is_active),'V5 does not activate inactive physical pools');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.branch_inventory b JOIN public.inventory_items i ON i.id=b.inventory_item_id WHERE i.code LIKE '%ink' AND b.quantity_on_hand<>0),'defaults fabricate no opening stock');
SELECT ok((SELECT bool_and(r.formula_parameters->>'physical_model_version'='5') FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink','tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink')),'inactive rules materialize V5 estimates without changing authority');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname LIKE 'swiftpress_v5_%' AND (has_function_privilege('anon',oid,'EXECUTE') OR has_function_privilege('authenticated',oid,'EXECUTE') OR has_function_privilege('service_role',oid,'EXECUTE'))),'V5 internal helpers have no gateway EXECUTE');
GRANT swiftpress_inventory_finishing_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET LOCAL ROLE swiftpress_inventory_finishing_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_v5_ink_defaults(),public.swiftpress_v5_ink_value(jsonb,numeric,numeric,numeric,boolean),public.swiftpress_v5_materialize_ink(text,jsonb,boolean),public.swiftpress_v5_rule_parameters(jsonb,text,text),public.swiftpress_v5_page_ink(jsonb,text,text,jsonb,integer) TO postgres;
RESET ROLE;
REVOKE swiftpress_inventory_finishing_owner FROM postgres;
SELECT is(public.swiftpress_v5_ink_value('null',0.0144,65,4,true)->>'source','system_default','legacy invalid null falls back deterministically');
SELECT is(public.swiftpress_v5_ink_value('0',0.0144,65,4,true)->>'source','system_default','legacy invalid 0 falls back deterministically');
SELECT throws_ok($$SELECT public.swiftpress_v5_ink_value('0',0.0144,65,4,false)$$,'22023',NULL::text,'invalid nonblank 0 rejects');
SELECT is(public.swiftpress_v5_ink_value('-1',0.0144,65,4,true)->>'source','system_default','legacy invalid -1 falls back deterministically');
SELECT throws_ok($$SELECT public.swiftpress_v5_ink_value('-1',0.0144,65,4,false)$$,'22023',NULL::text,'invalid nonblank -1 rejects');
SELECT is(public.swiftpress_v5_ink_value('9999999999',0.0144,65,4,true)->>'source','system_default','legacy invalid 9999999999 falls back deterministically');
SELECT throws_ok($$SELECT public.swiftpress_v5_ink_value('9999999999',0.0144,65,4,false)$$,'22023',NULL::text,'invalid nonblank 9999999999 rejects');
SELECT is(public.swiftpress_v5_ink_value('0.00001',0.0144,65,4,true)->>'source','system_default','legacy invalid 0.00001 falls back deterministically');
SELECT throws_ok($$SELECT public.swiftpress_v5_ink_value('0.00001',0.0144,65,4,false)$$,'22023',NULL::text,'invalid nonblank 0.00001 rejects');
SELECT is(public.swiftpress_v5_ink_value('"NaN"',0.0144,65,4,true)->>'source','system_default','legacy invalid "NaN" falls back deterministically');
SELECT throws_ok($$SELECT public.swiftpress_v5_ink_value('"NaN"',0.0144,65,4,false)$$,'22023',NULL::text,'invalid nonblank "NaN" rejects');
SELECT is(public.swiftpress_v5_ink_value('"Infinity"',0.0144,65,4,true)->>'source','system_default','legacy invalid "Infinity" falls back deterministically');
SELECT throws_ok($$SELECT public.swiftpress_v5_ink_value('"Infinity"',0.0144,65,4,false)$$,'22023',NULL::text,'invalid nonblank "Infinity" rejects');
SELECT is(public.swiftpress_v5_ink_value('"not numeric"',0.0144,65,4,true)->>'source','system_default','legacy invalid "not numeric" falls back deterministically');
SELECT throws_ok($$SELECT public.swiftpress_v5_ink_value('"not numeric"',0.0144,65,4,false)$$,'22023',NULL::text,'invalid nonblank "not numeric" rejects');
SELECT is(public.swiftpress_v5_ink_value('0.02',0.0144,65,4,true),'{"value":0.02,"source":"custom","provisional":true}'::jsonb,'sensible legacy custom is preserved');
SELECT is(public.swiftpress_v5_ink_value('0.02',0.0144,NULL,4,true)->>'source','system_default','missing trustworthy capacity uses default');
SELECT is(public.swiftpress_v5_ink_value(NULL,0.0144,65,4,false),'{"value":0.0144,"source":"system_default","default_version":1,"provisional":true}'::jsonb,'blank materializes exact versioned numeric default');
SELECT throws_ok($$SELECT public.swiftpress_v5_ink_value('20',0.0144,65,4,false)$$,'22023',NULL::text,'whole tier cannot exceed a container');
CREATE TEMP TABLE v5_config AS SELECT jsonb_object_agg(code,jsonb_build_object('container_type','bottle','capacity_ml',65,'minimum_threshold_ml',65)) value FROM unnest(ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink']) code;
UPDATE v5_config SET value=public.swiftpress_v5_materialize_ink('standard',value);
SELECT is((public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'bw_print','black_ink')->>'minimum_ml')::numeric,0.0144::numeric,'bw_print materializes canonical default');
SELECT is((public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','black_ink')->>'minimum_ml')::numeric,0.0087::numeric,'colored_print materializes canonical default');
SELECT is((public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'book_binding','black_ink')->>'total_ml_per_page')::numeric,0.0288::numeric,'book_binding materializes canonical default');
SELECT ok((SELECT bool_and((value->>'1x1')::numeric=0.0021) FROM jsonb_each((SELECT jsonb_object_agg(c,public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'photo_print',c)->'ml_per_piece') FROM unnest(ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink']) c))),'Photo 1x1 exact per-channel defaults');
SELECT ok((SELECT bool_and((value->>'2x2')::numeric=0.0083) FROM jsonb_each((SELECT jsonb_object_agg(c,public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'photo_print',c)->'ml_per_piece') FROM unnest(ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink']) c))),'Photo 2x2 exact per-channel defaults');
SELECT ok((SELECT bool_and((value->>'passport')::numeric=0.0051) FROM jsonb_each((SELECT jsonb_object_agg(c,public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'photo_print',c)->'ml_per_piece') FROM unnest(ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink']) c))),'Photo passport exact per-channel defaults');
SELECT ok((SELECT bool_and((value->>'loose_cute')::numeric=0.0125) FROM jsonb_each((SELECT jsonb_object_agg(c,public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'photo_print',c)->'ml_per_piece') FROM unnest(ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink']) c))),'Photo loose_cute exact per-channel defaults');
SELECT ok((SELECT bool_and((value->>'loose_wallet')::numeric=0.0182) FROM jsonb_each((SELECT jsonb_object_agg(c,public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'photo_print',c)->'ml_per_piece') FROM unnest(ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink']) c))),'Photo loose_wallet exact per-channel defaults');
SELECT ok((SELECT bool_and((value->>'loose_3r')::numeric=0.0365) FROM jsonb_each((SELECT jsonb_object_agg(c,public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'photo_print',c)->'ml_per_piece') FROM unnest(ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink']) c))),'Photo loose_3r exact per-channel defaults');
SELECT ok((SELECT bool_and((value->>'loose_4r')::numeric=0.05) FROM jsonb_each((SELECT jsonb_object_agg(c,public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'photo_print',c)->'ml_per_piece') FROM unnest(ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink']) c))),'Photo loose_4r exact per-channel defaults');
SELECT ok((SELECT bool_and((value->>'loose_5r')::numeric=0.0729) FROM jsonb_each((SELECT jsonb_object_agg(c,public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'photo_print',c)->'ml_per_piece') FROM unnest(ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink']) c))),'Photo loose_5r exact per-channel defaults');
SELECT ok((SELECT bool_and((value->>'loose_8r')::numeric=0.1667) FROM jsonb_each((SELECT jsonb_object_agg(c,public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'photo_print',c)->'ml_per_piece') FROM unnest(ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink']) c))),'Photo loose_8r exact per-channel defaults');
CREATE FUNCTION pg_temp.v5_snapshot(coverage numeric,classification text,black numeric DEFAULT 100) RETURNS jsonb LANGUAGE sql AS $f$ SELECT jsonb_build_object('page_analyses',jsonb_build_array(jsonb_build_object('black_coverage_pct',black,'colored_coverage_pct',coverage,'analysis_payload',jsonb_build_object('is_blank',classification='BLANK','page_classification',classification)))) $f$;
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(0,'MONOCHROME',0),'bw_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'bw_print','black_ink'),3),0.0432::numeric,'B&W physical tier at 0% times copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(0,'ACTUAL_COLOR',0),'colored_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','black_ink'),2),0.0174::numeric,'color black_ink tier at 0% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(0,'ACTUAL_COLOR',0),'colored_print','cyan_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','cyan_ink'),2),0.0174::numeric,'color cyan_ink tier at 0% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(0,'ACTUAL_COLOR',0),'colored_print','magenta_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','magenta_ink'),2),0.0174::numeric,'color magenta_ink tier at 0% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(0,'ACTUAL_COLOR',0),'colored_print','yellow_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','yellow_ink'),2),0.0174::numeric,'color yellow_ink tier at 0% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(0,'MONOCHROME',25),'bw_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'bw_print','black_ink'),3),0.0432::numeric,'B&W physical tier at 25% times copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(25,'ACTUAL_COLOR',0),'colored_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','black_ink'),2),0.0174::numeric,'color black_ink tier at 25% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(25,'ACTUAL_COLOR',0),'colored_print','cyan_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','cyan_ink'),2),0.0174::numeric,'color cyan_ink tier at 25% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(25,'ACTUAL_COLOR',0),'colored_print','magenta_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','magenta_ink'),2),0.0174::numeric,'color magenta_ink tier at 25% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(25,'ACTUAL_COLOR',0),'colored_print','yellow_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','yellow_ink'),2),0.0174::numeric,'color yellow_ink tier at 25% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(0,'MONOCHROME',25.01),'bw_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'bw_print','black_ink'),3),0.0864::numeric,'B&W physical tier at 25.01% times copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(25.01,'ACTUAL_COLOR',0),'colored_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','black_ink'),2),0.0348::numeric,'color black_ink tier at 25.01% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(25.01,'ACTUAL_COLOR',0),'colored_print','cyan_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','cyan_ink'),2),0.0348::numeric,'color cyan_ink tier at 25.01% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(25.01,'ACTUAL_COLOR',0),'colored_print','magenta_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','magenta_ink'),2),0.0348::numeric,'color magenta_ink tier at 25.01% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(25.01,'ACTUAL_COLOR',0),'colored_print','yellow_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','yellow_ink'),2),0.0348::numeric,'color yellow_ink tier at 25.01% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(0,'MONOCHROME',50),'bw_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'bw_print','black_ink'),3),0.0864::numeric,'B&W physical tier at 50% times copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(50,'ACTUAL_COLOR',0),'colored_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','black_ink'),2),0.0348::numeric,'color black_ink tier at 50% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(50,'ACTUAL_COLOR',0),'colored_print','cyan_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','cyan_ink'),2),0.0348::numeric,'color cyan_ink tier at 50% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(50,'ACTUAL_COLOR',0),'colored_print','magenta_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','magenta_ink'),2),0.0348::numeric,'color magenta_ink tier at 50% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(50,'ACTUAL_COLOR',0),'colored_print','yellow_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','yellow_ink'),2),0.0348::numeric,'color yellow_ink tier at 50% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(0,'MONOCHROME',50.01),'bw_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'bw_print','black_ink'),3),0.1296::numeric,'B&W physical tier at 50.01% times copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(50.01,'ACTUAL_COLOR',0),'colored_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','black_ink'),2),0.0522::numeric,'color black_ink tier at 50.01% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(50.01,'ACTUAL_COLOR',0),'colored_print','cyan_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','cyan_ink'),2),0.0522::numeric,'color cyan_ink tier at 50.01% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(50.01,'ACTUAL_COLOR',0),'colored_print','magenta_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','magenta_ink'),2),0.0522::numeric,'color magenta_ink tier at 50.01% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(50.01,'ACTUAL_COLOR',0),'colored_print','yellow_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','yellow_ink'),2),0.0522::numeric,'color yellow_ink tier at 50.01% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(0,'MONOCHROME',75),'bw_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'bw_print','black_ink'),3),0.1296::numeric,'B&W physical tier at 75% times copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(75,'ACTUAL_COLOR',0),'colored_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','black_ink'),2),0.0522::numeric,'color black_ink tier at 75% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(75,'ACTUAL_COLOR',0),'colored_print','cyan_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','cyan_ink'),2),0.0522::numeric,'color cyan_ink tier at 75% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(75,'ACTUAL_COLOR',0),'colored_print','magenta_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','magenta_ink'),2),0.0522::numeric,'color magenta_ink tier at 75% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(75,'ACTUAL_COLOR',0),'colored_print','yellow_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','yellow_ink'),2),0.0522::numeric,'color yellow_ink tier at 75% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(0,'MONOCHROME',75.01),'bw_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'bw_print','black_ink'),3),0.1728::numeric,'B&W physical tier at 75.01% times copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(75.01,'ACTUAL_COLOR',0),'colored_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','black_ink'),2),0.0696::numeric,'color black_ink tier at 75.01% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(75.01,'ACTUAL_COLOR',0),'colored_print','cyan_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','cyan_ink'),2),0.0696::numeric,'color cyan_ink tier at 75.01% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(75.01,'ACTUAL_COLOR',0),'colored_print','magenta_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','magenta_ink'),2),0.0696::numeric,'color magenta_ink tier at 75.01% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(75.01,'ACTUAL_COLOR',0),'colored_print','yellow_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','yellow_ink'),2),0.0696::numeric,'color yellow_ink tier at 75.01% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(0,'MONOCHROME',100),'bw_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'bw_print','black_ink'),3),0.1728::numeric,'B&W physical tier at 100% times copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(100,'ACTUAL_COLOR',0),'colored_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','black_ink'),2),0.0696::numeric,'color black_ink tier at 100% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(100,'ACTUAL_COLOR',0),'colored_print','cyan_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','cyan_ink'),2),0.0696::numeric,'color cyan_ink tier at 100% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(100,'ACTUAL_COLOR',0),'colored_print','magenta_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','magenta_ink'),2),0.0696::numeric,'color magenta_ink tier at 100% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(100,'ACTUAL_COLOR',0),'colored_print','yellow_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','yellow_ink'),2),0.0696::numeric,'color yellow_ink tier at 100% ignores grayscale K and multiplies copies');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(100,'BLANK'),'colored_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','black_ink'),3),0::numeric,'blank consumes zero black_ink');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(100,'MONOCHROME',50),'colored_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','black_ink'),1),0.0288::numeric,'monochrome uses Black-only B&W tier black_ink');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(100,'BLANK'),'colored_print','cyan_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','cyan_ink'),3),0::numeric,'blank consumes zero cyan_ink');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(100,'MONOCHROME',50),'colored_print','cyan_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','cyan_ink'),1),0::numeric,'monochrome uses Black-only B&W tier cyan_ink');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(100,'BLANK'),'colored_print','magenta_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','magenta_ink'),3),0::numeric,'blank consumes zero magenta_ink');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(100,'MONOCHROME',50),'colored_print','magenta_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','magenta_ink'),1),0::numeric,'monochrome uses Black-only B&W tier magenta_ink');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(100,'BLANK'),'colored_print','yellow_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','yellow_ink'),3),0::numeric,'blank consumes zero yellow_ink');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(100,'MONOCHROME',50),'colored_print','yellow_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','yellow_ink'),1),0::numeric,'monochrome uses Black-only B&W tier yellow_ink');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(25,'SCANNED',100),'colored_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'colored_print','black_ink'),1),0.0087::numeric,'scanned compatibility follows actual-color policy');
SELECT is(public.swiftpress_v5_page_ink(pg_temp.v5_snapshot(100,'BLANK'),'bw_print','black_ink',public.swiftpress_v5_rule_parameters((SELECT value FROM v5_config),'bw_print','black_ink'),3),0::numeric,'B&W blank consumes zero');
SELECT ok((SELECT bool_and(minimum_duration_seconds=6 AND maximum_duration_seconds=6) FROM public.etc_baselines WHERE service_code='bw_print' AND baseline_type='service_per_page' AND is_active),'V5 bw_print print seconds');
SELECT ok((SELECT bool_and(minimum_duration_seconds=12 AND maximum_duration_seconds=12) FROM public.etc_baselines WHERE service_code='colored_print' AND baseline_type='service_per_page' AND is_active),'V5 colored_print print seconds');
SELECT ok((SELECT bool_and(minimum_duration_seconds=12 AND maximum_duration_seconds=12) FROM public.etc_baselines WHERE service_code='book_binding' AND baseline_type='service_per_page' AND is_active),'V5 book_binding print seconds');
SELECT ok((SELECT bool_and(minimum_duration_seconds=60 AND maximum_duration_seconds=60) FROM public.etc_baselines WHERE service_code='bw_print' AND baseline_type='service_setup' AND is_active),'preserves bw_print setup/manual labor');
SELECT ok((SELECT bool_and(minimum_duration_seconds=60 AND maximum_duration_seconds=60) FROM public.etc_baselines WHERE service_code='colored_print' AND baseline_type='service_setup' AND is_active),'preserves colored_print setup/manual labor');
SELECT ok((SELECT bool_and(minimum_duration_seconds=900 AND maximum_duration_seconds=900) FROM public.etc_baselines WHERE service_code='book_binding' AND baseline_type='service_setup' AND is_active),'preserves book_binding setup/manual labor');
SELECT is((SELECT (configuration->>'per_set_seconds')::integer FROM public.photo_print_options WHERE code='package_1x1'),90,'Photo package_1x1 production seconds');
SELECT is((SELECT (configuration->>'per_set_seconds')::integer FROM public.photo_print_options WHERE code='package_2x2'),90,'Photo package_2x2 production seconds');
SELECT is((SELECT (configuration->>'per_set_seconds')::integer FROM public.photo_print_options WHERE code='package_passport'),90,'Photo package_passport production seconds');
SELECT is((SELECT (configuration->>'per_set_seconds')::integer FROM public.photo_print_options WHERE code='package_combination'),90,'Photo package_combination production seconds');
SELECT is((SELECT (configuration->>'per_piece_seconds')::integer FROM public.photo_print_options WHERE code='loose_cute'),45,'Photo loose_cute production seconds');
SELECT is((SELECT (configuration->>'per_piece_seconds')::integer FROM public.photo_print_options WHERE code='loose_wallet'),45,'Photo loose_wallet production seconds');
SELECT is((SELECT (configuration->>'per_piece_seconds')::integer FROM public.photo_print_options WHERE code='loose_3r'),60,'Photo loose_3r production seconds');
SELECT is((SELECT (configuration->>'per_piece_seconds')::integer FROM public.photo_print_options WHERE code='loose_4r'),90,'Photo loose_4r production seconds');
SELECT is((SELECT (configuration->>'per_piece_seconds')::integer FROM public.photo_print_options WHERE code='loose_5r'),120,'Photo loose_5r production seconds');
SELECT is((SELECT (configuration->>'per_piece_seconds')::integer FROM public.photo_print_options WHERE code='loose_8r'),180,'Photo loose_8r production seconds');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.etc_baselines WHERE service_code='photo_print' AND baseline_code IN ('photo_print_per_piece','photo_print_package_preparation') AND is_active),'no stale editable generic Photo ETC source');
SELECT ok((SELECT bool_and(calculation_mode='production_window' AND minimum_duration_seconds=86400 AND maximum_duration_seconds=86400) FROM public.etc_baselines WHERE service_code='tarpaulin_printing' AND calculation_mode='production_window' AND is_active),'Tarpaulin retains one-day production window');
INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000197001','V5 QA','QA',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) SELECT ('00000000-0000-4000-8000-00000019701'||n)::uuid,'authenticated','authenticated','v5-'||n||'@example.invalid','',now(),'{}','{}',now(),now() FROM generate_series(1,2) n;
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES ('00000000-0000-4000-8000-000000197011','Customer','customer',NULL,true),('00000000-0000-4000-8000-000000197012','Staff','branch_admin','00000000-0000-4000-8000-000000197001',true);
CREATE TEMP TABLE v5_fixture(super_admin_id uuid NOT NULL);
DO $fixture$
DECLARE v_super_admin_id uuid;
BEGIN
  SELECT id INTO v_super_admin_id FROM public.profiles
  WHERE role='super_admin' AND is_active ORDER BY id LIMIT 1;
  IF v_super_admin_id IS NULL THEN
    v_super_admin_id:='00000000-0000-4000-8000-000000197013';
    INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
    VALUES(v_super_admin_id,'authenticated','authenticated','v5-3@example.invalid','',now(),'{}','{}',now(),now());
    INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
    VALUES(v_super_admin_id,'Super','super_admin',NULL,true);
  END IF;
  INSERT INTO v5_fixture(super_admin_id) VALUES(v_super_admin_id);
END;
$fixture$;
CREATE TEMP TABLE v5_input AS SELECT jsonb_object_agg(code,jsonb_build_object('container_type','bottle','capacity_ml',65,'minimum_threshold_ml',65)) configuration FROM unnest(ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink']) code;
CREATE TEMP TABLE v5_openings AS SELECT jsonb_agg(jsonb_build_object('branch_id',id,'black_ink',0,'cyan_ink',0,'magenta_ink',0,'yellow_ink',0)) value FROM public.branches;
CREATE TEMP TABLE v5_tarp AS SELECT jsonb_object_agg('tarpaulin_'||code,jsonb_build_object('container_type','pack','capacity_ml',800,'minimum_threshold_ml',800)) configuration FROM unnest(ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink']) code;
CREATE TEMP TABLE v5_tarp_openings AS SELECT jsonb_agg(jsonb_build_object('branch_id',id,'tarpaulin_black_ink',0,'tarpaulin_cyan_ink',0,'tarpaulin_magenta_ink',0,'tarpaulin_yellow_ink',0)) value FROM public.branches;
-- 800 mL here is an explicit synthetic package fixture, not a seeded shop fact.
GRANT SELECT ON v5_tarp,v5_tarp_openings TO authenticated;
GRANT SELECT ON v5_input,v5_openings TO authenticated;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',super_admin_id,'role','authenticated')::text FROM v5_fixture),true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_super_admin_physical_inventory_configuration()->>'physical_model_version')::integer,5,'V5 compatible capability is explicit');
SELECT lives_ok($$SELECT public.configure_super_admin_printer_ink_cutover('standard',(SELECT configuration FROM v5_input),(SELECT value FROM v5_openings),'00000000-0000-4000-8000-000000197901')$$,'blank/default estimates activate only through explicit counted-zero cutover');
SELECT ok((public.configure_super_admin_printer_ink_cutover('standard',(SELECT configuration FROM v5_input),(SELECT value FROM v5_openings),'00000000-0000-4000-8000-000000197901')->>'already_applied')::boolean,'default cutover replay is idempotent');
SELECT lives_ok($$SELECT public.configure_super_admin_printer_ink_cutover('tarpaulin',(SELECT configuration FROM v5_tarp),(SELECT value FROM v5_tarp_openings),'00000000-0000-4000-8000-000000197903')$$,'Tarpaulin explicit physical cutover defaults all four estimates without splitting historical aggregate');
SELECT lives_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000197001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='cyan_ink'),'bottle',3,'00000000-0000-4000-8000-000000197902','Counted three bottles')$$,'three bottles add to one pooled mL item');
SELECT lives_ok($$SELECT public.set_super_admin_photo_etc((SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_global_configuration()->'photo_print_options') x WHERE x->>'code'='package_2x2'),95,420,(SELECT x->'configuration' FROM jsonb_array_elements(public.get_super_admin_global_configuration()->'photo_print_options') x WHERE x->>'code'='package_2x2'))$$,'Super Admin edits real Photo per-set runtime configuration');
SELECT throws_ok($$SELECT public.set_super_admin_photo_etc((SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_global_configuration()->'photo_print_options') x WHERE x->>'code'='package_2x2'),95,420,'{}')$$,'PT409',NULL::text,'stale Photo expected-state fails');
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory b JOIN public.inventory_items i ON i.id=b.inventory_item_id WHERE branch_id='00000000-0000-4000-8000-000000197001' AND code='cyan_ink'),195::numeric,'3 x 65 mL becomes 195 mL pooled stock');
SELECT is((SELECT minimum_threshold FROM public.branch_inventory b JOIN public.inventory_items i ON i.id=b.inventory_item_id WHERE branch_id='00000000-0000-4000-8000-000000197001' AND code='cyan_ink'),65::numeric,'threshold compares pooled remaining mL');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_transactions WHERE metadata->>'operation'='physical_opening_balance'),'counted zero creates no fabricated System movement');
SELECT is((SELECT (configuration->>'per_set_seconds')::integer FROM public.photo_print_options WHERE code='package_2x2'),95,'protected Photo edit updates the actual runtime source');
SELECT ok((SELECT bool_and(formula_parameters->'provenance'->>'source'='system_default' AND formula_parameters->'provenance'->>'default_version'='1') FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code='black_ink' AND r.service_code IN ('bw_print','colored_print','book_binding')),'persisted defaults have versioned source');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid IN ('swiftpress_inventory_finishing_owner'::regrole,'swiftpress_super_admin_configuration_owner'::regrole,'swiftpress_photo_cost_owner'::regrole) AND (inherit_option OR set_option) AND member IN ('postgres'::regrole,'authenticated'::regrole,'anon'::regrole,'service_role'::regrole)),'temporary owner membership revoked');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000197012","role":"authenticated"}',true);
CREATE FUNCTION pg_temp.ready197(service text,snapshot jsonb,pages integer) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE sid uuid:=gen_random_uuid(); oid uuid:=gen_random_uuid();
BEGIN
 ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
 ALTER TABLE public.orders DISABLE TRIGGER USER;
 ALTER TABLE public.payments DISABLE TRIGGER USER;
 INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,paper_size,total_pages,subtotal_amount,total_amount,branch_locked_at)
 VALUES(sid,'00000000-0000-4000-8000-000000197001','00000000-0000-4000-8000-000000197011',service,'registered','draft',3,'a4',pages,1,1,now());
 INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,service_display_name_snapshot,pricing_snapshot,confirmed_at,processing_started_at,ready_at)
 VALUES(oid,'INV197-'||oid,sid,'00000000-0000-4000-8000-000000197001','00000000-0000-4000-8000-000000197011',service,'registered','ready_for_claiming',CASE WHEN service='tarpaulin_printing' THEN 'tarpaulin' ELSE 'standard' END::public.queue_lane,3,'a4',pages,1,1::text,snapshot,now(),now(),now());
 INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at) VALUES(sid,oid,'00000000-0000-4000-8000-000000197001','cash','successful',1,'197:'||oid,now());
 INSERT INTO public.claim_tokens(order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint) VALUES(oid,1,'active',extensions.crypt('123456',extensions.gen_salt('bf',4)),'isolated-test',repeat('f',64));
 ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
 ALTER TABLE public.orders ENABLE TRIGGER USER;
 ALTER TABLE public.payments ENABLE TRIGGER USER;
 RETURN oid;
END $f$;
CREATE TEMP TABLE orders197(kind text,order_id uuid);
INSERT INTO orders197 VALUES('book',pg_temp.ready197('book_binding','{"total_pages_per_copy":4}',4));
INSERT INTO orders197 VALUES('photo',pg_temp.ready197('photo_print',jsonb_build_object('photo_configuration',jsonb_build_object('mode','package','sets_or_pieces',3,'option_code','package_2x2','total_physical_pieces',12,'components',jsonb_build_array(jsonb_build_object('size_code','2x2','quantity',4,'total_quantity',12))),
 'inventory_usage',(SELECT jsonb_build_object('inventory_item_id',i.id,'inventory_item_code',i.code,'quantity_per_unit',0.2,'consumption_basis','per_package','is_provisional',true) FROM public.inventory_items i WHERE code='a4_matte_photo_paper')),NULL));
INSERT INTO orders197 VALUES('combination',pg_temp.ready197('photo_print','{"photo_configuration":{"mode":"package","sets_or_pieces":3,"total_physical_pieces":24,"components":[{"size_code":"1x1","total_quantity":18},{"size_code":"2x2","total_quantity":6}]}}',NULL));
INSERT INTO orders197 VALUES('tarp',pg_temp.ready197('tarpaulin_printing','{"tarpaulin_configuration":{"requested_width_ft":3,"requested_height_ft":6}}',NULL));
GRANT SELECT ON orders197,v5_config TO authenticated,swiftpress_inventory_finishing_owner;
GRANT swiftpress_inventory_finishing_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET LOCAL ROLE swiftpress_inventory_finishing_owner;
SELECT lives_ok($$SELECT public.swiftpress_validate_service_ink_calibration(jsonb_set((SELECT value FROM v5_config),'{photo_ml_per_piece,1x1,black_ink}','2'))$$,'explicit cutover container bounds sensible Photo custom before activation');
SELECT results_eq($$SELECT x->>'code',(x->>'required')::numeric FROM jsonb_array_elements(public.swiftpress_service_ink_requirements((SELECT order_id FROM orders197 WHERE kind='book'))) x ORDER BY x->>'code'$$,
 $$VALUES ('black_ink',0.1728::numeric),('cyan_ink',0.0576::numeric),('magenta_ink',0.0576::numeric),('yellow_ink',0.0576::numeric)$$,'Book defaults deduct locked pages times copies with 50/50 allocation');
SELECT results_eq($$SELECT x->>'code',(x->>'required')::numeric FROM jsonb_array_elements(public.swiftpress_service_ink_requirements((SELECT order_id FROM orders197 WHERE kind='combination'))) x ORDER BY x->>'code'$$,
 $$VALUES ('black_ink',0.0876::numeric),('cyan_ink',0.0876::numeric),('magenta_ink',0.0876::numeric),('yellow_ink',0.0876::numeric)$$,'Combination uses existing two 2x2 plus six 1x1 components per set');
SELECT results_eq($$SELECT x->>'code',(x->>'required')::numeric FROM jsonb_array_elements(public.swiftpress_service_ink_requirements((SELECT order_id FROM orders197 WHERE kind='tarp'))) x ORDER BY x->>'code'$$,
 $$VALUES ('tarpaulin_black_ink',9.45::numeric),('tarpaulin_cyan_ink',9.45::numeric),('tarpaulin_magenta_ink',9.45::numeric),('tarpaulin_yellow_ink',9.45::numeric)$$,'Tarpaulin defaults use 0.1750 per channel times locked area and quantity');
RESET ROLE;
REVOKE swiftpress_inventory_finishing_owner FROM postgres;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',super_admin_id,'role','authenticated')::text FROM v5_fixture),true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$DO $stock$ DECLARE x record; item uuid; BEGIN
 FOR x IN SELECT * FROM (VALUES ('black_ink','bottle',1),('magenta_ink','bottle',1),('yellow_ink','bottle',1),('a4_matte_photo_paper','sheet',100)) q(code,unit,qty) LOOP
  SELECT (j->>'id')::uuid INTO item FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') j WHERE j->>'code'=x.code;
  PERFORM public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000197001',item,x.unit::public.inventory_unit,x.qty,gen_random_uuid(),'Explicit counted QA stock');
 END LOOP;
 SELECT (j->>'id')::uuid INTO item FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') j WHERE j->>'code'='a4_bond_paper';
 PERFORM public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000197001',item,'sheet',12,gen_random_uuid(),'Paper fixture for protected release','increase');
END $stock$ $$,'default estimates never fabricate stock: counted stock fixture is explicit');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000197012","role":"authenticated"}',true);
SELECT lives_ok($$SELECT public.release_book_binding_order((SELECT order_id FROM orders197 WHERE kind='book'),'123456','pin_entry')$$,'Book protected release consumes default pooled ink');
SELECT lives_ok($$SELECT public.release_photo_print_order((SELECT order_id FROM orders197 WHERE kind='photo'),'123456','pin_entry')$$,'Photo protected release consumes defaults and unchanged fractional paper');
RESET ROLE;
SELECT results_eq($$SELECT i.code,t.quantity_delta FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM orders197 WHERE kind='photo') ORDER BY i.code$$,
 $$VALUES ('a4_matte_photo_paper',-0.6::numeric),('black_ink',-0.0996::numeric),('cyan_ink',-0.0996::numeric),('magenta_ink',-0.0996::numeric),('yellow_ink',-0.0996::numeric)$$,'default Photo release retains 0.6000 paper and exact CMYK ledger quantization');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory b JOIN public.inventory_items i ON i.id=b.inventory_item_id WHERE branch_id='00000000-0000-4000-8000-000000197001' AND code='a4_matte_photo_paper'),99.4::numeric,'100 Photo paper becomes 99.4000');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory b JOIN public.inventory_items i ON i.id=b.inventory_item_id WHERE branch_id='00000000-0000-4000-8000-000000197001' AND code='cyan_ink'),194.8428::numeric,'production repeatedly reduces one 195 mL pooled Cyan balance');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id IN (SELECT order_id FROM orders197 WHERE kind IN ('book','photo')) AND i.base_unit='milliliter' AND (t.metadata->>'physical_model_version' IS DISTINCT FROM '5' OR NOT (t.metadata ? 'provenance'))),'new physical ledger movements identify V5 and materialized provenance');
SELECT * FROM finish();
ROLLBACK;
