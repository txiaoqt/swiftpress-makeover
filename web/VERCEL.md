# Deploying SwiftPress on Vercel

Use one standalone project per portal, all from the same dev branch. The Azure
services remain on Azure. Each Vercel project builds a single React frontend.
The protected API is served by the matching Supabase Edge Function.

| Project | Production domain | Import only this file | Worker |
| --- | --- | --- | --- |
| swiftpress-customer | swiftpress-customer.vercel.app | .env.vercel.customer.local | swiftpress |
| swiftpress-staff | swiftpress-staff.vercel.app | .env.vercel.branch_admin.local | swiftpress-staff |
| swiftpress-admin | swiftpress-admin.vercel.app | .env.vercel.super_admin.local | swiftpress-admin |

## Project settings

1. Import the GitHub repository three times. Choose a standalone project, the
   Other preset and root directory ./ for each. Use Node 22.13 or later.
2. Leave the installation, build and output overrides off. The root vercel.json
   runs npm ci and npm run build:vercel. The build emits the Vercel Build Output
   API v3 directory .vercel/output with static assets and routing rules.
3. Import the matching file in Environment Variables. Each has SWIFTPRESS_PORTAL,
   three HTTPS origins, the Supabase URL and a publishable key. Never import
   .env.local or .env.workers.local into Vercel. Keep private deployments and
   production credentials away from untrusted preview builds.
4. Confirm ownership of each domain. If any domain is unavailable, put the
   actual bare HTTPS origins in .env.domains.local using NEXT_PUBLIC_SITE_URL,
   NEXT_PUBLIC_STAFF_SITE_URL and NEXT_PUBLIC_ADMIN_SITE_URL. Run npm run
   prepare:vercel, sync worker settings, update all three projects and rebuild.
   The workers reject mismatched origins, including arbitrary preview URLs.
5. Once the production domains belong to your projects, set the Supabase Auth
   Site URL to the customer origin and add the exact callback and recovery
   paths in [the redirect checklist](README.md#request-paths). Keep development
   URLs if still needed. Configure Google OAuth if enabled. Register the
   customer /api/paymongo/webhook URL with PayMongo in test mode and match its
   signing secret. Verify direct uploads against the Azure origin allowlist.

## Worker maintenance

On the original development machine, npm run prepare:vercel reads .env.local
and creates the ignored files in the table plus .env.workers.local. Back up
the worker file securely. The generator preserves the manual link encryption
key across runs. On another machine restore that key before preparing files.
Changing it invalidates existing manual links. The preparation script is for
the test environment. Supabase supplies its own reserved service role key.

The three functions accept public traffic at the Supabase gateway. Each handler
enforces its own cookie, role, guest capability or webhook signature checks.
The no-verify-jwt option applies only to these three functions. Never use it
for an unrelated function. Keep the workers and matching client builds in sync.
A GitHub push alone does not redeploy the functions.

For an authorized update using the Supabase CLI in PowerShell, verify the
project reference before setting secrets. Use the reference from the public
Supabase URL in the matching worker environment.

~~~powershell
$project = 'YOUR_DEVELOPMENT_PROJECT_REF'
npx supabase secrets set --project-ref $project --env-file .env.workers.local
if ($LASTEXITCODE) { throw 'Secret update failed' }
$workers = @{customer='swiftpress'; branch_admin='swiftpress-staff'; super_admin='swiftpress-admin'}
foreach ($role in $workers.Keys) {
  npm run build:function -- --portal=$role
  if ($LASTEXITCODE) { throw 'Worker build failed' }
  npx supabase functions deploy $workers[$role] --project-ref $project --use-api --no-verify-jwt
  if ($LASTEXITCODE) { throw 'Worker deployment failed' }
}
node web/check-hosted.mjs
~~~

## Routing verification

Run node --test web/vercel-config.test.mjs. The generated route table sends
handler paths and screen POSTs to the portal worker. GET and HEAD page
navigations load index.html. Unmatched paths do not get a generic SPA fallback.
After each actual Vercel deployment check deep links, login, branch selection,
staff pages, cookies, logout isolation and authenticated uploads on the assigned
production domains. No external domain should be added to Auth before ownership
is confirmed.
