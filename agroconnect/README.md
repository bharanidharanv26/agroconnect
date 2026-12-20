# AgroConnect

**Farm Fresh. Direct to You.**

AgroConnect is an agricultural e-commerce marketplace that connects farmers in Tamil Nadu directly with customers. Farmers publish fresh produce. Customers compare, order, pay online or choose Cash on Delivery, and receive their purchases.

The app covers the full marketplace flow for all four roles: customers shop and check out, farmers manage products and orders, delivery partners update deliveries, and admins verify farms and assign deliveries. Cash on Delivery is the working payment method. Online payments are not enabled yet.

## Important note about the existing project

The brief referred to an existing project at `D:\agroconnect`. That folder did not exist, and `D:\agro` was empty. No existing code was available to preserve. The project was created new at:

```
D:\agro\agroconnect
```

A project-local Flutter SDK (stable 3.50.3, Dart 3.14.3) is installed at `D:\agro\.tools\flutter`. It is outside the app repository and must not be committed.

## What the app does

- Flutter project for Android, iOS, and web using Material 3, Riverpod 3, and GoRouter 18.
- English and Tamil interface strings. Tamil translations are written naturally and saved across sessions.
- **Customer:** search and category filters, product details and reviews, cart, address book, Cash on Delivery checkout, order list and order detail, cancel and confirm receipt, support tickets, notifications.
- **Farmer:** farm registration, verification status and document upload, delivery area (pincode) switch, product add/edit with photo, stock and low-stock alert, order accept/reject/prepare/ready/dispatch/deliver flow.
- **Delivery partner:** assigned delivery list, pickup and delivery addresses, pickup/out-for-delivery/delivered steps, failure report.
- **Admin:** dashboard counts, farmer verification with document preview, all orders, delivery assignment, user and role list, delivery partner creation, serviceable pincode management, support tickets, payment and payout records, audit log.
- Real Supabase readiness check through the `health_check` database function. No fake success state is shown.
- Supabase migrations for **26 tables**, enums, constraints, indexes, triggers, RLS policies, RPC helpers, and 3 storage buckets.
- Server-side totals, stock, commission, and status rules in the `place_order`, `update_farmer_order_status`, `update_delivery_status`, and `cancel_order` functions.
- Database verification harness that applies every migration to embedded PostgreSQL and runs **65 access and integrity checks**.
- **20 Flutter tests** covering config, validators, INR formatting, localisation, widget states, retry, and responsive layouts.

### Not built yet

- Online payments (Razorpay/Cashfree), webhooks, and automatic refunds. Checkout offers Cash on Delivery only.
- Push notifications (FCM), maps, and a separate delivery partner app.
- Branded launcher icons (the in-app logo is implemented; platform launcher icons are still Flutter defaults).

## Repository layout

```
agroconnect/
├─ lib/
│  ├─ main.dart                         App start and dependency wiring
│  ├─ app.dart                          MaterialApp.router
│  ├─ core/
│  │  ├─ config/                        Build-time configuration
│  │  ├─ localization/                  English/Tamil strings and locale controller
│  │  ├─ router/                        GoRouter routes
│  │  ├─ services/                      Supabase start-up and health check
│  │  ├─ theme/                         Colours, spacing, Material 3 theme
│  │  └─ utils/                         INR format, Indian phone/pincode validators
│  ├─ shared/widgets/                   Reusable brand widgets
│  └─ features/system_status/           Phase 1 setup/status screen
├─ supabase/
│  ├─ config.jsonc                      Supabase CLI project config
│  └─ migrations/                       9 ordered SQL migrations
├─ tools/db-verify/                     Embedded PostgreSQL migration + RLS checks
├─ config/                              Example app config files (real files ignored)
├─ docs/                                Setup, architecture, and security notes
├─ test/                                Unit and widget tests
├─ android/  ios/  web/                 Platform projects
└─ pubspec.yaml
```

## Quick start

### 1. Use the local Flutter SDK

Git Bash:

```bash
export PATH="/d/agro/.tools/flutter/bin:$PATH"
cd /d/agro/agroconnect
flutter pub get
```

PowerShell:

```powershell
$env:Path = "D:\agro\.tools\flutter\bin;$env:Path"
Set-Location D:\agro\agroconnect
flutter pub get
```

If you install Flutter elsewhere, use that SDK and Flutter 3.50 or newer.

### 2. Configure Supabase

```bash
cp config/dev.example.json config/dev.json
```

Edit `config/dev.json`:

