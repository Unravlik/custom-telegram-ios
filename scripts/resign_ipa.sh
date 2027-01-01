#!/usr/bin/env bash
# Re-signs the complete IPA (app + all embedded extensions/frameworks) with a single
# certificate and provisioning profile. Works with wildcard/enterprise profiles.
set -euo pipefail

IPA_IN="$1"
IPA_OUT="$2"
PROFILE="$3"
IDENTITY="$4"

WORK="$(mktemp -d -t resign.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

unzip -q "$IPA_IN" -d "$WORK"
APP="$WORK/Payload/Telegram.app"

openssl smime -inform der -verify -noverify -in "$PROFILE" -out "$WORK/profile.plist"
python3 - "$WORK/profile.plist" "$WORK/entitlements.plist" <<'PY'
import plistlib
import sys

with open(sys.argv[1], "rb") as f:
    profile = plistlib.load(f)
with open(sys.argv[2], "wb") as f:
    plistlib.dump(profile["Entitlements"], f)
PY

find "$APP" -type f -name 'embedded.mobileprovision' -exec cp "$PROFILE" {} \;

# Sign nested code deepest-first: frameworks/dylibs, then extensions, then the app.
find "$APP" -depth \( -name '*.framework' -o -name '*.appex' -o -name '*.dylib' \) -print0 \
  | while IFS= read -r -d '' item; do
      if [ "${item##*.}" = "appex" ]; then
        codesign -f -s "$IDENTITY" --entitlements "$WORK/entitlements.plist" --generate-entitlement-der "$item"
      else
        codesign -f -s "$IDENTITY" "$item"
      fi
    done

codesign -f -s "$IDENTITY" --entitlements "$WORK/entitlements.plist" --generate-entitlement-der "$APP"
codesign --verify --deep --strict "$APP"

(cd "$WORK" && zip -q -r "$IPA_OUT" Payload)
echo "Re-signed IPA ready: $IPA_OUT"
