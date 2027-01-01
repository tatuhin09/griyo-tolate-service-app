# Griyo Web Port — Compatibility Audit and Implementation Status

## Safety boundary
All web-port work is isolated on the `web-version` branch. The `main` branch and Android/iOS source files have not been changed. No production backend schema, data, authentication settings or storage policies have been modified.

## Existing backend reality (verified)
- The connected Supabase account contains an active, healthy Griyo-related project. Its existing schema includes profiles, property listings, saved properties, service marketplace data, conversations, alerts, reports and related tables.
- The mobile app supports two distinct authentication modes. `GRIYO_AUTH_BACKEND` defaults to `firebase`, but when set to `supabase`, `main.dart` starts `SupabaseAuthGate` and the app uses the existing `NativeSupabaseAuth` implementation.
- Supabase Auth already implements email/password sign-in, email registration/confirmation, resend confirmation, password recovery and profile bootstrap through `bootstrap_my_profile` and `profiles`.
- When Supabase Auth is enabled, `PropertyRepositories.current` also selects the Supabase property repository automatically. The Supabase home shell already includes rental listings, looking-for requests, services, saved items and profile screens.
- The separate default Firebase mode still has Firebase Auth/Firestore dependencies. For the web build, use the existing Supabase Auth mode rather than mixing Firebase and Supabase identities. Do not migrate mobile users or change the mobile default.
- Supabase-only auth mode does not imply that every native capability (push notifications, phone OTP, maps, uploads, etc.) is automatically web compatible; each must be checked separately.

## Changes completed on `web-version`
- Improved the Flutter web document title, description, theme color, app metadata and manifest references.
- Added responsive navigation to the Supabase authenticated shell: compact screens retain bottom navigation; wide screens use a persistent desktop sidebar with the same Supabase pages.
- Configured the web CI build to compile with the existing Supabase Auth mode and the project's public publishable key (no service-role/secret key).
- Added a GitHub Actions workflow for dependency resolution, static analysis, tests and a release web build.
- Added this compatibility audit and validation checklist.

## Web compatibility work still required
1. Supabase Auth URL Configuration must allow the eventual production origin with `/?griyo_auth=confirm` and `/?griyo_auth=recovery`, plus localhost during development. Set the Site URL to the production origin after the domain is chosen. This is a dashboard setting and has not been changed.
2. Supabase email templates and SMTP/rate limits must be verified for browser confirmation and recovery. If the template uses `{{ .SiteURL }}` rather than `{{ .RedirectTo }}`, verify the resulting URL still matches the redirect allow-list.
3. Native plugins and capabilities (push notifications, image/video selection, geolocation, map rendering and platform channels) need web implementations or graceful web-specific fallbacks.
4. Cloudinary uploads use `MultipartFile.fromPath`, which is not a browser file-selection flow. Web upload needs browser file bytes and upload progress/error handling.
5. Some optional Firebase-dependent flows remain in Firebase mode; the Supabase web build must avoid initializing Firebase-only screens and verify the Supabase equivalents cover the intended web scope.
6. Every screen and service needs a web compatibility pass; responsive navigation alone does not make all screens responsive or all plugins web-compatible.

## Validation gates
- Flutter web release build succeeds.
- Static analysis and automated tests pass.
- Browser smoke tests cover sign-in, listing read/create/edit, search/filter, saved items, profile and service flows.
- Supabase web auth/data flows are verified using non-production test accounts with the existing project configuration.
- Upload, maps, browser permissions, notification fallbacks and authorization are tested.
- Only after these gates pass should the web build be deployed or described as production-ready.

## Current validation status
The Supabase Auth mode and desktop shell are configured for web CI. Flutter web build and browser end-to-end tests are still pending. Supabase Auth redirect allow-list and Site URL settings have not been changed. Do not treat the web app as production-ready until the validation gates above pass.
