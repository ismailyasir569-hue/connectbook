# ConnectBook Google Play release checklist

Status snapshot: 2026-12-03. The project and policy site are published, but
this is an engineering checklist, not legal advice or a completed Play Console
declaration. Do not mark the release ready until every required item is
verified in the target Play Console and backend environments.

## Owner-provided release decisions

The following are owner-reported decisions from 2026-12-02, not independently
verified legal, operational, or Play Console facts:

- The owner identifies as Yasir Ismail in Ghana. Confirm the exact legal
  publisher/controller name and whether publication is as an individual or
  registered entity.
- `supportconnectbook@gmail.com` is the proposed public support and moderation
  contact. Confirm that the mailbox is controlled and monitored before
  publishing it.
- The first launch market is Ghana and the intended minimum age is 13. The
  Play Console target-audience and child-directed-content declarations still
  need explicit confirmation.
- The owner intends to review reports personally, with a target response time
  of 48 hours. This is not yet a verified staffed process. Current in-app
  reporting writes to the configured backend; it does not email reports to
  the support address.
- Data-retention periods still require legal review.
- The owner has confirmed Supabase-only as the release backend decision.
  Firebase must not be deployed or used for release data paths. The current
  app is not migrated: core feed, wallet, safety, moderation, and
  account-deletion paths still use Firebase, and the previously verified
  release bundle was built without Supabase configuration. Supabase-only is a
  target decision, not the current app behavior; publishing is blocked until
  every shipped data path and account-deletion flow is migrated and verified.
- The public policy site is hosted with GitHub Pages from `main` / repository
  root. The live page URLs, each verified to return HTTP 200 on 2026-12-03, are
  `https://ismailyasir569-hue.github.io/connectbook/connectbook-policies/privacy.html`,
  `https://ismailyasir569-hue.github.io/connectbook/connectbook-policies/terms.html`,
  and `https://ismailyasir569-hue.github.io/connectbook/connectbook-policies/delete-account.html`.
  Hosting is complete; legal content, deletion processing, and use of these
  URLs in the app and Play Console still need verification.

## Verified locally or read-only

- [x] Package ID is `com.connectbook.app`.
- [x] The merged Android manifest targets API 36, which meets Google's current
  API 36 requirement for new apps and updates submitted after August 31, 2026.
- [x] The latest release AAB was rebuilt after the local safety changes at
  `build/app/outputs/bundle/release/app-release.aab` (60,046,278 bytes), and
  `jarsigner` verified its signature. The signing certificate is self-signed;
  its SHA-256 fingerprint is
  `CD:14:52:AB:E1:70:F2:0B:56:F4:1C:78:BD:39:2B:C1:C5:52:FE:FD:63:3B:B1:1F:B2:BC:12:D3:8E:2A:18:E5`
  and is valid through April 16, 2054. Its match to the Play Console upload
  certificate still needs owner verification.
- [x] `flutter pub get`, Dart formatting, `flutter analyze`, and `flutter test`
  passed for the prior Firebase-backed implementation. Those results do not
  verify the Supabase-only release.
- [x] Supabase startup no longer swallows initialization errors: a configured
  but invalid Supabase setup fails visibly. Supabase is initialized only when
  compile-time URL and publishable/anon key values are supplied; do not include
  a service-role key in the client. The verified release bundle has no Supabase
  configuration and is not a Supabase-only release candidate.
- [x] Unused image-picker and Google Sign-In packages were removed because
  there are no Dart call sites. Camera and broad media permissions have also
  been removed from the app manifest.
- [x] The wallet no longer shows a fabricated sample balance when the backend
  has no balance value; it displays "Balance unavailable."
- [x] The SQL Editor bundle contains all nine ordered migrations, has a
  transaction wrapper, and has no standalone `DELETE FROM` or `TRUNCATE`
  statements. It has not been executed against a hosted database.

## Required product, privacy, and policy work

### Privacy, Data safety, and deletion

- [x] Publish a simple, public, HTTPS GitHub Pages site with
  `privacy.html`, `terms.html`, and `delete-account.html`. Pages is enabled for
  `main` / repository root; the policy files are served under
  `connectbook-policies/`. All three published URLs returned HTTP 200 on
  2026-12-03.
- [ ] Before release, confirm the legal publisher/controller name and a
  monitored contact address, review the live policy content, verify the
  deletion-request route end-to-end, and put the published URLs in the app and
  Play Console as applicable. The proposed `supportconnectbook@gmail.com` has
  not been independently verified; `privacy@connectbook.com` was also
  previously suggested and is likewise unverified.
- [ ] Prepare an accurate Data safety declaration, including SDK/service
  collection and sharing. Confirm every answer against production behavior
  and Supabase/provider documentation after the Supabase-only migration; do
  not infer “no collection” from the absence of Analytics or advertising
  packages.
- [ ] Complete Play Console's data-deletion questions.
- [ ] Complete and end-to-end test Supabase account deletion, including
  deletion/anonymization of all applicable user data and any legally required
  retained records. Source now includes a Supabase deletion Edge Function and
  migration `202612030001`, but they have not been deployed or hosted-tested.
