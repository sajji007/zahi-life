# Admin panel guide

`apps/admin` is a React + TypeScript + Vite app.

## Modes
- **Demo** (no `.env`): data stays in this browser. A banner says so. Any email works and you choose the role, which is handy for checking what each role sees.
- **Supabase**: set `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`. Sign-in needs email, password and an authenticator code.

## Roles
| Role | Can see | Can change |
| --- | --- | --- |
| Super admin | everything | flags, plans, announcements, admins |
| Admin | overview, flags, plans, announcements, audit | flags, announcements |
| Support | overview, flags, announcements | nothing |
| Content editor | overview, announcements | announcements |
| Finance viewer | overview, plans | nothing |
| Analyst | overview, AI usage totals | nothing |

The panel hides what a role cannot use; the database enforces the same rules.

## Deploy to Cloudflare Pages
Build command `npm run build`, output folder `dist`, root `apps/admin`. Add the two `VITE_` variables in the Pages settings. `public/_headers` and `public/_redirects` are included. Restrict the Pages site with Cloudflare Access if possible.
