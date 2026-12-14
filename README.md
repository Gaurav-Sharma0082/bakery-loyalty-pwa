# Bakery Loyalty PWA — Mobile Number + Password (No OTP)

A GitHub Pages PWA frontend with Supabase Auth and Postgres for a single-branch bakery loyalty programme.

## Customer login design
- Customer enters **name + Indian mobile number + password** to register.
- Returning customer enters **mobile number + password**.
- No SMS OTP, email OTP, magic link, Twilio, or other SMS provider is used.
- The app internally maps the normalized mobile number to a deterministic synthetic email alias because Supabase's password sign-in API uses an email or phone identifier. The customer never sees this alias.
- Example alias format: `customer-919876543210@members.example.com`.
- The alias is not a real mailbox. Do not use it for email/password recovery. Password recovery must be owner-assisted until a verified recovery channel is added.
- Phone ownership is not verified by OTP. Staff should confirm the mobile number in person before treating it as trusted.

## Supabase Auth settings — match these exactly
In **Authentication → Sign In / Providers → Email**:
1. Enable Email provider: **ON**.
2. Confirm email / email confirmations: **OFF** (required for automatic self-registration with a synthetic alias).
3. Secure email change: may remain **ON**; this app does not expose email changes.
4. Secure password change: **ON** is recommended.
5. Require current password when updating: **ON** is recommended.
6. Minimum password length: **8**.
7. Password requirements: **No required characters** (or a stricter policy if desired; users must comply).
8. Enable magic links and email OTP: **OFF** (not used by this app).

In **Authentication → Sign In / Providers → Phone**:
- Enable Phone provider: **OFF**.
- No SMS provider credentials are needed.

Do not turn Email confirmations back ON unless the app is redesigned to collect and verify real email addresses. Do not configure Twilio for this login architecture.

## Database setup
### New Supabase project (empty database)
1. Open Supabase → SQL Editor → New query.
2. Run `supabase/schema.sql` once.

### Existing project where the earlier CRM schema was already installed
1. Do NOT run `schema.sql` again.
2. Run `supabase/migration-phone-password-no-sms.sql` once.

### Promote the first owner account
1. Deploy the PWA and register your own account using your own name, mobile and password.
2. Open Supabase → SQL Editor.
3. Open `supabase/bootstrap-owner.sql`, replace `+91XXXXXXXXXX` in both places with your exact normalized phone number, then run it.
4. Sign out and sign back in. Your profile should now have role `owner`.

New self-registrations are assigned the `customer` role automatically. To promote a trusted employee, run a similar SQL update with `role = 'staff'` and that employee's registered phone number. Never let a customer choose their own role.

## Frontend configuration
At the top of `app.js`, set:
- `SUPABASE_URL`: Project URL only, e.g. `https://project-ref.supabase.co` (no `/rest/v1/`).
- `SUPABASE_ANON_KEY`: Supabase Publishable key (`sb_publishable_...`).

Never put a Supabase Secret key or legacy `service_role` key in frontend code or GitHub.

## GitHub Pages deployment
1. Upload the contents of this project folder to the repository root (not the containing folder itself).
2. GitHub repository → Settings → Pages.
3. Select **Deploy from a branch**, branch `main`, folder `/(root)`, then Save.
4. Copy the published GitHub Pages URL.
5. Supabase → Authentication → URL Configuration: set Site URL to that URL and add it to Redirect URLs.
6. After updating files, commit changes and hard-refresh the site (`Ctrl+Shift+R`). The service worker cache is versioned; the new version below invalidates the old static cache.

## Loyalty rules
- Every eligible ₹500 of a single bill earns 1 stamp (`floor(eligible bill / 500)`). No remainder carry-forward.
- 10 stamps issue a ₹100 coupon.
- Coupon expiry: 7 days.
- Minimum redemption bill: ₹500.

## Important launch limitations
This is an MVP starter, not a fully audited production CRM. Before public launch, test RLS and every role, add a verified password recovery process, rate limiting/abuse controls, staff onboarding, audit logs, reversal/refund workflows, QR scanner, feedback UI, data export/deletion process, privacy notice and consent. Customer phone ownership is not proven by password-only registration. Never expose Supabase Secret/service-role keys.
