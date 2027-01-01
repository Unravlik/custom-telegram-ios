#!/usr/bin/env bash
# Applies basic per-build customizations to the upstream Telegram-iOS checkout.
# Everything heavier goes into patches/*.patch (applied by the workflow afterwards).
set -euo pipefail

SOURCE_DIR="$1"
MIN_IOS="${MIN_IOS_VERSION:-16.0}"
APP_NAME="${APP_NAME:-CustomTG}"

python3 - "$SOURCE_DIR/Telegram/BUILD" "$MIN_IOS" "$APP_NAME" <<'PY'
import re
import sys

path, min_ios, app_name = sys.argv[1], sys.argv[2], sys.argv[3]
with open(path, encoding="utf-8") as f:
    text = f.read()

text, n_min = re.subn(
    r'^minimum_os_version = "[0-9.]+"',
    'minimum_os_version = "{}"'.format(min_ios),
    text,
    count=1,
    flags=re.MULTILINE,
)
text, n_name = re.subn(
    r'(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)',
    lambda m: m.group(1) + app_name + m.group(2),
    text,
    count=1,
)

if n_min != 1 or n_name != 1:
    raise SystemExit("Unexpected Telegram/BUILD layout (min={}, name={})".format(n_min, n_name))

with open(path, "w", encoding="utf-8") as f:
    f.write(text)

print("minimum_os_version = {}, CFBundleDisplayName = {}".format(min_ios, app_name))
PY
