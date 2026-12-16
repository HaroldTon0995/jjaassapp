---
title: "JJAASS Water Market - Data Dictionary"
tags:
  - capstone
  - data-dictionary
  - database
  - supabase
  - postgresql
  - jjaass-water-market
created: 2026-12-10
---

# Data Dictionary — JJAASS Water Market System

**System Name:** Smart Ordering and Delivery Tracking Application with AI Chat Support for JJAASS Water Market (`JJAASSApp`)  
**Database Engine:** PostgreSQL (Supabase Managed Cloud)  
**Primary Schema:** `public` (linked to Supabase `auth.users`)  
**Applications Served:** `admin_panel` (Flutter Web/Desktop), `mobile_app` (Flutter Android), and Supabase Edge Functions (`aquabot-chat`, `verify-recaptcha`, `xendit-checkout`)

---

## 1. Database Overview

The JJAASS Water Market backend consists of **12 relational tables** in the `public` schema, **1 external authentication table** (`auth.users`), **7 client/edge callable PostgreSQL RPC functions**, **3 Row-Level Security (RLS) helper functions**, **4 automated database triggers**, and **3 serverless Edge Functions**. All binary media (user avatars, product images, defect claim evidence photos, and station regulatory permits) are persisted as Base64 Data URLs or image URLs inside `TEXT` columns rather than external object storage buckets.

### Table Summary

| # | Table Name | Primary Key | Realtime | RLS | Purpose |
|---:|---|---|:---:|:---:|---|
| 1 | `public.profiles` | `id` (`UUID`) | Yes | Yes | User profiles for Customers, Drivers, and Administrators |
| 2 | `public.orders` | `id` (`TEXT`) | Yes | Yes | Water deliveries, store pickups, borrowed jugs, and weekly collections |
| 3 | `public.inventory` | `id` (`TEXT`) | Yes | Yes | Water refills, container reserves, and station product catalog |
| 4 | `public.inventory_logs` | `id` (`UUID`) | No | Optional | Chronological restock and returned-gallon audit log |
| 5 | `public.driver_locations` | `order_id` (`TEXT`) | Yes | Yes | Live GPS coordinates broadcast by drivers during active deliveries |
| 6 | `public.chat_messages` | `id` (`TEXT`) | Yes | Yes | Real-time messaging across Customer, Driver, and Admin channels |
| 7 | `public.delivery_issues` | `id` (`TEXT`) | Yes | Yes | Customer defect reports, photo evidence, and replacement swap claims |
| 8 | `public.station_permits` | `id` (`TEXT`) | No | App-managed | Regulatory and sanitary compliance certificates shown to customers |
| 9 | `public.login_attempts` | `email` (`TEXT`) | No | Yes (RPC-only) | Brute-force failed-login counters and 3-minute lockout timestamps |
| 10 | `public.admin_audit_logs` | `id` (`UUID`) | No | Yes (Append-only) | Audit trail of privileged Admin actions (e.g., clearing transactions, permits) |
| 11 | `public.transaction_audit_logs` | `id` (`UUID`) | No | Yes (Immutable) | Trigger-populated audit log of every order and payment state change |
| 12 | `public.ai_usage_limits` | `user_id` (`UUID`) | No | Yes (RPC-managed) | Per-user AquaBot AI request quota tracking (20 requests / 24 hours) |

---

## 2. Entity-Relationship Diagram (ERD)

```mermaid
erDiagram
    AUTH_USERS {
        uuid id PK
        text email
        timestamptz email_confirmed_at
    }

    PROFILES {
        uuid id PK
        text name
        text email
        text role
        text phone
        text address
        text avatar_url
        timestamptz password_updated_at
        timestamptz created_at
    }

    ORDERS {
        text id PK
        text txnId
        text customerId FK
        text driverId FK
        text waterType
        int quantity
        float pricePerUnit
        float totalAmount
        text paymentMethod
        text paymentStatus
        text orderStatus
        boolean isCollectionJob
        boolean isBorrowingContainers
        int borrowedSlimCount
        int borrowedRoundCount
        boolean isGallonReturned
        timestamptz createdAt
    }

    INVENTORY {
        text id PK
        text name
        text category
        text unit
        float price
        float stock
        float capacity
        boolean is_refill
        boolean is_active
        timestamptz updated_at
    }

    INVENTORY_LOGS {
        uuid id PK
        text item_id FK
        text item_name
        float amount
        float previous_stock
        float new_stock
        text restocked_by
        timestamptz created_at
    }

    DRIVER_LOCATIONS {
        text order_id PK
        text driver_id FK
        float lat
        float lng
        timestamptz updated_at
    }

    CHAT_MESSAGES {
        text id PK
        text conversation_id
        text order_id FK
        text sender_id FK
        text receiver_id FK
        text sender_role
        text message
        boolean is_read
        timestamptz created_at
    }

    DELIVERY_ISSUES {
        text id PK
        text order_id FK
        text customer_id FK
        text issue_type
        int affected_gallons_count
        text status
        text admin_feedback
        timestamptz created_at
    }

    STATION_PERMITS {
        text id PK
        text title
        text category
        text status
        text expiryDate
        boolean isUploaded
    }

    LOGIN_ATTEMPTS {
        text email PK
        int failed_attempts
        timestamptz locked_until
        timestamptz updated_at
    }

    ADMIN_AUDIT_LOGS {
        uuid id PK
        uuid admin_id FK
        text admin_email
        text action
        jsonb details
        timestamptz created_at
    }

    TRANSACTION_AUDIT_LOGS {
        uuid id PK
        text order_id FK
        text txn_id
        text action
        text actor_id FK
        text old_status
        text new_status
        float amount
        timestamptz created_at
    }

    AI_USAGE_LIMITS {
        uuid user_id PK
        int request_count
        timestamptz window_start
        timestamptz updated_at
    }

    AUTH_USERS ||--|| PROFILES : "links identity"
    AUTH_USERS ||--o| AI_USAGE_LIMITS : "tracks AI quota"
    AUTH_USERS ||--o{ ADMIN_AUDIT_LOGS : "records admin actions"
    PROFILES ||--o{ ORDERS : "places or delivers"
    PROFILES ||--o{ DELIVERY_ISSUES : "submits claims"
    PROFILES ||--o{ CHAT_MESSAGES : "sends or receives"
    PROFILES ||--o{ DRIVER_LOCATIONS : "broadcasts GPS"
    ORDERS ||--o| DRIVER_LOCATIONS : "tracked live by"
    ORDERS ||--o{ DELIVERY_ISSUES : "has defect claims"
    ORDERS ||--o{ CHAT_MESSAGES : "associated with"
    ORDERS ||--o{ TRANSACTION_AUDIT_LOGS : "audited by trigger"
    INVENTORY ||--o{ INVENTORY_LOGS : "restock history"
```

