#!/usr/bin/env bash
set -euo pipefail

# If 8765 is already taken by mcp_agent_mail, stop it and restart.
declare -a existing_pids=()
pid_source=""

collect_pids() {
  existing_pids=()
  if [[ "${pid_source}" == "lsof" ]]; then
    while IFS= read -r pid; do
      [[ -n "${pid}" ]] && existing_pids+=("${pid}")
    done < <(lsof -n -P -iTCP:8765 -sTCP:LISTEN -t || true)
  elif [[ "${pid_source}" == "ss" ]]; then
    while IFS= read -r pid; do
      [[ -n "${pid}" ]] && existing_pids+=("${pid}")
    done < <(ss -ltnp "sport = :8765" 2>/dev/null | grep -oE 'pid=[0-9]+' | cut -d= -f2 | sort -u || true)
  fi
}

if command -v lsof >/dev/null 2>&1; then
  pid_source="lsof"
  collect_pids
elif command -v ss >/dev/null 2>&1; then
  pid_source="ss"
  collect_pids
elif command -v netstat >/dev/null 2>&1; then
  pid_source="netstat"
  if netstat -anv -p tcp 2>/dev/null | grep -qE '[\.:]8765[[:space:]]+.*LISTEN'; then
    echo "Port 8765 is in use, but PID lookup is unavailable without lsof or ss."
    echo "Install lsof (preferred) or ss to enable safe auto-kill."
    exit 1
  fi
fi

if [[ "${#existing_pids[@]}" -gt 0 ]]; then
  non_mcp_pid=""
  non_mcp_cmd=""
  for pid in "${existing_pids[@]}"; do
    cmd=$(ps -o command= -p "${pid}" 2>/dev/null || true)
    if ! echo "${cmd}" | grep -q "mcp_agent_mail"; then
      non_mcp_pid="${pid}"
      non_mcp_cmd="${cmd}"
      break
    fi
  done

  if [[ -n "${non_mcp_pid}" ]]; then
    echo "Port 8765 is in use by a non-mcp_agent_mail process. Refusing to kill."
    echo "Process: ${non_mcp_cmd}"
    exit 1
  fi

  echo "Port 8765 in use by mcp_agent_mail (pids: ${existing_pids[*]}). Stopping..."
  for pid in "${existing_pids[@]}"; do
    kill "${pid}" || true
  done
  if command -v lsof >/dev/null 2>&1; then
    for _ in {1..20}; do
      if ! lsof -n -P -iTCP:8765 -sTCP:LISTEN >/dev/null 2>&1; then
        break
      fi
      sleep 0.2
    done
  elif command -v ss >/dev/null 2>&1; then
    for _ in {1..20}; do
      if ! ss -ltn "sport = :8765" 2>/dev/null | grep -q LISTEN; then
        break
      fi
      sleep 0.2
    done
  fi

  collect_pids
  if [[ "${#existing_pids[@]}" -gt 0 ]]; then
    non_mcp_pid=""
    non_mcp_cmd=""
    for pid in "${existing_pids[@]}"; do
      cmd=$(ps -o command= -p "${pid}" 2>/dev/null || true)
      if ! echo "${cmd}" | grep -q "mcp_agent_mail"; then
        non_mcp_pid="${pid}"
        non_mcp_cmd="${cmd}"
        break
      fi
    done

    if [[ -n "${non_mcp_pid}" ]]; then
      echo "Port 8765 is in use by a non-mcp_agent_mail process. Refusing to kill."
      echo "Process: ${non_mcp_cmd}"
      exit 1
    fi

    echo "Port 8765 still in use. Forcing shutdown (pids: ${existing_pids[*]})."
    for pid in "${existing_pids[@]}"; do
      kill -9 "${pid}" || true
    done
    if command -v lsof >/dev/null 2>&1; then
      for _ in {1..20}; do
        if ! lsof -n -P -iTCP:8765 -sTCP:LISTEN >/dev/null 2>&1; then
          break
        fi
        sleep 0.2
      done
    elif command -v ss >/dev/null 2>&1; then
      for _ in {1..20}; do
        if ! ss -ltn "sport = :8765" 2>/dev/null | grep -q LISTEN; then
          break
        fi
        sleep 0.2
      done
    fi
  fi
fi

if [[ -z "${HTTP_BEARER_TOKEN:-}" ]]; then
  if [[ -f .env ]]; then
    HTTP_BEARER_TOKEN=$(grep -E '^HTTP_BEARER_TOKEN=' .env | sed -E 's/^HTTP_BEARER_TOKEN=//') || true
  fi
fi
if [[ -z "${HTTP_BEARER_TOKEN:-}" ]]; then
  if command -v uv >/dev/null 2>&1; then
    HTTP_BEARER_TOKEN=$(uv run python - <<'PY'
import secrets; print(secrets.token_hex(32))
PY
)
  else
    HTTP_BEARER_TOKEN="$(date +%s)_$(hostname)"
  fi
fi
export HTTP_BEARER_TOKEN
export HTTP_PATH="${HTTP_PATH:-/mcp}"

uv run python -m mcp_agent_mail.cli serve-http "$@"
