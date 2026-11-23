# tolet_app

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
# research

## Griyo local setup

Run `flutter pub get`. For the Supabase build, copy `config/supabase.example.json` and `config/barikoi.example.json` to their matching `.local.json` paths and fill in the local client settings. Use only the Supabase publishable key in Flutter.

Android Firebase configuration belongs in `android/app/google-services.json` on the developer machine or in protected CI configuration. Keep release signing files and server credentials in their respective secret stores.

```sh
flutter run --dart-define-from-file=config/supabase.local.json --dart-define-from-file=config/barikoi.local.json
```

The Supabase migrations and server functions are in `supabase/`. The administration dashboard is maintained in the separate `tatuhin09/griyo-admin` repository.
