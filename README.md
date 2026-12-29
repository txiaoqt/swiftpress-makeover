# SwiftPress

Three React portals share a Vite build, React Router, Supabase and private Deno workers.

Run npm ci, configure .env.local from .env.example, then run npm run dev.
Use http://localhost:5173 for customers, http://localhost:5174 for branch admins
and http://localhost:5175 for super admins.

See [portal setup and deployment](web/README.md) for the hosted build settings,
worker packaging and authentication redirect URLs. Each portal needs its own
origin and a same-origin gateway for protected requests. Only publish its
web/dist folder. Keep credentials and worker bundles private.
