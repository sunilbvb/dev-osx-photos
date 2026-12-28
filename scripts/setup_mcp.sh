#!/usr/bin/env bash
set -euo pipefail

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

echo "==> Generating grouped MCP server for $REPO_ROOT"
"${MCP_CMD[@]}" generate "$REPO_ROOT" --grouped

echo "==> Running generated MCP smoke test"
dart run "$REPO_ROOT/.dev-mcp/test/smoke_test.dart"

echo "==> Running MCP security & ergonomics audit"
"${MCP_CMD[@]}" audit "$REPO_ROOT"

echo ""
echo "Ready! Config files written to: $REPO_ROOT/.dev-mcp/configs/"
