---
title: "UML Package Diagram - JJAASS Water Market"
tags:
  - capstone
  - uml
  - package-diagram
  - logical-design
  - jjaass-water-market
created: 2026-11-28
---

# UML Package Diagram — Smart Ordering and Delivery Tracking Application with AI Chat Support

> **System:** Smart Ordering and Delivery Tracking Application with AI Chat Support for JJAASS Water Market  
> **Architecture Pattern:** Model-View-Controller (MVC) with Layered Flutter Clients & Supabase Backend  
> **Tech Stack:** Dart (Flutter — `mobile_app` & `admin_panel`) + Supabase (PostgreSQL, Auth, Realtime, Storage, Deno Edge Functions)  
> **References:** [[JJAASS_MANUSCRIPT|Capstone Manuscript]] (Logical Design) · [[UML_CLASS_DIAGRAM|UML Class Diagram]]

---

## 1. System-Level UML Package Diagram (Layered Architecture)

This diagram illustrates the high-level package organization of the JJAASS Water Market system across the **Presentation (View)**, **Controller & Services**, **Domain (Model)**, **Core**, **Supabase Backend**, and **External Services** packages, along with standard UML package dependencies (`<<import>>`, `<<use>>`, `<<access>>`).

```mermaid
flowchart TB
    subgraph ClientApps["«subsystem» Client Applications (Flutter / Dart)"]
        direction TB

        subgraph ViewLayer["«layer» Presentation / View Layer"]
            direction LR
            MobileScreens["«package» mobile_app::screens\n— splash\n— auth (Login, Register)\n— customer (Dashboard, Styles)\n— driver (Dashboard, Styles)"]
            AdminScreens["«package» admin_panel::screens\n— splash\n— auth (Login, Register)\n— admin (Overview, Orders,\nDeliveries, Inventory, Payments,\nClaims, Reports, Support,\nUsers, Settings)"]
            Widgets["«package» widgets\n— GoogleMapWidget\n— LocationPickerModal\n— GCashPaymentModal\n— RealtimeChatModal\n— ReportDeliveryIssueModal\n— ForgotPasswordModal\n— WaterWidgets / Custom UI"]
        end

        subgraph ControllerLayer["«layer» Controller & State Layer"]
            direction LR
            Providers["«package» providers\n— AuthProvider\n— OrderProvider"]
            Repositories["«package» repositories\n— AuthRepository"]
        end

        subgraph ServiceLayer["«package» Application Services Layer"]
            direction LR
            CoreSvc["«package» services::operations\n— ApiService\n— InventoryStorage\n— CompliancePermitService\n— ReportService"]
            GeoSvc["«package» services::tracking_geo\n— LocationService\n— TrackingService\n— RoutingService\n— NavigationLauncher\n— CustomerLocationStorage\n— PsgcService"]
            CommSvc["«package» services::support_chat\n— AiSupportService\n— ChatService\n— DeliveryIssueService"]
            PaySvc["«package» services::payment\n— PaymentService"]
        end

        subgraph ModelLayer["«layer» Domain / Model Layer"]
            Models["«package» models\n— UserModel\n— OrderModel\n— DriverLocationModel\n— ChatMessageModel\n— OrderMessageModel\n— DeliveryIssueModel\n— NotificationModel"]
        end

        subgraph CoreLayer["«package» core"]
            direction LR
            CoreConstants["«package» core::constants\n— AppConstants"]
            CoreRoutes["«package» core::routes\n— AppRoutes"]
            CoreTheme["«package» core::theme\n— AppTheme"]
            CoreDataUtils["«package» core::data & utils\n— PhProvinces\n— Helpers / DownloadHelper\n— LaptopFilePicker"]
        end
    end

    subgraph Backend["«subsystem» Supabase Backend"]
        direction LR
        SupaPlatform["«package» supabase::platform\n— Supabase Auth (JWT / Google OAuth)\n— Realtime Streams\n— Storage Buckets"]
        SupaDB["«package» supabase::database\n— profiles, orders, inventory\n— driver_locations, chat_messages\n— delivery_issues, login_attempts\n— RLS Policies & SQL RPCs"]
        SupaFunctions["«package» supabase::functions\n— aquabot-chat (Deno Edge Fn)\n— paymongo-checkout (Deno Edge Fn)"]
    end

    subgraph External["«subsystem» External Services & APIs"]
        direction LR
        ExtMaps["«package» Maps & Routing\n— Google Maps SDK\n— Geolocator\n— OSRM Routing API\n— OSM Nominatim"]
        ExtAI["«package» AI Provider\n— Google Gemini API\n(gemini-2.5/2.0/1.5-flash)"]
        ExtPay["«package» Payment Gateway\n— PayMongo API\n(GCash Checkout / Links)"]
        ExtPSGC["«package» Geo Reference\n— PSGC GitLab API\n(Bacacay, Albay)"]
    end

    %% View dependencies
    MobileScreens -.->|"«import»"| Widgets
    AdminScreens -.->|"«import»"| Widgets
    MobileScreens -.->|"«use»"| Providers
    AdminScreens -.->|"«use»"| Providers
    MobileScreens -.->|"«use»"| ServiceLayer
    AdminScreens -.->|"«use»"| ServiceLayer
    Widgets -.->|"«use»"| Providers
    Widgets -.->|"«use»"| ServiceLayer

    %% Controller dependencies
    Providers -.->|"«use»"| Repositories
    Providers -.->|"«use»"| CoreSvc
    Providers -.->|"«use»"| GeoSvc
    Providers -.->|"«import»"| Models
    Repositories -.->|"«use»"| CoreSvc
    Repositories -.->|"«import»"| Models

    %% Service dependencies
    CoreSvc -.->|"«import»"| Models
    GeoSvc -.->|"«import»"| Models
    CommSvc -.->|"«import»"| Models
    CommSvc -.->|"«use»"| Providers
    ServiceLayer -.->|"«access»"| CoreLayer
    ViewLayer -.->|"«access»"| CoreLayer
    ControllerLayer -.->|"«access»"| CoreLayer

    %% Backend integrations
    Repositories -.->|"«use»"| SupaPlatform
    CoreSvc -.->|"«access»"| SupaDB
    GeoSvc -.->|"«use»"| SupaPlatform
    GeoSvc -.->|"«access»"| SupaDB
    CommSvc -.->|"«use»"| SupaFunctions
    CommSvc -.->|"«access»"| SupaDB
    PaySvc -.->|"«use»"| SupaFunctions
    SupaFunctions -.->|"«use»"| SupaPlatform

    %% External API integrations
    GeoSvc -.->|"«use»"| ExtMaps
    GeoSvc -.->|"«use»"| ExtPSGC
    Widgets -.->|"«use»"| ExtMaps
    SupaFunctions -.->|"«use»"| ExtAI
    SupaFunctions -.->|"«use»"| ExtPay
```

