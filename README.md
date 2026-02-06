# MCP Agent Mail — Fork with Agent Lifecycle

Fork of [MCP Agent Mail](https://github.com/Dicklesworthstone/mcp_agent_mail) adding heartbeat presence, lifecycle management, and local timezone support.

[Proposed upstream in PR #77](https://github.com/Dicklesworthstone/mcp_agent_mail/pull/77). Maintainer reviewed positively; project policy does not merge outside PRs. Features live here.

## What This Fork Adds

### Heartbeat Presence

Agents report heartbeats. The system computes presence from configurable thresholds:

| Status | Meaning |
|--------|---------|
| `alive` | Heartbeat within threshold |
| `stale` | Heartbeat older than threshold, not yet timed out |
| `offline` | No heartbeat within timeout |
| `unknown` | No heartbeat ever recorded |

### Lifecycle Management

Two MCP tools control agent state:

- **`mark_agent_dead`** — Blocks messages to the agent. Preserves history.
- **`revive_agent`** — Restores the agent to `active`.

Messages to dead agents bounce by default. Override with `allow_dead_recipients=True` for audit trails or post-mortem coordination.

### Local Time Formatting

Agent resources accept `?tz=Asia/Kolkata` and return:

- `timezone` — Requested timezone
- `last_active_local` — Last activity in local time
- `last_heartbeat_local` — Last heartbeat in local time

UTC stays canonical. Local fields are derived on read.

### CLI

```bash
am agents list <project>       # Agents with presence status
am agents dead <project> <agent>   # Mark dead
am agents revive <project> <agent> # Revive
```

### Web UI

The viewer at `/mail/{project}` shows presence badges (alive/stale/offline), dead/revive action buttons, and local timestamps. Browser timezone auto-detected.

## Install

```bash
git clone https://github.com/anupamchugh/mcp_agent_mail.git
cd mcp_agent_mail
uv sync
uv run scripts/run_server_with_token.sh
```

Upstream docs apply for everything else: identity registration, messaging, file leases, search, CLI. See the [upstream README](https://github.com/Dicklesworthstone/mcp_agent_mail#readme).

## Changes from Upstream

7 commits ahead. Files touched:

| File | Change |
|------|--------|
| `models.py` | `lifecycle_status` column, schema migration |
| `app.py` | `mark_agent_dead`, `revive_agent` tools; soft-block in `send_message`; local time on resources |
| `cli.py` | `agents list/dead/revive` subcommands |
| `http.py` | Presence badges, action buttons, timezone auto-detect |
| `templates/mail_project.html` | Status UI controls |
| `db.py` | `_ensure_agent_lifecycle_columns()` |
| `config.py` | Heartbeat threshold defaults |

Tests: `test_server.py`, `test_cli_extended.py`, `test_mail_viewer_e2e.py`.
