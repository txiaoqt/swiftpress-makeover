-- October 14 Human correction and AD-01. Local replay only; application first.
-- Exact prosrc guards avoid pg_get_functiondef wrapper-format differences.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='2s';
CREATE TEMP TABLE mr08_ad01_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE mr08_ad01_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace;
CREATE TEMP TABLE mr08_ad01_functions ON COMMIT DROP AS
 SELECT oid,to_jsonb(p)-'prosrc' metadata FROM pg_proc p WHERE oid IN (
 'public.close_mr08_order_with_reason(uuid,text,boolean)'::regprocedure,
 'public.get_branch_admin_orders(text,text,text,text,integer)'::regprocedure,
 'public.get_branch_admin_reports(date,date)'::regprocedure,
 'public.get_super_admin_reports(uuid,date,date)'::regprocedure,
 'public.swiftpress_mr08_average_order_value(uuid,timestamptz,timestamptz,text)'::regprocedure);
CREATE TEMP TABLE mr08_ad01_views ON COMMIT DROP AS
 SELECT oid,relowner,relacl,reloptions FROM pg_class WHERE oid IN (
 'public.vw_daily_sales'::regclass,'public.vw_service_performance'::regclass,
 'public.vw_branch_performance'::regclass,'public.vw_customer_activity'::regclass);
CREATE TEMP TABLE mr08_ad01_columns ON COMMIT DROP AS
 SELECT attrelid,attnum,attname,atttypid,atttypmod,attacl FROM pg_attribute
 WHERE attrelid IN (SELECT oid FROM mr08_ad01_views) AND attnum>0 AND NOT attisdropped;
CREATE TEMP TABLE mr08_ad01_policies ON COMMIT DROP AS SELECT to_jsonb(p) metadata FROM pg_policy p;
CREATE TEMP TABLE mr08_ad01_table_acls ON COMMIT DROP AS
 SELECT oid,relowner,relacl,relrowsecurity,relforcerowsecurity FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r';
CREATE TEMP TABLE mr08_ad01_attribute_acls ON COMMIT DROP AS
 SELECT attrelid,attnum,attacl FROM pg_attribute WHERE attrelid IN(SELECT oid FROM mr08_ad01_table_acls) AND attnum>0;
DO $guard$ BEGIN
 IF (SELECT count(*) FROM mr08_ad01_table_acls)<>41
 OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('swiftpress_registered_order_owner','swiftpress_super_admin_reporting_owner')
   AND (rolcanlogin OR rolsuper OR rolbypassrls OR rolcreaterole OR rolcreatedb OR rolreplication))
 OR has_schema_privilege('swiftpress_registered_order_owner','public','CREATE')
 OR has_schema_privilege('swiftpress_super_admin_reporting_owner','public','CREATE')
 OR to_regclass('public.vw_mr08_verified_receipts') IS NOT NULL
 OR to_regprocedure('public.swiftpress_mr08_receipt_reconciliation(uuid,date,date)') IS NOT NULL THEN
  RAISE EXCEPTION 'Unexpected MR-08 AD-01 security baseline' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.get_branch_admin_orders(text,text,text,text,integer)'::regprocedure
 AND md5(replace(prosrc,chr(13),''))='d00aac527a5f86381b0ef3cdeec2fdd3'
 AND proowner='swiftpress_registered_order_owner'::regrole AND proconfig=ARRAY['search_path=pg_catalog']
 AND proacl::text IS NOT DISTINCT FROM $acl${swiftpress_registered_order_owner=X/swiftpress_registered_order_owner,authenticated=X/swiftpress_registered_order_owner}$acl$) THEN
 RAISE EXCEPTION 'Unexpected protected source/authority: public.get_branch_admin_orders(text,text,text,text,integer)' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.get_branch_admin_reports(date,date)'::regprocedure
 AND md5(replace(prosrc,chr(13),''))='f5286e38519f879fc4607098f6f1a98f'
 AND proowner='swiftpress_registered_order_owner'::regrole AND proconfig=ARRAY['search_path=pg_catalog']
 AND proacl::text IS NOT DISTINCT FROM $acl${swiftpress_registered_order_owner=X/swiftpress_registered_order_owner,authenticated=X/swiftpress_registered_order_owner}$acl$) THEN
 RAISE EXCEPTION 'Unexpected protected source/authority: public.get_branch_admin_reports(date,date)' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.get_super_admin_reports(uuid,date,date)'::regprocedure
 AND md5(replace(prosrc,chr(13),''))='2258282914429335be9fed220edf260e'
 AND proowner='swiftpress_super_admin_reporting_owner'::regrole AND proconfig=ARRAY['search_path=pg_catalog']
 AND proacl::text IS NOT DISTINCT FROM $acl${swiftpress_super_admin_reporting_owner=X/swiftpress_super_admin_reporting_owner,authenticated=X/swiftpress_super_admin_reporting_owner}$acl$) THEN
 RAISE EXCEPTION 'Unexpected protected source/authority: public.get_super_admin_reports(uuid,date,date)' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.swiftpress_mr08_average_order_value(uuid,timestamp with time zone,timestamp with time zone,text)'::regprocedure
 AND md5(replace(prosrc,chr(13),''))='6a98f3f7eb803a78f4646abd1e1e2a21'
 AND proowner='swiftpress_registered_order_owner'::regrole AND proconfig=ARRAY['search_path=pg_catalog']
 AND proacl::text IS NOT DISTINCT FROM $acl${swiftpress_registered_order_owner=X/swiftpress_registered_order_owner,swiftpress_super_admin_reporting_owner=X/swiftpress_registered_order_owner}$acl$) THEN
 RAISE EXCEPTION 'Unexpected protected source/authority: public.swiftpress_mr08_average_order_value(uuid,timestamp with time zone,timestamp with time zone,text)' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.close_mr08_order_with_reason(uuid,text,boolean)'::regprocedure
 AND md5(replace(prosrc,chr(13),''))='63d0e639f19444314339957f2bee1c45'
 AND proowner='swiftpress_registered_order_owner'::regrole AND proconfig=ARRAY['search_path=pg_catalog']
 AND proacl::text IS NOT DISTINCT FROM $acl${swiftpress_registered_order_owner=X/swiftpress_registered_order_owner,authenticated=X/swiftpress_registered_order_owner}$acl$) THEN
 RAISE EXCEPTION 'Unexpected protected source/authority: public.close_mr08_order_with_reason(uuid,text,boolean)' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.vw_branch_performance'::regclass
 AND relkind='v' AND md5(pg_get_viewdef(oid))='745bab0361ba97812838815f4f760597'
 AND relowner='swiftpress_registered_order_owner'::regrole AND relacl::text IS NOT DISTINCT FROM $acl${swiftpress_registered_order_owner=arwdDxtm/swiftpress_registered_order_owner,swiftpress_super_admin_reporting_owner=r/swiftpress_registered_order_owner}$acl$) THEN
 RAISE EXCEPTION 'Unexpected protected view: vw_branch_performance' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.vw_customer_activity'::regclass
 AND relkind='v' AND md5(pg_get_viewdef(oid))='e6278a6182fdd99cba1caa53cd6d9550'
 AND relowner='swiftpress_registered_order_owner'::regrole AND relacl::text IS NOT DISTINCT FROM $acl${swiftpress_registered_order_owner=arwdDxtm/swiftpress_registered_order_owner,swiftpress_super_admin_reporting_owner=r/swiftpress_registered_order_owner}$acl$) THEN
 RAISE EXCEPTION 'Unexpected protected view: vw_customer_activity' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.vw_daily_sales'::regclass
 AND relkind='v' AND md5(pg_get_viewdef(oid))='734ac0dc2e329fc3e6326d54bba7ec9d'
 AND relowner='swiftpress_registered_order_owner'::regrole AND relacl::text IS NOT DISTINCT FROM $acl${swiftpress_registered_order_owner=arwdDxtm/swiftpress_registered_order_owner,swiftpress_super_admin_reporting_owner=r/swiftpress_registered_order_owner}$acl$) THEN
 RAISE EXCEPTION 'Unexpected protected view: vw_daily_sales' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.vw_service_performance'::regclass
 AND relkind='v' AND md5(pg_get_viewdef(oid))='0a40b55e6564fa62ef550975988b4db7'
 AND relowner='swiftpress_registered_order_owner'::regrole AND relacl::text IS NOT DISTINCT FROM $acl${swiftpress_registered_order_owner=arwdDxtm/swiftpress_registered_order_owner,swiftpress_super_admin_reporting_owner=r/swiftpress_registered_order_owner}$acl$) THEN
 RAISE EXCEPTION 'Unexpected protected view: vw_service_performance' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT swiftpress_super_admin_reporting_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner,swiftpress_super_admin_reporting_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
