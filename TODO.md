# KneaYerng Installment App — Master Implementation & Review TODO

> **Project:** `knea_yerng_loan` (Flutter Mobile App + Laravel `Modules\LoanManagement` integrated with **UltimatePOS 6.12**)  
> **API Prefix:** `/api/loan-management` (configured in `lib/core/config/app_config.dart`)  
> **Purpose:** Actionable checklist for engineering & review agents. Pick one task ID at a time, implement backend + frontend + tests, check off `[x]`, and verify against the Acceptance Criteria and Section 5 Review Checklist.

---

## Status Legend
- `[ ]` Not started
- `[~]` In progress
- `[x]` Completed & verified

## Existing Baseline (Observed in Repo)
- **Flutter App (`lib/`)**: Customer & Staff login, dashboard shells, loan/schedule/payment repositories, `AbaKhqrScreen` (currently dummy QR/amount), `GpsTrackingScreen` (device self-location only), `ChatProvider` (currently 5s HTTP polling, voice/image/file/location attachments supported).
- **Backend Module (`backend/Modules/LoanManagement/`)**: Chat migrations (`loan_chat_threads`, `loan_chat_messages`, `loan_chat_participants`), `CustomerChatController`, `StaffChatController`, `LoanChatService`, `api.php` routes.
- **Known Gaps to Close**:
  1. `loan_chat_threads` lacks `business_id` and `location_id` (branch scoping).
  2. `StaffChatController` uses `env('ADMINISTRATOR_USERNAMES')` instead of POS 6.12 Spatie Roles/Permissions + `permitted_locations()`.
  3. `AbaKhqrScreen` uses hardcoded `$150.00` and dummy QR (`TODO` stubs for deep-link & proof upload).
  4. Chat uses 5-second polling (`Timer.periodic`) and has no FCM push notifications (`pubspec.yaml` has no `firebase_messaging`).
  5. No consent-based "Request Live Location" workflow from owner/staff to customer.

---

## Phase 1 — POS 6.12 Role, Permission & Branch Scoping (Priority: Critical)

### [x] `P1-01` Define POS 6.12 Permissions & Role Matrix in `LoanManagement`
- **Scope:** Backend (`backend/Modules/LoanManagement/`)
- **Tasks:**
  - Define standard Spatie permissions for the Loan module (seed/sync via migration or module install/update command):
    - `loan.view_all_branches` (Owner / Super Admin)
    - `loan.customer.view`, `loan.customer.create`
    - `loan.view`, `loan.create`, `loan.edit`
    - `loan.payment.receive`, `loan.payment.approve_proof`
    - `loan.chat.view`, `loan.chat.reply`, `loan.chat.assign`, `loan.chat.close`, `loan.chat.view_all`
    - `loan.location.request`, `loan.location.view`
  - Map recommended POS 6.12 default roles: **Owner/Admin**, **Branch Manager**, **Cashier/Staff**, **Collector**.
- **Acceptance / Review Criteria:**
  - Permissions register cleanly in POS 6.12 `permissions` table without breaking core POS roles.
  - No usage of `ADMINISTRATOR_USERNAMES` remains in authorization checks.

### [x] `P1-02` Add `business_id` & `location_id` Branch Scoping to Backend Entities & Queries
- **Scope:** Backend (`backend/Modules/LoanManagement/`)
- **Target Files:**
  - New migration adding `business_id`, `location_id` (indexed) to `loan_chat_threads` (and any loan/visit tables if missing)
  - `backend/Modules/LoanManagement/Entities/LoanChatThread.php`
  - `backend/Modules/LoanManagement/Services/LoanChatService.php`
  - `backend/Modules/LoanManagement/Http/Controllers/Api/StaffChatController.php`
- **Tasks:**
  - Populate `business_id` & `location_id` automatically when creating threads (from `loan_id`, customer default location, or selected branch).
  - Replace hardcoded admin checks in `StaffChatController::destroyEmpty`, `StaffChatController::sendMessage`, and `LoanChatService::showThread` / `listStaffThreads` with Spatie `$user->can(...)` + `$user->permitted_locations()` filtering.
  - Add optional `?location_id=` filter on staff endpoints (`chats`, `loans`, `customers`, `dashboard`), strictly validated against `permitted_locations()`.
