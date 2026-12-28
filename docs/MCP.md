# MCP Server Guide (`dev-osx-photos` + `dev-mcp-server`)

`dev-osx-photos` integrates with [`dev-mcp-server`](https://github.com/sunilbvb/dev-mcp-server) to expose **every single feature in the entire app (`148/148` FastAPI endpoints + `5` read-only CLI checks = `153` capabilities)** over the **Model Context Protocol (MCP)** — with only **`~349` tokens** of context overhead using `--lazy-tools`.

---

## Two Modes

| Mode | Command | Enabled Capabilities | MCP Tools Listed | Context Overhead |
| :--- | :--- | :--- | :--- | :--- |
| **Full (Default)** | `./scripts/setup_mcp.sh` *(or `--full`)* | **153 / 165** (all **148** HTTP API routes: read-only + write + destructive with `{"confirm": true}` guards, plus **5** read-only CLI checks; mutating shell/make scripts stay disabled) | **3 lazy tools:** `search_tools`, `get_tool_schema`, `invoke_tool` | **~349 tokens** |
| **Safe Read-Only** | `./scripts/setup_mcp.sh --safe` | **75 / 165** (read-only operations only) | **36 grouped workflow tools** | ~5,670 tokens |

### How Full Mode Works (3 Lazy Tools)

1. **`search_tools({ query, safety? })`** — Search all 153 enabled capabilities by keyword (e.g., `"shrink"`, `"whatsapp"`, `"tier"`, `"album"`, `"backup"`) or safety tier (`readOnly`, `write`, `destructive`).
2. **`get_tool_schema({ toolName })`** — Inspect exact parameters and safety annotations before invoking.
3. **`invoke_tool({ toolName, arguments })`** — Execute any capability directly against `BASE_URL` (`http://127.0.0.1:8000`).

### Built-In Safety Guards

- All **8 destructive operations** (`delete_photos`, `custom_rules_delete`, `delete_recipe`, `delete_smart_album`, `delete_person_birthday`, `reset_dismissed_album_suggestions`, etc.) enforce a **mandatory `{"confirm": true}` runtime guard** and return an MCP `elicitation/create` prompt if omitted.
- All **12 mutating CLI/shell scripts** (`make restart`, `scripts/dev_osx_photos.sh`, etc.) remain **disabled** so an AI agent cannot accidentally restart the server and drop macOS Photos TCC permission.
- Smoke test verified: **153/153 enabled tool checks passed**.

> `.dev-mcp/` is intentionally gitignored because `project://tree` embeds local repo file paths. Regenerate it on any machine in ~2 seconds with `./scripts/setup_mcp.sh`.

---

## Quick Setup & Verify

Make sure your `dev-osx-photos` backend is running (from **Terminal.app** so it keeps macOS Photos TCC permissions):

```bash
./scripts/dev_osx_photos.sh start
```

Generate, smoke-test, and audit the full-coverage MCP server:

```bash
./scripts/setup_mcp.sh           # Full mode: 153 capabilities via 3 lazy tools
./scripts/setup_mcp.sh --safe    # Safe mode: 75 read-only grouped tools
```

---

## Client Configuration (Copy & Paste)

### Claude Desktop / Cursor / Antigravity
```json
{
  "mcpServers": {
    "dev_osx_photos": {
      "command": "dart",
      "args": [
        "run",
        "/Users/sunil/IdeaProjects/dev-projects/dev-osx-photos/.dev-mcp/bin/server.dart"
      ],
      "env": {
        "BASE_URL": "http://127.0.0.1:8000"
      }
    }
  }
}
```

### VS Code (`mcp.json`)
```json
{
  "servers": {
    "dev_osx_photos": {
      "type": "stdio",
      "command": "dart",
      "args": [
        "run",
        "/Users/sunil/IdeaProjects/dev-projects/dev-osx-photos/.dev-mcp/bin/server.dart"
      ],
      "env": {
        "BASE_URL": "http://127.0.0.1:8000"
      }
    }
  }
}
```

### Optional: Meta-MCP Control Plane (`dev-mcp mcp`)
```json
{
  "mcpServers": {
    "dev-mcp-control-plane": {
      "command": "dart",
      "args": [
        "run",
        "/Users/sunil/IdeaProjects/dev-projects/dev-mcp-server/packages/dev_mcp_cli/bin/dev_mcp.dart",
        "mcp",
        "/Users/sunil/IdeaProjects/dev-projects/dev-osx-photos"
      ]
    }
  }
}
```

---

## Example Prompts You Can Ask Right Now

### Read & Discover
- *"Give me a summary of my Apple Photos library and my Easy Wins health score."*
- *"Show my top 10 biggest videos, old screen recordings, heavy Live Photos, and exact duplicates."*
- *"Build a zero-regret iCloud Tier Rescue plan for 50 GB."*
- *"Find my best photos from the Gadag Office album or from 2025."*
- *"Check if any WhatsApp videos have wrong dates or timezone drift."*
- *"Show my shrink history and all-time GB saved."*

### Write & Automate (Full Mode)
- *"Mark these 5 blurry photos as Trash, then show me my Trash review."*
- *"Start shrinking IMG_2309.MOV with the balanced preset and verify before replacing."*
- *"Create the suggested Goa album after showing me its items."*
- *"Fix the timestamps on those WhatsApp videos whose filenames contain dates."*
- *"Run an incremental backup plan to my external SSD or iCloud Drive."*
- *"Add a memory note to this photo saying 'Gadag Office team lunch'."*

### Destructive (Always Requires Explicit Confirmation)
- *"Delete my staged trash items — confirm: true."*

---

## Live Verification Check (Over `stdio`)

```bash
printf '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"search_tools","arguments":{"query":"shrink"}}}\n{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"invoke_tool","arguments":{"toolName":"easy_wins","arguments":{}}}}\n' \
  | BASE_URL=http://127.0.0.1:8000 dart run .dev-mcp/bin/server.dart
```
