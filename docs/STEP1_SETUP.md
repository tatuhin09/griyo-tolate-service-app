# Griyo Step 1 — install and verify

**Status: implementation prepared; Flutter builds, remote Supabase connection and database execution are still pending.** This is not a production deployment or auth migration. Current screens continue to use Firebase. No Firebase data or configuration files are replaced.

## 1. Apply the update on Ubuntu

Quit the running Flutter process before applying. Download `griyo-step1-foundation.zip` into Downloads, then run:

```bash
cd ~/Downloads &&
griyo_patch_dir=$(mktemp -d "$HOME/Downloads/griyo-step1.XXXXXX") &&
unzip griyo-step1-foundation.zip -d "$griyo_patch_dir" &&
python3 "$griyo_patch_dir/griyo-step1-foundation/apply_update.py" --project ~/tolet_app &&
cd ~/tolet_app &&
flutter pub get &&
flutter analyze &&
flutter test &&
flutter build apk --debug
```

The installer checks SHA256 for every changed existing file and every payload. It refuses conflicting/newer files before applying anything. Do not bypass a conflict: share the named current file so the patch can be rebased. An unchanged second run prints `GRIYO_STEP1_ALREADY_APPLIED`. Backups are printed after installation; the script never starts a deployment or edits database data.

The archive uses `name: tolet_app` and SDK `^3.12.2`. Keep the existing Dart package name so package imports stay valid. Run `flutter --version` to verify the local SDK. The lockfile is intentionally untouched because dependency resolution was unavailable here. `flutter pub get` must resolve `supabase_flutter: 2.17.2`, remove the unused direct dotenv dependency from the lock graph if appropriate, and update `pubspec.lock` on your PC. Save that lockfile after resolution. A dependency conflict must be investigated, not solved with blind overrides or a full dependency upgrade.

Existing analyzer warnings may stop the chained command before tests. If so, share the complete output; this patch does not certify the app free of pre-existing warnings.

After checks pass, reconnect the phone as usual and run:

```bash
cd ~/tolet_app
flutter run
```

Smoke-test current Firebase login/logout, owner property list/detail, Saved, messaging, customer/provider mode, image upload and map location. These are existing flows, not migrated Supabase flows.

## 2. Prepare a separate Griyo staging backend

Create a **new dedicated Griyo Supabase project**. Do not use the Education SaaS database. Keep public signup closed until the auth migration is ready. Follow `docs/STEP1_DATABASE.md` to apply both versioned migrations and execute the security suite in a disposable staging/local database. Those migrations do not import Firebase users, listings or bookings.

Step 1 creates protected identity and geospatial foundations, not the final schemas for every module. Client property/provider reads remain denied. Storage is private and insert-only during staging; current uploads continue to use Cloudinary. There is no public image-delivery or cleanup integration yet.

## 3. Enable only the optional Supabase SDK

After the staging project has passed its database checks, create the local public configuration:

```bash
cd ~/tolet_app
cp config/supabase.example.json config/supabase.local.json
```

Edit `config/supabase.local.json`:

```json
{
  "GRIYO_SUPABASE_ENABLED": "true",
  "SUPABASE_URL": "https://YOUR_PROJECT_REF.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "YOUR_PROJECT_PUBLISHABLE_KEY"
}
```

Use the project's public publishable key (or legacy `anon` JWT), never its secret/service-role key, database password or private Firebase credentials. Dart defines are embedded in the compiled app. They are configuration, not secret storage. The example above requires your actual public values; it is not a working connection.

Then run:

```bash
flutter run --dart-define-from-file=config/supabase.local.json
```

`BackendBootstrap.status` distinguishes disabled, initializing, ready, invalidConfiguration and failed. `ready` means SDK initialization completed, **not** that the remote database has been queried successfully. Optional initialization does not block Firebase startup. Errors use fixed diagnostics without token values. There is no app UI backend switch in this step. Deep-link session detection, persistence and refresh are disabled for the optional client; Step 2 must implement secure session storage and the approved Firebase identity migration before Supabase authentication becomes active.

Running normal `flutter run` without the defines disables Supabase again. For code rollback, use the original printed backup directory:

```bash
python3 /absolute/path/to/griyo-step1-foundation/apply_update.py \
  --project ~/tolet_app \
  --rollback /absolute/path/to/tolet_app/.step1-backups/PRINTED_BACKUP_FOLDER
cd ~/tolet_app
flutter pub get
```