- **Acceptance / Review Criteria:**
  - Staff assigned to Branch A **cannot** list, view, reply to, or assign threads belonging to Branch B (`403 Forbidden`).
  - Owner / users with `access_all_locations` or `loan.view_all_branches` can view all branches or filter by a specific `location_id`.

### [x] `P1-03` Return Roles, Permissions & Permitted Branches in Auth API + Enforce in Flutter
- **Scope:** Backend Auth Endpoint + Flutter (`lib/features/auth/`, `lib/providers/auth_provider.dart`, `lib/core/routing/app_router.dart`)
- **Target Files:**
  - `lib/features/auth/models/user_model.dart`
  - `lib/features/auth/models/auth_session.dart`
  - `lib/features/auth/models/auth_response_model.dart`
  - `lib/core/constants/storage_keys.dart`
  - `lib/features/staff_dashboard/presentation/screens/staff_dashboard_screen.dart`
  - `lib/features/chat/presentation/screens/staff_chat_inbox_screen.dart`
- **Tasks:**
  - Include `business_id`, `roles`, `permissions`, and `locations` (`[{id, name}]`) in staff `/login` and `/me` responses.
  - Extend `UserModel` / `AuthSession` with `businessId`, `roles`, `permittedLocations`, `selectedLocationId`, and helper `hasPermission(String perm)` / `hasAnyPermission(List<String>)`.
  - Add a **Branch Switcher** dropdown in Staff Dashboard & Staff Chat Inbox (passing `location_id` to repositories).
  - Gate UI actions (Create Loan, Approve Payment, Assign Chat, Request Live Location) based on `session.hasPermission(...)`.
- **Acceptance / Review Criteria:**
  - Changing a staff member's role/branch in POS 6.12 reflects on the app after re-login or `/me` refresh.
  - Hidden/disabled UI actions also return `403` on the backend if called directly.

---

## Phase 2 — Customer Experience: Transactions, Schedules & Payments (Priority: High)

### [x] `P2-01` Upgrade Customer Dashboard & Transaction / Schedule Clarity
- **Scope:** Flutter (`lib/features/customer_dashboard/`, `lib/features/customer/`)
- **Target Files:**
  - `lib/features/customer_dashboard/presentation/screens/customer_dashboard_screen.dart`
  - `lib/features/customer/presentation/screens/customer_loans_screen.dart`
  - `lib/features/customer/presentation/screens/customer_loan_detail_screen.dart`
- **Tasks:**
  - Display clear Next Due card (due date, days remaining/overdue, installment amount, penalty if overdue) with a direct **"Pay Now"** button wired to that specific `loanId` & `scheduleId`.
  - Color-code installment schedule statuses (`paid`, `due_soon`, `due_today`, `overdue`, `pending_verification`).
  - Show full payment receipt history from POS `transaction_payments` with downloadable/printable PDF receipt support.
  - Add a **"Chat about this loan"** button in `CustomerLoanDetailScreen` that opens or creates a chat thread linked to `loan_id` and its `location_id`.
- **Acceptance / Review Criteria:**
  - Customer can view all active/completed loans, exact remaining balance, schedule breakdown, and past payment receipts in <= 2 taps from Home.

### [x] `P2-02` Replace Dummy `AbaKhqrScreen` with Real Dynamic KHQR + Payment Proof Workflow
- **Scope:** Backend (`Modules\LoanManagement`) + Flutter (`lib/features/customer/`)
- **Target Files:**
  - `lib/features/customer/presentation/screens/aba_khqr_screen.dart`
  - `lib/features/customer/data/repositories/payment_repository.dart`
  - `lib/core/routing/app_router.dart` (`/customer/khqr`, `/customer/pay`)
  - Backend: new `CustomerPaymentController` + `loan_payment_submissions` migration
