#!/usr/bin/env bash
set -euo pipefail

readonly PID_FILE="/run/inputplumber-mouse-axis.pid"
readonly DAEMON="/home/dev/Documentos/inputplumber-mouse-axis/target/release/inputplumber"
readonly CLI_LINK="/usr/local/bin/inputplumber"

if (( EUID != 0 )); then
  echo "Execute: sudo $0" >&2
  exit 1
fi

if [[ -f "$PID_FILE" ]]; then
  patched_pid="$(<"$PID_FILE")"
  if [[ "$patched_pid" =~ ^[0-9]+$ ]] && kill -0 "$patched_pid" 2>/dev/null; then
    kill "$patched_pid"
    for _ in {1..25}; do
      kill -0 "$patched_pid" 2>/dev/null || break
      sleep 0.2
    done
  fi
  rm -f "$PID_FILE"
fi

if [[ -L "$CLI_LINK" && "$CLI_LINK" -ef "$DAEMON" ]]; then
  rm -f "$CLI_LINK"
fi

systemctl start inputplumber
echo "InputPlumber oficial restaurado."