-- A single row per successful payment. Invalid links never fall back to a different order.
CREATE VIEW public.vw_mr08_verified_receipts AS
WITH resolved AS (
 SELECT p.*,s.service_code submission_service,s.order_type submission_type,s.customer_id submission_customer,
 s.branch_id submission_branch,linked.n association_count,
 CASE WHEN p.order_id IS NOT NULL AND direct.id IS NOT NULL
   AND direct.submission_id=p.submission_id AND direct.branch_id=p.branch_id AND s.branch_id=p.branch_id THEN direct.id
 WHEN p.order_id IS NULL AND linked.n=1 AND fallback.branch_id=p.branch_id AND s.branch_id=p.branch_id THEN fallback.id END canonical_id
 FROM public.payments p
 LEFT JOIN public.order_submissions s ON s.id=p.submission_id
 LEFT JOIN public.orders direct ON direct.id=p.order_id
 LEFT JOIN LATERAL (SELECT count(*) n,(array_agg(o.id ORDER BY o.id))[1] id
   FROM public.orders o WHERE o.submission_id=p.submission_id) linked ON true
 LEFT JOIN public.orders fallback ON fallback.id=linked.id AND linked.n=1
 WHERE p.status='successful' AND p.paid_at IS NOT NULL
), classified AS (
 SELECT r.*,o.closed_at,
 CASE WHEN o.id IS NOT NULL AND o.closed_at IS NOT NULL THEN 'cancelled'
 WHEN o.id IS NOT NULL AND NOT r.exceptional_receipt THEN 'operating' ELSE 'other' END category,
 CASE WHEN o.id IS NOT NULL AND o.closed_at IS NULL AND r.exceptional_receipt THEN 'open_order_exceptional'
 WHEN o.id IS NULL AND r.order_id IS NULL AND r.association_count=0 AND r.exceptional_receipt
   AND r.submission_branch=r.branch_id THEN 'submission_only_exceptional'
 WHEN o.id IS NULL THEN 'integrity_exception' END reconciliation_subtype,
 o.service_code canonical_service,o.order_type canonical_type,o.customer_id canonical_customer
 FROM resolved r LEFT JOIN public.orders o ON o.id=r.canonical_id
)
SELECT id payment_id,submission_id,canonical_id order_id,branch_id,method,amount,paid_at,
 pg_catalog.timezone('Asia/Manila',paid_at)::date activity_date,exceptional_receipt,category,reconciliation_subtype,
 CASE WHEN canonical_id IS NOT NULL THEN canonical_service
   WHEN reconciliation_subtype='submission_only_exceptional' THEN submission_service END service_code,
 CASE WHEN canonical_id IS NOT NULL THEN canonical_type
   WHEN reconciliation_subtype='submission_only_exceptional' THEN submission_type END order_type,
 CASE WHEN canonical_id IS NOT NULL THEN canonical_customer
   WHEN reconciliation_subtype='submission_only_exceptional' THEN submission_customer END customer_id
FROM classified;
REVOKE ALL ON public.vw_mr08_verified_receipts FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.vw_mr08_verified_receipts TO swiftpress_super_admin_reporting_owner;
CREATE FUNCTION public.swiftpress_mr08_receipt_reconciliation(p_branch uuid,p_start date,p_end date)
 RETURNS jsonb LANGUAGE sql STABLE SET search_path='pg_catalog' AS $f$
 WITH scoped AS (SELECT * FROM public.vw_mr08_verified_receipts WHERE (p_branch IS NULL OR branch_id=p_branch)
 AND activity_date BETWEEN p_start AND p_end),
 partitions AS (SELECT branch_id,activity_date,method,service_code,order_type,customer_id,
 COALESCE(sum(amount) FILTER(WHERE category='operating'),0) operating_collections,
 COALESCE(sum(amount) FILTER(WHERE category='cancelled'),0) cancelled_order_receipts,
 COALESCE(sum(amount) FILTER(WHERE category='other'),0) other_verified_receipts,
 COALESCE(sum(amount),0) gross_verified_receipts,
 count(*) FILTER(WHERE category='operating') operating_payment_count,
 count(*) FILTER(WHERE category='cancelled') cancelled_payment_count,
 count(*) FILTER(WHERE category='other') other_payment_count,count(*) gross_payment_count,
 count(*) FILTER(WHERE reconciliation_subtype='integrity_exception') integrity_exception_count,
 COALESCE(sum(amount) FILTER(WHERE reconciliation_subtype='open_order_exceptional'),0) open_order_exceptional,
 COALESCE(sum(amount) FILTER(WHERE reconciliation_subtype='submission_only_exceptional'),0) submission_only_exceptional,
 COALESCE(sum(amount) FILTER(WHERE reconciliation_subtype='integrity_exception'),0) integrity_exception
 FROM scoped GROUP BY branch_id,activity_date,method,service_code,order_type,customer_id),
 totals AS (SELECT COALESCE(sum(operating_collections),0) operating_collections,
 COALESCE(sum(cancelled_order_receipts),0) cancelled_order_receipts,COALESCE(sum(other_verified_receipts),0) other_verified_receipts,
 COALESCE(sum(gross_verified_receipts),0) gross_verified_receipts,
 COALESCE(sum(operating_payment_count),0) operating_payment_count,COALESCE(sum(cancelled_payment_count),0) cancelled_payment_count,
 COALESCE(sum(other_payment_count),0) other_payment_count,COALESCE(sum(gross_payment_count),0) gross_payment_count,
 COALESCE(sum(integrity_exception_count),0) integrity_exception_count,
 COALESCE(sum(open_order_exceptional),0) open_order_exceptional,COALESCE(sum(submission_only_exceptional),0) submission_only_exceptional,
 COALESCE(sum(integrity_exception),0) integrity_exception FROM partitions)
 SELECT jsonb_build_object('totals',(SELECT to_jsonb(t) FROM totals t),
 'partitions',COALESCE((SELECT jsonb_agg(to_jsonb(p) ORDER BY branch_id,activity_date,method,service_code,order_type,customer_id) FROM partitions p),'[]'::jsonb),
 'cancellations_in_period',(SELECT count(*) FROM public.orders WHERE (p_branch IS NULL OR branch_id=p_branch)
   AND pg_catalog.timezone('Asia/Manila',closed_at)::date BETWEEN p_start AND p_end),
 'currently_cancelled_orders',(SELECT count(*) FROM public.orders WHERE (p_branch IS NULL OR branch_id=p_branch) AND closed_at IS NOT NULL));
 $f$;
