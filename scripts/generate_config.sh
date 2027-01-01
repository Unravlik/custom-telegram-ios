#!/usr/bin/env bash
# Generates the JSON build configuration for Telegram-iOS Make.py from GitHub Variables.
set -euo pipefail

OUT="$1"

python3 - "$OUT" <<'PY'
import json
import os
import sys


def flag(name, default="false"):
    return os.environ.get(name, default).strip().lower() == "true"


config = {
    "bundle_id": os.environ["BUNDLE_ID"].strip(),
    "api_id": os.environ["API_ID"].strip(),
    "api_hash": os.environ["API_HASH"].strip(),
    "team_id": os.environ["TEAM_ID"].strip(),
    "is_internal_build": "false",
    "is_appstore_build": "true" if flag("IS_APPSTORE_BUILD") else "false",
    "appstore_id": os.environ.get("APPSTORE_ID", "").strip(),
    "app_specific_url_scheme": os.environ.get("URL_SCHEME", "tg").strip(),
    "premium_iap_product_id": os.environ.get("PREMIUM_IAP_PRODUCT_ID", "").strip(),
    "enable_siri": flag("ENABLE_SIRI"),
    "enable_icloud": flag("ENABLE_ICLOUD"),
}

with open(sys.argv[1], "w", encoding="utf-8") as f:
    json.dump(config, f, indent=4)
    f.write("\n")

# Never print values: BUNDLE_ID / TEAM_ID / API_ID / API_HASH are GitHub Secrets.
print("Generated configuration with keys:", ", ".join(config.keys()))
PY
