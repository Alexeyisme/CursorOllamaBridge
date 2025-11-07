#!/usr/bin/env bash
set -Eeuo pipefail

# Usage: ./cursor_ollama_tunnel.sh [-l|--list]
# Requires: ollama, ngrok, curl, sed, pgrep

HOST="${OLLAMA_HOST:-http://127.0.0.1}"
PORT="${OLLAMA_PORT:-11434}"
NGROK_BIN="${NGROK_BIN:-ngrok}"
NGROK_REGION="${NGROK_REGION:-}"
NGROK_AUTHTOKEN="${NGROK_AUTHTOKEN:-}"
JUST_LIST=0

# Minimal arg parsing: [-l|--list] to list models, [-h|--help] for help
case "${1:-}" in
  -h|--help)
    cat <<USAGE
Usage: $0 [-l|--list]

Starts an ngrok tunnel to your local Ollama server for use with Cursor.

Options:
  -l, --list      List local Ollama models and exit
  -h, --help      Show this help

Environment variables:
  OLLAMA_PORT     Port for Ollama (default: 11434).
  OLLAMA_HOST     Host for Ollama (default: http://127.0.0.1).
  NGROK_BIN       ngrok executable to run (default: ngrok in PATH).
  NGROK_REGION    Optional ngrok region (e.g. us, eu).
  NGROK_AUTHTOKEN ngrok token to apply automatically.
USAGE
    exit 0 ;;
  -l|--list)
    JUST_LIST=1
    shift || true ;;
  "") ;;
  *)
    echo "Unknown argument: $1" >&2
    echo "Use -h for help." >&2
    exit 2 ;;
 esac

need() { command -v "$1" >/dev/null 2>&1 || { echo "Missing required cmd: $1" >&2; exit 1; }; }
need curl
need "${NGROK_BIN}"
need ollama
need sed
need pgrep

cleanup() {
  [[ -n "${NGROK_PID:-}" ]] && kill "${NGROK_PID}" >/dev/null 2>&1 || true
  [[ -n "${OLLAMA_SERVE_PID:-}" ]] && kill "${OLLAMA_SERVE_PID}" >/dev/null 2>&1 || true
}
trap cleanup INT TERM EXIT

list_models() {
  # Prints one model per line for easy copy-paste; hides table headers
  if ! ollama list >/dev/null 2>&1; then
    echo "(could not query ollama)"
    return
  fi
  ollama list | awk 'NR>1 {print $1}'
}

# Ensure Ollama is reachable; try starting it if not.
if ! curl -fsS "${HOST}:${PORT}/api/tags" >/dev/null 2>&1; then
  if ! pgrep -f "ollama serve" >/dev/null 2>&1; then
    nohup ollama serve >/tmp/ollama-serve.log 2>&1 &
    OLLAMA_SERVE_PID=$!
  fi
  for _ in {1..10}; do
    curl -fsS "${HOST}:${PORT}/api/tags" >/dev/null 2>&1 && break
    sleep 1
  done
fi
curl -fsS "${HOST}:${PORT}/api/tags" >/dev/null 2>&1 \
  || { echo "Ollama not reachable at ${HOST}:${PORT}. Install/run Ollama and try again." >&2; exit 1; }

# If user requested only to list models, print and exit
if [[ ${JUST_LIST} -eq 1 ]]; then
  echo "Local Ollama models:"
  list_models
  exit 0
fi

# Configure ngrok authtoken if provided (otherwise assume it's already set up)
if [[ -n "${NGROK_AUTHTOKEN}" ]]; then
  "${NGROK_BIN}" config add-authtoken "${NGROK_AUTHTOKEN}" >/dev/null 2>&1 || true
fi

# Start ngrok
args=(http "${PORT}" --log=stdout)
[[ -n "${NGROK_REGION}" ]] && args+=(--region "${NGROK_REGION}")
"${NGROK_BIN}" "${args[@]}" >/tmp/ngrok.log 2>&1 &
NGROK_PID=$!

# Fetch public https URL from local ngrok API
BASE=""
for _ in {1..30}; do
  url="$(curl -fsS http://127.0.0.1:4040/api/tunnels 2>/dev/null \
        | sed -n 's/.*"public_url":"\([^"]*\)".*/\1/p' \
        | grep -E '^https://' | head -n1 || true)"
  if [[ -n "${url}" ]]; then
    BASE="${url%/}/v1"
    break
  fi
  sleep 1
done

if [[ -z "${BASE}" ]]; then
  echo "Could not obtain ngrok forwarding URL (is the local API at :4040 enabled?)." >&2
  exit 1
fi

# Prepare a pretty list for the instruction output
MODELS_TEXT=$(list_models | sed 's/^/   - /')
if [[ -z "${MODELS_TEXT}" ]]; then
  MODELS_TEXT="   (none found — run: ollama pull <model>)"
fi

cat <<EOF

Cursor ↔ Ollama Bridge

1) Cursor → Settings → Models → API Keys → *Override OpenAI Base URL*:
   ${BASE}

2) Cursor → Settings → Models → API Keys → *OpenAI API Key*:
   Any dummy string (e.g. 123)

3) Cursor → Settings → Models → Models → *Add Custom Model*:
   Copy-paste any of locally available models:
${MODELS_TEXT}

4) In chat, pick your model (disable tools if your model doesn't support them).


ngrok is running (PID: ${NGROK_PID}). Press Ctrl+C here to stop the tunnel.
EOF

wait "${NGROK_PID}"