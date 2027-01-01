#!/usr/bin/env bash
# Takes upstream's appstore configuration as a base and injects our own API credentials.
# Bundle ID / team ID stay upstream's for the build phase; the finished IPA is re-signed
# with the owner's certificate and provisioning profile afterwards.
set -euo pipefail

SOURCE_DIR="$1"
OUT="$2"

python3 - "$SOURCE_DIR/build-system/appstore-configuration.json" "$OUT" <<'PY'
import json
import os
import sys

with open(sys.argv[1], encoding="utf-8") as f:
    config = json.load(f)

config["api_id"] = os.environ["API_ID"].strip()
config["api_hash"] = os.environ["API_HASH"].strip()

with open(sys.argv[2], "w", encoding="utf-8") as f:
    json.dump(config, f, indent=4)
    f.write("\n")

print("Generated build configuration (API credentials redacted)")
PY
