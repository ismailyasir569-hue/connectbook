# ConnectBook Complete Social Network Development Plan

## Inspection Findings

- Flutter is configured and the Android toolchain is available (Flutter 3.50.1, Dart 3.14.0, Java 17, Android SDK 36).
- The app uses Firebase Authentication and Firestore for its active flows. Android Firebase options match `google-services.json` and the package identifier; the live Firebase project's settings and deployed rules are not verified here.
- Supabase Flutter configuration, repository code, eight ordered migrations, an SQL Editor bundle, and local pgTAP coverage exist. The migrations and RLS have not been applied to or verified on a hosted project.
- Existing dark blue/purple responsive UI, feed, stories, wallet, post creation, profile, friends, search, messages, marketplace/group/job/event/live entry points, and admin shell are preserved.
- iOS runner support is not present in the workspace. Android can be tested now; iOS implementation requires a macOS machine/Xcode for final build validation.
- The configured release keystore and signed release AAB were verified locally. Confirm that the signing identity and version code are approved for the intended Play listing before upload.

## Architecture Decision

Use Supabase as the new primary backend only after project credentials and migration approval are supplied. Keep Firebase code isolated during migration rather than deleting it. Implement a repository/service boundary so existing UI continues to work while reads and writes move to Supabase in phases.

Supabase services:
- Authentication: Supabase Auth
- Database: PostgreSQL tables and RLS policies
- Storage: avatars, media, documents, product images
- Server functions: privileged moderation, verification, promotion approval, campaigns, subscriptions, payment webhooks, and wallet operations
- Edge Functions: external payment and provider callbacks; no service-role key or payment card data in Flutter

## Database Domains

1. Core identity: `profiles`, `roles`, `blocked_users`, `reports`, `moderation_cases`
2. Social: `posts`, `post_media`, `likes`, `comments`, `follows`, `chats`, `chat_participants`, `messages`
3. Verification: `verification_applications`, `verification_documents`, `verification_reviews`
4. Premium: `subscription_plans`, `subscriptions`, `premium_entitlements`
5. Advertising: `ad_accounts`, `advertisements`, `ad_creatives`, `ad_campaigns`, `ad_impressions`, `ad_clicks`
6. Promotions: `promoted_posts`, `promotion_campaigns`, `promotion_events`
7. Marketplace: `business_profiles`, `marketplace_categories`, `marketplace_products`, `orders`, `order_events`, `seller_payouts`
8. Creators: `creator_profiles`, `scheduled_posts`, `creator_metrics`, `audience_snapshots`
9. Partnerships: `brands`, `brand_profiles`, `partnership_campaigns`, `collaboration_requests`, `campaign_deliverables`, `campaign_metrics`

## Security Baseline

- Enable RLS on every table and reject anonymous writes by default.
- Store only public profile fields in public-readable views.
- Protect private verification documents with private buckets and signed URLs.
- Verify ownership in RLS and policies; never trust a Flutter-supplied owner/admin role.
- Keep payment providers server-side. Store provider identifiers and payment status, never card or PIN data.
- Use idempotency keys and server-side transactions for wallet changes, subscriptions, and order state transitions.
- Add reporting and blocking to all major user-generated content types.

## Implementation Phases

### Phase 1 — Backend Foundation
- Status: Supabase dependencies, compile-time configuration, repository
  boundary, and eight ordered migrations are present; Firebase remains active
  and isolated.
- Local verification passed: all eight original migrations replayed, schema lint
  passed, the authorization pgTAP suite passed 38/38, and RLS was enabled on
  all 37 public tables.
- Still required: verify the authorization matrix and storage behavior on a
  separately confirmed non-production hosted project. No hosted project was
  linked or changed during this release review.

Exit criteria: clean analysis/build, local and hosted migration/RLS checks
pass, and no secrets in source.

### Phase 2 — Supabase Auth and Profile Migration
- Sign-in, registration, password recovery, session restore, public profiles, avatar storage, blocking, and reporting.
- Keep demo fallback UI if backend is not configured, but never label demo actions as successful real operations.
- Preserve Firebase compatibility until migration parity is verified.

Exit criteria: auth flows and RLS ownership tests pass on Android.

### Phase 3 — Social Feed and Messaging
- Migrate posts, comments, likes, followers, media, chats, and unread state to Supabase.
- Implement moderation status and blocked-user filtering.
- Preserve existing feed and app-shell features.

Exit criteria: existing social flows pass integration tests and regressions.

### Phase 4 — Marketplace and Safe Transactions
- Product/business/category/search/seller dashboard and order workflow.
- Add order state machine, dispute/report tools, and safe transaction UI.
- Payment provider remains disabled until a provider and server endpoints are configured and tested.

Exit criteria: no invented success; escrow/status transitions only occur through verified server operations.

### Phase 5 — Ads and Promoted Posts
- Advertiser accounts, campaign lifecycle, approval states, spend limits, creative assets, impression/click events, and analytics.
- Sponsored-post placements in feed; clear paid labels.
- Paid activation disabled until payment/budget validation is configured.

Exit criteria: campaign approval, role authorization, and analytics aggregation tests pass.

### Phase 6 — Premium and Verification
- Free/premium plan definitions, entitlement checks, billing-provider subscriptions, ad-free rendering, analytics, profile customization.
- Verification applications, private document storage, review queue, badges, and requirements.
- No real charges until Stripe/Paystack/Flutterwave or approved provider is configured.

Exit criteria: subscription and verification state transitions are provider/idempotency/authorization tested.

### Phase 7 — Creator Tools and Brand Partnerships
- Creator profile, scheduling queue, audience metrics, brand profiles, collaboration requests, campaign deliverables, and campaign reports.
- Add scheduled-job/edge-function support for publishing.

Exit criteria: scheduling and campaign reports work with test data; no fabricated transactions or outcomes.

### Phase 8 — Android/iOS Release Hardening
- iOS runner and target settings where Mac tooling is available.
- Storage permissions, deep links, release policies, privacy declarations, and Play/App Store compliance.
- Upgrade Gradle/AGP/Kotlin warnings and dependency constraints.
- Final migrations, RLS tests, Flutter tests, build, and release verification.

## External Inputs Required Before Implementation

1. Supabase project URL and publishable/anon key for the intended environment.
2. Confirmation whether to replace Firebase or run Supabase plus Firebase temporarily.
3. Apple Developer account/Mac for iOS release validation.
4. Selected payment provider and merchant approval (Stripe/Paystack/Flutterwave or another provider).
5. Brand, ad, premium, creator, verification, and marketplace policy decisions.
6. Storage limits and moderation/admin role policy.

## First Implementation To Be Approved

Phase 1 only: add Supabase foundation and migrations, create repositories, preserve all Firebase functionality, and add tests/RLS validation. No UI replacement or payment activation.