- **Tasks:**
  - **Backend:**
    - `POST /api/loan-management/customer/payments/khqr`: generate dynamic KHQR payload (`qr_string`, `reference_no`, `amount`, `currency`, `expires_at`) tied to `loan_id` + `schedule_id`.
    - `GET /api/loan-management/customer/payments/{reference}/status`: poll or check payment confirmation.
    - Webhook endpoint for ABA PayWay / Bakong KHQR to auto-record payment into POS 6.12 (`transaction_payments` + update loan schedule).
    - `POST /api/loan-management/customer/payments/proof`: fallback manual transfer slip upload (image + amount + bank note) creating a `pending` record.
    - Staff endpoints: `GET /payments/proofs` & `POST /payments/proofs/{id}/review` (`approve`/`reject`, scoped by `loan.payment.approve_proof` & branch).
  - **Flutter:**
    - Pass `loanId`, `scheduleId`, `amount`, `currency` into `AbaKhqrScreen` (remove hardcoded `$150.00` and dummy URL).
    - Add real countdown timer, Save QR image to gallery, Open Bank App deep link (`url_launcher`), automatic status polling, and Upload Payment Proof bottom sheet/screen.
- **Acceptance / Review Criteria:**
  - No dummy `$150.00` or `dummy_khqr_data` remains in `aba_khqr_screen.dart`.
  - Approved payment proof or confirmed KHQR webhook creates a valid payment entry in POS 6.12 and updates the customer schedule & balance.

---

## Phase 3 — Real-time Live Chat & Notification System (Priority: High)

### [x] `P3-01` Upgrade Live Chat from 5s Polling to WebSocket (Laravel Reverb / Pusher)
- **Scope:** Backend (`Modules\LoanManagement`) + Flutter (`lib/providers/chat_provider.dart`, `lib/features/chat/`)
- **Target Files:**
  - `backend/Modules/LoanManagement/Services/LoanChatService.php`
  - Backend broadcast events (`ChatMessageSent`, `ChatThreadUpdated`, `ChatTypingEvent`) + channel auth
  - `lib/providers/chat_provider.dart`
  - `lib/features/chat/presentation/screens/chat_detail_screen.dart`
  - `lib/features/chat/presentation/screens/staff_chat_inbox_screen.dart`
  - `lib/features/chat/presentation/screens/customer_chat_inbox_screen.dart`
- **Tasks:**
  - Broadcast private channel events (`loan.chat.thread.{threadId}`, `loan.chat.branch.{locationId}`, `loan.chat.customer.{customerId}`) when messages are sent, read, assigned, or closed.
  - Integrate WebSocket client in Flutter `ChatProvider` with automatic reconnect and fallback polling (only when socket is disconnected, e.g., 15–30s fallback instead of constant 5s polling).
  - Add thread filtering on Staff Inbox (`All`, `Unassigned`, `Mine`, `Closed`, by `location_id`), quick-reply templates (payment reminder, KHQR link, greeting), and assign-to-staff modal.
- **Acceptance / Review Criteria:**
  - Sending a message from Customer appears on Staff screen in < 2 seconds without manual refresh, and vice versa.
  - Private channels authorize only the owning customer or permitted branch staff.

### [x] `P3-02` Add Push Notifications (FCM), In-App Notification Inbox & Due Reminders
- **Scope:** Backend (`Modules\LoanManagement`) + Flutter (`pubspec.yaml`, `lib/`)
- **Target Files:**
  - `pubspec.yaml` (add `firebase_messaging`, `flutter_local_notifications`)
  - New Flutter notification service + `NotificationInboxScreen` + routes
  - Backend: `loan_device_tokens` & `loan_notifications` migrations, `DeviceTokenController`, `NotificationController`, scheduled reminder command
- **Tasks:**
  - **Backend:**
    - Store FCM device tokens per `(user_type, user_id, device_id, platform)`.
    - Dispatch push notifications on: new chat message, payment approved/rejected, location request created, and scheduled installment reminders (e.g., 3 days before due, due today, overdue).
    - Optional Telegram Bot / SMS fallback if configured in POS 6.12 settings.
    - Endpoints: `POST /device-tokens`, `DELETE /device-tokens`, `GET /notifications`, `POST /notifications/{id}/read`.
  - **Flutter:**
    - Register FCM token on login; unregister on logout.
    - Handle foreground banners (`flutter_local_notifications`) and notification tap deep-linking (open specific chat thread, loan detail, or location request prompt).
    - Add notification bell icon + unread badge + `NotificationInboxScreen` on Customer & Staff dashboards.
