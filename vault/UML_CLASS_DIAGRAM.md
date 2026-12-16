---
title: "UML Class Diagram - JJAASS Water Market"
tags:
  - capstone
  - uml
  - class-diagram
  - logical-design
  - jjaass-water-market
created: 2026-11-27
---

# UML Class Diagram — Smart Ordering and Delivery Tracking Application with AI Chat Support

> **System:** Smart Ordering and Delivery Tracking Application with AI Chat Support for JJAASS Water Market  
> **Architecture Pattern:** Model-View-Controller (MVC)  
> **Tech Stack:** Dart (Flutter) + Supabase (PostgreSQL, Auth, Realtime, Storage, Edge Functions)  
> **Reference:** [[JJAASS_MANUSCRIPT|Capstone Manuscript]] (Tables 1–6, Logical Design)

---

## 1. System UML Class Diagram

```mermaid
classDiagram
    direction TB

    class User {
        <<abstract>>
        #String userId
        #String username
        #String fullName
        #String emailAddress
        #String passwordHash
        #String contactNumber
        #UserRole role
        #String accountStatus
        #DateTime createdAt
        +login(email, password) bool
        +loginWithGoogle() bool
        +logout() void
        +recoverPassword(email) void
        +updateProfile() void
    }

    class Customer {
        -String customerId
        -String deliveryAddress
        -double gpsLatitude
        -double gpsLongitude
        -int borrowedGallonsCount
        +register() bool
        +placeOrder(order) Order
        +trackDelivery(orderId) DeliveryTracking
        +viewOrderHistory() List~Order~
        +viewPaymentHistory() List~Payment~
        +reportDefect(claim) DefectClaim
        +setPermanentGpsPin(lat, lng) void
    }

    class Administrator {
        -String adminId
        -String stationName
        +createWalkInOrPickupOrder(order) Order
        +updateOrderStatus(orderId, status) void
        +assignDriver(orderId, driverId) void
        +reviewDefectClaim(claimId, approved) void
        +scheduleGallonCollection(date) void
        +manageInventory(item) void
        +manageUserAccount(user) void
        +generateSalesReport(period) SalesReport
        +updateStationSettings(settings) void
    }

    class Driver {
        -String driverId
        -String vehicleType
        -String plateNumber
        -String deliveryStatus
        -double currentLatitude
        -double currentLongitude
        -List~String~ assignedOrders
        +acceptJobInvitation(orderId) void
        +updateGpsLocation(lat, lng) void
        +updateDeliveryStatus(orderId, status) void
        +markOrderDelivered(orderId) void
        +recordGallonCollection(record) void
        +viewDutyHistory() List~DeliveryTracking~
        +updateVehicleProfile(type, plate) void
    }

    class Order {
        -String orderId
        -String customerId
        -String customerName
        -DateTime orderDate
        -String orderTime
        -String fulfillmentType
        -String deliveryAddress
        -double deliveryLatitude
        -double deliveryLongitude
        -DateTime preferredDeliveryDate
        -String preferredDeliveryTime
        -String deliveryInstructions
        -double totalAmount
        -OrderStatus deliveryStatus
        -bool orderConfirmation
        +calculateTotal() double
        +confirmOrder() void
        +updateStatus(status) void
        +cancelOrder() void
    }

    class OrderItem {
        -String orderItemId
        -String orderId
        -String inventoryItemId
        -String waterGallonType
        -String containerType
        -bool isBorrowedContainer
        -int quantityOrdered
        -double unitPrice
        -double subtotal
        +calculateSubtotal() double
    }

    class InventoryItem {
        -String itemId
        -String itemName
        -String gallonType
        -double unitPrice
        -int availableStock
        -int borrowedStock
        -DateTime lastUpdated
        +addItem() void
        +setStock(quantity) void
        +deductStock(quantity) void
        +restockReturned(quantity) void
    }

    class GallonRecord {
        -String recordId
        -String customerId
        -String driverId
        -int borrowedCount
        -int returnedCount
        -int balanceCount
        -DateTime scheduledCollectionDate
        -String collectionStatus
        -DateTime collectedAt
        +recordBorrow(qty) void
        +scheduleWeeklyCollection(date) void
        +recordEmptyCollected(qty) void
        +getOutstandingBalance() int
    }

    class DeliveryTracking {
        -String trackingId
        -String orderId
        -String assignedDriverId
        -String customerName
        -String deliveryAddress
        -String driverCurrentLocation
        -OrderStatus deliveryStatus
        -DateTime statusUpdateDate
        -String statusUpdateTime
        -DateTime estimatedArrivalTime
        +updateLocation(lat, lng) void
        +updateStatus(status) void
        +calculateETA() DateTime
        +getLiveSnapshot() Map
    }

    class RouteOptimization {
        -String routeId
        -String driverId
        -String driverCurrentLocation
        -List~String~ assignedDeliveryLocations
        -List~String~ suggestedDeliverySequence
        -double estimatedDistanceKm
        -int estimatedTravelTimeMin
        +computeOptimalRoute(orders) List~String~
        +recalculateSequence() void
        +estimateDistanceAndTime() Map
    }

    class Payment {
        -String paymentId
        -String txnReference
        -String orderId
        -String customerId
        -PaymentMethod paymentMethod
        -double amount
        -DateTime paymentDate
        -PaymentStatus paymentStatus
        +recordPayment() void
        +markAsSettled() void
        +getReceiptDetails() Map
    }

    class DefectClaim {
        -String claimId
        -String orderId
        -String customerId
        -String reviewedByAdminId
        -String issueType
        -int defectiveGallonCount
        -String description
        -String photoEvidenceUrl
        -ClaimStatus claimStatus
        -DateTime createdAt
        +submitClaim() void
        +uploadPhotoEvidence(file) String
        +approveReplacement() void
        +declineClaim(reason) void
    }

    class AIChatSupport {
        -String chatId
        -String userId
        -UserRole userRole
        -String customerMessage
        -String aiResponse
        -DateTime timestamp
        +sendInquiry(message) String
        +generateAIResponse(prompt) String
        +getQuickFAQs(role) List~String~
        +escalateToAdmin() DirectMessage
    }

    class DirectMessage {
        -String messageId
        -String senderId
        -String receiverId
        -String orderId
        -String content
        -bool isRead
        -DateTime sentAt
        +sendMessage() void
        +markAsRead() void
        +fetchConversation(userA, userB) List~DirectMessage~
    }

    class Notification {
        -String notificationId
        -String userId
        -String title
        -String message
        -String type
        -bool isRead
        -DateTime createdAt
        +dispatch() void
        +markAsRead() void
    }

    class SalesReport {
        -String reportId
        -String generatedByAdminId
        -ReportPeriod periodType
        -DateTime startDate
        -DateTime endDate
        -int totalOrders
        -double totalRevenue
        -double gcashTotal
        -double codTotal
        -DateTime generatedAt
        +generateSummary() Map
        +getIncomeBreakdown() Map
        +exportCSV() File
        +exportPDF() File
    }

    class StationSettings {
        -String settingId
        -String stationName
        -String originCoordinates
        -String permitType
        -String permitNumber
        -String documentUrl
        -DateTime expiryDate
        -bool isVerified
        +updateStationDetails() void
        +uploadPermit(file) void
        +getSafetyCertifications() List~StationSettings~
    }

    class UserRole {
        <<enumeration>>
        CUSTOMER
        ADMINISTRATOR
        DRIVER
    }

    class OrderStatus {
        <<enumeration>>
        PENDING
        CONFIRMED
        PREPARING
        OUT_FOR_DELIVERY
        DELIVERED
        CANCELLED
    }

    class PaymentMethod {
        <<enumeration>>
        COD
        GCASH
    }

    class PaymentStatus {
        <<enumeration>>
        PENDING
        PAID
        SETTLED
    }

    class ClaimStatus {
        <<enumeration>>
        PENDING
        APPROVED
        DECLINED
    }

    class ReportPeriod {
        <<enumeration>>
        DAILY
        WEEKLY
        MONTHLY
        ANNUAL
    }

    %% Inheritance (Generalization)
    User <|-- Customer
    User <|-- Administrator
    User <|-- Driver

    %% Ordering & Inventory
    Customer "1" --> "0..*" Order : places
    Administrator "1" --> "0..*" Order : manages
    Order "1" *-- "1..*" OrderItem : contains
    OrderItem "0..*" --> "1" InventoryItem : references
    Administrator "1" --> "0..*" InventoryItem : manages stock

    %% Gallon Monitoring & Collection
    Customer "1" --> "0..*" GallonRecord : borrows
    Driver "0..1" --> "0..*" GallonRecord : collects empty
    Administrator "1" --> "0..*" GallonRecord : schedules

    %% Delivery Tracking & Route Optimization
    Order "1" *-- "1" DeliveryTracking : tracked by
    Driver "1" --> "0..*" DeliveryTracking : updates GPS
    Driver "1" --> "0..*" RouteOptimization : follows
    RouteOptimization "1" o-- "1..*" Order : optimizes stops

    %% Payments & Defect Claims
    Order "1" *-- "1" Payment : paid via
    Customer "1" --> "0..*" Payment : settles
    Order "1" --> "0..*" DefectClaim : has claim
    Customer "1" --> "0..*" DefectClaim : submits
    Administrator "0..1" --> "0..*" DefectClaim : reviews

    %% Communication & AI Support
    User "1" --> "0..*" AIChatSupport : queries AquaBot
    User "1" --> "0..*" DirectMessage : sends and receives
    User "1" --> "0..*" Notification : receives

    %% Analytics & Station Config
    Administrator "1" --> "0..*" SalesReport : generates
    SalesReport ..> Order : aggregates
    SalesReport ..> Payment : summarizes
    Administrator "1" --> "1..*" StationSettings : maintains
```