REVOKE ALL ON FUNCTION public.swiftpress_mr08_receipt_reconciliation(uuid,date,date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_mr08_receipt_reconciliation(uuid,date,date) TO swiftpress_super_admin_reporting_owner;
CREATE OR REPLACE VIEW public.vw_branch_performance AS
 WITH events AS (
         SELECT o.branch_id,
            (timezone('Asia/Manila'::text, o.created_at))::date AS activity_date,
            (1)::bigint AS orders_received,
            (0)::bigint AS confirmed_orders,
            (0)::bigint AS completed_orders,
            (
                CASE
                    WHEN (o.order_type = 'registered'::public.order_type) THEN 1
                    ELSE 0
                END)::bigint AS registered_orders,
            (
                CASE
                    WHEN (o.order_type = 'walk_in'::public.order_type) THEN 1
                    ELSE 0
                END)::bigint AS walk_in_orders,
            (0)::bigint AS successful_payments,
            (0)::numeric AS collected_revenue,
            (0)::numeric AS cash_revenue,
            (0)::numeric AS gcash_counter_revenue,
            (0)::numeric AS gcash_online_revenue,
            (0)::numeric AS registered_revenue,
            (0)::numeric AS walk_in_revenue,
            (0)::bigint AS released_orders,
            (0)::bigint AS inventory_transaction_count
           FROM public.orders o
        UNION ALL
         SELECT o.branch_id,
            (timezone('Asia/Manila'::text, o.confirmed_at))::date AS timezone,
            0,
            1,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0
           FROM public.orders o
          WHERE (o.confirmed_at IS NOT NULL)
        UNION ALL
         SELECT o.branch_id,
            (timezone('Asia/Manila'::text, o.completed_at))::date AS timezone,
            0,
            0,
            1,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0
           FROM public.orders o
          WHERE (o.completed_at IS NOT NULL)
        UNION ALL
         SELECT p.branch_id,
            (timezone('Asia/Manila'::text, p.paid_at))::date AS timezone,
            0,
            0,
            0,
            0,
            0,
            1,
            p.amount,
                CASE
                    WHEN (p.method = 'cash'::public.payment_method) THEN p.amount
                    ELSE (0)::numeric
                END AS "case",
                CASE
                    WHEN (p.method = 'gcash_counter'::public.payment_method) THEN p.amount
                    ELSE (0)::numeric
                END AS "case",
                CASE
                    WHEN (p.method = 'gcash_online'::public.payment_method) THEN p.amount
                    ELSE (0)::numeric
                END AS "case",
                CASE
                    WHEN (o.order_type = 'registered'::public.order_type) THEN p.amount
                    ELSE (0)::numeric
                END AS "case",
                CASE
                    WHEN (o.order_type = 'walk_in'::public.order_type) THEN p.amount
                    ELSE (0)::numeric
                END AS "case",
            0,
            0
           FROM (public.vw_mr08_verified_receipts p
             JOIN public.orders o ON ((o.id = p.order_id)))
          WHERE ((p.category = 'operating'::text) AND (p.paid_at IS NOT NULL))
        UNION ALL
         SELECT r.branch_id,
            (timezone('Asia/Manila'::text, r.occurred_at))::date AS timezone,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            1,
            0
           FROM public.release_records r
          WHERE (r.action_type = 'order_released'::public.release_action_type)
        UNION ALL
         SELECT t.branch_id,
            (timezone('Asia/Manila'::text, t.created_at))::date AS timezone,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            1
           FROM public.inventory_transactions t
        )
 SELECT branch_id,
    activity_date,
    (sum(orders_received))::bigint AS orders_received,
    (sum(confirmed_orders))::bigint AS confirmed_orders,
    (sum(completed_orders))::bigint AS completed_orders,
    (sum(registered_orders))::bigint AS registered_orders,
    (sum(walk_in_orders))::bigint AS walk_in_orders,
    (sum(successful_payments))::bigint AS successful_payments,
    (sum(collected_revenue))::numeric(14,2) AS collected_revenue,
    (sum(cash_revenue))::numeric(14,2) AS cash_revenue,
    (sum(gcash_counter_revenue))::numeric(14,2) AS gcash_counter_revenue,
    (sum(gcash_online_revenue))::numeric(14,2) AS gcash_online_revenue,
    (sum(registered_revenue))::numeric(14,2) AS registered_revenue,
    (sum(walk_in_revenue))::numeric(14,2) AS walk_in_revenue,
    (sum(released_orders))::bigint AS released_orders,
    (sum(inventory_transaction_count))::bigint AS inventory_transaction_count
   FROM events
  GROUP BY branch_id, activity_date;
CREATE OR REPLACE VIEW public.vw_customer_activity AS
 WITH events AS (
         SELECT o.branch_id,
            o.customer_id,
            (timezone('Asia/Manila'::text, o.created_at))::date AS activity_date,
            (1)::bigint AS orders_received,
            (0)::bigint AS successful_payments,
            (0)::numeric AS collected_revenue,
            o.created_at AS activity_at,
            o.customer_display_name_snapshot AS snapshot_name
           FROM public.orders o
          WHERE ((o.order_type = 'registered'::public.order_type) AND (o.customer_id IS NOT NULL))
        UNION ALL
         SELECT p_1.branch_id,
            o.customer_id,
            (timezone('Asia/Manila'::text, p_1.paid_at))::date AS timezone,
            0,
            1,
            p_1.amount,
            p_1.paid_at,
            o.customer_display_name_snapshot
           FROM (public.vw_mr08_verified_receipts p_1
             JOIN public.orders o ON ((o.id = p_1.order_id)))
          WHERE ((p_1.category = 'operating'::text) AND (p_1.paid_at IS NOT NULL) AND (o.order_type = 'registered'::public.order_type) AND (o.customer_id IS NOT NULL))
        )
 SELECT e.branch_id,
    e.customer_id,
    COALESCE(NULLIF(btrim(p.full_name), ''::text), max(e.snapshot_name)) AS customer_display_name,
    e.activity_date,
    (sum(e.orders_received))::bigint AS orders_received,
    (sum(e.successful_payments))::bigint AS successful_payments,
    (sum(e.collected_revenue))::numeric(14,2) AS collected_revenue,
    max(e.activity_at) AS last_activity_at
   FROM (events e
     JOIN public.profiles p ON ((p.id = e.customer_id)))
  GROUP BY e.branch_id, e.customer_id, p.full_name, e.activity_date;
CREATE OR REPLACE VIEW public.vw_daily_sales AS
 WITH order_activity AS (
         SELECT order_record.branch_id,
            (timezone('Asia/Manila'::text, order_record.created_at))::date AS activity_date,
            count(*) AS orders_received
           FROM public.orders order_record
          GROUP BY order_record.branch_id, ((timezone('Asia/Manila'::text, order_record.created_at))::date)
        ), payment_activity AS (
         SELECT payment_record.branch_id,
            (timezone('Asia/Manila'::text, payment_record.paid_at))::date AS activity_date,
            count(*) AS successful_payments,
            (COALESCE(sum(payment_record.amount), (0)::numeric))::numeric(14,2) AS collected_revenue
           FROM public.vw_mr08_verified_receipts payment_record
          WHERE ((payment_record.category = 'operating'::text) AND (payment_record.paid_at IS NOT NULL))
          GROUP BY payment_record.branch_id, ((timezone('Asia/Manila'::text, payment_record.paid_at))::date)
        )
 SELECT COALESCE(order_activity.branch_id, payment_activity.branch_id) AS branch_id,
    COALESCE(order_activity.activity_date, payment_activity.activity_date) AS activity_date,
    COALESCE(order_activity.orders_received, (0)::bigint) AS orders_received,
    COALESCE(payment_activity.successful_payments, (0)::bigint) AS successful_payments,
    (COALESCE(payment_activity.collected_revenue, (0)::numeric))::numeric(14,2) AS collected_revenue
   FROM (order_activity
     FULL JOIN payment_activity ON (((payment_activity.branch_id = order_activity.branch_id) AND (payment_activity.activity_date = order_activity.activity_date))));
CREATE OR REPLACE VIEW public.vw_service_performance AS
 WITH events AS (
         SELECT order_record.branch_id,
            order_record.service_code,
            (timezone('Asia/Manila'::text, order_record.created_at))::date AS activity_date,
            (1)::bigint AS orders_received,
            (0)::bigint AS completed_orders,
            (0)::bigint AS successful_payments,
            (0)::numeric AS collected_revenue,
                CASE
                    WHEN (order_record.service_code = ANY (ARRAY['bw_print'::text, 'colored_print'::text])) THEN ((COALESCE(order_record.total_pages, 0) * order_record.quantity))::numeric
                    WHEN (order_record.service_code = 'photo_print'::text) THEN
                    CASE
                        WHEN ((jsonb_typeof(((order_record.pricing_snapshot -> 'photo_configuration'::text) -> 'total_physical_pieces'::text)) = 'number'::text) AND ((((order_record.pricing_snapshot -> 'photo_configuration'::text) ->> 'total_physical_pieces'::text))::numeric >= (0)::numeric)) THEN (((order_record.pricing_snapshot -> 'photo_configuration'::text) ->> 'total_physical_pieces'::text))::numeric
                        ELSE NULL::numeric
                    END
                    ELSE (order_record.quantity)::numeric
                END AS output_quantity
           FROM public.orders order_record
        UNION ALL
         SELECT order_record.branch_id,
            order_record.service_code,
            (timezone('Asia/Manila'::text, order_record.completed_at))::date AS timezone,
            0,
            1,
            0,
            0,
            0
           FROM public.orders order_record
          WHERE (order_record.completed_at IS NOT NULL)
        UNION ALL
         SELECT payment_record.branch_id,
            order_record.service_code,
            (timezone('Asia/Manila'::text, payment_record.paid_at))::date AS timezone,
            0,
            0,
            1,
            payment_record.amount,
            0
           FROM (public.vw_mr08_verified_receipts payment_record
             JOIN public.orders order_record ON ((order_record.id = payment_record.order_id)))
          WHERE ((payment_record.category = 'operating'::text) AND (payment_record.paid_at IS NOT NULL))
        )
 SELECT events.branch_id,
    events.service_code,
    service_record.display_name AS service_display_name,
    events.activity_date,
    (sum(events.orders_received))::bigint AS orders_received,
    (sum(events.completed_orders))::bigint AS completed_orders,
    (sum(events.successful_payments))::bigint AS successful_payments,
    (sum(events.collected_revenue))::numeric(14,2) AS collected_revenue,
        CASE
            WHEN (count(*) FILTER (WHERE ((events.orders_received > 0) AND (events.output_quantity IS NULL))) > 0) THEN NULL::numeric
            ELSE (sum(events.output_quantity))::numeric(16,2)
        END AS output_quantity,
        CASE
            WHEN (events.service_code = ANY (ARRAY['bw_print'::text, 'colored_print'::text])) THEN 'pages'::text
            WHEN (events.service_code = 'book_binding'::text) THEN 'binding jobs'::text
            ELSE 'pieces'::text
        END AS output_unit
   FROM (events
     JOIN public.services service_record ON ((service_record.code = events.service_code)))
  GROUP BY events.branch_id, events.service_code, service_record.display_name, events.activity_date;
RESET ROLE; SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.get_branch_admin_orders(p_status text DEFAULT 'pending'::text, p_service text DEFAULT NULL::text, p_order_type text DEFAULT NULL::text, p_search text DEFAULT NULL::text, p_page integer DEFAULT 1)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_branch_id uuid;
  v_page integer;
  v_search text;
  v_total bigint;
  v_items jsonb;
  v_schedule jsonb;
BEGIN
  v_branch_id := public.current_branch_id();
  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'
     OR public.current_profile_id() IS NULL
     OR v_branch_id IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.branches
       WHERE id = v_branch_id AND is_active = true
     ) THEN
    RAISE EXCEPTION 'SwiftPress Orders requires an active assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  IF p_status IS NULL OR p_status NOT IN (
    'pending','confirmed','processing','ready_for_claiming','completed','closed'
  ) THEN
    RAISE EXCEPTION 'SwiftPress Orders status filter is invalid' USING ERRCODE = '22023';
  END IF;
  IF p_service IS NOT NULL AND p_service NOT IN (
    'bw_print','colored_print','book_binding','photo_print','tarpaulin_printing'
  ) THEN
    RAISE EXCEPTION 'SwiftPress Orders service filter is invalid' USING ERRCODE = '22023';
  END IF;
  IF p_order_type IS NOT NULL AND p_order_type NOT IN ('registered','walk_in') THEN
    RAISE EXCEPTION 'SwiftPress Orders type filter is invalid' USING ERRCODE = '22023';
  END IF;

  v_page := CASE WHEN COALESCE(p_page, 1) < 1 THEN 1 ELSE COALESCE(p_page, 1) END;
  v_search := NULLIF(pg_catalog.btrim(COALESCE(p_search, '')), '');
  IF v_search IS NOT NULL AND pg_catalog.length(v_search) > 100 THEN
    RAISE EXCEPTION 'SwiftPress Orders search is too long' USING ERRCODE = '22023';
  END IF;

  SELECT pg_catalog.count(*)
  INTO v_total
  FROM public.orders AS order_record
  WHERE order_record.branch_id = v_branch_id
    AND ((p_status='closed' AND order_record.closed_at IS NOT NULL) OR (p_status<>'closed' AND order_record.closed_at IS NULL AND order_record.status::text=p_status))
    AND (p_service IS NULL OR order_record.service_code = p_service)
    AND (p_order_type IS NULL OR order_record.order_type::text = p_order_type)
    AND (v_search IS NULL
      OR pg_catalog.strpos(pg_catalog.lower(order_record.order_reference), pg_catalog.lower(v_search)) > 0
      OR pg_catalog.strpos(pg_catalog.lower(order_record.customer_display_name_snapshot), pg_catalog.lower(v_search)) > 0);

  IF p_status = 'confirmed' THEN
    v_schedule := public.get_branch_standard_queue_schedule();
    -- Check eligible membership before pagination so a missing mapping cannot be hidden on another page.
    IF EXISTS (SELECT 1 FROM public.orders AS o
      WHERE o.branch_id = v_branch_id AND o.status = 'confirmed' AND o.closed_at IS NULL AND o.queue_lane = 'standard'
        AND (p_service IS NULL OR o.service_code = p_service)
        AND (p_order_type IS NULL OR o.order_type::text = p_order_type)
        AND (v_search IS NULL
          OR pg_catalog.strpos(pg_catalog.lower(o.order_reference), pg_catalog.lower(v_search)) > 0
          OR pg_catalog.strpos(pg_catalog.lower(o.customer_display_name_snapshot), pg_catalog.lower(v_search)) > 0)
        AND (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_array_elements(v_schedule->'items') AS s
          WHERE s->>'order_id' = o.id::text AND s->>'service_code' = o.service_code
            AND s->>'order_type' = o.order_type::text) <> 1) THEN
      RAISE EXCEPTION 'SwiftPress Orders Standard schedule is inconsistent' USING ERRCODE = '22023';
    END IF;
  END IF;

  WITH schedule_positions AS (
    SELECT (item->>'order_id')::uuid AS order_id,
      (item->>'effective_position')::integer AS effective_position
    FROM pg_catalog.jsonb_array_elements(
      COALESCE(v_schedule->'items', '[]'::jsonb)
    ) AS item
  ), filtered AS (
    SELECT order_record.*,
      CASE WHEN order_record.closed_at IS NOT NULL THEN NULL
        WHEN p_status = 'confirmed' AND order_record.queue_lane = 'standard'
        THEN schedule_position.effective_position
        ELSE queue_record.position END AS active_queue_position,
      CASE WHEN order_record.queue_lane = 'standard' THEN 0
        WHEN order_record.queue_lane = 'tarpaulin' THEN 1 ELSE 2 END AS lane_sort
    FROM public.orders AS order_record
    LEFT JOIN public.queue_entries AS queue_record
      ON queue_record.order_id = order_record.id
     AND queue_record.branch_id = v_branch_id
     AND queue_record.removed_at IS NULL
    LEFT JOIN schedule_positions AS schedule_position
      ON schedule_position.order_id = order_record.id
    WHERE order_record.branch_id = v_branch_id
      AND ((p_status='closed' AND order_record.closed_at IS NOT NULL) OR (p_status<>'closed' AND order_record.closed_at IS NULL AND order_record.status::text=p_status))
      AND (p_service IS NULL OR order_record.service_code = p_service)
      AND (p_order_type IS NULL OR order_record.order_type::text = p_order_type)
      AND (v_search IS NULL
        OR pg_catalog.strpos(pg_catalog.lower(order_record.order_reference), pg_catalog.lower(v_search)) > 0
        OR pg_catalog.strpos(pg_catalog.lower(order_record.customer_display_name_snapshot), pg_catalog.lower(v_search)) > 0)
    ORDER BY
      CASE WHEN p_status='closed' THEN order_record.closed_at END DESC,
      CASE WHEN p_status='closed' THEN order_record.id END DESC,
      CASE WHEN p_status = 'confirmed' THEN
        CASE WHEN order_record.queue_lane = 'standard' THEN 0
          WHEN order_record.queue_lane = 'tarpaulin' THEN 1 ELSE 2 END END ASC,
      CASE WHEN p_status = 'confirmed' THEN
        CASE WHEN order_record.queue_lane = 'standard' THEN schedule_position.effective_position
          ELSE queue_record.position END END ASC NULLS LAST,
      CASE WHEN p_status = 'confirmed' THEN order_record.id END ASC,
      CASE WHEN p_status NOT IN ('confirmed','completed','closed') THEN order_record.created_at END ASC,
      CASE WHEN p_status NOT IN ('confirmed','completed','closed') THEN order_record.id END ASC,
      CASE WHEN p_status = 'completed' THEN order_record.completed_at END DESC NULLS LAST,
      CASE WHEN p_status = 'completed' THEN order_record.created_at END DESC,
      CASE WHEN p_status = 'completed' THEN order_record.id END DESC
    LIMIT 25 OFFSET ((v_page - 1) * 25)
  )
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'id', filtered.id,
    'order_reference', filtered.order_reference,
    'customer_display_name', filtered.customer_display_name_snapshot,
    'order_type', filtered.order_type,
    'service_code', filtered.service_code,
    'service_display_name', filtered.service_display_name_snapshot,
    'total_amount', filtered.total_amount,
    'quantity', filtered.quantity,
    'total_pages', filtered.total_pages,
    'paper_size', filtered.paper_size,
    'created_at', filtered.created_at,
    'status', filtered.status, 'closed_at',filtered.closed_at,
    'queue_lane', filtered.queue_lane,
    'queue_position', filtered.active_queue_position
  ) ORDER BY
    CASE WHEN p_status='closed' THEN filtered.closed_at END DESC,
    CASE WHEN p_status='closed' THEN filtered.id END DESC,
    CASE WHEN p_status = 'confirmed' THEN filtered.lane_sort END ASC,
    CASE WHEN p_status = 'confirmed' THEN filtered.active_queue_position END ASC NULLS LAST,
    CASE WHEN p_status = 'confirmed' THEN filtered.id END ASC,
    CASE WHEN p_status NOT IN ('confirmed','completed','closed') THEN filtered.created_at END ASC,
    CASE WHEN p_status NOT IN ('confirmed','completed','closed') THEN filtered.id END ASC,
    CASE WHEN p_status = 'completed' THEN filtered.completed_at END DESC NULLS LAST,
    CASE WHEN p_status = 'completed' THEN filtered.created_at END DESC,
    CASE WHEN p_status = 'completed' THEN filtered.id END DESC
  ), '[]'::jsonb)
  INTO v_items
  FROM filtered;

  RETURN pg_catalog.jsonb_build_object(
    'cancellation_contract_version', 1,
    'standard_queue_contract_version', 1,
    'items', v_items,
    'total_count', v_total,
    'current_page', v_page,
    'page_size', 25,
    'total_pages', CASE WHEN v_total = 0 THEN 0
      ELSE pg_catalog.ceil(v_total / 25.0)::integer END
  );