---

## 3. Detailed Table Definitions

### Table 1: `public.profiles`
Stores account metadata, role assignment, contact info, profile avatar, and password-cooldown timestamps for all system users. Linked 1-to-1 with `auth.users(id)`.

- **Source SQL:** `supabase_user_management.sql`, `supabase_password_cooldown.sql`, `supabase_profile_avatar.sql`, `supabase_security_hardening.sql`
- **Realtime Publication:** Enabled (`supabase_realtime`)
- **Indexes:** Primary Key on `(id)`
- **RLS Policies:** Authenticated users can read their own profile and driver profiles; Drivers can read customer profiles; Admins have full CRUD. Users can insert/update only their own row without escalating `role`.

| Field Name | Data Type | Key | Null | Default | Constraints / Valid Values | Description |
|---|---|---|:---:|---|---|---|
| `id` | `UUID` | PK, FK | NO | — | References `auth.users(id) ON DELETE CASCADE` | Unique user identifier matching Supabase Auth |
| `name` | `TEXT` | — | NO | — | — | User's full display name |
| `email` | `TEXT` | — | NO | — | Customer self-signup requires `%@gmail.com` | Registered email address |
| `role` | `TEXT` | — | NO | `'customer'` | `'customer'`, `'driver'`, `'admin'` | System access role |
| `phone` | `TEXT` | — | YES | `NULL` | — | Contact mobile number |
| `address` | `TEXT` | — | YES | `NULL` | — | Registered delivery address (Bacacay, Albay) |
| `created_at` | `TIMESTAMPTZ` | — | NO | `timezone('utc', now())` | — | Account registration timestamp (UTC) |
| `password_updated_at` | `TIMESTAMPTZ` | — | YES | `NULL` | Checked against 30-day cooldown RPC | Last password update timestamp |
| `avatar_url` | `TEXT` | — | YES | `NULL` | Base64 Data URL or HTTPS image URL | Profile photo (`<= 3 MB`, resized `480×480`) |
| `latitude` *(client ext.)* | `DOUBLE PRECISION` | — | YES | `NULL` | Written by `customer_location_storage.dart` | Saved permanent delivery pin latitude |
| `longitude` *(client ext.)* | `DOUBLE PRECISION` | — | YES | `NULL` | Written by `customer_location_storage.dart` | Saved permanent delivery pin longitude |
| `updated_at` *(client ext.)* | `TIMESTAMPTZ` | — | YES | `NULL` | Written by `customer_location_storage.dart` | Last profile location update timestamp |

---

### Table 2: `public.orders`
Core transactional table recording all home delivery orders, store pickup/walk-in orders, borrowed container tracking, payment references, and weekly empty-gallon collection jobs. Uses **quoted camelCase** column identifiers in PostgreSQL.

- **Source SQL:** Base table created during initial Supabase setup; extended by `supabase_inventory.sql`, `supabase_tracking.sql`, `supabase_security_hardening.sql`, `supabase_refund_flow.sql`, `supabase_transaction_audit.sql`
- **Realtime Publication:** Enabled (`supabase_realtime`)
- **Indexes:** Primary Key on `(id)`
- **Triggers:** `trg_enforce_order_integrity` (`BEFORE INSERT OR UPDATE`), `trg_order_inventory_deduction` (`AFTER INSERT`), `trg_log_order_transaction_audit` (`AFTER INSERT OR UPDATE OR DELETE`)
- **RLS Policies:** Customers read/insert/update only their own orders (limited to pending cancellation & refund request); Drivers read assigned or unassigned dispatchable orders and update delivery/COD settlement; Admins have full CRUD.

