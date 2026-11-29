# HIPO Chart — JJAASS Water Market System

A **HIPO (Hierarchy plus Input–Process–Output) Chart** documents the modular architecture of the **JJAASS Water Market** system (`mobile_app`, `admin_panel`, and `supabase`):
1. **Hierarchy Chart (VTOC — Visual Table of Contents):** Top-down breakdown of all system modules.
2. **IPO Charts (Input – Process – Output):** Detailed data inputs, processing logic, and outputs for each module.

---

## 1. Visual Table of Contents (VTOC / Hierarchy Chart)

```mermaid
flowchart TD
    S0["0.0 JJAASS Water Market System"]

    S0 --> M1["1.0 Authentication & Security"]
    S0 --> M2["2.0 Customer Module (Mobile App)"]
    S0 --> M3["3.0 Driver Module (Mobile App)"]
    S0 --> M4["4.0 Admin Console (Web Panel)"]

    M1 --> M1_1["1.1 Login, Lockout & Role Routing"]
    M1 --> M1_2["1.2 Google reCAPTCHA v2 Verification"]
    M1 --> M1_3["1.3 Gmail Verification & OAuth"]

    M2 --> M2_1["2.1 Water Ordering & GPS Pinning"]
    M2 --> M2_2["2.2 GCash (Xendit) & COD Checkout"]
    M2 --> M2_3["2.3 Live Delivery Map & Tracking"]
    M2 --> M2_4["2.4 Defect Claims & Free Swaps"]
    M2 --> M2_5["2.5 Permits, APK QR & AquaBot AI"]

    M3 --> M3_1["3.1 Job Queue & Acceptance"]
    M3 --> M3_2["3.2 GPS Route & Delivery Updates"]
    M3 --> M3_3["3.3 Gallon Returns & COD Collection"]
    M3 --> M3_4["3.4 Chat, APK QR & AquaBot AI"]

    M4 --> M4_1["4.1 Overview & Order Dispatch"]
    M4 --> M4_2["4.2 Defect & Swap Claim Review"]
    M4 --> M4_3["4.3 Inventory & 10,000L Reservoir"]
    M4 --> M4_4["4.4 Live Fleet Map & Payments"]
    M4 --> M4_5["4.5 Reports, Users, Settings & AquaBot AI"]
```

---

## 2. Detailed IPO (Input – Process – Output) Charts

### Module 1.0 — Authentication & Security
*Implemented in `login_screen.dart`, `register_screen.dart`, `auth_provider.dart`, `auth_repository.dart`, `verify-recaptcha/index.ts`, and `supabase_security_hardening.sql`.*

| Sub-Module                               | Input                                                                        | Process                                                                                                                                                                                                                                      | Output                                                                                           |
| :--------------------------------------- | :--------------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | :----------------------------------------------------------------------------------------------- |
| **1.1 Login, Lockout & Role Routing**    | Email, password                                                              | Check account lockout via `check_login_lockout` RPC; authenticate via Supabase Auth; record failures via `record_failed_login` or reset via `reset_login_attempts`; read `role` from `public.profiles`; block `admin` logins on `mobile_app` | Authenticated session routed to Customer, Driver, or Admin dashboard; or lockout countdown timer |
| **1.2 Google reCAPTCHA v2 Verification** | User checkbox/image challenge response token (`_recaptchaToken`)             | Render reCAPTCHA v2 directly on Web DOM (`recaptcha_widget_web.dart`) or Android popup dialog (`recaptcha_widget_mobile.dart`); invoke `verify-recaptcha` Edge Function against Google `siteverify` using `RECAPTCHA_SECRET_KEY`             | `{ success: true }` allowing login to proceed, or widget reset + error prompt                    |
| **1.3 Gmail Verification & OAuth**       | Registration form (`name`, `@gmail.com`, `password`) or Google OAuth sign-in | Enforce `@gmail.com` verification via `handle_new_auth_user()` trigger (forces new signups to `customer` role); handle deep-link session completion                                                                                          | Verified `public.profiles` record with `customer` role                                           |

---

### Module 2.0 — Customer Module (`mobile_app`)
*Implemented in `customer_dashboard.dart`, `payment_service.dart`, `gcash_payment_modal.dart`, and `ai_support_service.dart`.*

