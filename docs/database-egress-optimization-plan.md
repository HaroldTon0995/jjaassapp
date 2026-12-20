# Database Egress Optimization Plan — JJAASS Water Market

**Status:** Draft Plan (Approved Scope via `/grill-me`)  
**Supabase Project:** `iahwdukcdgtrxomigjth`  
**Scope:** `mobile_app/` (Customer & Driver), `admin_panel/` (Admin Web Panel), and `supabase/`

---

## 1. Current Egress Hot Spots Identified

Based on codebase inspection of `mobile_app/lib/` and `admin_panel/lib/`:

1. **Simultaneous Realtime `.stream()` + Fast `Timer.periodic` Polling:**
   - `OrderProvider` (both apps): `.stream(primaryKey: ['id'])` + `_pollingTimer`
   - `ChatService` (both apps): `.stream(primaryKey: ['id'])` + `_pollingTimer`
   - `DeliveryIssueService` (both apps): `.stream(primaryKey: ['id'])` + `_pollingTimer`
   - `NotificationService` (`mobile_app`): `.stream(primaryKey: ['id'])` + `_pollingTimer`
   - `LiveRiderTrackerCard` (`mobile_app`) & `LiveFleetGpsMapWidget` (`admin_panel`): `.stream(primaryKey: ['driver_id'])` + `5s` fallback `fetchAllDriverLocations()` polling
2. **Inline Base64 Proof Photos in Postgres (`delivery_issues.photo_base64`):**
   - `mobile_app/lib/services/delivery_issue_service.dart` stores `photoBase64` directly inside Postgres rows.
   - Every list/stream refresh re-downloads base64 image payloads to connected clients.
3. **Wildcard `.select()` Queries (No Column Projection / No Limits):**
   - Found across:
     - `admin_panel/lib/providers/order_provider.dart` (4) & `mobile_app/lib/providers/order_provider.dart` (2)
     - `admin_panel/lib/services/api_service.dart` (4) & `mobile_app/lib/services/api_service.dart` (4)
     - `admin_panel/lib/services/chat_service.dart` (3) & `mobile_app/lib/services/chat_service.dart` (3)
     - `mobile_app/lib/repositories/auth_repository.dart` (2) & `admin_panel/lib/repositories/auth_repository.dart` (2)
     - `mobile_app/lib/services/driver_location_service.dart` (2) & `admin_panel/lib/services/driver_location_service.dart` (1)
     - `delivery_issue_service.dart`, `transaction_audit_service.dart`, `compliance_permit_service.dart`
4. **Unfiltered Realtime Subscriptions:**
   - Customer and Driver clients subscribe to full-table `.stream(primaryKey: ['id'])` payloads rather than scoping rows by `customer_id`, `driver_id`, or `conversation_id`.

---

## 2. Agreed Strategy

- **Primary Realtime + Relaxed Fallback Polling:** Keep Supabase Realtime `.stream()` as the primary live channel and slow/pause fallback `Timer.periodic` polling (30–60s, or only when Realtime disconnects / app resumes).
- **Exclude `photo_base64` + Universal WebP Conversion:** Omit `photo_base64` from list/stream queries, lazy-load photos only when Admin clicks **"View Photo"**, and convert **all** uploaded proof images (PNG, JPEG, etc.) to compressed **WebP** before storing/uploading.
- **Phased Rollout:** Execute in 3 incremental phases to minimize regression risk.

---

## 3. Phased Development Plan

### Phase 1 — Quick Wins (Highest Egress Savings, Low Risk)
**Goal:** Cut redundant polling traffic and stop repeated base64 photo downloads immediately.

1. **Slow / Gate Fallback Polling Behind Realtime Health**
   - **`OrderProvider`** (`mobile_app` & `admin_panel`): Increase `_pollingTimer` to `45–60s` (or pause while Realtime channel is connected; refresh immediately on app resume / manual pull-to-refresh).
   - **`ChatService`** (`mobile_app` & `admin_panel`): Keep live Realtime subscription active; relax fallback `_pollingTimer` to `45s` only when disconnected.
   - **`DeliveryIssueService`** (`mobile_app` & `admin_panel`): Relax `_pollingTimer` to `60s` (Admin rarely needs sub-10s issue-list polling).
   - **`NotificationService`** (`mobile_app`): Relax `_pollingTimer` to `60s` while Realtime is connected.
   - **`LiveRiderTrackerCard` & `LiveFleetGpsMapWidget`:** Increase fallback poll timer from `5s` → `20–30s` (Realtime already delivers live movement updates instantly when connected).
2. **Exclude `photo_base64` from `delivery_issues` List & Stream Queries**
   - Select metadata columns only (`id, order_id, customer_id, customer_name, issue_type, description, status, resolution_note, has_photo, created_at, updated_at`) in list fetches.
   - Add `fetchIssuePhoto(String issueId)` that queries `photo_base64` **only** when Admin taps **"View Photo"**.