- **Acceptance / Review Criteria:**
  - Killed/backgrounded app receives push notification for new chat message or payment update and navigates to the target screen on tap.

---

## Phase 4 — Owner / Staff: Consent-Based Live Location Request (Priority: Medium-High)

### [x] `P4-01` Backend Workflow & Audit Log for Customer Location Requests
- **Scope:** Backend (`Modules\LoanManagement`)
- **Target Files:**
  - New migrations: `loan_location_requests` (`id`, `business_id`, `location_id`, `customer_id`, `requested_by_staff_id`, `loan_id`, `thread_id`, `mode` [`once`|`live`], `duration_minutes`, `reason`, `status` [`pending`|`approved`|`rejected`|`expired`|`stopped`], `expires_at`, `responded_at`, timestamps) and `loan_location_points` (`request_id`, `customer_id`, `latitude`, `longitude`, `accuracy`, `recorded_at`)
  - New controllers: `StaffLocationRequestController`, `CustomerLocationRequestController`
  - `backend/Modules/LoanManagement/Routes/api.php`
- **Tasks:**
  - Staff endpoints (guarded by `loan.location.request` / `loan.location.view` + branch scope):
    - `POST /location-requests` (creates request, posts optional interactive card message in chat thread, sends high-priority FCM push to customer).
    - `GET /location-requests/{id}` & `GET /customers/{id}/location-requests` (latest point + track history).
    - `POST /location-requests/{id}/stop`
  - Customer endpoints (guarded by owning customer):
    - `GET /customer/location-requests/pending`
    - `POST /customer/location-requests/{id}/respond` (`approve` / `reject` + initial lat/lng)
    - `POST /customer/location-requests/{id}/ping` (accepts periodic GPS updates only while `status = approved` and `now() < expires_at`)
    - `POST /customer/location-requests/{id}/stop`
  - Auto-expire stale requests and broadcast live coordinate updates over WebSocket to the requesting branch/staff.
- **Acceptance / Review Criteria:**
  - Backend rejects `ping` calls if request is `pending`, `rejected`, `stopped`, or past `expires_at` (`422`).
  - Full audit trail exists for who requested location, when, why, and whether the customer approved or rejected.

### [x] `P4-02` Flutter UI for Requesting, Approving & Viewing Live Location
- **Scope:** Flutter (`lib/shared/presentation/screens/gps_tracking_screen.dart`, `lib/features/chat/`, `lib/features/staff/`)
- **Target Files:**
  - `lib/shared/presentation/screens/gps_tracking_screen.dart`
  - `lib/features/chat/presentation/screens/chat_detail_screen.dart`
  - `lib/features/staff/presentation/screens/staff_customer_detail_screen.dart`
  - New Customer Location Request Approval Dialog / Active Sharing Banner widget
- **Tasks:**
  - **Staff/Owner Side:**
    - Add **"Request Live Location"** button on `StaffCustomerDetailScreen` and inside `ChatDetailScreen` (permission-gated by `loan.location.request`).
    - Dialog to choose mode (*Current Pin Only* vs *Live 15m / 30m / 60m*) and reason.
    - Upgrade `GpsTrackingScreen` to render target customer marker, accuracy circle, last-updated timestamp, distance/directions link, and live updates + "Stop Watching" button.
  - **Customer Side:**
    - Show explicit consent modal when a request arrives (requester name, branch, reason, duration, Approve / Decline).
    - While live sharing is active, show a persistent visible banner across the Customer app (`"Sharing live location • XX:XX left"`) with a 1-tap **"Stop Sharing"** button.
    - **No silent background tracking** outside an explicitly approved, active request.
- **Acceptance / Review Criteria:**
  - App Store / Google Play location privacy rules are respected (explicit consent, visible active indicator, user-controlled stop, no hidden tracking).
  - Staff can see real-time customer marker movement on `GpsTrackingScreen` during an approved live session.

---

## Phase 5 — Facebook-Style Global Public News Feed (`mysql_feed`) & Telegram Quick Register/Login (Priority: High)

