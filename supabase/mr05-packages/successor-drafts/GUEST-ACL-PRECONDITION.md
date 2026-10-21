# Guest ACL installation precondition

`mr05_guest_public_acl_precondition.sql` is an **unversioned, forward-only ACL-only successor**. It removes PUBLIC execution from six exact production-owned functions and preserves the intended direct execution of the two Photo engines by `swiftpress_function_owner`. It changes no function body, owner, trigger attachment or application source.

Installation dependency order:

1. Verified authoritative production definitions through pinned `d8d63530cc9d35f1c690da10b80a87268b64e642`, including the Guest Photo wrappers.
2. This ACL precondition, after exact hosted source/owner/ACL and membership verification. It may precede or follow the operational MR05 installation, but must precede the Guest successor.
3. Existing approved MR03/MR04 selected lineage and MR05-A/B/notification dependencies required by the Guest successor.
4. **Unchanged** `mr05_guest_order_broadcast.sql`, including its full isolation guard.
5. Separately approved trusted ES256 issuer/key/audience configuration and real authenticated subscriber acceptance before feature activation.

No timestamp has been allocated. The local replay's synthetic history is not an applied/reserved hosted history or release allocation. Application-first/database-second compatibility and the existing protected tracking fallback remain required.

The atomic preflight verifies eight exact signatures (six mutation targets plus the two unchanged token-validating wrappers), LF-normalized body MD5 from immutable pinned source, owners, language, return types, volatility, SECURITY DEFINER, exact fixed settings and compatible ACL principals/grantors/options. Unexpected source, role attributes, owner memberships or ACL drift aborts. It accepts original or exactly corrected target ACLs for safe reapplication. It does not silently reconcile additional principals.

The installer must be `postgres` with its established protected-owner administration. It temporarily enables only SET ROLE to the three target owners, records existing grantors/options and restores exact memberships. No schema CREATE is granted. Both explicit Photo wrapper grants are verified **before** PUBLIC is revoked by their actual owner. Four trigger functions are restricted by their actual owners. Final guards compare every function's catalog metadata, every trigger, schema ACL and membership; only the six allowlisted function ACLs may differ. No grant to anon/authenticated/service_role/limited Guest is added.

Authorized trigger recreation remains an owner-controlled operation: enter the exact owner under approved temporary installer administration, or issue/revoke a separately authorized exact temporary installer EXECUTE grant. This successor does not create permanent installer or browser execution authority. Existing attached triggers continue to fire.

Focused local evidence and exact caller/fingerprint matrices are under `diagnostic-evidence/2026-10-21/phase4-guest-acl-security-correction/`. Local successful installation is not production release approval. Hosted catalog/history/lineage, collision-free allocation, trusted signer, live Realtime/browser/provider acceptance and Human Git/deployment closure remain separate gates.
