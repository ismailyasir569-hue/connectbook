# ConnectBook Flutter app

Dark social-network app foundation based on the supplied ConnectBook screen. The Android package id is `com.connectbook.app`.

## Supabase configuration

The app reads its Supabase URL and client key from compile-time environment values; neither is embedded in Dart source. For testing, use only a separately confirmed non-production project and its publishable key (or legacy anon key):

Without these values, Supabase stays uninitialized and Firebase remains the
active backend. If configured Supabase initialization fails, startup reports
the error instead of silently falling back to Firebase. The verified release
bundle was built without Supabase values.

```sh
flutter run \
  --dart-define=SUPABASE_URL=<non-production-project-url> \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<non-production-publishable-key>

flutter build appbundle --release \
  --dart-define=SUPABASE_URL=<non-production-project-url> \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<non-production-publishable-key>
```

Never add a Supabase service-role key, database password, or access token to the Flutter app or repository. Link only a confirmed non-production project. Review the migration plan before applying and do not target production as part of release verification:

```sh
npx supabase login
npx supabase link --project-ref <confirmed-non-production-project-ref>
npx supabase migration list
npx supabase db push --dry-run
# Apply only after the non-production target and plan are approved.
npx supabase db push
```

## Included

- Dark responsive home screen with shortcuts, stories, wallet balance card, composer, trending panel, and feed.
- Firebase email/password account creation and sign-in.
- Firestore feed stream, text post creation, like counter, and comment creation.
- Firebase community safety flows: rules acceptance, reporting posts/comments,
  blocking authors, and a moderator report queue backed by trusted Firebase
  custom claims. Local Firestore rules require acceptance before UGC writes.
- A Firebase account-deletion flow with recent-login confirmation and
  server-side cleanup. The callable function is local source only and is not
  deployed; it must be tested in a separate Firebase project before release.
- Wallet view and a Firestore withdrawal-request form for Ghana mobile money networks.
- Profile, messages/friends entry points, feature pages for Shorts, Marketplace, Groups, Jobs, Live and Events, and a Firebase owner control center with claim-gated platform metrics, moderation navigation, and server-checked withdrawal rejection.
- Firestore security rules and local emulator tests in `firestore.rules` and `firebase/rules-tests/`.

Shorts, media upload/hosting, live video, marketplace orders, jobs, groups,
event management, and real payment processing need their corresponding backend
and product flows. Their destinations are present as UI entry points; those
services are not falsely represented as live. The Firebase report queue and
blocking flows are starter moderation controls, not a staffed or complete
moderation operation. Withdrawal requests only create a pending request. They
do not debit a wallet or send money.

## Firebase setup

1. Install Flutter, Android Studio/Android SDK, and the FlutterFire CLI. Android Firebase options and `google-services.json` are currently configured for the same project and package. Verify that project is the intended environment before release. Run `flutterfire configure --platforms=android` only when intentionally changing Firebase projects:

   ```sh
   flutter pub get
   dart pub global activate flutterfire_cli
   flutterfire configure --platforms=android
   ```

   Select the intended Firebase project and register Android package `com.connectbook.app`. The generated values in `lib/firebase_options.dart` must continue to match `android/app/google-services.json`.

2. In Firebase Console, enable **Authentication → Email/Password** and create a **Cloud Firestore** database. Test the rules against the Firebase Emulator before deployment. Deploy rules only to a separately confirmed non-production Firebase project; never use an implicit CLI default:

   ```sh
   firebase deploy --only firestore:rules --project <confirmed-non-production-firebase-project>
   ```

   The rules currently require the versioned Community Rules consent document
   before Firebase UGC creation. Do not deploy them until the consent UI, UGC
   paths, and moderator claims have been verified against the intended
   non-production project. The test harness is in `firebase/rules-tests/`.
   Start the emulator with
   `firebase emulators:start --project demo-connectbook --only firestore`, then
   in another terminal run `cd firebase/rules-tests &&
   FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 npm test`.

3. Grant owner access only from a trusted Admin SDK environment after verifying the account and project. Never grant admin from the client app. The owner control center refreshes and verifies the Firebase `admin` custom claim before loading owner data. Supabase admin access remains separate.

4. Account deletion and withdrawal rejection are implemented in `functions/`.
   Account deletion requires a recent Firebase sign-in. Withdrawal rejection
   requires the trusted `admin` custom claim, records the reviewer and reason,
   and only transitions a pending request to rejected. Firestore client writes
   to withdrawal requests are denied, including for admin-claim clients. The local integration test exercises these callables with
   Auth, Firestore, and Functions emulators; it refuses non-demo project IDs
   and non-local Auth/Firestore emulator hosts. Run it with Node 20:

   ```sh
   export RUN_DELETE_ACCOUNT_EMULATOR_TESTS=1
   export FIRESTORE_EMULATOR_HOST=127.0.0.1:8080
   export FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099
   firebase emulators:exec --project demo-connectbook-deletion \
     --only auth,firestore,functions \
     functions/test/run_delete_account_emulator_tests.sh
   ```

   Before deployment, confirm the Cloud Functions billing plan, choose a
   function region compatible with the Firestore location, finalize the legal
   withdrawal-record retention period, and test the callable in a separate
   Firebase project. Emulator success does not prove hosted behavior. No
   function or rules have been deployed by this project change. Supabase
   account-deletion source includes an Edge Function and migration, but hosted
   deployment and end-to-end verification remain required.

5. Before handling real money, integrate a licensed payment provider through
   authenticated server-side Cloud Functions, add idempotency and transaction
   records, and test provider callbacks. Never store mobile money PINs or
   provider secrets in this app.

## Build a Play Store AAB

Install the Android SDK and accept Android licenses, then run:

```sh
flutter pub get
flutter build appbundle --release
```

The output is `build/app/outputs/bundle/release/app-release.aab`. The current release signing configuration and bundle were verified locally; confirm the configured upload key is the one approved for the intended Play listing. Set a version code not previously used by that listing, verify the production Firebase project and deployed rules, and complete Play Console app content, privacy, data-safety, and testing requirements before publishing.

Track remaining submission requirements in the
[Google Play release checklist](./GOOGLE_PLAY_RELEASE_CHECKLIST.md). A
successful local build does not by itself mean the app is ready to publish.

## Project files

- `connectbook-policies/` — public Privacy Policy, Terms of Use, and account-deletion pages for GitHub Pages.
- `lib/main.dart` — app UI and starter Firebase flows.
- `assets/connectbook_logo.svg` — editable ConnectBook social logo artwork.
- `android/app/src/main/res/` — adaptive and legacy Android launcher icon.
- `lib/firebase_options.dart` — generated FlutterFire configuration; verify it matches the intended Firebase project.
- `pubspec.yaml` — Flutter and Firebase dependencies.
- `android/` — Android Gradle/app configuration.
- `firestore.rules` — current Firestore access-control rules.