END;
$function$
;
RESET ROLE; SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.get_branch_admin_reports(p_start_date date, p_end_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_actor_id uuid;
  v_branch_id uuid;
  v_start_at timestamptz;
  v_end_at timestamptz;
  v_branch record;
  v_orders_received bigint;
  v_confirmed bigint;
  v_completed bigint;
  v_registered_orders bigint;
  v_walk_in_orders bigint;
  v_unique_registered bigint;
  v_customers_served bigint;
  v_released bigint;
  v_revenue numeric(14,2);
  v_payment_count bigint;
  v_active_orders bigint;
  v_current_queue bigint;
  v_low_stock bigint;
  v_peak_hour integer;
  v_status_counts jsonb;
  v_payment_methods jsonb;
  v_revenue_order_type jsonb;
  v_daily jsonb;
  v_services jsonb;
  v_inventory_status jsonb;
  v_inventory_movements jsonb;
  v_queue jsonb;
  v_tarpaulin jsonb;
BEGIN
  IF p_start_date IS NULL OR p_end_date IS NULL THEN
    RAISE EXCEPTION 'SwiftPress reporting dates are required' USING ERRCODE = '22023';
  END IF;
  IF p_start_date > p_end_date THEN
    RAISE EXCEPTION 'SwiftPress reporting start date must not follow end date' USING ERRCODE = '22023';
  END IF;

  v_actor_id := public.current_profile_id();
  v_branch_id := public.current_branch_id();
  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'::public.user_role
     OR v_actor_id IS NULL OR v_branch_id IS NULL
     OR NOT public.is_branch_admin_for(v_branch_id) THEN
    RAISE EXCEPTION 'SwiftPress Reports requires an active assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  SELECT branch_record.name, branch_record.address
  INTO v_branch
  FROM public.profiles AS profile_record
  JOIN public.branches AS branch_record ON branch_record.id = profile_record.branch_id
  WHERE profile_record.id = v_actor_id
    AND profile_record.role = 'branch_admin'::public.user_role
    AND profile_record.is_active = true
    AND profile_record.branch_id = v_branch_id
    AND branch_record.is_active = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Reports requires an active assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  v_start_at := p_start_date::timestamp AT TIME ZONE 'Asia/Manila';
  v_end_at := (p_end_date + 1)::timestamp AT TIME ZONE 'Asia/Manila';

  SELECT pg_catalog.count(*) FILTER (WHERE created_at >= v_start_at AND created_at < v_end_at),
    pg_catalog.count(*) FILTER (WHERE confirmed_at >= v_start_at AND confirmed_at < v_end_at),
    pg_catalog.count(*) FILTER (WHERE completed_at >= v_start_at AND completed_at < v_end_at),
    pg_catalog.count(*) FILTER (WHERE created_at >= v_start_at AND created_at < v_end_at AND order_type = 'registered'),
    pg_catalog.count(*) FILTER (WHERE created_at >= v_start_at AND created_at < v_end_at AND order_type = 'walk_in'),
    pg_catalog.count(DISTINCT customer_id) FILTER (WHERE created_at >= v_start_at AND created_at < v_end_at AND order_type = 'registered' AND customer_id IS NOT NULL),
    pg_catalog.count(*) FILTER (WHERE status <> 'completed' AND closed_at IS NULL)
  INTO v_orders_received, v_confirmed, v_completed, v_registered_orders,
    v_walk_in_orders, v_unique_registered, v_active_orders
  FROM public.orders WHERE branch_id = v_branch_id;

  -- AR-01: served is distinct noncancelled registered intake plus noncancelled Walk-in visits.
  -- Historical intake/customer-activity projections remain unchanged.
  SELECT pg_catalog.count(DISTINCT customer_id) FILTER (WHERE order_type='registered')
    + pg_catalog.count(*) FILTER (WHERE order_type='walk_in')
  INTO v_customers_served
  FROM public.orders WHERE branch_id=v_branch_id AND closed_at IS NULL
    AND created_at>=v_start_at AND created_at<v_end_at;

  SELECT pg_catalog.jsonb_build_object(
    'pending', pg_catalog.count(*) FILTER (WHERE status = 'pending'),
    'confirmed', pg_catalog.count(*) FILTER (WHERE status = 'confirmed'),
    'processing', pg_catalog.count(*) FILTER (WHERE status = 'processing'),
    'ready_for_claiming', pg_catalog.count(*) FILTER (WHERE status = 'ready_for_claiming'),
    'completed', pg_catalog.count(*) FILTER (WHERE status = 'completed'))
  INTO v_status_counts FROM public.orders WHERE branch_id = v_branch_id AND closed_at IS NULL;

  SELECT pg_catalog.count(*) INTO v_released FROM public.release_records
  WHERE branch_id = v_branch_id AND action_type = 'order_released'
    AND occurred_at >= v_start_at AND occurred_at < v_end_at;

  SELECT COALESCE(pg_catalog.sum(amount), 0::numeric), pg_catalog.count(*)
  INTO v_revenue, v_payment_count FROM public.vw_mr08_verified_receipts
  WHERE branch_id = v_branch_id AND category = 'operating'
    AND paid_at >= v_start_at AND paid_at < v_end_at;

  SELECT pg_catalog.count(*) INTO v_current_queue FROM public.queue_entries
  WHERE branch_id = v_branch_id AND queue_lane = 'standard' AND removed_at IS NULL;
  SELECT pg_catalog.count(*) INTO v_low_stock FROM public.vw_inventory_status
  WHERE branch_id = v_branch_id AND quantity_on_hand <= minimum_threshold;

  SELECT ordering_hour INTO v_peak_hour FROM (
    SELECT EXTRACT(hour FROM pg_catalog.timezone('Asia/Manila', created_at))::integer AS ordering_hour,
      pg_catalog.count(*) AS order_count
    FROM public.orders WHERE branch_id = v_branch_id
      AND created_at >= v_start_at AND created_at < v_end_at
    GROUP BY ordering_hour ORDER BY order_count DESC, ordering_hour ASC LIMIT 1
  ) AS peak;

  SELECT pg_catalog.jsonb_build_object(
    'cash', COALESCE(pg_catalog.sum(amount) FILTER (WHERE method = 'cash'), 0::numeric),
    'gcash_counter', COALESCE(pg_catalog.sum(amount) FILTER (WHERE method = 'gcash_counter'), 0::numeric),
    'gcash_online', COALESCE(pg_catalog.sum(amount) FILTER (WHERE method = 'gcash_online'), 0::numeric))
  INTO v_payment_methods FROM public.vw_mr08_verified_receipts WHERE branch_id = v_branch_id
    AND category = 'operating' AND paid_at >= v_start_at AND paid_at < v_end_at;

  SELECT pg_catalog.jsonb_build_object(
    'registered', COALESCE(pg_catalog.sum(payment_record.amount) FILTER (WHERE order_record.order_type = 'registered'), 0::numeric),
    'walk_in', COALESCE(pg_catalog.sum(payment_record.amount) FILTER (WHERE order_record.order_type = 'walk_in'), 0::numeric))
  INTO v_revenue_order_type
  FROM public.vw_mr08_verified_receipts AS payment_record
  JOIN public.orders AS order_record ON order_record.id = payment_record.order_id
  WHERE payment_record.branch_id = v_branch_id AND payment_record.category = 'operating'
    AND payment_record.paid_at >= v_start_at AND payment_record.paid_at < v_end_at;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'date', calendar_day.day::date, 'orders_received', COALESCE(sales.orders_received, 0::bigint),
    'successful_payments', COALESCE(sales.successful_payments, 0::bigint),
    'collected_revenue', COALESCE(sales.collected_revenue, 0::numeric)) ORDER BY calendar_day.day), '[]'::jsonb)
  INTO v_daily
  FROM pg_catalog.generate_series(p_start_date::timestamp, p_end_date::timestamp, '1 day'::interval) AS calendar_day(day)
  LEFT JOIN public.vw_daily_sales AS sales ON sales.branch_id = v_branch_id AND sales.activity_date = calendar_day.day::date;

  WITH service_totals AS (
    SELECT service_record.code, service_record.display_name, service_record.sort_order,
      COALESCE(pg_catalog.sum(performance.orders_received), 0::numeric)::bigint AS orders_received,
      COALESCE(pg_catalog.sum(performance.completed_orders), 0::numeric)::bigint AS completed_orders,
      COALESCE(pg_catalog.sum(performance.successful_payments), 0::numeric)::bigint AS successful_payments,
      COALESCE(pg_catalog.sum(performance.collected_revenue), 0::numeric)::numeric(14,2) AS collected_revenue,
      CASE
        WHEN pg_catalog.count(*) FILTER (WHERE performance.orders_received > 0 AND performance.output_quantity IS NULL) > 0 THEN NULL
        ELSE COALESCE(pg_catalog.sum(performance.output_quantity), 0::numeric)::numeric(16,2)
      END AS output_quantity,
      CASE WHEN service_record.code IN ('bw_print', 'colored_print') THEN 'pages'
           WHEN service_record.code = 'book_binding' THEN 'binding jobs' ELSE 'pieces' END AS output_unit
    FROM public.services AS service_record
    LEFT JOIN public.vw_service_performance AS performance
      ON performance.branch_id = v_branch_id AND performance.service_code = service_record.code
     AND performance.activity_date BETWEEN p_start_date AND p_end_date
    WHERE service_record.code IN ('bw_print','colored_print','book_binding','photo_print','tarpaulin_printing')
    GROUP BY service_record.code, service_record.display_name, service_record.sort_order
  )
  SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'service_code', code, 'service_display_name', display_name,
    'orders_received', orders_received,
    'percentage_of_orders', CASE WHEN v_orders_received = 0 THEN 0 ELSE pg_catalog.round(orders_received * 100.0 / v_orders_received, 2) END,
    'completed_orders', completed_orders, 'successful_payments', successful_payments,
    'collected_revenue', collected_revenue,
    'average_order_value', public.swiftpress_mr08_average_order_value(v_branch_id,v_start_at,v_end_at,code),
    'output_quantity', output_quantity, 'output_unit', output_unit) ORDER BY sort_order, code)
  INTO v_services FROM service_totals;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'item_code', item_code, 'item_display_name', item_display_name, 'category', category,
    'base_unit', base_unit, 'reporting_unit', reporting_unit,
    'units_per_reporting_unit', units_per_reporting_unit,
    'quantity_on_hand', quantity_on_hand, 'minimum_threshold', minimum_threshold,
    'stock_status', stock_status) ORDER BY item_display_name), '[]'::jsonb)
  INTO v_inventory_status FROM public.vw_inventory_status WHERE branch_id = v_branch_id;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'item_code', item_code, 'item_display_name', item_display_name, 'category', category,
    'base_unit', base_unit, 'reporting_unit', reporting_unit,
    'units_per_reporting_unit', units_per_reporting_unit,
    'manual_restock', manual_restock, 'manual_adjustment', manual_adjustment, 'system_adjustment', system_adjustment,
    'automatic_consumption', automatic_consumption,
    'consumption_in_reporting_unit', CASE WHEN reporting_unit IS NULL THEN NULL ELSE pg_catalog.round(automatic_consumption / units_per_reporting_unit, 4) END,
    'net_movement', net_movement, 'transaction_count', transaction_count) ORDER BY item_display_name), '[]'::jsonb)
  INTO v_inventory_movements FROM (
    SELECT item_code, item_display_name, category, base_unit, reporting_unit, units_per_reporting_unit,
      pg_catalog.sum(manual_restock)::numeric(14,4) AS manual_restock,
      pg_catalog.sum(manual_adjustment)::numeric(14,4) AS manual_adjustment,
      pg_catalog.sum(system_adjustment)::numeric(14,4) AS system_adjustment,
      pg_catalog.sum(automatic_consumption)::numeric(14,4) AS automatic_consumption,
      pg_catalog.sum(net_movement)::numeric(14,4) AS net_movement,
      pg_catalog.sum(transaction_count)::bigint AS transaction_count
    FROM public.vw_inventory_movement WHERE branch_id = v_branch_id
      AND activity_date BETWEEN p_start_date AND p_end_date
    GROUP BY item_code, item_display_name, category, base_unit, reporting_unit, units_per_reporting_unit
  ) AS movement;

  SELECT pg_catalog.jsonb_build_object(
    'queue_entries', COALESCE(pg_catalog.sum(queue_entries), 0::numeric),
    'current_queue_count', v_current_queue,
    'average_queue_wait_seconds', CASE WHEN COALESCE(pg_catalog.sum(queue_wait_sample_count), 0::numeric) = 0 THEN NULL
      ELSE pg_catalog.round(pg_catalog.sum(queue_wait_total_seconds) / pg_catalog.sum(queue_wait_sample_count), 2) END,
    'longest_queue_wait_seconds', pg_catalog.max(longest_queue_wait_seconds),
    'average_job_duration_seconds', CASE WHEN COALESCE(pg_catalog.sum(job_duration_sample_count), 0::numeric) = 0 THEN NULL
      ELSE pg_catalog.round(pg_catalog.sum(job_duration_total_seconds) / pg_catalog.sum(job_duration_sample_count), 2) END,
    'average_confirmation_to_ready_seconds', CASE WHEN COALESCE(pg_catalog.sum(turnaround_sample_count), 0::numeric) = 0 THEN NULL
      ELSE pg_catalog.round(pg_catalog.sum(turnaround_total_seconds) / pg_catalog.sum(turnaround_sample_count), 2) END)
  INTO v_queue FROM public.vw_queue_performance WHERE branch_id = v_branch_id
    AND activity_date BETWEEN p_start_date AND p_end_date;

  SELECT pg_catalog.jsonb_build_object(
    'orders_received', COALESCE(pg_catalog.sum(orders_received), 0::numeric),
    'completed_orders', COALESCE(pg_catalog.sum(completed_orders), 0::numeric),
    'pieces_received', COALESCE(pg_catalog.sum(pieces_received), 0::numeric),
    'square_feet_received', COALESCE(pg_catalog.sum(square_feet_received), 0::numeric))
  INTO v_tarpaulin FROM public.vw_tarpaulin_production WHERE branch_id = v_branch_id
    AND activity_date BETWEEN p_start_date AND p_end_date;

  RETURN pg_catalog.jsonb_build_object(
    'reporting_contract_version',2,
    'financial_reconciliation',public.swiftpress_mr08_receipt_reconciliation(v_branch_id,p_start_date,p_end_date),
    'report', pg_catalog.jsonb_build_object('branch_name', v_branch.name, 'branch_address', v_branch.address,
      'start_date', p_start_date, 'end_date', p_end_date,
      'generated_at', pg_catalog.statement_timestamp(), 'currency', 'PHP'),
    'kpis', pg_catalog.jsonb_build_object('orders_received', v_orders_received, 'confirmed_orders', v_confirmed,
      'completed_orders', v_completed, 'collected_revenue', v_revenue,
      'successful_payment_count', v_payment_count,
      'average_order_value', public.swiftpress_mr08_average_order_value(v_branch_id,v_start_at,v_end_at),
      'registered_orders', v_registered_orders, 'walk_in_orders', v_walk_in_orders,
      'unique_registered_customers', v_unique_registered, 'walk_in_customer_visits', v_walk_in_orders,
      'total_customers_served', v_customers_served, 'released_orders', v_released,
      'active_orders', v_active_orders, 'current_queue_count', v_current_queue, 'low_stock_items', v_low_stock),
    'order_operations', pg_catalog.jsonb_build_object('current_status_counts', v_status_counts, 'peak_ordering_hour', v_peak_hour),
    'customer_activity', pg_catalog.jsonb_build_object('unique_registered_customers', v_unique_registered,
      'walk_in_customer_visits', v_walk_in_orders, 'total_customers_served', v_customers_served),
    'revenue_payments', pg_catalog.jsonb_build_object('collected_revenue', v_revenue,
      'successful_payment_count', v_payment_count,
      'average_order_value', public.swiftpress_mr08_average_order_value(v_branch_id,v_start_at,v_end_at),
      'by_payment_method', v_payment_methods, 'by_order_type', v_revenue_order_type),
    'daily_sales', v_daily, 'service_performance', v_services,
    'resource_utilization', v_inventory_movements, 'inventory_status', v_inventory_status,
    'queue_performance', v_queue, 'tarpaulin_production', v_tarpaulin);
