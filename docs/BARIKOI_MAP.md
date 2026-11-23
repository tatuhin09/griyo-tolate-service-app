# Barikoi maps in Griyo

The Home map, listing map and owner location picker all use the Barikoi vector style through MapLibre. They share one configuration. MapLibre supports Android, iOS and web in this project. Android builds for this MapLibre version require JDK 21.

Paste your Barikoi map API key into `config/barikoi.local.json`. If the local file does not exist, copy `config/barikoi.example.json` to that path first. The local file is ignored by Git. Flutter build settings are visible in a distributed app, so use a key that Barikoi permits in a client app and apply any available key restrictions in its dashboard.

Run the Android app with the configuration:

```sh
flutter run --dart-define-from-file=config/barikoi.local.json
```

For a debug APK, use the same configuration:

```sh
flutter build apk --debug --dart-define-from-file=config/barikoi.local.json
```

The owner confirms a point by tapping the building or entrance. The picker requests a display address once on confirmation. If the lookup fails, the owner can enter the address in the post form. Address lookup never changes the selected coordinates. Existing saved points are used as-is. Correct an existing listing at the source if its saved coordinates are wrong.

Home map pins share a marker only when their coordinates are identical. Family and bachelor use the preferred tenant field, and showroom uses the property type. A shared marker shows its lowest numeric rent and opens the list of units at that point.

Check map usage and reverse-geocoding usage in the Barikoi dashboard. An address lookup and a map session are different operations.

[Barikoi Flutter map guide](https://docs.barikoi.com/flutter/Barikoi%20Map%20Flutter/add-a-simple-map)
