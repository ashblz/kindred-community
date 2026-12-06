# Kindred

Kindred is a peer-support website built with React, Vite, Supabase Auth/Postgres/Realtime, and GitHub Pages. It includes a first-entry support-intent choice, community discovery, short guide-reviewed membership requests, circle feeds, replies, reporting, and moderation.

## Supabase setup

1. Create a Supabase project.
2. In the Supabase SQL Editor, run every file in `supabase/migrations` in filename order: 001, 002, then 003.
3. Deploy the protected account-deletion Edge Function with `npx supabase functions deploy delete-account`. Keep JWT verification enabled. Supabase provides its server-side key to Edge Functions; never put a service-role/secret key in this repository or in a `VITE_` variable.
4. In Supabase Auth URL settings, allow `https://ashblz.github.io/kindred-community/` and your local development URL. Configure email confirmation and password policies.
5. After a guide signs up, the project owner can grant the guide role in the Supabase SQL Editor: `update public.profiles set role='guide' where id=(select id from auth.users where email='guide@example.com');`. Verify the person before granting this permission.

## GitHub Pages hosting

This repository publishes the built static site from the `docs` folder. In GitHub, open **Settings → Pages**, select **Deploy from a branch**, choose branch **master** and folder **/docs**, then save. The site address is `https://ashblz.github.io/kindred-community/`.

Before the first deployment, configure Supabase and create the two public build values in `.env.local` using `.env.example`. To rebuild for Pages, run `npm run build:pages`, then copy the contents of `dist` into `docs` and commit/push. The Pages site is static; its backend runs on Supabase.

## Develop locally

Copy `.env.example` to `.env.local`, fill in the Supabase URL and publishable key, then run `npm install` and `npm run dev`.

## Google Antigravity

Antigravity is a development environment, not a runtime service connection. Clone `https://github.com/ashblz/kindred-community` or open this folder there to continue editing the project.

## Safety and privacy

Kindred is peer support, not therapy or emergency response. Circle join answers are visible only to the member and trusted guides reviewing a request. The privacy page is starter information; adapt it to the operator, jurisdiction, hosting region, retention rules, and service providers before inviting people to share sensitive experiences.