- [ ] Make the public `delete-account.html` page explain how a user can request
  deletion without reinstalling the app, identify what is deleted or retained,
  and provide a working request route. Verify that route end-to-end before
  entering its URL in Play Console.
- [ ] Set and document legal retention periods for Supabase user data and any
  withdrawal or other legally required records before release.
- [ ] Decide and document retention periods, support contact, data security,
  data sharing, and handling of legal/financial records. Verify that the
  selected support contact is owned and monitored.

### Current code data inventory to validate for the form

This is a source-derived inventory, not a final policy classification:

- Current source/build (not the intended release): Firebase Authentication
  accounts and Firestore user/profile data, posts, comments, likes, chats,
  messages, and feature/listing content.
- Withdrawal requests: amount, currency, mobile-money network, and phone
  number. The app creates a pending request only; it does not transfer money.
- User-entered profile/listing fields may contain a location or website.
  Current Android source does not request device location.
- Supabase repositories and migrations are present, but the verified release
  bundle did not include Supabase configuration. Rebuild the inventory from
  the migrated Supabase-only app and its exact SDKs before completing Data
  safety; do not submit this current Firebase-backed inventory as if it were
  the final Supabase inventory.
- Recheck the merged release manifest and transitive SDK inventory after every
  dependency change. No camera/media picker call sites were found in Dart.

### User-generated content and safety

- [ ] Publish the complete Terms of Use on the public policy site and require
  acceptance before creating or posting user-generated content. The current
  local consent flow records versioned Community Rules and Terms acceptance
  through Firebase; migrate and verify consent storage with Supabase.
- [ ] Migrate and verify in-app report/block controls, moderator authorization,
  and moderation actions against a non-production Supabase project with RLS
  enabled. Current Firebase-backed controls are not proof of Supabase
  authorization or hosted behavior.
- [ ] Define and staff a moderation process to review reports and take action.
  Staffing and the stated 48-hour response target remain unverified. Confirm
  moderator/admin authorization is provisioned and enforced by trusted
  Supabase-side controls, not user-editable client fields.
- [ ] Complete the content-rating questionnaire and choose the correct age
  groups and target audience. The owner selected a general audience not
  directed to children; the actual age groups and rating still need to be
  confirmed in Play Console. Do not target children unless the product,
  moderation, privacy, and Families-policy requirements are met.
- [ ] Confirm listing text and screenshots do not present prototype
  destinations, pending withdrawal requests, marketplace orders, live video,
  or payment processing as operational services.

### Play Console listing and app access

- [ ] Confirm the developer account's testing-track and review requirements.
- [ ] Verify `versionCode` is unused in this Play listing. Current source
  version is `1.0.0+1`; Play Console history was not accessible.
- [ ] Confirm the upload certificate is the upload key registered for this
  Play app and review Play App Signing enrollment.
- [ ] Supply and review app icon, feature graphic, phone screenshots, app name,
  short and full descriptions, category, support email, and website.
- [ ] Provide reviewer access instructions and a controlled test account if
  features require sign-in. Do not create or expose privileged accounts for
  this purpose.
- [ ] Complete Ads, App access, Target audience, Content rating, Data safety,
  Data deletion, and privacy-policy declarations in Play Console.
- [ ] Verify countries/regions, contact details, and any local legal
  requirements before rollout.

### Owner's console steps (complete in this order)

Do not start a Play production release or submit declarations until the app
has been migrated to Supabase, the non-production authorization/deletion tests
pass, and the final policy pages are live.

