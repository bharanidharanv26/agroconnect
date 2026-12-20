# AgroConnect Security Model (Phase 1)

Security is enforced in PostgreSQL and Storage, not only in Flutter screens. This document describes what is implemented, how it was tested, and what remains for later phases.

## 1. Principles

1. **Deny by default.** RLS is enabled on every table. Tables have explicit grants; most tables give `anon` no access at all.
2. **Server decides money and state.** Clients never write trusted totals, commissions, payment status, verification status, or stock deductions directly.
3. **Roles are data, not metadata.** Signup metadata cannot assign admin or farmer. New accounts are customers.
4. **Private helpers are not API endpoints.** Internal functions live in the `private` schema, are not exposed by PostgREST, and have execute revoked from `PUBLIC`, `anon`, and `authenticated` unless a policy needs them.
5. **Least privilege for storage.** Buckets use folder ownership based on the authenticated user or farmer record, with file type and size limits.

## 2. Secret handling

| Secret | Where it may live | Where it must never live |
|---|---|---|
| Supabase project URL | `config/dev.json`, CI/build variables | — |
| Publishable or legacy anon key | `config/dev.json`, CI/build variables | — |
| `service_role` / `sb_secret_...` key | Supabase Edge Function secrets, trusted server only | Flutter code, web bundles, Git, `config/dev.json` |
| Payment gateway key secret / webhook secret | Edge Function secrets or payment provider dashboard | Flutter, database rows, Git |
| Database password | Password manager / Supabase dashboard | Repository |

`AppConfig.isSupabaseConfigured` rejects empty keys, placeholders, and keys starting with `sb_secret_`. This is a safety net, not the main control; never distribute the service-role key to clients.

`.gitignore` excludes `config/dev.json`, `config/prod.json`, `config/*.local.json`, `.env*` (except examples), Supabase CLI temporary files, and `node_modules`.

## 3. Role and access matrix

Legend: **Own** = only rows belonging to the caller; **Related** = rows connected to the caller's order or delivery; **Admin** = `private.is_admin()`; `—` = denied.

### Identity and addresses

| Table | anon | customer | farmer | delivery partner | admin |
|---|---|---|---|---|---|
| `profiles` | — | select/update own; cannot change role, email, or active flag | select/update own; cannot change role | select/update own | select/update all; audited |
| `farmer_profiles` | — (use `public_farmers` view) | — | select/update own business fields; verification fields locked | — | select/update all; audited |
| `public_farmers` (view) | select approved active only | select approved active only | select approved active only | select approved active only | same view |
| `admin_profiles` | — | — | — | — | all |
| `customer_addresses` | — | all own rows | select existing own only (role check blocks writes) | — | all; audited |
| `delivery_partners` | — | — | — | select own row | all; audited |

Notes:

- `profiles.role`, `is_active`, and `email` are protected by the `profiles_protect_fields` trigger for non-admins. RLS prevents users from updating rows that are not theirs.
- `farmer_profiles.verification_status`, `verification_note`, `verified_at`, and `verified_by` are protected by a trigger even if a farmer targets their own row.
- `public_farmers` runs with the view owner's rights and exposes only business details for approved, active farms. It excludes `user_id`, `verification_note`, `verified_by`, and contact details.
- Admin changes made through the authenticated API on identity, catalog, coverage, delivery partner, commission, settings, review, notification, and ticket tables are written to `audit_logs` by the `audit_admin_changes` trigger.

### Catalog

| Table | anon | customer | farmer | admin |
|---|---|---|---|---|
| `categories` | select active | select active | select active | all; audited |
| `products` | select public only | select public only | select own (any status); insert/update/delete own | all; audited |
| `product_images` | select images of public products | select images of public products | select/insert/update/delete own products | all; audited |
| `product_inventory` | select stock of public products | select stock of public products | select/update own products | all; audited |

Public product visibility requires: `products.is_active`, `products.is_available`, active category, and an approved active farmer.

### Shopping and orders

