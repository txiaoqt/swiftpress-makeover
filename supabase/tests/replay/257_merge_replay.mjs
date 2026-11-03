/** Source-replayed merge compatibility; reviewed candidate manifest is local-only.
 * Old sealed manifests stay immutable. This never claims hosted release approval.
 */
import assert from 'node:assert/strict'
import {readFileSync,writeFileSync,existsSync} from 'node:fs'
import {createHash} from 'node:crypto'
import {verify,sql,replayPlan,evidencePath,db,docker} from './257_merge_environment.mjs'
const sha=s=>createHash('sha256').update(s).digest('hex')
const membershipContracts={
 "supabase/migrations/20260724124422_extensions.sql": {
  "sha256_lf": "dcaa54ca37b08edb27ee09fb8749ce45c2366fbc338287ea087c2d4929096898",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260727103139_create_enum_types.sql": {
  "sha256_lf": "c00b70d3efdd17cfb5d37e97365d4bb60e1fe54b30a30c3dd60b533410c8eb0e",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260727184706_add_tarpaulin_enum_support.sql": {
  "sha256_lf": "79ebb0a81816f6e4a574b3929fba6a341442bc1aff85b068de4ede56d22f26c3",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260728190402_create_foundational_identity_tables.sql": {
  "sha256_lf": "b3230f81c69db906a54903d5d9c75d90effc76fe902b63813a28945e25c9ab1b",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260728214641_create_services_and_standard_pricing.sql": {
  "sha256_lf": "8645e6536201b10d685a35fcdd83f25a42c910b3c01f04c67716c349100b0e40",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260729120001_create_tarpaulin_configuration.sql": {
  "sha256_lf": "e421d02630226f457d4a586538f11ffc17f563432a254156610e4e0eea4c9478",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260729165453_create_sessions_and_submissions.sql": {
  "sha256_lf": "93012cbeed4d881b7e0ef022235a0ab5e66d986b3004fb5f3f5fa97189dfcc17",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260729210435_create_orders.sql": {
  "sha256_lf": "8f9d32f14108a24680a39d9621db6b8cabd2ce1a7f910fa259f1a9b8c94dcd05",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260730092146_create_order_files.sql": {
  "sha256_lf": "a8c38ee4e3f5556a646c80b0a3d238642845d24421f1df75462f1c29211998e4",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260730151919_create_submission_finishing_items.sql": {
  "sha256_lf": "90b968969d383a538a198fe36f4ae56a684d00708d0d61b44955667c9aa2ff01",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260730174215_create_submission_tarpaulin_details.sql": {
  "sha256_lf": "1e9ba38a52ed4c19550f07c0b100124753bc93a34e0606b121e73dfe2fd772b8",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260731131408_create_submission_tarpaulin_addons.sql": {
  "sha256_lf": "cde6afd04341923920490a573863ac79cdb1dea46ec55104e87108ebb6f6eb95",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260731170934_create_file_analyses.sql": {
  "sha256_lf": "4da271a25870f4dfb76bf463a7bb03c15a2af7bd1e945f0bf229bf76b6113966",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260731194609_create_file_page_analyses.sql": {
  "sha256_lf": "e354f216499a565d1a424a64b5504285008023ef911b602eaa840c3577f94216",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260731221510_create_submission_cost_items.sql": {
  "sha256_lf": "acfbec9fa3290059dbdc66e12b09a04aaee228b4694dc8be76cd0d1fa91a3ee2",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260731231801_create_payments.sql": {
  "sha256_lf": "d97030f25a4f2dcf0d51d6db61b4dc77e3c42f91ccdb2d0b7cd6c4f2b323b716",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260801192556_create_queue_entries.sql": {
  "sha256_lf": "75d9a5019c9f6c0242e579ae7e84e360089f9d907145b58a746702df84a5aba1",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260802132445_create_order_estimates.sql": {
  "sha256_lf": "b39bfd55f5c95eb9649e15abc9afe71930034dafa00c415cf711e449fe10f505",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260802150543_create_order_status_history.sql": {
  "sha256_lf": "9c239f05c7e91372355ef1a70dccef63f53150af802b979a6bf7cb84ff135b05",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260803064151_create_claim_tokens.sql": {
  "sha256_lf": "d7ffbaa6b0b3403f3e440d69f6405c262dde5d192759eca6bbc42ec24fd0127c",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260803155000_create_release_records.sql": {
  "sha256_lf": "69586e9cdd5872dbda17ee99690afd6daee440bbfd3507ee1cc620b2d42dfdd1",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260803183000_create_notifications.sql": {
  "sha256_lf": "221ca8ef7af8190a03fdf6303ccb496fdf86e2d0079809918901e958031e9d5f",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260803193800_create_push_subscriptions.sql": {
  "sha256_lf": "4515d2fac6466f90697704f38f6e4e54f68febe041298f14239196e100b740db",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260803215500_create_branch_inventory.sql": {
  "sha256_lf": "8d3fbc5acfe199470bb8a741b35eb68ef1731c2035514b1582f81e44243957da",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260804071500_create_inventory_usage_rules.sql": {
  "sha256_lf": "09bfeeca036dd5686454acef6bfab9688997ca35f26bcdcd842ef6aa395e8d23",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260804153220_create_inventory_transactions.sql": {
  "sha256_lf": "70875089f3444c1e896f5a38b025d0e5aa606a240851015e50f3711cd2268d01",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260804231414_create_protected_function_security_foundation.sql": {
  "sha256_lf": "fc05e6394ecf352c51f88662db39ff5585d3f8bef9d69ef7c5f6b010928496c8",
  "creates": [
   {
    "role": "swiftpress_function_owner"
   }
  ],
  "roles": [
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "170fc1a9cc0d842782a9db74a2f8b8f411af56da11d916f50d5496f1fd2e2aaa"
 },
 "supabase/migrations/20260805105331_create_initialize_branch_inventory.sql": {
  "sha256_lf": "79d0ec4c47df5df01827a3b2a10e32efa775af450e7f3df91378c7a314652afa",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "d10c461f882f70e9359e8f387ad75f51aedfe0d1151c65ee399815465efba96a"
 },
 "supabase/migrations/20260805141604_create_initialize_new_inventory_item_for_branches.sql": {
  "sha256_lf": "ecfef7c28dcedafb796f7e5d90c11880b81eafd128a6941c34b1be277b0a910d",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "cf82d91e229041f6890ba03a7dab8293d00e204341d9057aa2945fc06d466aef"
 },
 "supabase/migrations/20260805181432_create_append_only_audit_integrity.sql": {
  "sha256_lf": "1c3e2d9645572c935dc8bfb69ce7bec1191a88473cd3a42668bd895baf9710ee",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "621086a9d1af96822a384470218f12064654226ccbbbc83ce32427ff6da5f906"
 },
 "supabase/migrations/20260805194452_create_authorization_helpers.sql": {
  "sha256_lf": "72a9d8fb17f46e8b590986ae5fd2e39f15f1bcb3690b855022065db7bcc02afc",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "afec9f59f50022a3458221e4e79c2903a66578e2d1ddc63329dd1c3c3aa75aae"
 },
 "supabase/migrations/20260805214754_create_branch_lifecycle_functions.sql": {
  "sha256_lf": "21fa304654ff18448d1d9d5a559b38c413ba217f788c7312d44f2eff9f3306d5",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "386c10559b4880281bbbc11d9cdc1facd797c891da91e20e8748adb97904a3a0"
 },
 "supabase/migrations/20260806065542_create_pricing_configuration_cross_reference_validation.sql": {
  "sha256_lf": "ca09433669b0691f5be3fd68ea383105ba589575dad3b28728804fa017db8571",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "ffb754fd29f1e7e2902a5755ad3e8930287eec45fa0739e426f0da65b3af4b57"
 },
 "supabase/migrations/20260806085544_create_service_contract_and_tarpaulin_size_validation.sql": {
  "sha256_lf": "38f31a05ba6be2b45e27ff140aa1ce52b0662095b45aaa273bcd50c49036e153",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "776bb431825c6713d1f42cc7b975bf9a581b55e54f6a036f9e267101286b8daf"
 },
 "supabase/migrations/20260806095658_create_inventory_usage_rule_selector_validation.sql": {
  "sha256_lf": "4d5c3cfdc3588c8ffd10d1870327a1615f8390c9ce8da19bf398325be40b1386",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "7e8dde1bfcaa776d6e00a7c8ab265ee1a01284e18b9d228c57caa56f13c7fe39"
 },
 "supabase/migrations/20260806180857_create_registered_customer_profile_provisioning.sql": {
  "sha256_lf": "0f41e88df1aba995deef1f006cad15bd48807ec4ca655d8b56d81007ec7da7c6",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "f01ad4a8d6ae2f12aea59b8d10fc70bb2e11424b9a109769a4fd56bbbafe87e9"
 },
 "supabase/migrations/20260807102530_lock_down_application_base_table_access.sql": {
  "sha256_lf": "2500751e7b4f069b02739300d4b498ae464f93ade2c832b21c85b968c7cfa38b",
  "creates": [],
  "roles": [
   "anon",
   "authenticated"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "cd7a168535ed95e61998cee2f809e64673a52b09e735dfc84cdbe0c11eaa3cd8"
 },
 "supabase/migrations/20260808074832_correct_authorization_helper_jwt_claims_context.sql": {
  "sha256_lf": "723aa72312862d608eeeb03f2615487ce2b6bccb8a1477cbaaa9e10c79d8aa95",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "e065d8558c2c4696f00c1ecd3288d210a57efe91dd1357ad65438ca73dfcdea0"
 },
 "supabase/migrations/20260808151202_create_public_active_branches_view.sql": {
  "sha256_lf": "2c0ed316b4e76bbce0a7949ab8ee050c3d5e64ed2a0d75a59b8db1ca1ee527be",
  "creates": [],
  "roles": [
   "anon",
   "authenticated"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "dbc97230165428e253880a5ceaca9803a448e7b0ddd410fd4c1bb7f1b47f3f8a"
 },
 "supabase/migrations/20260808202747_create_public_service_catalog_view.sql": {
  "sha256_lf": "8c25f1069d6cb6b55d7332530d53c6dc32a5bbbd65edabf30a7122bf72d09b4b",
  "creates": [],
  "roles": [
   "anon",
   "authenticated"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "f803d12433656dc404fb8ff0593dc7c6d456a20ce10ab5da6abc2f9c5e40015c"
 },
 "supabase/migrations/20260810120000_create_registered_customer_draft_submission_security.sql": {
  "sha256_lf": "ffccf287a93a5b266d0b53cc8b9339d6fa94c9bb35729c8c7152ea9347c65941",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "7615cf824e7bbe613253031e9a7b039e8bed37aa72409b89ef6afc55f176a98b"
 },
 "supabase/migrations/20260811120000_create_registered_customer_pre_upload_branch_reassignment.sql": {
  "sha256_lf": "e91a99a211b4706881f02f791112ea77f343bbd3f454711181cf2835d9c62d19",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "ffa6ad031b11dae338f18ce17eb5e8e8644ac57cc4777ebe7b4e2e54b66a454e"
 },
 "supabase/migrations/20260811130000_create_registered_customer_storage_staging_admission.sql": {
  "sha256_lf": "8b8699214a84be151ee832ea5e69adef6b2dc05f1818a4d08fa2e908765dc979",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "f0117a904fbdf53fb9ca724167544aac5d43cb0c24b1a6868c7c46f16286c90d"
 },
 "supabase/migrations/20260811140000_create_registered_customer_active_file_registration.sql": {
  "sha256_lf": "69e9cf5b97f24b017c05b0f2ecb8b7c6a72e090da80b588c6d60268a03813b51",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "ef8e92bcbbaacb040bdcf45fe0720f646bf5aed8c981f8e73f80450822fa2fea"
 },
 "supabase/migrations/20260811150000_create_registered_customer_upload_context_read.sql": {
  "sha256_lf": "e32e878cc9d80c1cf207510bee20d52fe361ed4b6ff2b2e569fdc42f58be4e14",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "51b68207bc7fb278da912444ce2aa3b56ac56b1cbccb39ace4219fbb22c0283d"
 },
 "supabase/migrations/20260812100000_create_registered_customer_staging_recovery_security.sql": {
  "sha256_lf": "926125213c294cf40c4584c625b50f1f3dfd0eeba5e35d1a0174170cf603d4a1",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "add28a2f7f9b6206238eaf59a4673da229361bc7071e513d93df525f1a39dd60"
 },
 "supabase/migrations/20260812100001_create_registered_customer_file_validation_boundary.sql": {
  "sha256_lf": "fb37d2c10cb2833a7eeb731bbc10ad60bc951dc8838c57aadea506a26b1fb33b",
  "creates": [
   {
    "role": "swiftpress_file_validation_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_file_validation_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "60d90a197e6b9488276d31fb05eb4eb74943e453fb75cea41964552005b4356a"
 },
 "supabase/migrations/20260814033000_create_registered_customer_file_analysis_boundary.sql": {
  "sha256_lf": "37637c049e3533ced01aed52cf8a6a8a433cbae2608f7fa0bec35e369091532b",
  "creates": [
   {
    "role": "swiftpress_file_analysis_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_file_analysis_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4c85289a9e510eb953b9de41bd8170c11cda9891bfc5debe96fa9e7a0388e4e2"
 },
 "supabase/migrations/20260814153000_seed_core_service_catalog.sql": {
  "sha256_lf": "2bbc298cd76a887e3c8a52cc5a46bbaf7b6821b847483b624057c4fd9c257327",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260814162000_create_registered_customer_file_analysis_state_read.sql": {
  "sha256_lf": "833ceccda9fae4fa0a66e91b9f51c39720db748a10393b0de6cf22fd72bf244a",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_file_analysis_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "6be195dbc2668eb43bb4beab5cca5cc4a0d4f93102b178f1925abf62890c29a3"
 },
 "supabase/migrations/20260814200000_create_registered_customer_file_analysis_result_read.sql": {
  "sha256_lf": "67e4305556207a6b762d95111104bbca281207e5005732a0aab016a65c2eaa81",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "f1399a6769cfed42bd825d2ef9a0b2befe7df5fdf8293d6c3aaa7d199574d99e"
 },
 "supabase/migrations/20260815120000_create_registered_customer_book_binding_configuration.sql": {
  "sha256_lf": "eb1d977f64c5af576488ba7455c9e3a7d1ccca37e536e0f7981ba59006f346a5",
  "creates": [
   {
    "role": "swiftpress_customer_configuration_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_customer_configuration_owner",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "78cf2d6b7377990109722fa50db811469c55c883dc98cd139c32dfbd56762c59"
 },
 "supabase/migrations/20260815194334_registered_customer_book_binding_vertical.sql": {
  "sha256_lf": "56b312eefca40e0d01f11653491c512a8ca6c31eb3059fdde98ab398d683ca8a",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "5453f3d3df435b3500e53ac5baa6b91ffb3bd6e02529cfbcb874da74727a16b9"
 },
 "supabase/migrations/20260815194729_registered_customer_paymongo_finalization.sql": {
  "sha256_lf": "8d5e2c3707bbf5da4a753f911eed0e49221ad87f6e34dbac32e3d09c4a4e3ec6",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "d335b81376e2a7d96da785e0410e84702dd7341a190f97869d176d22e1a1f990"
 },
 "supabase/migrations/20260815195505_book_binding_operations_claim_release_inventory.sql": {
  "sha256_lf": "c786147e9fbc246878d61a84ed4ae438bb76732fc972cdeae5ae4384fb2b7831",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "19e4199d12fa5e925001af8dc58aef447fa68f16314436c7803ccb308fa1fcf4"
 },
 "supabase/migrations/20260815201823_isolate_registered_order_function_owner.sql": {
  "sha256_lf": "31aec0edef6611a987428c6eec6beac147d413f7c4432717fcfc5286557cc757",
  "creates": [
   {
    "role": "swiftpress_registered_order_owner"
   }
  ],
  "roles": [
   "postgres",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "af29ac704b2e23857fde2594fe1771aac3c170856800419cd55e9f78903eda88"
 },
 "supabase/migrations/20260815202348_restore_legacy_owner_narrow_grants.sql": {
  "sha256_lf": "2cb7975cfa2a64f2868a73b57c3be841dd0cb8ba37a0c86a19dcc6154c8cb564",
  "creates": [],
  "roles": [
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "c5e986160688325bcd6655f611f957be7dc6fd49b29d6c3aa84326a0002598f0"
 },
 "supabase/migrations/20260815202510_grant_registered_order_owner_helper_execution.sql": {
  "sha256_lf": "f175b5a55df2b607d981028f0e30ea026a0f8122ad3ce8c0a137bf4645993a0b",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "a1fdfa7bae5099ba10822b768aadb80825935265d2958b258c462d07b073cd0a"
 },
 "supabase/migrations/20260815202623_registered_order_owner_customer_source_policies.sql": {
  "sha256_lf": "24cace775f7259fea4c45b3231b662cf0a9f60ac46987c9409f7c3a8bd9f7571",
  "creates": [],
  "roles": [
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "100bf901460b079e7fa50cceeb4747df8cc4ea6d4b0d634499bf8b3d6f8a6bc8"
 },
 "supabase/migrations/20260815203132_registered_order_owner_protected_helper_dependencies.sql": {
  "sha256_lf": "4ae7f0c6faa11c6374ca310026927afe8b32c1d83d1b8a6ebf2637ae3e68dd36",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "4e9fd2821559100302ddf2601aae7f5ff9c199f38f383e7d721f802565457587"
 },
 "supabase/migrations/20260815203408_order_files_operations_owner_select_policy.sql": {
  "sha256_lf": "e7c1b39b54846b1e2cb42de4f27be35b0121056c0e59789649987f5f13642dfd",
  "creates": [],
  "roles": [
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "8f57d45e40536ca4e72b6b245c693a55964a5714c1e0359fb3f3aefbe0d5443f"
 },
 "supabase/migrations/20260815203552_isolate_registered_order_policy_roles.sql": {
  "sha256_lf": "3d885f5dd24ea3460d04ff8e905f6b4adc928c2aa940206303c36b7cebf5e7b0",
  "creates": [],
  "roles": [
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "7288c93c73e681c599e2c5571994c9d2f628fad652d70dbceeab71b68104aac2"
 },
 "supabase/migrations/20260822120000_registered_customer_bw_print_vertical.sql": {
  "sha256_lf": "a2c9b49dfd8d71d1fbad054b76877264a64201d43735575cf1a7362816b57ad7",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_customer_configuration_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "7d33770e9929fb1ae80c407fd364273e348bc9a6f975298b864a7c70f3a8b1a0"
 },
 "supabase/migrations/20260824130000_add_blank_content_coverage_trigger.sql": {
  "sha256_lf": "8fad73444b6dbf78216cad670fee292e5afe526d70ac25ff774d2a4e253e0aa5",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260824130100_create_bw_blank_page_pricing.sql": {
  "sha256_lf": "d35c3101bc09cbba101e7d086bcebb26d97054917dd433d97aa4a5ba99dd2b93",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "caec79d744fed7f2d3a068cca3037f80fb61706137a9b60065a23a8a1f2ebe9e"
 },
 "supabase/migrations/20260825120000_add_customer_order_history_branch_visibility.sql": {
  "sha256_lf": "1d1e1351354cea09d533230ef8952ad073955382b674993c94faa265be9710b7",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "866fe4bc01574545e1679a50a149f43c304a345961688d2d147676df345347c1"
 },
 "supabase/migrations/20260825130000_correct_bw_blank_production_behavior.sql": {
  "sha256_lf": "d63047c5bf8b1164d4c0de6c28b03f8e7768ad5726a4ae7d11cbfe7892db6334",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "c80d642833b1eba4f2947d9d283484dddeea5ed44e2ba8186760b793a8337301"
 },
 "supabase/migrations/20260825140000_create_canonical_production_artifact_contract.sql": {
  "sha256_lf": "dec41db154e5aa9a194082b5d9834b78effcdcf1b657cc80d852ac1becc1e8f2",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_file_analysis_owner",
   "swiftpress_file_validation_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_file_analysis_owner",
   "swiftpress_file_validation_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "f21f22b2d39603a31889839b3b7cc481f55447b510cb69f6fbf4adb8ff8db62b"
 },
 "supabase/migrations/20260826090000_create_canonical_secure_viewer_resolver.sql": {
  "sha256_lf": "53750dbe4c6b9bd0911a0d3f2c5f30aec5c7f7d765e2dd9b9e3720415dba26cb",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "ea25e9512299ebfb6a7103901cdbbd1f1ed3f98b4c410f08211bef9af0ad98fb"
 },
 "supabase/migrations/20260826100000_allow_canonical_secure_viewer_owner_resolution.sql": {
  "sha256_lf": "ab06923c1d427394c1a4997dfc094b53ac6c32306842d8e59fc9d23fee0b0201",
  "creates": [],
  "roles": [
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "1269430a81e8fd930381d93335057865ac6724f7a1697b20af1a3926b54099eb"
 },
 "supabase/migrations/20260826110000_complete_canonical_analysis_owner_privileges.sql": {
  "sha256_lf": "d687f63a3d570f69e32b7a44bebe68339c2ecd05943a933be7dcf23526c1d8cf",
  "creates": [],
  "roles": [
   "swiftpress_file_analysis_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "0bfdb013136c950feeda069efb58570a4e96b55593d2b5ddff050a310917ec01"
 },
 "supabase/migrations/20260826140000_registered_customer_colored_print_vertical.sql": {
  "sha256_lf": "5228aad41fa8adf747a87a9e405fbf9d95036bbefb4e23e904045d69bfa97918",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_customer_configuration_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "95219cd72ea11c203a6dc2ab5654fbcbed6ffbb213b25e8d99b0c88b3da695ca"
 },
 "supabase/migrations/20260827120000_add_colored_a5_paper_size.sql": {
  "sha256_lf": "fd884958f18cdf844c95774a25e906ab895f5259f487d3ba370028ed8d0239fa",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20260827120100_correct_colored_coverage_and_paper_stocks.sql": {
  "sha256_lf": "e5d9fd05cadcb4ad3815e62deaa8e4ebfb8aedbf7cda466af27ce7f237b248b3",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_customer_configuration_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_customer_configuration_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "e134d38a3c6f00e6d05e1920f962c336d45e7d73daf3cffaf6304dfc6dcc3b6b"
 },
 "supabase/migrations/20260827120200_correct_colored_reanalysis_execute_acl.sql": {
  "sha256_lf": "20118a6abf740f203829fff771b858ab39db1a12092238601208a14fa51207a1",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_file_analysis_owner"
  ],
  "setRoles": [
   "swiftpress_file_analysis_owner"
  ],
  "borrowed": [],
  "audit_sha256": "61689f2a5a962850407473e06faf432068aa0e3e2bb0fd4334d4d94ad0b7fa7e"
 },
 "supabase/migrations/20260827120300_grant_colored_reanalysis_authorization_helpers.sql": {
  "sha256_lf": "3a8bc6c00b896bb23e93fd44c6742be85b60a558c2e85ae5396070ee144bd8f1",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_file_analysis_owner",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "5bf7f740333715808424370a3176ea4770c5dbe78dbba93270708af0fdbcf3d9"
 },
 "supabase/migrations/20260827120400_recalibrate_colored_print_tiers.sql": {
  "sha256_lf": "5ef600ecb3db5b79aa373142d7983995c3589c141d6dac9f89f108f4aa22f53c",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "0a2af9a89c0c72550ec3a3cadc93738e0178e7e0d4ae260b5fd9f383e5eb5b0e"
 },
 "supabase/migrations/20260827120500_correct_colored_medium_whole_boundary.sql": {
  "sha256_lf": "493c5ab9cf38a73ef7223d9071128826e82d849ffbbb0675b19b8e21f2ce26b8",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "e86640f84b7cd518892a34935858d15286229abe52fb4dbf882062c95ad985b7"
 },
 "supabase/migrations/20260827120600_grant_colored_stale_reanalysis_lock.sql": {
  "sha256_lf": "3514aee0fc691d51ba931d57a75d95c5a121a6c0262a5d291a9d3f49470d6c35",
  "creates": [],
  "roles": [
   "swiftpress_file_analysis_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "f8c961ccc6be7d06b403b454bdb5c1fb321240e26cdeae2334c60ff44ec0d9ac"
 },
 "supabase/migrations/20260827120700_separate_colored_v3_pricing_coverage.sql": {
  "sha256_lf": "d1fef83e593ced53d570ced296a828328d29241009c877bb00b294d981eda50c",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_file_analysis_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_file_analysis_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "d082ddfbc254ba2d10e8f2b1af5ac12153f9757fd68b62e6b9a072e1586bb4c2"
 },
 "supabase/migrations/20260827120800_recalibrate_colored_v3_pricing_tiers.sql": {
  "sha256_lf": "080eaab99a08260cf9c10df532c323da8dc3123cfec579acd8457a204d2c9a09",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "3d30722628cd28738cdb36f26170dd86d98ac6f42816d9262d24b6b92330909b"
 },
 "supabase/migrations/20260827120900_activate_colored_v4_scanned_pricing.sql": {
  "sha256_lf": "635f25e3e4aa2d65126860fcf7154e491ab41bb058a654f279a54825a5155351",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "b61fff1de1bca67c55290e324600c0368432442dbf332c7809d06b73c0e50ba8"
 },
 "supabase/migrations/20260829120000_activate_colored_v5_standard_pricing.sql": {
  "sha256_lf": "536b587db4ed02fccff2fe0bc59e1029492be022af8a8f9bf371923ba636947f",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "ca893a1477409379a55b7bdb58e65d2103e3b064d6f564d888018db30fc114a2"
 },
 "supabase/migrations/20260829130000_add_active_order_cancellation_lifecycle.sql": {
  "sha256_lf": "a94fbf30860ac130e7cb184acc4b888955a67c796b0c5cba5530b88fd76b3fe0",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "0950b29c76ffccf7fddf879c1b89edcdbfde6058f4cb5a1806cd734f1b395d5a"
 },
 "supabase/migrations/20260829130100_fix_active_order_cancellation_rpc_acl.sql": {
  "sha256_lf": "0916fc7c2919f3709ddfdb83017fcd0371616f864a0c222bee2b3b1629a00558",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "68b745df9c3e996dc65ca9898e69d2bd08277ec4ce94b7f0e8188f0bf703249f"
 },
 "supabase/migrations/20260829140000_create_durable_analyzer_worker_queue.sql": {
  "sha256_lf": "3b1df08f8dce1a17e1dca7f52504d93f3ed00e849dcbded1856fe45c6b3225f7",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_file_analysis_owner"
  ],
  "setRoles": [
   "swiftpress_file_analysis_owner"
  ],
  "borrowed": [],
  "audit_sha256": "cb57fb740880c3cbc5d08ca695189b9cabfe9d4c373c7871bc94fb5e50ab108e"
 },
 "supabase/migrations/20260829140100_fix_durable_analyzer_worker_queue_contract.sql": {
  "sha256_lf": "019ee4f9898175af1d0fb0a6296719ea75d0921c5f88f961ae239286e9dad470",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_file_analysis_owner"
  ],
  "setRoles": [
   "swiftpress_file_analysis_owner"
  ],
  "borrowed": [],
  "audit_sha256": "9f9cb924f6ee4a6bab2642bded74449315e23957234c1b680aa55a076c951d14"
 },
 "supabase/migrations/20260829140200_fix_durable_analyzer_max_attempt_recovery.sql": {
  "sha256_lf": "5703034a1b98079fde650fda71c630e0f805f93d5620bbd401a5c7fb8cdb5f97",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_file_analysis_owner"
  ],
  "setRoles": [
   "swiftpress_file_analysis_owner"
  ],
  "borrowed": [],
  "audit_sha256": "929aa8df36f69e79d21c262b87bed2640ccf232943806ffdc14250e257b2f156"
 },
 "supabase/migrations/20260830120000_fix_registered_customer_colored_result_read_owner.sql": {
  "sha256_lf": "b91d662c243f59d031c717e1a1f103140d3c5136c8b3d0f46bde9bdcfffc86ff",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "f3bbb45d8c38fd620ad4e35b0320fc722b62de72438a67f3a88ae85e028baaef"
 },
 "supabase/migrations/20260830130000_add_analyzer_workload_lanes.sql": {
  "sha256_lf": "43444f33dcb605ddba64f2055ea17123ed35eaf491fe0550336617ce3d723d6c",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_file_analysis_owner"
  ],
  "setRoles": [
   "swiftpress_file_analysis_owner"
  ],
  "borrowed": [],
  "audit_sha256": "4df368c319b1db316bd7db4bf2d2649ef7dd2468915267c827bfe864f9179acf"
 },
 "supabase/migrations/20260831100000_fix_colored_payment_printable_guard.sql": {
  "sha256_lf": "e5a86549f9f2ff43517ca75b117ffbc42fe3358d2d413431636f829efcf6820e",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "86cea9108161e432d40a957069044c095077f8508daa749404667fa5ba79307a"
 },
 "supabase/migrations/20260831120000_add_authorized_branch_inventory_restock.sql": {
  "sha256_lf": "26f344ecceb39571b57190fe5b759eec485c718a0562644c6b1efbd84dd62318",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "3b7e69c8999a48d1e5ea314ddd953cfb9265a6d6886e662149cac59a505de8e3"
 },
 "supabase/migrations/20260831130000_fix_staff_colored_queue_load_reliability.sql": {
  "sha256_lf": "6825dcd4655b7f04e2cb7fe8b807397856e16192c1e9d8ef41fc583606c45081",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "e769c196f8bd06117474909f8ad24598032b9aaead201b628e094a13c47da0ce"
 },
 "supabase/migrations/20260901120000_fix_colored_release_timeout.sql": {
  "sha256_lf": "395e8e7896a494c72382a25e7cf8fad32a06f550b7f15b5ede3fa98a06784113",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "e78ac3fc7dacf82ab8ed890ebe77fea47e635e2e6d7d7ffb4c27305f6a963e23"
 },
 "supabase/migrations/20260901130000_separate_bw_v8_base_visual_pricing.sql": {
  "sha256_lf": "018dc8701fd0894c4ce594702d0965025c7b180baffe34e1db4907a01f16ef16",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "5de7d115d7d2301068a67a83c869b09371416abf43c5826f4f1f32b409ffcfd6"
 },
 "supabase/migrations/20260902140000_bound_registered_print_rpc_statement_timeouts.sql": {
  "sha256_lf": "3f97eb17adc770580673992021752f0d518ced47dd285bd052fc03eae2ed80c2",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "60b87ce2b70d6d1c5e6d923104e2509bcca6fb15d98cfa7d5647609621269d45"
 },
 "supabase/migrations/20260903140000_fix_bw_paymongo_finalization_source_visibility.sql": {
  "sha256_lf": "166337126cd518dc7ced7c0c0d7018eac41d79d85ce3199c0d71890209552760",
  "creates": [],
  "roles": [
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "92ac267da3af6dc3ad829b85f210728e9c1e969df2039155f35a88bdc92833e7"
 },
 "supabase/migrations/20260903150000_optimize_colored_cost_rpc.sql": {
  "sha256_lf": "11ac406084e212c11dbb4ec9cc1b6784b9a02ca51cbc6505723e1fd9052ff059",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "de98543d02ada78227a66c9ff40ecca1229cf6bac8477736e04d808d8acb5b59"
 },
 "supabase/migrations/20260903160000_optimize_colored_proceed_rpc.sql": {
  "sha256_lf": "ac255e831455bcd96da7da397b2fa5452850536cf5ca2fdc901d9c0d5ba1f923",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "ba5dc1e0e2341660249009de617d54356449b3f31356429327b1d58b396c32c3"
 },
 "supabase/migrations/20260903170000_close_registered_print_hot_paths.sql": {
  "sha256_lf": "55bcd66037a8eeae0b76f32d78922e0fafe8e8fea2df6eedf39afd2c08a5b18f",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "4477bb59e77365e83f3be4d54cbbd0286a294d5b1f14f8343deadee01e058aa6"
 },
 "supabase/migrations/20260903180000_close_bw_post_cost_lifecycle.sql": {
  "sha256_lf": "392113fd334d7880d3fc893935aa843f84437b8ca4fd91a972b06429eb0c60bf",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "4aec628e87bc366f7661c0184b360b43000cd6f295f85641a2f6705dc5327280"
 },
 "supabase/migrations/20260903201251_complete_registered_customer_photo_print.sql": {
  "sha256_lf": "be228ebe5d6c58d349e1f05fc92c75a82f359cb835b42a64df3c92fe4d0b82c0",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_customer_configuration_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_customer_configuration_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "91aa11d25251ba2fd5f1affcdbe9d8f9c9fb0e1a271cc9e4ef9112d4d26846cb"
 },
 "supabase/migrations/20260906160442_complete_registered_customer_tarpaulin_print.sql": {
  "sha256_lf": "4b54d98c4a7a1170fcd98ca7850cb172f00ceca73a8969e9f9cd9371e386ce2e",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_file_validation_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_file_validation_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "0be56dcb5b127b739f6d026a556344e551ac8560785df302a34d5ad553110c57"
 },
 "supabase/migrations/20260915000000_branch_admin_workspace_reads.sql": {
  "sha256_lf": "90c98eb531f70be505deb5f364d7cc0580166490c7319ecf8245ad86ef96c3f5",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "1d9f2d9912fc29bc95af160d91ab4a0bcc1b4447a7aeb2eb16fb5c21613b6ae5"
 },
 "supabase/migrations/20260915001000_branch_admin_walkin_payment_confirmation.sql": {
  "sha256_lf": "275b84017b82ec5f773f0d91f477dc4931d22908aa0a2ef38f561ce03d7a4f3a",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "969d6d6172ed57ee98c8a353b747b596db58918a324aa5d25d32298c5b9d0057"
 },
 "supabase/migrations/20260915002000_branch_admin_walkin_payment_transition_integrity.sql": {
  "sha256_lf": "51333c0757a24947e333cf6423343b3495d7c9d967e59ff312ea640c86975b9a",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "service_role"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "50752f6bc8538c2e09d29f96cb3d1676f3c4cda1d481b90a2721c50bdcc60d98"
 },
 "supabase/migrations/20260915003000_branch_admin_standard_lane_fairness_integrity.sql": {
  "sha256_lf": "60b5f67fa33ef7f45887dbf81281dfc21ebdab99fa4000cfeecaa2b7a1d8962f",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "8306254023fb04c8cdfaa2cb0693536eaae8c3945c7ef0737b0ff8ef2e9f4120"
 },
 "supabase/migrations/20260915004000_branch_admin_standard_operations_walkin_ready_compatibility.sql": {
  "sha256_lf": "aa4eca0efb956be771c7b8e615bb2a5c479d3e5fc2f3743c6fcbdd22595a9196",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "service_role"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "21558e89d2d71417b6ee33b7b5017b8d4d46cc4d5260fe5a0d3d85622d345896"
 },
 "supabase/migrations/20260915005000_branch_admin_claim_release_records.sql": {
  "sha256_lf": "e572c8367b05d9fe283f3d31cba0a28574166d53b2f176c7784ef6d494ee0063",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "service_role"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "b255e52e3c916c6356beb448a50942f74c1d51732bc74c4da9bd2fcce6809d17"
 },
 "supabase/migrations/20260915006000_branch_admin_colored_walkin_release_visibility.sql": {
  "sha256_lf": "95ec004852183689a5616ccc0294209583713cf190d693a6df6b26f0b15ba1b1",
  "creates": [],
  "roles": [
   "swiftpress_file_analysis_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "ad4645fc0175422b5e5b72b3b662a80222af8d33b7ea265ba40b29748ed09993"
 },
 "supabase/migrations/20260915007000_branch_admin_afa_service_role_mutation_closure.sql": {
  "sha256_lf": "9747b11e72f8a9d9e5d5e9e677bd150a06f8e83f2feab2cf34961e1fb078095f",
  "creates": [],
  "roles": [
   "service_role"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "a02918d55173b82a76f56a2f609a8e9eb52f0e44f6b2c2f4ff081d613179dd1f"
 },
 "supabase/migrations/20260915008000_branch_admin_afa_service_role_table_acl_closure.sql": {
  "sha256_lf": "e6fc115aa65687dfa0a36380245e3f17149fb676372069ac335ab3dca870d0f5",
  "creates": [],
  "roles": [
   "service_role"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4b97d085a82eee4f04a1b0abaccc5465d6c5300dbcb4ca046dd55fd8099dbe42"
 },
 "supabase/migrations/20260915009000_branch_admin_inventory_transactions.sql": {
  "sha256_lf": "26d011f419951c29a80d0cc6bd07e8d3b8e81fbee937fea3a8f74a15e7a37c86",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "f80a9b1c1cd7e3d6fed0aacea720eb2e219a7ffcb3b3fdcbb600702a7ea7f944"
 },
 "supabase/migrations/20260915010000_branch_admin_reports.sql": {
  "sha256_lf": "bdf1f05d0a177017402bb841fd8301bad31b1d2444301344a35e767431ede72e",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "8ef2e6173826db2144ff08da05c535e54374d4b216f0dc075e8395254ba143d6"
 },
 "supabase/migrations/20260915010500_branch_admin_claim_throttle_replay_bridge.sql": {
  "sha256_lf": "ad5d6e3716413b5a4567f76bdda1470acddcf3a7b5bfb5ba3830ae6112142e4d",
  "creates": [],
  "roles": [
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "7fadac92f03a727456e9ba8362ecc5f23f1d78368751fd69ca6c734bbed0cb20"
 },
 "supabase/migrations/20260915011000_branch_admin_human_qa_remediation.sql": {
  "sha256_lf": "5aef5ab95d8a03ab9d144eeb7f6c3f27538b6d9cb30f1b5b6bf5ffce973dc085",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "298781419215198089dc35652a0aca7f847b28348d2eca3c30fd777086012fd0"
 },
 "supabase/migrations/20260915011500_branch_admin_claim_throttle_replay_cleanup.sql": {
  "sha256_lf": "418329be3a07e1040d1a6e8e1e24e4c0accb9c7a77d687c8026039c1064b2029",
  "creates": [],
  "roles": [
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "a7d5e6750b516c6b6381fb5460d7621beb9e5c9db9cf5adfd9e3c7f1e4bab9a4"
 },
 "supabase/migrations/20260915012000_branch_admin_capacity_report_followup.sql": {
  "sha256_lf": "a2f0712390e1d718c51a40875882beea678c9a0e61668095ecc126dba998704b",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "f67bb42ea93f592f3257d967769e511f5ba73887381544f3acb219c361f382e5"
 },
 "supabase/migrations/20260915013000_branch_admin_capacity_owner_fix.sql": {
  "sha256_lf": "88e7898e35153c3643f193393c4934baeec74523b235177b59f2b9308a5e04c1",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "00ce706bf97d6d4406ec5328eed26fe09614ac6a6fa5917353a8b34ba38d630b"
 },
 "supabase/migrations/20260915014000_branch_admin_capacity_greatest_fix.sql": {
  "sha256_lf": "1c610fd99c24836a47c6797e5b201c98976d810c0a0c8b22057574ee8b261b6b",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "cf6268d4e38ec946c7115a33537d0ba618fe4be3db5c0d8c8f8dd47140d934aa"
 },
 "supabase/migrations/20260915015000_branch_admin_capacity_branch_read_fix.sql": {
  "sha256_lf": "9e5559eb76bdb80cadb8c3ced8891c4d31162ec6704dab145fe77fb3a33f37b1",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "30402aff7b4a09453129e1e867202cb8e24fc718798b68ebeb57db5046bff871"
 },
 "supabase/migrations/20260915016000_branch_admin_capacity_estimate_status_fix.sql": {
  "sha256_lf": "3f12b448eabd4d192dae72d671e9631839b94bb66b041ceab8430b35f1ea48cf",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "6e94e51ce82a19709b81d42928862c534379130bd2e569a7538ae566822200f0"
 },
 "supabase/migrations/20260915017000_branch_admin_standard_pause_refresh.sql": {
  "sha256_lf": "1d28fbcd901509e595b8a83f8c5c741a416d1ec6186e9c741450d7d20a432b15",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "efb9420600c2a2c5b5212dd2564fcfbbaa930c92432a65f157fa645f21175b4d"
 },
 "supabase/migrations/20260915018000_branch_admin_standard_pause_acl_fix.sql": {
  "sha256_lf": "141c87fcdd9569e34fcede24cbaa11d06a319f4ba00d6521fee50ce473b3171c",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "2eae81de137bcfeeedfe4f892ed0857903d7cb8ee6ca4820ac3a42ffc562679f"
 },
 "supabase/migrations/20260915019000_branch_admin_order_lane_projection_fix.sql": {
  "sha256_lf": "e7ea9e6c297589482f0d52371f19d8f0b027e7f95d74026fbe6696f3d853a15b",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "77b95a43c99a4682f0d157617b98ec9680a04867a60e5e74de346cac1530c1c9"
 },
 "supabase/migrations/20260915020000_branch_admin_dashboard_lane_projection_fix.sql": {
  "sha256_lf": "b72b81dfd2bf9161f19a3515fa3e99171146a2c0b38b3145052ba7984d2f2f95",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "b87b7626adc4b2a6c6e73f606e12c5634b7cae19e8cdc97100aae29d53a0e180"
 },
 "supabase/migrations/20260915020500_bridge_guest_function_acl_replay.sql": {
  "sha256_lf": "414a4200bf9387ea0e8d96e7158ce0d9052b73a1a61ba8c09161c04691864c41",
  "creates": [
   {
    "role": "swiftpress_guest_function_acl_replay_bridge"
   }
  ],
  "roles": [
   "postgres",
   "swiftpress_guest_function_acl_replay_bridge"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "f00e2fa47c36f6ffb04e6ec50742bea05c5e7b8805d91f7ffe74a08e54010ebe",
  "add": [
   [
    "swiftpress_function_owner",
    "swiftpress_guest_function_acl_replay_bridge",
    true,
    false
   ],
   [
    "swiftpress_guest_function_acl_replay_bridge",
    "postgres",
    true,
    false
   ]
  ]
 },
 "supabase/migrations/20260916130000_integrate_guest_session_upload_validation.sql": {
  "sha256_lf": "681d4e6d5d9c3c9eb475388cf77d76e624c203a7b97ee6a613fda48e589b99db",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_file_validation_owner",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_file_validation_owner",
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "2fb131d074e2f31f36d31c97855340101abb22dc5ee3552d44e2616986d9cf63"
 },
 "supabase/migrations/20260916130500_rotate_guest_acl_replay_bridge.sql": {
  "sha256_lf": "497d9c0bbf1be91f39c432249a9764d9ba3af4cfa8bbee3aaec8649177a6e6be",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_guest_function_acl_replay_bridge"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "2833e59f4ee6a3128d7debf72e7fb7e0d1a0554f6e7b425338aff31e19d436d7",
  "add": [
   [
    "swiftpress_file_analysis_owner",
    "swiftpress_guest_function_acl_replay_bridge",
    true,
    false
   ]
  ],
  "remove": [
   [
    "swiftpress_function_owner",
    "swiftpress_guest_function_acl_replay_bridge"
   ]
  ]
 },
 "supabase/migrations/20260916131000_integrate_guest_analysis_configuration.sql": {
  "sha256_lf": "9d34b737020a40d3e13e269e397ad5b42dcba6aab07330bbd806ac000402a46f",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_customer_configuration_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_customer_configuration_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "36e60958c09c6fad2bb06c28e7400745b30a20fbbfe6c933ad889299bb76f592"
 },
 "supabase/migrations/20260916131500_cleanup_guest_acl_replay_bridge.sql": {
  "sha256_lf": "7c2822249780bf291eda25197442b6230192edbf0d001e9f4061cb10ea7f32c1",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_guest_function_acl_replay_bridge"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "aabd3f5ee67532b40ce1c2ae2961018ccad0cb7505757d60266ab73439b86031",
  "drop": [
   "swiftpress_guest_function_acl_replay_bridge"
  ]
 },
 "supabase/migrations/20260916132000_restore_registered_colored_v4_paymongo_compatibility.sql": {
  "sha256_lf": "b79124b98557359243e2d0029947abc6cf653d5e8684891141e2f2a3d6eb1dd2",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "e2090a3fdc930ebf00037d1399c1bcc405464ea37810ecd53670991dbcef5171"
 },
 "supabase/migrations/20260916133000_restore_colored_etc_snapshot_compatibility.sql": {
  "sha256_lf": "4c6d3b7e4875456cb50498bd79da9e9b7a9d6dccc66ceaec50b16dc49e156a22",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "badc8cce74b81406f4f2de2a0f6e0d3831f52a3ae2c316d83cb8be2a335f5dcd"
 },
 "supabase/migrations/20260919020000_integrate_guest_payment_order_handoff.sql": {
  "sha256_lf": "5e76dcd2306a632eb2083367578c2e09c196f0edc55d816cf08926e57ec19391",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "1b2e6f1094b5b3bcda8d363ef0bcbd70a8247189141433e4cfb06560d533a230"
 },
 "supabase/migrations/20260919021000_integrate_guest_order_tracking.sql": {
  "sha256_lf": "8abb1ee90e770cf2f2c0fe9f1c9e615a72b6fab808aa9cd23ff3a6e23a9784af",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "86238359c4f443736aca38c17a00f0b3318213f4e2fe625f45415d43c5d00d0d"
 },
 "supabase/migrations/20260919022000_integrate_guest_claim_release_completion.sql": {
  "sha256_lf": "14940e6bf168bec4efe3cac098eea5599b3d91c69c36db2e4734502dcd0455fe",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "5bbdd9bb1629f9cc9aa296bc01ac4d03fd3285d5d297afac0d54e151d4716b50"
 },
 "supabase/migrations/20260919023000_integrate_guest_abandoned_cleanup.sql": {
  "sha256_lf": "0555e81cb1a538f22c7f0d4bfbd9efbdf2f6bc77761b096cf4b03895afab2857",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "a123715263d894bf94cdb537af609cf318ad1ed7b1587945e0431571c92dd12c"
 },
 "supabase/migrations/20260920033000_isolate_bw_cost_engine_execution.sql": {
  "sha256_lf": "5ac6a3f556380b17ca407815962cb044df009c1f5da9c7440071b598cc0445ad",
  "creates": [
   {
    "role": "swiftpress_bw_cost_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_bw_cost_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_bw_cost_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "107b5c225f288e2c7be4c1b8724b82798af49d06aa77a12077894101994f1353"
 },
 "supabase/migrations/20260920210000_isolate_colored_cost_engine_execution.sql": {
  "sha256_lf": "92bcef9ae7ce9b670183f92d68245be9cefab38ca87e600c360446cd80dbc666",
  "creates": [
   {
    "role": "swiftpress_colored_cost_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_colored_cost_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_colored_cost_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "856d3176f44654dd3e890374b4373c6b6ac27d1888fc538ab47175812e480c81"
 },
 "supabase/migrations/20260921110000_bridge_production_file_acl_replay.sql": {
  "sha256_lf": "30804258f7040acd4296abe304ae1ec3bd2641d9713bcde1be898e7c05dcb7ce",
  "creates": [
   {
    "role": "swiftpress_production_file_acl_replay_bridge"
   },
   {
    "role": "swiftpress_secure_file_authorization_owner"
   }
  ],
  "roles": [
   "postgres",
   "swiftpress_production_file_acl_replay_bridge",
   "swiftpress_secure_file_authorization_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "f4b6e6a741eba371605dfcc9dc2c8d2ac9265e092f90501ad3d00ab18a0d4dcf",
  "add": [
   [
    "swiftpress_secure_file_authorization_owner",
    "swiftpress_production_file_acl_replay_bridge",
    true,
    false
   ],
   [
    "swiftpress_production_file_acl_replay_bridge",
    "postgres",
    true,
    false
   ]
  ]
 },
 "supabase/migrations/20260921120000_guest_branch_admin_production_file_access.sql": {
  "sha256_lf": "2b2f90287ac1537cf555588cb7781d0d12cb95cc880c479520f4f159a7346fde",
  "creates": [
   {
    "role": "swiftpress_secure_file_authorization_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_secure_file_authorization_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "6a0185fae02c74620514e2fac20d7055f15cc6069a3c9a5beec1b50f41d21a10"
 },
 "supabase/migrations/20260921120500_cleanup_production_file_acl_replay.sql": {
  "sha256_lf": "00af1ac66ff77b3cefb0a63f3935ad21ef5680d0db03b1aa3f76ea2d1308a7ce",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_production_file_acl_replay_bridge"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "fa336d368808269e2d647e57d77eb6e92aabebf8eae0bae2959191d2589528c8",
  "drop": [
   "swiftpress_production_file_acl_replay_bridge"
  ]
 },
 "supabase/migrations/20260924120000_optimize_guest_colored_analysis_result_read.sql": {
  "sha256_lf": "a336b1733b983dbbb360a76a5255d5a979107ece09c76f375532c3fb5f4c398b",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_file_analysis_owner"
  ],
  "setRoles": [
   "swiftpress_file_analysis_owner"
  ],
  "borrowed": [],
  "audit_sha256": "baad886facddfb445b98f478fe275a5cc979dcf960bb836a58bf8abf1734acca"
 },
 "supabase/migrations/20260924130000_isolate_registered_colored_cost_execution.sql": {
  "sha256_lf": "1a7f88c18ac3806e7c204c8b2bf317ef11dcb254761c9270cef7d1795d407f4c",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_colored_cost_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "postgres",
   "swiftpress_colored_cost_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "d325a4fcc010a4f1e24cdcc8e30974257a5db3c6f2c142ab61f169e7ae700fc4"
 },
 "supabase/migrations/20260924140000_isolate_guest_book_binding_configuration_execution.sql": {
  "sha256_lf": "4d2c73d777c51743fccd6fda1866a529f7b76887e09c32330c6ba8b1bc40eb6a",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_customer_configuration_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "postgres",
   "swiftpress_customer_configuration_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "2d329ebe0943868f5c3d8a921cfb9297a8c49e714fc26923571b31a28e54e07a"
 },
 "supabase/migrations/20260925010000_isolate_book_binding_commercial_execution.sql": {
  "sha256_lf": "a3d9c97a3cc9bc94658fdb579dacb7f0a80a4ccc644bc2b40020df32c2cd7ac2",
  "creates": [
   {
    "role": "swiftpress_book_binding_cost_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_book_binding_cost_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_book_binding_cost_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "887b1b43ae213a45a36d80bea6c752bc85cff83aea51613442a51033cec294a2"
 },
 "supabase/migrations/20260925020000_isolate_registered_bw_commercial_execution.sql": {
  "sha256_lf": "cdba078522e177452bf4ebfd77f9173fcaf9f97dde50550e6f5d59d7b18c8893",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_bw_cost_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_bw_cost_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "0565c662e5666fef560ad6063f33cb93327a0920c08d3e267bc84e3e63294edf"
 },
 "supabase/migrations/20260925030000_isolate_photo_commercial_execution.sql": {
  "sha256_lf": "ece1ca69ecfaf8fa4407220998386f08ebc670e94adfe281065d61ce6cab3f54",
  "creates": [
   {
    "role": "swiftpress_photo_cost_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_photo_cost_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_photo_cost_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "48a3ff41e6d17bc8be422b8b0c45e3a5768c00ebed29709fee6cb232d18e8028"
 },
 "supabase/migrations/20260925040000_restore_claim_token_encryption_compatibility.sql": {
  "sha256_lf": "b6016bb45ca38c6a9281bc42d3e4f7d3f1a5aa5591fe13f83dbd55b47900f317",
  "creates": [
   {
    "role": "swiftpress_claim_secret_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_claim_secret_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_claim_secret_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "07890484410f8d4ff38d9d612634967971783da420d6e2d3dd92ad42631cccb4"
 },
 "supabase/migrations/20260926010000_extend_registered_non_afa_active_order_cancellation.sql": {
  "sha256_lf": "571d11f607e7590681eadeedb06bd0f14166d0ba6fb3fc32d0e8063aa449b0e1",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "2617b13b122bbd44b9f735547e9805920a7f47d423dee4533ca98b8d200aaad1"
 },
 "supabase/migrations/20260928064538_super_admin_branch_management.sql": {
  "sha256_lf": "bf7cbbb4132d54e4f72ffbbdc31f5445d54cb4b1bbf5036c2c8cf19eb96ef452",
  "creates": [
   {
    "role": "swiftpress_super_admin_branch_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_super_admin_branch_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "fb66325be6f96013d6fa914f65feb394f8bd1e5bdbd6f37063c60bd211af1d70"
 },
 "supabase/migrations/20260928112459_super_admin_staff_management.sql": {
  "sha256_lf": "6c189b38b5587f4c719b7cecbc359463bc3bcd9cc6332380bed2cfd6c7245c70",
  "creates": [
   {
    "role": "swiftpress_super_admin_staff_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_super_admin_staff_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "6637945dd5f28d1e981c67c8251c1d38d3d29895efec5404d0ec1c5a0d6826be"
 },
 "supabase/migrations/20260928130000_super_admin_global_configuration_management.sql": {
  "sha256_lf": "8e1fa12b255d857c98eee47019cbdf37fa6644f09ebd3dc2955fa08d0ab7b2b8",
  "creates": [
   {
    "role": "swiftpress_super_admin_configuration_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_book_binding_cost_owner",
   "swiftpress_bw_cost_owner",
   "swiftpress_colored_cost_owner",
   "swiftpress_function_owner",
   "swiftpress_photo_cost_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_configuration_owner"
  ],
  "setRoles": [
   "swiftpress_book_binding_cost_owner",
   "swiftpress_bw_cost_owner",
   "swiftpress_colored_cost_owner",
   "swiftpress_function_owner",
   "swiftpress_photo_cost_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_configuration_owner"
  ],
  "borrowed": [],
  "audit_sha256": "29d26580ee981b83109b13dd76c5214d05b9389b3c9baa3afc91b94f9ba9ab34"
 },
 "supabase/migrations/20260929010000_super_admin_inventory_administration.sql": {
  "sha256_lf": "8da0e264e51b2b9bb10fde576e2766a507abcd0d13a5a4614211d5f387e1b8fb",
  "creates": [
   {
    "role": "swiftpress_super_admin_inventory_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_super_admin_inventory_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "5569a0da49cb9a8d2c2cbf4f271900c987de913ba8dfe9d0f1f6f1d989ae77d9"
 },
 "supabase/migrations/20260929020000_super_admin_reporting_and_export.sql": {
  "sha256_lf": "ab26b39681107246b4fe602275990bf3a45b1c2c4b61ba80820a52845135fb22",
  "creates": [
   {
    "role": "swiftpress_super_admin_reporting_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_reporting_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_reporting_owner"
  ],
  "borrowed": [],
  "audit_sha256": "b638a3e95e0e438cc3d1b7b871ae70148f552c81c34b8acf363ff39f7ddf8b27"
 },
 "supabase/migrations/20260929021000_super_admin_reporting_acl_correction.sql": {
  "sha256_lf": "ff31e7b4f5fba96dba97bbe73d375aad0bbbddfba9fab54eb99f0bc2b9efa1e8",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_super_admin_reporting_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_super_admin_reporting_owner"
  ],
  "borrowed": [],
  "audit_sha256": "efeff20f519408eecccf1e46400920d8c3ffc8558dd00695cd5cf41ce3e35bc8"
 },
 "supabase/migrations/20260929022000_super_admin_reporting_view_access_correction.sql": {
  "sha256_lf": "9ef398d1eb190c985dbaedd7dbb47e83f13740b9e54673689efc513fec54b5b6",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_reporting_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "e935774e6787e9d5521bcad4d46abf55edb6c271fe1ff3126df6e544ea5bf6bd"
 },
 "supabase/migrations/20260929023000_super_admin_reporting_rls_dependency_correction.sql": {
  "sha256_lf": "0e1953f343b843b53214bcf757eb4a578f7a816e8b77609c0e83b614367bf7d1",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_reporting_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "92d6e7b2bbf76ac3383e3665b85486432345e3a84a9df93039fcf89f13890b61"
 },
 "supabase/migrations/20260929230000_branch_admin_effective_standard_queue_projection.sql": {
  "sha256_lf": "09baf5c9530a352c7ea941fb6aa4c47ce5fd361f8e265351da0e1fd9df50736a",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "a55259898a8821095c80cba6f7099524a7b782153033f7b5c31979cc10a8d098"
 },
 "supabase/migrations/20260930073000_branch_admin_standard_queue_production_qa_correction.sql": {
  "sha256_lf": "d3fe7ccb44dad8186d4f1dd910155e50d281b1943a0a4d64df89833061703ccb",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "c07b71274b3c78a8590a05433263ee5c8dec6aa7f5fae8b3ef75b814bc86d7bf"
 },
 "supabase/migrations/20260930080000_branch_admin_order_detail_queue_projection_correction.sql": {
  "sha256_lf": "badc8dfd84c2addf938c59361783cc6e8139c4e5c2baba2c3faf0f06a1c52fa2",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "f2fa626bdf438e25e989455ab601549481ecb8d95c60ab8d99939ae102b32ebe"
 },
 "supabase/migrations/20260930090000_branch_admin_standard_start_rls_visibility_correction.sql": {
  "sha256_lf": "81714d2608cd237aa95fd9a5365fb0efb0bd2a412e2c99085fff64ebfa64a6e3",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "5bf6ec2c62969a97e608de7f1cc8c4595320d592033deabc4cb38839a1c7561b"
 },
 "supabase/migrations/20260930100000_guest_canonical_order_recovery.sql": {
  "sha256_lf": "9b48c4b8f6cc4841412305a01a505868b095fa18fde7e685e48b665930a9d227",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "04323ca1809d392c5db953aa74a84745c0a08cbf9ad4515cfabd414313eb619f"
 },
 "supabase/migrations/20260930152333_customer_draft_file_removal.sql": {
  "sha256_lf": "8208c694b2c1c9fad9f240f205e66213caaebb9c8dbd30c7bb944f0d1cac9154",
  "creates": [
   {
    "role": "swiftpress_file_removal_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_file_removal_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_file_removal_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "7cb241d9945cd8f14976f5c58299cac99ed208d770412ab4512410b33333ba28"
 },
 "supabase/migrations/20261001120000_normalize_services_service_role_acl.sql": {
  "sha256_lf": "edd6c6c1fe71f96631812bc11eca90b4149c2f81d7fdede2d7837ba04314a636",
  "creates": [],
  "roles": [
   "service_role"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "69fab2be6ab2b1329756f80c72c31d4575deb4a6da461cbc07d4348549e8e2e5"
 },
 "supabase/migrations/20261001121000_correct_lamination_integration.sql": {
  "sha256_lf": "e9275c94c02fd6dec40761eb15b31e959832bd23b4cda9e746edd3536c511d48",
  "creates": [
   {
    "role": "swiftpress_lamination_validation_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_customer_configuration_owner",
   "swiftpress_lamination_validation_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_customer_configuration_owner",
   "swiftpress_lamination_validation_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "c0316b8d4a28d159e932a18f80defa6d9ba6f8431c8992866c6611ade58457e0"
 },
 "supabase/migrations/20261001122000_correct_tarpaulin_integration.sql": {
  "sha256_lf": "54f5cc0d2ecd6a35a0da4b11e1a1a5db3ed346d97a6cbc3b8d2c21c8dc53dae4",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "4c3d046193d965602fed7ac509b7c4fa878d7fdc77804102164188b1a022f4eb"
 },
 "supabase/migrations/20261002120000_extend_inventory_finishing_enum_contract.sql": {
  "sha256_lf": "4115749f5a701b202c06ffa6568c94b18ae5f9b9a828fc23822fdf61f2cb2a1d",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20261002121000_correct_inventory_finishing_semantics.sql": {
  "sha256_lf": "49ce8a16783dfb930eefcd61d5c7ca2ce487a07a16b3adcaad3afee7e43b6f4f",
  "creates": [
   {
    "role": "swiftpress_inventory_finishing_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_bw_cost_owner",
   "swiftpress_colored_cost_owner",
   "swiftpress_customer_configuration_owner",
   "swiftpress_function_owner",
   "swiftpress_inventory_finishing_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_configuration_owner",
   "swiftpress_super_admin_inventory_owner",
   "swiftpress_super_admin_reporting_owner"
  ],
  "setRoles": [
   "swiftpress_bw_cost_owner",
   "swiftpress_colored_cost_owner",
   "swiftpress_customer_configuration_owner",
   "swiftpress_function_owner",
   "swiftpress_inventory_finishing_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_configuration_owner",
   "swiftpress_super_admin_inventory_owner",
   "swiftpress_super_admin_reporting_owner"
  ],
  "borrowed": [],
  "audit_sha256": "49b9bc231ceb85b481e99934229fe621122ba5dc0f9933ef7f80381cff3408bf"
 },
 "supabase/migrations/20261003120000_extend_inventory_meter_unit.sql": {
  "sha256_lf": "bbeb5b4e600739dc573300236e80ee8d5cbc58c3f8ec43d1575cdc9d2139c487",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20261003121000_correct_physical_inventory_units.sql": {
  "sha256_lf": "4f5890d5919269a21acbab47fc73671efeeca57d944f6497fb414bdd3ac789c3",
  "creates": [
   {
    "role": "swiftpress_physical_stock_correction_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_inventory_finishing_owner",
   "swiftpress_physical_stock_correction_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_inventory_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_inventory_finishing_owner",
   "swiftpress_physical_stock_correction_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_inventory_owner"
  ],
  "borrowed": [],
  "audit_sha256": "a81d9d25f1d496a307fc3625411be38e28355dd7f553927f262e252ab1ad56af"
 },
 "supabase/migrations/20261004120000_v5_physical_ink_etc_defaults_correction.sql": {
  "sha256_lf": "f5817990808525a98e948d8262b5e13b9f8a383c5c4df0630cec3f3245d2094f",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_inventory_finishing_owner",
   "swiftpress_photo_cost_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_configuration_owner"
  ],
  "setRoles": [
   "swiftpress_inventory_finishing_owner",
   "swiftpress_photo_cost_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_configuration_owner"
  ],
  "borrowed": [],
  "audit_sha256": "2d9edeaf30b288b9bd006c2ceffe36a0251754750f14835f663370d0a1f3f546"
 },
 "supabase/migrations/20261005120000_create_public_shop_branding_view.sql": {
  "sha256_lf": "6692acee063afe160e25590d55124666f469267007b7d08fde50e2574c84e209",
  "creates": [],
  "roles": [
   "anon",
   "authenticated"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "e3856c1380036f10f790947969dee06b3b061a496bf0828c1deb214925818bfc"
 },
 "supabase/migrations/20261005180000_tarpaulin_layout_design_instructions.sql": {
  "sha256_lf": "412c623937cdf723548ff03c48b8a23c6249280d5f49027e6a5201a6418ff12c",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "6f04b6ce9d5e2af71243f3207481487e51420102ffaaf15af84b9fdc28d9780e"
 },
 "supabase/migrations/20261005181000_correct_tarpaulin_instruction_rpc_name.sql": {
  "sha256_lf": "218f8d531b3437d95fa0c2809ebd2ea275b6b4b6846ca87610fab7c5d38b4aee",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "0c762770e0aee1a8db6ffe15d0242d1f263b2a2417adbf25f4915eb68b9038b8"
 },
 "supabase/migrations/20261005190000_eliminate_application_40001_retry_hazards.sql": {
  "sha256_lf": "5f0d253d1e9971de29bad023b459add1148120dc600078941e308c106c53fc70",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_book_binding_cost_owner",
   "swiftpress_bw_cost_owner",
   "swiftpress_colored_cost_owner",
   "swiftpress_customer_configuration_owner",
   "swiftpress_file_validation_owner",
   "swiftpress_inventory_finishing_owner",
   "swiftpress_photo_cost_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_configuration_owner",
   "swiftpress_super_admin_inventory_owner",
   "swiftpress_super_admin_staff_owner"
  ],
  "setRoles": [
   "swiftpress_book_binding_cost_owner",
   "swiftpress_bw_cost_owner",
   "swiftpress_colored_cost_owner",
   "swiftpress_customer_configuration_owner",
   "swiftpress_file_validation_owner",
   "swiftpress_inventory_finishing_owner",
   "swiftpress_photo_cost_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_configuration_owner",
   "swiftpress_super_admin_inventory_owner",
   "swiftpress_super_admin_staff_owner"
  ],
  "borrowed": [],
  "audit_sha256": "5d9a9563a520dbc19f4be3c95c73a3728606baa346a96121e55bf253e1cadb6f"
 },
 "supabase/migrations/20261005200000_notification_read_contracts_and_staff_notifications.sql": {
  "sha256_lf": "721d40ad5617fbd9199d49ecc580c5816ae93edb9554af720cc59b934aa0186a",
  "creates": [
   {
    "role": "swiftpress_notification_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_notification_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_notification_owner"
  ],
  "borrowed": [],
  "audit_sha256": "970a1938bf0eaa57cef90bddede97a154bead6d59bba41e3f4f4a9d5bf9a8da5"
 },
 "supabase/migrations/20261005201000_notification_event_generation.sql": {
  "sha256_lf": "07890fbf6d0d431fdf11abd57453b8885598ec46e251a235d51921d01894aff3",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_notification_owner",
   "swiftpress_super_admin_configuration_owner"
  ],
  "setRoles": [
   "swiftpress_notification_owner",
   "swiftpress_super_admin_configuration_owner"
  ],
  "borrowed": [],
  "audit_sha256": "fc58cf8be1f05a9c11633068888405f4aeb448bfc522628667f3d1952b20e4c9"
 },
 "supabase/migrations/20261006190000_defense_guest_print_read_reliability.sql": {
  "sha256_lf": "81ebcc73d5356b6292fd7a229ee3ff982071ac0fc022a04e8191c9f9170fad7f",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_customer_configuration_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_customer_configuration_owner",
   "swiftpress_file_analysis_owner"
  ],
  "borrowed": [],
  "audit_sha256": "b2723bbb36769b7df59b1583154e3d40740d0bc6854e5c1cfb61fec18b658b05"
 },
 "supabase/migrations/20261006191000_defense_standard_workspace_read_reliability.sql": {
  "sha256_lf": "b936f06735237d19e0d8e4ba934e9f181efe2e9b3f792418ffc5307187ff882d",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "47cfb1dacba9591e19fd78113e27b2d2fbfc9e3d872bee553206b87c4aef7930"
 },
 "supabase/migrations/20261007060000_defense_guest_analysis_observation_reliability.sql": {
  "sha256_lf": "a1f085ae4aa6ac1f2eeff96ed37b11b392329aa10a8219a2a5b7c17cadb9a796",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_file_analysis_owner"
  ],
  "setRoles": [
   "swiftpress_file_analysis_owner"
  ],
  "borrowed": [],
  "audit_sha256": "b9379db44ff6bd5eaa49ddbf69dddf349b19b98f0a048881c3d5c0b57e92644c"
 },
 "supabase/migrations/20261007080000_integrate_branch_operating_hours_standard_etc.sql": {
  "sha256_lf": "e133ad8c9e8c9f0148dd392e1bf10a0af690ed30324235ace38350c309bf3998",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_branch_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "f80aef4dbe6a703d2df6d0f033dddd8722e3717c5bda1bc0d93cc920b238f6c3"
 },
 "supabase/migrations/20261008205709_mr01_bw_v9_coverage_contract.sql": {
  "sha256_lf": "c412c6a936f7a9a68aaecad5bc0f1595ec12b3347c1ce7553073fc1ec10a038e",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_bw_cost_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_bw_cost_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "31e56cb8abc26a8aa75b54624f59ff581e87cd11e97c332031ce3ca66cf80cf3"
 },
 "supabase/migrations/20261009082657_mr01_commercial_policy_and_page_cost_identity.sql": {
  "sha256_lf": "95c3cbedad1c2180034db3e440a903eb642f291bc315734647ee2e51882fc780",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_bw_cost_owner",
   "swiftpress_colored_cost_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_bw_cost_owner",
   "swiftpress_colored_cost_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "ecfec91ecd0bfac9e79001085a5b73f1985eaf33740cd97d757b372ce97abc33"
 },
 "supabase/migrations/20261009120000_colored_v6_printed_pixel_coverage.sql": {
  "sha256_lf": "12c6bd422e163f1003c374b5598f7c486f0ec492a6e661c24cbfb4607fd35abb",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_colored_cost_owner",
   "swiftpress_customer_configuration_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_colored_cost_owner",
   "swiftpress_customer_configuration_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "47830b7ad9b8240c647475ca0b3555c63f5bba5e782a175b261a4ee77840b7ea"
 },
 "supabase/migrations/20261010120000_mr02_standardized_pricing_groups.sql": {
  "sha256_lf": "de3ef477c546237018604cae51cadd1464b661eeefa552a143d868ce487d9b1b",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_super_admin_configuration_owner"
  ],
  "setRoles": [
   "swiftpress_super_admin_configuration_owner"
  ],
  "borrowed": [],
  "audit_sha256": "d4e45ffc9e8821b9f342b907fa3ebe4456602dd303b7691796d4f225cd35b473"
 },
 "supabase/migrations/20261010121000_mr02_colored_v7_commercial_policy.sql": {
  "sha256_lf": "20321a000edffd2a584c699bba897fb5f2b7fcf8edd8bbfbdc7440e46632dbc5",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_colored_cost_owner",
   "swiftpress_customer_configuration_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_colored_cost_owner",
   "swiftpress_customer_configuration_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "a3460a9d1431b9b61c2821f64b9eff8c672b5640ec5e271cd4d45b2e15fcb99f"
 },
 "supabase/migrations/20261010122000_mr02_consistent_document_pricing_reads.sql": {
  "sha256_lf": "2a8e7172a04e515c5e4a65b3887bbcef5aa18a2e13f0231ec6af8e3e12bdcc19",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_bw_cost_owner"
  ],
  "setRoles": [
   "swiftpress_bw_cost_owner"
  ],
  "borrowed": [],
  "audit_sha256": "778364b6d46c59ed432cb974771bd3cef9746d1e0a902bfebcf6c41b6aa17ed5"
 },
 "supabase/migrations/20261010123000_mr02_correct_registered_analysis_release.sql": {
  "sha256_lf": "e25d8a6ed82ff60818aaa2f776e34f792c8acc00ab3ac53e53cb20e7312db5fb",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_file_analysis_owner"
  ],
  "setRoles": [
   "swiftpress_file_analysis_owner"
  ],
  "borrowed": [],
  "audit_sha256": "d3de509dcf698dbef283e93c58cc6216e0fac1f764b7dca0e65cd022620788b5"
 },
 "supabase/migrations/20261010124000_mr02_reject_null_paymongo_required_inputs.sql": {
  "sha256_lf": "5309a46691ab2194e092aa2b84ceac3eb521e2ffdfb56ccf80b797aea586a0d1",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "940d581e44cf56f53c4f32ff5915442999f888f4a85971c15cac5a1288d9b36b"
 },
 "supabase/migrations/20261012115000_mr08_preserve_mr02_protected_execution.sql": {
  "sha256_lf": "584e630a43a4f825e1afd24f1302644bf22a89a72fac4553ecc1483f9360c6d6",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_colored_cost_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_colored_cost_owner",
   "swiftpress_file_analysis_owner"
  ],
  "borrowed": [],
  "audit_sha256": "073a978073fce7113e73e1a80501ce37330b616091b0ca440183c2cf9699df14"
 },
 "supabase/migrations/20261012120000_mr08_fixed_standard_capacity.sql": {
  "sha256_lf": "ba6e2f9e918d1aa737ecd2c3229fbfe7d2ee3803c7c8a55be1bf8fcea89956ae",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20261012121000_mr08_installment_authority.sql": {
  "sha256_lf": "1de86baa0a77855073fbc7db4d26d2b52e763b44e45c3e19a2c92b1be686d64e",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "6e18073f43b19115ed5d290e77d502597d8b1f43fef79ed2cd3cb2c643dcd49c"
 },
 "supabase/migrations/20261012122000_mr08_payment_and_claim_contracts.sql": {
  "sha256_lf": "3cebb6f3fde15cbe62a62c2a5e1b5be7c0a10a125f515d51d1e1149625a8172f",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "61fb671a868889baba273f59593f79eb21655d55bde6e13ebdc07f1d5d617c2c"
 },
 "supabase/migrations/20261012122500_mr08_claim_closure_reason.sql": {
  "sha256_lf": "5b648e1f5a723baf87003ba47e3c855a19281c3141673b250dc4c901cc99382f",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20261012123000_mr08_permanent_order_closure.sql": {
  "sha256_lf": "d2ff7d09af08de187571020c154d4d9c1c700a07bd60a2fe73dbed459c0d3edc",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "2c6d522dcad3ba322898b2d96a10f506d26f19838b43e4763cfd965561d1e49e"
 },
 "supabase/migrations/20261012124000_mr08_tarpaulin_closure_and_receipt_routing.sql": {
  "sha256_lf": "bfbcc33bc365cf24ed96fefc0f64da438d3c16dc5a9b6f5800398a31a493e0c7",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "70668992017dcd753c0ff5afe8bb760afebd0e6e927cf313debb3656ea611de7"
 },
 "supabase/migrations/20261012125000_mr08_gross_receipt_report_semantics.sql": {
  "sha256_lf": "4c2caa2819728fe70eba076aefb02bf851ede1cf89edd08732108d8ba909046b",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_reporting_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_reporting_owner"
  ],
  "borrowed": [],
  "audit_sha256": "0b499a2b4771372862a72a12a980b8865a8cf07c7c937778f0944e158a17a934"
 },
 "supabase/migrations/20261012125100_mr08_bulk_and_closed_order_projections.sql": {
  "sha256_lf": "1e0f6bdb3166d78903fdbff18662135adbc9b123a95399f95712b3ce4d2a0630",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "b21b5a1d01fdce7c7d6425e9f8ed18a06bd98b6b9a2ef414bd1c593edf168bf3"
 },
 "supabase/migrations/20261012125200_mr08_committed_arrangement_compatibility.sql": {
  "sha256_lf": "82ad6d310f686757ecffe483faa7e828765499b24e62395f542f8647b314c1cb",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "a6ac412fa9459ca7868ef0fb716740bf361a06f751f99b2634dbc71a132b7304"
 },
 "supabase/migrations/20261012125300_mr08_activate_complete_financial_contract.sql": {
  "sha256_lf": "df814937f8f28f2d869dfc4d8dc0599017154129ca1ffbc93de6c676a52fb86c",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "f8dc84c79d6dd6575086debe3ac1bf7c7dc87472d46cc2934baf01e2805a5912"
 },
 "supabase/migrations/20261012130000_mr08_super_admin_reporting_closed_at_privilege.sql": {
  "sha256_lf": "db3c66bd8f93adaaee9cea152e5797306bfdf5ab89f3e0db333f7adf758d568e",
  "creates": [],
  "roles": [
   "swiftpress_super_admin_reporting_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "94fd76dd961b253ccb3d23e46b81a923dbed56db67e2a2ba966c4c81c4582507"
 },
 "supabase/migrations/20261012131000_mr08_super_admin_reporting_total_amount_privilege.sql": {
  "sha256_lf": "760ae06ee07aed15b7145b17706fde655fdf323d39595d661933bc5d46e14672",
  "creates": [],
  "roles": [
   "swiftpress_super_admin_reporting_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "9c0f024432998de51ddea9a4257c2dda456a6a8734e02c76e8dff79494e2aefa"
 },
 "supabase/migrations/20261012140000_bound_protected_file_select_planning.sql": {
  "sha256_lf": "58741e22d852077f70b2187ffb0b6f2a6f5e5741fb4a1728ee510c6184c0ab60",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "c82f6b5d1c3ed185321f041875bf837f10c4a042e2c8f91986ff7970f7e3a0c6"
 },
 "supabase/migrations/20261012141000_preserve_protected_select_statement_snapshots.sql": {
  "sha256_lf": "6baa8998fb420b8a490ef06dd412019096e1eada56615257f57359225b4bec24",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "177e4afb4f7da1e3101ab0b49a1610d669610ad579e935ab1cd16d3b752efada"
 },
 "supabase/migrations/20261013120000_mr08_independent_closure_reason.sql": {
  "sha256_lf": "6279fb2ad0c4810a8547b435ac4b6299dccbae73ea02e1c768cec1b682f17fad",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "5f695f9bfe340fbb3ee6d1413963129448b8c6e37f15bc2754644aeb4507cb29"
 },
 "supabase/migrations/20261013121000_mr08_ready_only_balance_authority.sql": {
  "sha256_lf": "6874a8e6bd2f7eaaa736cacad70d1859542586e0d05e9b61368a69def83fc66b",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "a9cc8306771d394e19f9408fa52c4c3337cf20f4d4717431de7f408c9b5458c3"
 },
 "supabase/migrations/20261013122000_mr08_retire_legacy_closure_admission.sql": {
  "sha256_lf": "8f4df723bf9c7ab53b62a9fe622772d5a7ae4d95078146f417b7715e9449fc16",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "b74da9424a8f302973211d9efaaf24cdd2b39acf79f1e4b871470e2bbf023714"
 },
 "supabase/migrations/20261013123000_mr02_colored_v8_accepting_contract.sql": {
  "sha256_lf": "8440d5c95d121f85b33f7b0d6f4782112fb41ca1f23faf06ee6c830d743145dd",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_colored_cost_owner",
   "swiftpress_customer_configuration_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_colored_cost_owner",
   "swiftpress_customer_configuration_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "939ff1c954e0e02f773ecf87717c04035a545d59f01f5aedbc545d4e33ee9429"
 },
 "supabase/migrations/20261013124000_activate_colored_v8_commercial_policy.sql": {
  "sha256_lf": "7cb67753fede4b64ab2711f325b1f82e3d428715e7437a7d0093e1c39d2ee380",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_file_analysis_owner"
  ],
  "setRoles": [
   "swiftpress_file_analysis_owner"
  ],
  "borrowed": [],
  "audit_sha256": "9ad49d1eaf85b903565c70f8951664d6e4f0906572b0d45c5be56030c6b44257"
 },
 "supabase/migrations/20261013125000_mr08_provider_proven_successful_attempt_finality.sql": {
  "sha256_lf": "fdc43c32ec00390ca534da204c3b9d65ca8c39b5d1e38513bfc341dbdd91249f",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "18d3ef42207a5f272f9ac5fba7cdadc6a36945c4f8144ba1f49640ea3cd98b1a"
 },
 "supabase/migrations/20261013130000_mr08_simplify_counter_balance_after_pending_checkout.sql": {
  "sha256_lf": "f42b3ca84298b837655fd6c0d9484b4f416ac6bde85449a37368a0387c40e6f0",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "452cd2819ea9ce85100101b7b5515be4655467141a978f868cdda73571b66a9f"
 },
 "supabase/migrations/20261014120000_mr08_admin_cancellation_reporting_queue_correction.sql": {
  "sha256_lf": "1f1ab76bad71be3bb1d2b2fcc090efc8cb575bdd99cfd9ed510a9773f54a5d0d",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_reporting_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_reporting_owner"
  ],
  "borrowed": [],
  "audit_sha256": "722bd6b4c8f8e56555790ad2d6275bcb08fb3b367d965b51dddb8c0eff4db162"
 },
 "supabase/migrations/20261014130000_admin_cancelled_orders_reporting_read.sql": {
  "sha256_lf": "cbf6d90c5ca484dce2543b6bf1ddb835d87803fa6ff7f9eb6fed0fd6794ff7db",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "3180bf4ce1007ad78bcd731c346b1f70c4079b79a283086a9e3001268d92c3a8"
 },
 "supabase/migrations/20261018220000_fix_walk_in_colored_release_visibility.sql": {
  "sha256_lf": "9de872de0799da5d736c6573808de4dc7c519bb0d38cd7a3f27c83ae527dc18f",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "7f41583c7f49e6418883dfee4d03e1d453c471668d51fe45c94152f68b985dab"
 },
 "supabase/migrations/20261020232100_mr03_units_and_permissions.sql": {
  "sha256_lf": "69140c6994c881ecb42a898f0eedbc0d7b71da27b5acb4b7f127d40c292bd846",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_function_owner",
   "swiftpress_inventory_finishing_owner",
   "swiftpress_super_admin_inventory_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_inventory_finishing_owner",
   "swiftpress_super_admin_inventory_owner"
  ],
  "borrowed": [],
  "audit_sha256": "9f736fcf129722ceba16e65aab8cb5ff3ed04751d0543eb56079fe84384553f0"
 },
 "supabase/migrations/20261020232101_mr03_legacy_restock_item_lock.sql": {
  "sha256_lf": "d31449d570d770842779a7ebb17aed897857daf0e29ec435b8b954078020c6fb",
  "creates": [
   {
    "role": "swiftpress_mr03_item_lock_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_mr03_item_lock_owner",
   "swiftpress_super_admin_inventory_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_mr03_item_lock_owner",
   "swiftpress_super_admin_inventory_owner"
  ],
  "borrowed": [],
  "audit_sha256": "e023af45ec187cd0c084aedff0c8698e167914148cb9565c958064ea78dd036c"
 },
 "supabase/migrations/20261020232102_mr03_threshold_selected_unit.sql": {
  "sha256_lf": "6aa278be07725751a25161f699886b0a12438289d4072f98d2ef4e5e6ef3a215",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_mr03_item_lock_owner",
   "swiftpress_super_admin_inventory_owner"
  ],
  "setRoles": [
   "swiftpress_mr03_item_lock_owner",
   "swiftpress_super_admin_inventory_owner"
  ],
  "borrowed": [],
  "audit_sha256": "a4191eaedc34baabf45f178111a82b7b60658db2910838fd184f44ddf7938550"
 },
 "supabase/migrations/20261020232103_mr04_interbranch_transfer_contract.sql": {
  "sha256_lf": "ea67e9ae6c59c4cfe8c04b50a68b945855d8a1c4739cc0bb939099a1ad913bf1",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20261020232104_mr04_interbranch_requests_and_settlement_corrected.sql": {
  "sha256_lf": "b0846f405ee59b85a9e1fc8578c7b4123e68660fc6e40c816b6383745d9ba69a",
  "creates": [
   {
    "role": "swiftpress_transfer_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "supabase_admin",
   "swiftpress_function_owner",
   "swiftpress_mr03_item_lock_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_reporting_owner",
   "swiftpress_transfer_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_mr03_item_lock_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_transfer_owner"
  ],
  "borrowed": [],
  "audit_sha256": "197daa3eee0454aba5ffa6b3819a72cfb17f7b5745fde4ab4eeefe9e23ee0cc5"
 },
 "supabase/migrations/20261020232105_mr04_transfer_security_and_item_lock_correction.sql": {
  "sha256_lf": "cf06c8b1eb750a4d45a11d3bdbade75a6ada796554d60895270f26bafa324ffa",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "supabase_admin",
   "swiftpress_mr03_item_lock_owner",
   "swiftpress_transfer_owner"
  ],
  "setRoles": [
   "swiftpress_mr03_item_lock_owner"
  ],
  "borrowed": [],
  "audit_sha256": "780b65185e60340e33bdfa64fd8d9b6ff9b2f42069895513028bf63fd39bee7b"
 },
 "supabase/migrations/20261020232106_mr04_transfer_notification_contract.sql": {
  "sha256_lf": "53ab4245b5c934838a739bdc1adb852bc764e76191d5326666613cbb3faf1621",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_notification_owner",
   "swiftpress_transfer_owner"
  ],
  "setRoles": [
   "swiftpress_notification_owner"
  ],
  "borrowed": [],
  "audit_sha256": "162eb729661633167c023982f8c3f423ac229b3df52d4bcd4af65c13913edfa3"
 },
 "supabase/migrations/20261020232107_mr04_atomic_fulfiller_decision.sql": {
  "sha256_lf": "f9cd62532ccc8b275f1ca26898b28096b5c860c774445053efd950d1cc6deb7d",
  "creates": [],
  "roles": [
   "authenticated",
   "postgres",
   "swiftpress_transfer_owner"
  ],
  "setRoles": [
   "swiftpress_transfer_owner"
  ],
  "borrowed": [],
  "audit_sha256": "52a59e148aa59a58a2c49ffbcf45f9d5eb001c6339a9e3bbb4aee625efa326b4"
 },
 "supabase/migrations/20261020232108_mr04_full_approval_only_atomic_decision.sql": {
  "sha256_lf": "cf5325def5e416d46957cfe98f727bca5609ccc741900e29d1a029c9e803d5d9",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_notification_owner",
   "swiftpress_transfer_owner"
  ],
  "setRoles": [
   "swiftpress_notification_owner",
   "swiftpress_transfer_owner"
  ],
  "borrowed": [],
  "audit_sha256": "940ed29cca74f559d21ba78c67fd1f397f30871afa213266b2d1803bd929533d"
 },
 "supabase/migrations/20261020232109_mr04_request_created_notifications.sql": {
  "sha256_lf": "0cb8ebe15e4849ebcf9b1028b6438a8ccd05d7886e0ae29b7efea0a97575cbb7",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_notification_owner"
  ],
  "setRoles": [
   "swiftpress_notification_owner"
  ],
  "borrowed": [],
  "audit_sha256": "bf0b177f5f472b36b564d2eb772ed284074e3832996f828b4a2b82fb43a1fe4d"
 },
 "supabase/migrations/20261020232110_mr04_request_remarks_and_decision_notifications.sql": {
  "sha256_lf": "fdba784fdfc057d9eddcfd2ce234e04ed537455e3799602033299c2a0f27a23e",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_notification_owner",
   "swiftpress_transfer_owner"
  ],
  "setRoles": [
   "swiftpress_notification_owner",
   "swiftpress_transfer_owner"
  ],
  "borrowed": [],
  "audit_sha256": "c616bdabed1e92d02e5d1aa15c865a2be2fb8550d363073e1002fc36585188a4"
 },
 "supabase/migrations/20261020232111_mr05_private_broadcast_invalidations.sql": {
  "sha256_lf": "64b8bc068a09ed1fb3418db6e8ca3c105fcc1d0e8e88ac0e935f99c9b364ae6d",
  "creates": [
   {
    "role": "swiftpress_mr05_broadcast_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_mr05_broadcast_owner",
   "swiftpress_notification_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_mr05_broadcast_owner",
   "swiftpress_notification_owner"
  ],
  "borrowed": [],
  "audit_sha256": "3252d46746d86a76ca3301c0e1d68ace0bd92e915465fc631742c74e509f8a11"
 },
 "supabase/migrations/20261020232112_mr05_broadcast_emitter_insert_authority.sql": {
  "sha256_lf": "5b1ce97e2d05b13d225130031302a34530862c94c84fa2bc44bf3c91cc58deb5",
  "creates": [],
  "roles": [
   "swiftpress_mr05_broadcast_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "82f0b031122bbb24a4e539395d56360dfba9123fd22fd305bf4e360d0a70bcae"
 },
 "supabase/migrations/20261020232113_mr05_notification_broadcast.sql": {
  "sha256_lf": "f80d37ac5ba11fe832abb00828f25dba80feeb37b5f2fe692e364624bff6d62c",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_mr05_broadcast_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_mr05_broadcast_owner"
  ],
  "borrowed": [],
  "audit_sha256": "e16a2b217636be90a274bdaacb1eeee6b4365fb9969a4077ff92b126c49eb541"
 },
 "supabase/migrations/20261020232114_mr05_guest_public_acl_precondition.sql": {
  "sha256_lf": "48f7d62ffe932315d341050ff5736269c6ece48098970abc1f735c5a381627b9",
  "creates": [],
  "roles": [
   "swiftpress_customer_configuration_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_customer_configuration_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "08c3e5be48edd457020fa8dd04fb4f9c2a46016bb4bbe2fa47e2ff0964b891fb"
 },
 "supabase/migrations/20261020232115_mr05_guest_order_broadcast.sql": {
  "sha256_lf": "a727b385f253d2fcb68f7b199e210e1f03273154a3d0883a111bf3aa2e709ee0",
  "creates": [
   {
    "role": "swiftpress_guest_realtime"
   },
   {
    "role": "swiftpress_guest_sync_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "authenticator",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_guest_realtime",
   "swiftpress_guest_sync_owner",
   "swiftpress_mr05_broadcast_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_guest_sync_owner",
   "swiftpress_mr05_broadcast_owner"
  ],
  "borrowed": [],
  "audit_sha256": "8065e739bbbce44a621d3e90168af9749f51968af224898f64585a2922023787",
  "add": [
   [
    "swiftpress_guest_realtime",
    "authenticator",
    false,
    true
   ]
  ]
 },
 "supabase/migrations/20261130010000_correct_universal_branch_operating_hours.sql": {
  "sha256_lf": "7e4cc26faca649691c1fc44850bc6de3b0cea4789703a0bb33ade2d5e201686a",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20261130020000_prepare_abandoned_draft_sessions.sql": {
  "sha256_lf": "713aff90afcbbf9af5a432a3473b00d61b84d90a76d0ad6f77cc232b5582608b",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "a1984614f6e1668ff52b8eb2fd2d565227b40788c3fdac56b67fe687e497c5c4"
 },
 "supabase/migrations/20261130030000_prepare_abandoned_draft_cleanup_queue.sql": {
  "sha256_lf": "5ba5456c7ecb2d4e9b807a0aea4900003033633fd916f1c954080ec31ee01643",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "915cb797310209a56554c1dd05a90ece54ae02ad1fbe6e82a547fb6f09693979"
 },
 "supabase/migrations/20261130040000_prepare_exclusive_draft_writers.sql": {
  "sha256_lf": "42f05e35d30bd723090f0c61ad357e1a424b6b6e4df1417e00f64e2c655fbb88",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_file_removal_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_secure_file_authorization_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "832a448db2eab68bb949490564f78c277655f168cf91dea2fff62e58f8edab51"
 },
 "supabase/migrations/20261130050000_reconcile_managed_draft_object_identities.sql": {
  "sha256_lf": "b9a6f2c5badd6af91dd787b6483bf49f01bfbb28e8391987eb40022882b6a6cd",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_file_removal_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_secure_file_authorization_owner"
  ],
  "setRoles": [
   "swiftpress_file_removal_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_secure_file_authorization_owner"
  ],
  "borrowed": [],
  "audit_sha256": "ee8a610c7f655d2ab523558d302d6061ed130c61cc3a96c2ded797e5db8b2ad2"
 },
 "supabase/migrations/20261130060000_prepare_exact_orphan_attempt_cleanup.sql": {
  "sha256_lf": "f0e8475052b4d5a653c103ffdb80592a54e6cfa422a94dacea8cff9a7292c0b4",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "ba71d205604038c1008d69b4a2bb30c2c5cd53fe6084e1319396c545666ba110"
 },
 "supabase/migrations/20261130070000_prepare_abandoned_draft_reconciliation.sql": {
  "sha256_lf": "de839ef71d69cd70b2de4a18ce54e2ae99149c66d575b5283f98a1b2efa44e70",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "7d6bff043516652eff1a085ef0eb6870c9b0a4b10349cfe1a39279723bd15f2e"
 },
 "supabase/migrations/20261130080000_bind_managed_storage_receipt_versions.sql": {
  "sha256_lf": "ffb1e8d260610c14e0084bfeb2d11bb0e7212951f5c1d0f21a8f000936541903",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "fcac2b47a99845dda632411304cbdf46b128d458fa1f76e59a29600425a8f548"
 },
 "supabase/migrations/20261130090000_extend_reconciliation_schedule_readiness.sql": {
  "sha256_lf": "8ee1eeb0c9cde5b01901331af6150b70b38704b51368651a0198527609e27f75",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "26274389cbd6f4264c4271924fa3ef60e977cfee0b4af5ecdba76349f663ecd8"
 },
 "supabase/migrations/20261130100000_prepare_daily_managed_catalog_scan.sql": {
  "sha256_lf": "4f9a59d3b9cb7a01a606577655148319f93de4bf4c9f5843a16e437cee7e5ed9",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "496f09fd84851b574ed1bf02356326a87d2c85aeed786c809d05d9abce2ac799"
 },
 "supabase/migrations/20261130110000_prepare_storage_api_eventual_cleanup.sql": {
  "sha256_lf": "83f847ee36fe371666a0d113a65fc828a0fcb346a4bde37180a916c404d5604a",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "4f519847fe6add23f2cfc6017476e25f7e0c62a30c74ebe04db1cf29feab9b6b"
 },
 "supabase/migrations/20261130120000_complete_operational_storage_cleanup.sql": {
  "sha256_lf": "e79ec574b257ea9277bb422a149553c87fb40d68a472dc632714ea515438428b",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "3d667adb60240e6d38fcba5faced1b9dad27d8842497aa7f156655085747fa1e"
 },
 "supabase/migrations/20261130130000_add_bounded_historical_qa_cleanup.sql": {
  "sha256_lf": "c2645116cf1212bb5ec9fe6d4dd9fda47314eb80f94173b9a1eed0975063d23a",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "a73a08cbe8f819c63d93b4387b900b54baf82586a64c671a1ea9d7df062b0cc5"
 },
 "supabase/migrations/20261130140000_cp03a_protected_guest_schedule_readiness.sql": {
  "sha256_lf": "15e0a771c9662ed4c628139dbadea808cd5081c737f63724e2acda71bf9c881a",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "8375bc60b80508671df754f88e2bb519f2dfb7b5268afa47c9960038d7a9d17f"
 },
 "supabase/migrations/20261130150000_cp03a_resolved_write_schedule_readiness.sql": {
  "sha256_lf": "ca558e70f83d9944a624a9e0c5cba20605d60a5445d6dccc1eb6ac41e041bc91",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "29ab7f2700bfa7a25c48aeb213431574ad7119b5ba82726fd63202d4a8da6af1"
 },
 "supabase/migrations/20261130160000_cp03a_final_scheduler_readiness.sql": {
  "sha256_lf": "59f7f93f8f4c48e515565b0486c801405c0e9b90ac1fea9f9472d833aeed6317",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "4dff4853c917d6c117407e0cdf97e4e28e79819fe76378143dff9bfb3a2f828f"
 },
 "supabase/migrations/20261130170000_cp03a_exclusive_legacy_writer_boundary.sql": {
  "sha256_lf": "7057406060a46571d49daeda2e9d878e1a6680aacd57d658eb06873ab2af7350",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "05aa5c35ba8b84ecc5452a4e250a77e359e3b3bbb0879b2d8503d0ca9e7c06cc"
 },
 "supabase/migrations/20261130190000_eventual_abandoned_cleanup_retry.sql": {
  "sha256_lf": "66121aed1926915f0707f3ddcd08b3f242d639b5afb5c15a78deb0549a7d5e10",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "b0a40dc793b74d02ba705ed85b09a74159adee6954fa316d58de3b7c22886a64"
 },
 "supabase/migrations/20261130200000_extend_managed_guest_eventual_retry.sql": {
  "sha256_lf": "044abe672de9bfba69dca1a5779a1174059bcc0975d2cac61b4a1d9b19516870",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "af7b36fadaef73eb9b7ffc85c5e66c4ca8c3e793ca7a4cabe9943b39cd316365"
 },
 "supabase/migrations/20261130210000_extend_legacy_and_orphan_eventual_cleanup.sql": {
  "sha256_lf": "e18b4d52eba3f859a3a3042e80d078177a4a09df75ddd61e6933fd5e091c606e",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "0a486b3ae33cb613ea94f0c2da5ac654256e7e476ee3b2ba23a650ea82ec15b0"
 },
 "supabase/migrations/20261026110000_cp03a_unified_queue_handoff.sql": {
  "sha256_lf": "8f1cdbde21c1b80d9b6c4b674ec100d1ecb576cfec0d4300092c2e8fda7fbe5a",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "88a7ae50a570569f3256da404d3212a60d9012dea00e70ab2e1a134932151b2b"
 },
 "supabase/migrations/20261026113000_cp03a_bridge_restricted_columns.sql": {
  "sha256_lf": "53d3c1c81730400eb1b6bce133f41db61b95ead8a268f0842f0b917d790253a4",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "566efcb5eafac40b2b275afb7eb29d863a12299f8a80d7b9fb6086a99df903ee"
 },
 "supabase/migrations/20261026123000_cp03a_integrated_legacy_admission.sql": {
  "sha256_lf": "90e187d000b609b8e1cc5d0e17812e34154da23e875295c39db25799e0bbfb80",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "9078c63a4eacd75c3e1e1d25a467df464443fcf717d246a299eedd6060afbaab"
 },
 "supabase/migrations/20261026130000_cp03a_record_verified_physical_absence.sql": {
  "sha256_lf": "398d8ecd2b3672b7283f6158bed947839eb2620d6aed0687087c4a6972cf4e24",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "68df42fb3ac354c76ea69149d50b8e3155ed810146951fd040cbde75fc1365c8"
 },
 "supabase/migrations/20261026133000_cp03a_avoid_repeated_legacy_catalog_scans.sql": {
  "sha256_lf": "bc4471bdc909797294364d748f55c5c2ec3eb06c97361b66ffd5cf1d55fc6a1b",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "8ef2f249bbee887b92dcaf3c48ae7e6195b97822c2bc927aeb1e1befb2cd4ef2"
 },
 "mr09-drafts/release/migrations/20261201010000_manual_origin_and_draft_creation.sql": {
  "sha256_lf": "9aca7e48da2c4b1cb0484ff11a751487d98bcff094016ea597a916c33bd4b6fc",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "50c183b5145a918fbb03fd28724e77742ed2cff611655424c4ca49b93890beae"
 },
 "mr09-drafts/release/migrations/20261201020000_manual_active_draft_continuity.sql": {
  "sha256_lf": "29d1b1dbd7a89b721785a73ea3abab8e7e568583dd6f833fef7785dd778555af",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "a337619e23c7d4cabb9fce8a51dc6bcde007c080a8a93f512cd8d94efdd65c2f"
 },
 "mr09-drafts/release/migrations/20261201021000_manual_terminal_authority.sql": {
  "sha256_lf": "bd859905c4e43507bd468d2b264405ac011ea55d970126a3df74f223abf666a6",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_book_binding_cost_owner",
   "swiftpress_bw_cost_owner",
   "swiftpress_colored_cost_owner",
   "swiftpress_customer_configuration_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_file_validation_owner",
   "swiftpress_function_owner",
   "swiftpress_photo_cost_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "96ee5ec90a1d7829d366a221f3f9eb329155d5217e565e6807cbd7c1709d11f4"
 },
 "mr09-drafts/release/migrations/20261201030000_manual_managed_writer.sql": {
  "sha256_lf": "308f3d9ecf257d19f830791ab5257033ed2ea078518b19f06ba4c989cb53ae3e",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "21245ce0a2b9be72c3fc7983f0237c3842def65022a064681d8600dfb6e2dea9"
 },
 "mr09-drafts/release/migrations/20261201040000_manual_upload_capabilities.sql": {
  "sha256_lf": "2a2e4ae28ba53e8a96a0db7a49793173e9efaae4228ed990a0febe630553fa6f",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "da95b6371fe0f62fbb88d8a787b51bc3be10f211c2e11f40c12d41d01b30b97c"
 },
 "mr09-drafts/release/migrations/20261201041000_manual_capability_writer_fence.sql": {
  "sha256_lf": "04897e0c48a0fc61763e9ca604741809f8dab0fe002eca255e9c98e33031ee1b",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "0186fdaca41cc22726790010b64dac0279e82e50638ee8f8329beba9f25a7dac"
 },
 "mr09-drafts/release/migrations/20261201042000_manual_upload_link_redisplay.sql": {
  "sha256_lf": "3a3cd28338d3d62ec698608d522fa0d0f836fde4486499f97573378605a87b56",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "b42ff8fd59dcf9802de48cf620ef5359abc027f23af750ccfcc92f2b12554011"
 },
 "mr09-drafts/release/migrations/20261201050000_manual_service_adapters.sql": {
  "sha256_lf": "34ba9bc10114733daa919298b7bd4c7e3352c6b2775a23c1cd72f8997ff301a3",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_book_binding_cost_owner",
   "swiftpress_bw_cost_owner",
   "swiftpress_colored_cost_owner",
   "swiftpress_customer_configuration_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_file_validation_owner",
   "swiftpress_function_owner",
   "swiftpress_photo_cost_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_reporting_owner"
  ],
  "setRoles": [
   "swiftpress_book_binding_cost_owner",
   "swiftpress_bw_cost_owner",
   "swiftpress_colored_cost_owner",
   "swiftpress_customer_configuration_owner",
   "swiftpress_file_analysis_owner",
   "swiftpress_file_validation_owner",
   "swiftpress_function_owner",
   "swiftpress_photo_cost_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "c7e94bc7af222b7ac086860eaad370e97349cd7af58c8b0bc65d73f258da6300"
 },
 "mr09-drafts/release/migrations/20261201060000_manual_counter_confirmation.sql": {
  "sha256_lf": "27890d266aa97531afe68b1372855ac48fed98356bfaa7a590ffcf81febfe1b9",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "c94b1d1fc70e372f05fbebcad6768f442b061e05a04f364643ed80d6c4f67b10"
 },
 "mr09-drafts/release/migrations/20261201070000_manual_production_and_retention.sql": {
  "sha256_lf": "c296900087501725df538975acb204ec949206cbacdd0dc3c833990535fd6390",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_secure_file_authorization_owner"
  ],
  "setRoles": [
   "postgres",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner",
   "swiftpress_secure_file_authorization_owner"
  ],
  "borrowed": [],
  "audit_sha256": "a1fcd792efeec3826b88f9099f72d7073d9c646975dbf6e0c2db96b24538d629"
 },
 "mr09-drafts/release/migrations/20261201080000_manual_origin_reporting.sql": {
  "sha256_lf": "3f76ca293b14359f4c6436e3070f2037ceea645a651af2421439afbbedc94ad4",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_reporting_owner"
  ],
  "setRoles": [
   "swiftpress_registered_order_owner",
   "swiftpress_super_admin_reporting_owner"
  ],
  "borrowed": [],
  "audit_sha256": "d299a6b71a8be7ceacaae51548f8735fe94e47dfe945ac7f170114cbd2a8f4b4"
 },
 "mr09-drafts/release/migrations/20261201090000_manual_draft_invalidation.sql": {
  "sha256_lf": "be27c15d4ab2ab28d9b38d3e9aeaaaca33516599d6eacf1761781a2919268624",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_mr05_broadcast_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_mr05_broadcast_owner"
  ],
  "borrowed": [],
  "audit_sha256": "c229d870584ce9a1e333232482f56be1359d5f48d34cf46e66040ad0515df472"
 },
 "supabase/migrations/20261201100000_manual_counter_gcash_acceptance.sql": {
  "sha256_lf": "6c5a5228a1f2624f3be4c09c8ec4cd8d11e68e077eeb21848415d4c7fe866c33",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [
   {
    "role": "swiftpress_registered_order_owner",
    "inherit": true
   }
  ],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20261201110000_mr08_bulk_only_order_cancellation.sql": {
  "sha256_lf": "7d137aceddcab0abc1be8ad8ed719549d6d51657e1c12a048ebc6097c62ec4eb",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [
   {
    "role": "swiftpress_registered_order_owner",
    "inherit": true
   }
  ],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20261201111000_repair_notification_trigger_helper_execute.sql": {
  "sha256_lf": "a34eee4e58bebc6f2a54e0bf797aae18d9db8b2c9e451b10e77a13d0b5f0de78",
  "creates": [],
  "roles": [
   "swiftpress_function_owner",
   "swiftpress_notification_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [
   {
    "role": "swiftpress_function_owner",
    "inherit": false
   }
  ],
  "audit_sha256": "87251f470915da9cf6d1305ef145e77c0b92b762cf878b0032bf77674f0496ec"
 },
 "supabase/migrations/20261201111500_registered_customer_analysis_status_observation.sql": {
  "sha256_lf": "9d42b6e8fc1d4524ce7c3f82f7e4f8dd4a9a92c63302d40c1ac59ca3e5b5e1b9",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [
   {
    "role": "swiftpress_function_owner",
    "inherit": false
   }
  ],
  "audit_sha256": "233c217cbd01179d6c7d52a1e64967cab7a0900c6237c9b7e5ad4da50d5e4ee5"
 },
 "supabase/migrations/20261201120000_six_corrections_thresholds_and_staff_replacement.sql": {
  "sha256_lf": "ca9f18cab4ab29df6052ab8aba899ef93f168bdd04452c3b9dfb95e32b0d0f7e",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_inventory_finishing_owner",
   "swiftpress_physical_stock_correction_owner",
   "swiftpress_super_admin_inventory_owner",
   "swiftpress_super_admin_staff_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_inventory_finishing_owner",
   "swiftpress_physical_stock_correction_owner",
   "swiftpress_super_admin_inventory_owner",
   "swiftpress_super_admin_staff_owner"
  ],
  "borrowed": [],
  "audit_sha256": "7ce4486251083889e8af07dbd425e8bc4d1ed59c4011f5b5e60151571accd50e"
 },
 "supabase/migrations/20261201121000_six_corrections_staff_onboarding.sql": {
  "sha256_lf": "22cd606b007bea76c10a5abb7ebed26258d31de1af79dac2420dc2e8fd7816e9",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_super_admin_branch_owner",
   "swiftpress_super_admin_staff_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_super_admin_branch_owner",
   "swiftpress_super_admin_staff_owner"
  ],
  "borrowed": [],
  "audit_sha256": "eb4b9ce365428701e9ba933a4347fd7f719b199a59b43c7591a34ece2baedb56"
 },
 "supabase/migrations/20261201122000_six_corrections_sequential_ink_bottles.sql": {
  "sha256_lf": "f0d8544f26d655c7e372e544d8d6621ee59b5a256c0cb95518f2a067b8bc6012",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_super_admin_inventory_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_super_admin_inventory_owner"
  ],
  "borrowed": [],
  "audit_sha256": "b9c2727e7ff1fe7ba77bbae332ed73999ca8cee8eac52a918161a1e434e174b2"
 },
 "supabase/migrations/20261201130000_seven_corrections_package_tracking.sql": {
  "sha256_lf": "f5a9a496a6d47e97c3664d89b69569d8e8344c7796cf4292ef50cf7a9db2e61f",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_super_admin_inventory_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_super_admin_inventory_owner"
  ],
  "borrowed": [],
  "audit_sha256": "be0866cbc67480a1d074146d717a246084e4bfc81c12ecdf26f4c3330e44e180"
 },
 "supabase/migrations/20261201131000_seven_corrections_staff_authorization.sql": {
  "sha256_lf": "3cd225a0475baf5d4f3c4f913163777bdf1b1450b1f0604074dd6adc5af654a1",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_super_admin_branch_owner",
   "swiftpress_super_admin_staff_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_super_admin_branch_owner",
   "swiftpress_super_admin_staff_owner"
  ],
  "borrowed": [],
  "audit_sha256": "9f44182e378805864d0d05552228a2cc58a368c9e2a5cfd10a21874cf0711ad5"
 },
 "supabase/migrations/20261201140000_six_post_deployment_qa.sql": {
  "sha256_lf": "77472f1da95ce5c38eeec94598ad1a57d5c27151194c98935bce32fb1c5e6882",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_mr05_broadcast_owner",
   "swiftpress_super_admin_branch_owner",
   "swiftpress_super_admin_inventory_owner",
   "swiftpress_super_admin_staff_owner"
  ],
  "setRoles": [
   "swiftpress_mr05_broadcast_owner",
   "swiftpress_super_admin_branch_owner",
   "swiftpress_super_admin_inventory_owner",
   "swiftpress_super_admin_staff_owner"
  ],
  "borrowed": [],
  "audit_sha256": "8152caae23b350936276b4caa4978470aea073a5c44d0638e1365749b7573eb0"
 },
 "supabase/migrations/20261201150000_photo_paper_physical_tracking.sql": {
  "sha256_lf": "b1ca899c64c61f2fabbab65b14b67212021b0de17eae9f5d98b1cbf748008481",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_super_admin_inventory_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_super_admin_inventory_owner"
  ],
  "borrowed": [],
  "audit_sha256": "0554bce3e12ff787e23deb5412ce85ddf4f0b18c4d991fa43067185376392bc6"
 },
 "supabase/migrations/20261201151000_photo_paper_observed_counts.sql": {
  "sha256_lf": "1c9dea7dee94bf253aeaf90d619b7239cadc4568196bce566ce4aceaa87f7423",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_super_admin_inventory_owner"
  ],
  "setRoles": [
   "swiftpress_super_admin_inventory_owner"
  ],
  "borrowed": [],
  "audit_sha256": "ab9ccd2f5d8122b2d69cc5a3d80cacd3a8b914aef55294a438016638a0203374"
 },
 "supabase/migrations/20261201152000_photo_paper_trusted_whole_sheet_restocks.sql": {
  "sha256_lf": "645d149ead99cc49ac9fde4de922e45334b34e45e877dcee3adfd90dfd3023ed",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_super_admin_inventory_owner"
  ],
  "setRoles": [
   "swiftpress_super_admin_inventory_owner"
  ],
  "borrowed": [],
  "audit_sha256": "8918a527f3ab1f46c56b78dd135e787478af18efcdc8f7767f8b0ef15d94b1f7"
 },
 "supabase/migrations/20261201160000_trusted_file_retention.sql": {
  "sha256_lf": "88e6ce9e903bc55ebd703916354f93ea34217a0d074ef5b99f55ac40b4cb0ab0",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "f2b47a5d8fbc9bbfa8e0980f852b723e7efee30afba5801db8f18ae86008ccb5"
 },
 "supabase/migrations/20261201161000_manual_absolute_deadline_authority.sql": {
  "sha256_lf": "1eeb909aba8acab5aa797d027697723fdee7fcf46f42833fe8dbeb807fdfcafa",
  "creates": [
   {
    "role": "swiftpress_manual_retention_owner"
   }
  ],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner",
   "swiftpress_manual_retention_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner",
   "swiftpress_manual_retention_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "bfeec97e4ef7899851dd6695426088eb1157809215e25189e018e5b666354d28"
 },
 "supabase/migrations/20261201162000_backend_performance_reliability.sql": {
  "sha256_lf": "5481674229d6ff0a8ad3bf00b690fe818d0ee7b79152928e4c68059b69b84229",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "77aa9894212862d447c57aefa1c41cac0ddc94a32b9dbdafee2d472586f7078b"
 },
 "supabase/migrations/20261201163000_retention_registered_payment_parent_lock.sql": {
  "sha256_lf": "5c0e78458a6e8b1dec1d0f6f37a57a91964016b07f66fa73341990eae7277717",
  "creates": [],
  "roles": [
   "swiftpress_function_owner"
  ],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4974ef9122cb1f71e863e70a4e3b37e32a215b69e2bd0f6bdb0e2f3cf281f4f3"
 },
 "supabase/migrations/20261201164000_retention_registered_creation_deadline_compatibility.sql": {
  "sha256_lf": "b67b9fea02534690907d2daae568fb011be48da357b748f49375e86b3e4724c7",
  "creates": [],
  "roles": [],
  "setRoles": [],
  "borrowed": [],
  "audit_sha256": "4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"
 },
 "supabase/migrations/20261201165000_retention_cancellation_logical_closure.sql": {
  "sha256_lf": "049605030cc3f6f5ee10d6c17f813ac8a8005e7fa9b6a71901572432abfa6732",
  "creates": [],
  "roles": [
   "anon",
   "authenticated",
   "postgres",
   "service_role",
   "swiftpress_file_analysis_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "setRoles": [
   "swiftpress_file_analysis_owner",
   "swiftpress_function_owner",
   "swiftpress_registered_order_owner"
  ],
  "borrowed": [],
  "audit_sha256": "a89fe90fd5cd9c33caed0b3268da0b5ef3dd824bc6b68f32c934169d26b99436"
 },
 "supabase/migrations/20261201165100_retention_cancellation_worker_retirement.sql": {
  "sha256_lf": "85874a8c5418f639b9b5afc3073ce43c6aaa2fd06fc48f4047dd547fef1d1cef",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "ebce137798c5b54589efecf6406291486a180a207df7af7d4efe28b292c704cd"
 },
 "supabase/migrations/20261201165200_retention_legacy_removal_quarantine.sql": {
  "sha256_lf": "e1eb9902e587207e352b6ef4b2464bf5cc52f4a460ae76d08aa37cd3d3e7a082",
  "creates": [],
  "roles": [
   "postgres",
   "swiftpress_file_removal_owner",
   "swiftpress_function_owner"
  ],
  "setRoles": [
   "swiftpress_file_removal_owner",
   "swiftpress_function_owner"
  ],
  "borrowed": [],
  "audit_sha256": "1a50969eb3d2fa67d133d9ac8aa02148eb46e9c1279637e277aca452ee83abfa"
 }
}
// Audited against all 289 source-hash-pinned migrations. Only four predecessors
// need temporary installer authority. A role can be inherited without SET ROLE.
// These are distinct privileges in PostgreSQL 17; neither implies the other.
const approvedBorrowedAuthority=Object.freeze({
 'supabase/migrations/20261201100000_manual_counter_gcash_acceptance.sql':Object.freeze({mode:'inherited-owner',role:'swiftpress_registered_order_owner',function:'public.confirm_manual_counter_order(uuid,uuid,public.payment_method,boolean,text)'}),
 'supabase/migrations/20261201110000_mr08_bulk_only_order_cancellation.sql':Object.freeze({mode:'inherited-owner',role:'swiftpress_registered_order_owner',function:'public.close_mr08_order_with_reason(uuid,text,boolean)'}),
 'supabase/migrations/20261201111000_repair_notification_trigger_helper_execute.sql':Object.freeze({mode:'set-role',role:'swiftpress_function_owner'}),
 'supabase/migrations/20261201111500_registered_customer_analysis_status_observation.sql':Object.freeze({mode:'set-role',role:'swiftpress_function_owner'})
})
function borrowedAuthority(path,contract,body){
 const expected=approvedBorrowedAuthority[path]
 const borrowed=contract.borrowed??[]
 assert.ok(Array.isArray(borrowed),'Borrowed authority contract must be an array')
 if(!expected){assert.equal(borrowed.length,0,'Unreviewed borrowed installer authority: '+path);return []}
 assert.equal(borrowed.length,1,'Expected exactly one audited borrowed authority: '+path)
 const b=borrowed[0]
 assert.equal(b.role,expected.role,'Borrowed role does not match source-bound approval')
 assert.equal(b.inherit,expected.mode==='inherited-owner','Borrowed INHERIT option conflicts with approved mode')
 assert.ok(Array.isArray(contract.setRoles),'Missing source-audited SET ROLE inventory')
 if(expected.mode==='set-role'){
  assert.ok(contract.setRoles.includes(b.role),'Explicit SET ROLE missing from sealed inventory')
 }else{
  assert.ok(!contract.setRoles.includes(b.role),'Inherited-owner source unexpectedly switches role')
  // In both source-pinned inherited contexts the migration rewrites an existing
  // owner-bound function, checks its exact owner/body and demands USAGE authority.
  assert.ok(body.includes("to_regprocedure('"+expected.function+"')"),'Unexpected inherited-owner function target')
  assert.ok(body.includes('pg_catalog.pg_has_role(current_user,'),'Inherited owner authority check missing')
  assert.ok(body.includes("'USAGE'"),'Inherited owner USAGE check missing')
  assert.ok(body.includes('pg_catalog.pg_get_functiondef(target)'),'Inherited-owner definition guard missing')
  assert.ok(body.includes('EXECUTE pg_catalog.replace(definition,'),'Inherited-owner replacement guard missing')
  assert.ok(body.includes("'"+b.role+"'"),'Inherited-owner identity assertion missing')
 }
 // Temporary SET is granted only when an actual source-pinned SET ROLE requires it.
 return [{role:b.role,inherit:b.inherit,set:expected.mode==='set-role',mode:expected.mode}]
}
function verifyBorrowedInventory(){
 assert.deepEqual(Object.keys(approvedBorrowedAuthority).sort(),Object.entries(membershipContracts).filter(([,c])=>(c.borrowed??[]).length>0).map(([p])=>p).sort(),'Source-bound borrowed-authority inventory changed')
}
let validatedBaselineVersions=null
if(process.argv.includes('--membership-tests'))membershipTests()
else if(process.argv.includes('--preflight'))console.log(JSON.stringify(preflight(process.argv.includes('--fresh-target')),null,2))
else {
preflight()
verify()
const phase=process.argv.includes('--release')?'release':'baseline'
assert.ok(process.argv.slice(2).every(a=>['--baseline','--release','--resume','--capture-predecessors'].includes(a)))
assert.ok(!(process.argv.includes('--baseline') && phase==='release'))
const plan=replayPlan(phase)
const evidence=evidencePath('merge-'+phase+'-replay-result.json')
let result={method:'Anchored 281-source predecessor boundary; eight explicit release migrations',phase,completed:[],fullBaselineReplay:false,fullReleaseReplay:false}
if(process.argv.includes('--resume')){
 result=JSON.parse(readFileSync(evidence,'utf8'))
 assert.equal(result.phase,phase)
 assertResumable(result)
 for(const [i,p] of result.completed.entries())assert.equal(p.sha256,plan[i].sha256,'Changed checkpoint')
}else{
 assert.ok(!existsSync(evidence),'Refusing to overwrite replay evidence')
 if(phase==='baseline'){
  assert.equal(sql("SELECT count(*) FROM pg_tables WHERE schemaname='public';"),'0')
  assert.equal(sql("SELECT to_regnamespace('supabase_migrations') IS NULL;"),'t','Baseline requires a new, unledgered fixture')
  assert.equal(sql("SELECT count(*) FROM pg_roles WHERE rolname LIKE 'swiftpress_%';"),'0','Baseline must have no previously installed SwiftPress roles')
 }else{
  assert.equal(sql('SELECT count(*) FROM supabase_migrations.schema_migrations;'),'281','Release requires complete predecessor history')
  assert.equal(sql("SELECT to_regnamespace('swiftpress_file_retention') IS NULL;"),'t','Never reapply release migrations')
  assert.equal(sql("SELECT relacl::text FROM pg_class WHERE oid='public.guest_sessions'::regclass;"),'{postgres=arwdDxtm/postgres,service_role=Dxtm/postgres,swiftpress_function_owner=arw/postgres}','Explicit production-compatible fixture ACL required')
 }
}
sql('CREATE SCHEMA IF NOT EXISTS supabase_migrations; CREATE TABLE IF NOT EXISTS supabase_migrations.schema_migrations(version text PRIMARY KEY,statements text[],name text);')
assertLedgerMatches(phase,result.completed,plan)
const q=s=>"'"+s.replaceAll("'","''")+"'"
for(let i=result.completed.length;i<plan.length;i++){
 const p=plan[i],body=p.bytes.toString('utf8')
 assert.equal(sha(p.bytes),p.sha256,p.path)
 try{
  const contract=sourceContract(p.path,body)
  const borrowed=borrowedAuthority(p.path,contract,body)
  const installerRoles=borrowed.map(b=>b.role)
  result.inFlight={index:i+1,path:p.path,sha256:p.sha256,sqlStarted:false,sqlReturnedSuccess:false,ledgerRecorded:false}
  writeFileSync(evidence,JSON.stringify(result,null,2)+'\n')
  if(phase==='release' && process.argv.includes('--capture-predecessors') && /20261201165[12]00_/.test(p.path))capturePredecessor(p.path.includes('165100_')?'consolidated_pre165100':'consolidated_pre165200')
  const before=membershipSnapshot()
  let applied=false
  // Even a lost acknowledgement for a temporary GRANT can mean it committed.
  // Enter the restoration boundary BEFORE borrowing any installer authority.
  try{
   for(const b of borrowed)sql(`GRANT ${quoteRole(b.role)} TO postgres WITH ADMIN FALSE,INHERIT ${b.inherit},SET ${b.set} GRANTED BY postgres;`)
   result.inFlight.sqlStarted=true;writeFileSync(evidence,JSON.stringify(result,null,2)+'\n')
   sql(body);applied=true
   result.inFlight.sqlReturnedSuccess=true;writeFileSync(evidence,JSON.stringify(result,null,2)+'\n')
  }finally{for(const command of restoreCommands(before.members,installerRoles))sql(command)}
  const after=membershipSnapshot()
  const membershipEffects=verifyMembershipEffects(p.path,body,before,after)
  assert.ok(applied)
  const name=p.path.split('/').at(-1),version=name.split('_')[0]
  sql(`INSERT INTO supabase_migrations.schema_migrations VALUES(${q(version)},ARRAY[${q(body)}],${q(name)});`)
  result.inFlight.ledgerRecorded=true
  result.completed.push({index:i+1,path:p.path,sha256:sha(body),membershipEffects})
  assertLedgerMatches(phase,result.completed,plan)
  delete result.failure;delete result.inFlight
 }catch(e){result.failure={index:i+1,path:p.path,error:e.message};writeFileSync(evidence,JSON.stringify(result,null,2)+'\n');throw e}
 result.fullBaselineReplay=phase==='baseline' && i===plan.length-1
 result.fullReleaseReplay=phase==='release' && i===plan.length-1
 writeFileSync(evidence,JSON.stringify(result,null,2)+'\n')
 if((i+1)%30===0||result.fullBaselineReplay)console.log(`Source applications ${i+1}/${plan.length}`)
}

}

function membershipSnapshot(){
 return JSON.parse(sql(`SELECT jsonb_build_object(
 'context',jsonb_build_object('version',current_setting('server_version_num')::int,'installer',current_user,
  'superuser',(SELECT rolsuper FROM pg_roles WHERE rolname=current_user),'createrole',(SELECT rolcreaterole FROM pg_roles WHERE rolname=current_user),
  'selfGrant',current_setting('createrole_self_grant'),'bootstrap',(SELECT rolname FROM pg_roles WHERE oid=10),'bootstrapSuper',(SELECT rolsuper FROM pg_roles WHERE oid=10)),
 'roles',(SELECT jsonb_agg(jsonb_build_object('name',rolname,'superuser',rolsuper,'createdb',rolcreatedb,'createrole',rolcreaterole,'inherit',rolinherit,'login',rolcanlogin,'replication',rolreplication,'bypassrls',rolbypassrls) ORDER BY rolname) FROM pg_roles),
 'members',(SELECT coalesce(jsonb_agg(jsonb_build_object('role',pg_get_userbyid(roleid),'member',pg_get_userbyid(member),'grantor',pg_get_userbyid(grantor),'admin',admin_option,'inherit',inherit_option,'set',set_option) ORDER BY roleid,member,grantor),'[]'::jsonb) FROM pg_auth_members));`))
}
function restoreCommands(members,roles){
 return roles.map(role=>{
  const name=quoteRole(role)
  const prior=members.find(m=>m.role===role && m.member==='postgres' && m.grantor==='postgres')
  return prior?`GRANT ${name} TO postgres WITH ADMIN ${prior.admin},INHERIT ${prior.inherit},SET ${prior.set} GRANTED BY postgres;`
   :`REVOKE ${name} FROM postgres GRANTED BY postgres;`
 })
}
function verifyMembershipEffects(path,body,before,after){
 const contract=sourceContract(path,body)
 const dropped=contract?.drop ?? []
 const created=[...new Set((contract?.creates ?? []).map(c=>c.role))].filter(name=>!before.roles.some(r=>r.name===name))
 assert.deepEqual(after.roles.map(r=>r.name).sort(),[...before.roles.map(r=>r.name).filter(n=>!dropped.includes(n)),...created].sort(),'Unexpected created/deleted role')
 for(const role of before.roles.filter(r=>!dropped.includes(r.name)))assert.deepEqual(after.roles.find(r=>r.name===role.name),role,'Unexpected role privilege change')
 let expected=before.members.filter(m=>![m.role,m.member,m.grantor].some(n=>dropped.includes(n)))
 if(created.length){
  const c=before.context
  assert.ok(c.version>=170000 && c.version<180000 && c.installer==='postgres' && c.superuser===false && c.createrole===true && c.selfGrant==='' && c.bootstrapSuper===true,'Unqualified PostgreSQL 17 role-creator context')
  for(const role of created){
   assert.deepEqual(after.roles.find(r=>r.name===role),{name:role,superuser:false,createdb:false,createrole:false,inherit:false,login:false,replication:false,bypassrls:false},'Created role attributes differ from approved CREATE ROLE')
   expected.push({role,member:c.installer,grantor:c.bootstrap,admin:true,inherit:false,set:false})
  }
 }
 for(const [role,member] of contract?.remove ?? [])expected=expected.filter(m=>!(m.role===role && m.member===member && m.grantor==='postgres'))
 for(const [role,member,inherit,set] of contract?.add ?? []){
  expected=expected.filter(m=>!(m.role===role && m.member===member && m.grantor==='postgres'))
  expected.push({role,member,grantor:'postgres',admin:false,inherit,set})
 }
 const canonical=rows=>rows.map(m=>JSON.stringify([m.role,m.member,m.grantor,m.admin,m.inherit,m.set])).sort()
 assert.deepEqual(canonical(after.members),canonical(expected),'Unexpected membership or privilege change')
 return {automaticCreatorRoles:created,sourceAuthorizedAdds:contract?.add ?? [],sourceAuthorizedRemovals:contract?.remove ?? [],sourceAuthorizedDrops:dropped,temporaryRestorationVerified:true}
}
function membershipTests(){
 const path='supabase/migrations/20260804231414_create_protected_function_security_foundation.sql'
 const root=new URL('../../../',import.meta.url),body=readFileSync(new URL(path,root),'utf8')
 const role='swiftpress_function_owner',attrs=name=>({name,superuser:false,createdb:false,createrole:false,inherit:false,login:false,replication:false,bypassrls:false})
 const before={context:{version:170006,installer:'postgres',superuser:false,createrole:true,selfGrant:'',bootstrap:'supabase_admin',bootstrapSuper:true},roles:[],members:[]}
 const after={context:before.context,roles:[attrs(role)],members:[{role,member:'postgres',grantor:'supabase_admin',admin:true,inherit:false,set:false}]}
 const clone=x=>structuredClone(x),results=[]
 const pass=(name,fn)=>{fn();results.push({name,passed:true})}
 const reject=(name,mutate)=>pass(name,()=>{const b=clone(before),a=clone(after);mutate(b,a);assert.throws(()=>verifyMembershipEffects(path,body,b,a))})
 pass('exact PostgreSQL 17 automatic creator row',()=>verifyMembershipEffects(path,body,before,after))
 pass('existing role receives no new creator membership',()=>verifyMembershipEffects(path,body,after,after))
 pass('unchanged non-role-creating migration',()=>verifyMembershipEffects(Object.keys(membershipContracts)[0],readFileSync(new URL(Object.keys(membershipContracts)[0],root),'utf8'),before,before))
 for(const field of ['role','member','grantor','admin','inherit','set'])reject('reject incorrect '+field,(_b,a)=>{a.members[0][field]=typeof a.members[0][field]==='boolean'?!a.members[0][field]:'unexpected'})
 reject('reject missing creator membership',(_b,a)=>{a.members=[]})
 reject('reject unrelated additional membership',(_b,a)=>a.members.push({...a.members[0],member:'authenticated'}))
 reject('reject undeclared newly created role',(_b,a)=>a.roles.push(attrs('unexpected')))
 reject('reject unexpected old membership change',(b,a)=>{b.members.push({...a.members[0],role:'existing',set:false});a.members.push({...a.members[0],role:'existing',set:true})})
 for(const [key,value] of [['version',160000],['version',180000],['installer','supabase_admin'],['superuser',true],['createrole',false],['selfGrant','set'],['bootstrap','unexpected'],['bootstrapSuper',false]])reject('reject installer context '+key+'='+value,(b)=>{b.context[key]=value})
 for(const key of ['superuser','createdb','createrole','inherit','login','replication','bypassrls'])reject('reject created role '+key,(_b,a)=>{a.roles[0][key]=true})
 pass('reject source hash drift even with exact CREATE ROLE text',()=>assert.throws(()=>verifyMembershipEffects(path,body+'\n-- drift',before,after)))
 pass('reject CREATE ROLE text without sealed source provenance',()=>assert.throws(()=>verifyMembershipEffects('unlisted.sql','-- CREATE ROLE '+role+';',before,after)))
 pass('borrowed absent grant is removed with its exact grantor',()=>assert.deepEqual(restoreCommands(after.members,[role]),[`REVOKE "${role}" FROM postgres GRANTED BY postgres;`]))
 pass('borrowed existing grant restores every option without touching creator ADMIN',()=>{
  const m={role,member:'postgres',grantor:'postgres',admin:true,inherit:false,set:false}
  assert.deepEqual(restoreCommands([...after.members,m],[role]),[`GRANT "${role}" TO postgres WITH ADMIN true,INHERIT false,SET false GRANTED BY postgres;`])
 })
 pass('reject leftover temporary SET grant',()=>assert.throws(()=>verifyMembershipEffects(path,body,after,{...after,members:[...after.members,{role,member:'postgres',grantor:'postgres',admin:false,inherit:false,set:true}]})))
 pass('historical bridge exact permanent grants plus creator ADMIN',()=>{
  const p='supabase/migrations/20260915020500_bridge_guest_function_acl_replay.sql',source=readFileSync(new URL(p,root),'utf8'),bridge='swiftpress_guest_function_acl_replay_bridge'
  const b=clone(after),a=clone(after);a.roles.push(attrs(bridge));a.members.push({role:bridge,member:'postgres',grantor:'supabase_admin',admin:true,inherit:false,set:false},{role,member:bridge,grantor:'postgres',admin:false,inherit:true,set:false},{role:bridge,member:'postgres',grantor:'postgres',admin:false,inherit:true,set:false})
  verifyMembershipEffects(p,source,b,a)
  const bad=clone(a);bad.members.at(-1).admin=true;assert.throws(()=>verifyMembershipEffects(p,source,b,bad))
 })
 pass('exact four-context borrowed authority inventory',()=>verifyBorrowedInventory())
 const borrowedCases=Object.entries(approvedBorrowedAuthority)
 for(const [p,expected] of borrowedCases){
  const original=sourceContract(p,readFileSync(new URL(p,root),'utf8'))
  const body=readFileSync(new URL(p,root),'utf8')
  pass('approved borrowed authority '+p,()=>{
   const [b]=borrowedAuthority(p,original,body)
   assert.deepEqual(b,{role:expected.role,inherit:expected.mode==='inherited-owner',set:expected.mode==='set-role',mode:expected.mode})
   assert.equal(`GRANT ${quoteRole(b.role)} TO postgres WITH ADMIN FALSE,INHERIT ${b.inherit},SET ${b.set} GRANTED BY postgres;`.includes('SET true'),expected.mode==='set-role')
  })
  const rejectContext=(name,mutate,alterBody=body)=>pass(name+' '+p,()=>{
   const changed=structuredClone(original);mutate(changed)
   assert.throws(()=>borrowedAuthority(p,changed,alterBody))
  })
  rejectContext('reject changed borrowed role',c=>{c.borrowed[0].role='unexpected_owner'})
  rejectContext('reject changed inherited privilege',c=>{c.borrowed[0].inherit=!c.borrowed[0].inherit})
  rejectContext('reject missing borrowed authority',c=>{c.borrowed=[]})
  if(expected.mode==='set-role')rejectContext('reject missing SET ROLE inventory',c=>{c.setRoles=c.setRoles.filter(x=>x!==expected.role)})
  else{
   rejectContext('reject unexpected SET ROLE inventory',c=>{c.setRoles.push(expected.role)})
   rejectContext('reject missing inherited-owner USAGE guard',()=>{},body.replace('pg_catalog.pg_has_role(current_user,','pg_catalog.has_role_removed(current_user,'))
   rejectContext('reject swapped protected function',()=>{},body.replace(expected.function,'other.signature()'))
  }
 }
 pass('reject invented borrowed role outside approved four',()=>{
  const p=Object.keys(membershipContracts).find(x=>!Object.hasOwn(approvedBorrowedAuthority,x))
  const changed=structuredClone(membershipContracts[p]);changed.borrowed=[{role:'other_owner',inherit:true}]
  assert.throws(()=>borrowedAuthority(p,changed,'SELECT 1;'))
 })
 pass('full inventory has no SET-role versus inherited-owner conflict',()=>{
  verifyBorrowedInventory()
  const sources=new Map([...replayPlan('baseline'),...replayPlan('release')].map(p=>[p.path,p.bytes.toString('utf8')]))
  for(const [p,c] of Object.entries(membershipContracts)){
   const body=sources.get(p)
   sourceContract(p,body)
   borrowedAuthority(p,c,body)
  }
 })
 identifierAndInventoryTests(pass,root)
 console.log(JSON.stringify({focusedMembershipChecks:results.length,failed:0,results},null,2))
}

function quoteRole(name){
 assert.equal(typeof name,'string');assert.ok(name.length>0 && !name.includes('\0') && Buffer.byteLength(name,'utf8')<=63,'Invalid canonical PostgreSQL identifier')
 return '"'+name.replaceAll('"','""')+'"'
}
function sourceContract(path,body){
 const contract=membershipContracts[path]
 assert.ok(contract,'Unknown migration role contract: '+path)
 assert.equal(sha(body.replaceAll('\r\n','\n')),contract.sha256_lf,'Membership contract source hash')
 return contract
}
function preflight(fresh=false){
 const baseline=replayPlan('baseline'),release=replayPlan('release'),all=[...baseline,...release]
 assert.equal(baseline.length,281);assert.equal(release.length,8)
 assert.deepEqual(Object.keys(membershipContracts).sort(),all.map(p=>p.path).sort(),'Every exact input requires a role contract')
 verifyBorrowedInventory()
 assert.equal(new Set(all.map(p=>p.path)).size,289)
 let created=0,borrowed=0
 for(const p of all){
  const c=sourceContract(p.path,p.bytes.toString('utf8'))
  for(const name of [...c.roles,...c.setRoles,...c.creates.map(x=>x.role),...(c.drop??[]),...c.borrowed.map(x=>x.role),...(c.add??[]).flatMap(x=>x.slice(0,2)),...(c.remove??[]).flat()])quoteRole(name)
  borrowedAuthority(p.path,c,p.bytes.toString('utf8'))
  created+=c.creates.length;borrowed+=c.borrowed.length
 }
 if(fresh){
  verify()
  assert.equal(sql('SHOW server_version;'),'17.6')
  assert.equal(sql("SELECT count(*) FROM pg_tables WHERE schemaname='public';"),'0')
  assert.equal(sql("SELECT to_regnamespace('supabase_migrations') IS NULL;"),'t')
  assert.equal(sql("SELECT count(*) FROM pg_roles WHERE rolname LIKE 'swiftpress_%';"),'0')
 }
 return {inputs:289,baseline:281,release:8,unknownContracts:0,sourceHashesVerified:289,createDeclarations:created,borrowedInstallations:borrowed,freshTargetVerified:fresh}
}
function identifierAndInventoryTests(pass,root){
 const sources=new Map([...replayPlan('baseline'),...replayPlan('release')].map(p=>[p.path,p.bytes.toString('utf8')]))
 void root
 for(const name of ['swiftpress_mr03_item_lock_owner','swiftpress_mr05_broadcast_owner','Role 03','a"b','role$name','rôle_03','角色_3',"x; GRANT admin TO public;--"]){
  pass('safe canonical identifier '+name,()=>{
   const q='"'+name.replaceAll('"','""')+'"';assert.equal(quoteRole(name),q)
   assert.deepEqual(restoreCommands([],[name]),[`REVOKE ${q} FROM postgres GRANTED BY postgres;`])
   assert.deepEqual(restoreCommands([{role:name,member:'postgres',grantor:'postgres',admin:false,inherit:true,set:false}],[name]),[`GRANT ${q} TO postgres WITH ADMIN false,INHERIT true,SET false GRANTED BY postgres;`])
  })
 }
 for(const value of ['', 'a\0b','a'.repeat(64),null])pass('reject invalid canonical identifier '+String(value),()=>assert.throws(()=>quoteRole(value)))
 for(const [path,c] of Object.entries(membershipContracts)){
  pass('complete source contract '+path,()=>sourceContract(path,sources.get(path)))
  for(const item of c.creates)pass('creator identity '+item.role,()=>{
   const attrs=name=>({name,superuser:false,createdb:false,createrole:false,inherit:false,login:false,replication:false,bypassrls:false})
   const roles=c.creates.map(x=>attrs(x.role)),before={context:{version:170006,installer:'postgres',superuser:false,createrole:true,selfGrant:'',bootstrap:'supabase_admin',bootstrapSuper:true},roles:[],members:[]}
   const members=c.creates.map(x=>({role:x.role,member:'postgres',grantor:'supabase_admin',admin:true,inherit:false,set:false}))
   for(const [role,member,inherit,set] of c.add??[])members.push({role,member,grantor:'postgres',admin:false,inherit,set})
   const after={context:before.context,roles,members}
   verifyMembershipEffects(path,sources.get(path),before,after)
   const bad=structuredClone(after);bad.members[0].set=true;assert.throws(()=>verifyMembershipEffects(path,sources.get(path),before,bad))
  })
 }
 pass('baseline checkpoints include only committed predecessor versions',()=>{
  const baseline=replayPlan('baseline')
  const actual=expectedLedgerVersions('baseline',baseline.slice(0,26),baseline)
  assert.equal(actual.length,26)
  assert.ok(!actual.includes(baseline[26].path.split('/').at(-1).split('_')[0]),'Unrecorded committed migration must not be inferred as checkpointed')
 })
 pass('release checkpoints require all 281 predecessors before release migrations',()=>{
  const baseline=replayPlan('baseline'),release=replayPlan('release')
  assert.equal(expectedLedgerVersions('release',[],release,baseline).length,281)
  assert.equal(expectedLedgerVersions('release',release.slice(0,2),release,baseline).length,283)
  assert.throws(()=>expectedLedgerVersions('release',Array(9).fill({}),release,baseline))
 })
 pass('clean journal may resume',()=>assertResumable({completed:[]}))
 for(const value of [{failure:{error:'SQL failed'}},{inFlight:{sqlStarted:true,sqlReturnedSuccess:true,ledgerRecorded:false}},{inFlight:{sqlStarted:true,sqlReturnedSuccess:false}}])pass('refuse ambiguous or failed journal '+JSON.stringify(value),()=>assert.throws(()=>assertResumable(value)))
 pass('unknown unchanged migration rejects before SQL',()=>assert.throws(()=>sourceContract('unlisted.sql','SELECT 1;')))
}
function capturePredecessor(target){
 assert.ok(['consolidated_pre165100','consolidated_pre165200'].includes(target))
 const local=(body,database='template1')=>docker(['exec','-i',db,'psql','-U','supabase_admin','-d',database,'-X','-qAt','-v','ON_ERROR_STOP=1','-f','-'],body)
 assert.equal(local(`SELECT count(*) FROM pg_database WHERE datname='${target}';`),'0')
 assert.equal(local("SELECT count(*) FROM pg_stat_activity WHERE datname='postgres' AND backend_type='client backend';"),'0')
 local('ALTER DATABASE postgres ALLOW_CONNECTIONS false;')
 try{local("SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname='postgres';");local(`CREATE DATABASE ${target} OWNER postgres TEMPLATE postgres;`)}
 finally{local('ALTER DATABASE postgres ALLOW_CONNECTIONS true;')}
 local(`COMMENT ON DATABASE ${target} IS 'SWIFTPRESS_PREDECESSOR_DISPOSABLE';`,target)
}

function cachedBaselineLedger(){
 if(validatedBaselineVersions===null)validatedBaselineVersions=replayPlan('baseline')
 return validatedBaselineVersions
}
function ledgerVersions(){
 return JSON.parse(sql("SELECT coalesce(jsonb_agg(version ORDER BY version)::text,'[]') FROM supabase_migrations.schema_migrations;"))
}
function expectedLedgerVersions(phase,completed,plan,base=[]){
 assert.ok(['baseline','release'].includes(phase))
 assert.ok(Array.isArray(completed) && completed.length<=plan.length)
 assert.ok(Array.isArray(base))
 return [...(phase==='release'?base:[]),...plan.slice(0,completed.length)].map(p=>p.path.split('/').at(-1).split('_')[0]).sort()
}
function assertLedgerMatches(phase,completed,plan){
 const base=phase==='release'?cachedBaselineLedger():[]
 assert.deepEqual(ledgerVersions(),expectedLedgerVersions(phase,completed,plan,base),'Migration ledger does not match verified journal checkpoint; do not resume or replay')
}
function assertResumable(result){assert.ok(!result.failure && !result.inFlight,'Failed or in-flight SQL may have committed; never blindly resume')}
