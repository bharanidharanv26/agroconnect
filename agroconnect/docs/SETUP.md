# AgroConnect Setup Guide (Phase 1)

This guide covers the current foundation. It uses free-tier Supabase and needs no paid services.

## 1. Requirements

- Flutter 3.50 or newer. On this machine: `D:\agro\.tools\flutter\bin\flutter`.
- Node.js 20 or newer (used only by the database verification tool).
- A Supabase account with an empty project (hosted, free tier).
- Supabase CLI through `npx supabase@latest` (requires Node.js).
- Optional: Docker Desktop for fully local Supabase. Docker was not installed on this machine, so local `supabase start` was not tested here.

## 2. Create the Supabase project

1. Sign in at [supabase.com](https://supabase.com) and create a project. Choose a region near India (for example Mumbai or Singapore).
2. Keep the database password safe.
3. Open **Project Settings → API** (or **Connect**) and copy:
   - **Project URL**
   - **Publishable key** (new projects) or **anon public key** (older projects)

Never copy the `service_role` key or a key starting with `sb_secret_` into the Flutter app.

## 3. Apply the database migrations

All schema changes are in `supabase/migrations/` and must run in filename order.

### Option A: Hosted project with the CLI

```bash
cd /d/agro/agroconnect
npx --yes supabase@latest login
npx --yes supabase@latest link --project-ref YOUR_PROJECT_REF
npx --yes supabase@latest db push
npx --yes supabase@latest migration list
```

`db push` applies these nine files once and records them in migration history:

| File | Contents |
|---|---|
| `20261218000001_foundation.sql` | Private schema, default privileges, `health_check` |
| `20261218000002_profiles_and_roles.sql` | Profiles, farmer/admin profiles, addresses, role helpers, signup trigger, `register_farmer` |
| `20261218000003_catalog.sql` | Categories, products, images, inventory, public visibility rules |
| `20261218000004_orders.sql` | Cart, orders, farmer orders, order items, status history, totals/state triggers |
| `20261218000005_delivery.sql` | Pincodes, farmer coverage, delivery partners, deliveries, partner access |
| `20261218000006_payments.sql` | Commission, platform settings, payments, refunds, payouts |
| `20261218000007_communications_admin.sql` | Reviews, notifications, support tickets, audit logs, rating views |
| `20261218000008_storage.sql` | Three storage buckets and folder-level object policies |
| `20261218000009_seed_reference_data.sql` | Reference categories, settings, commission, pincodes |

If the CLI cannot be used, you can paste the files into the Supabase SQL Editor in the same order. This works, but the CLI keeps proper migration history and is preferred.

### Option B: Local Supabase with Docker

```bash
cd /d/agro/agroconnect
npx --yes supabase@latest start
npx --yes supabase@latest db reset
```

`supabase start` prints the local API URL and local anon/publishable key. Use:

```json
{
  "SUPABASE_URL": "http://127.0.0.1:54321",
  "SUPABASE_ANON_KEY": "<local anon key from supabase start>",
  "APP_ENV": "development"
}
```

`db reset` runs all migrations. There is no demo seed file; reference data comes from migration 9.

## 4. Create the first administrator

Every new Auth user becomes a **customer** through the `handle_new_user` trigger. Metadata roles are ignored on purpose. Admin rights can only be granted by a trusted operator in the SQL Editor or with the service role.

1. In **Authentication → Users → Add user**, create an email/password user (enable "Auto Confirm User"). Do not use "Invite" if email delivery is not configured.
2. Run this in the SQL Editor, replacing the email:

```sql
update public.profiles
set role = 'admin'
where email = 'admin@example.com';

insert into public.admin_profiles (user_id, created_by)
select id, id from public.profiles where role = 'admin' and email = 'admin@example.com'
on conflict (user_id) do nothing;
```

Sign in with this account, then open `/admin`. The admin tabs cover farmer verification, orders, deliveries, users, pincodes, support, payments, and the audit log.

### Promoting a delivery partner account

Delivery partner accounts are created from the admin **Users** screen (Add delivery partner). The person must sign up first. A trusted operator can also promote an existing confirmed user with SQL:

```sql
update public.profiles
set role = 'delivery_partner'
where email = 'driver@example.com';
```

The `delivery_partners` row still needs to be inserted by an admin API session because the database trigger requires the profile role and RLS requires `private.is_admin()`.

## 5. Review the reference data

Migration 9 inserts:

- 12 product categories with English and Tamil names.
- Default commission of 5%.
- Public settings: `delivery_base_fee` (40), `free_delivery_threshold` (999), `cod_enabled` (true), `currency` (INR).
- Private settings: `default_low_stock_threshold` (5), `max_delivery_radius_km` (50).
- 11 Tamil Nadu pincodes (district headquarters) marked serviceable.

**These pincodes are a starting reference, not verified coverage.** Review and expand them before launch. Pincode coverage, fees, ETA, and COD eligibility are controlled by rows in `serviceable_pincodes`. Farmers must also add rows to `farmer_serviceable_pincodes` for checkout to allow delivery to a pincode (enforced from Phase 6).

No demo farmers, products, orders, or customers are inserted.

## 6. Configure and run the Flutter app

```bash
cd /d/agro/agroconnect
cp config/dev.example.json config/dev.json
# edit config/dev.json with your URL and publishable/anon key
flutter pub get
flutter run -d chrome --dart-define-from-file=config/dev.json
```

- Git ignores `config/dev.json`, `config/prod.json`, and `config/*.local.json`.
- The app uses `SUPABASE_URL` and `SUPABASE_ANON_KEY` as compile-time values (`--dart-define-from-file`). It does not use a `.env` file at runtime.
- `APP_ENV=production` marks a production config. Release deployment steps are completed in Phase 12.

### What you should see

- Without config: setup screen with "Supabase is not configured".
- With config and valid migrations: setup screen with "Connected to Supabase", "Schema version 1", and a "Check connection again" button.
- Invalid URL/key: "Backend connection failed" with the error text.
- Language menu switches between English and Tamil, and the choice is saved.

## 7. Verification

```bash
flutter analyze
flutter test
cd tools/db-verify && npm install && npm run verify
```

The database harness creates Supabase-like `auth` and `storage` stubs, applies all migrations, seeds users, and checks RLS and triggers. All 65 checks passed on 2026-12-19. It does not need a network connection or Supabase account.

After linking a hosted project, also verify manually:

1. Run `npx supabase db push`; it must finish without errors.
2. Sign up a user and confirm a `profiles` row is created with role `customer`.
3. Confirm `select public.health_check();` returns `status: ok` in the SQL Editor.
4. In **Storage**, confirm buckets `product-images`, `farmer-verification`, and `avatars` exist and are public/private as described in `docs/SECURITY.md`.
5. Run the app with `--dart-define-from-file=config/dev.json` and confirm the connected state.

## 8. Troubleshooting

| Problem | Check |
|---|---|
| "Supabase is not configured" | `config/dev.json` path is correct and passed with `--dart-define-from-file`; key does not start with `sb_secret_` and is not a placeholder. |
| Health check fails with function not found | Migrations were applied to the same project as `SUPABASE_URL`; run `migration list`. |
| `db push` says migration history mismatch | The database was changed outside migrations. On a fresh project, reset or repair history before pushing. Do not edit production data casually. |
| Signup does not create a profile | Confirm the `on_auth_user_created` trigger exists on `auth.users`; inspect migration 2. |
| Phone is empty after signup | The phone was invalid or already used by another profile; signup still succeeds with a null phone. Add it in profile settings later. |
| Storage upload denied | Path must start with `{farmer_id}/` for product images and verification files, or `{user_id}/` for avatars. RLS enforces the folder owner. |
| Admin still sees customer screens (Phase 2+) | The profile role was not updated, or the user must sign out and back in. |
| Android build fails | Android SDK/Java are not installed on this machine. Install Android Studio and accept the SDK licenses on the build machine. |
| iOS build fails | iOS builds need macOS and Xcode. |

## 9. Backup and recovery (pre-production)

- Hosted Supabase free tier includes database backups, but retention is limited. Before production, enable point-in-time recovery or a paid backup plan, or schedule `pg_dump` exports.
- Never test restore procedures on production data.
- Keep migration files in version control. The schema must always be reproducible from `supabase/migrations/`.
- Storage buckets are not covered by database backups. Add a scheduled object backup before production launch.

Deployment, monitoring, error logging, and production checklists will be completed in Phase 12.