### [x] `P5-01` Dedicated `mysql_feed` Database, Facebook-Style Schema & High-Scale API
- **Scope:** Backend (`backend/Modules/LoanManagement/`)
- **Target Files:**
  - `backend/Modules/LoanManagement/Providers/LoanManagementServiceProvider.php` *(registers `mysql_feed` connection via `DB_FEED_*` env vars)*
  - `backend/Modules/LoanManagement/Database/Migrations/2026_11_27_000006_create_loan_feed_tables.php` *(`loan_feed_posts`, `loan_feed_media`, `loan_feed_reactions`, `loan_feed_comments`, `loan_feed_bookmarks`, `loan_feed_follows`, `loan_feed_reports`)*
  - `backend/Modules/LoanManagement/Entities/LoanFeedPost.php`, `LoanFeedMedia.php`, `LoanFeedComment.php`, `LoanFeedLike.php`
  - `backend/Modules/LoanManagement/Services/LoanFeedService.php` & `FeedController.php` *(cursor pagination, Redis cache + buffered views, 7 Facebook reactions, nested comments)*
  - `backend/Modules/LoanManagement/Services/BranchPermissionService.php` & `Routes/api.php`
- **Remaining Tasks:** *(all completed)*
  - [x] Add Bookmark, Follow (`branch`/`shop`), Share (`shared_post_id`), and UGC Moderation/Report (`loan_feed_reports`) API endpoints (required for Apple/Google public social feeds).
  - [x] Add Artisan scheduled command to flush buffered `Redis::sMembers('loan_feed:views_dirty')` counters into `mysql_feed` every minute and recompute `hot_score`. → `Console/Commands/FlushLoanFeedViews.php` (`loan-feed:flush-views`, scheduled `everyMinute()` in `LoanManagementServiceProvider`).
  - [x] Add Presigned Direct Upload endpoint (`POST /feed/presign-upload`) for global Object Storage (Cloudflare R2 / S3 / MinIO) + HLS video transcoding queue job. → `Jobs/TranscodeFeedVideoJob.php`, dispatched from `LoanFeedService::persistMediaItems()` for video media.
  - [x] Wire optional `send_push` flag in `LoanFeedService::createPost` to broadcast via `LoanNotificationService`.
- **Acceptance / Review Criteria:**
  - `mysql_feed` has zero SQL foreign keys to POS/HR databases so it can live on its own DB server/read-replica cleanly.
  - `GET /api/loan-management/public/feed` uses cursor pagination + Redis cache + `throttle:60,1` and works without `auth:api`.
  - Staff endpoints enforce `loan.feed.*` permissions and `permitted_locations()` branch isolation.

### [x] `P5-02` Backend Telegram Bot Deep-Link Auth & Customer/Lead Registration
- **Scope:** Backend (`Modules\LoanManagement`)
- **Target Files:**
  - New migration: `loan_telegram_auth_sessions` (`token`, `status` [`pending`|`verified`|`expired`], `telegram_user_id`, `telegram_username`, `phone`, `customer_id`, `api_token`, `expires_at`)
  - New controller/service: `TelegramAuthController`, `TelegramAuthService`
  - `backend/Modules/LoanManagement/Routes/api.php`
- **Tasks:**
  - `POST /api/loan-management/public/auth/telegram/init`: creates short-lived `login_token` (5 min expiry) and returns `bot_deep_link` (`https://t.me/<bot>?start=auth_<token>`).
  - Telegram Bot webhook handler: receives `/start auth_<token>` and requests 1-tap **Share Phone Number** (`request_contact`) if phone is not yet linked.
  - Match verified `phone` or `telegram_user_id` against existing POS 6.12 customer record; if not found, auto-create a registered Customer/Lead profile (`phone`, `telegram_user_id`, `name`) so new visitors can Chat & Like immediately.
  - `GET /api/loan-management/public/auth/telegram/{token}/status`: returns `{ status, token, user, is_new_customer }` once verified.
- **Acceptance / Review Criteria:**
  - Existing loan customers logging in via Telegram land directly on their active loans & Customer Dashboard.
  - Expired/reused `login_token` is rejected (`422`); webhook verifies Telegram secret header (`X-Telegram-Bot-Api-Secret-Token`).

