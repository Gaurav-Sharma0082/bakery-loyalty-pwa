# Bakery Loyalty PWA

GitHub Pages frontend + Supabase database/auth for a single-branch bakery loyalty programme.

## Business rules
- Every eligible ₹500 of a single bill earns 1 stamp (`floor(bill / 500)`). No remainder carry-forward.
- 10 stamps issue a ₹100 coupon.
- Coupon expires after 7 days.
- Minimum redemption bill is ₹500.
- Customer sign-in uses Supabase phone OTP; customer profile is created from the OTP user's `full_name` metadata.

## 1. Create Supabase project
1. Create a project at https://supabase.com.
2. Open SQL Editor and run `supabase/schema.sql`.
3. In Authentication > Providers, enable Phone and configure an SMS provider. Supabase phone OTP requires a configured SMS provider; provider fees/limits may apply.
4. In Authentication > URL Configuration, add your GitHub Pages URL to Site URL and Redirect URLs.
5. Copy Project URL and anon/public key from Project Settings > API.
6. Paste them into `SUPABASE_URL` and `SUPABASE_ANON_KEY` at the top of `app.js`. Never use the `service_role` key in browser code.

## 2. Create owner and staff accounts
1. Register/sign in using the app phone form after deploying it.
2. In Supabase SQL Editor, promote your own profile:
   `update public.profiles set role='owner' where phone='+91XXXXXXXXXX';`
3. Register each staff member using the app, then:
   `update public.profiles set role='staff' where phone='+91XXXXXXXXXX';`
4. Sign out and sign in again so the role is refreshed in the app.

## 3. Deploy on GitHub Pages
1. Create a **public** GitHub repository (GitHub Pages is free for public repositories on GitHub Free).
2. Upload all files and folders from this project to the repository root.
3. Open Settings > Pages.
4. Under Build and deployment, choose Deploy from a branch, branch `main`, folder `/ (root)`; Save.
5. Wait for GitHub Pages to publish the site. Add the published URL to Supabase Auth URL Configuration.

## 4. Current implementation scope
- Phone OTP sign-in and customer profile bootstrap.
- Customer loyalty card, reward list and purchase history views.
- Staff customer lookup, purchase recording and coupon redemption via database RPC functions.
- Owner customer directory and basic counts.
- Installable PWA shell and static asset caching.

## Important launch limitations
This is a starter MVP, not yet a complete production CRM. Before real customer use, complete and test: profile bootstrap for existing auth users, owner/staff provisioning through a trusted admin path, robust OTP abuse controls, audit logs, transaction reversal/refund handling, reward settings UI, feedback submission UI, QR token generation/scanning, data export/deletion workflows, privacy notice/consent, and mobile/browser security testing. The current staff lookup uses exact phone number rather than camera QR scanning. The owner directory is intentionally basic. Do not expose service-role keys in `app.js`.

The app does not store stamp or coupon transactions offline. The backend database is the source of truth.
