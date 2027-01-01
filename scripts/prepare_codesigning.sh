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

# Derive TEAM_ID and BUNDLE_ID from the main (shortest, non-wildcard) application-identifier
# in the provisioning profiles. Format: <TEAM_ID>.<BUNDLE_ID>[.ExtensionSuffix].
# This avoids asking for the Apple Team ID separately and guarantees the config matches the profile.
IDENTITY=$(python3 - "$TARGET_DIR/profiles" <<'PY'
import glob
import os
import plistlib
import subprocess
import sys

identifiers = []
for path in glob.glob(os.path.join(sys.argv[1], "*.mobileprovision")):
    raw = subprocess.check_output([
        "openssl", "smime", "-inform", "der", "-verify", "-noverify", "-in", path
    ])
    plist = plistlib.loads(raw)
    app_id = plist.get("Entitlements", {}).get("application-identifier", "")
    if app_id and "." in app_id and not app_id.endswith(".*"):
        identifiers.append(app_id)

if not identifiers:
    raise SystemExit("No valid application-identifier found in provisioning profiles")

team_id, rest = min(identifiers, key=lambda s: len(s.split(".", 1)[1])).split(".", 1)
print(team_id + "\t" + rest)
PY
)
TEAM_ID="${IDENTITY%%$'\t'*}"
BUNDLE_ID="${IDENTITY#*$'\t'}"

# Keep these values out of public workflow logs (repo is public).
echo "::add-mask::$TEAM_ID"
echo "::add-mask::$BUNDLE_ID"
echo "TEAM_ID=$TEAM_ID" >> "${GITHUB_ENV:?}"
echo "BUNDLE_ID=$BUNDLE_ID" >> "$GITHUB_ENV"

# Import certificates into a temporary keychain for codesign.
(cd "$SOURCE_DIR" && python3 build-system/Make/ImportCertificates.py --path "$TARGET_DIR/certs")

echo "Prepared $FOUND provisioning profiles and 1 certificate; signing identity extracted from profile."