END;
$function$
;
RESET ROLE; SET LOCAL ROLE swiftpress_super_admin_reporting_owner;
CREATE OR REPLACE FUNCTION public.get_super_admin_reports(p_branch_id uuid, p_start_date date, p_end_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_scope text; v_name text; v_branch_count bigint; v_active_branch_count bigint;
  v_current jsonb; v_peak integer; v_branch_rows jsonb; v_totals record;
  v_customers jsonb; v_unique bigint; v_customers_served bigint; v_status jsonb; v_daily jsonb; v_services jsonb;
  v_inventory jsonb; v_movement jsonb; v_queue jsonb; v_tarpaulin jsonb;
  v_start timestamptz; v_end timestamptz;
BEGIN
  IF NOT public.is_super_admin() OR public.current_user_role() IS DISTINCT FROM 'super_admin'::public.user_role THEN
    RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501';
  END IF;
  IF p_start_date IS NULL OR p_end_date IS NULL OR p_start_date>p_end_date THEN
    RAISE EXCEPTION 'Valid inclusive reporting dates required' USING ERRCODE='22023';
  END IF;
  IF p_branch_id IS NOT NULL THEN
    SELECT name INTO v_name FROM public.branches WHERE id=p_branch_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'Branch does not exist' USING ERRCODE='P0002'; END IF;
  END IF;
  v_scope:=CASE WHEN p_branch_id IS NULL THEN 'all_branches' ELSE 'branch' END;
  v_start:=p_start_date::timestamp AT TIME ZONE 'Asia/Manila';
  v_end:=(p_end_date+1)::timestamp AT TIME ZONE 'Asia/Manila';
  SELECT count(*),count(*) FILTER (WHERE is_active) INTO v_branch_count,v_active_branch_count FROM public.branches WHERE p_branch_id IS NULL OR id=p_branch_id;

  SELECT pg_catalog.jsonb_build_object('pending',count(*) FILTER (WHERE status='pending'),
    'confirmed',count(*) FILTER (WHERE status='confirmed'),'processing',count(*) FILTER (WHERE status='processing'),
    'ready_for_claiming',count(*) FILTER (WHERE status='ready_for_claiming'),'completed',count(*) FILTER (WHERE status='completed')),
    count(*) FILTER (WHERE status<>'completed' AND closed_at IS NULL)
  INTO v_status,v_active_branch_count FROM public.orders WHERE closed_at IS NULL AND (p_branch_id IS NULL OR branch_id=p_branch_id);
  SELECT ordering_hour INTO v_peak FROM (SELECT EXTRACT(hour FROM pg_catalog.timezone('Asia/Manila',created_at))::integer ordering_hour,
    count(*) n FROM public.orders WHERE (p_branch_id IS NULL OR branch_id=p_branch_id)
    AND created_at>=v_start AND created_at<v_end GROUP BY ordering_hour ORDER BY n DESC,ordering_hour LIMIT 1) h;

  SELECT COALESCE(sum(orders_received),0)::bigint orders_received,COALESCE(sum(confirmed_orders),0)::bigint confirmed_orders,
    COALESCE(sum(completed_orders),0)::bigint completed_orders,COALESCE(sum(registered_orders),0)::bigint registered_orders,
    COALESCE(sum(walk_in_orders),0)::bigint walk_in_orders,COALESCE(sum(successful_payments),0)::bigint successful_payments,
    COALESCE(sum(collected_revenue),0)::numeric(14,2) collected_revenue,
    COALESCE(sum(cash_revenue),0)::numeric(14,2) cash_revenue,
    COALESCE(sum(gcash_counter_revenue),0)::numeric(14,2) gcash_counter_revenue,
    COALESCE(sum(gcash_online_revenue),0)::numeric(14,2) gcash_online_revenue,
    COALESCE(sum(registered_revenue),0)::numeric(14,2) registered_revenue,
    COALESCE(sum(walk_in_revenue),0)::numeric(14,2) walk_in_revenue,
    COALESCE(sum(released_orders),0)::bigint released_orders
  INTO v_totals FROM public.vw_branch_performance WHERE (p_branch_id IS NULL OR branch_id=p_branch_id)
    AND activity_date BETWEEN p_start_date AND p_end_date;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('branch_id',b.id,'branch_name',b.name,
    'branch_is_active',b.is_active,'orders_received',COALESCE(x.orders_received,0),
    'confirmed_orders',COALESCE(x.confirmed_orders,0),'completed_orders',COALESCE(x.completed_orders,0),
    'registered_orders',COALESCE(x.registered_orders,0),'walk_in_orders',COALESCE(x.walk_in_orders,0),
    'successful_payments',COALESCE(x.successful_payments,0),'collected_revenue',COALESCE(x.collected_revenue,0),
    'average_order_value',public.swiftpress_mr08_average_order_value(b.id,v_start,v_end),
    'released_orders',COALESCE(x.released_orders,0),'inventory_transaction_count',COALESCE(x.inventory_transaction_count,0),
    'active_orders',(SELECT count(*) FROM public.orders o WHERE o.branch_id=b.id AND o.status<>'completed' AND o.closed_at IS NULL),
    'current_standard_queue_count',(SELECT count(*) FROM public.queue_entries q WHERE q.branch_id=b.id AND q.queue_lane='standard' AND q.removed_at IS NULL),
    'low_stock_items',(SELECT count(*) FROM public.vw_inventory_status i WHERE i.branch_id=b.id AND i.stock_status='low_stock'),
    'out_of_stock_items',(SELECT count(*) FROM public.vw_inventory_status i WHERE i.branch_id=b.id AND i.stock_status='out_of_stock'))
    ORDER BY pg_catalog.lower(b.name),b.id),'[]'::jsonb) INTO v_branch_rows
  FROM public.branches b LEFT JOIN (SELECT branch_id,sum(orders_received) orders_received,sum(confirmed_orders) confirmed_orders,
    sum(completed_orders) completed_orders,sum(registered_orders) registered_orders,sum(walk_in_orders) walk_in_orders,
    sum(successful_payments) successful_payments,sum(collected_revenue) collected_revenue,sum(released_orders) released_orders,
    sum(inventory_transaction_count) inventory_transaction_count FROM public.vw_branch_performance
    WHERE activity_date BETWEEN p_start_date AND p_end_date GROUP BY branch_id) x ON x.branch_id=b.id
  WHERE p_branch_id IS NULL OR b.id=p_branch_id;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('branch_id',c.branch_id,'branch_name',b.name,
    'customer_id',c.customer_id,'customer_display_name',c.customer_display_name,
    'orders_received',c.orders_received,'successful_payments',c.successful_payments,
    'collected_revenue',c.collected_revenue,'last_activity_at',c.last_activity_at)
    ORDER BY pg_catalog.lower(c.customer_display_name),c.customer_id,c.branch_id),'[]'::jsonb),
    count(DISTINCT c.customer_id) INTO v_customers,v_unique
  FROM (SELECT branch_id,customer_id,customer_display_name,sum(orders_received)::bigint orders_received,
    sum(successful_payments)::bigint successful_payments,sum(collected_revenue)::numeric(14,2) collected_revenue,
    max(last_activity_at) last_activity_at FROM public.vw_customer_activity
    WHERE (p_branch_id IS NULL OR branch_id=p_branch_id) AND activity_date BETWEEN p_start_date AND p_end_date
    GROUP BY branch_id,customer_id,customer_display_name) c JOIN public.branches b ON b.id=c.branch_id;

  -- AR-01: distinct identities across the requested scope, never summed branch distincts.
  SELECT count(DISTINCT customer_id) FILTER (WHERE order_type='registered')
    + count(*) FILTER (WHERE order_type='walk_in')
  INTO v_customers_served FROM public.orders
  WHERE closed_at IS NULL AND (p_branch_id IS NULL OR branch_id=p_branch_id)
    AND created_at>=v_start AND created_at<v_end;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('date',d.day::date,
    'orders_received',COALESCE(s.orders_received,0),'successful_payments',COALESCE(s.successful_payments,0),
    'collected_revenue',COALESCE(s.collected_revenue,0)) ORDER BY d.day),'[]'::jsonb) INTO v_daily
  FROM pg_catalog.generate_series(p_start_date::timestamp,p_end_date::timestamp,'1 day'::interval) d(day)
  LEFT JOIN (SELECT activity_date,sum(orders_received) orders_received,sum(successful_payments) successful_payments,
    sum(collected_revenue) collected_revenue FROM public.vw_daily_sales
    WHERE p_branch_id IS NULL OR branch_id=p_branch_id GROUP BY activity_date) s ON s.activity_date=d.day::date;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('service_code',z.service_code,
    'service_display_name',z.service_display_name,'orders_received',z.orders_received,
    'percentage_of_orders',CASE WHEN v_totals.orders_received=0 THEN 0 ELSE pg_catalog.round(z.orders_received*100.0/v_totals.orders_received,2) END,
    'completed_orders',z.completed_orders,'successful_payments',z.successful_payments,
    'collected_revenue',z.collected_revenue,'average_order_value',public.swiftpress_mr08_average_order_value(p_branch_id,v_start,v_end,z.service_code),
    'output_quantity',z.output_quantity,'output_unit',z.output_unit) ORDER BY z.sort_order),'[]'::jsonb) INTO v_services
  FROM (SELECT codes.service_code,codes.service_display_name,codes.sort_order,
    COALESCE(sum(s.orders_received),0)::bigint orders_received,COALESCE(sum(s.completed_orders),0)::bigint completed_orders,
    COALESCE(sum(s.successful_payments),0)::bigint successful_payments,COALESCE(sum(s.collected_revenue),0)::numeric(14,2) collected_revenue,
    CASE WHEN count(*) FILTER (WHERE s.orders_received>0 AND s.output_quantity IS NULL)>0 THEN NULL
      ELSE COALESCE(sum(s.output_quantity),0)::numeric(16,2) END output_quantity,codes.output_unit
    FROM (VALUES ('bw_print','B&W Print',1,'pages'),('colored_print','Colored Print',2,'pages'),
      ('book_binding','Book Binding',3,'binding jobs'),('photo_print','Photo Print',4,'pieces'),
      ('tarpaulin_printing','Tarpaulin Printing',5,'pieces')) codes(service_code,service_display_name,sort_order,output_unit)
    LEFT JOIN public.vw_service_performance s ON s.service_code=codes.service_code
      AND (p_branch_id IS NULL OR s.branch_id=p_branch_id) AND s.activity_date BETWEEN p_start_date AND p_end_date
    GROUP BY codes.service_code,codes.service_display_name,codes.sort_order,codes.output_unit) z;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('branch_id',i.branch_id,'branch_name',b.name,
    'item_code',i.item_code,'item_display_name',i.item_display_name,'category',i.category,'base_unit',i.base_unit,
    'reporting_unit',i.reporting_unit,'units_per_reporting_unit',i.units_per_reporting_unit,
    'quantity_on_hand',i.quantity_on_hand,'minimum_threshold',i.minimum_threshold,'stock_status',i.stock_status)
    ORDER BY pg_catalog.lower(b.name),i.item_display_name,i.item_code),'[]'::jsonb) INTO v_inventory
  FROM public.vw_inventory_status i JOIN public.branches b ON b.id=i.branch_id WHERE p_branch_id IS NULL OR i.branch_id=p_branch_id;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('branch_id',m.branch_id,'branch_name',b.name,
    'item_code',m.item_code,'item_display_name',m.item_display_name,'category',m.category,'base_unit',m.base_unit,
    'reporting_unit',m.reporting_unit,'units_per_reporting_unit',m.units_per_reporting_unit,
    'manual_restock',m.manual_restock,'manual_adjustment',m.manual_adjustment,'system_adjustment',m.system_adjustment,'automatic_consumption',m.automatic_consumption,
    'consumption_in_reporting_unit',CASE WHEN m.reporting_unit IS NULL THEN NULL ELSE pg_catalog.round(m.automatic_consumption/m.units_per_reporting_unit,4) END,
    'net_movement',m.net_movement,'transaction_count',m.transaction_count)
    ORDER BY pg_catalog.lower(b.name),m.item_display_name,m.item_code),'[]'::jsonb) INTO v_movement
  FROM (SELECT branch_id,item_code,item_display_name,category,base_unit,reporting_unit,units_per_reporting_unit,
    sum(manual_restock)::numeric(14,4) manual_restock,sum(manual_adjustment)::numeric(14,4) manual_adjustment,sum(system_adjustment)::numeric(14,4) system_adjustment,
    sum(automatic_consumption)::numeric(14,4) automatic_consumption,sum(net_movement)::numeric(14,4) net_movement,
    sum(transaction_count)::bigint transaction_count FROM public.vw_inventory_movement
    WHERE (p_branch_id IS NULL OR branch_id=p_branch_id) AND activity_date BETWEEN p_start_date AND p_end_date
    GROUP BY branch_id,item_code,item_display_name,category,base_unit,reporting_unit,units_per_reporting_unit) m
  JOIN public.branches b ON b.id=m.branch_id;

  SELECT pg_catalog.jsonb_build_object('queue_entries',COALESCE(sum(q.queue_entries),0),
    'current_standard_queue_count',(SELECT count(*) FROM public.queue_entries e WHERE e.queue_lane='standard'
      AND e.removed_at IS NULL AND (p_branch_id IS NULL OR e.branch_id=p_branch_id)),
    'average_queue_wait_seconds',CASE WHEN COALESCE(sum(q.queue_wait_sample_count),0)=0 THEN NULL ELSE pg_catalog.round(sum(q.queue_wait_total_seconds)/sum(q.queue_wait_sample_count),2) END,
    'longest_queue_wait_seconds',max(q.longest_queue_wait_seconds),
    'average_job_duration_seconds',CASE WHEN COALESCE(sum(q.job_duration_sample_count),0)=0 THEN NULL ELSE pg_catalog.round(sum(q.job_duration_total_seconds)/sum(q.job_duration_sample_count),2) END,
    'average_confirmation_to_ready_seconds',CASE WHEN COALESCE(sum(q.turnaround_sample_count),0)=0 THEN NULL ELSE pg_catalog.round(sum(q.turnaround_total_seconds)/sum(q.turnaround_sample_count),2) END,
    'branches',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('branch_id',z.branch_id,'branch_name',b.name,
      'queue_entries',z.queue_entries,'current_standard_queue_count',(SELECT count(*) FROM public.queue_entries e
        WHERE e.branch_id=z.branch_id AND e.queue_lane='standard' AND e.removed_at IS NULL),
      'average_queue_wait_seconds',CASE WHEN z.wait_samples=0 THEN NULL ELSE pg_catalog.round(z.wait_total/z.wait_samples,2) END,
      'longest_queue_wait_seconds',z.longest_wait,
      'average_job_duration_seconds',CASE WHEN z.job_samples=0 THEN NULL ELSE pg_catalog.round(z.job_total/z.job_samples,2) END,
      'average_confirmation_to_ready_seconds',CASE WHEN z.turn_samples=0 THEN NULL ELSE pg_catalog.round(z.turn_total/z.turn_samples,2) END)
      ORDER BY pg_catalog.lower(b.name),z.branch_id) FROM (SELECT branch_id,sum(queue_entries) queue_entries,
      sum(queue_wait_sample_count) wait_samples,sum(queue_wait_total_seconds) wait_total,max(longest_queue_wait_seconds) longest_wait,
      sum(job_duration_sample_count) job_samples,sum(job_duration_total_seconds) job_total,
      sum(turnaround_sample_count) turn_samples,sum(turnaround_total_seconds) turn_total FROM public.vw_queue_performance
      WHERE (p_branch_id IS NULL OR branch_id=p_branch_id) AND activity_date BETWEEN p_start_date AND p_end_date GROUP BY branch_id) z
      JOIN public.branches b ON b.id=z.branch_id),'[]'::jsonb)) INTO v_queue
  FROM public.vw_queue_performance q WHERE (p_branch_id IS NULL OR q.branch_id=p_branch_id)
    AND q.activity_date BETWEEN p_start_date AND p_end_date;

  SELECT pg_catalog.jsonb_build_object('orders_received',COALESCE(sum(t.orders_received),0),
    'completed_orders',COALESCE(sum(t.completed_orders),0),'pieces_received',COALESCE(sum(t.pieces_received),0),
    'square_feet_received',COALESCE(sum(t.square_feet_received),0),
    'branches',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('branch_id',z.branch_id,
      'branch_name',b.name,'orders_received',z.orders_received,'completed_orders',z.completed_orders,
      'pieces_received',z.pieces_received,'square_feet_received',z.square_feet_received)
      ORDER BY pg_catalog.lower(b.name),z.branch_id) FROM (SELECT branch_id,sum(orders_received) orders_received,
      sum(completed_orders) completed_orders,sum(pieces_received) pieces_received,sum(square_feet_received) square_feet_received
      FROM public.vw_tarpaulin_production WHERE (p_branch_id IS NULL OR branch_id=p_branch_id)
      AND activity_date BETWEEN p_start_date AND p_end_date GROUP BY branch_id) z
      JOIN public.branches b ON b.id=z.branch_id),'[]'::jsonb)) INTO v_tarpaulin
  FROM public.vw_tarpaulin_production t WHERE (p_branch_id IS NULL OR t.branch_id=p_branch_id)
    AND t.activity_date BETWEEN p_start_date AND p_end_date;

  RETURN pg_catalog.jsonb_build_object(
    'reporting_contract_version',2,
    'financial_reconciliation',public.swiftpress_mr08_receipt_reconciliation(p_branch_id,p_start_date,p_end_date),
    'report',pg_catalog.jsonb_build_object('scope',v_scope,'selected_branch_id',p_branch_id,
      'selected_branch_name',v_name,'start_date',p_start_date,'end_date',p_end_date,
      'generated_at',pg_catalog.statement_timestamp(),'currency','PHP'),
    'branches',(SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',id,'name',name,
      'address',address,'is_active',is_active) ORDER BY pg_catalog.lower(name),id),'[]'::jsonb) FROM public.branches),
    'kpis',pg_catalog.jsonb_build_object('branch_count',v_branch_count,
      'active_branch_count',(SELECT count(*) FROM public.branches WHERE is_active AND (p_branch_id IS NULL OR id=p_branch_id)),
      'orders_received',v_totals.orders_received,'confirmed_orders',v_totals.confirmed_orders,
      'completed_orders',v_totals.completed_orders,'collected_revenue',v_totals.collected_revenue,
      'successful_payment_count',v_totals.successful_payments,
      'average_order_value',public.swiftpress_mr08_average_order_value(p_branch_id,v_start,v_end),
      'registered_orders',v_totals.registered_orders,'walk_in_orders',v_totals.walk_in_orders,
      'unique_registered_customers',v_unique,'walk_in_customer_visits',v_totals.walk_in_orders,
      'total_customers_served',v_customers_served,'released_orders',v_totals.released_orders,
      'active_orders',v_active_branch_count,'current_standard_queue_count',v_queue->'current_standard_queue_count',
      'low_stock_items',(SELECT count(*) FROM public.vw_inventory_status WHERE stock_status='low_stock' AND (p_branch_id IS NULL OR branch_id=p_branch_id)),
      'out_of_stock_items',(SELECT count(*) FROM public.vw_inventory_status WHERE stock_status='out_of_stock' AND (p_branch_id IS NULL OR branch_id=p_branch_id))),
    'order_operations',pg_catalog.jsonb_build_object('current_status_counts',v_status,'peak_ordering_hour',v_peak),
    'customer_activity',pg_catalog.jsonb_build_object('unique_registered_customers',v_unique,
      'walk_in_customer_visits',v_totals.walk_in_orders,'total_customers_served',v_customers_served,
      'registered_customers',v_customers),
    'revenue_payments',pg_catalog.jsonb_build_object('collected_revenue',v_totals.collected_revenue,
      'successful_payment_count',v_totals.successful_payments,
      'average_order_value',public.swiftpress_mr08_average_order_value(p_branch_id,v_start,v_end),
      'by_payment_method',pg_catalog.jsonb_build_object('cash',v_totals.cash_revenue,'gcash_counter',v_totals.gcash_counter_revenue,
        'gcash_online',v_totals.gcash_online_revenue),
      'by_order_type',pg_catalog.jsonb_build_object('registered',v_totals.registered_revenue,'walk_in',v_totals.walk_in_revenue)),
    'daily_sales',v_daily,'service_performance',v_services,'branch_performance',v_branch_rows,
    'resource_utilization',v_movement,'inventory_status',v_inventory,
    'queue_performance',v_queue,'tarpaulin_production',v_tarpaulin);