---

## 2. Detailed Codebase Package Structure

This diagram maps the physical directory packages inside `mobile_app/lib/`, `admin_panel/lib/`, and `supabase/` showing how both Flutter applications share a consistent layered package layout while specializing their UI screens and platform helpers.

```mermaid
flowchart LR
    subgraph Root["«package» JJAASS Water Market System"]
        direction TB

        subgraph MobilePkg["«package» mobile_app (Android / iOS)"]
            M_Main["main.dart"]
            M_Screens["screens\n(splash, auth, customer, driver)"]
            M_Widgets["widgets\n(+ realtime_chat_modal,\nreport_delivery_issue_modal)"]
            M_Providers["providers\n(auth_provider, order_provider)"]
            M_Repos["repositories\n(auth_repository)"]
            M_Services["services\n(+ routing_service,\nnavigation_launcher,\ncustomer_location_storage)"]
            M_Models["models"]
            M_Core["core\n(constants, data, routes,\ntheme, utils)"]

            M_Main -.->|"«import»"| M_Core
            M_Main -.->|"«import»"| M_Providers
            M_Screens -.->|"«import»"| M_Widgets
            M_Screens -.->|"«use»"| M_Providers
            M_Screens -.->|"«use»"| M_Services
            M_Providers -.->|"«use»"| M_Repos
            M_Providers -.->|"«import»"| M_Models
            M_Repos -.->|"«use»"| M_Services
            M_Services -.->|"«import»"| M_Models
            M_Services -.->|"«access»"| M_Core
        end

        subgraph AdminPkg["«package» admin_panel (Web / Desktop)"]
            A_Main["main.dart"]
            A_Screens["screens\n(splash, auth, admin/*)"]
            A_Widgets["widgets"]
            A_Providers["providers\n(auth_provider, order_provider)"]
            A_Repos["repositories\n(auth_repository)"]
            A_Services["services\n(api, ai_support, chat,\ncompliance_permit, delivery_issue,\ninventory, location, payment,\npsgc, report, tracking)"]
            A_Models["models"]
            A_Core["core\n(constants, data, routes,\ntheme, utils + laptop_file_picker)"]

            A_Main -.->|"«import»"| A_Core
            A_Main -.->|"«import»"| A_Providers
            A_Screens -.->|"«import»"| A_Widgets
            A_Screens -.->|"«use»"| A_Providers
            A_Screens -.->|"«use»"| A_Services
            A_Providers -.->|"«use»"| A_Repos
            A_Providers -.->|"«import»"| A_Models
            A_Repos -.->|"«use»"| A_Services
            A_Services -.->|"«import»"| A_Models
            A_Services -.->|"«access»"| A_Core
        end

        subgraph SupabasePkg["«package» supabase"]
            S_SQL["sql_schemas\n— supabase_user_management.sql\n— supabase_inventory.sql\n— supabase_tracking.sql\n— supabase_chat_messages.sql\n— supabase_delivery_issues.sql\n— supabase_login_security.sql\n— supabase_security_hardening.sql"]
            S_Fn["functions\n— aquabot-chat/index.ts\n— paymongo-checkout/index.ts"]
        end

        M_Services -.->|"«access»"| S_SQL
        M_Services -.->|"«use»"| S_Fn
        A_Services -.->|"«access»"| S_SQL
        A_Services -.->|"«use»"| S_Fn
    end
```