| Field Name | Data Type | Key | Null | Default | Constraints / Valid Values | Description |
|---|---|---|:---:|---|---|---|
| `id` | `TEXT` | PK | NO | — | Format `'#ORD-00xxxx'` or `'#COL-00xxxx'` | Unique order or collection job identifier |
| `"txnId"` | `TEXT` | — | NO | — | `'#TXN-...'`, `'ewc:...'`, or `'inv:...'` | Transaction reference or Xendit checkout ID |
| `"customerId"` | `TEXT` | Logical FK | NO | — | Logical ref → `profiles(id)`; forced to `auth.uid()::text` on customer insert (`'usr_walkin_guest'` for walk-ins) | Ordering customer ID |
| `"customerName"` | `TEXT` | — | NO | — | — | Customer full name snapshot |
| `"customerPhone"` | `TEXT` | — | YES | `'+63 912 345 6789'` *(app fallback)* | — | Customer contact phone snapshot |
| `"deliveryAddress"` | `TEXT` | — | NO | — | May contain tags `[BORROWED_SLIM:N]`, `[BORROWED_ROUND:N]`, `[GALLONS_RETURNED]` | Full delivery address or store pickup label |
| `"waterType"` | `TEXT` | — | NO | — | e.g., `'Purified Water'`, `'19L Water + New Container (Set A)'`, `'Weekly Gallon Collection'` | Ordered product/service summary |
| `quantity` | `INTEGER` | — | NO | — | Trigger enforces `> 0` on non-admin insert | Total units/gallons ordered |
| `"pricePerUnit"` | `DOUBLE PRECISION` | — | NO | — | Immutable for non-admins on update | Unit price in PHP (`₱`) |
| `"totalAmount"` | `DOUBLE PRECISION` | — | NO | — | Trigger enforces `>= 0` & `>= min active catalog price` (unless swap/collection); immutable for non-admins | Total order amount in PHP (`₱`) |
| `"paymentMethod"` | `TEXT` | — | NO | — | `'Cash on Delivery'`, `'GCash'`, `'Cash'`, `'Collection Service'` | Payment channel selected |
| `"paymentStatus"` | `TEXT` | — | NO | `'Pending'` | `'Pending'`, `'Paid'`, `'Refund Pending'`, `'Refunded'`, `'Refund Declined'`, `'Scheduled'` | Settlement / refund state |
| `"orderStatus"` | `TEXT` | — | NO | `'pending'` | `'pending'`, `'confirmed'`, `'assigned'`, `'onDelivery'`, `'completed'`, `'cancelled'` | Order fulfillment stage |
| `"driverId"` | `TEXT` | Logical FK | YES | `NULL` | Logical ref → `profiles(id)` | Assigned delivery driver UUID |
| `"driverName"` | `TEXT` | — | YES | `NULL` | — | Assigned driver display name |
| `"createdAt"` | `TIMESTAMPTZ` | — | NO | `now()` | ISO-8601 UTC timestamp | Order placement timestamp |
| `"completedAt"` | `TIMESTAMPTZ` | — | YES | `NULL` | ISO-8601 UTC timestamp | Delivery or collection completion timestamp |
| `distance` | `TEXT` | — | YES | `'1.5 km'` *(app fallback)* | — | Calculated route distance from Station HQ |
| `latitude` | `DOUBLE PRECISION` | — | YES | `NULL` | Bacacay land bounds (`13.20–13.38`) | Pinned customer delivery latitude |
| `longitude` | `DOUBLE PRECISION` | — | YES | `NULL` | Bacacay land bounds (`123.73–124.06`) | Pinned customer delivery longitude |
| `"deliveryNote"` | `TEXT` | — | YES | `NULL` | Max 200 chars in UI; may include `[SWAP_REPLACEMENT:...]` or cancel/refund note | Special delivery instructions or notes |
| `"isCollectionJob"` | `BOOLEAN` | — | YES | `false` | — | `true` for weekly empty-gallon collection tasks |
| `"isBorrowingContainers"` | `BOOLEAN` | — | YES | `false` | — | `true` when customer borrows station jugs |
| `"borrowedSlimCount"` | `INTEGER` | — | YES | `0` | `>= 0` | Count of 5-gallon Slim jugs currently borrowed |
| `"borrowedRoundCount"` | `INTEGER` | — | YES | `0` | `>= 0` | Count of 5-gallon Round jugs currently borrowed |
| `"isGallonReturned"` | `BOOLEAN` | — | YES | `false` | — | `true` once all borrowed jugs on order are returned |

---

### Table 3: `public.inventory`
Maintains the live product catalog, unit pricing, stock quantities, tank/storage capacities, and availability flags for water refills, 5-gallon containers, and station accessories.

- **Source SQL:** `supabase_inventory.sql`, `supabase_security_hardening.sql`
- **Realtime Publication:** Enabled (`supabase_realtime`)
- **Indexes:** Primary Key on `(id)`
- **RLS Policies:** All authenticated users can `SELECT`; only Admins (`is_admin()`) can `INSERT`, `UPDATE`, or `DELETE`.

| Field Name | Data Type | Key | Null | Default | Constraints / Valid Values | Description |
|---|---|---|:---:|---|---|---|
| `id` | `TEXT` | PK | NO | — | Core seeded IDs: `'prod_purified'`, `'prod_set_a'`, `'item_slim_gallon'`, `'item_round_gallon'` | Unique inventory item identifier |
| `name` | `TEXT` | — | NO | — | — | Product or container display name |
| `category` | `TEXT` | — | NO | `'water'` | `'water'`, `'container'`, `'accessory'` | Catalog classification |
| `unit` | `TEXT` | — | NO | `'Gallons'` | `'Gallons'`, `'Jugs'`, `'Units'`, `'Pieces'`, `'Packs'`, `'Sets'`, `'Liters'` | Stock measurement unit |
| `price` | `DOUBLE PRECISION` | — | NO | `0.0` | `>= 0` | Unit selling price in PHP (`₱`) |
| `stock` | `DOUBLE PRECISION` | — | NO | `0.0` | `prod_purified` treated as unlimited in UI (`999999`) | Current available stock quantity |
| `capacity` | `DOUBLE PRECISION` | — | NO | `100.0` | — | Maximum storage or tank capacity |
| `description` | `TEXT` | — | YES | `''` | May store `[IMG:...]` fallback tag | Product details or specifications |
| `image_url` | `TEXT` | — | YES | `''` | Base64 Data URL or HTTPS URL | Product thumbnail image |
| `is_refill` | `BOOLEAN` | — | NO | `false` | `true` = 5-gallon water refill/set; `false` = standalone item | Controls Customer App order placement |
| `is_active` | `BOOLEAN` | — | YES | `true` | Checked by `enforce_order_integrity` | Whether item is available for ordering |
| `updated_at` | `TIMESTAMPTZ` | — | NO | `now()` | — | Last stock/price modification timestamp |

