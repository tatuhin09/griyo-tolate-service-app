# Griyo Web Port — Initial Compatibility Audit

## Safety boundary
This work is isolated on the `web-version` branch. The `main` branch and Android/iOS source files are not modified by this web preparation.

## Existing backend reality (verified)
- The connected Supabase account contains one active, healthy Griyo-related project. Its existing schema includes profiles, property listings, saved properties, service marketplace data, conversations, alerts, reports and related tables.
- The mobile app does **not** currently run as a Supabase-only app by default. `GRIYO_AUTH_BACKEND` defaults to `firebase`, `GRIYO_PROPERTY_BACKEND` defaults to `firebase`, and `GRIYO_SUPABASE_ENABLED` defaults to `false`.
- The repository contains a Firebase-to-Supabase profile bridge and optional Supabase property repository. Several other app flows still call Firebase Auth / Cloud Firestore directly (including parts of home requests and service marketplace flows).
- Therefore, pointing a new web client only at Supabase would NOT automatically make every current mobile feature share the same data. It could split accounts or show incomplete data.
- No Supabase schema, production data, auth settings, or storage policies have been changed during this audit.

## Chosen compatibility rule
Preserve the current mobile app and its production data. The first web release must use the same existing backend services and account identity mapping as the mobile app, not create a parallel database. Where the mobile app currently uses Supabase, the web app must use this same Supabase project. Where mobile still uses Firebase, the web app must use the same Firebase project until that feature is deliberately migrated and tested. Do not migrate mobile auth or data stores as part of the initial web port.

## Web blockers to resolve before claiming feature parity
1. Firebase initialization currently calls `Firebase.initializeApp()` without explicit web Firebase options. The web build needs supported Firebase web options from the existing Firebase project.
2. Supabase native authentication redirect URLs currently use the custom mobile scheme `bd.griyo.app://...`. Web needs its own HTTPS callback URLs and matching Supabase Auth redirect allow-list if Supabase Auth is enabled for web.
3. Some flows rely on native capabilities or plugins (push notifications, image/video selection, geolocation, map rendering and platform channels). Each needs a web-compatible implementation or a graceful web-specific fallback.
4. Cloudinary uploads use `MultipartFile.fromPath`, which is not a browser file-selection flow. Web upload needs browser file bytes and upload progress/error handling.
5. Some service and home-request screens use Cloud Firestore directly, so the same Firebase project must be configured for web if those flows are included.
6. The current mobile bottom navigation and screen layouts need responsive desktop/tablet navigation; preserve brand styling and behavior rather than forcing pixel-identical geometry across different screen sizes.

## Implementation sequence
1. Confirm the existing Firebase project configuration and preserve the mobile app's current auth/data routing.
2. Configure the web app to use the same Supabase project and existing Firebase project where currently required.
3. Add web-safe image/video upload, location permission handling, maps and notification fallbacks.
4. Audit each screen and service for web compatibility; keep shared repositories and business rules where possible.
5. Add web-specific tests and CI build checks. Validate sign-in, listing read/create/edit, search/filter, saved items, profile, service flows and authorization against staging/test accounts.
6. Deploy only after the web build and browser smoke tests pass.

## Validation status
This is an initial source audit and web metadata preparation only. A Flutter web build, browser end-to-end tests, live backend tests and deployment have not yet been run. Do not treat the web app as production-ready until those checks pass.
