# Griyo Web Port — Compatibility Audit and Implementation Status

## Safety boundary
All web-port work is isolated on the `web-version` branch. The `main` branch and Android/iOS source files have not been changed. No production backend schema, data, authentication settings or storage policies have been modified.

## Existing backend reality (verified)
- The connected Supabase account contains an active, healthy Griyo-related project. Its existing schema includes profiles, property listings, saved properties, service marketplace data, conversations, alerts, reports and related tables.
- The mobile app does **not** currently run as a Supabase-only app by default. `GRIYO_AUTH_BACKEND` defaults to `firebase`, `GRIYO_PROPERTY_BACKEND` defaults to `firebase`, and `GRIYO_SUPABASE_ENABLED` defaults to `false`.
- The repository contains a Firebase-to-Supabase profile bridge and optional Supabase property repository. Several other app flows still call Firebase Auth / Cloud Firestore directly (including parts of home requests and service marketplace flows).
- Pointing a new web client only at Supabase would NOT automatically make every current mobile feature share the same data. It could split accounts or show incomplete data.
- The first web release must preserve the existing hybrid backend routing and use the same Firebase and Supabase projects for the features that already use them. No parallel database or data migration is part of this port.

## Changes completed on `web-version`
- Improved the Flutter web document title, description, theme color, app metadata and manifest references.
- Added a responsive authenticated-app navigation shell: compact screens retain the existing bottom navigation; wide screens use a persistent desktop sidebar with the same destinations and existing page widgets.
- Added a GitHub Actions workflow for dependency resolution, static analysis, tests and a release web build.
- Added this compatibility audit and validation checklist.

## Web compatibility work still required
1. Firebase initialization currently calls `Firebase.initializeApp()` without explicit web Firebase options. The web build needs supported web options from the existing Firebase project; no Firebase config has been guessed or embedded.
2. Supabase native authentication redirect URLs currently use the custom mobile scheme `bd.griyo.app://...`. Web needs HTTPS callback URLs and matching Supabase Auth redirect allow-list entries if Supabase Auth is enabled for web.
3. Native plugins and capabilities (push notifications, image/video selection, geolocation, map rendering and platform channels) need web implementations or graceful web-specific fallbacks.
4. Cloudinary uploads use `MultipartFile.fromPath`, which is not a browser file-selection flow. Web upload needs browser file bytes and upload progress/error handling.
5. Some service and home-request screens use Cloud Firestore directly, so the same Firebase project must be configured for web if those flows are included.
6. Every screen and service needs a web compatibility pass; responsive navigation alone does not make all screens responsive or all plugins web-compatible.

## Validation gates
- Flutter web release build succeeds.
- Static analysis and automated tests pass.
- Browser smoke tests cover sign-in, listing read/create/edit, search/filter, saved items, profile and service flows.
- Firebase and Supabase web auth/data flows are verified using non-production test accounts with the existing project configuration.
- Upload, maps, browser permissions, notification fallbacks and authorization are tested.
- Only after these gates pass should the web build be deployed or described as production-ready.

## Current validation status
The web shell and CI workflow have been committed, but a Flutter web build and browser end-to-end tests have not yet been confirmed. The workflow has not yet produced a recorded run. Do not treat the web app as production-ready until the validation gates above pass.