| Table | anon | customer | farmer | delivery partner | admin |
|---|---|---|---|---|---|
| `cart_items` | — | select/insert/update/delete own; only public products; only role `customer` | — (role check; no own rows) | — | — (no access policy) |
| `orders` | — | select own | — (no access; prevents seeing other farmers' totals) | — | select all; audited actions use backend |
| `farmer_orders` | — | select related to own orders | select/update own; financial, address, and method fields locked by trigger | select assigned only | select/update all; audited |
| `order_items` | — | select items of own orders | select items of own farmer orders only | select items of assigned delivery only | select all |
| `order_status_history` | — | select own order history | select own farmer-order rows and parent-level rows for orders they participate in | select assigned farmer-order rows | select all |

- No client role has `INSERT`, `UPDATE`, or `DELETE` privilege on `orders`, `order_items`, or `order_status_history`. They are created and changed by security-definer RPCs or the service role.
- Farmers cannot read the parent order, so a multi-farmer order does not leak another farmer's items or total.
- `farmer_orders` status changes must follow the transition trigger. Totals and commission fields cannot be changed directly by clients or by admin API sessions; trusted backend functions run with elevated rights.
- Order datasource uses `service_role` only in Edge Functions, never in Flutter.

### Delivery

| Table | anon | customer | farmer | delivery partner | admin |
|---|---|---|---|---|---|
| `serviceable_pincodes` | select serviceable | select serviceable | select serviceable | select serviceable | all; audited |
| `farmer_serviceable_pincodes` | select approved farmers' coverage | same | select/insert/delete own; must be platform-serviceable | same as public | all; audited |
| `deliveries` | — | select for own orders | select for own farmer orders | select/update assigned only; cannot change assignment, address, or fee | all; audited |

Delivery status must follow `awaiting_assignment → assigned → picked_up → out_for_delivery → delivered` (with failure/cancel branches). Assigned partners cannot reassign a delivery or skip steps.

### Payments and settings

| Table | anon | customer | farmer | delivery partner | admin |
|---|---|---|---|---|---|
| `commission_settings` | — | — | select active | — | all; audited |
| `platform_settings` | select public keys | select public keys | select public keys | select public keys | all; audited |
| `payments` | — | select own | — | — | select all |
| `refunds` | — | select own order refunds | select own farmer-order refunds | — | select all |
| `farmer_payouts` | — | — | select own payouts | — | select all |

Clients have no write access to payments, refunds, or payouts. Razorpay/Cashfree order creation, signature verification, and webhook handling will run in Edge Functions with the service role (Phase 9). An order must never become paid only because a Flutter callback said so.

### Communication and audit

| Table | anon | customer | farmer | delivery partner | admin |
|---|---|---|---|---|---|
| `reviews` | select visible reviews on public products | select visible/own; insert only for delivered/completed purchase; update/delete own | select visible reviews for own products | select visible public reviews | all; audited |
| `product_ratings`, `farmer_ratings` (views) | select aggregates | select aggregates | select aggregates | select aggregates | select aggregates |
| `notifications` | — | select/update read flag/delete own | select/update read flag/delete own | select/update read flag/delete own | select/insert/update/delete all; audited |
| `support_tickets` | — | select/insert own; edit own content; status fields locked | same for own tickets | same for own tickets | all; audited |
| `audit_logs` | — | — | — | — | select only |

- Review customer and product cannot be changed after insert. A non-admin cannot edit a notification's title, body, type, data, or owner; only `is_read`.
- Non-admin ticket owners cannot change status, assignee, resolution, or resolved time.
- `audit_logs` has no update/delete policies. Admin API writes can only read them.

## 4. Storage policies

| Bucket | Public read | Insert/update/delete |
|---|---|---|
| `product-images` | Yes | Farmer whose `current_farmer_id()` matches the first path folder; admin can manage all |
| `farmer-verification` | No | Farmer matching own folder; admin can read/write all |
| `avatars` | Yes | Any authenticated user matching first folder to `auth.uid()`; admin can manage all |

Limits: product images 5 MB (JPEG, PNG, WebP), verification files 10 MB (JPEG, PNG, WebP, PDF), avatars 2 MB (JPEG, PNG, WebP).

## 5. Database function security

- All helper and trigger functions use `SET search_path = ''` and schema-qualified names to prevent search-path hijacking.
- Security-definer helpers are owned by `postgres`. Execute is granted only to roles that need them in RLS policies.
- Mutating internal functions (`handle_new_user`, `notify_farmer_verification`, `audit_admin_changes`, `log_audit`, trigger helpers) are not executable by `anon` or `authenticated`.
- `register_farmer` is callable only by `authenticated`. It checks `auth.uid()`, active account, current role `customer`, duplicate profile, and input constraints.
- Trigger functions that inspect `current_user` to decide whether to protect fields are intentionally `SECURITY INVOKER` (the default), so `current_user` is the real caller. Trigger functions that must write protected tables are `SECURITY DEFINER` and check `auth.uid()` / `private.is_admin()` instead.
- Views that aggregate reviews or expose approved farmers run with owner rights so base-table RLS stays narrow. They are marked `security_barrier` and grant only `SELECT` on safe columns.

## 6. What the automated checks cover

`tools/db-verify/verify.mjs` applies the migrations to embedded PostgreSQL and runs 65 checks, including:

- Signup metadata cannot grant admin.
- Customer can register as farmer once; admin cannot misuse the RPC.
- Farmer cannot approve their own profile.
- Customers see only their own profiles and addresses.
- Customer cannot read another customer's cart, order, payment, notification, or ticket edits.
- Farmer cannot update another farmer's product or order.
- Farmer sees only their own farmer order and items, not the parent order or other farmers' items.
- Farmer cannot edit totals; invalid status jumps are rejected.
- Delivery partner sees only assigned deliveries and items; cannot reassign or skip steps.
- Review insert fails before delivery and succeeds after delivery; duplicates are rejected.
- Audit log is written for admin category update and hidden from non-admins.
- Storage folder ownership and private verification access behave as designed.
- Anonymous access to profiles is denied.

## 7. Limitations and remaining security work

- **No live Supabase project was tested.** No credentials were provided. Re-run RLS checks against the hosted project after linking it.
- **No rate limiting yet.** Auth rate limits and API abuse controls are configured in Supabase and added in Edge Functions later.
- **No payment verification yet.** Phase 9 must verify Razorpay/Cashfree signatures server-side and process webhooks idempotently.
- **Inventory operations.** Phase 4/6 will move stock changes into RPCs with row locks and ledger-style adjustments so concurrent checkouts cannot oversell. Direct RLS update is limited to the owning farmer for now.
- **Admin direct-write audit.** Triggers audit admin changes made through the authenticated API. SQL Editor/service-role operations are trusted operator actions and are not attributed to an app user.
- **Order status side effects.** Phase 7/8 will add actor-specific transition rules (farmer vs delivery partner vs admin), parent order status roll-ups, refund hooks, and notifications.
- **PII in address snapshots.** Farmer orders and deliveries intentionally store the delivery address and phone snapshot so fulfilment can work without broad address access. Access is limited to the customer, the fulfilling farmer, the assigned delivery partner, and admins.
- **CSP and web hardening.** Configure headers and HTTPS hosting in Phase 12.
- **Backups.** Configure production backups and storage object backups before launch; see `docs/SETUP.md`.