---

### Table 4: `public.inventory_logs`
Records every manual Admin restock and Driver/Admin empty-gallon container return event for inventory traceability.

- **Source:** Written by `OrderProvider._syncRestockLogToSupabase()` (both `admin_panel` and `mobile_app`); optional cloud sync backed by local `InventoryStorage`.
- **Indexes:** Primary Key on `(id)`

| Field Name | Data Type | Key | Null | Default | Constraints / Valid Values | Description |
|---|---|---|:---:|---|---|---|
| `id` | `UUID` | PK | NO | `gen_random_uuid()` | Auto-generated by database on insert | Unique inventory log entry ID |
| `item_id` | `TEXT` | Logical FK | NO | — | Logical ref → `inventory(id)` | Inventory item that changed |
| `item_name` | `TEXT` | — | NO | — | — | Snapshot of item name |
| `amount` | `DOUBLE PRECISION` | — | NO | — | Positive quantity added | Units restocked or returned |
| `previous_stock` | `DOUBLE PRECISION` | — | NO | — | — | Available stock before the operation |
| `new_stock` | `DOUBLE PRECISION` | — | NO | — | — | Available stock after the operation |
| `unit` | `TEXT` | — | NO | — | `'Units'`, `'Gallons'`, `'Liters'`, etc. | Unit of measure |
| `restocked_by` | `TEXT` | — | YES | `NULL` | e.g., `'Admin'`, `'Driver <Name> (Collected from <Customer>)'` | Actor who performed the restock or collection |
| `notes` | `TEXT` | — | YES | `NULL` | — | Restock or container condition notes |
| `created_at` | `TIMESTAMPTZ` | — | NO | `now()` | ISO-8601 UTC timestamp | Timestamp of inventory adjustment |

---

### Table 5: `public.driver_locations`
Stores live GPS coordinates published by drivers while en route so Customers and Admins can track delivery progress in real time.

- **Source SQL:** `supabase_tracking.sql`, `supabase_security_hardening.sql`
- **Realtime Publication:** Enabled (`supabase_realtime`)
- **Indexes:** Primary Key on `(order_id)`
- **RLS Policies:** All authenticated users can `SELECT`; only Drivers and Admins (`is_driver() OR is_admin()`) can `INSERT` or `UPDATE`.

| Field Name | Data Type | Key | Null | Default | Constraints / Valid Values | Description |
|---|---|---|:---:|---|---|---|
| `order_id` | `TEXT` | PK, Logical FK | NO | — | Logical ref → `orders(id)` (normalized without `#`) | Active order being tracked |
| `driver_id` | `TEXT` | Logical FK | YES | `NULL` | Logical ref → `profiles(id)` | Driver broadcasting GPS coordinates |
| `lat` | `DOUBLE PRECISION` | — | NO | — | WGS-84 latitude (Albay service bounds `13.0–13.7`) | Current driver latitude |
| `lng` | `DOUBLE PRECISION` | — | NO | — | WGS-84 longitude (Albay service bounds `123.3–124.1`) | Current driver longitude |
| `updated_at` | `TIMESTAMPTZ` | — | NO | `now()` | Updated every 5 meters of movement | Timestamp of latest GPS fix |