END $function$
;
RESET ROLE; SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.swiftpress_mr08_average_order_value(p_branch uuid, p_start timestamp with time zone, p_end timestamp with time zone, p_service text DEFAULT NULL::text)
 RETURNS numeric
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT COALESCE(round(avg(o.total_amount),2),0) FROM public.orders o
 WHERE (p_branch IS NULL OR o.branch_id=p_branch) AND (p_service IS NULL OR o.service_code=p_service)
 AND o.closed_at IS NULL AND o.created_at>=p_start AND o.created_at<p_end
$function$
;
RESET ROLE; SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.close_mr08_order_with_reason(p_order_id uuid, p_reason text, p_confirm_physical_safe_stop boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE o public.orders%ROWTYPE; row record; v_position integer:=0; n timestamptz:=clock_timestamp();
BEGIN
 SELECT * INTO o FROM public.orders WHERE id=p_order_id;
 IF NOT FOUND OR NOT(public.is_branch_admin_for(o.branch_id) OR public.is_super_admin()) THEN
  RAISE EXCEPTION 'SwiftPress closure requires an authorized active administrator' USING ERRCODE='42501'; END IF;
 -- Same lane lock as Start, before any submission/order row locks.
 PERFORM pg_advisory_xact_lock(hashtextextended(o.branch_id::text||':'||o.queue_lane::text,0));
 PERFORM 1 FROM public.order_submissions WHERE id=o.submission_id FOR UPDATE;
 SELECT * INTO o FROM public.orders WHERE id=p_order_id FOR UPDATE;
 IF p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 1 AND 500 THEN
  RAISE EXCEPTION 'A business closure reason is required' USING ERRCODE='22023'; END IF;
 IF o.closed_at IS NOT NULL THEN
  IF o.closure_reason IS DISTINCT FROM btrim(p_reason) THEN
   RAISE EXCEPTION 'SwiftPress closure evidence is immutable' USING ERRCODE='PT409'; END IF;
  RETURN jsonb_build_object('order_id',o.id,'closed_at',o.closed_at,'already_closed',true);
 END IF;
 IF o.status='completed' OR EXISTS(SELECT 1 FROM public.release_records WHERE order_id=o.id AND action_type='order_released') THEN
  RAISE EXCEPTION 'Released orders cannot be closed' USING ERRCODE='55000'; END IF;
 IF o.status NOT IN ('confirmed','processing') THEN
  RAISE EXCEPTION 'Only Confirmed or Processing orders can be cancelled; refresh the order' USING ERRCODE='PT409'; END IF;
 IF o.status='processing' AND p_confirm_physical_safe_stop IS DISTINCT FROM true THEN
  RAISE EXCEPTION 'Physical production safe-stop confirmation is required' USING ERRCODE='55000'; END IF;
 PERFORM public.swiftpress_mr08_assert_attempts_terminal(o.submission_id);
 UPDATE public.orders SET closed_at=n,closure_actor=public.current_profile_id(),closure_reason=btrim(p_reason),
  physical_safe_stop_at=CASE WHEN status='processing' THEN n END,
  physical_safe_stop_actor=CASE WHEN status='processing' THEN public.current_profile_id() END WHERE id=o.id;
 UPDATE public.claim_tokens SET status='invalidated',encrypted_token=NULL,invalidated_at=n,
  invalidation_reason='order_closed',invalidated_by=public.current_profile_id() WHERE order_id=o.id AND status='active';
 UPDATE public.queue_entries SET removed_at=n,removal_reason='order_closed' WHERE order_id=o.id AND removed_at IS NULL;
 FOR row IN SELECT id FROM public.queue_entries WHERE branch_id=o.branch_id AND queue_lane=o.queue_lane
   AND removed_at IS NULL ORDER BY queue_entries.position,id LOOP
  v_position:=v_position+1; UPDATE public.queue_entries SET position=v_position WHERE id=row.id;
 END LOOP;
 INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at)
 VALUES(o.id,o.status,o.status,'admin',public.current_profile_id(),
   'Cancelled — Not Fulfilled; reason: '||btrim(p_reason),n);
 IF o.queue_lane='standard' THEN PERFORM public.swiftpress_recalculate_standard_estimates(o.branch_id); END IF;
 RETURN jsonb_build_object('order_id',o.id,'closed_at',n,'already_closed',false);