---

## 2. Class Mapping to Manuscript Information Requirements

| Class | Manuscript Source | Primary Responsibility |
|---|---|---|
| `User`, `Customer` | Table 1 (*Customer Information*), Figs. 2.0–8.1 | Account credentials, Google sign-in, GPS delivery pin, borrowed gallon count, ordering, and tracking. |
| `Order`, `OrderItem` | Table 2 (*Order Information*), Figs. 4.0–4.2, 13.0–13.2 | Captures gallon type (5-Gallon Slim/Round), own vs. borrowed container, delivery schedule, instructions, and order status. |
| `Driver` | Table 3 (*Driver Information*), Figs. 21–28 | Manages assigned deliveries, vehicle profile (type & plate number), live GPS updates, and duty history. |
| `DeliveryTracking` | Table 4 (*Delivery Tracking Information*), Figs. 5.0, 14.0, 23 | Real-time driver location, delivery status timestamps, and Estimated Arrival Time (ETA). |
| `RouteOptimization` | Table 5 (*Route Optimization Information*), Figs. 14.0, 23 | Sequences assigned customer locations into an optimal route with estimated distance and travel time. |
| `AIChatSupport` | Table 6 (*Chat Support Information*), Figs. 7, 19, 27 | **AquaBot** AI assistant providing instant answers, role-specific Quick Inquiry FAQs, and escalation to Station Admin. |
| `DirectMessage` | Figs. 5.0, 7, 12, 23, 26 | Real-time two-way messaging across Customer, Driver, and Station Admin Communication Hub. |
| `InventoryItem`, `GallonRecord` | Objective 1c, Figs. 3.0, 14.2, 16.0–16.4, 24 | Tracks water/gallon inventory stock, customer borrowed gallon balances, and scheduled weekly empty-gallon collection. |
| `Payment` | Figs. 4.2, 6, 17 | Records COD and GCash transactions, TXN references, and settlement statuses. |
| `DefectClaim` | Figs. 5.1, 13.1 | Handles damaged seals, murky water, leaking containers, broken caps, photo evidence, and Admin approval/decline. |
| `SalesReport` | Objective 1d, Figs. 18.0–18.1 | Generates Daily, Weekly, Monthly, and Annual revenue analytics with income breakdowns and CSV/PDF export. |
| `Notification` | Figs. 11, 22 | Delivers real-time alerts for new orders, job invitations, status changes, and defect claims. |
| `StationSettings` | Figs. 3.1, 20.0–20.2 | Stores station origin coordinates (`7R96+J8H, Bacacay, Albay`) and regulatory permits (Mayor's Permit, DOH Sanitary, Lab Test, DTI, FSIC). |

---

## 3. Relationship Summary

- **Generalization (`<|--`):** `Customer`, `Administrator`, and `Driver` inherit authentication, profile attributes, and role-based access behavior from the abstract `User` class.
- **Composition (`*--`):**
  - `Order` **composes** `OrderItem` (line items do not exist independently of an order).
  - `Order` **composes** `DeliveryTracking` and `Payment` (each order owns its lifecycle tracking and payment record).
- **Aggregation (`o--`):** `RouteOptimization` **aggregates** multiple `Order` stops into a suggested delivery sequence without owning the orders' lifecycle.
- **Association (`-->`):** Direct operational links such as `Customer` placing `Order`s, `Driver` updating `DeliveryTracking`, `Administrator` reviewing `DefectClaim`s, and `User` querying `AIChatSupport`.
- **Dependency (`..>`):** `SalesReport` depends on `Order` and `Payment` records to compute periodic totals and income breakdowns.