3. **Convert All Uploaded Images (PNG & JPEG) to Compressed WebP**
   - Extend the existing Android PNG → WebP converter (`ImageWebpConverter`) to convert **all** picked images (PNG, JPG/JPEG, BMP) to WebP (e.g., max width `1024px`, quality `72–78%`) before saving/uploading.
   - Ensure Web uploads also compress/convert to WebP (or resized JPEG fallback if browser encoder unavailable).

**Target Impact:** ~60–80% reduction in database egress on idle and active sessions.

---

### Phase 2 — Column Projections & Filtered Realtime Streams
**Goal:** Send only required fields and only relevant rows to each user role.

1. **Replace Wildcard `.select()` with Explicit Column Lists**
   - `orders`: Only fetch columns needed by `OrderModel.fromJson(...)` (exclude unused/debug fields).
   - `profiles`: Fetch minimal public profile fields (`id, name, email, phone, role, avatar_url`) instead of `*`.
   - `driver_locations`: Fetch `driver_id, driver_name, lat, lng, is_online, active_order_id, updated_at`.
   - `chat_messages`: Fetch `id, conversation_id, order_id, sender_id, sender_name, sender_role, message, created_at`.
   - `inventory`, `transaction_audit_logs`, `customer_borrows`: Explicit column lists only.
2. **Role-Scoped Realtime Subscriptions**
   - **Customer App:** Filter `orders` stream by `.eq('customer_id', userId)`, `delivery_issues` by `.eq('customer_id', userId)`, and `driver_locations` to only the active assigned rider (when an order is `assigned` / `onDelivery`).
   - **Driver App:** Filter `orders` stream to assigned + available jobs where supported (or keep compact projection).
3. **Stationary GPS Upsert Deduplication**
   - In `mobile_app/lib/services/driver_location_service.dart`, keep the live `3m` filter while moving, but increase stationary heartbeat interval when the rider has not moved (`> 10s–15s` when speed/displacement ≈ `0`) to avoid redundant `driver_locations` broadcasts to every Admin/Customer listener.

**Target Impact:** Additional ~15–25% egress reduction and lower Realtime message quota usage.

---

### Phase 3 — Pagination, Date-Windowing & Supabase Storage Migration
**Goal:** Keep egress flat as historical order/chat volume grows over time.

1. **Date-Windowing & Pagination**
   - **`orders`:** Default fetch to last `30–60` days for Dashboards/Lists, plus a **"Load Older Orders"** action and on-demand date-range query for **Admin → Reports (`Annually` / custom date)** and **PDF/CSV exports**.
   - **`chat_messages`:** Fetch latest `50` messages per conversation with upward pagination.
   - **`transaction_audit_logs`:** Paginate `50` rows per page (`range(offset, offset + 49)`).
2. **Migrate Proof Photos from Postgres `photo_base64` to Supabase Storage**
   - Create a private/authenticated Supabase Storage bucket: `issue-proofs`.
   - Upload new **WebP** images to `issue-proofs/<order_id>/<issue_id>.webp` with `cacheControl: 'public, max-age=31536000, immutable'`.
   - Store only `photo_url` / storage path in `delivery_issues` (nullable alongside legacy `photo_base64` during transition).
   - Backfill script to migrate existing `photo_base64` rows → Storage WebP objects, then clear `photo_base64` column values once verified.
3. **Database Indexes for Filtered Queries**
   - Verify/add indexes on:
     - `orders(customer_id, created_at desc)`
     - `orders(driver_id, order_status)`
     - `chat_messages(conversation_id, created_at desc)`
     - `delivery_issues(customer_id, created_at desc)`
     - `driver_locations(is_online, updated_at desc)`

**Target Impact:** Long-term scalable egress with images served via cached Storage CDN instead of Postgres row egress.

---

## 4. Verification & Success Metrics

1. **Baseline (Before Phase 1):** Record current Supabase Dashboard → **Usage → Egress** (Database Egress, Realtime Egress, Storage Egress) over a 24-hour window.
2. **Functional Checks After Each Phase:**
   - `dart analyze lib` clean on both `mobile_app` and `admin_panel`.
   - Live check: Customer receives order stage changes (`Pending` → `Preparing` → `Assigned` → `On Delivery` → `Delivered`) in real time.
   - Live check: Driver GPS movement still updates Admin Deliveries Fleet & Customer `LiveRiderTrackerCard` smoothly.
   - Live check: Admin can lazy-load **"View Photo"** on a delivery issue and sees a compressed WebP image.
   - Live check: Reports (`Daily` / `Weekly` / `Monthly` / `Annually`) and **Download PDF / Export CSV** still fetch accurate totals.
3. **Post-Deploy Check:** Compare 24-hour Supabase Egress per active user session before vs. after each phase.