> **Schema Alignment Note:** `LocationService` (`location_service.dart`) also attempts background upserts using `onConflict: 'driver_id'` with keys `driver_name`, `latitude`, `longitude`, `heading`, and `speed` (from `DriverLocationModel`), whereas `TrackingService` (`tracking_service.dart`, driving the live map) matches the SQL schema above (`order_id`, `driver_id`, `lat`, `lng`, `updated_at`). See [Section 7](#7-schema-implementation-notes--migration-alignment).

---

### Table 6: `public.chat_messages`
Stores all direct and support messages exchanged between Customers, Drivers, and Station Administrators (including messages escalated automatically from AquaBot).

- **Source SQL:** `supabase_chat_messages.sql`, `supabase_security_hardening.sql`, `supabase_chat_delete.sql`
- **Realtime Publication:** Enabled (`supabase_realtime`, `REPLICA IDENTITY FULL`)
- **Indexes:**
  - Primary Key on `(id)`
  - `idx_chat_messages_convo` on `(conversation_id, created_at ASC)`
  - `idx_chat_messages_order` on `(order_id)`
  - `idx_chat_messages_unread` on `(receiver_id, is_read)`
- **RLS Policies:** Participants (`sender_id`, `receiver_id`, or matching `conversation_id`) and Admins can `SELECT`, `UPDATE`, and `DELETE`; senders and Admins can `INSERT`.

| Field Name | Data Type | Key | Null | Default | Constraints / Valid Values | Description |
|---|---|---|:---:|---|---|---|
| `id` | `TEXT` | PK | NO | — | Format `'msg_<epochMs>'` | Unique message identifier |
| `conversation_id` | `TEXT` | — | NO | — | `'support_<uid>'`, `'direct_<uid1>_<uid2>'`, `'order_<orderId>'` | Channel/thread grouping key |
| `order_id` | `TEXT` | Logical FK | YES | `NULL` | Logical ref → `orders(id)` | Associated order (if order-specific thread) |
| `sender_id` | `TEXT` | Logical FK | NO | — | Logical ref → `profiles(id)` | User ID of message sender |
| `sender_name` | `TEXT` | — | NO | — | — | Sender display name snapshot |
| `sender_role` | `TEXT` | — | NO | — | `CHECK (sender_role IN ('customer', 'driver', 'admin'))` | Role of sender |
| `receiver_id` | `TEXT` | Logical FK | YES | `NULL` | Logical ref → `profiles(id)` (`NULL` for admin support desk) | User ID of intended recipient |
| `receiver_name` | `TEXT` | — | YES | `NULL` | — | Recipient display name snapshot |
| `receiver_role` | `TEXT` | — | YES | `NULL` | `'customer'`, `'driver'`, `'admin'` | Role of recipient |
| `message` | `TEXT` | — | NO | — | — | Message body text |
| `is_read` | `BOOLEAN` | — | YES | `false` | — | `true` once opened/read by recipient |
| `created_at` | `TIMESTAMPTZ` | — | YES | `NOW()` | — | Timestamp message was sent |

---

### Table 7: `public.delivery_issues`
Tracks post-delivery defect reports submitted by customers (with mandatory photo evidence) and Admin approval/decline decisions for free replacement swap credits.

- **Source SQL:** `supabase_delivery_issues.sql`, `supabase_security_hardening.sql`
- **Realtime Publication:** Enabled (`supabase_realtime`, `REPLICA IDENTITY FULL`)
- **Indexes:**
  - Primary Key on `(id)`
  - `idx_delivery_issues_order` on `(order_id)`
  - `idx_delivery_issues_customer` on `(customer_id)`
  - `idx_delivery_issues_status` on `(status)`
- **RLS Policies:** Customers can `SELECT`, `INSERT`, and `UPDATE` their own claims (`customer_id = auth.uid()::text`); Admins have full `SELECT`/`INSERT`/`UPDATE` access.

| Field Name | Data Type | Key | Null | Default | Constraints / Valid Values | Description |
|---|---|---|:---:|---|---|---|
| `id` | `TEXT` | PK | NO | — | Format `'CLM-<6 digits>'` | Unique claim identifier |
| `order_id` | `TEXT` | Logical FK | NO | — | Logical ref → `orders(id)` | Completed delivery order with defect |
| `customer_id` | `TEXT` | Logical FK | NO | — | Logical ref → `profiles(id)` | Submitting customer UUID |
| `customer_name` | `TEXT` | — | NO | — | — | Customer display name |
| `customer_phone` | `TEXT` | — | YES | `NULL` | — | Customer contact number |
| `issue_type` | `TEXT` | — | NO | — | `'Seal Damaged'`, `'Murky / Unclean Water'`, `'Container Leak'`, `'Broken / Missing Cap'`, or custom | Category of reported defect |
| `affected_gallons_count` | `INTEGER` | — | NO | `1` | `1` to `order.quantity` | Number of defective gallons claimed for swap |
| `photo_url` | `TEXT` | — | YES | `NULL` | — | Optional URL of photo evidence |
| `photo_base64` | `TEXT` | — | YES | `NULL` | Resized max `800×800` JPEG Base64 data URL | Embedded customer photo evidence |
| `description` | `TEXT` | — | NO | — | — | Customer explanation of the defect |
| `status` | `TEXT` | — | NO | `'pending'` | `CHECK (status IN ('pending', 'accepted', 'declined', 'redeemed'))` *(app also uses `'completed'`)* | Current claim review/redemption state |
| `admin_feedback` | `TEXT` | — | YES | `NULL` | — | Admin approval note or decline reason |
| `created_at` | `TIMESTAMPTZ` | — | YES | `NOW()` | — | Claim submission timestamp |
| `resolved_at` | `TIMESTAMPTZ` | — | YES | `NULL` | — | Timestamp of Admin decision |
| `is_transaction_done` *(client ext.)* | `BOOLEAN` | — | YES | `false` | Sent by `DeliveryIssueModel.toJson()` | Marks claim archived in `Done & History` |

---

### Table 8: `public.station_permits`
Stores official government, sanitary, and potability compliance certificates uploaded by the Station Administrator and verified by Customers on the mobile dashboard. Uses **camelCase** column identifiers matching `CompliancePermitModel`.

- **Source:** Managed by `CompliancePermitService` (`admin_panel` SELECT/UPSERT; `mobile_app` SELECT).
- **Indexes:** Primary Key on `(id)`

| Field Name | Data Type | Key | Null | Default | Constraints / Valid Values | Description |
|---|---|---|:---:|---|---|---|
| `id` | `TEXT` | PK | NO | — | `'permit_mayor'`, `'permit_sanitary'`, `'permit_water_lab'`, `'permit_dti'`, `'permit_fsic'` | Unique permit identifier |
| `title` | `TEXT` | — | NO | — | — | Official certificate display title |
| `category` | `TEXT` | — | NO | — | — | Issuing agency / compliance category |
| `"fileName"` | `TEXT` | — | NO | `'Not Uploaded'` | — | Uploaded image filename |
| `"imageData"` | `TEXT` | — | YES | `NULL` | Base64 Data URL or URL (`<= 5 MB`, PNG/JPEG/WebP magic-byte validated) | Certificate scan/photo |
| `status` | `TEXT` | — | NO | `'Valid & Uploaded'` | `'Valid & Uploaded'`, `'Missing / Expired'` | Current permit compliance status |
| `"uploadedAt"` | `TEXT` | — | NO | — | Format `YYYY-MM-DD` | Date certificate was uploaded |
| `"expiryDate"` | `TEXT` | — | NO | `'2026-12-31'` | Format `YYYY-MM-DD` | Permit expiration date |
| `"isUploaded"` | `BOOLEAN` | — | NO | `true` | — | Whether a certificate image is present |

---

### Table 9: `public.login_attempts`
Tracks consecutive failed authentication attempts per email address to enforce server-side brute-force lockout protection (**3 failed attempts → 3-minute lockout**).

- **Source SQL:** `supabase_login_security.sql`
- **Indexes:** Primary Key on `(email)`
- **RLS Policies:** Direct table privileges revoked from `anon` and `authenticated`; accessed exclusively through `SECURITY DEFINER` RPCs (`check_login_lockout`, `record_failed_login`, `reset_login_attempts`).

| Field Name | Data Type | Key | Null | Default | Constraints / Valid Values | Description |
|---|---|---|:---:|---|---|---|
| `email` | `TEXT` | PK | NO | — | Normalized via `LOWER(TRIM(email))` | Target login email address |
| `failed_attempts` | `INTEGER` | — | NO | `0` | Locks account upon reaching `3` | Consecutive failed login count |
| `locked_until` | `TIMESTAMPTZ` | — | YES | `NULL` | Set to `now() + interval '3 minutes'` on lockout | Lockout expiration timestamp (UTC) |
| `updated_at` | `TIMESTAMPTZ` | — | NO | `timezone('utc', now())` | — | Last failed attempt timestamp |

---

### Table 10: `public.admin_audit_logs`
Append-only security audit log recording high-privilege administrative actions such as clearing all transactions or updating compliance permits.

- **Source SQL:** `supabase_audit_logs.sql`
- **Dart Service:** `admin_panel/lib/services/admin_audit_service.dart`
- **Indexes:** Primary Key on `(id)`
- **RLS Policies:** Append-only for Admins (`is_admin()` on `SELECT` and `INSERT`; no `UPDATE` or `DELETE` policies).

| Field Name | Data Type | Key | Null | Default | Constraints / Valid Values | Description |
|---|---|---|:---:|---|---|---|
| `id` | `UUID` | PK | NO | `gen_random_uuid()` | — | Unique audit log entry UUID |
| `admin_id` | `UUID` | FK | YES | `NULL` | References `auth.users(id) ON DELETE SET NULL` | UUID of acting administrator |
| `admin_email` | `TEXT` | — | YES | `NULL` | — | Email snapshot of acting administrator |
| `action` | `TEXT` | — | NO | — | `'CLEAR_ALL_TRANSACTIONS'`, `'UPDATE_COMPLIANCE_PERMIT'` | Standardized action identifier |
| `details` | `JSONB` | — | NO | `'{}'::jsonb` | Structured metadata (e.g., `orders_deleted`, `permit_id`, `file_name`, `expiry_date`) | Contextual JSON payload of the action |
| `created_at` | `TIMESTAMPTZ` | — | NO | `timezone('utc', now())` | — | Event timestamp (UTC) |

---

### Table 11: `public.transaction_audit_logs`
Strictly immutable, database-trigger-populated audit ledger capturing every creation, status transition, payment update, driver assignment, cancellation, and deletion on `public.orders`. Powers the Admin **Reports → Transaction Audit Log** screen and CSV export.

- **Source SQL:** `supabase_transaction_audit.sql`
- **Populated By:** Trigger `trg_log_order_transaction_audit` on `public.orders`
- **Indexes:**
  - Primary Key on `(id)`
  - `idx_txn_audit_created_at` on `(created_at DESC)`
  - `idx_txn_audit_order_id` on `(order_id)`
  - `idx_txn_audit_action` on `(action)`
- **RLS Policies:** `INSERT`, `UPDATE`, and `DELETE` revoked from `anon` and `authenticated`; Admins (`is_admin()`) have `SELECT`-only access.

| Field Name | Data Type | Key | Null | Default | Constraints / Valid Values | Description |
|---|---|---|:---:|---|---|---|
| `id` | `UUID` | PK | NO | `gen_random_uuid()` | — | Unique audit entry UUID |
| `order_id` | `TEXT` | Logical FK | NO | — | Logical ref → `orders(id)` | Audited order ID |
| `txn_id` | `TEXT` | — | YES | `NULL` | — | Snapshot of `orders."txnId"` |
| `action` | `TEXT` | — | NO | — | `'ORDER_PLACED'`, `'STATUS_CHANGED'`, `'PAYMENT_UPDATED'`, `'DRIVER_ASSIGNED'`, `'ORDER_CANCELLED'`, `'ORDER_DELETED'` | Categorized transaction event |
| `actor_id` | `TEXT` | Logical FK | YES | `NULL` | `auth.uid()::text` or `NULL` for webhooks/system | User who triggered the change |
| `actor_role` | `TEXT` | — | YES | `NULL` | `'customer'`, `'driver'`, `'admin'`, `'authenticated'`, `'webhook'`, `'system'` | Role of acting entity |
| `actor_name` | `TEXT` | — | YES | `NULL` | Profile name/email, `'Payment Webhook / Server'`, or `'System'` | Human-readable actor name |
| `customer_name` | `TEXT` | — | YES | `NULL` | — | Customer name snapshot |
| `driver_name` | `TEXT` | — | YES | `NULL` | — | Assigned driver name snapshot |
| `amount` | `DOUBLE PRECISION` | — | YES | `0` | — | Snapshot of `orders."totalAmount"` |
| `payment_method` | `TEXT` | — | YES | `NULL` | — | Snapshot of `orders."paymentMethod"` |
| `old_status` | `TEXT` | — | YES | `NULL` | Previous `orderStatus` (`NULL` on insert) | Order status before event |
| `new_status` | `TEXT` | — | YES | `NULL` | New `orderStatus` (`'deleted'` on delete) | Order status after event |
| `old_payment_status` | `TEXT` | — | YES | `NULL` | Previous `paymentStatus` (`NULL` on insert) | Payment status before event |
| `new_payment_status` | `TEXT` | — | YES | `NULL` | New `paymentStatus` | Payment status after event |
| `details` | `JSONB` | — | YES | `'{}'::jsonb` | `waterType`, `quantity`, `deliveryAddress`, `oldDriverName`, `newDriverName`, `cancellationReason` | Event diff metadata |
| `created_at` | `TIMESTAMPTZ` | — | NO | `now()` | — | Audit event timestamp |

---

### Table 12: `public.ai_usage_limits`
Tracks rolling 24-hour request counts per user for the **AquaBot AI** assistant (`aquabot-chat` Edge Function) to enforce the **20 requests per 24 hours** quota.

- **Source SQL:** `supabase_ai_rate_limit.sql`
- **Indexes:** Primary Key on `(user_id)`
- **RLS Policies:** Authenticated users can `SELECT` only their own row (`auth.uid() = user_id`); increments are performed exclusively by `check_and_increment_ai_quota` (`SECURITY DEFINER`).

| Field Name | Data Type | Key | Null | Default | Constraints / Valid Values | Description |
|---|---|---|:---:|---|---|---|
| `user_id` | `UUID` | PK, FK | NO | — | References `auth.users(id) ON DELETE CASCADE` | User UUID |
| `request_count` | `INTEGER` | — | NO | `0` | Default ceiling: `20` per window | AquaBot prompts used in current window |
| `window_start` | `TIMESTAMPTZ` | — | NO | `timezone('utc', now())` | Resets after `24 hours` | Start timestamp of active quota window |
| `updated_at` | `TIMESTAMPTZ` | — | NO | `timezone('utc', now())` | — | Timestamp of most recent AI request |

---

## 4. Domain Enumerations & Controlled Vocabularies

| Domain | Valid Values | Used In |
|---|---|---|
| **User Role (`UserRole`)** | `customer`, `driver`, `admin` | `profiles.role`, `chat_messages.sender_role`, `chat_messages.receiver_role`, `transaction_audit_logs.actor_role` |
| **Order Status (`OrderStatus`)** | `pending`, `confirmed`, `assigned`, `onDelivery`, `completed`, `cancelled` | `orders."orderStatus"`, `transaction_audit_logs.old_status` / `new_status` |
| **Payment Method** | `Cash on Delivery`, `GCash`, `Cash`, `Collection Service` | `orders."paymentMethod"`, `transaction_audit_logs.payment_method` |
| **Payment Status** | `Pending`, `Paid`, `Refund Pending`, `Refunded`, `Refund Declined`, `Scheduled` | `orders."paymentStatus"`, `transaction_audit_logs.old_payment_status` / `new_payment_status` |
| **Delivery Issue Status** | `pending`, `accepted`, `declined`, `redeemed` *(plus app `'completed'`)* | `delivery_issues.status` |
| **Delivery Issue Type** | `Seal Damaged`, `Murky / Unclean Water`, `Container Leak`, `Broken / Missing Cap`, custom (`Other`) | `delivery_issues.issue_type` |
| **Inventory Category** | `water`, `container`, `accessory` | `inventory.category` |
| **Permit Status** | `Valid & Uploaded`, `Missing / Expired` | `station_permits.status` |
| **Transaction Audit Action** | `ORDER_PLACED`, `STATUS_CHANGED`, `PAYMENT_UPDATED`, `DRIVER_ASSIGNED`, `ORDER_CANCELLED`, `ORDER_DELETED` | `transaction_audit_logs.action` |
| **Admin Audit Action** | `CLEAR_ALL_TRANSACTIONS`, `UPDATE_COMPLIANCE_PERMIT` | `admin_audit_logs.action` |

---

## 5. Stored Procedures (RPCs), RLS Helpers & Triggers

### 5.1 Callable PostgreSQL RPC Functions

| Function Name & Parameters | Return Type | Security Context | Purpose |
|---|---|---|---|
| `delete_user_by_admin(target_user_id UUID)` | `void` | `SECURITY DEFINER` (`is_admin()` check) | Permanently deletes a user from `auth.users` and cascades to `public.profiles` |
| `check_login_lockout(p_email TEXT)` | `TABLE (remaining_seconds INT, failed_attempts INT)` | `SECURITY DEFINER` (`anon`, `authenticated`) | Checks if an email is currently under a 3-minute brute-force lockout |
| `record_failed_login(p_email TEXT)` | `TABLE (remaining_seconds INT, failed_attempts INT)` | `SECURITY DEFINER` (`anon`, `authenticated`) | Increments failed login count and locks for 3 minutes upon 3rd attempt |
| `reset_login_attempts(p_email TEXT)` | `void` | `SECURITY DEFINER` (`anon`, `authenticated`) | Clears failed attempts upon successful login |
| `check_password_update_eligibility()` | `TABLE (allowed BOOLEAN, remaining_days INT, next_allowed_at TIMESTAMPTZ)` | `SECURITY DEFINER` (`authenticated`) | Evaluates whether 30 days have elapsed since `profiles.password_updated_at` |
| `record_password_updated()` | `void` | `SECURITY DEFINER` (`authenticated`) | Stamps `profiles.password_updated_at = now()` after password change |
| `check_and_increment_ai_quota(target_user_id UUID, max_requests INT, window_hours INT)` | `TABLE (allowed BOOLEAN, remaining INT, retry_after_seconds INT, reset_at TIMESTAMPTZ)` | `SECURITY DEFINER` (`authenticated`, `service_role`) | Atomically checks and increments per-user AquaBot 20-request / 24-hour quota |

### 5.2 Internal RLS Helper Functions

| Function | Return Type | Purpose |
|---|---|---|
| `public.current_user_role()` | `TEXT` (`STABLE SECURITY DEFINER`) | Looks up the authenticated user's `role` from `public.profiles` without RLS recursion |
| `public.is_admin()` | `BOOLEAN` (`STABLE SECURITY DEFINER`) | Returns `true` when `current_user_role() = 'admin'` |
| `public.is_driver()` | `BOOLEAN` (`STABLE SECURITY DEFINER`) | Returns `true` when `current_user_role() = 'driver'` |

### 5.3 Database Triggers

| Trigger Name | Table & Timing | Trigger Function | Responsibility |
|---|---|---|---|
| `on_auth_user_created` | `auth.users` (`AFTER INSERT OR UPDATE OF email_confirmed_at`) | `handle_new_auth_user()` | Auto-creates `public.profiles` (`role = 'customer'`) once a `%@gmail.com` email is confirmed |
| `trg_enforce_order_integrity` | `public.orders` (`BEFORE INSERT OR UPDATE`) | `enforce_order_integrity()` | Enforces positive quantity, valid catalog pricing, immutable financial columns for non-admins, customer `pending → cancelled` transition, and `Paid → Refund Pending` refund request flow |
| `trg_order_inventory_deduction` | `public.orders` (`AFTER INSERT`) | `handle_order_inventory_deduction()` | Deducts `GREATEST(1, quantity) * 19.0` liters from `inventory` (`id = 'prod_purified'`) for non-collection orders |
| `trg_log_order_transaction_audit` | `public.orders` (`AFTER INSERT OR UPDATE OR DELETE`) | `log_order_transaction_audit()` | Appends an immutable audit entry to `public.transaction_audit_logs` on every order mutation |

---

## 6. Serverless Edge Functions (`supabase/functions/`)

| Edge Function | Authentication | Database / RPC Interaction | External API |
|---|---|---|---|
| **`aquabot-chat`** | User JWT required (`auth.getUser()`) | Calls `check_and_increment_ai_quota` (`ai_usage_limits`); returns HTTP `429` when quota exceeded | Google Gemini API (`gemini-3.5-flash-lite` / fallback chain) |
| **`verify-recaptcha`** | Public (pre-auth) | None | Google reCAPTCHA v2 `/siteverify` |
| **`xendit-checkout`** | User JWT required; `refund` action additionally verifies `profiles.role === 'admin'` | Uses `service_role` to read/update `orders` (`txnId`, `paymentStatus`) for `initiate`, `check_status`, and `refund` | Xendit E-Wallet (`PH_GCASH`), Invoices, and Refund APIs |

---

## 7. Schema Implementation Notes & Migration Alignment

For database deployment, maintenance, and capstone technical review, note the following architectural details observed between the SQL scripts in `supabase/` and the Flutter client codebases:

1. **Migration Ordering (`enforce_order_integrity`):** Run `supabase_refund_flow.sql` **after** `supabase_security_hardening.sql` so the updated trigger permits server-side Xendit webhook updates (`auth.uid() IS NULL`) and customer `Paid → Refund Pending` refund requests.
2. **Base Tables Provisioned via Supabase Dashboard:** `public.orders` (base columns), `public.inventory_logs`, and `public.station_permits` do not have standalone `CREATE TABLE` scripts in `supabase/` (only `ALTER TABLE`, triggers, RLS, and Dart queries).
3. **`driver_locations` Active Schema:** Live map tracking uses `TrackingService` (`order_id PK, driver_id, lat, lng, updated_at` matching `supabase_tracking.sql`), whereas `LocationService` (`DriverLocationModel`) references legacy columns (`driver_id` conflict key, `driver_name`, `latitude`, `longitude`, `heading`, `speed`).
4. **`delivery_issues` Client Extensions:** `DeliveryIssueModel` includes `is_transaction_done` (`BOOLEAN`) and `DeliveryIssueService.completeTransaction()` writes `status = 'completed'`; ensure the live Supabase table adds `is_transaction_done BOOLEAN DEFAULT false`, widens the `status` CHECK constraint to include `'completed'`, and grants an admin `DELETE` policy for `clearAllIssues()`.
5. **Non-Persisted Client Models:** `NotificationModel` and `OrderMessageModel` exist in both apps' `lib/models/` folders but are not backed by Supabase tables (admin notifications are computed in-memory from live orders; messaging uses `public.chat_messages`). Route optimization is computed client-side via Nearest-Neighbor TSP and OSRM/Mapbox Directions rather than stored in a database table.
