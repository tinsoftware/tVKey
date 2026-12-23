#!/usr/bin/env bash
# Dựng assets/tvk_assets.res + tvkey.ico. Cần python3 (cairosvg, pillow) và npm.
set -euo pipefail
cd "$(dirname "$0")/.."
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
( cd "$TMP" && npm pack lucide-static@1.86.0 --silent >/dev/null && tar xzf lucide-static-*.tgz )
python3 scripts/gen_assets.py "$TMP/package/icons"
python3 scripts/make_res.py assets/gen/reslist.txt assets/tvk_assets.res
ls -l assets/tvk_assets.res tvkey.ico
