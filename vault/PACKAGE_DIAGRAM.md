# JJAASS Water Market — UML Package Diagram

Based on UML Package Diagram conventions (nested package hierarchy and dashed dependency arrows with `«import»`, `«access»`, and `«use»` stereotypes), mapped directly to the `FinalApp` codebase (`mobile_app`, `admin_panel`, `supabase`, and external APIs).

```mermaid
flowchart TB
    %% =========================================================
    %% PACKAGE 1: MOBILE APP (CUSTOMER & DRIVER)
    %% =========================================================
    subgraph MOBILE["📦 mobile_app (Flutter Android)"]
        direction TB
        subgraph M_UI["📦 Presentation Layer"]
            M_SCR["📦 screens<br/>auth · splash · customer · driver"]
            M_WID["📦 widgets<br/>AppDownloadQrCard · GoogleMapWidget<br/>LocationPickerModal · GcashPaymentModal<br/>RealtimeChatModal · ReportDeliveryIssueModal"]
        end

        subgraph M_STATE["📦 Application / State"]
            M_PROV["📦 providers<br/>AuthProvider · OrderProvider"]
        end

        subgraph M_DATA["📦 Data & Services"]
            M_REPO["📦 repositories<br/>AuthRepository"]
            M_SERV["📦 services<br/>ApiService · PaymentService · AiSupportService<br/>ChatService · DeliveryIssueService · TrackingService<br/>LocationService · RoutingService · PsgcService"]
        end

        subgraph M_DOMAIN["📦 Domain & Core"]
            M_MOD["📦 models<br/>UserModel · OrderModel · ChatMessageModel<br/>DeliveryIssueModel · DriverLocationModel"]
            M_CORE["📦 core<br/>constants · routes · theme · utils · data"]
        end
    end

    %% =========================================================
    %% PACKAGE 2: ADMIN PANEL (WEB)
    %% =========================================================
    subgraph ADMIN["📦 admin_panel (Flutter Web / Vercel)"]
        direction TB
        subgraph A_UI["📦 Presentation Layer"]
            A_SCR["📦 screens<br/>auth · splash · admin<br/>(Overview · Orders · Claims · Deliveries<br/>Users · Inventory · Payments · Reports · Settings)"]
            A_WID["📦 widgets<br/>AppDownloadQrCard · GoogleMapWidget<br/>GcashPaymentModal · CustomButton · CustomTextField"]
        end

        subgraph A_STATE["📦 Application / State"]
            A_PROV["📦 providers<br/>AuthProvider · OrderProvider"]
        end

        subgraph A_DATA["📦 Data & Services"]
            A_REPO["📦 repositories<br/>AuthRepository"]
            A_SERV["📦 services<br/>ApiService · PaymentService · AiSupportService<br/>ChatService · DeliveryIssueService · ReportService<br/>CompliancePermitService · PsgcService"]
        end

        subgraph A_DOMAIN["📦 Domain & Core"]
            A_MOD["📦 models<br/>UserModel · OrderModel · ChatMessageModel<br/>DeliveryIssueModel · DriverLocationModel"]
            A_CORE["📦 core<br/>constants · routes · theme · utils · data"]
        end
    end

    %% =========================================================
    %% PACKAGE 3: SUPABASE BACKEND
    %% =========================================================
    subgraph SUPA["📦 supabase (Backend & Serverless)"]
        direction TB
        S_DB["📦 database & auth<br/>profiles · orders · inventory · chat_messages<br/>delivery_issues · driver_locations · login_attempts<br/>(RLS Policies & SECURITY DEFINER RPCs)"]
        S_FN["📦 functions (Edge Functions)<br/>paymongo-checkout · aquabot-chat"]
    end

    %% =========================================================
    %% PACKAGE 4: EXTERNAL SERVICES
    %% =========================================================
    subgraph EXT["📦 External APIs"]
        direction LR
        E_PAY["📦 PayMongo API"]
        E_GEM["📦 Google Gemini API"]
        E_MAP["📦 Mapbox / OSM / Nominatim"]
        E_PSGC["📦 PSGC & GitHub Releases"]
    end

    %% --- Mobile Internal Dependencies ---
    M_SCR -.->|"«import»"| M_WID
    M_SCR -.->|"«access»"| M_PROV
    M_SCR -.->|"«use»"| M_SERV
    M_WID -.->|"«use»"| M_SERV
    M_PROV -.->|"«access»"| M_REPO
    M_PROV -.->|"«access»"| M_SERV
    M_REPO -.->|"«import»"| M_MOD
    M_SERV -.->|"«import»"| M_MOD
    M_SCR -.->|"«import»"| M_CORE
    M_SERV -.->|"«access»"| M_CORE

    %% --- Admin Internal Dependencies ---
    A_SCR -.->|"«import»"| A_WID
    A_SCR -.->|"«access»"| A_PROV
    A_SCR -.->|"«use»"| A_SERV
    A_WID -.->|"«use»"| A_SERV
    A_PROV -.->|"«access»"| A_REPO
    A_PROV -.->|"«access»"| A_SERV
    A_REPO -.->|"«import»"| A_MOD
    A_SERV -.->|"«import»"| A_MOD
    A_SCR -.->|"«import»"| A_CORE
    A_SERV -.->|"«access»"| A_CORE

    %% --- Backend & External Dependencies ---
    M_REPO -.->|"«use»"| S_DB
    M_SERV -.->|"«use»"| S_DB
    M_SERV -.->|"«use»"| S_FN
    A_REPO -.->|"«use»"| S_DB
    A_SERV -.->|"«use»"| S_DB
    A_SERV -.->|"«use»"| S_FN

    S_FN -.->|"«use»"| E_PAY
    S_FN -.->|"«use»"| E_GEM
    M_SERV -.->|"«use»"| E_MAP
    M_WID -.->|"«use»"| E_MAP
    M_SERV -.->|"«use»"| E_PSGC
    A_SERV -.->|"«use»"| E_PSGC
    M_WID -.->|"«use»"| E_PSGC
    A_WID -.->|"«use»"| E_PSGC
```

## UML Package Relationships

- **`«import»` (Public Import):** `screens` imports reusable `widgets` and `core` utilities; `repositories` and `services` import domain `models`.
- **`«access»` (Private Access):** `screens` access state via `providers`, `providers` access `repositories` and `services`, and `services` access `core` constants and helpers.
- **`«use»` (Runtime / Service Usage):** `repositories` and `services` connect to `supabase` (`database & auth` + `Edge Functions`), while `Edge Functions` proxy `PayMongo API` and `Google Gemini API`, and map/address/QR modules call `Mapbox / OSM / Nominatim`, `PSGC`, and `GitHub Releases`.