---

## 3. Standard UML Package Diagram (PlantUML Source)

If you need traditional UML **folder-tab package icons** as a high-resolution PNG/SVG for the Capstone Manuscript, paste the block below into [PlantUML](https://www.plantuml.com/plantuml) or VS Code's PlantUML extension:

```plantuml
@startuml JJAASS_Package_Diagram
title UML Package Diagram — JJAASS Water Market System
skinparam packageStyle folder
skinparam shadowing false
skinparam linetype ortho
skinparam defaultFontName Segoe UI

package "JJAASS Water Market System" {

  package "Presentation Layer (View)" <<layer>> {
    package "mobile_app::screens" {
      package "splash"
      package "auth"
      package "customer"
      package "driver"
    }
    package "admin_panel::screens" {
      package "admin"
    }
    package "widgets"
  }

  package "Controller Layer" <<layer>> {
    package "providers"
    package "repositories"
  }

  package "Service Layer" <<layer>> {
    package "services::operations"
    package "services::tracking_geo"
    package "services::support_chat"
    package "services::payment"
  }

  package "Domain Layer (Model)" <<layer>> {
    package "models"
  }

  package "core" {
    package "constants"
    package "routes"
    package "theme"
    package "data"
    package "utils"
  }
}

package "Supabase Backend" <<subsystem>> {
  package "supabase::auth_realtime_storage"
  package "supabase::database (PostgreSQL + RLS)"
  package "supabase::functions (Edge Functions)"
}

package "External Services" <<subsystem>> {
  package "Google Maps / OSRM / Nominatim"
  package "Google Gemini API"
  package "PayMongo API (GCash)"
  package "PSGC API"
}

"mobile_app::screens" ..> "widgets" : <<import>>
"admin_panel::screens" ..> "widgets" : <<import>>
"Presentation Layer (View)" ..> "providers" : <<use>>
"Presentation Layer (View)" ..> "Service Layer" : <<use>>
"Presentation Layer (View)" ..> "core" : <<access>>

"providers" ..> "repositories" : <<use>>
"providers" ..> "Service Layer" : <<use>>
"providers" ..> "models" : <<import>>
"repositories" ..> "services::operations" : <<use>>
"repositories" ..> "models" : <<import>>

"Service Layer" ..> "models" : <<import>>
"Service Layer" ..> "core" : <<access>>

"repositories" ..> "supabase::auth_realtime_storage" : <<use>>
"services::operations" ..> "supabase::database (PostgreSQL + RLS)" : <<access>>
"services::tracking_geo" ..> "supabase::database (PostgreSQL + RLS)" : <<access>>
"services::tracking_geo" ..> "supabase::auth_realtime_storage" : <<use>>
"services::support_chat" ..> "supabase::database (PostgreSQL + RLS)" : <<access>>
"services::support_chat" ..> "supabase::functions (Edge Functions)" : <<use>>
"services::payment" ..> "supabase::functions (Edge Functions)" : <<use>>

"services::tracking_geo" ..> "Google Maps / OSRM / Nominatim" : <<use>>
"services::tracking_geo" ..> "PSGC API" : <<use>>
"supabase::functions (Edge Functions)" ..> "Google Gemini API" : <<use>>
"supabase::functions (Edge Functions)" ..> "PayMongo API (GCash)" : <<use>>

@enduml
```

---

## 4. Package Inventory & Responsibility Matrix

| Package | MVC Layer | Key Modules / Files | Primary Responsibility |
|---|---|---|---|
| `mobile_app::screens` | **View** | `splash/`, `auth/`, `customer/`, `driver/` | Role-specific mobile UIs for Customer ordering/tracking and Driver dispatch/GPS updates. |
| `admin_panel::screens` | **View** | `splash/`, `auth/`, `admin/` (`admin_overview`, `admin_orders`, `admin_deliveries`, `admin_inventory`, `admin_payments`, `admin_claims`, `admin_reports`, `admin_support`, `admin_users`, `admin_settings`) | Web/desktop management portal for station operations, dispatch, inventory, claims, and analytics. |
| `widgets` | **View** | `google_map_widget`, `location_picker_modal`, `gcash_payment_modal`, `realtime_chat_modal`, `report_delivery_issue_modal`, `forgot_password_modal`, `water_widgets`, `custom_button`, `custom_text_field`, `app_download_qr_card` | Reusable UI components and interactive modals shared across screens. |
| `providers` | **Controller** | `auth_provider.dart`, `order_provider.dart` | Reactive application state (`ChangeNotifier`) coordinating authentication, orders, inventory, and live updates. |
| `repositories` | **Controller / Data** | `auth_repository.dart` | Abstracts authentication workflows (email/password, Google OAuth, lockout checks, profile sync). |
| `services` | **Controller / Service** | `api_service`, `ai_support_service`, `chat_service`, `compliance_permit_service`, `delivery_issue_service`, `inventory_storage`, `customer_location_storage`, `location_service`, `tracking_service`, `routing_service`, `navigation_launcher`, `payment_service`, `psgc_service`, `report_service` | Domain services integrating Supabase tables, Edge Functions, GPS/OSRM routing, PDF/CSV report export, and PSGC address lookup. |
| `models` | **Model** | `user_model`, `order_model`, `driver_location_model`, `chat_message_model`, `order_message_model`, `delivery_issue_model`, `notification_model` | Data transfer objects and domain entities serialized to/from Supabase JSON payloads. |
| `core` | **Cross-Cutting** | `constants/app_constants`, `routes/app_routes`, `theme/app_theme`, `data/ph_provinces`, `utils/helpers`, `utils/download_helper*`, `utils/laptop_file_picker` | Shared configuration, route generation, light/dark themes, location reference data, and platform file utilities. |
| `supabase::database` | **Backend / Data** | `supabase_user_management.sql`, `supabase_inventory.sql`, `supabase_tracking.sql`, `supabase_chat_messages.sql`, `supabase_delivery_issues.sql`, `supabase_login_security.sql`, `supabase_security_hardening.sql` | PostgreSQL schema, Row-Level Security (RLS) policies, triggers (`handle_new_auth_user`), and RPCs (`check_login_lockout`, `record_failed_login`, `delete_user_by_admin`). |
| `supabase::functions` | **Backend / Edge** | `functions/aquabot-chat/index.ts`, `functions/paymongo-checkout/index.ts` | Secure server-side Deno Edge Functions proxying Gemini AI (AquaBot) and PayMongo (GCash) using protected secrets and JWT verification. |

---

## 5. UML Dependency Stereotypes Used

- **`«import»`**: Public package import where elements of the target package (such as `models` or `widgets`) are directly referenced in the importing package's namespace.
- **`«use»`**: Behavioral/runtime dependency where a package invokes operations or services provided by another package (e.g., `screens` invoking `providers`, or `PaymentService` calling `paymongo-checkout`).
- **`«access»`**: Private access to shared configuration, utilities, or persistence schemas (`core` utilities and `supabase::database` tables) without re-exporting them.