END $function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner,swiftpress_super_admin_reporting_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
REVOKE swiftpress_super_admin_reporting_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN
 IF EXISTS((SELECT * FROM mr08_ad01_members EXCEPT SELECT * FROM pg_auth_members)
 UNION ALL(SELECT * FROM pg_auth_members EXCEPT SELECT * FROM mr08_ad01_members))
 OR (SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace) IS DISTINCT FROM (SELECT nspacl FROM mr08_ad01_schema)
 OR EXISTS(SELECT 1 FROM mr08_ad01_functions b JOIN pg_proc p USING(oid) WHERE b.metadata IS DISTINCT FROM to_jsonb(p)-'prosrc')
 OR EXISTS(SELECT 1 FROM mr08_ad01_views b JOIN pg_class c USING(oid) WHERE ROW(b.relowner,b.relacl,b.reloptions) IS DISTINCT FROM ROW(c.relowner,c.relacl,c.reloptions))
 OR EXISTS((SELECT * FROM mr08_ad01_columns EXCEPT SELECT attrelid,attnum,attname,atttypid,atttypmod,attacl FROM pg_attribute WHERE attrelid IN(SELECT oid FROM mr08_ad01_views) AND attnum>0 AND NOT attisdropped)
 UNION ALL(SELECT attrelid,attnum,attname,atttypid,atttypmod,attacl FROM pg_attribute WHERE attrelid IN(SELECT oid FROM mr08_ad01_views) AND attnum>0 AND NOT attisdropped EXCEPT SELECT * FROM mr08_ad01_columns))
 OR EXISTS((SELECT metadata FROM mr08_ad01_policies EXCEPT SELECT to_jsonb(p) FROM pg_policy p)
 UNION ALL(SELECT to_jsonb(p) FROM pg_policy p EXCEPT SELECT metadata FROM mr08_ad01_policies))
 OR EXISTS(SELECT 1 FROM mr08_ad01_table_acls b JOIN pg_class c USING(oid) WHERE ROW(b.relowner,b.relacl,b.relrowsecurity,b.relforcerowsecurity) IS DISTINCT FROM ROW(c.relowner,c.relacl,c.relrowsecurity,c.relforcerowsecurity))
 OR EXISTS(SELECT 1 FROM mr08_ad01_attribute_acls b JOIN pg_attribute a ON a.attrelid=b.attrelid AND a.attnum=b.attnum WHERE a.attacl IS DISTINCT FROM b.attacl)
 OR (SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r')<>41
 OR has_table_privilege('anon','public.vw_mr08_verified_receipts','SELECT')
 OR has_table_privilege('authenticated','public.vw_mr08_verified_receipts','SELECT')
 OR has_table_privilege('service_role','public.vw_mr08_verified_receipts','SELECT')
 OR has_function_privilege('anon','public.swiftpress_mr08_receipt_reconciliation(uuid,date,date)','EXECUTE')
 OR has_function_privilege('authenticated','public.swiftpress_mr08_receipt_reconciliation(uuid,date,date)','EXECUTE')
 OR has_function_privilege('service_role','public.swiftpress_mr08_receipt_reconciliation(uuid,date,date)','EXECUTE') THEN
 RAISE EXCEPTION 'MR-08 AD-01 changed protected metadata or leaked authority' USING ERRCODE='55000'; END IF;
END $verify$;
COMMIT;
