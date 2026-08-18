#!/usr/bin/env bash
set -euo pipefail

readonly BASE_DIR="/home/dev/Documentos/inputplumber-mouse-axis"
readonly DAEMON="$BASE_DIR/target/release/inputplumber"
readonly PROFILE="$BASE_DIR/lotr-keyboard-mouse-patched.yaml"
readonly LOG_FILE="$BASE_DIR/inputplumber-patched.log"
readonly PID_FILE="/run/inputplumber-mouse-axis.pid"
readonly CLI_LINK="/usr/local/bin/inputplumber"
readonly COMPOSITE_NAME="LOTR Keyboard and Mouse"

if (( EUID != 0 )); then
  echo "Execute: sudo $0" >&2
  exit 1
fi

for required_file in "$DAEMON" "$PROFILE"; do
  if [[ ! -f "$required_file" ]]; then
    echo "Arquivo ausente: $required_file" >&2
    exit 1
  fi
done

if [[ -f "$PID_FILE" ]]; then
  old_pid="$(<"$PID_FILE")"
  if [[ "$old_pid" =~ ^[0-9]+$ ]] && kill -0 "$old_pid" 2>/dev/null; then
    echo "Reiniciando a versão corrigida que já estava rodando..."
    kill "$old_pid"
    for _ in {1..25}; do
      kill -0 "$old_pid" 2>/dev/null || break
      sleep 0.2
    done
  fi
  rm -f "$PID_FILE"
fi

echo "Parando temporariamente o serviço oficial..."
systemctl stop inputplumber

echo "Iniciando o InputPlumber com suporte a mouse -> analógico..."
if [[ -e "$CLI_LINK" && ! "$CLI_LINK" -ef "$DAEMON" ]]; then
  echo "Não vou sobrescrever um arquivo existente: $CLI_LINK" >&2
  systemctl start inputplumber || true
  exit 1
fi
ln -sfn "$DAEMON" "$CLI_LINK"
LOG_LEVEL=info "$DAEMON" >"$LOG_FILE" 2>&1 &
patched_pid=$!
printf '%s\n' "$patched_pid" >"$PID_FILE"

cleanup_on_error() {
  status=$?
  trap - EXIT
  if (( status != 0 )); then
    echo "Falha ao iniciar. Veja: $LOG_FILE" >&2
    kill "$patched_pid" 2>/dev/null || true
    rm -f "$PID_FILE"
    if [[ -L "$CLI_LINK" && "$CLI_LINK" -ef "$DAEMON" ]]; then
      rm -f "$CLI_LINK"
    fi
    systemctl start inputplumber || true
  fi
  exit "$status"
}
trap cleanup_on_error EXIT

daemon_ready=false
for _ in {1..30}; do
  if "$DAEMON" devices list >/dev/null 2>&1; then
    daemon_ready=true
    break
  fi
  sleep 0.2
done

if [[ "$daemon_ready" != true ]]; then
  echo "O daemon corrigido não respondeu a tempo." >&2
  exit 1
fi

if ! kill -0 "$patched_pid" 2>/dev/null; then
  echo "O daemon corrigido encerrou inesperadamente." >&2
  exit 1
fi

"$DAEMON" devices manage-all --enable

composite_id=""
for _ in {1..30}; do
  device_list="$("$DAEMON" devices list)"
  composite_id="$(
    awk -F '│' -v name="$COMPOSITE_NAME" '
      index($0, name) {
        gsub(/[[:space:]]/, "", $2)
        print $2
        exit
      }
    ' <<<"$device_list"
  )"
  [[ -n "$composite_id" ]] && break
  sleep 0.2
done

if [[ -z "$composite_id" ]]; then
  echo "Não encontrei o composite '$COMPOSITE_NAME'." >&2
  "$DAEMON" devices list >&2
  exit 1
fi

"$DAEMON" device "$composite_id" profile load "$PROFILE"

trap - EXIT
echo
"$DAEMON" devices list
"$DAEMON" device "$composite_id" profile path
"$DAEMON" device "$composite_id" targets list
echo
echo "Pronto: abra o jogo e teste o mouse como analógico direito."
echo "O comando 'inputplumber device $composite_id test' agora exibe o mapping."
echo "Se o shell guardou o caminho antigo, execute uma vez: hash -r"
echo "Para restaurar depois: sudo $BASE_DIR/restaurar-oficial.sh"
echo "Log: $LOG_FILE"
