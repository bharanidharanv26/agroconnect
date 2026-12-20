# AgroConnect Architecture (Phase 1)

## 1. Goals

AgroConnect is a real marketplace, not a mock. Every screen added later must use Supabase for authentication and persistent data. Prices, stock, delivery fees, commissions, order totals, and payment status are decided on the server. Flutter displays and requests; it does not calculate trusted money totals.

Constraints that shaped the design:

- Farmers may have low technical knowledge, so the app shell must be simple and bilingual.
- Customers buy from several farmers in one cart, but each farmer must only see their own fulfilment order.
- Three business roles plus delivery partners need separate access.
- The launch market is Tamil Nadu, with a path to other Indian states.
- Development stays on free tiers. External paid services remain configurable.

## 2. Technology choices

| Layer | Choice | Reason |
|---|---|---|
| App | Flutter 3.50, Dart 3.14, Material 3 via `material_ui` | Single codebase for Android, iOS, and web. Flutter 3.50 moved Material widgets to the `material_ui` package; the project follows the current SDK template. |
| State | Flutter Riverpod 3 | Provider-based dependency injection, testable overrides, no `BuildContext` needed for business state. |
| Navigation | GoRouter 18 | Declarative routes, future role-based redirects and deep links for web. |
| Backend | Supabase (PostgreSQL, Auth, Storage, Realtime, Edge Functions) | Requested stack; free tier supports the MVP. |
| Local storage | SharedPreferences | Saves the chosen language. It is not used for cart or order data. |
| Testing | Flutter Test + PGlite SQL harness | Fast unit/widget checks and real PostgreSQL policy checks without Docker. |

`intl` provides INR formatting. No state-management framework, HTTP client, or UI kit is added beyond these.

## 3. Flutter structure

```
lib/
  main.dart                 load config + preferences, start Supabase, run app
  app.dart                  MaterialApp.router, theme, localisation, router
  core/
    config/                 AppConfig (compile-time values)
    localization/           English/Tamil strings, LocaleController
    router/                 appRouterProvider; routes added per phase
    services/               backend start-up status, health_check RPC
    theme/                  colours, spacing, radius, Material 3 theme
    utils/                  INR format, Indian phone/pincode validators
  shared/widgets/           brand and common widgets
  features/
    system_status/          Phase 1 setup screen
```

Future features use the same feature-first layout:

```
lib/features/<feature>/
  presentation/             screens and widgets
  application/ or providers/ state and controllers
  data/                     repositories and data sources
```

Planned feature folders: `authentication`, `customer`, `farmer`, `admin`, `products`, `categories`, `cart`, `checkout`, `orders`, `delivery`, `payments`, `notifications`, `reviews`.

Rules:

- Widgets never call `supabase.from(...)` directly. They call a repository through a provider.
- Money and stock rules live in PostgreSQL functions. The client sends only IDs and quantities.
- Role checks in the UI are for navigation only. RLS and database functions enforce access.
- Secrets are compile-time config in development. Production secrets live in Supabase Edge Function secrets, never in Flutter.

### Dependency injection

| Provider | Purpose |
|---|---|
| `sharedPreferencesProvider` | Overridden in `main()` and tests |
| `backendStatusProvider` | Real Supabase start-up result; defaults to not configured |
| `healthCheckProvider` | Function calling `health_check`; overridden in tests |
| `localeControllerProvider` | Selected language, persisted in SharedPreferences |
| `appRouterProvider` | GoRouter instance bound to backend status |

## 4. Backend structure

- **Public schema:** tables, views, and RPC functions reachable through the API. Every table has explicit grants and RLS.
- **Private schema:** helper and trigger functions. It is not exposed through the API. Execute rights are revoked from `PUBLIC` and granted only where a policy needs them.
- **Auth:** Supabase Auth handles credentials. `auth.users` owns identity; `public.profiles` carries app role and preferences.
- **PostgREST:** reads and simple writes allowed by RLS and grants. Complex workflows are `SECURITY DEFINER` RPCs that run in a transaction.
- **Storage:** three buckets with folder ownership rules. Paths use `{owner_id}/...`.