Rollback refuses files edited after installation. It restores code only; it does not undo a database deployment or reverse lockfile changes made by `flutter pub get`. Keep the existing lockfile in version control or a separate local backup if exact dependency rollback is required. A partially failed installation preserves its original backup for manual recovery; never force a rollback over a later edit.

## 4. Android production configuration

Normal development keeps `com.example.tolet_app`, matching the existing Firebase Android registration. Changing it silently would break Google/Firebase registration. The internal namespace and MainActivity package also stay intact; those are not the production application ID.

Before release, choose the permanent application ID, register that exact Android app in the existing Firebase project, and configure its Google sign-in signing fingerprints. Place the matching downloaded config at `android/app/src/release/google-services.json`, leaving the existing development config in place. The Google Services build task must validate a matching package. Do not rename the package without updating its registration.

Create a real upload keystore, protect its backup, then copy `android/key.properties.example` to `android/key.properties` and fill `storeFile`, `storePassword`, `keyAlias`, `keyPassword` locally. The keystore path is absolute or relative to `android/`. The example file contains no working credentials. Release cannot silently fall back to the debug signing config.

With registration/signing ready, set the chosen ID for the build (replace the example with the ID actually registered):

```bash
GRIYO_APPLICATION_ID=com.yourcompany.griyo flutter build appbundle --release
```

That command still uses Firebase, as intended for Step 1. Gradle rejects missing/example release IDs, missing signing fields/keystore and the conventional Android debug-key alias. It cannot prove ownership of a keystore; verify the certificate and Firebase fingerprints before distribution. All release entrypoints depend on the validation task. No upload/store publication is performed by this update.

The hardcoded machine JDK path and build-tools version pin were removed. Gradle uses the project's Flutter/AGP defaults and locally configured JDK. Kotlin's plugin is explicitly applied, and the previously concatenated Kotlin/daemon Gradle properties are separated. The existing AndroidX annotation constraint remains unchanged pending a dependency-backed review.

## 5. iOS production configuration

The uploaded source lacks `ios/Runner/GoogleService-Info.plist`; iOS Firebase startup therefore remains unverified. On macOS, select the permanent Release bundle ID and Apple development team in Xcode, register that ID in Firebase, and add the downloaded matching plist to the Runner target and Copy Bundle Resources. Configure any Google sign-in URL scheme required by the chosen OAuth registration. Keep Debug's old bundle ID only while it is still needed for development.

The Runner build script now runs `ios/scripts/verify_release.sh` before Flutter compilation. Release rejects an example/missing ID, a missing/mismatched Firebase plist and a missing team when signing is enabled. This is a preparation check, not proof of correct provisioning or resource bundling. Xcode/archive validation remains required on macOS. Display name is Griyo, unused Google Maps calls/key configuration are removed, and camera/photo usage descriptions support existing media pickers.

## Verification performed here

- Parsed Android manifest and iOS plist; checked required media permission descriptions.
- Parsed Gradle properties, verified the split Kotlin settings and removal of machine-specific JDK configuration.
- Checked remaining source references before removing dotenv asset loading and Google Maps wiring.
- Checked existing compiled Firebase Functions JavaScript syntax; TypeScript build, lint and emulator tests were not run successfully here.
- Ran installer tests for install/rollback, conflict handling, payload integrity, idempotence, dry run, symlink rejection and traversal rejection.
- Exercised iOS script's Debug bypass, example-ID rejection and missing-Firebase rejection on Linux; actual Xcode/macOS success path was not executed.
- Reviewed SQL/RLS and corrected privilege-test expectations, new-project guards and timestamp handling.

Unavailable: Flutter/Dart/Gradle SDK builds, Flutter tests/analyzer, PostgreSQL/PostGIS/pgTAP execution, live Supabase API/Storage tests, and Xcode signing/archive checks. Attempts to obtain SDK/package metadata from dependency hosts timed out. Existing Firestore rule tests require an emulator that was not running. **Do not call Step 1 fully verified until these local/staging gates pass.**

References: [Supabase Flutter package](https://pub.dev/packages/supabase_flutter), [initialization API](https://supabase.com/docs/reference/dart/initializing), [Flutter auth options](https://pub.dev/documentation/supabase_flutter/latest/supabase_flutter/FlutterAuthClientOptions-class.html).