| Sub-Module | Input | Process | Output |
| :--- | :--- | :--- | :--- |
| **2.1 Water Ordering & GPS Pinning** | Jug type (`5-Gallon Slim` / `Round`), order type (`Refill ₱30` / `Set A ₱230`), quantity, house GPS coordinates | Validate order fields; compute subtotal and delivery fee; bind customer profile and pinned coordinates | Prepared order payload ready for checkout |
| **2.2 GCash (Xendit) & COD Checkout** | Order ID, amount (PHP), selected payment method (`GCash` or `COD`) | If `GCash`, invoke `xendit-checkout` Edge Function (`PH_GCASH` E-Wallet charge primary, `GCASH` Invoice fallback) and poll `check_status`; if `COD`, mark payment pending; insert into `orders` | Confirmed order in Supabase `orders`, Xendit checkout redirect/status, order confirmation |
| **2.3 Live Delivery Map & Tracking** | `orders` & `driver_locations` realtime streams | Subscribe to assigned driver's GPS updates and order status (`Pending` → `Assigned` → `Out for Delivery` → `Delivered` → `Completed`) | Live map marker updates and real-time order status timeline |
| **2.4 Defect Claims & Free Swaps** | Order ID, defect reason, Camera/Gallery photo | Upload photo evidence to Supabase Storage; insert claim into `defect_claims`; redeem approved free swap credits on eligible refill orders | Submitted claim status (`Pending` / `Approved` / `Declined`) and redeemed swap gallon |
| **2.5 Permits, APK QR & AquaBot AI** | Permit view tap, APK QR view, or support question | Load uploaded station compliance permits; render live-updating APK download QR card; route customer-scoped query (`isAdmin: false, isDriver: false`) to `aquabot-chat` Edge Function | Station permit viewer, scannable APK QR, plain-text customer-scoped AI reply |

---

### Module 3.0 — Driver Module (`mobile_app`)
*Implemented in `driver_dashboard.dart`, `google_map_widget.dart`, and `ai_support_service.dart`.*

| Sub-Module | Input | Process | Output |
| :--- | :--- | :--- | :--- |
| **3.1 Job Queue & Acceptance** | Pending/dispatched `orders` stream, driver tap (`Accept` / `Accept All`) | Filter unassigned or assigned driver jobs; claim selected orders for current driver ID | Active driver delivery queue |
| **3.2 GPS Route & Delivery Updates** | Driver device GPS coordinates, status button tap | Stream coordinates to `driver_locations`; compute multi-stop route order; update `orders.order_status` | Updated live driver location on Admin/Customer maps and order status progress |
| **3.3 Gallon Returns & COD Collection** | Returned Slim/Round jug count, COD cash collection confirmation | Log returned borrowed gallons; mark COD orders as `Delivered & Paid` in `orders` | Updated borrowed gallon records and payment verification status |
| **3.4 Chat, APK QR & AquaBot AI** | Chat text, APK QR view, or driver support question | Send/receive messages in `chat_messages` with Customer or Admin; route driver-scoped query (`isDriver: true, isAdmin: false`) to `aquabot-chat` | Real-time chat messages, APK QR card, plain-text driver-scoped AI reply |

---

### Module 4.0 — Admin Console (`admin_panel`)
*Implemented in `admin_dashboard.dart`, `admin_overview.dart`, `admin_orders.dart`, `admin_claims.dart`, `admin_inventory.dart`, `admin_deliveries.dart`, `admin_payments.dart`, `admin_reports.dart`, `admin_users.dart`, `admin_settings.dart`, and `admin_support.dart`.*

| Sub-Module | Input | Process | Output |
| :--- | :--- | :--- | :--- |
| **4.1 Overview & Order Dispatch** | Realtime `orders`, `profiles`, and `inventory` streams; driver assignment selection | Compute KPIs (active orders, completed revenue, liters dispensed); assign drivers to pending orders; enforce `is_admin()` RLS | Live KPI overview cards and dispatched driver jobs |
| **4.2 Defect & Swap Claim Review** | Customer claim photo & details, Admin decision (`Approve` / `Decline` / `Done`) | Inspect photo evidence; update `defect_claims` status and increment customer swap credits on approval | Updated claim history and customer free-swap balance |
| **4.3 Inventory & 10,000L Reservoir** | Reservoir refill/adjustment values, Slim/Round stock & borrowed gallon counts | Update `inventory` table levels and track customer borrowed containers | Updated water reservoir gauge and container stock counts |
| **4.4 Live Fleet Map & Payments** | `driver_locations` stream, `orders` payment records (`GCash (Xendit)` / `COD`) | Render live driver fleet markers; reconcile GCash and COD payment totals and statuses | Live fleet tracking map and verified payment ledger |
| **4.5 Reports, Users, Settings & AquaBot AI** | Date/report filters, user actions (`delete_user_by_admin`), permit file uploads, Admin AI question | Generate downloadable CSV/PDF reports; manage Customer/Driver accounts; upload Mayor's/DOH/DTI/FSIC permits; run admin-scoped `aquabot-chat` (`isAdmin: true`) | Exported CSV/PDF files, updated user/permit records, live APK QR card, full Admin AI analytics reply |
