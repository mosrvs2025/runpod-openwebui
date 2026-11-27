#!/usr/bin/env bash
# One-click Open WebUI + Ollama for Runpod.
# Runs inside ghcr.io/open-webui/open-webui:ollama with a network volume at /workspace.
#   1. start `ollama serve` (models live on the network volume)
#   2. wait until Ollama answers
#   3. pull any model in PRELOAD_MODELS that is not already on the volume
#   4. start Open WebUI (data lives on the network volume)
# Every default below can be overridden with a template environment variable.
set -uo pipefail

log() { echo "[start.sh $(date +%H:%M:%S)] $*"; }

# ---------- storage (network volume mounted at /workspace) ----------
export OLLAMA_MODELS="${OLLAMA_MODELS:-/workspace/ollama}"
export DATA_DIR="${DATA_DIR:-/workspace/open-webui}"
LOG_DIR="${LOG_DIR:-/workspace/logs}"
mkdir -p "$OLLAMA_MODELS" "$DATA_DIR" "$LOG_DIR"

if ! mountpoint -q /workspace 2>/dev/null; then
  log "WARNING: /workspace is not a mounted volume. Nothing will persist after this pod is terminated."
fi

# ---------- Ollama ----------
# Bind 0.0.0.0 so port 11434 works through the Runpod proxy. Set OLLAMA_BIND=127.0.0.1 to keep it private.
OLLAMA_BIND="${OLLAMA_BIND:-0.0.0.0}"
export OLLAMA_HOST="${OLLAMA_BIND}:11434"
export OLLAMA_KEEP_ALIVE="${OLLAMA_KEEP_ALIVE:-30m}"
# Newer Ollama can default to a huge context on an 80 GB card; cap it so models load fast. Raise if you need more.
export OLLAMA_CONTEXT_LENGTH="${OLLAMA_CONTEXT_LENGTH:-32768}"
PRELOAD_MODELS="${PRELOAD_MODELS:-olmo2:latest gpt-oss-safeguard:latest}"

if command -v nvidia-smi >/dev/null 2>&1; then
  log "GPU: $(nvidia-smi --query-gpu=name,memory.total --format=csv,noheader | head -n1)"
else
  log "WARNING: nvidia-smi not found; Ollama will run on CPU."
fi

log "Starting ollama serve (models: $OLLAMA_MODELS)"
nohup ollama serve >>"$LOG_DIR/ollama-serve.log" 2>&1 &
OLLAMA_PID=$!

# The CLI talks to the local server regardless of the bind address.
oc() { OLLAMA_HOST=127.0.0.1:11434 ollama "$@"; }

log "Waiting for Ollama to answer..."
for i in $(seq 1 120); do
  if curl -sf http://127.0.0.1:11434/api/version >/dev/null 2>&1; then
    log "Ollama is up ($(curl -s http://127.0.0.1:11434/api/version))"
    break
  fi
  if ! kill -0 "$OLLAMA_PID" 2>/dev/null; then
    log "ERROR: ollama serve exited. Last log lines:"; tail -n 20 "$LOG_DIR/ollama-serve.log"; exit 1
  fi
  sleep 1
  if [ "$i" = 120 ]; then log "ERROR: Ollama did not start within 120s"; exit 1; fi
done

# ---------- pull missing models (skips anything already on the volume) ----------
pull_missing() {
  local m="$1"
  [[ "$m" == *:* ]] || m="${m}:latest"
  if oc list 2>/dev/null | awk 'NR>1 {print $1}' | grep -qx "$m"; then
    log "Model $m already on the volume - skipping pull."
    return 0
  fi
  for attempt in 1 2 3; do
    log "Pulling $m (attempt $attempt/3)..."
    if oc pull "$m"; then log "Pulled $m"; return 0; fi
    sleep 5
  done
  log "WARNING: could not pull $m. Open WebUI will still start; retry with: ollama pull $m"
  return 1
}

for m in $PRELOAD_MODELS; do pull_missing "$m"; done
log "Models on the volume:"; oc list || true

# ---------- Open WebUI ----------
export USE_OLLAMA_DOCKER=false                      # we already run ollama serve; stop the image from starting a second one
export OLLAMA_BASE_URL="http://127.0.0.1:11434"
export PORT="${PORT:-8080}"
export WEBUI_SECRET_KEY_FILE="${WEBUI_SECRET_KEY_FILE:-$DATA_DIR/.webui_secret_key}"  # keeps logins valid across pods
export ENABLE_OPENAI_API="${ENABLE_OPENAI_API:-false}"
export SCARF_NO_ANALYTICS=true DO_NOT_TRACK=true ANONYMIZED_TELEMETRY=false

# Seed the image's pre-downloaded embedding/whisper caches into the new data dir (first boot only).
if [ "$DATA_DIR" != "/app/backend/data" ] && [ -d /app/backend/data/cache ] && [ ! -e "$DATA_DIR/cache" ]; then
  log "Seeding Open WebUI caches into $DATA_DIR/cache"
  cp -a /app/backend/data/cache "$DATA_DIR/cache" || true
fi

# Settings. NOTE: Open WebUI stores most of these in its database on FIRST launch only (ENABLE_PERSISTENT_CONFIG=true);
# after that, change them in Admin Panel > Settings and they persist on the volume.
export DEFAULT_MODELS="${DEFAULT_MODELS:-olmo2:latest}"
export ENABLE_WEB_SEARCH="${ENABLE_WEB_SEARCH:-false}"
export ENABLE_CODE_INTERPRETER="${ENABLE_CODE_INTERPRETER:-false}"
export ENABLE_CODE_EXECUTION="${ENABLE_CODE_EXECUTION:-false}"
export ENABLE_MEMORIES="${ENABLE_MEMORIES:-false}"
export USER_PERMISSIONS_FEATURES_WEB_SEARCH="${USER_PERMISSIONS_FEATURES_WEB_SEARCH:-false}"
export USER_PERMISSIONS_FEATURES_CODE_INTERPRETER="${USER_PERMISSIONS_FEATURES_CODE_INTERPRETER:-false}"
export USER_PERMISSIONS_WORKSPACE_TOOLS_ACCESS="${USER_PERMISSIONS_WORKSPACE_TOOLS_ACCESS:-false}"
export DEFAULT_MODEL_PARAMS="${DEFAULT_MODEL_PARAMS:-{\"function_calling\":\"default\"\}}"
export DEFAULT_MODEL_METADATA="${DEFAULT_MODEL_METADATA:-{\"capabilities\":{\"builtin_tools\":false,\"web_search\":false,\"code_interpreter\":false\}\}}"
export DEFAULT_USER_ROLE="${DEFAULT_USER_ROLE:-pending}"

log "Starting Open WebUI on port $PORT (data: $DATA_DIR)"
cd /app/backend
exec bash /app/backend/start.sh
