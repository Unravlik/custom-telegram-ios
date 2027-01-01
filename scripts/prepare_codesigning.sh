#!/usr/bin/env bash
# Decodes the real signing material from GitHub Secrets and imports the certificate
# into the temporary keychain used by codesign (same keychain as Make.py/ImportCertificates.py).
#
# Secrets:
#   SIGNING_P12_BASE64       base64 of your Apple .p12
#   SIGNING_P12_PASSWORD     optional; p12 is re-exported with an empty password
#                            because ImportCertificates.py imports with -P ''
#   SIGNING_PROFILES_BASE64  base64 of a .zip OR a single .mobileprovision
set -euo pipefail

SOURCE_DIR="$1"
TARGET_DIR="$2"

mkdir -p "$TARGET_DIR/certs" "$TARGET_DIR/profiles"
P12_TMP="$(mktemp -t signing.XXXXXX.p12)"
BLOB_TMP="$(mktemp -t signingblob.XXXXXX)"
trap 'rm -f "$P12_TMP" "$BLOB_TMP"' EXIT

echo "$SIGNING_P12_BASE64" | base64 --decode > "$P12_TMP"

if [ -n "${SIGNING_P12_PASSWORD:-}" ]; then
  PEM_TMP="$(mktemp -t signing.XXXXXX.pem)"
  trap 'rm -f "$P12_TMP" "$BLOB_TMP" "$PEM_TMP"' EXIT
  openssl pkcs12 -in "$P12_TMP" -passin env:SIGNING_P12_PASSWORD -nodes -out "$PEM_TMP"
  openssl pkcs12 -export -in "$PEM_TMP" -out "$TARGET_DIR/certs/Signing.p12" -passout pass:
  rm -f "$PEM_TMP"
else
  cp "$P12_TMP" "$TARGET_DIR/certs/Signing.p12"
fi

echo "$SIGNING_PROFILES_BASE64" | base64 --decode > "$BLOB_TMP"

if file "$BLOB_TMP" | grep -qi 'zip archive'; then
  EXTRACT_DIR="$(mktemp -d -t profiles.XXXXXX)"
  unzip -q "$BLOB_TMP" -d "$EXTRACT_DIR"
  FOUND=0
  while IFS= read -r -d '' profile; do
    cp "$profile" "$TARGET_DIR/profiles/$(basename "$profile")"
    FOUND=$((FOUND + 1))
  done < <(find "$EXTRACT_DIR" -type f -name '*.mobileprovision' -print0)
  rm -rf "$EXTRACT_DIR"
  if [ "$FOUND" -eq 0 ]; then
    echo "::error::No .mobileprovision files found in SIGNING_PROFILES_BASE64 archive"
    exit 1
  fi
  PROFILE="$(find "$TARGET_DIR/profiles" -type f -name '*.mobileprovision' | head -n 1)"
else
  PROFILE="$TARGET_DIR/profiles/Signing.mobileprovision"
  cp "$BLOB_TMP" "$PROFILE"
fi

# Import certificate into the 'temp.keychain' created by ImportCertificates.py.
(cd "$SOURCE_DIR" && python3 build-system/Make/ImportCertificates.py --path "$TARGET_DIR/certs")

IDENTITY="$(security find-identity -v -p codesigning temp.keychain \
  | grep -oE '"[^"]+"' | head -n 1 | tr -d '"')"
if [ -z "$IDENTITY" ]; then
  echo "::error::No usable codesigning identity found in imported certificate"
  exit 1
fi

APP_ID="$(openssl smime -inform der -verify -noverify -in "$PROFILE" \
  | python3 -c 'import plistlib,sys; print(plistlib.load(sys.stdin.buffer)["Entitlements"].get("application-identifier", ""))')"

# Keep identity details out of public logs.
echo "::add-mask::$IDENTITY"
echo "::add-mask::$APP_ID"
echo "SIGNING_IDENTITY=$IDENTITY" >> "${GITHUB_ENV:?}"
echo "SIGNING_PROFILE=$PROFILE" >> "$GITHUB_ENV"

case "$APP_ID" in
  *.'*') echo "Wildcard/enterprise profile detected: all bundle IDs are allowed." ;;
  *) echo "::warning::Profile is NOT wildcard ($APP_ID hidden); re-signing may fail on bundle IDs that differ from the profile." ;;
esac

echo "Signing material ready."
