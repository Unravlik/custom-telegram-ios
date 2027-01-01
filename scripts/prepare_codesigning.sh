#!/usr/bin/env bash
# Builds the codesigning directory expected by Telegram-iOS Make.py
# (DirectoryCodesigningSource in build-system/Make/BuildConfiguration.py).
#
# Secrets:
#   SIGNING_P12_BASE64       base64 of your Apple .p12 (Distribution/Development/Enterprise)
#   SIGNING_P12_PASSWORD     optional; if set, the p12 is re-exported with an empty password
#                            because ImportCertificates.py imports with -P ''
#   SIGNING_PROFILES_BASE64  base64 of a .zip containing all .mobileprovision files
set -euo pipefail

SOURCE_DIR="$1"
TARGET_DIR="$2"

mkdir -p "$TARGET_DIR/certs" "$TARGET_DIR/profiles"

P12_TMP="$(mktemp -t signing.XXXXXX.p12)"
trap 'rm -f "$P12_TMP" "$PROFILES_TMP" "${PEM_TMP:-}"' EXIT

echo "$SIGNING_P12_BASE64" | base64 --decode > "$P12_TMP"

if [ -n "${SIGNING_P12_PASSWORD:-}" ]; then
  PEM_TMP="$(mktemp -t signing.XXXXXX.pem)"
  openssl pkcs12 -in "$P12_TMP" -passin env:SIGNING_P12_PASSWORD -nodes -out "$PEM_TMP"
  openssl pkcs12 -export -in "$PEM_TMP" -out "$TARGET_DIR/certs/Signing.p12" -passout pass:
else
  cp "$P12_TMP" "$TARGET_DIR/certs/Signing.p12"
fi

PROFILES_TMP="$(mktemp -t profiles.XXXXXX.zip)"
echo "$SIGNING_PROFILES_BASE64" | base64 --decode > "$PROFILES_TMP"
EXTRACT_DIR="$(mktemp -d -t profiles.XXXXXX)"
unzip -q "$PROFILES_TMP" -d "$EXTRACT_DIR"

# copy_profiles_from_directory() is non-recursive: flatten all .mobileprovision files.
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

# Import certificates into a temporary keychain for codesign.
(cd "$SOURCE_DIR" && python3 build-system/Make/ImportCertificates.py --path "$TARGET_DIR/certs")

echo "Prepared $FOUND provisioning profiles and 1 certificate."
