# ConnectBook project instructions

## Project overview
- This is a Flutter application for Android, using Dart 3.3+ and Flutter 3.27+.
- The package identifier is `com.connectbook.app`.
- Firebase Authentication and Cloud Firestore are the currently active backend for the main app.
- Supabase Auth, repository classes, and SQL migrations are a foundation for migration. Keep Firebase and Supabase isolated until migration parity is verified.
- UI entry points for Shorts, Marketplace, Groups, Jobs, Live, Events, and monetization features may be prototypes; do not represent disabled backend behavior as real.

## Architecture and conventions
- Keep shared app startup and shell code in `lib/main.dart`; feature data pages belong in `lib/data_pages.dart` and monetization features in `lib/business_features.dart`.
- Preserve the existing repository boundary in `lib/supabase_repository.dart`. Keep backend data access out of Widgets and separate database implementations behind interfaces.
- Use the existing dark theme constants and Material 3 patterns. Keep layouts responsive, especially for the mobile and desktop breakpoints already used by the app.
- Follow `analysis_options.yaml`, `prefer_const_constructors: true`, and `avoid_print: true`. Prefer existing types, named parameters, and `const` widgets.
- Keep generated build output and dependencies out of source changes: do not edit `build/`, `.dart_tool/`, or `android/build/`.
- Do not remove or bypass Firebase compatibility while implementing Supabase functionality.

## Backend rules
- Configure Supabase only through `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` or `SUPABASE_ANON_KEY` compile-time environment values. Never add project secrets or service-role keys to Dart or SQL source.
- Before adding a migration, inspect `supabase/migrations/` and choose the next chronological migration number. Keep migrations additive and idempotent where practical.
- Enable RLS on every new Supabase table. Add tests or verification for anonymous, owner, non-owner, moderator, and admin access.
- Never let the client set privileged fields such as `verified`, `premium`, `is_creator`, `is_business`, role assignments, moderation status, wallet balances, order state, or payment status.
- Keep payment providers, webhook verification, idempotency, wallet changes, subscriptions, and privileged moderation operations in authenticated server-side code.
- Never store payment card data, mobile money PINs, provider secrets, or private verification documents in public buckets or Flutter source.
- Preserve `firestore.rules` ownership and admin checks when changing Firestore data access. Firebase admin privileges must come from trusted server-side custom claims, not the client.

## Editing and validation
- Make surgical changes and preserve existing behavior. Do not redesign unrelated screens or replace placeholder flows during a focused fix.
- Add or update the narrowest relevant test under `test/`.
- Before claiming success, run:
  - `flutter pub get`
  - `dart format --output=none --set-exit-if-changed lib test`
  - `flutter analyze`
  - `flutter test`
- For an Android-only change, also run `flutter build apk --debug` when the local toolchain is available.
- For migration or RLS changes, use a Supabase test project and follow `supabase/README.md`. Do not push migrations or deploy rules to a real project unless the user explicitly requests it.
- Do not generate or publish a real release artifact unless explicitly requested. Release signing files include `android/key.properties` and `android/upload-keystore.jks*`; never print, commit, rename, replace, or upload them.

## Test behavior
- Use `test/widget_test.dart` for app-shell/widget regressions and `test/supabase_repository_test.dart` for repository sanitization behavior.
- Mock Firebase and network images in widget tests rather than requiring live services.
- For withdrawal and money flows, state only that a request was created; never imply debit, transfer, or completed payment without a verified server-side implementation.
