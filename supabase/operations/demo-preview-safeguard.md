# SwiftPress demo preview data

This fixture is for project `xmnjzalsoamrqsliybqr`, the dedicated non-production project confirmed for the UI preview. It adds five clearly marked orders across B&W, Colored, Book Binding, Photo, and Tarpaulin, plus matching queue rows, sample payment rows, status timelines, customer notices, and staff notice previews. It reuses the existing Test Customer, Test Branch Admin, and Test Super Admin accounts. It does not create or change accounts, branches, configuration, inventory balances, Storage objects, or schema migrations.

The fixture covers the customer order list/detail lifecycle, Branch Admin order queues and dashboard counts, Super Admin reports and revenue summaries, and customer/staff notification previews. It does not seed file uploads, validation results, or AFA results. Those records belong to the trusted upload/analysis workflow and private `order-files` Storage bucket; fabricating rows would show unverified results and could orphan private objects during cleanup. To preview those screens, use a real test upload through the app and its configured validation/analysis services. The removal command deliberately stops if a preview order has acquired file rows.

The rows are illustrative UI data. Payment references start with `SWP-DEMO-`; they do not represent real PayMongo payments or production fulfillment. The staff out-of-stock notice is explicitly a preview notice and does not change stock.

The Tarpaulin preview (SWP-DEMO-2026-005) starts closed as Cancelled — Not Fulfilled. It has no artwork and no active queue entry. To test production operations, upload real test artwork through the customer workflow.

## Seed and remove

From the repository root in PowerShell:

```powershell
./scripts/demo-preview-data.ps1 -Action seed
./scripts/demo-preview-data.ps1 -Action remove
```

The wrapper refuses to run if `.env.local` points at a different Supabase project. The SQL also checks that the expected test profiles and assigned active branch exist, uses fixed reserved IDs and reference prefix `SWP-DEMO-2026-`, and refuses a partial or colliding fixture. The remover deletes only those marked preview rows. It disables the append-only history trigger and the financial-evidence payment guard only while deleting the exact marked fixture rows, then restores both protections in the same transaction. It stops if any unmarked payment is linked to a demo order.

If a preview order has produced an inventory-ledger movement or release record, removal stops and preserves that history for review. If a preview order has acquired file rows, removal also stops so private Storage bytes are not orphaned. Existing accounts and the test branch remain after cleanup.