1. **Supabase Dashboard — create and verify the backend**
   - Open [Supabase Dashboard](https://supabase.com/dashboard) and create or
     select a dedicated non-production project. Confirm owner, region, billing,
     Auth providers, database, and storage settings.
   - Apply/replay the reviewed migrations to that non-production project only.
     Verify RLS on every table and the authorization/storage matrix for
     anonymous, owner, non-owner, moderator, and admin access.
   - Test every migrated app flow, especially signup/login, consent, feed,
     wallet/withdrawal request, reporting/blocking/moderation, and account
     deletion. Confirm account/data migration or a safe existing-user
     transition; do not silently strand Firebase users.
   - Only after the non-production checks pass, select the production Supabase
     project and complete the approved migration/backup/rollback plan. Keep
     service-role keys server-side; provide the app only its project URL and
     publishable/anon key at build time.
2. **Free policy site — verify and use**
   - Hosting is complete: GitHub Pages uses `main` / repository root because
     branch publishing does not support selecting `connectbook-policies/`
     directly. The live pages, verified over HTTPS, are:
     `https://ismailyasir569-hue.github.io/connectbook/connectbook-policies/privacy.html`,
     `https://ismailyasir569-hue.github.io/connectbook/connectbook-policies/terms.html`,
     and
     `https://ismailyasir569-hue.github.io/connectbook/connectbook-policies/delete-account.html`.
   - Before entering them in Play Console or shipping them in the app, verify
     policy text, publisher identity, retention, data sharing, and contact
     details. Test the deletion-request route end-to-end; a published page
     does not mean Supabase deletion processing is implemented.
3. **Play Console — app identity and integrity**
   - Open [Google Play Console](https://play.google.com/console/), select
     ConnectBook, and verify the package name is `com.connectbook.app`.
   - Open **Test and release / App integrity** (label may vary), confirm Play
     App Signing enrollment, and compare the registered upload certificate to
     the release signing certificate. Do not upload if they do not match.
   - Check the app's release history and confirm the next `versionCode` has
     never been used. Current source version is `1.0.0+1`; set a new code in
     the eventual release build if `1` is already taken.
4. **Play Console — App content declarations**
   - Open **Policy and programs / App content** and complete each item:
     **Privacy policy** (actual HTTPS privacy URL), **Ads**, **App access**
     (reviewer sign-in steps and controlled non-privileged test account, if
     needed), **Target audience and content** (confirm age groups and
     child-directed status), **Content rating** (answer the questionnaire),
     **Data safety** (match the final Supabase app and SDK behavior), and
     **Data deletion** (working public deletion-request URL and accurate
     deletion/retention explanation).
   - Resolve every warning shown on the App content page. Do not claim features,
     collection practices, or deletion behavior that have not been verified.
5. **Play Console — store listing and availability**
   - Open **Grow users / Store presence / Main store listing** (label may vary).
     Enter the approved app name, short/full descriptions, category, icon,
     feature graphic, screenshots, verified support email, and website/policy
     links. Ensure screenshots and text do not imply prototypes or pending
     withdrawals are operational.
   - Open **Countries/regions** and choose the approved launch regions. Confirm
     developer contact details and local requirements.
6. **Play Console — testing and submission**
   - Open **Test and release / Testing** and follow the testing track and
     duration/tester requirements displayed for this developer account.
   - After the Supabase-only release artifact is built and its signing/version
     are verified, upload it to the required test track, provide release notes,
     invite testers, and resolve test-track feedback.
   - Open **Production**, review the generated changes summary and policy
     declarations, and submit for review only after every release gate in this
     checklist is verified. Do not roll out before Play approves the release.

## Backend verification gates

- [ ] Supabase-only migration is a release blocker. A static source review found
  Firebase Auth/Firestore dependencies in core app shell, feed, comments,
  wallet/withdrawals, consent, chat, reporting/blocking, moderation, and account
  deletion. Supabase currently covers selected auth/profile/follow/messaging/
  admin/business paths only; Supabase   account deletion source exists but has not been deployed or verified. Migrate
  every shipped data path and define existing-user/data transition before
  removing Firebase runtime dependencies.
- [ ] Create/select a dedicated non-production Supabase project, review all
  migrations, and run migration, RLS, storage, and feature integration tests
  there. No hosted Supabase project was linked or changed during this review.
- [ ] Verify account deletion and public deletion requests end-to-end against
  Supabase, including retained-record behavior and authorization. The current
  Firebase callable/client flow is not the release deletion implementation.
- [ ] Confirm the release build initializes Supabase with the intended
  environment's URL and publishable/anon key and has no active Firebase
  Auth/Firestore/Functions release data paths. Never put a service-role key
  into the app.
- [ ] Firebase deployment is out of scope for the confirmed Supabase-only
  decision. Do not deploy Firestore rules or Firebase Functions for this
  release. Preserve the current Firebase code only as legacy until migration
  parity and the user/data transition are verified.

## Android build compatibility

- [x] Rebuilt the release AAB with the updated Gradle wrapper and Android
  Gradle Plugin. The merged manifest confirms package `com.connectbook.app`,
  min SDK 24, target SDK 36, and no camera or broad media permissions; the AAB
  signature verifies.
- [ ] Resolve remaining Flutter/Gradle compatibility warnings before their
  announced support windows expire. Flutter warns that Kotlin 2.4.10 will
  soon be unsupported and recommends at least 2.4.20; the Firebase
  `cloud_functions` Android plugin still applies the legacy Kotlin Gradle
  Plugin and must be removed or replaced as part of Supabase-only migration.
  The app Gradle script's deprecated Groovy property syntax was updated, and
  Gradle's heap was raised to 2 GB. No Android build was run for this checklist
  update; the previously verified AAB predates the Supabase-only decision and
  is not a Supabase-only release artifact.

## Official policy references

- [Google Play target API requirements](https://support.google.com/googleplay/android-developer/answer/11926878?hl=en)
- [Google Play Data safety](https://support.google.com/googleplay/android-developer/answer/10787469?hl=en)
- [Google Play account deletion requirements](https://support.google.com/googleplay/android-developer/answer/13327111?hl=en)
- [Google Play user-generated content policy](https://support.google.com/googleplay/android-developer/answer/9876937?hl=en)
- [Prepare your app for review](https://support.google.com/googleplay/android-developer/answer/9859455?hl=en)