```json
{
  "SUPABASE_URL": "https://YOUR_PROJECT_REF.supabase.co",
  "SUPABASE_ANON_KEY": "YOUR_PUBLISHABLE_OR_ANON_KEY",
  "APP_ENV": "development"
}
```

- Use the **Project URL** and the **publishable key** (or legacy anon key) from the Supabase dashboard.
- Never put the `service_role` or `sb_secret_...` key in this file or in the app.
- Real config files are ignored by Git. Only `*.example.json` is tracked.

Apply the database migrations next. See [docs/SETUP.md](docs/SETUP.md) for hosted and local Supabase steps.

### 3. Run the app

```bash
flutter run -d chrome --dart-define-from-file=config/dev.json
```

Without a config file the app still runs and shows the "Supabase is not configured" screen. It does not invent a connected state.

Chrome is installed on this machine. Android Studio / Android SDK and Java were not found, and iOS builds need macOS with Xcode. Web checks can run here now.

## Verification commands

```bash
cd /d/agro/agroconnect
flutter analyze
flutter test
flutter build web

cd tools/db-verify
npm install
npm run verify
```

Current results (verified on 2026-12-20):

| Check | Result |
|---|---|
| `flutter analyze` | No errors or warnings (5 style hints) |
| `flutter test` | 20 tests passed |
| `npm run verify` | 65 checks passed, 0 failed |
| `flutter build web --release` | Built the release web app in `build/web` successfully |

The database harness uses PGlite (embedded PostgreSQL) with small Supabase auth/storage stubs. It validates migration syntax, constraints, triggers, RLS policies, role escalation, cross-farmer isolation, delivery access, review rules, audit logging, and storage folder rules. It does **not** replace a check against your hosted Supabase project, because no project credentials were supplied and Docker is not installed for `supabase start`.

## Environment variables

| Name | Used by | Notes |
|---|---|---|
| `SUPABASE_URL` | Flutter app | Project URL, for example `https://abc.supabase.co` |
| `SUPABASE_ANON_KEY` | Flutter app | Publishable/anon key only. Passed to Supabase as `publishableKey`. |
| `APP_ENV` | Flutter app | `development` or `production` |

Payments, SMS, maps, and push notification credentials are not needed in Phase 1 and are not stored yet. Add them only through Edge Function secrets and documented config in later phases.

## Database overview

26 tables in `public`:

- **People:** `profiles`, `farmer_profiles`, `admin_profiles`, `customer_addresses`, `delivery_partners`
- **Catalog:** `categories`, `products`, `product_images`, `product_inventory`
- **Shopping:** `cart_items`, `orders`, `farmer_orders`, `order_items`
- **Delivery:** `serviceable_pincodes`, `farmer_serviceable_pincodes`, `deliveries`, `order_status_history`
- **Money:** `commission_settings`, `platform_settings`, `payments`, `refunds`, `farmer_payouts`
- **Communication and control:** `reviews`, `notifications`, `support_tickets`, `audit_logs`

Storage buckets: `product-images` (public read), `farmer-verification` (private), `avatars` (public read, owner-only writes).

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and [docs/SECURITY.md](docs/SECURITY.md) for design decisions.

## Phase plan

| Phase | Scope | Status |
|---|---|---|
| 1 | Inspection, Flutter foundation, Supabase schema, RLS, storage, seed, verification | Complete |
| 2 | Authentication and role management | Built |
| 3 | Farmer registration and admin verification | Built |
| 4 | Product management and inventory | Built |
| 5 | Customer marketplace and search | Built |
| 6 | Persistent cart and multi-farmer checkout | Built (Cash on Delivery) |
| 7 | Order and farmer order management | Built |
| 8 | Delivery management | Built |
| 9 | Payments, refunds, payouts | COD, payment records, manual payouts built; online gateway pending |
| 10 | Admin dashboard | Built |
| 11 | Notifications and reviews UI | Built (in-app; push pending) |
| 12 | Testing, security hardening, deployment | Pending |

To use the admin screens, promote your account with the SQL in [docs/SETUP.md](docs/SETUP.md#4-create-the-first-administrator). Delivery partners are added from the admin **Users** screen.

## Documentation

- [docs/SETUP.md](docs/SETUP.md) — Supabase setup, migrations, first admin, running the app, troubleshooting
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — folder structure, data model, decisions, business rules
- [docs/SECURITY.md](docs/SECURITY.md) — RLS model, access matrix, secrets, verification scope
