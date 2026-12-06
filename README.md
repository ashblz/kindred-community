# Kindred

Peer-support communities for sharing life skills, perspective, and small next steps. Built with React, Vite, Supabase Auth/Postgres/Realtime, a Vercel serverless account-deletion endpoint, and Vercel hosting.

## Connect Supabase

1. Create a Supabase project.
2. In its SQL Editor, run all files in `supabase/migrations` in filename order: 001, 002, then 003.
3. Copy `.env.example` to `.env.local`. Set the Vite URL and publishable key from Supabase Project Settings → API Keys. Set `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, and `SUPABASE_SERVICE_ROLE_KEY` for the server endpoint. Never commit `.env.local`; never expose the service-role key in a `VITE_` variable.
4. In Supabase Auth URL settings, set your local and Vercel site URLs and allowed redirects. Choose email confirmation and password policies.
5. The first guide/admin must be assigned by the project owner in the Supabase SQL editor after signup, for example: `update public.profiles set role='guide' where id=(select id from auth.users where email='guide@example.com');`. Verify the person and their responsibilities before granting this role.

## Run locally

`npm install`

`npm run dev`

Set the values in `.env.local` first. The account-deletion function also needs the server-only variables above.

## Deploy to Vercel

Import the GitHub repository into Vercel with the Vite preset. Set `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY` for Preview and Production. Also set `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, and `SUPABASE_SERVICE_ROLE_KEY` as server environment variables for the account-deletion function. Redeploy after adding variables. Configure the matching Vercel URL in Supabase Auth settings.

## MVP features

Email/password accounts, profiles, community discovery and membership, circle-only posts and replies, support reactions, a brief support-intent onboarding, private circle join requests with guide approval, private guide requests and reports, a guide queue, Realtime updates, reflection resources, safety guidance, and account deletion. The database also defines events and RSVPs; event scheduling UI, direct messages, and professional verification are not included yet.

Kindred is peer support, not therapy, emergency response, or a promise of recovery. Before inviting members to share sensitive experiences, the operator must configure the services, publish applicable privacy/terms notices, staff guide coverage, verify any professional roles, and define escalation and retention procedures. `public/privacy.html` is starter privacy information and needs adaptation to the operator, jurisdiction, and chosen vendors before launch.

## Google Antigravity

Antigravity is a development environment, not a runtime service connection. Open its IDE and clone `https://github.com/ashblz/kindred-community` or open this local folder to edit the app. The app itself runs on Vercel and uses Supabase for accounts and data.