### Tables

| Group | Tables | Notes |
|---|---|---|
| People | `profiles`, `farmer_profiles`, `admin_profiles`, `customer_addresses`, `delivery_partners` | Roles: `customer`, `farmer`, `delivery_partner`, `admin`. Delivery partner is an account role so partners can authenticate; it is not a storefront role. |
| Catalog | `categories`, `products`, `product_images`, `product_inventory` | Stock lives in `product_inventory`, one row per product, created by trigger. Product search uses a generated `tsvector` column with a GIN index. |
| Shopping | `cart_items`, `orders`, `farmer_orders`, `order_items` | Parent order is for the customer. Each farmer gets one `farmer_orders` row with its own totals, delivery method, and address snapshot. |
| Delivery | `serviceable_pincodes`, `farmer_serviceable_pincodes`, `delivery_partners`, `deliveries`, `order_status_history` | Platform coverage is separate from each farmer's chosen coverage. |
| Money | `commission_settings`, `platform_settings`, `payments`, `refunds`, `farmer_payouts` | Clients have read-only access to payment records. |
| Communication | `reviews`, `notifications`, `support_tickets`, `audit_logs` | Reviews require a delivered or completed purchase. Admin changes are audited by triggers. |

### Useful views

- `public_farmers`: approved, active farms only; hides `user_id`, admin notes, and verifier identity.
- `product_ratings`, `farmer_ratings`: visible review aggregates only. Reviewer identity is not exposed.

## 5. Key business rules agreed in Phase 1

These rules are enforced by database checks and triggers now, and by RPCs in later phases.

### Roles

1. A new Auth user always becomes a `customer`. Roles in signup metadata are ignored.
2. `register_farmer(...)` lets an active customer enroll once. It changes the account role to `farmer` and creates a `farmer_profiles` row with status `pending`. Public products are hidden until an admin approves the farm.
3. Farmers cannot change their own verification fields. Only admins can approve or reject. RLS and a trigger both enforce this.
4. The first admin is created by a trusted operator in SQL. Admin API writes are audited.

### Money (INR, exact decimals)

All money uses `numeric(12,2)` (line totals `numeric(14,2)`). No floating point is used for financial storage or calculations.

- `line_total = round(unit_price * quantity, 2)`.
- Parent order: `grand_total = subtotal + delivery_charges + tax_total - discount_total`.
- Farmer order uses the same formula for its own items.
- Commission is a percentage of `subtotal - discount_total` for that farmer order.
- `commission_settings` allows one active default row (`category_id is null`) and one active row per category. Default is 5%.
- Farmer earnings:
  - Farmer delivery: `subtotal - discount_total - commission_amount + delivery_charges`.
  - Platform delivery: `subtotal - discount_total - commission_amount` (the platform keeps the delivery fee to pay the delivery partner/operations).
- Tax is stored separately. No tax rate is hardcoded in Phase 1; Phase 6 checkout will pass a server-side configured tax amount, defaulting to zero until tax rules are configured.
- Discounts are server-decided; the client never supplies a discount total.

These formulas are database `CHECK` constraints, so inconsistent totals cannot be inserted.

### Multi-farmer checkout (enforced fully in Phase 6)

1. Group cart items by farmer.
2. Lock and validate each product, farmer approval, stock, minimum/maximum quantity, pincode serviceability, and farmer coverage.
3. Recalculate all totals from database prices.
4. Create one parent `orders` row.
5. Create one `farmer_orders` row per farmer with address, customer contact, order number, and financial snapshots.
6. Create `order_items` with product name, unit, unit price, and line total snapshots.
7. Create one `deliveries` row for each platform-delivery farmer order.
8. Deduct stock transactionally.
9. Return the confirmed order summary.

`farmer_orders.order_number` and the composite foreign key keep each fulfilment order consistent with its parent. Farmers cannot select the parent `orders` table, so they cannot see other farmers' totals or items. They see their own farmer order, its items, its delivery, and their own status history rows.

### Order status flow