### [x] `P5-03` Flutter Public News Feed, Staff Feed CMS & Conditional Landing Route
- **Scope:** Flutter (`lib/features/feed/`, `lib/core/routing/app_router.dart`, `lib/features/customer_dashboard/`, `lib/features/staff_dashboard/`)
- **Target Files:**
  - New: `lib/features/feed/domain/models/feed_post_model.dart`, `lib/features/feed/data/feed_repository.dart`, `lib/providers/feed_provider.dart`
  - New: `lib/features/feed/presentation/screens/public_feed_screen.dart`, `lib/features/feed/presentation/screens/staff_feed_manage_screen.dart`
  - `lib/core/routing/app_router.dart`, `lib/main.dart`
  - `lib/features/customer_dashboard/presentation/screens/customer_dashboard_screen.dart`
  - `lib/features/staff_dashboard/presentation/screens/staff_dashboard_screen.dart`
- **Tasks:**
  - Route `session == null` on splash to `AppRoutes.publicFeed` (`/feed`) instead of forcing login immediately.
  - Route `session.isCustomer` to `AppRoutes.customerHome` (`CustomerDashboardScreen`) and add a **Feed** tab in Customer bottom navigation.
  - Build `PublicFeedScreen`: category filter chips (`All`, `Promo`, `Products`, `Announcements`, `Tips`), Hive cached initial feed, `AuthNetworkImage` (`memCacheWidth` + fixed `AspectRatio`), full-screen image preview, Like/View counts, **Login / Telegram Sign-In** banner, and Hybrid CTA (**Call / Telegram** for guests, **Live Chat** when logged in).
  - Build `StaffFeedManageScreen` (gated by `loan.feed.create` / `loan.feed.delete`) for publishing/deleting branch posts from Staff Dashboard.
- **Acceptance / Review Criteria:**
  - Opening the app logged out displays `PublicFeedScreen`; all `/customer/*` and `/staff/*` routes remain strictly protected.
  - Logging in as a customer navigates to `CustomerDashboardScreen`, with `/feed` accessible from the bottom bar.

### [x] `P5-04` Flutter "Continue with Telegram" UI & iOS Store Compliance
- **Scope:** Flutter (`lib/features/auth/`, `lib/features/feed/`)
- **Target Files:**
  - `lib/features/auth/presentation/screens/customer_login_screen.dart`
  - `lib/features/feed/presentation/screens/public_feed_screen.dart`
  - `lib/features/auth/data/auth_repository.dart`, `lib/providers/auth_provider.dart`
- **Tasks:**
  - Add **"Continue with Telegram"** button on `PublicFeedScreen` banner and `CustomerLoginScreen` (launches Telegram deep link via `url_launcher` and polls `/public/auth/telegram/{token}/status` with timeout & cancel).
  - Add **"Browse Public News Feed"** back-navigation option on `CustomerLoginScreen`.
  - Verify App Store Guideline 4.8 compliance before iOS release (pair with Sign in with Apple if required for third-party sign-in).
- **Acceptance / Review Criteria:**
  - Customer/new visitor completes Telegram confirmation and auto-navigates to `CustomerDashboardScreen` without typing a password.

---

## Section 5 — Verification & Code Review Checklist (For Reviewing Agents)

Run these checks before marking any phase or PR complete:

- **Flutter Static & Test Verification:**
  - [x] `flutter pub get`
  - [x] `flutter analyze` (0 errors, 0 new warnings)
  - [x] `flutter test` (unit tests for permission/branch helpers, KHQR submission parsing, location request & notification models)
- **Backend Verification (`backend/Modules/LoanManagement/`):**
  - [x] `php -l` syntax check on all modified/new PHP files
  - [x] Migrations have valid `up()` and `down()` methods and indexes on `business_id`, `location_id`, `customer_id`, `staff_id`
  - [x] Every staff endpoint validates authentication (`auth:api`), Spatie permission, and `permitted_locations()` branch isolation
  - [x] Every customer endpoint verifies `$model->customer_id === $customer->id`
- **Security & Store Compliance Review:**
  - [x] No hardcoded credentials, secrets, or `ADMINISTRATOR_USERNAMES` bypasses
  - [x] No dummy payment amounts/QR strings left in production screens
  - [x] Location sharing requires explicit customer opt-in and auto-expires
  - [x] Khmer & English strings (`lib/core/lang/app_localizations.dart`) updated for all new screens/buttons
