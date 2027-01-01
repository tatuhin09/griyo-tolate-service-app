# Griyo Web Port — Initial Compatibility Audit

## Safety boundary
This work is isolated on the `web-version` branch. The `main` branch and Android/iOS source files are not modified by this web preparation.

## Current architecture found
- The repository is a Flutter application with an existing Flutter web shell under `web/`.
- The application has two selectable authentication paths: Firebase (default) and Supabase (build-time `GRIYO_AUTH_BACKEND=supabase`).
- Rental/property repositories support Firebase and Supabase implementations.
- The product includes rental discovery, maps, posting, profiles, saved items, chat, notifications, service marketplace, provider workflows and reporting.
- Supabase schema, migrations and Edge Functions are already in the repository.

## Web blockers to resolve before claiming feature parity
1. Firebase initialization currently calls `Firebase.initializeApp()` without explicit web Firebase options. The web build needs a supported Firebase web configuration or a deliberate Supabase-only web bootstrap.
2. The Supabase native authentication redirect URLs currently use the custom mobile scheme `bd.griyo.app://...`. Web needs its own HTTPS callback URLs and matching Supabase Auth redirect allow-list.
3. Some flows rely on native capabilities or plugins (push notifications, image/video selection, geolocation, map rendering and platform channels). Each needs a web-compatible implementation or a graceful web-specific fallback.
4. Cloudinary uploads use `MultipartFile.fromPath`, which is not a browser file-selection flow. Web upload needs browser file bytes and upload progress/error handling.
5. The current mobile bottom navigation and screen layouts need responsive desktop/tablet navigation and breakpoints; pixel-identical layout is not desirable across different screen sizes, but the brand, visual language and feature behavior should remain consistent.

## Implementation sequence
1. Establish and verify the web authentication/configuration path without changing mobile behavior.
2. Add web-safe image/video upload, location permission handling, maps and notification fallbacks.
3. Audit each screen and service for web compatibility; keep shared repositories and business rules where possible.
4. Add responsive navigation/layout for wide screens while preserving mobile layouts.
5. Add web-specific tests and CI build checks. Validate sign-in, listing read/create/edit, search/filter, saved items, profile, service flows and authorization against a staging backend.
6. Deploy only after the web build and smoke tests pass.

## Validation status
This is an initial source audit and web metadata preparation only. A Flutter web build, browser end-to-end tests, live backend tests and deployment have not yet been run. Do not treat the web app as production-ready until those checks pass.