| Fulfilment method | Allowed flow |
|---|---|
| Farmer delivery | `pending → accepted → preparing → ready_for_delivery → out_for_delivery → delivered → completed` |
| Platform delivery | `pending → accepted → preparing → ready_for_pickup → out_for_delivery → delivered → completed` |

- Cancellation is allowed while `pending`, `accepted`, `preparing`, or after ready (with reason) before dispatch.
- `rejected` is only from `pending`. `failed` is only from `out_for_delivery`. Completed, rejected, cancelled, and failed are terminal.
- Delivery status flow: `awaiting_assignment → assigned → picked_up → out_for_delivery → delivered`, with `failed` and `cancelled` branches and reassignment from `failed` to `assigned`.
- Triggers set timestamp fields when status changes. Phase 7/8 RPCs will add actor-specific rules (who may perform which transition) and side effects such as notifications.

### Reviews

A review requires a `delivered` or `completed` farmer order that contains the product and belongs to the reviewer. One review per customer per product. Admins can hide reviews without deleting them.

## 6. Delivery and location model

- `serviceable_pincodes` is platform coverage: pincode, district, state, fee, ETA days, COD availability.
- `farmer_serviceable_pincodes` is each farmer's chosen coverage within platform-serviceable pincodes.
- Customers will see only delivery choices that pass both checks (Phase 6).
- `public_farmers` exposes district, taluk, village, city, and pincode for nearby-farmer discovery. Exact home addresses and phone numbers are not in that view.
- Live GPS tracking is not promised. Delivery status is event-based (assigned, picked up, out for delivery, delivered). Map/location sharing can be added later once a map provider and consent flow are configured.

## 7. Notifications

In-app notifications are stored in `notifications` and readable by the owner. Phase 1 triggers notify:

- Admins when a farmer registers.
- Farmers when verification is approved, rejected, or resubmitted.

Order, payment, delivery, and low-stock notifications are added with their workflows. Push (FCM) comes after in-app notifications are stable.

## 8. Storage layout

| Bucket | Public | Path | Who writes |
|---|---|---|---|
| `product-images` | Yes | `{farmer_id}/{product_id}/{uuid}.{ext}` | Owning farmer, admin |
| `farmer-verification` | No | `{farmer_id}/{uuid}.{ext}` | Owning farmer, admin reads all |
| `avatars` | Yes | `{user_id}/{uuid}.{ext}` | Account owner, admin |

Paths are enforced by RLS on `storage.objects` using `private.current_farmer_id()`, `auth.uid()`, and `private.is_admin()`.

## 9. Design system

- Fresh agricultural green `#2E7D32`, dark green `#1B5E20`, harvest amber `#E08A1E`.
- Warm neutral canvas `#F6F9F5`, white cards, soft green borders, rounded 20–28 px cards.
- Material 3 components, 48 px minimum touch targets, clear headings, no decorative animations beyond progress indicators.
- English and Tamil strings are defined in `AppLocalizations`. Tamil is used for all Phase 1 screen text, including errors and setup guidance.

## 10. Testing strategy

- **Unit tests:** config parsing, phone/pincode validation, INR formatting, localisation fallback.
- **Widget tests:** each backend state, language switch and persistence, retry recovery, narrow phone layout, wide two-column layout.
- **Database harness:** migrations applied to embedded PostgreSQL; 65 checks for schema, totals, status transitions, RLS isolation, privilege escalation, audit logs, notifications, and storage folders.
- **Not yet automated:** real hosted Supabase calls, real Flutter web browser interaction, payment sandbox flows. These come when credentials exist or in later phases.

## 11. Phase 1 decisions that need approval

1. Project location `D:\agro\agroconnect` (because the stated existing path did not exist).
2. Five-role enum: customer, farmer, delivery partner, admin; delivery partner is a login role, while customers and farmers remain the two marketplace sides.
3. Farmer earnings include delivery charges only for farmer delivery.
4. Public product visibility requires an approved, active farmer, an active category, and an active/available product. Stock zero does not hide a product; the UI should show "Out of stock".
5. Commission default is 5% and stored as a dated configuration row.
6. Reviews are limited to one per product per customer and require a delivered/completed purchase.
7. No demo catalog data in production migrations.
