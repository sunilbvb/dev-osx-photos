#!/usr/bin/env bash
set -euo pipefail

MODE="${1:---full}"
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEFAULT_DEV_MCP_DIR="$(cd "$REPO_ROOT/.." && pwd)/dev-mcp-server"
DEV_MCP_DIR="${DEV_MCP_DIR:-$DEFAULT_DEV_MCP_DIR}"
DEV_MCP_BIN="$DEV_MCP_DIR/packages/dev_mcp_cli/bin/dev_mcp.dart"

if command -v dev-mcp >/dev/null 2>&1; then
  MCP_CMD=(dev-mcp)
elif [ -f "$DEV_MCP_BIN" ]; then
  MCP_CMD=(dart run "$DEV_MCP_BIN")
else
  echo "Error: Could not find dev-mcp CLI or $DEV_MCP_BIN" >&2
  exit 1
fi

mkdir -p "$REPO_ROOT/.dev-mcp"

if [ "$MODE" = "--safe" ]; then
  echo "==> Generating safe read-only grouped MCP server for $REPO_ROOT"
  "${MCP_CMD[@]}" generate "$REPO_ROOT" --grouped
else
  echo "==> Scanning all capabilities for $REPO_ROOT"
  "${MCP_CMD[@]}" scan "$REPO_ROOT" --json -o "$REPO_ROOT/.dev-mcp/capability-report.json"

  echo "==> Enabling all HTTP API endpoints (148) + read-only CLI checks (5) with confirm guards on destructive ops"
  python3 - "$REPO_ROOT/.dev-mcp/capability-report.json" <<'PY'
import json, sys
p = sys.argv[1]
r = json.load(open(p))
enabled = 0
for o in r["operations"]:
    is_cli = str(o.get("path", "")).startswith("cli://")
    if not is_cli:
        o["enabled"] = True
        if o.get("safety") == "destructive":
            o["requiresConfirmation"] = True
    else:
        o["enabled"] = (o.get("safety") == "readOnly")
    if o["enabled"]:
        enabled += 1
json.dump(r, open(p, "w"), indent=2)
print(f"Enabled {enabled} of {len(r['operations'])} capabilities (mutating CLI scripts kept disabled for safety).")
PY

  echo "==> Generating full-coverage lazy-tools MCP server (3 tools, ~349 tokens)"
  "${MCP_CMD[@]}" generate "$REPO_ROOT" --report "$REPO_ROOT/.dev-mcp/capability-report.json" --lazy-tools
fi

echo "==> Running generated MCP smoke test"
dart run "$REPO_ROOT/.dev-mcp/test/smoke_test.dart"

echo "==> Running MCP security & ergonomics audit"
"${MCP_CMD[@]}" audit "$REPO_ROOT" || true

echo ""
echo "Ready! Config files written to: $REPO_ROOT/.dev-mcp/configs/"
