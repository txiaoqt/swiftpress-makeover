# SwiftPress portals with React and Vite

## Run locally

From the repository root, use the development Supabase project's `.env.local` and run `npm ci` on a fresh checkout. Keep service credentials in the private environment. The browser receives the public Supabase URL and publishable key.

| Command | Result |
| --- | --- |
| `npm run dev` | Runs all three development apps with Vite and their Deno workers |
| `npm run preview` | Builds and runs all three local previews |
| `npm run build` then `npm start` | Builds and serves all three apps with Deno |
| `npm run dev -- --portal=branch_admin` | Runs one portal. Also accepts `customer` and `super_admin` |

| Portal | Development sign-in | Preview sign-in | Dev worker |
| --- | --- | --- | --- |
| Customer | [localhost:5173/login](http://localhost:5173/login) | [127.0.0.1:4173/login](http://127.0.0.1:4173/login) | 5181 |
| Branch Admin | [localhost:5174/login](http://localhost:5174/login) | [127.0.0.1:4174/login](http://127.0.0.1:4174/login) | 5182 |
| Super Admin | [localhost:5175/login](http://localhost:5175/login) | [127.0.0.1:4175/login](http://127.0.0.1:4175/login) | 5183 |

Use the exact hostnames above for origin checks and cookies. Restart development after changes to environment variables, the worker, or the build configuration. Node runs Vite and the build tools. React Router uses the explicit paths in web/routes.json. The app directory contains the React page modules and HTTP handlers. The worker bundles private operations separately. Keep NEXT_PUBLIC_* environment names for compatibility with existing deployments.

## Request paths

React Router switches screens in the browser. Each portal loads its own route registry, action registry, and client bundle. The build checks paths, HTTP methods and action names against the [original inventory](inventory.json). See `.edge/routes-customer.json`, `.edge/routes-branch_admin.json`, and `.edge/routes-super_admin.json` for worker and browser coverage. The original inventory counts below predate the split.

| Unit | Browser | Protected worker | Total |
| --- | ---: | ---: | ---: |
| Page entry components | 50 | 19 | 69 |
| Named actions | 87 | 51 | 138 |
| Application HTTP endpoints | 0 | 24 | 24 |

Browser code uses the signed-in client's Supabase permissions and existing RPCs. A browser page can still make protected requests. Customer pages check branch selection and recovery state through the worker. Staff Management uses a protected directory for account emails. The guest layout reads public branding directly, while the worker resolves guest credentials and order recovery.

Password sign-in uses a temporary Supabase client to check the database role before installing the session in the selected portal. Each portal uses its own Supabase storage key, Auth cookies and worker state cookies. Sign-out uses local scope. Existing profile, branch, Recovery and Branch Admin onboarding checks still apply. Customer registration and Google sign-in are on the Customer portal, and new staff invitations and staff recovery links open the Branch Admin portal.

Vite forwards same-origin protected calls to each portal's worker. The preview serves each `web/dist/<role>` directory and its protected calls together. Ports share browser cookie space on localhost, so the apps use separate cookie names. Deploy the apps on distinct HTTPS hosts for host-scoped cookies.

Set `NEXT_PUBLIC_SITE_URL`, `NEXT_PUBLIC_STAFF_SITE_URL` and `NEXT_PUBLIC_ADMIN_SITE_URL` to the three HTTPS origins before running `npm run build -- --hosted`. Each portal requires a same-origin application gateway for its protected routes. Package the workers with `npm run build:function -- --portal=<role>` targeting `swiftpress`, `swiftpress-staff` and `swiftpress-admin` respectively. The private worker uses the corresponding origin from its environment. Keep `.edge` and the generated function bundles outside public hosting.

In the development Supabase project's [Auth redirect settings](https://supabase.com/docs/guides/auth/redirect-urls), allow the Customer origin with `/login`, `/auth/callback` and `/auth/recovery`. Allow the Branch Admin origin with `/auth/staff-invite` and `/auth/recovery`, and the Super Admin origin with `/auth/recovery`. Configure the corresponding HTTPS URLs before deployment. These allowlist entries are needed for confirmation emails, Google sign-in, staff invitations and password recovery. The local build does not change the remote Auth configuration.

## Local verification

The portal split was tested in one Edge browser context with the existing Customer, Branch Admin and Super Admin accounts. The customer selected a branch and opened the dashboard. Branch Admin Orders and Super Admin Staff Management rendered in separate tabs. Branch Admin sign-out left the other two sessions active, and a Customer sign-in attempt on the Super Admin portal left the Super Admin session active. The preview smoke tests checked all 69 original page paths against all three origins. The three packaged workers passed their local request checks.

### Prior Vite checks

- The direct password flow passed browser sign-in, landing, sign-out and protected-route checks for Super Admin, Branch Admin and Customer. Each browser sent one password request to Supabase. The three password requests finished in 0.53–1.37 seconds. Login completion and page loading are separate measurements. Customer sign-in also cleared both stale HTTP-only cookies in a fresh browser test. That follow-up hit a timeout during the separate branch selection request.
- The build inventory matched. TypeScript, targeted lint, 544 automated tests and three preview smoke tests passed. A local handler test exercised the generated function without a hosted deployment.
- All six tested customer routes made one session-context request per render. The Services and How It Works links scrolled to their targets in the same document. After moving guest branding to the browser, the session-ended worker request took 18 ms in a local check. This excludes browser rendering and the public branding read.
- The Vite browser run loaded all 86 browser action exports and exercised a live notification read. Super Admin sign-in, four sidebar transitions and sign-out passed on recheck. Those clicks changed the URL in 52–60 ms. Content appeared in 382–1,522 ms including the click. A CSS hot update retained an entered form value without reloading the document.
- Test accounts and guest entry covered 35 routes at 1440 × 900 and 390 × 844. The largest measured difference across the final 70 reference comparisons was 0.73% of viewport pixels, counting a pixel when any RGB channel differed by more than 25. Login, inventory, home and guest session expiry encountered timeouts during testing and passed on separate rechecks.

To repeat the preview smoke tests, run `node --test web/provider.test.mjs web/smoke.test.mjs` with all three previews running. To check a packaged worker locally, run `npx deno run --no-config --no-lock --allow-env --allow-read=supabase/functions web/check-function.mjs <role>`.

**Remaining QA** includes fixture-based pages, writes, file uploads and analysis, order transitions, camera scanning, inventory transfers, payment and webhook flows, OAuth, recovery emails, exports and printing. A route entry or an exported action alone does not verify a complete business workflow.

## Page coverage

| Route | Page source | Browser review |
| --- | --- | --- |
| `/` | Browser | Desktop and mobile |
| `/account` | Browser | Desktop and mobile |
| `/auth/error` | Browser | Pending |
| `/auth/recovery` | Browser | Pending |
| `/auth/session` | Browser | Pending |
| `/auth/staff-invite` | Browser | Pending |
| `/auth/staff-invite/error` | Browser | Pending |
| `/auth/staff-invite/setup` | Worker | Pending |
| `/auth/staff-recovery` | Browser | Pending |
| `/branch-selection` | Browser | Desktop and mobile |
| `/dashboard` | Browser | Desktop and mobile |
| `/files/:fileId/viewer` | Worker | Pending |
| `/forgot-password` | Browser | Desktop and mobile |
| `/guest/:branchId` | Worker | Desktop and mobile |
| `/guest/order/:orderId` | Worker | Pending |
| `/guest/order/draft/:submissionId` | Worker | Pending |
| `/guest/order/draft/:submissionId/analysis` | Worker | Pending |
| `/guest/order/draft/:submissionId/configuration` | Worker | Pending |
| `/guest/order/draft/:submissionId/payment` | Worker | Pending |
| `/guest/order/draft/:submissionId/review` | Worker | Pending |
| `/guest/order/new` | Worker | Pending |
| `/guest/session-ended` | Worker | Desktop and mobile |
| `/login` | Browser | Desktop and mobile |
| `/manual-intake/:capabilityId` | Worker | Pending |
| `/notifications` | Browser | Desktop and mobile |
| `/order/draft/:submissionId` | Worker | Pending |
| `/order/draft/:submissionId/analysis` | Worker | Pending |
| `/order/draft/:submissionId/configuration` | Browser | Pending |
| `/order/draft/:submissionId/payment` | Browser | Pending |
| `/order/draft/:submissionId/review` | Worker | Pending |
| `/order/new` | Browser | Desktop and mobile |
| `/order/payment-return/:submissionId` | Browser | Pending |
| `/orders` | Browser | Desktop and mobile |
| `/orders/:orderId` | Worker | Pending |
| `/register` | Browser | Desktop and mobile |
| `/reset-password` | Worker | Pending |
| `/staff` | Browser | Desktop and mobile |
| `/staff/account` | Browser | Desktop and mobile |
| `/staff/book-binding` | Browser | Pending |
| `/staff/bw-print` | Browser | Pending |
| `/staff/colored-print` | Browser | Pending |
| `/staff/inventory` | Browser | Desktop and mobile |
| `/staff/inventory-transactions` | Browser | Desktop and mobile |
| `/staff/inventory/transfers` | Browser | Desktop and mobile |
| `/staff/job-batches` | Browser | Desktop and mobile |
| `/staff/job-batches/:batchId` | Browser | Pending |
| `/staff/notifications` | Browser | Desktop and mobile |
| `/staff/order-verification` | Browser | Desktop and mobile |
| `/staff/orders` | Browser | Desktop and mobile |
| `/staff/orders/:orderId` | Worker | Pending |
| `/staff/orders/create-manual` | Browser | Desktop and mobile |
| `/staff/orders/create-manual/:submissionId` | Browser | Pending |
| `/staff/photo-print` | Browser | Pending |
| `/staff/release-records` | Browser | Desktop and mobile |
| `/staff/reports` | Browser | Desktop and mobile |
| `/staff/reports/print` | Browser | Pending |
| `/staff/standard-operations` | Browser | Desktop and mobile |
| `/staff/tarpaulin` | Browser | Desktop and mobile |
| `/staff/tarpaulin/:orderId` | Worker | Pending |
| `/super-admin` | Browser | Desktop and mobile |
| `/super-admin/account` | Browser | Desktop and mobile |
| `/super-admin/branches` | Browser | Desktop and mobile |
| `/super-admin/configuration` | Browser | Desktop and mobile |
| `/super-admin/inventory` | Browser | Desktop and mobile |
| `/super-admin/inventory/transfers` | Browser | Desktop and mobile |
| `/super-admin/notifications` | Browser | Desktop and mobile |
| `/super-admin/reports` | Browser | Desktop and mobile |
| `/super-admin/reports/print` | Browser | Pending |
| `/super-admin/staff` | Browser | Desktop and mobile |

## Action coverage

The table identifies where each action executes. The [inventory](inventory.json) also lists all 24 HTTP endpoint methods and paths.

| Action | Runtime |
| --- | --- |
| `activateBranchAction` | Browser |
| `activateExistingStaffAction` | Worker |
| `adjustSuperAdminInventoryAction` | Browser |
| `adjustWithVerifiedPackagesAction` | Browser |
| `approveTarpaulinRevisionAction` | Browser |
| `approveWithPhysicalPackages` | Browser |
| `branchAdminSignOutAction` | Browser |
| `branchTransferAction` | Browser |
| `calculateManualCostAction` | Browser |
| `cancelGuestActiveOrderAction` | Worker |
| `cancelManualUploadAction` | Worker |
| `cancelRegisteredCustomerActiveOrderAction` | Worker |
| `checkGuestAnalysisServiceReadiness` | Worker |
| `checkRegisteredCustomerAnalysisServiceReadiness` | Worker |
| `closeManualDraftAction` | Browser |
| `closeOrder` | Browser |
| `collectCounterBalance` | Browser |
| `completeGuestDocumentQuote` | Worker |
| `completeGuestPhotoQuote` | Worker |
| `completeRegisteredDocumentQuote` | Browser |
| `completeRegisteredPhotoQuote` | Browser |
| `configurePrinterInkAction` | Browser |
| `confirmManualPaymentAction` | Browser |
| `confirmPhysicalPackages` | Browser |
| `confirmWalkInPaymentAction` | Browser |
| `continuePasswordRecoveryAction` | Worker |
| `continueStaffInviteAction` | Worker |
| `continueStaffRecoveryAction` | Worker |
| `createBranchAction` | Worker |
| `createGuestDraftAction` | Worker |
| `createManualDraftAction` | Browser |
| `createRegisteredCustomerDraftAction` | Browser |
| `createStaffAction` | Worker |
| `deactivateBranchAction` | Browser |
| `deactivateStaffAction` | Worker |
| `finishPasswordRecoveryAction` | Worker |
| `finishStaffInviteAction` | Worker |
| `getWalkInClaimRecoveryState` | Browser |
| `issueManualFileAction` | Worker |
| `issueManualLinkAction` | Worker |
| `loadCustomerNotificationRefreshAction` | Browser |
| `loadNotificationsAction` | Browser |
| `loadPhysicalPackageReturn` | Browser |
| `loadPhysicalReceipt` | Browser |
| `loadSourcePhysicalPackages` | Browser |
| `loadStaffNotificationRefreshAction` | Browser |
| `lockManualQuoteAction` | Browser |
| `loginAction` | Browser |
| `markAllNotificationsReadAction` | Browser |
| `markBookBindingReadyAction` | Browser |
| `markBwPrintReadyAction` | Browser |
| `markColoredPrintReadyAction` | Browser |
| `markNotificationReadAction` | Browser |
| `markPhotoPrintReadyAction` | Browser |
| `markStandardOrderReadyAction` | Browser |
| `markTarpaulinReadyAction` | Browser |
| `matchClaimOrderAction` | Browser |
| `proceedBookBindingSubmission` | Browser |
| `proceedGuestSubmission` | Worker |
| `proceedToGuestAnalysis` | Worker |
| `proceedToRegisteredCustomerAnalysis` | Worker |
| `readBranchInventory` | Browser |
| `readBranchTransfers` | Browser |
| `readGuestClaimCredential` | Worker |
| `readGuestOrderTracking` | Worker |
| `readGuestPaymentState` | Worker |
| `readManualConfigurationAction` | Browser |
| `readManualCostAction` | Browser |
| `readManualDraftWorkspaceAction` | Browser |
| `readManualFilesAction` | Browser |
| `readManualLinkAction` | Worker |
| `readManualLockedConfigurationAction` | Browser |
| `readManualPaymentAction` | Browser |
| `readRegisteredCustomerPaymentState` | Browser |
| `readStockRequestAvailability` | Browser |
| `readSuperAdminOrderFinancialState` | Browser |
| `readSuperInventory` | Browser |
| `readSuperTransfers` | Browser |
| `reconcileInventoryPackagesAction` | Browser |
| `reconcileStaffOnboardingAction` | Worker |
| `recoverGuestAnalysis` | Worker |
| `recoverManualAnalysisAction` | Worker |
| `recoverManualFilesAction` | Worker |
| `recoverRegisteredCustomerAnalysis` | Worker |
| `refreshOrderSettlement` | Browser |
| `regenerateWalkInClaimCredentialAction` | Browser |
| `registerAction` | Browser |
| `registerManualFileAction` | Worker |
| `removeRegisteredCustomerDraftFile` | Worker |
| `reportPhysicalPackageDiscrepancy` | Browser |
| `requestAuthenticatedPasswordResetAction` | Browser |
| `requestBranchAdminPasswordResetAction` | Browser |
| `requestManualAnalysisAction` | Worker |
| `requestPasswordResetAction` | Browser |
| `requestRegisteredCustomerFileValidation` | Worker |
| `requestSuperAdminPasswordResetAction` | Browser |
| `requestTarpaulinRevisionChangesAction` | Browser |
| `resetPasswordAction` | Worker |
| `resolveProviderAttempt` | Browser |
| `restockSuperAdminInventoryAction` | Browser |
| `saveGuestBookBindingConfiguration` | Worker |
| `saveGuestBookBindingConfigurationInline` | Worker |
| `saveGuestBwPrintConfiguration` | Worker |
| `saveGuestBwPrintConfigurationInline` | Worker |
| `saveGuestColoredPrintConfiguration` | Worker |
| `saveGuestColoredPrintConfigurationInline` | Worker |
| `saveGuestPhotoPrintConfiguration` | Worker |
| `saveManualConfigurationAction` | Browser |
| `savePendingDocumentPreferences` | Worker |
| `savePhotoConfiguration` | Browser |
| `saveRegisteredCustomerBookBindingConfiguration` | Browser |
| `saveRegisteredCustomerBwPrintConfiguration` | Browser |
| `saveRegisteredCustomerColoredPrintConfiguration` | Browser |
| `saveTarpaulinConfiguration` | Browser |
| `selectBranchAction` | Worker |
| `selectGuestPayment` | Worker |
| `selectPaymentArrangement` | Browser |
| `setStaffInvitePasswordAction` | Worker |
| `settlePhysicalPackageReturn` | Browser |
| `signOutRegisteredCustomerAction` | Worker |
| `startBookBindingOrderAction` | Browser |
| `startBwPrintOrderAction` | Browser |
| `startColoredPrintOrderAction` | Browser |
| `startGuestSessionAction` | Worker |
| `startPayMongoCheckout` | Worker |
| `startPhotoPrintOrderAction` | Browser |
| `startStandardOrderAction` | Browser |
| `startTarpaulinOrderAction` | Browser |
| `superAdminSignOutAction` | Browser |
| `superTransferAction` | Browser |
| `updateConfigurationAction` | Browser |
| `updateInventoryPackageAction` | Browser |
| `updateStandardPricing` | Browser |
| `updateSuperAdminInventoryThresholdAction` | Browser |
| `validateManualFileAction` | Worker |
| `verifyAndReleaseOrderAction` | Browser |
| `verifyStaffBroadcastScope` | Browser |
| `verifySuperBroadcastScope` | Browser |
