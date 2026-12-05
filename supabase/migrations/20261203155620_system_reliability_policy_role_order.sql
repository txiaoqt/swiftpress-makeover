-- Exact-role-set normalization for portable fresh and existing database installs.
-- Policy role order is not authority; predicates, role membership and grants remain unchanged.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
DO $guard$ BEGIN
 IF current_user<>'postgres' THEN RAISE EXCEPTION 'Reliability prerequisite requires installer authority' USING ERRCODE='42501'; END IF;
END $guard$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='file_analyses_book_binding_configuration_engine_select' AND polrelid='public.file_analyses'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'bea34ec999d2ab6b4ceaf45ee6bb73a2' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: file_analyses_book_binding_configuration_engine_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "file_analyses_book_binding_configuration_engine_select" ON public.file_analyses TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='file_analyses_bw_configuration_engine_select' AND polrelid='public.file_analyses'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'36cbe3f1b05cb52de39a4ac16d08b8a1' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: file_analyses_bw_configuration_engine_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "file_analyses_bw_configuration_engine_select" ON public.file_analyses TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='file_analyses_colored_configuration_engine_select' AND polrelid='public.file_analyses'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'9d68af1deaab7cdb431933b1f0dc4a10' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: file_analyses_colored_configuration_engine_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "file_analyses_colored_configuration_engine_select" ON public.file_analyses TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='file_analyses_registered_colored_configuration_select' AND polrelid='public.file_analyses'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'50f610d76e284c8eef5a509c749650f6' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: file_analyses_registered_colored_configuration_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "file_analyses_registered_colored_configuration_select" ON public.file_analyses TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='mr09_analysis_read' AND polrelid='public.file_analyses'::regclass;
 IF actual IS NULL OR cardinality(actual)<>8 OR NOT (actual @> ARRAY['swiftpress_colored_cost_owner'::regrole::oid,'swiftpress_customer_configuration_owner'::regrole::oid,'swiftpress_file_analysis_owner'::regrole::oid,'swiftpress_book_binding_cost_owner'::regrole::oid,'swiftpress_bw_cost_owner'::regrole::oid,'swiftpress_function_owner'::regrole::oid,'swiftpress_photo_cost_owner'::regrole::oid,'swiftpress_registered_order_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_colored_cost_owner'::regrole::oid,'swiftpress_customer_configuration_owner'::regrole::oid,'swiftpress_file_analysis_owner'::regrole::oid,'swiftpress_book_binding_cost_owner'::regrole::oid,'swiftpress_bw_cost_owner'::regrole::oid,'swiftpress_function_owner'::regrole::oid,'swiftpress_photo_cost_owner'::regrole::oid,'swiftpress_registered_order_owner'::regrole::oid]) OR predicate<>'c5743c6bbed580681fb45ef2613e7b30' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: mr09_analysis_read' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_colored_cost_owner'::regrole::oid,'swiftpress_customer_configuration_owner'::regrole::oid,'swiftpress_file_analysis_owner'::regrole::oid,'swiftpress_book_binding_cost_owner'::regrole::oid,'swiftpress_bw_cost_owner'::regrole::oid,'swiftpress_function_owner'::regrole::oid,'swiftpress_photo_cost_owner'::regrole::oid,'swiftpress_registered_order_owner'::regrole::oid] THEN ALTER POLICY "mr09_analysis_read" ON public.file_analyses TO "swiftpress_colored_cost_owner","swiftpress_customer_configuration_owner","swiftpress_file_analysis_owner","swiftpress_book_binding_cost_owner","swiftpress_bw_cost_owner","swiftpress_function_owner","swiftpress_photo_cost_owner","swiftpress_registered_order_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='file_page_analyses_bw_configuration_engine_select' AND polrelid='public.file_page_analyses'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'636bbb0a96cf77b4f787059960beddd6' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: file_page_analyses_bw_configuration_engine_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "file_page_analyses_bw_configuration_engine_select" ON public.file_page_analyses TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='file_page_analyses_colored_configuration_engine_select' AND polrelid='public.file_page_analyses'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'b270a798cb5125cf32c90686c2eab3d5' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: file_page_analyses_colored_configuration_engine_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "file_page_analyses_colored_configuration_engine_select" ON public.file_page_analyses TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='file_page_analyses_registered_colored_configuration_select' AND polrelid='public.file_page_analyses'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'1afc2a7df3a9c21bcc61fbd169bce6bc' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: file_page_analyses_registered_colored_configuration_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "file_page_analyses_registered_colored_configuration_select" ON public.file_page_analyses TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='mr09_analysis_pages_read' AND polrelid='public.file_page_analyses'::regclass;
 IF actual IS NULL OR cardinality(actual)<>7 OR NOT (actual @> ARRAY['swiftpress_colored_cost_owner'::regrole::oid,'swiftpress_customer_configuration_owner'::regrole::oid,'swiftpress_file_analysis_owner'::regrole::oid,'swiftpress_book_binding_cost_owner'::regrole::oid,'swiftpress_bw_cost_owner'::regrole::oid,'swiftpress_photo_cost_owner'::regrole::oid,'swiftpress_registered_order_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_colored_cost_owner'::regrole::oid,'swiftpress_customer_configuration_owner'::regrole::oid,'swiftpress_file_analysis_owner'::regrole::oid,'swiftpress_book_binding_cost_owner'::regrole::oid,'swiftpress_bw_cost_owner'::regrole::oid,'swiftpress_photo_cost_owner'::regrole::oid,'swiftpress_registered_order_owner'::regrole::oid]) OR predicate<>'41c11358665552b859bf1c428f7f379d' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: mr09_analysis_pages_read' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_colored_cost_owner'::regrole::oid,'swiftpress_customer_configuration_owner'::regrole::oid,'swiftpress_file_analysis_owner'::regrole::oid,'swiftpress_book_binding_cost_owner'::regrole::oid,'swiftpress_bw_cost_owner'::regrole::oid,'swiftpress_photo_cost_owner'::regrole::oid,'swiftpress_registered_order_owner'::regrole::oid] THEN ALTER POLICY "mr09_analysis_pages_read" ON public.file_page_analyses TO "swiftpress_colored_cost_owner","swiftpress_customer_configuration_owner","swiftpress_file_analysis_owner","swiftpress_book_binding_cost_owner","swiftpress_bw_cost_owner","swiftpress_photo_cost_owner","swiftpress_registered_order_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='mr09_engine_file_select' AND polrelid='public.order_files'::regclass;
 IF actual IS NULL OR cardinality(actual)<>8 OR NOT (actual @> ARRAY['swiftpress_colored_cost_owner'::regrole::oid,'swiftpress_customer_configuration_owner'::regrole::oid,'swiftpress_file_analysis_owner'::regrole::oid,'swiftpress_book_binding_cost_owner'::regrole::oid,'swiftpress_bw_cost_owner'::regrole::oid,'swiftpress_file_validation_owner'::regrole::oid,'swiftpress_photo_cost_owner'::regrole::oid,'swiftpress_registered_order_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_colored_cost_owner'::regrole::oid,'swiftpress_customer_configuration_owner'::regrole::oid,'swiftpress_file_analysis_owner'::regrole::oid,'swiftpress_book_binding_cost_owner'::regrole::oid,'swiftpress_bw_cost_owner'::regrole::oid,'swiftpress_file_validation_owner'::regrole::oid,'swiftpress_photo_cost_owner'::regrole::oid,'swiftpress_registered_order_owner'::regrole::oid]) OR predicate<>'88da0d13e8ac996e6a81b8833691de7b' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: mr09_engine_file_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_colored_cost_owner'::regrole::oid,'swiftpress_customer_configuration_owner'::regrole::oid,'swiftpress_file_analysis_owner'::regrole::oid,'swiftpress_book_binding_cost_owner'::regrole::oid,'swiftpress_bw_cost_owner'::regrole::oid,'swiftpress_file_validation_owner'::regrole::oid,'swiftpress_photo_cost_owner'::regrole::oid,'swiftpress_registered_order_owner'::regrole::oid] THEN ALTER POLICY "mr09_engine_file_select" ON public.order_files TO "swiftpress_colored_cost_owner","swiftpress_customer_configuration_owner","swiftpress_file_analysis_owner","swiftpress_book_binding_cost_owner","swiftpress_bw_cost_owner","swiftpress_file_validation_owner","swiftpress_photo_cost_owner","swiftpress_registered_order_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='order_files_book_binding_configuration_engine_select' AND polrelid='public.order_files'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'bb529ac78addff692ed690624eaaf133' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: order_files_book_binding_configuration_engine_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "order_files_book_binding_configuration_engine_select" ON public.order_files TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='order_files_bw_configuration_engine_select' AND polrelid='public.order_files'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'20f198dae7094ce858adc560ac4fc58e' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: order_files_bw_configuration_engine_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "order_files_bw_configuration_engine_select" ON public.order_files TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='order_files_bw_configuration_owner_select' AND polrelid='public.order_files'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'d433e709cb533fea5e718ece0f735059' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: order_files_bw_configuration_owner_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "order_files_bw_configuration_owner_select" ON public.order_files TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='order_files_colored_configuration_engine_select' AND polrelid='public.order_files'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'4a74b9ec2a0d622e2d1d374ca2df7006' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: order_files_colored_configuration_engine_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "order_files_colored_configuration_engine_select" ON public.order_files TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='order_files_colored_configuration_owner_select' AND polrelid='public.order_files'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'3f52c48ce0e1f0b1fed4682ecca1cd5c' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: order_files_colored_configuration_owner_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "order_files_colored_configuration_owner_select" ON public.order_files TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='order_files_photo_actor_engine_select' AND polrelid='public.order_files'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'589c2708279802b7bfa4f65470d6a4a4' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: order_files_photo_actor_engine_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "order_files_photo_actor_engine_select" ON public.order_files TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='order_files_photo_configuration_owner_select' AND polrelid='public.order_files'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'b0476ba7d5e8be9c4fcbec0e8cf5fd64' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: order_files_photo_configuration_owner_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "order_files_photo_configuration_owner_select" ON public.order_files TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='mr09_engine_submission_select' AND polrelid='public.order_submissions'::regclass;
 IF actual IS NULL OR cardinality(actual)<>8 OR NOT (actual @> ARRAY['swiftpress_colored_cost_owner'::regrole::oid,'swiftpress_customer_configuration_owner'::regrole::oid,'swiftpress_file_analysis_owner'::regrole::oid,'swiftpress_book_binding_cost_owner'::regrole::oid,'swiftpress_bw_cost_owner'::regrole::oid,'swiftpress_file_validation_owner'::regrole::oid,'swiftpress_photo_cost_owner'::regrole::oid,'swiftpress_registered_order_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_colored_cost_owner'::regrole::oid,'swiftpress_customer_configuration_owner'::regrole::oid,'swiftpress_file_analysis_owner'::regrole::oid,'swiftpress_book_binding_cost_owner'::regrole::oid,'swiftpress_bw_cost_owner'::regrole::oid,'swiftpress_file_validation_owner'::regrole::oid,'swiftpress_photo_cost_owner'::regrole::oid,'swiftpress_registered_order_owner'::regrole::oid]) OR predicate<>'11067d70a992973af35896479be43cf2' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: mr09_engine_submission_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_colored_cost_owner'::regrole::oid,'swiftpress_customer_configuration_owner'::regrole::oid,'swiftpress_file_analysis_owner'::regrole::oid,'swiftpress_book_binding_cost_owner'::regrole::oid,'swiftpress_bw_cost_owner'::regrole::oid,'swiftpress_file_validation_owner'::regrole::oid,'swiftpress_photo_cost_owner'::regrole::oid,'swiftpress_registered_order_owner'::regrole::oid] THEN ALTER POLICY "mr09_engine_submission_select" ON public.order_submissions TO "swiftpress_colored_cost_owner","swiftpress_customer_configuration_owner","swiftpress_file_analysis_owner","swiftpress_book_binding_cost_owner","swiftpress_bw_cost_owner","swiftpress_file_validation_owner","swiftpress_photo_cost_owner","swiftpress_registered_order_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='order_submissions_book_binding_configuration_engine_all' AND polrelid='public.order_submissions'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'f30bd157f0a614f7644ee2b8e25807f6' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: order_submissions_book_binding_configuration_engine_all' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "order_submissions_book_binding_configuration_engine_all" ON public.order_submissions TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='order_submissions_bw_configuration_engine_all' AND polrelid='public.order_submissions'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'4ecd64cbcaa81a34414c97d7a4b4b6b8' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: order_submissions_bw_configuration_engine_all' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "order_submissions_bw_configuration_engine_all" ON public.order_submissions TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='order_submissions_bw_configuration_owner_select' AND polrelid='public.order_submissions'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'38ff12da5509632e74309dfb5db12c01' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: order_submissions_bw_configuration_owner_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "order_submissions_bw_configuration_owner_select" ON public.order_submissions TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='order_submissions_colored_configuration_engine_all' AND polrelid='public.order_submissions'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'5f9df234d8c2091eec24479ac6f44bfa' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: order_submissions_colored_configuration_engine_all' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "order_submissions_colored_configuration_engine_all" ON public.order_submissions TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='order_submissions_colored_configuration_owner_select' AND polrelid='public.order_submissions'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'75c8180ecaa038f39f6de78384df6d51' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: order_submissions_colored_configuration_owner_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "order_submissions_colored_configuration_owner_select" ON public.order_submissions TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='order_submissions_customer_configuration_owner_select' AND polrelid='public.order_submissions'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'b0a3147ff2a6331222e68d359f3af657' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: order_submissions_customer_configuration_owner_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "order_submissions_customer_configuration_owner_select" ON public.order_submissions TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='order_submissions_guest_photo_initial_configuration_select' AND polrelid='public.order_submissions'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'aa45769882feba5ec6af95442aad2eb1' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: order_submissions_guest_photo_initial_configuration_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "order_submissions_guest_photo_initial_configuration_select" ON public.order_submissions TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='order_submissions_photo_actor_engine_all' AND polrelid='public.order_submissions'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'ba8fa9f6d5d533b63a567f692213ad63' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: order_submissions_photo_actor_engine_all' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "order_submissions_photo_actor_engine_all" ON public.order_submissions TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
DO $policy$ DECLARE actual oid[]; predicate text; BEGIN
 SELECT polroles,md5(pg_get_expr(polqual,polrelid)) INTO actual,predicate FROM pg_policy WHERE polname='order_submissions_photo_configuration_owner_select' AND polrelid='public.order_submissions'::regclass;
 IF actual IS NULL OR cardinality(actual)<>1 OR NOT (actual @> ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] AND actual <@ ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]) OR predicate<>'d13fd5267824a655c25a59a51530b1b0' THEN
 RAISE EXCEPTION 'Reliability policy role set or predicate differs: order_submissions_photo_configuration_owner_select' USING ERRCODE='55000'; END IF;
 IF actual IS DISTINCT FROM ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] THEN ALTER POLICY "order_submissions_photo_configuration_owner_select" ON public.order_submissions TO "swiftpress_customer_configuration_owner"; END IF;
END $policy$;
COMMIT;
