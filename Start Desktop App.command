#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"
./scripts/dev_osx_photos.sh desktop

echo ""
echo "Backend is running in the background. Double-click 'Stop dev-osx-photos.command' to shut it down."
