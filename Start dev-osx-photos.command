#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"
./scripts/dev_osx_photos.sh start

echo ""
echo "You can close this window or leave it open. Double-click 'Stop dev-osx-photos.command' to shut down."
