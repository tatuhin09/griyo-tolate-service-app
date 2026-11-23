#!/bin/sh
# Called by the Runner build phase before Flutter's build script.
set -eu

case "${CONFIGURATION:-}" in
  Release|Release-*) ;;
  *) exit 0 ;;
esac

case "${PRODUCT_BUNDLE_IDENTIFIER:-}" in
  ''|com.example.*)
    echo 'error: Set the Runner Release bundle identifier to the registered Griyo production ID. See docs/STEP1_SETUP.md.' >&2
    exit 1
    ;;
esac

griyo_firebase_plist="${SRCROOT:?}/Runner/GoogleService-Info.plist"
if [ ! -f "$griyo_firebase_plist" ]; then
  echo 'error: Add the matching Firebase GoogleService-Info.plist to Runner and its Copy Bundle Resources phase.' >&2
  exit 1
fi

griyo_firebase_bundle=$(/usr/libexec/PlistBuddy -c 'Print :BUNDLE_ID' "$griyo_firebase_plist")
if [ "$griyo_firebase_bundle" != "$PRODUCT_BUNDLE_IDENTIFIER" ]; then
  echo 'error: Firebase iOS registration does not match the Release bundle identifier.' >&2
  exit 1
fi

if [ "${CODE_SIGNING_ALLOWED:-YES}" != 'NO' ] && [ -z "${DEVELOPMENT_TEAM:-}" ]; then
  echo 'error: Select the Griyo Apple development team for signed release builds.' >&2
  exit 1
fi
