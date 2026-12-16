---
title: "JJAASS Water Market - System User Manual"
tags:
  - capstone
  - user-manual
  - admin
  - driver
  - customer
  - jjaass-water-market
created: 2026-12-10
---

# JJAASS Water Market — Complete System User Manual

**System Name:** Smart Ordering and Delivery Tracking Application with AI Chat Support for JJAASS Water Market (`JJAASSApp`)  
**Service Area:** Bacacay, Albay (Mainland & Island Barangays)  
**Default Station Headquarters:** `7R96+J8H, Bacacay, Albay` (`13.269063, 123.810859`)  
**Covered User Roles:** Administrator (Web/Desktop Portal), Delivery Driver (Mobile App), Customer (Mobile App)

---

## Table of Contents

- [1. System Overview & Getting Started](#1-system-overview--getting-started)
  - [1.1 Platform & Role Separation](#11-platform--role-separation)
  - [1.2 Recommended Requirements](#12-recommended-requirements)
  - [1.3 End-to-End Order Lifecycle](#13-end-to-end-order-lifecycle)
  - [1.4 Shared Security & Account Rules](#14-shared-security--account-rules)
- [2. Administrator User Manual (Admin Management Console)](#2-administrator-user-manual-admin-management-console)
  - [2.1 Logging In & Password Recovery](#21-logging-in--password-recovery)
  - [2.2 Navigating the Admin Console](#22-navigating-the-admin-console)
  - [2.3 Dashboard (`System Performance Overview`)](#23-dashboard-system-performance-overview)
  - [2.4 Orders Management (`Orders Log`)](#24-orders-management-orders-log)
  - [2.5 Delivery Defect & Swap Claims](#25-delivery-defect--swap-claims)
  - [2.6 Deliveries Fleet (`Fleet & Deliveries Command Center`)](#26-deliveries-fleet-fleet--deliveries-command-center)
  - [2.7 User Management](#27-user-management)
  - [2.8 Inventory & Stock Tracking](#28-inventory--stock-tracking)
  - [2.9 Payments Transactions](#29-payments-transactions)
  - [2.10 Analytics & Reports](#210-analytics--reports)
  - [2.11 AquaBot AI Management Desk](#211-aquabot-ai-management-desk)
  - [2.12 System Settings & Regulatory Permits](#212-system-settings--regulatory-permits)
- [3. Delivery Driver User Manual (Mobile App)](#3-delivery-driver-user-manual-mobile-app)
  - [3.1 Account Access, Login & GPS Permissions](#31-account-access-login--gps-permissions)
  - [3.2 Navigating the Driver App](#32-navigating-the-driver-app)
  - [3.3 Driver Dispatch Dashboard](#33-driver-dispatch-dashboard)
  - [3.4 Live GPS Navigation Map & Completing Deliveries](#34-live-gps-navigation-map--completing-deliveries)
  - [3.5 Gallon Collection & Container Returns](#35-gallon-collection--container-returns)
  - [3.6 Trip Duty History](#36-trip-duty-history)
  - [3.7 Communication & AI Dispatch Support](#37-communication--ai-dispatch-support)
  - [3.8 Vehicle, Profile & Security Settings](#38-vehicle-profile--security-settings)
- [4. Customer User Manual (Mobile App)](#4-customer-user-manual-mobile-app)
  - [4.1 Downloading the App, Registration & Login](#41-downloading-the-app-registration--login)
  - [4.2 Navigating the Customer App](#42-navigating-the-customer-app)
  - [4.3 Customer Portal Dashboard](#43-customer-portal-dashboard)
  - [4.4 Ordering Fresh Water (`Order Water`)](#44-ordering-fresh-water-order-water)
  - [4.5 Paying with GCash (Xendit Checkout)](#45-paying-with-gcash-xendit-checkout)
  - [4.6 Tracking Deliveries, Cancelling Orders & Refunds (`My Deliveries`)](#46-tracking-deliveries-cancelling-orders--refunds-my-deliveries)
  - [4.7 Reporting Delivery Issues & Redeeming Free Swaps](#47-reporting-delivery-issues--redeeming-free-swaps)
  - [4.8 Payment History](#48-payment-history)
  - [4.9 AquaBot AI Support & Live Chat](#49-aquabot-ai-support--live-chat)
  - [4.10 Profile, Permanent Pin & Account Security (`Settings`)](#410-profile-permanent-pin--account-security-settings)
- [5. Troubleshooting & Quick Reference](#5-troubleshooting--quick-reference)

---

## 1. System Overview & Getting Started

The **JJAASS Water Market** system digitizes water refilling station operations across Bacacay, Albay by connecting station administrators, delivery drivers, and customers in real time.

### 1.1 Platform & Role Separation

The system enforces strict role-based portal access:

| User Role | Designated Platform | Account Creation Method | Access Rule |
|---|---|---|---|
| **Administrator** | **Admin Panel** (Web Browser / Windows Desktop) | Created by an existing Administrator in **User Management** | Blocked from logging in to the Mobile App (`Access Restricted`) |
| **Delivery Driver** | **Mobile App** (Android APK) | Created by an Administrator in **User Management** | Blocked from logging in to the Admin Panel (`Access Restricted`) |
| **Customer** | **Mobile App** (Android APK) | Self-registration (`Sign Up` / `Continue with Google`) or created by an Admin | Blocked from logging in to the Admin Panel (`Access Restricted`) |

### 1.2 Recommended Requirements

- **Admin Panel (Web / Desktop):** Modern web browser (Google Chrome, Microsoft Edge, Firefox) or Windows Desktop, stable internet connection, screen width of `1100px` or wider recommended for the full desktop sidebar layout (smaller screens automatically adapt to a slide-out navigation drawer).
- **Mobile App (Customer & Driver):** Android smartphone with internet connectivity (Wi-Fi or Mobile Data), **Location / GPS Services enabled** (required for Customer map pinning and Driver live GPS tracking), and Camera/Gallery access (for profile photos and defect claim photo evidence). Google Maps or Waze is recommended for Driver turn-by-turn voice navigation.

### 1.3 End-to-End Order Lifecycle

```mermaid
flowchart LR
    P["Pending<br/>(Customer Placed)"] -->|"Admin Confirms"| C["Confirmed<br/>(Ready for Dispatch)"]
    C -->|"Admin Assigns Rider"| A["Assigned<br/>(Driver Invited)"]
    C -->|"Driver Accepts Open Job"| O["On Delivery<br/>(Live GPS Active)"]
    A -->|"Driver Accepts Job"| O
    O -->|"Driver Marks Delivered"| D["Completed<br/>(Delivered & Paid)"]
    P -->|"Customer or Admin Cancels"| X["Cancelled"]
    C -->|"Admin Cancels"| X
    D -->|"Customer Reports Defect"| CL["Claim Pending"]
    CL -->|"Admin Approves"| SW["Swap Approved<br/>(Free Credit on Next Order)"]
```

### 1.4 Shared Security & Account Rules

- **Email Verification:** New email/password accounts must click the verification link sent to their Gmail inbox before signing in.
- **Login Brute-Force Lockout:** After **3 consecutive failed login attempts**, the account is temporarily locked for **3 minutes (`03:00`)**. Inputs and sign-in buttons remain disabled until the countdown finishes.
- **OTP Reset Lockout:** In the **Forgot Password** modal, **5 failed OTP verification attempts** trigger a **5-minute (`05:00`)** security lockout.
- **30-Day Password Change Cooldown:** Changing your password from **Settings → Change Password** is allowed **once every 30 days**. If you are within the cooldown period, the system displays the remaining days and the next eligible date.
- **Human Verification:** Admin Login and Customer Registration include **Google reCAPTCHA v2** (`I'm not a robot`) to block automated bots.

---

## 2. Administrator User Manual (Admin Management Console)

The Admin Panel provides full operational control over orders, fleet dispatch, user accounts, inventory, borrowed containers, payments, financial reports, audit logs, AI management assistance, and station compliance permits.

### 2.1 Logging In & Password Recovery

#### Signing In
1. Open the **JJAASS Water Market Admin Management Console** in your browser or desktop app.
2. Enter your administrator **Email Address** and **Password** (minimum 6 characters).
3. Complete the **Human Verification** box (check **`I'm not a robot`**, or click the refresh icon for a `New challenge`).
4. Click **`Sign In`**, or click **`Continue with Google`** to sign in using your registered Admin Google account.

> **Note:** Public self-registration is disabled on the Admin Panel. Customer and Driver accounts attempting to sign in here will be signed out automatically and shown an **Access Restricted** notice.

#### Resetting a Forgotten Admin Password
1. On the Login screen, click **`Forgot Password?`**.
2. **Step 1:** Enter your **Registered Email** and click **`Send Verification Code`**. *(Only accounts with the `Administrator` role can reset through the Admin Console.)*
3. Check your email inbox for the 6-digit OTP verification code.
4. **Step 2:** Enter the **Verification OTP Code**, **New Password** (6+ characters), and **Confirm New Password**.
5. Click **`Save & Reset Password`**.

#### Logging Out
- Click the red **`Log Out`** button at the bottom of the left sidebar (or tap the **Log Out** icon in the top bar on smaller screens).

---

### 2.2 Navigating the Admin Console

On desktop screens (`>= 1100px`), the Admin Console shows a persistent **Left Sidebar** and a **Top Header Bar**. On narrower screens, tap the top-left menu button to open the slide-out drawer.

#### Sidebar Modules
| Menu Item | Page Title | Purpose |
|---|---|---|
| **Dashboard** | `System Performance Overview` | KPI summary, revenue trend chart, recent orders, and quick shortcuts |
| **Orders** | `Orders Management` | Manage orders, create walk-in/delivery orders, and resolve defect claims |
| **Deliveries** | `Deliveries Fleet` | Live Mapbox fleet GPS monitor, rider dispatch, and weekly collections |
| **User Management** | `User Management` | Create and manage Administrator, Driver, and Customer accounts |
| **Inventory** | `Inventory & Stock Tracking` | Manage products, pricing, stock levels, borrowed gallons, and restock logs |
| **Payments** | `Payments Transactions` | Track revenue, mark COD paid, verify GCash, and process refunds |
| **Reports** | `Analytics & Reports` | Generate Daily/Weekly/Monthly/Annual CSV & PDF reports and audit logs |
| **AI Chat Support** | `AquaBot AI Support` | Operational AI assistant for inventory, analytics, routes, and FAQs |
| **Settings** | `System Settings` | Admin profile, Station HQ coordinates, password security, and permits |

#### Top Header Tools
- **Global Smart Search (`Search anything...`):** Type keywords such as `orders`, `inventory`, `payments`, `users`, `reports`, `permits`, an Order ID (`#ORD-...`), or a customer name and press **Enter** to jump straight to the matching module.
- **System Notifications Bell:** Displays a red unread count badge for live system events (new orders, confirmations, rider assignments, completed deliveries, payments, cancellations, and new user registrations). Click to open **System Notifications**, click **`Mark All Read`**, or click an order alert to jump directly to **Orders**.
- **Customer & Driver Communication Hub (Chat Icon):** Opens a two-pane live messaging console (`760×520`):
  - **Left Pane (`Live Conversations`):** Browse active threads or click **`New Chat`** to search and message any registered Customer or Driver.
  - **Right Pane:** Send real-time replies, click **`Load older messages`** to view history, use **`Select Messages`** (or long-press a bubble) to **`Delete Selected`**, or click **`Delete All Messages`** to clear a thread.
  - *Audit Lock:* Order-linked chats automatically lock once an order is `Completed` or `Cancelled` (*"Transaction completed. Chat history is locked for audit records."*).
- **Admin Profile Avatar:** Click your profile photo in the top-right corner to open the **Profile Photo** dialog (`Choose Photo` up to 3 MB, `Remove`, `Save Photo`).

---

### 2.3 Dashboard (`System Performance Overview`)

The Dashboard gives an at-a-glance health check of station operations:
- **4 KPI Cards:** `Total Orders`, `Active Deliveries`, `Total Users`, and `Total Revenue`.
- **Sales Overview Chart:** Interactive Bezier line chart showing revenue trends. Tap data points to inspect exact totals, and use **`Select Timeframe`** to switch between `This Week (Mon-Sun)`, `Last 7 Days`, `This Month`, and `All Time (6 Months)`.
- **Recent Orders & Details Table:** Lists the latest orders with ID, Customer, Products, Address, Status, Total, and Date, plus **`View All`** / **`View All Orders`** links.
- **Quick Actions:** One-click shortcuts for `New Order`, `Users & Roles`, `New Delivery`, `Add Inventory`, `View Reports`, `Payments`, `AI Support`, and `Settings`.
- **Mini AquaBot Card:** Type a quick question and send to jump directly into the **AquaBot AI Support** workspace.

---

### 2.4 Orders Management (`Orders Log`)

The **Orders** screen has two sub-tabs at the top: **`Orders Log`** and **`Delivery Defect & Swap Claims`**.

#### Viewing, Searching & Filtering Orders
- Use the search bar (`Search orders by ID (#COL, #ORD), customer name, address...`) or status filter chips (`All`, `Pending`, `On Delivery`, `Completed`, `Cancelled`).
- Orders are grouped under **`Customer Division: [Customer Name]`** headers.
- Newly submitted `Pending` orders are highlighted with a pulsing orange border.

#### Creating a New Order (Walk-In or Phone Delivery)
1. Click **`New Order`** (top-right).
2. **Step 1 — Order Fulfillment Type:** Choose **`Home Delivery`** or **`Store Pickup`** *(Store Pickup auto-fills the station address and switches COD to `Cash`)*.
3. **Step 2 — Customer Information:** Choose **`Unregistered / Walk-in`** or **`Registered Customer`** (auto-fills saved details). Enter **Customer Full Name**, **Contact Phone Number**, and for Home Delivery select the **Bacacay Barangay (Mainland & Island)** and enter **House No. / Purok / Street**.
4. **Step 3 — Dispatch / Containers:**
   - For *Home Delivery*: Optionally select a driver under **`ASSIGN DELIVERY DRIVER`** (sets initial status to `Assigned`), or leave as `Leave Unassigned (Open for Drivers to Accept)` (sets initial status to `Confirmed`).
   - For *Store Pickup (Registered Customer)*: Toggle **`Borrow Station Containers (Bulk Order)`** if the customer is borrowing Slim or Round jugs, and specify the borrowed counts.
5. **Step 4 — Products & Payment:** Choose the **Water Product**, set **Quantity**, pick **Payment Method** (`Cash`, `GCash`, or `Cash on Delivery (COD)`), and set **Payment Status** (`Pending` or `Paid`).
6. Click **`Confirm & Create Order`**. If `GCash` + `Pending` is chosen, the **GCash Payment** QR/checkout modal opens immediately.

#### Processing Existing Orders
- **`Confirm Order`** *(on `Pending` orders)*: Confirms the order and moves it to `Confirmed`.
- **`Assign Rider`** *(on `Confirmed` delivery orders)*: Opens **`Dispatch Order Delivery`** to select an available driver and dispatch the order.
- **`Complete Order`** *(on `Confirmed` walk-in/store pickup orders)*: Marks the pickup order as `Completed`.
- **`Scan QR`** *(on Pending GCash orders)*: Opens the Xendit GCash QR modal so the customer can scan and pay.
- **`Live Chat`**: Opens the Communication Hub directly on that order's conversation thread.
- **`Delete Order`**: Permanently deletes the transaction after confirming **`Delete Permanently`**.

#### Danger Zone: Clearing All Transactions
Clicking **`Clear All`** opens the **`Clear All Transactions`** safeguard dialog:
1. Re-enter your **Admin Password** (verified against Supabase Auth).
2. Type the exact confirmation phrase **`DELETE ALL`**.
3. Confirm to proceed. The system automatically downloads a JSON backup file (`jjaass_pre_clear_backup_<timestamp>.json`) before wiping all orders, deliveries, collection jobs, payments, and defect claims, and records the action in `admin_audit_logs`. *(User accounts, inventory items, and settings remain intact.)*

---

### 2.5 Delivery Defect & Swap Claims

Switch to the **`Delivery Defect & Swap Claims`** sub-tab inside **Orders** (a red **`X New`** badge alerts you whenever pending claims need review).

1. **Filter Claims:** Use the search bar or filter chips (`Active`, `Pending`, `Approved`, `Done & History`).
2. **Inspect Evidence:** Review the Claim ID (`#CLM-...`), Order ID, customer details, issue category (e.g., `Seal Damaged`, `Murky / Unclean Water`, `Container Leak`, `Broken / Missing Cap`), affected gallon count, and description. Click the **`Photo Evidence`** thumbnail to open the enlarged high-resolution preview.
3. **Take Action on Pending Claims:**
   - **Approve Swap:** Click **`Accept & Issue Swap (N Gallons)`**. The customer receives a real-time notification and `N` free replacement swap credits redeemable at `₱0` on their next order.
   - **Decline Claim:** Click **`Decline Claim`**, pick one of the 5 quick decline reasons (e.g., *Defect not visible in photo evidence*, *Normal container wear (seal unbroken)*, *No leak detected on inspection*) or enter a custom reason, and click **`Confirm Decline`**.
4. **Close Approved Claims:** Once an approved replacement swap has been fulfilled, click **`Complete Transaction & Dismiss`** to move the claim to `Done & History`.

---

### 2.6 Deliveries Fleet (`Fleet & Deliveries Command Center`)

Monitor active riders and manage dispatch routes in real time:
- **Map Style Toggle:** Switch between **`Vector Map`** (Mapbox Streets) and **`Satellite Dark`**.
- **4 Fleet KPI Cards:** `Active On Route`, `Riders Online`, `Pending Dispatch`, and `Delivered Today`.
- **Live Fleet GPS Route Monitor:**
  - Displays Station HQ (`7R96+J8H`), color-coded order pins (Dark Navy = Selected, Green = Completed, Blue = Active, Amber = Pending), live motorbike rider pins, and road-snapped Mapbox Directions polylines.
  - Use **`+` / `-`** to zoom, **Recenter Route** to fit the active route, **`Clear Selection`** to unfocus an order, or **`Help`** to open AquaBot.
  - The bottom overlay shows the selected order's estimated arrival time (**ETA**), delivery status, rider details, and a shortcut to chat.
- **Delivery Assignments & Live Feed:**
  - Filter by `All Deliveries`, `On Route`, `Pending`, `Completed`, or `Today's Feed`.
  - Use row actions: **`Track`** (focuses order on map), **`Confirm`**, **`Assign Rider`** / **`Reassign`** (opens `Dispatch Order Delivery`), or **`Delivered`** (manually completes an active delivery).
- **`Schedule Weekly Collection`:** Click the top-right button to dispatch empty-gallon collection jobs to a driver (see [Section 2.8](#28-inventory--stock-tracking)).

---

### 2.7 User Management

Manage all registered users from a single screen:
- **Search & Filter:** Search by name or email, or filter via **`Filter by Role`** (`All Roles`, `Administrators`, `Drivers`, `Customers`).
- **View Full User Profile:** Click any user card to expand their avatar, full name, email, phone number, registered address, registration date/time, and User ID.

#### Creating a New Account (Customer, Driver, or Administrator)
> **Important:** This is the **only** way to create new **Driver** and **Administrator** accounts.

1. Click **`Create Account`**.
2. Select the role button: **`Customer`**, **`Driver`**, or **`Admin`**.
3. Fill in **`Full Name *`**, **`Email Address *`**, **`Initial Login Password *`** (default pre-filled `Pass1234!`, minimum 6 characters), and **`Phone Number (Optional)`**.
4. Select **`Bacacay Barangay (Mainland & Island)`** *(required for Customers, optional for Drivers, hidden for Admins)* and enter **`House No. / Purok / Street`** (or `Assigned Area / Vehicle` for Drivers).
5. Click **`Create Customer` / `Create Driver` / `Create Admin`**. Provide the login credentials securely to the driver or admin.

#### Deleting Accounts & Role Protection
- Click the **`⋮`** menu on a user card and select **`Delete Customer Account`**, **`Delete Driver Account`**, or **`Delete Admin Account`**, then confirm **`Delete Permanently`**.
- **Protection Rules:** User roles are fixed after creation, and your currently active Admin account shows a **Lock icon** (`Active Admin Account (Protected - Cannot be deleted)`) to prevent accidental self-lockout.

---

### 2.8 Inventory & Stock Tracking

The Inventory module tracks water products, station container reserves, customer-borrowed gallons, and restock history.

#### Hero Stock Overview
- **Purified Water Banner:** Primary refill product (`₱30.00 / refill` default) — marked **`Always Available`** (unlimited supply).
- **Container Reserve Cards:** Real-time stock bars for **`5-Gallon Slim Container`** and **`5-Gallon Round Container`**, color-coded (`In Stock`, `Low Stock`, `Out of Stock`) alongside an amber **`Borrowed: N Gallons`** counter.

#### Sub-tab 1: `Products & Inventory Stock`
- **Bulk Pricing & Stock Editor:** Click **`Set All Stock Levels`** to edit Stock, Max Capacity, and Unit Price (`₱`) across all items in one table, then click **`Save All Levels`**.
- **Add a New Product:** Click **`Add Product / Item`**, choose **Category** (`Water Product / Refill`, `Container & Jug Reserve`, `Accessory & Parts`) and **Customer App Order Placement** (`5-Gallon Refill` vs. `Standalone Product`), fill in Name, Price, Unit, Stock, Max Capacity, Description, Theme Color, and optionally upload a Product Image.
- **Per-Item Actions:**
  - **Change Photo:** Click the product thumbnail to upload a compressed image from your computer.
  - **`Set Stock & Capacity` (Tune icon):** Update current stock, max capacity, and unit price.
  - **`Restock` (Cart icon):** Add incoming inventory using quick chips (`+5`, `+10`, `+15`, `+25`, `+50`, `+100`) or a custom amount, then click **`Confirm Restock`**.
  - **`Edit Details` (Pencil icon):** Modify product specifications, category, placement, or image.
  - **`Delete Item` (Trash icon):** Remove custom items. *(The 4 core items — `Purified Water`, `19L Water + New Container (Set A)`, `5-Gallon Slim Container`, and `5-Gallon Round Container` — are protected from deletion.)*

#### Sub-tab 2: `Customer Borrowed Gallons Log`
- Filter by `All Records`, `Currently Holding Gallons`, `Returned Gallons`, `Slim Gallons`, or `Round Gallons`.
- **`Dispatch to Driver` / `Reassign`:** Opens **`Schedule Weekly Gallon Collection`**. Choose **`ALL BORROWERS — Weekly Full Route`** (batch dispatches every active borrower at once) or a single customer, pick a **Driver / Rider**, select the **Weekly Schedule / Timing**, confirm Slim/Round targets, and click **`Dispatch Route`** / **`Dispatch Task to Driver`**. *(Dispatching unlocks the collection logging buttons in the Driver App.)*
- **`Return Gallons`:** Manually log returned empty containers handed directly to the station. Confirming automatically increments live container stock and writes a `Return Restock` audit log.

#### Sub-tab 3: `Restock Activity History`
- Displays the chronological **`Restock & Inventory Audit Trail`** showing every `Admin Restock` and `Return Restock`, stock before/after change, quantity added, actor, notes, and timestamp.

---

### 2.9 Payments Transactions

Monitor cash flow, confirm settlements, and handle refunds in real time:
- **4 Financial Summary Cards:** `Total Revenue (Paid)`, `GCash Collected`, `COD Collected`, and `Pending Settlement`.
- **Search & Filters:** Search by TXN Ref, Order #, or Customer, or filter by `All`, `GCash`, `Cash on Delivery`, `Paid`, `Pending`, `Refund Pending`, and `Refunded`. Click **`Refresh Feed`** anytime to force-sync.
- **Settling Pending COD/Cash Orders:** Click the green **`Mark Paid`** button on any non-cancelled `Pending` transaction.
- **Processing Refunds (`Refund Pending` or Cancelled `Paid` orders):**
  - Click **`Issue Refund`** → confirm to trigger an automatic **Xendit Refund**. If automatic refund is unavailable, a fallback dialog (**`Xendit / GCash Refund`**) provides an **`Open Xendit Dashboard`** link, a field for **`GCash / Xendit Refund Reference #`**, and a **`Mark Refunded`** button.
  - Click **`Decline`** to reject a refund request (updates payment status to `Refund Declined`).

---

### 2.10 Analytics & Reports

The **Reports** module has two sub-tabs:

#### Sub-tab 1: `Financial Reports`
1. Click **`Change Date`** to choose a reference date, and pick an interval tab: **`Daily`**, **`Weekly`**, **`Monthly`**, or **`Annually`**.
2. Review the 4 summary metrics (`Total Revenue`, `Completed Orders`, `Average Order Value`, `Popular Water`), the **Income Distribution & Breakdown** bar chart (6-hour blocks for Daily, Sun–Sat for Weekly, Weeks 1–5 for Monthly, Q1–Q4 for Annually), and the **Contributing Orders** list. *(Excludes Gallon Collection jobs, Cancelled, Refunded, and Refund Pending transactions.)*
3. **Export Reports:**
   - **`Export CSV`:** Downloads `Sales_Report_<interval>_<date>.csv` (13 columns including Order ID, customer details, water type, quantity, pricing, payment method/status, and timestamps).
   - **`Download PDF`:** Downloads a formatted A4 PDF (`Sales_Report_<interval>_<date>.pdf`) titled **JJAASS WATER SYSTEM — Sales & Financial Statements — INCOME REPORT** with summary cards, itemized transaction breakdown, and an authorized signature block.

#### Sub-tab 2: `Transaction Audit Log`
- Provides an immutable chronological log of system transaction events (`transaction_audit_logs`, up to 500 events per period).
- Switch periods (**`Day`**, **`Week`**, **`Month`**, **`Year`**), step forward/backward with **`<`** / **`>`**, filter by event type (`All Events`, `Order Placed`, `Status Changed`, `Payment Updated`, `Driver Assigned`, `Cancelled`, `Deleted`), search by Order ID/TXN/actor, and click **`Export CSV`** to download `Transaction_Audit_Log_<period>.csv`.

---

### 2.11 AquaBot AI Management Desk

The **AI Chat Support** tab connects you to **AquaBot**, an AI assistant with live, admin-scoped context of your station's revenue, inventory, orders, drivers, claims, and compliance permits.
- **Quick Inquiry Guide (FAQs):** Expand any of the 6 categories (`Inventory & Bulk Reservoir`, `Dispatching & Drivers`, `Revenue & Sales Analytics`, `Accounts, Roles & Security`, `Defect Claims, Permits & All Roles`, and `Mga Tanong sa Filipino`) and tap a preset prompt.
- **Bilingual Support:** Ask questions in **English, Filipino (Tagalog), or Taglish** — AquaBot automatically responds in the matching language.
- **Route Optimization:** Ask AquaBot to optimize routes (e.g., *"optimize route"* or *"pinakamainam na ruta"*) to generate an ordered delivery sequence from Station HQ.
- Click **`Reset Conversation`** to start a fresh thread.

---

### 2.12 System Settings & Regulatory Permits

The **Settings** screen is divided into two sub-pages:

#### Page 1: `Profile & Station`
- **Administrator Profile:** Click **`Change Photo`** to update your avatar (up to 3 MB), edit **Admin Full Name**, **Admin Contact Phone**, and **Station Email Address**, then click **`Save Profile Changes`**.
- **Business Origin Coordinates (Station HQ):** Edit **Plus Code / Station Address**, **Station Latitude**, and **Station Longitude** (must fall within Albay bounds: Lat `12.0–15.0`, Lng `122.0–125.0`), then click **`Save Station Origin`**. Click **`Reset to 7R96+J8H`** to restore the default station coordinates (`13.269063, 123.810859`).
- **Account Password:** Click **`Change Password`** to open the password update dialog (subject to the **30-day cooldown**). Enter your **Current Password**, **New Password** (6+ chars, different from current), and **Confirm New Password**, then click **`Update Password`**.

#### Page 2: `Regulatory Permits`
Maintain official station compliance documents that are also displayed transparently to customers in the Mobile App (`Water Safety & Quality Certifications`):
1. `Mayor's / Business Permit (LGU Albay)`
2. `DOH Sanitary Permit & Health Certificates`
3. `Physical & Chemical Laboratory Water Test`
4. `DTI Business Name Registration Certificate`
5. `Fire Safety Inspection Certificate (FSIC)`

- **Upload / Replace:** Click **`Upload`** or **`Replace`**, select an image (`PNG`, `JPG`, `JPEG`, or `WebP`, max **5 MB**), pick the **Permit Expiry Date**, and click **`Save & Certify Permit`**. (Logged in `admin_audit_logs`.)
- **View:** Click **`View`** on any uploaded permit to inspect the full-resolution certificate, category, upload date, and expiry date.
- **Erase:** Click **`Erase`** and confirm **`Erase Document`** to clear an outdated certificate (resets status to `Missing / Expired`).

---

## 3. Delivery Driver User Manual (Mobile App)

The Driver interface in the **JJAASSApp Mobile Application** equips delivery personnel to accept dispatches, broadcast live GPS location, navigate to pinned customer homes, collect empty borrowed gallons, communicate with customers and Station Admin, and track completed trips.

### 3.1 Account Access, Login & GPS Permissions

#### Obtaining a Driver Account
- **Driver self-registration is disabled.** Your Station Administrator will create your Driver account in the Admin Panel and provide your email and initial password.

#### Signing In
1. Open **JJAASSApp** on your Android phone.
2. Enter your **Email Address** and **Password**, then tap **`Sign In`** (or tap **`Continue with Google`** if linked to your Google account).
3. The app automatically detects your `Driver` role and opens the **Driver Dispatch Dashboard**.
4. **Grant Location Permission:** When prompted by Android, allow **Location Access** (`While using the app` or `Allow all the time`) and keep device GPS turned **ON** so customers and the Admin Panel can track your live delivery route.

#### Resetting a Forgotten Password
1. Tap **`Forgot Password?`** on the Login screen.
2. Enter your **Registered Email** and tap **`Send Verification Code`**.
3. Enter the 6-digit **Verification OTP Code** sent to your email, enter and confirm your **New Password** (6+ characters), and tap **`Save & Reset Password`**.

---

### 3.2 Navigating the Driver App

- **Navigation Drawer (Menu):** Tap the top-left hamburger icon (`☰`) to switch between screens:
  1. **Dashboard** (`Driver Dispatch Dashboard`)
  2. **Deliveries Map** (`Live GPS Navigation Map`)
  3. **Gallon Collection** (`Gallon Collection`)
  4. **Duty History** (`Trip Duty History`)
  5. **Station Admin Desk** *(displays red unread badge)*
  6. **AI Chat Support** (`AI Support Dispatch`)
  7. **Settings** (`Vehicle & Profile Settings`)
  - **Log Out** (red button at the bottom of the drawer)
- **Top Bar Avatar:** Tap your circular profile photo on the top-right to jump straight to **Settings**.
- **Pull-to-Refresh:** Swipe down on any screen to manually sync fresh orders and inventory.
- **Floating Chat Head (`DraggableChatFab`):** Drag the floating navy chat bubble anywhere along the left or right edge of your screen. A red badge displays unread messages from Customers or Station Admin; tap it anytime to open **Live Chat**.
- **Back Button:** Pressing Android Back on any sub-tab returns to **Dashboard**; pressing Back twice within 2 seconds on the Dashboard exits the app.

> **Note on Duty & GPS Status:** There is no manual Online/Offline switch. Live GPS broadcasting starts automatically as soon as you accept a delivery or collection job, and stops automatically once all active jobs are completed.

---

### 3.3 Driver Dispatch Dashboard

1. **Operational Stat Cards:** View counts of **`Active`** deliveries in progress, **`Invitations`** waiting to be accepted, and **`Completed`** trips.
2. **Active Deliveries Banner:** Appears whenever you have active stops; tap **`View Map`** to jump directly to the live navigation map.
3. **Available Job Invitations:**
   - Each card displays Customer Name, `Ref #ORD-...`, address, items summary, distance, and helpful badges:
     - **`Assigned directly to you by Admin`** (gold star badge for direct admin dispatches)
     - **Payment Badge:** **`₱X.XX • COD`** (amber — collect cash), **`₱X.XX • Paid`** (blue — already paid via GCash), or **`Collection`** (green — empty gallon pickup)
     - **Container Badge:** Shows `Borrowing: ...`, `💧 Refill (Customer Owns Jugs)`, or `Weekly Collection • Target`
   - **Accept a Single Job:** Tap **`Accept Job`** (water delivery — switches to **Deliveries Map**) or **`Accept Task`** (collection job — switches to **Gallon Collection**).
   - **Accept Multiple Jobs at Once:** Tap the green **`Accept All (N)`** button, review total deliveries and transaction value in the confirmation dialog, and tap **`Confirm & Accept All`**.
4. **Quick Actions Grid:** Fast shortcuts to `Deliveries Map`, `Gallon Collection`, `Duty History`, `Driver Support`, `Message Admin`, and `Settings`.
5. **App Download QR Card:** Check for and download the latest Android APK update (`Check Update` / `Download APK`).

---

### 3.4 Live GPS Navigation Map & Completing Deliveries

Open **Deliveries Map** whenever you have one or more active stops.

#### Live Route Map & Multi-Stop Switching
- **Multi-Stop Selector Chips:** If you accepted multiple deliveries, tap any **`Stop N (Delivery): [Customer]`** or **`Stop N (Collect): [Customer]`** chip above the map to switch the focused route.
- **Map Display:** Shows Station HQ (`HQ • 7R96+J8H`), your live motorbike pin (updating every 5 meters of movement + 5-second background heartbeat), the customer's destination pin, road-snapped route polyline, **`Live GPS • X.X km`** pill, and an **ETA Card** with estimated arrival minutes.
- **Recenter / Help / Chat:** Tap the circular GPS icon to recenter the map, tap **`Help`** to open AquaBot, or tap **`Chat with customer`** at the bottom of the map card to message the focused customer directly.

#### Using Turn-by-Turn Navigation & Calling the Customer
1. Scroll to the active stop card below the map (focused stop shows a **`NAVIGATING`** badge; non-focused stops have a **`Focus Map`** button).
2. Read any yellow **`📝 Note:`** left by the customer.
3. **Watch for Defect Swap Alerts:** If a purple banner reads **`🔁 DEFECT SWAP: Bring replacement container & collect defective gallon from customer`**, make sure you load the replacement gallon and retrieve the defective container.
4. Tap **`Navigate`** to open the **Driver Navigation** bottom sheet showing the customer's address and exact GPS coordinates:
   - Tap **`Navigate with Google Maps (Voice Directions)`** to launch turn-by-turn driving navigation.
   - Tap **`Navigate with Waze`** to navigate with Waze.
   - Tap **`Call Customer ([phone])`** to launch your phone dialer immediately.

#### Collecting Payment & Marking Delivered
1. Check the payment badge on the stop card:
   - **`₱X.XX • Collect COD` (Amber):** Collect the exact cash amount from the customer upon handover.
   - **`₱X.XX • Paid GCash` (Blue):** Already verified online via Xendit — **do not collect cash**.
2. Hand over the water containers (and retrieve any defective jug if flagged for swap).
3. Tap **`Delivered`** on the stop card.
   - The order immediately transitions to **`Completed`** (`Paid`), updates the customer and Admin Panel in real time, and moves focus to your next active stop (or stops GPS broadcasting and returns to **Dashboard** if all stops are done).

---

### 3.5 Gallon Collection & Container Returns

Use the **Gallon Collection** tab to retrieve borrowed station containers from customers.

- **Top Stats:** Track **`Today's Collected`**, **`Active Customers with Jugs`**, and **`Total Gallons in Field`**.
- **Search:** Filter borrowers by customer name, phone, address, or Transaction ID.
- **Understanding the Dispatch Lock:**
  - If the Admin has **not** scheduled a weekly collection route for you yet, cards show a locked button **`🔒 Awaiting Admin Job Order`**.
  - Once the Admin dispatches a collection task or weekly route, a green **`🌟 Weekly Route Active`** banner appears and cards unlock with **`Log Return / Collect Gallons`**.
- **Logging Returned Gallons:**
  1. Tap **`Log Return / Collect Gallons`** (or **`Collect Gallons`** from the Deliveries Map).
  2. In the **`Collect Returned Gallons`** dialog, review how many Slim/Round jugs the customer owes.
  3. Enter **`5-Gallon Slim Containers Collected`**, **`5-Gallon Round Containers Collected`** (partial returns are supported — you must enter at least 1 gallon total), and optional **`Notes / Container Condition`**.
  4. Tap **`Confirm Collection`**. The system immediately adds the returned jugs back into Station Inventory, deducts the customer's borrowed balance, and completes the collection task.

---

### 3.6 Trip Duty History

Open **Duty History** (`Trip Duty Log Sheet`) to review all completed work, divided into:
1. **`Delivered Orders`**
2. **`Gallon Collections`**

Tap any trip row to open a details dialog showing **Type**, **Items**, **Payment**, **Destination**, and **Completed** timestamp.

---

### 3.7 Communication & AI Dispatch Support

#### Real-Time Live Chat Modal
Tap the **Floating Chat Head** or **`Chat with customer`** to switch between:
- **`Station Dispatch Desk`** (direct live channel with Station Admin)
- **Direct Customer Channels** (one persistent thread per assigned customer)

You can load older messages, retry failed messages by tapping **`Failed to send • Tap to retry`**, select specific messages to delete (**`Select Messages`** → **`Delete Selected`**), or clear a thread (**`Delete All Messages`**).

#### Inline Station Admin Desk (Quick Alerts)
Opening **Station Admin Desk** from the Drawer or tapping **`Message Admin`** on the Dashboard gives you quick one-tap alert chips when starting a thread:
- **`🚨 Traffic Delay Alert`**
- **`📍 Clarify Address`**
- **`💧 Need Refill Stock`**

#### AquaBot AI Support & Built-In Route Optimizer
Open **AI Chat Support** to ask operational questions in English or Filipino, browse the 6 Driver FAQ categories, or ask AquaBot to **optimize your route** (e.g., *"optimize route"* or *"best route sequence"*). AquaBot runs a Nearest-Neighbor route optimizer from Station HQ across all your active stops and returns the shortest stop order with distances and estimated travel times. Complex or admin-only questions are automatically forwarded to Station Admin.

---

### 3.8 Vehicle, Profile & Security Settings

Open **Settings** and use the 3 top chips:
1. **`Profile & Photo`:** Tap **`Change Photo`** (or your avatar) to take a selfie with the **`Camera`**, pick from **`Gallery`** (max 3 MB), **`Remove`**, and **`Save Photo`**.
2. **`Vehicle Details`:** Choose your **`Registered Vehicle Type`** (`Motorcycle with Rack`, `Sidecar / Tricycle`, or `Delivery Truck`), enter your **`Plate Number`**, and tap **`Save Details`**.
3. **`Account Security`:** Tap **`Change Password`** to update your password (available once every **30 days**; requires your current password and a new 6+ character password).

---

## 4. Customer User Manual (Mobile App)

The Customer interface in **JJAASSApp** lets residents and businesses in **Bacacay, Albay** order purified water refills, sets, and station products, pin their exact home on a map, pay via COD or GCash, watch their rider arrive on a live GPS map, report defective gallons for free replacement swaps, and chat with AquaBot, Station Admin, or their rider.

### 4.1 Downloading the App, Registration & Login

#### Installing JJAASSApp (Android)
- Scan the **Download JJAASSApp (Android APK)** QR code or tap **`Download APK`** to install the latest release of `JJAASS-Water-Market.apk` on your Android device.

#### Creating a Customer Account
1. Open **JJAASSApp** and tap **`Sign Up`** at the bottom of the Login screen.
2. Enter:
   - **`Full Name`**
   - **`Gmail Address`** *(must be a valid `@gmail.com` address)*
   - **`Password`** *(minimum 6 characters)*
3. Complete **`Human Verification`** by tapping **`I'm not a robot`** and solving the Google reCAPTCHA challenge.
4. Tap **`Create Account`** — or tap **`Continue with Google (Verified Gmail)`** for one-tap sign-up.
5. **Verify Your Gmail:** Open your Gmail inbox and click the confirmation link sent by the system before signing in.

#### Signing In & Forgot Password
- **Sign In:** Enter your verified **Email Address** and **Password**, then tap **`Sign In`** (or use **`Continue with Google`**).
- **Forgot Password:** Tap **`Forgot Password?`**, enter your **Registered Email**, tap **`Send Verification Code`**, then enter the 6-digit **Verification OTP Code** from your email along with your new password and tap **`Save & Reset Password`**.

---

### 4.2 Navigating the Customer App

- **Slide-Out Navigation Drawer (`☰`):** Tap the top-left menu icon to access:
  1. **Dashboard** (`Customer Portal Dashboard`)
  2. **Order Water** (`Order Fresh Water Delivery`)
  3. **My Deliveries** (`My Deliveries Status`)
  4. **Payment History** (`Payment Transactions History`)
  5. **AI Chat Support** (`AquaBot Support Desk`)
  6. **Settings** (`Profile Settings`)
  - **Log Out** (red button at the bottom of the drawer)
- **Top-Right Profile Avatar:** Tap anytime to jump directly to **Settings**.
- **Floating Chat Head:** Drag the circular navy chat button anywhere vertically (snaps to left or right edge). Tap to open **Live Chat** with Station Admin or your assigned rider.
- **Pull-to-Refresh:** Swipe down to refresh order status, inventory, and GCash payment verification.
- **Real-Time Claim Decision Popups:** When Station Admin accepts or declines a defect claim you submitted, a popup automatically appears displaying the decision and Admin message.

---

### 4.3 Customer Portal Dashboard

Your home screen displays:
- **Unpaid GCash Banner** *(if applicable)*: Tap **`Pay Now`** on any unpaid GCash order to resume checkout immediately.
- **Summary Cards:**
  - **`Active Orders`:** Number of deliveries currently in progress.
  - **`Borrowed Gallons`:** Live counter of station Slim/Round jugs currently on loan to you (`X Gallon(s) on You` or `All Returned`).
- **`Recent Transactions`:** Your last 4 orders with status badges, inline **`Cancel Order`** button (while still `Pending`), and **`View All`** link.
- **`Quick Actions`:** 2×2 shortcuts to `Order Water`, `Track Deliveries`, `Chat Support`, and `Profile Settings`.
- **Mini `AI Chat Support` Card:** Type a quick question to jump straight to AquaBot.
- **`Water Safety & Quality Certifications`:** View official station permits (Mayor's Permit, DOH Sanitary Permit, Physical & Chemical Lab Water Test, DTI Registration, FSIC). Tap any verified certificate to view the full official license and expiry date.
- **`Download JJAASSApp (Android APK)` Card:** Share the QR code or tap **`Check Update`** / **`Download APK`** to stay on the latest version.

---

### 4.4 Ordering Fresh Water (`Order Water`)

Follow these steps to place a water delivery order:

1. **Apply Free Replacement Swap Credit** *(if available)*:
   - If Station Admin approved a defect claim for you, a green **`Approved Replacement Swap: X Free Gallon(s)`** banner appears at the top. Toggle the switch **ON** to deduct the free replacement gallons (`₱0`) automatically from your order total.
2. **Choose `Order Type`:**
   - **`Purified Water Only`** (`Water Refill (Own / Borrow Jugs)`) — default (`₱30.00` refill).
   - **`Select Product`** (`19L + Water Set & Station Items`) — order a brand-new 5-gallon jug filled with purified water (`₱230.00` default; disables borrowing).
3. **Select Jug Types & Quantity (`Max: 150 per item`):**
   - Choose **`5-Gallon Slim`** (`Faucet & Handle`) and/or **`5-Gallon Round`** (`For Dispenser`).
   - Use the **`-`** / **`+`** buttons, or tap the underlined quantity number to open the **`Set Quantity`** dialog (type any number `1–150` or tap preset chips `+1`, `+5`, `+10`, `+25`, `+50`, `+100`, `+150`).
4. **Choose `Container` Option** *(in `Purified Water Only` mode)*:
   - **`Own Jugs`:** Use your own clean containers for refill.
   - **`Borrow Jugs`:** Borrow clean station containers for free (tracked on your Dashboard until collected/returned).
5. **Add `JJAASS Station Products` (Optional):**
   - Scroll horizontally to add any available station accessories or standalone items (you may order these alone or alongside water refills).
6. **Set Your `Delivery Location`:**
   - **Recommended — Permanent GPS Map Pin:**
     1. Tap **`Set Pin`** (or **`Edit Pin`**) to open **`Pin Your Delivery Location`**.
     2. Tap **`Locate Me`** to jump to your current GPS position, or use quick area chips (**`Bacacay (HQ)`**, **`Bacacay Poblacion`**, **`Cagraray Island`**, **`Batan Island`**).
     3. Pan/pinch-to-zoom and tap directly on your house location on land within Bacacay, Albay. *(The map automatically rejects pins placed in the sea/open water or outside Bacacay, Albay.)*
     4. Tap **`Confirm Pinned Location`**. Your pin is saved permanently for all future orders! Optionally add a **`Landmark or House Note`** (e.g., *"Near blue gate, Purok 4"*).
   - **Manual Address Fallback (PSGC):** If you do not set a GPS pin (or expand `Or specify province / city manually`), select your **`Barangay (Bacacay Mainland & Island)`** from the dropdown and enter **`House No. / Street / Purok`**.
7. **Add `Delivery Note / Preference (optional)`:** Up to 200 characters (e.g., *"Leave at the gate, call upon arrival"*).
8. **Select `Payment Method`:** Choose **`Cash on Delivery (COD)`** or **`GCash Mobile Payment`**.
9. **Review & Submit:**
   - Check the **`GRAND TOTAL`** card. *(Orders exceeding 20 containers display a Bulk Order notice for batch/multi-rider dispatch.)*
   - Tap **`Confirm Order Delivery`**. You will be taken straight to **`My Deliveries`** (and if you chose GCash, the GCash checkout modal opens automatically).

---

### 4.5 Paying with GCash (Xendit Checkout)

GCash payments are processed and verified automatically through **Xendit Checkout** — you do **not** need to type a station GCash number or upload a screenshot.

1. When the **`GCash Payment`** sheet opens, review your Order ID and Total Amount.
2. Complete payment using any of these options:
   - Tap **`Open GCash`** (launches automatically on mobile) to authorize payment in the GCash / Xendit checkout page.
   - Tap **`Show QR`** to display a scannable QR code (`Scan with GCash app to pay`).
   - Tap **`Copy Link`** to open the checkout link in another browser or device.
3. Return to **JJAASSApp** — the modal automatically polls for confirmation every **3 seconds** (`Waiting for payment confirmation...`), or tap **`I Have Paid (Verify)`** to check immediately.
4. Once confirmed, the **`Payment Received`** digital receipt appears showing your Order ID, Transaction Ref, Items, `GCash (Verified)`, and Amount Paid. Tap **`Back to Merchant`** to finish.

> **Missed completing GCash right away?** You can tap **`Pay Now`** on the Dashboard banner, **`⚡ Pay GCash`** / **`Verify GCash`** on the order card in **My Deliveries**, or **`⚡ Pay GCash`** in **Payment History**.

---

### 4.6 Tracking Deliveries, Cancelling Orders & Refunds (`My Deliveries`)

#### Understanding Order Statuses
- **`Pending`** (Amber): Order received; waiting for Station Admin confirmation.
- **`Confirmed`** (Purple): Approved by Station Admin; ready for rider dispatch.
- **`Assigned`** (Rose): Assigned to a delivery rider.
- **`On Delivery`** (Blue): Rider has departed and is heading to your location.
- **`Completed`** (Green): Order delivered and settled.
- **`Cancelled`** (Red): Order cancelled.

#### Live GPS Delivery Map
Whenever an order is **`Assigned`** or **`On Delivery`**, a **Live Order Tracker** card appears at the top of **My Deliveries**:
- **4-Step Progress Bar:** `Confirmed` → `Assigned` → `On the Way` → `Delivered`.
- **Live Map:** Shows Station HQ, your pinned home, the road route, your rider's live motorbike icon, **`Live GPS • X.X km`**, and a floating **ETA Card** (`X – Y mins`).
- **Chat with Rider:** Tap **`Chat with your rider`** on the bottom rider card (or **`Live Chat`** on any order card) to message your driver directly.

#### Cancelling a Pending Order
> **Rule:** Customers can only cancel an order while its status is **`Pending`**. Once confirmed by the station, please contact Station Admin via Live Chat for cancellation assistance.

1. Tap **`Cancel`** on your Pending order card (or **`Cancel Order`** under Recent Transactions).
2. Choose one of the 4 cancellation reasons:
   - `Pinned wrong location on map`
   - `Entered wrong delivery address`
   - `Want to change water/jug type or quantity`
   - `Changed my mind`
3. Tap **`Cancel Order`**, or tap **`Cancel & Re-Order`** to cancel and immediately jump back to **Order Water** (tap **`Keep Order`** to abort).
4. If the order was already **`Paid`** via GCash, cancelling automatically marks it **`Refund Pending`** and notifies Station Admin.

#### Requesting a Refund on a Cancelled Paid Order
- On any `Cancelled` order that was already `Paid`, tap **`Request Refund`**, optionally enter your **`GCash number / note`**, and tap **`Submit Refund Request`**. Track progress via the status pill (`Refund Pending`, `Refunded`, or `Refund Declined`).

---

### 4.7 Reporting Delivery Issues & Redeeming Free Swaps

If you receive a damaged or unclean water gallon on a **`Completed`** delivery:

1. Go to **My Deliveries** → **`Completed Past Deliveries`** and tap **`Report Issue`** on the affected order.
2. Select the **`Issue Type`**:
   - **`Seal Damaged`**
   - **`Murky / Unclean Water`**
   - **`Container Leak`**
   - **`Broken / Missing Cap`**
   - **`Other (Specify)`** *(describe custom issue)*
3. Set the number of **`Defective Gallons`** (from `1` up to the quantity delivered).
4. Attach **`Photo Evidence`** *(Required)*: Tap **`Take Photo`** (camera) or **`From Gallery`**. Verify the preview (`Retake` or `Remove` if needed).
5. Enter a **`Description`** *(Required)* explaining the defect.
6. Tap **`Submit Claim (X Gallon(s))`**.

#### Tracking & Redeeming Your Claim
- The order card updates to show your live claim status badge:
  - **`Claim Pending (Xx)`** (Amber) — awaiting Station Admin inspection.
  - **`Swap Approved (Xx)`** (Green) — you now have `X` free replacement gallon(s) ready! Go to **Order Water**, toggle the green **`Approved Replacement Swap`** banner **ON**, and the rider will bring your free replacement(s) (`₱0`) and pick up the defective gallon(s).
  - **`Swap Declined`** (Grey) — tap the badge to read the Station Admin's note.

---

### 4.8 Payment History

Open **Payment History** (`Payment Transactions History`) to view all billing records organized into:
1. **`Pending / Unpaid Transactions`** *(includes an inline **`⚡ Pay GCash`** button for unpaid GCash orders)*
2. **`Settled & Paid Transactions`**

Each entry displays Transaction ID (`#TXN-...`), Order ID, payment method, exact date/time, total amount (`₱`), and payment status badge (`Pending`, `Paid`, `Refund Pending`, `Refunded`, `Refund Declined`).

---

### 4.9 AquaBot AI Support & Live Chat

#### AquaBot AI Guide (`AI Chat Support` tab)
- Tap **`Quick Inquiry Guide (FAQs)`** to browse 6 categories (`Products & Pricing`, `Live Orders & Tracking`, `Payment & Checkout`, `Store Location & Hours`, `Defect Swaps, Permits & Roles`, and `Mga Tanong sa Filipino`).
- Ask questions directly in **English, Filipino (Tagalog), or Taglish** about your recent orders, borrowed jugs, swap credits, prices, delivery status, or station permits.
- **Automatic Admin Escalation:** If your request involves a dispute, refund, complaint, or complex issue that needs human intervention, AquaBot automatically forwards your message to Station Admin.
- Tap the **`Message Station Admin`** sub-tab (or the **Floating Chat Head**) to speak directly with a human administrator.

#### Real-Time Chat Modal (Station Admin & Drivers)
- Open from the **Floating Chat Head**, **`Live Chat`** on any order, or **`Chat with your rider`** on the live map.
- Switch between **`Station Admin Support`** and direct chat threads with your assigned drivers.
- Tap **`Load older messages`** to view earlier chat history, **`Failed to send • Tap to retry`** if offline, or use **`Select Messages`** / **`Delete All Messages`** to clean up messages.

---

### 4.10 Profile, Permanent Pin & Account Security (`Settings`)

Open **Settings** (`Profile Settings`) and use the 3 top chips:

1. **`Profile & Photo`:**
   - Tap **`Change Photo`** (or your avatar) to take a photo with **`Camera`** or pick from **`Gallery`** (max 3 MB), then tap **`Save Photo`**.
   - Edit your **`Name`** and **`Phone Number`**, then tap **`Save Changes`**.
2. **`Delivery Location`:**
   - View your saved **`Permanent Pin`** coordinates.
   - Tap **`Set Permanent Pin`** / **`Change Permanent Pin`** to update your house location on the Bacacay map, or tap **`Clear Pin`** to remove it.
3. **`Account Security`:**
   - Tap **`Change Password`** to update your login password (permitted once every **30 days**; requires your current password and a new 6+ character password).

---

## 5. Troubleshooting & Quick Reference

| Issue / Message | Cause | How to Resolve |
|---|---|---|
| **`Access Restricted` after signing in** | Logged into the wrong platform for your role. | **Admins** must use the **Web/Desktop Admin Panel**; **Customers & Drivers** must use the **Mobile App**. |
| **`Account temporarily locked... Try again in MM:SS`** | 3 consecutive wrong password attempts (or 5 wrong OTP attempts). | Wait for the 3-minute (login) or 5-minute (OTP) countdown to finish, then re-enter carefully or use **`Forgot Password?`**. |
| **`Please verify your Gmail address first`** | Email confirmation link hasn't been clicked yet. | Open your Gmail inbox (and check Spam/Promotions) and click the verification link before signing in. |
| **`Cannot pin in the sea...` / `Location is outside Bacacay, Albay`** | Delivery pin was dropped over water or outside the Bacacay service boundary. | Zoom in on the map and tap directly on land inside **Bacacay, Albay** (Mainland, Cagraray Island, or Batan Island). |
| **GCash payment still shows `Pending` after paying** | Xendit callback is still syncing or you switched apps quickly. | Tap **`I Have Paid (Verify)`** in the modal, or pull down to refresh and tap **`Verify GCash`** on your order card in **My Deliveries**. |
| **Driver sees `🔒 Awaiting Admin Job Order` in Gallon Collection** | Station Admin has not dispatched a collection task or weekly route to the driver yet. | Ask Station Admin to dispatch a collection route via **Inventory → Customer Borrowed Gallons Log → Dispatch to Driver** (or **Deliveries → Schedule Weekly Collection**). |
| **`Change Password` button disabled / cooldown warning** | Password was updated within the last 30 days. | Wait until the eligible date shown in the dialog, or use **`Forgot Password?`** from the login screen if locked out. |
| **AquaBot says quota reached** | Reached the 20-request AI rate-limit window. | Wait for the cooldown period indicated by AquaBot, or message Station Admin directly via **Live Chat**. |
| **Driver GPS pin not moving on Customer/Admin map** | Phone GPS is off or app lacks location permission. | Enable device **Location / GPS**, allow location access for **JJAASSApp** in Android Settings, and reopen **Deliveries Map**. |
